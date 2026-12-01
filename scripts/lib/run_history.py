"""Record observed run boundaries on a private Git ref under the subscriber tick lock."""

import base64
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from datetime import datetime

import yaml

from lifecycle_events import run_finished


REF = "refs/autometta/run-history"
RENDERER = Path(__file__).resolve().parents[1] / "run-summary.sh"
RUN = re.compile(r"run-[0-9]{8}-[0-9]{6}")
CAPS = {"token-cap", "tick-cap", "idle-tick-cap", "wall-clock-cap", "failure-cap"}
AUTHOR = {"GIT_AUTHOR_NAME": "Phat Controller", "GIT_AUTHOR_EMAIL": "phat-controller@local"}


def git(repo, *args, data=None, env=None, check=True):
    clean = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    return subprocess.run(["git", "-C", repo, *args], input=data, capture_output=True,
                          check=check, env={**clean, **(env or {})})


def atomic_json(path, value):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        try:
            out.write(json.dumps(value, separators=(",", ":")).encode())
            out.flush()
            os.fsync(out.fileno())
        except BaseException:
            os.unlink(out.name)
            raise
    os.replace(out.name, path)


def select_halted_run(active, failed, budget):
    active = set(active)
    if not active and budget["halt_reason"] == "failure-cap":
        active = set(failed)
    if len(active) != 1:
        return None
    run = active.pop()
    if not isinstance(run, str) or not RUN.fullmatch(run) or budget.get("run_id", run) != run:
        return None
    try:
        at = datetime.fromisoformat(budget["halted_at"].replace("Z", "+00:00"))
        start = datetime.strptime(run[4:] + "+0000", "%Y%m%d-%H%M%S%z")
        return run if at >= start else None
    except (ValueError, TypeError, AttributeError):
        return None


def capture(repo, run, outcome, stages, state, budget):
    """Pin attribution and evidence in the same cursor update, even on a read error."""
    event = {"run": run, "outcome": outcome, "state": state.decode(),
             "budget": budget, "verdicts": {}, "cost_log": ""}
    try:
        ledger = repo / "state/cost-log.jsonl"
        if ledger.is_file():
            event["cost_log"] = base64.b64encode(ledger.read_bytes()).decode("ascii")
        for stage in stages:
            name = stage["id"]
            if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", name):
                raise ValueError("invalid stage identifier")
            src = repo / "state/verifiers" / (name + ".json")
            if src.is_file():
                event["verdicts"][name] = base64.b64encode(src.read_bytes()).decode("ascii")
    except (ValueError, OSError) as error:
        # Later live inputs cannot establish what was present when this run halted.
        event["capture_error"] = str(error)
    return event


def render(event):
    with tempfile.TemporaryDirectory() as tmp:
        state = Path(tmp) / "state"
        verdicts = state / "verifiers"
        verdicts.mkdir(parents=True)
        (state / "state.yaml").write_text(event["state"])
        (state / "budget.json").write_text(json.dumps(event["budget"]))
        (state / "cost-log.jsonl").write_bytes(base64.b64decode(event["cost_log"]))
        for name, report in event["verdicts"].items():
            if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", name):
                raise ValueError("invalid captured verdict path")
            (verdicts / (name + ".json")).write_bytes(base64.b64decode(report))
        return subprocess.check_output([RENDERER, tmp, event["run"], event["outcome"]])


def append_summary(repo, scratch, run, outcome, payload):
    # This ref lives outside refs/heads. All tree construction uses a disposable index.
    if git(repo, "symbolic-ref", "-q", REF, check=False).returncode == 0:
        raise ValueError("history ref is symbolic")
    tip = git(repo, "rev-parse", "--quiet", "--verify", REF, check=False)
    if tip.returncode not in (0, 1):
        raise ValueError("cannot resolve history ref")
    parent = tip.stdout.decode().strip()
    if not RUN.fullmatch(run):
        raise ValueError("invalid captured run id")
    path = f"runs/{run}.json"
    if parent:
        prior = git(repo, "show", f"{parent}:{path}", check=False)
        if prior.returncode == 0 and (prior.stdout == payload or
                (outcome == "halted" and json.loads(prior.stdout)["outcome"] == "finished")):
            return
    with tempfile.TemporaryDirectory(dir=scratch) as tmp:
        env = {"GIT_INDEX_FILE": str(Path(tmp) / "index")}
        git(repo, "read-tree", parent or "--empty", env=env)
        blob = git(repo, "hash-object", "-w", "--stdin", data=payload).stdout.decode().strip()
        git(repo, "update-index", "--add", "--cacheinfo", f"100644,{blob},{path}", env=env)
        tree = git(repo, "write-tree", env=env).stdout.decode().strip()
        parents = ["-p", parent] if parent else []
        commit = git(repo, "commit-tree", "--no-gpg-sign", tree, *parents, "-m", f"Run {run} {outcome}",
                     env=AUTHOR).stdout.decode().strip()
        git(repo, "update-ref", "--no-deref", REF, commit, parent)


