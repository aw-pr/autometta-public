#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# One queue for heavy test runs across every chat on the host (heavy-slot.sh).
case " $* " in
  *" --help "*|*" -h "*) ;;
  *)
    if [[ -z "${AUTOMETTA_HEAVY_SLOT_HELD:-}" && "${AUTOMETTA_HEAVY_SLOT:-on}" != off ]]; then
      exec "$script_dir/heavy-slot.sh" --kind sweep --label "batch-baseline" -- "${BASH_SOURCE[0]}" "$@"
    fi
    ;;
esac

exec python3 -I - "$@" <<'PY'
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import errno
import importlib.util
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
from threading import Event
import time


class Refusal(Exception):
    pass


def positive_integer(value):
    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return int(value)


interrupted = None
cancelled = Event()


def interrupt(number, _frame):
    global interrupted
    if interrupted is None:
        interrupted = number


def check_running():
    if interrupted is not None or cancelled.is_set():
        raise RuntimeError("baseline interrupted")


def git_read(env, *args):
    check_running()
    return subprocess.run(["git", *args], env=env, stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, errors="surrogateescape")


def git_reason(result):
    return result.stderr.strip() or f"Git exited {result.returncode}"


def select_smokes(repo, env):
    if not repo or not Path(repo).is_dir():
        raise Refusal("REPO must be an existing directory")
    root = git_read(env, "-C", repo, "rev-parse", "--show-toplevel")
    if root.returncode:
        raise Refusal(f"invalid REPO: {git_reason(root)}")
    repo = root.stdout.rstrip("\n")
    revision = git_read(env, "-C", repo, "rev-parse", "--verify", "HEAD^{commit}")
    if revision.returncode:
        raise Refusal(f"cannot resolve HEAD: {git_reason(revision)}")
    base = revision.stdout.strip()
    result = git_read(env, "-C", repo, "grep", "-l", "-z", "-E",
                      "^# AUTOMETTA-CONTRACT-BEGIN card=", base, "--",
                      ":(glob)scripts/*-smoke.sh")
    if result.returncode == 1:
        raise Refusal("no frozen smokes at HEAD")
    if result.returncode:
        raise RuntimeError(f"cannot select frozen smokes: {git_reason(result)}")
    smokes = sorted(entry.split(":", 1)[1] for entry in result.stdout.split("\0") if entry)
    if not smokes:
        raise Refusal("no frozen smokes at HEAD")
    return repo, base, smokes


def known_reds(repo, base, env):
    path = "scripts/known-red-smokes.tsv"
    tree = git_read(env, "-C", repo, "ls-tree", "-rz", "--name-only", base, "--", "scripts/")
    if tree.returncode:
        raise RuntimeError(f"cannot check {path}: {git_reason(tree)}")
    files = set(tree.stdout.split("\0"))
    if path not in files:
        return None
    listing = git_read(env, "-C", repo, "cat-file", "blob", f"{base}:{path}")
    if listing.returncode:
        raise RuntimeError(f"cannot read {path}: {git_reason(listing)}")
    records = {}
    for number, line in enumerate(listing.stdout.split("\n"), 1):
        if not line or line.startswith("#"):
            continue
        where = f"{path} line {number}"
        fields = line.split("\t")
        if len(fields) != 4 or not all(fields):
            raise Refusal(f"{where}: expected four non-empty tab-separated fields")
        smoke, need, owner, reason = fields
        if smoke not in files or not re.fullmatch(r"scripts/[^/]*-smoke\.sh", smoke):
            raise Refusal(f"{where}: unknown smoke {smoke}")
        if smoke in records:
            raise Refusal(f"{where}: duplicate smoke {smoke}")
        if need not in ("none", "ledger") and not re.fullmatch(r"(python|env):[a-zA-Z_][a-zA-Z_0-9]*", need):
            raise Refusal(f"{where}: invalid need {need}")
        if not re.fullmatch(r"operator|card [0-9]+", owner):
            raise Refusal(f"{where}: invalid owner {owner}")
        records[smoke] = need, owner, reason
    return records


def need_met(need):
    kind, _, name = need.partition(":")
    if kind == "python":
        return importlib.util.find_spec(name) is not None
    if kind == "env":
        return bool(os.environ.get(name))
    return False


def ownership_report(results, records):
    for smoke in sorted(results.keys() | records.keys()):
        if smoke not in records:
            if results[smoke] == 0:
                continue
            detail = "NOT RECORDED"
        else:
            need, owner, reason = records[smoke]
            if smoke not in results:
                detail = f"not run ({owner})"
            elif results[smoke] == 0:
                detail = "ready to remove"
            elif need_met(need):
                detail = f"NOT RECORDED ({need} is met)"
            else:
                detail = f"recorded ({owner}) {reason}"
        yield f"- `{smoke}` {detail}"


def run_child(args, cwd, env, stderr=subprocess.DEVNULL, limit=None, stdout=subprocess.DEVNULL):
    check_running()
    process = subprocess.Popen(args, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                               stdout=stdout, stderr=stderr, start_new_session=True)
    started = time.monotonic()
    try:
        while True:
            check_running()
            if limit is not None and time.monotonic() - started >= limit:
                return 124
            try:
                code = process.wait(timeout=0.1)
            except subprocess.TimeoutExpired:
                continue
            return code if code >= 0 else 128 - code
    finally:
        # Kill the group even if the leader has already exited or a child ignores TERM.
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        except PermissionError as error:
            # Darwin returns EPERM for a group containing only zombies.
            if sys.platform != "darwin" or error.errno != errno.EPERM:
                raise
        process.wait()


