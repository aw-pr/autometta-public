#!/usr/bin/env bash
# Frozen contract for stage card 491. The fleet picture still shows quota when
# both live provider reads use all the time the quota reader gives them. Runs
# the real reader against stand-in claude and codex commands. Offline. The
# both_slow case takes a little over a minute.
#
# Usage: fleet-watch-waits-for-both-reads-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/491-fleet-watch-waits-for-both-reads.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

root = Path(sys.argv[1])
READER_LIMIT, OTHER_LIMIT = 90, 60


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def at(offset):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + offset))


def program(path, body):
    path.write_text(f"#!{sys.executable} -I\n{body}")
    path.chmod(0o755)
    return str(path)


def environment(work):
    for name in ("home", "controller/log", "quota", "sessions", "bin"):
        (work / name).mkdir(parents=True)
    return dict(PATH=os.environ["PATH"], HOME=str(work / "home"), TMPDIR=str(work),
                AUTOMETTA_HOME=str(work / "controller"), PHAT_CONTROLLER_HOME=str(work / "controller"),
                AI_QUOTA_DIR=str(work / "quota"), AUTOMETTA_CODEX_SESSIONS=str(work / "sessions"))


def case_both_slow(work):
    """Claude uses its 45 seconds, Codex its 15 and the 2 it is given to stop. An hour-old Codex reading is left to show."""
    env = environment(work)
    calls = work / "calls"
    note = f"import os, signal, sys, time\nopen({str(calls)!r}, 'a').write(sys.argv[1] + '\\n')\n"
    env["AUTOMETTA_CLAUDE_BIN"] = program(work / "bin/claude", note + "time.sleep(300)\n")
    env["AUTOMETTA_CODEX_BIN"] = program(
        work / "bin/codex", "import signal\nsignal.signal(signal.SIGTERM, signal.SIG_IGN)\n" + note + "time.sleep(300)\n")
    # A low reading, then a timeout: the reader now gives Claude 45 seconds.
    (work / "quota/claude.json").write_text(json.dumps(dict(
        fetched_at=at(-3600), observed_at=at(-3600), source="fixture",
        windows=[dict(key="weekly", label="Weekly", utilization=20.0, resets_at=at(259200))])))
    (work / "quota/claude-live-backoff.json").write_text(json.dumps(dict(failed_at=at(-400), cause="timeout")))
    (work / "sessions/rollout-1.jsonl").write_text(json.dumps(dict(timestamp=at(-3600), rate_limits=dict(
        primary=dict(used_percent=37, window_minutes=10080, resets_at=time.time() + 259200)))) + "\n")
    started = time.monotonic()
    done = subprocess.run(["bash", str(root / "scripts/fleet-watch.sh"), "--json"], env=env, cwd=work,
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=200)
    took = time.monotonic() - started
    require(done.returncode == 0, f"fleet-watch exited {done.returncode}: {done.stderr.splitlines()[-1:]}")
    require(calls.read_text().split() == ["-p", "app-server"], f"fixture: the live reads were {calls.read_text().split()}")
    picture = json.loads(done.stdout)
    named = {signal["signal"] for signal in picture["signals"]}
    require("quota-unreadable" not in named, f"after {took:.0f} seconds the picture has no quota")
    require([(row["family"], row["used"]) for row in picture["quota"]] == [("codex", 37.0)], f"the quota is {picture['quota']}")
    require(took > 60, f"fixture: both reads ended in {took:.0f} seconds, so the old limit was never reached")


def case_limits(work):
    """The reader gets 90 seconds, and one that never ends is still given up. Every other command keeps 60."""
    probe = """
import json, subprocess, sys
sys.path.insert(0, sys.argv[1])
import fleet_watch
seen = []
def fake(argv, **kwargs):
    seen.append([any("quota-window.py" in str(part) for part in argv), kwargs.get("timeout")])
    raise subprocess.TimeoutExpired(argv, kwargs.get("timeout") or 0)
subprocess.run = fake
reading = fleet_watch.quota(None)
fleet_watch.admit_percent(fleet_watch.Path("/nonexistent"))
print(json.dumps([reading, seen]))
"""
    done = subprocess.run([sys.executable, "-IB", "-c", probe, str(root / "scripts/lib")], env=environment(work),
                          cwd=work, capture_output=True, text=True, timeout=60)
    require(done.returncode == 0, f"the probe failed: {done.stderr.splitlines()[-1:]}")
    reading, seen = json.loads(done.stdout)
    require(reading is None, f"a reader that never ends gave {reading}")
    require(seen == [[True, READER_LIMIT], [False, OTHER_LIMIT]], f"[is the reader, seconds] is {seen}")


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
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 491-fleet-watch-waits-for-both-reads: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 491-fleet-watch-waits-for-both-reads\n'