def observe(repo, store, enabled):
    cursor_path = store / "cursor.json"
    old = json.loads(cursor_path.read_text()) if cursor_path.exists() else {}
    pending = list(old.get("pending", []))
    parked = list(old.get("parked", []))
    if not enabled:
        if old.get("enabled"):
            atomic_json(cursor_path, {"enabled": False, "pending": pending, "parked": parked})
        return
    raw = (repo / "state/state.yaml").read_bytes()
    stages = yaml.safe_load(raw)["stages"]
    budget = json.loads((repo / "state/budget.json").read_text())
    grouped = {}
    for stage in stages:
        run = stage.get("run_id")
        if isinstance(run, str) and RUN.fullmatch(run):
            grouped.setdefault(run, []).append(stage)
    finished = sorted(run for run, items in grouped.items() if run_finished(items))
    # A legacy stage with no run ID also makes an otherwise unique attribution ambiguous.
    active = sorted({s.get("run_id") if isinstance(s.get("run_id"), str) else ""
                     for s in stages if s.get("status") in ("in_progress", "pending")
                     or (s.get("integration") or {}).get("state") == "awaiting"})
    failed = [run for run in old.get("active", []) if run in grouped and
              any(s.get("status") in ("failed", "stalled", "verifier_failed") for s in grouped[run])]
    if not active and not old.get("active") and budget.get("consecutive_failures", 0):
        failed = old.get("failed", [])
    halt = None
    if budget.get("halted") is True and budget.get("halt_reason") in CAPS and budget.get("halted_at"):
        halt = [budget["halted_at"], budget["halt_reason"]]
    boundaries = []
    if old.get("enabled"):
        if halt and old["halt"] != halt:
            run = select_halted_run(active, failed, budget)
            if run:
                boundaries.append((run, "halted"))
            else:
                print("run-history: halt has no unambiguous run", file=sys.stderr)
        boundaries.extend((run, "finished") for run in sorted(set(finished) - set(old["finished"])))
    for run, outcome in boundaries:
        event = capture(repo, run, outcome, grouped[run], raw, budget)
        if "capture_error" in event:
            parked.append({"run": run, "outcome": outcome, "halt": halt,
                           "reason": event["capture_error"]})
            print(f"run-history: parked {run} {outcome}: {event['capture_error']}", file=sys.stderr)
        else:
            pending.append(event)
    cursor = {"enabled": True, "finished": finished, "active": active, "failed": failed,
              "halt": halt, "pending": pending, "parked": parked}
    if cursor != old:
        atomic_json(cursor_path, cursor)

    blocked = set()
    for event in pending.copy():
        run = event["run"]
        if run in blocked:
            continue
        try:
            append_summary(repo, store, run, event["outcome"], render(event))
        except (ValueError, OSError, subprocess.CalledProcessError) as error:
            blocked.add(run)
            print(f"run-history: retained {run} {event['outcome']}: {error}", file=sys.stderr)
            continue
        pending.remove(event)
        atomic_json(cursor_path, cursor)


def main():
    repo, store = map(Path, sys.argv[1:3])
    enabled = sys.argv[3] == "true"
    if enabled:
        store.mkdir(mode=0o700, parents=True, exist_ok=True)
    if store.is_dir():
        observe(repo, store, enabled)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, yaml.YAMLError, subprocess.CalledProcessError) as error:
        print(f"run-history: {error}", file=sys.stderr)
        sys.exit(1)
