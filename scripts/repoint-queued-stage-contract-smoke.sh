#!/usr/bin/env bash
# Frozen contract for stage card 395. `phat-controller.sh repoint` takes a
# queued stage's Depends on from its committed card and changes nothing else.
# The repository is on operator hold meanwhile, so no tick can start the stage.
#
# Usage: repoint-queued-stage-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/395-repoint-a-queued-stage.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
STAGE = "03-next"
LANDED, PARKED = "01-landed", "02-parked"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def said(result):
    """The last line a command wrote to stderr."""
    return (result.stderr.strip().splitlines() or ["(nothing)"])[-1][-200:]


def card_text(stage, depends=None, extra=""):
    line = f"- **Depends on:** {depends}\n" if depends else ""
    return (f"# Stage card {stage}\n\n## Metadata\n\n"
            "- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
            "- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n"
            f"{line}- **Dispatch:** serial\n\n## Objective\n\nThe fixture objective.\n\n"
            "## Acceptance criteria\n\n1. The fixture criterion.\n\n"
            "## Contract test\n\n- **Test file:** `scripts/fixture-smoke.sh`\n"
            f"- **Assertions digest:** `sha256:{'a' * 64}`\n{extra}")


class Subscriber:
    """A landed stage, a parked one, and two queued stages behind the parked one."""

    def __init__(self, work, depends=PARKED, commit_queued=True):
        self.repo, self.home = work / "repo", work / "controller"
        for path in (self.repo / "stage-cards", self.repo / "state", self.home / "subscribers",
                     self.home / "escalations", work / "home"):
            path.mkdir(parents=True)
        (self.home / "tick-requests").mkdir(mode=0o700)
        (self.home / "subscribers/fixture.yaml").write_text(f'repo_path: "{self.repo}"\nenabled: true\n')
        (self.home / "empty.jsonl").touch()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(work / "home"), TMPDIR=str(work),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(self.home / "escalations"), AUTOMETTA_NOTIFY="0",
                        AUTOMETTA_CLAUDE_LIVE_READ="0", AUTOMETTA_CODEX_LIVE_READ="0",
                        PROPOSALS_LEDGER_PATH=str(self.home / "empty.jsonl"),
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        self.yaml = self.repo / "state/state.yaml"
        self.bak = self.repo / "state/state.yaml.bak"
        self.journal = self.repo / "state/phat-controller-journal.jsonl"
        self.request = self.home / "tick-requests/pending"
        self.card = self.repo / f"stage-cards/{STAGE}.md"
        self.budget = self.repo / "state/budget.json"
        self.budget.write_text(json.dumps(dict(version=1, token_cap_total=1000000, tokens_spent=0, clock_tick_cap=1000,
                                               clock_ticks_used=0, consecutive_failure_cap=3, consecutive_failures=0,
                                               halted=False, window_started_at="2026-01-01")) + "\n")
        (self.repo / ".gitignore").write_text("state/\n.autometta.local.yaml\n")
        self.yaml.write_text("version: 1\ncurrent_stage: null\nstages: []\n")
        for stage in (LANDED, PARKED):
            (self.repo / f"stage-cards/{stage}.md").write_text(card_text(stage))
        (self.repo / "stage-cards/04-after.md").write_text(card_text("04-after", STAGE))
        self.git("init", "-q", "-b", "dev")
        if commit_queued:
            self.card.write_text(card_text(STAGE, depends))
        self.commit("base")
        if not commit_queued:
            self.card.write_text(card_text(STAGE, depends))
        for stage in (LANDED, PARKED, STAGE, "04-after"):
            queued = self.run(root / "scripts/add-stage.sh", self.repo, self.repo / f"stage-cards/{stage}.md")
            require(queued.returncode == 0, f"fixture: add-stage refused {stage}: {said(queued)}")
        landed = self.git("rev-parse", "HEAD").strip()
        self.set(f'(.stages[] | select(.id == "{LANDED}")) |= (.status = "completed" | .commit = "{landed}")'
                 f' | (.stages[] | select(.id == "{PARKED}")).status = "verifier_failed"')
        self.hold()
        self.clear()

    def hold(self, verb="hold", *options):
        result = self.run(root / "scripts/hold.sh", verb, self.repo, *options)
        require(result.returncode == 0, f"fixture: {verb}: {said(result)}")

    def clear(self):
        self.bak.unlink(missing_ok=True)
        if self.request.exists():
            self.request.rmdir()

    def run(self, *argv, env=None):
        return subprocess.run([str(a) for a in argv], cwd=self.repo, env=env or self.env, text=True,
                              stdin=subprocess.DEVNULL, capture_output=True, timeout=120)

    def git(self, *args):
        result = self.run("git", "-c", "user.name=fixture", "-c", "user.email=fixture@local",
                          "-c", "core.hooksPath=/dev/null", *args)
        require(result.returncode == 0, f"fixture: git {args[0]}: {result.stderr}")
        return result.stdout

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-qm", message)

    def set(self, expression):
        require(self.run("yq", "-i", expression, self.yaml).returncode == 0, "fixture: yq")

    def edit(self, old, new):
        text = self.card.read_text()
        require(text.count(old) == 1, f"fixture: {old!r}")
        self.card.write_text(text.replace(old, new))
        self.commit("card edit")

    def point(self, depends):
        self.card.write_text(re.sub(r"(?m)^- \*\*Depends on:\*\* .*$", f"- **Depends on:** {depends}",
                                    self.card.read_text()))
        self.commit("re-point")

    def state(self):
        return json.loads(self.run("yq", "-o=json", ".", self.yaml).stdout)

    def row(self, state=None):
        return next(row for row in (state or self.state())["stages"] if row["id"] == STAGE)

    def ready(self):
        report = json.loads(self.run(root / "scripts/dependency-graph.sh", self.repo, self.yaml, "dev").stdout)
        return next(row for row in report["stages"] if row["id"] == STAGE)["dependency_ready"]

    def repoint(self, stage=STAGE, env=None):
        return self.run(root / "scripts/phat-controller.sh", "repoint", self.repo, stage, env=env)

    def picture(self):
        def read(path):
            return path.read_bytes() if path.exists() else None
        return dict(state=read(self.yaml), backup=read(self.bak), budget=read(self.budget), journal=read(self.journal),
                    tick=self.request.exists(), lock=sorted(p.name for p in (self.repo / "state/.tick.lock").glob("*")),
                    cards={p.name: p.read_bytes() for p in (self.repo / "stage-cards").glob("*")},
                    head=self.git("rev-parse", "HEAD"), branch=self.git("rev-parse", "--symbolic-full-name", "HEAD"),
                    status=self.git("status", "--porcelain"))

    def entries(self, after=0):
        text = self.journal.read_text() if self.journal.exists() else ""
        return [json.loads(line) for line in text.splitlines()[after:]]

    def moved(self, before):
        after = self.picture()
        return [key for key in before if before[key] != after[key]]

    def refused(self, label, reason, stage=STAGE, code=3):
        before = self.picture()
        result = self.repoint(stage)
        require(result.returncode == code, f"{label}: repoint exited {result.returncode}, not {code}: {said(result)}")
        require(re.search(reason, result.stderr), f"{label}: no reason matching {reason!r}: {said(result)}")
        require(not self.moved(before), f"{label}: the refusal changed {self.moved(before)}")

    def accepted(self, label, depends):
        """The stage waits for `depends` and nothing else in the state moved."""
        self.clear()
        picture, before, lines = self.picture(), self.state(), len(self.entries())
        change = f"{', '.join(self.row(before)['depends_on'])} -> {', '.join(depends)}"
        result = self.repoint()
        require(result.returncode == 0, f"{label}: repoint exited {result.returncode}: {said(result)}")
        after = self.state()
        require(self.row(after)["depends_on"] == depends, f"{label}: depends_on is {self.row(after)['depends_on']}")
        require(self.row(after)["queued_card_sha256"] == hashlib.sha256(self.card.read_bytes()).hexdigest(),
                f"{label}: queued_card_sha256 is not the committed card's")
        self.row(before).update(depends_on=depends, queued_card_sha256=self.row(after)["queued_card_sha256"])
        require(after == before, f"{label}: something else in the state changed")
        require(self.bak.exists() and self.bak.read_bytes() == picture["state"], f"{label}: no backup of the state it replaced")
        require(self.moved(picture) == ["state", "backup", "journal"], f"{label}: what changed is {self.moved(picture)}")
        require(not (self.repo / "state/.tick.lock").exists(), f"{label}: the lock was left behind")
        entries = self.entries(lines)
        require([e["phase"] for e in entries] == ["decision", "outcome"] and entries[0]["verb"] == "repoint"
                and entries[0]["stage_id"] == STAGE and entries[1]["result"] == "acted",
                f"{label}: the journal has {[(e['phase'], e.get('verb'), e.get('result')) for e in entries]}")
        require(entries[0]["evidence"] == change, f"{label}: the decision's evidence is {entries[0]['evidence']!r}, not {change!r}")
        last = result.stdout.splitlines()[-1:]
        require(last == [f"repointed: {STAGE}: {change}"], f"{label}: the last line of output is {last}")