def run_smoke(repo, base, smoke, workspace, env, limit, logs):
    check_running()
    with tempfile.TemporaryDirectory(dir=workspace) as directory:
        scratch = Path(directory)
        checkout = scratch / "checkout"
        child_env = env.copy()
        for name in ("HOME", "AUTOMETTA_HOME", "PHAT_CONTROLLER_HOME", "AI_QUOTA_DIR",
                     "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "TMPDIR"):
            path = scratch / name.lower()
            path.mkdir()
            child_env[name] = str(path)
        child_env.pop("GIT_CONFIG_GLOBAL", None)
        child_env.update(AUTOMETTA_CODEX_LIVE_READ="0", AUTOMETTA_CLAUDE_LIVE_READ="0",
                         AUTOMETTA_ROOT=str(checkout), GIT_CONFIG_NOSYSTEM="1")
        log = scratch / "git.stderr"
        commands = (
            ("clone", ["git", "clone", "--no-hardlinks", "--no-checkout", "--", repo, str(checkout)]),
            ("checkout", ["git", "-C", str(checkout), "checkout", "--detach", base]),
        )
        for action, args in commands:
            with log.open("wb") as stderr:
                code = run_child(args, scratch, child_env, stderr)
            if code:
                reason = log.read_text(errors="replace").strip() or f"Git exited {code}"
                raise RuntimeError(f"{smoke}: {action} failed: {reason}")
        if not (checkout / smoke).is_file():
            raise RuntimeError(f"{smoke}: missing from the temporary checkout")
        try:
            output = logs / Path(smoke).with_suffix(".log").name
            started = time.monotonic()
            with output.open("wb") as stream:
                code = run_child(["bash", smoke], checkout, child_env, limit=limit,
                                 stdout=stream, stderr=subprocess.STDOUT)
            elapsed = time.monotonic() - started
            if code == 0:
                output.unlink()
            return code, elapsed
        except OSError as error:
            raise RuntimeError(f"{smoke}: cannot run or collect smoke: {error}") from error


def collect_baseline(repo, base, smokes, env, jobs, limit, logs):
    results, seconds = {}, {}
    with tempfile.TemporaryDirectory(prefix="batch-baseline-") as workspace:
        with ThreadPoolExecutor(max_workers=min(jobs, len(smokes))) as pool:
            try:
                pending = {
                    pool.submit(run_smoke, repo, base, smoke, workspace, env, limit, logs): smoke
                    for smoke in smokes
                }
                for future in as_completed(pending):
                    smoke = pending[future]
                    results[smoke], seconds[smoke] = future.result()
            finally:
                cancelled.set()
    return results, seconds


def main():
    parser = argparse.ArgumentParser(prog="batch-baseline.sh", allow_abbrev=False)
    parser.add_argument("repo", metavar="REPO")
    parser.add_argument("--jobs", type=positive_integer, default=4)
    parser.add_argument("--timeout", type=positive_integer, default=600)
    parser.add_argument("--seconds", metavar="FILE",
                        help="also write each smoke and its duration to FILE, separated by a tab")
    args = parser.parse_args()
    for number in (signal.SIGINT, signal.SIGTERM):
        signal.signal(number, interrupt)
    logs = None
    try:
        env = os.environ.copy()
        local_vars = git_read(env, "rev-parse", "--local-env-vars")
        if local_vars.returncode:
            raise RuntimeError(f"cannot resolve Git environment: {git_reason(local_vars)}")
        for name in local_vars.stdout.splitlines():
            env.pop(name, None)
        repo, base, smokes = select_smokes(args.repo, env)
        records = known_reds(repo, base, env)
        logs = Path(tempfile.mkdtemp(prefix="batch-baseline-logs-"))
        results, seconds = collect_baseline(repo, base, smokes, env, args.jobs, args.timeout, logs)
        report = [
            f"Base commit: {base}",
            f"Jobs: {args.jobs}. Timeout: {args.timeout} seconds.",
            "| Existing smoke | Exit |",
            "|---|---:|",
        ]
        report.extend(f"| `{smoke}` | {results[smoke]} |" for smoke in smokes)
        if records is not None:
            report.extend(ownership_report(results, records))
        if interrupted is not None:
            return 128 + interrupted
        if args.seconds is not None:
            Path(args.seconds).write_text("".join(f"{smoke}\t{seconds[smoke]:.3f}\n" for smoke in smokes),
                                          encoding="utf-8")
        print("\n".join(report), flush=True)
        if any(results.values()):
            print(f"Red smoke output: {logs}", file=sys.stderr)
            logs = None
    except Exception as error:
        if interrupted is not None:
            return 128 + interrupted
        print(f"batch-baseline: {error}", file=sys.stderr)
        return 2 if isinstance(error, Refusal) else 1
    finally:
        if logs is not None:
            shutil.rmtree(logs)
    return 0


sys.exit(main())
PY