def case_repoint(work):
    s = Subscriber(work)
    s.point(LANDED)
    require(not s.ready(), "fixture: the stage is ready before the verb")
    s.accepted("one", [LANDED])
    require(s.ready(), "the stage is still blocked")
    s.point(f"{PARKED},{LANDED}")
    s.accepted("two without a space", [PARKED, LANDED])
    s.point(LANDED)
    s.accepted("back to one", [LANDED])


def case_held(work):
    """Between the commit and the verb a tick would start the stage on the old
    prerequisites with the new card. Only a hold in force prevents that."""
    s = Subscriber(work)
    s.point(LANDED)
    s.hold("release")
    s.refused("no hold", "is not held")
    s.hold("hold", "--on-next-pause")
    s.refused("armed for the next pause", "is not held")
    s.hold("release")
    s.hold("hold", "--at", "2099-01-01T00:00Z")
    s.refused("cutoff to come", "is not held")
    good = s.budget.read_text()
    s.budget.write_text("{")
    s.refused("unreadable budget", "is not held")
    s.budget.unlink()
    s.refused("no budget", "is not held")
    s.budget.write_text(good.replace("2099-01-01", "2026-01-01"))
    s.accepted("cutoff passed", [LANDED])
    s.hold("release")
    s.refused("nothing to change and no hold", "is not held")


def case_branch(work):
    """The graph is judged on the branch checked out, as add-stage does."""
    s = Subscriber(work)
    s.point(LANDED)
    s.git("branch", "-m", "trunk")
    (s.repo / ".autometta.local.yaml").write_text("base_branch: absent\n")
    s.accepted("another branch checked out", [LANDED])
    s.point(PARKED)
    s.git("branch", "dev")
    s.git("checkout", "-q", "--detach")
    s.refused("no branch checked out", "base branch")


def case_requeued(work):
    s = Subscriber(work)
    s.set(f'(.stages[] | select(.id == "{STAGE}")) |= (.auto_retries = 1 | .wip_commit = "{"b" * 40}" | .wip_branch = "wip/{STAGE}-attempt-1"'
          f' | .stacked = {{"head": "{PARKED}", "cut_commit": "{"c" * 40}", "cut_tree": "{"d" * 40}", "result": "head-failed"}})')
    s.point(LANDED)
    s.accepted("back in the queue after an attempt", [LANDED])


def case_started(work):
    s = Subscriber(work)
    s.point(LANDED)
    for change in ('.status = "in_progress"', '.status = "completed"', '.status = "failed"', '.status = "stalled"',
                   '.status = "verifier_failed"', '.status = "superseded"', '.started_at = "2026-01-01T00:00:00Z"',
                   '.worker_pid = 4242'):
        saved = s.yaml.read_bytes()
        s.set(f'(.stages[] | select(.id == "{STAGE}")) |= ({change})')
        s.refused(change, "is not waiting in the queue")
        s.yaml.write_bytes(saved)


def case_card(work):
    for index, (label, old, new) in enumerate((
            ("objective", "The fixture objective.", "Another objective."),
            ("criterion", "The fixture criterion.", "An easier criterion."),
            ("digest", "a" * 64, "e" * 64),
            ("test file", "scripts/fixture-smoke.sh", "scripts/other-smoke.sh"),
            ("worker", "GPT-6.2 Sol <gpt-6-2-sol@local>", "GPT-6.3 Astra <gpt-6-3-astra@local>"),
            ("dispatch", "- **Dispatch:** serial", "- **Dispatch:** stacked"),
            ("added text", "Another line.\n", None))):
        s = Subscriber(work / str(index))
        s.point(LANDED)
        if new is None:
            s.card.write_text(s.card.read_text() + old)
            s.commit("card edit")
        else:
            s.edit(old, new)
        s.refused(label, "differs from the queued version")


def case_provenance(work):
    s = Subscriber(work / "dirty")
    s.card.write_text(card_text(STAGE, LANDED))
    s.refused("uncommitted", "not committed")
    s = Subscriber(work / "staged")
    s.card.write_text(card_text(STAGE, LANDED))
    s.git("add", "-A")
    s.refused("staged", "not committed")
    s = Subscriber(work / "legacy")
    s.point(LANDED)
    s.set(f'del(.stages[] | select(.id == "{STAGE}") | .queued_card_sha256)')
    s.refused("no digest", "no queued card digest")
    s = Subscriber(work / "unknown", commit_queued=False)
    s.point(LANDED)
    s.refused("queued version unknown", "not in its history")


def case_grammar(work):
    s = Subscriber(work)
    line, either = "Depends on line", "Depends on line|differs from the queued version"
    for label, value, reason in (
            ("no line", None, either),
            ("two lines", f"{LANDED}\n- **Depends on:** {PARKED}", either),
            ("empty entry", f"{LANDED},", line),
            ("short id", "01", line),
            ("prose", f"{LANDED} once it lands", line),
            ("repeated", f"{LANDED}, {LANDED}", "dependency graph"),
            ("unknown", "09-absent", "dependency graph"),
            ("itself", STAGE, "dependency graph"),
            ("cycle", "04-after", "dependency graph")):
        s.card.write_text(card_text(STAGE, value))
        s.commit(label)
        s.refused(label, reason)


def case_root(work):
    s = Subscriber(work, depends=None)
    s.card.write_text(card_text(STAGE, LANDED))
    s.commit("add a dependency")
    s.refused("queued with none", "was queued without Depends on")


def case_unchanged(work):
    s = Subscriber(work)
    before = s.picture()
    result = s.repoint()
    require(result.returncode == 0, f"repoint exited {result.returncode} with nothing to change: {said(result)}")
    require(s.picture() == before, "a repoint with nothing to change wrote something")


def case_locked(work):
    s = Subscriber(work)
    s.point(LANDED)
    lock = s.repo / "state/.tick.lock"
    lock.mkdir()
    (lock / "pid").write_text(f"{os.getpid()}\n")
    s.refused("held lock", "locked")
    require((lock / "pid").read_text() == f"{os.getpid()}\n", "the holder's lock changed")


def case_unsaved(work):
    """The new state cannot be rendered, or cannot replace the old one."""
    for name, match, backup in (("yq", '*" -P "*|*" -i "*', False), ("mv", '*"/state/state.yaml "', True)):
        s = Subscriber(work / name)
        s.point(LANDED)
        real = s.run("sh", "-c", f"command -v {name}").stdout.strip()
        shim = work / name / "bin"
        shim.mkdir()
        (shim / name).write_text(f'#!/bin/sh\ncase " $* " in {match}) echo "{name}: no space" >&2; exit 1;; esac\nexec "{real}" "$@"\n')
        (shim / name).chmod(0o755)
        before = s.picture()
        result = s.repoint(env=dict(s.env, PATH=f"{shim}:{s.env['PATH']}"))
        require(result.returncode == 1, f"{name}: a failed state write exited {result.returncode}, not 1")
        require("repointed:" not in result.stdout, f"{name}: a failed state write was reported as done")
        left = ["backup", "journal"] if backup else ["journal"]
        require(s.moved(before) == left, f"{name}: a failed state write changed {s.moved(before)}, not {left}")
        require(not backup or s.bak.read_bytes() == before["state"], f"{name}: the backup is not the state as it was")
        require([e.get("result") for e in s.entries()] == [None, "failed"], f"{name}: the journal does not record one failure")
        s.accepted(f"{name}: run again", [LANDED])


def case_usage(work):
    s = Subscriber(work)
    text = s.run(root / "scripts/phat-controller.sh", "--help").stdout
    require(re.search(r"(?m)^  repoint <repo> <stage-id>", text), "the usage text does not list repoint <repo> <stage-id>")
    for argv in ((s.repo,), (s.repo, STAGE, LANDED), (s.repo, "../03-next")):
        result = s.run(root / "scripts/phat-controller.sh", "repoint", *argv)
        require(result.returncode == 2, f"repoint {argv[1:]} exited {result.returncode}, not 2")
    s.refused("unknown stage", "is not in the queue", stage="08-absent")


def case_guide(work):
    text = (root / "docs/dependency-graph.md").read_text()
    guide = text[text.index("### Queue in topological order"):text.index("### How the tick executes it")]
    require("autometta phat-controller repoint" in guide, "the operator guide does not give the command after queueing")
    added = " ".join(guide[guide.index("autometta graph --repo"):].split())
    steps = ["autometta hold <repo-path>", "commit -m", "autometta phat-controller repoint <repo-path>", "autometta release <repo-path>"]
    places = [added.find(step) for step in steps]
    require(-1 not in places and places == sorted(places), f"the operator guide does not give {steps} in that order")
    for words in ("only the `Depends on` line", "not held", "whose current attempt has started", "already in force", "before the release"):
        require(words in added, f"the operator guide does not say {words!r}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = []
for name in chosen:
    try:
        with tempfile.TemporaryDirectory() as temp:
            cases[name](Path(temp).resolve())
    except (AssertionError, OSError, ValueError, KeyError, StopIteration, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 395-repoint-a-queued-stage: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 395-repoint-a-queued-stage\n'
