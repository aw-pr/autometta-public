#!/usr/bin/env bash
# Usage: card-test-group-teardown-contract-smoke.sh [case]
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/380-card-test-group-teardown.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-}" <<'PY'
from pathlib import Path
import shlex
import signal
import sys
import time

# Reuse the frozen stage 248 subscriber, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

STAGE = "380-card-test-group-teardown"
DENIED = "Operation not permitted"

# Exits with a zombie as the only member of its group. The zombie's parent is in
# a second group and reaps it later, so macOS refuses a signal until then.
GONE = '''import os, sys, time
group = os.getpgrp()
ready, tell = os.pipe()
if os.fork() == 0:
    os.setpgid(0, 0)
    child = os.fork()
    if child == 0:
        os.setpgid(0, group)
        os.write(tell, b"x")
        os._exit(0)
    time.sleep(1.5)
    os.waitpid(child, 0)
    os._exit(0)
os.read(ready, 1)
time.sleep(0.1)
os._exit(int(sys.argv[1]))
'''
# Registers its group for the fault below, then leaves a live member or stays.
LIVE = '''import os, subprocess, sys, time
with open(os.environ["GROUPS_FILE"], "a") as groups:
    groups.write(f"{os.getpgrp()}\\n")
if sys.argv[1] == "leave":
    child = subprocess.Popen(["sleep", "120"])
    with open(os.environ["MEMBERS_FILE"], "a") as members:
        members.write(f"{child.pid}\\n")
elif sys.argv[1] == "stay":
    time.sleep(120)
'''
# Runs card-test's own program with os.killpg wrapped, for registered groups only.
FAULT = '''import os, signal, sys, time
real, calls, mode = os.killpg, {}, os.environ["FAULT"]
def killpg(group, number):
    try:
        registered = str(group) in open(os.environ["GROUPS_FILE"]).read().split()
    except FileNotFoundError:
        registered = False
    if not registered:
        return real(group, number)
    calls[group] = calls.get(group, 0) + 1
    called = time.monotonic()
    result = "sent" if number == signal.SIGKILL else f"signal-{number}"
    try:
        if mode == "held" or mode == "brief" and calls[group] <= 2:
            raise PermissionError(1, "Operation not permitted")
        if mode == "absent":
            raise ProcessLookupError(3, "No such process")
        if mode == "late" and calls[group] == 1:
            os.kill(group, signal.SIGKILL)
            time.sleep(0.3)
        real(group, number)
    except OSError as error:
        result = type(error).__name__
        raise
    finally:
        with open(os.environ["CALLS_FILE"], "a") as log:
            log.write(f"{group} {result} {called}\\n")
os.killpg = killpg
program = sys.stdin.read()
if "autometta card-test" in program:
    open(os.environ["SHIM_FILE"], "w").close()
exec(compile(program, "card-test", "exec"))
'''


class Fixture(Subscriber):
    def __init__(self, work):
        super().__init__(work)
        self.groups, self.members, self.calls = work / "groups", work / "members", work / "calls"
        self.shim_used = work / "shim-used"
        (self.repo / "gone.py").write_text(GONE)
        (self.repo / "live.py").write_text(LIVE)
        bin_dir = work / "bin"
        bin_dir.mkdir()
        shim = bin_dir / "python3"
        shim.write_text('#!/bin/sh\nif [ -n "$FAULT" ] && [ "$1" = -I ] && [ "$2" = - ]; then\n'
                        f'  shift 2\n  exec {shlex.quote(sys.executable)} -I -c {shlex.quote(FAULT)} "$@"\nfi\n'
                        f'exec {shlex.quote(sys.executable)} "$@"\n')
        shim.chmod(0o700)
        self.env.update(PATH=f"{bin_dir}:{self.env['PATH']}", GROUPS_FILE=str(self.groups),
                        MEMBERS_FILE=str(self.members), CALLS_FILE=str(self.calls),
                        SHIM_FILE=str(self.shim_used))

    def replay(self, stage, *checks, fault="", timeout=30, seat=False):
        """Return the receipt rows of a card. Without a Codex seat each Check runs once."""
        path = self.card(stage, ("placeholder",))
        text = path.read_text()
        worker = "GPT-6.2 Sol <gpt-6-2-sol@local>"
        for old, new in ((worker, worker if seat else "Claude Opus 5.6 <claude-opus-5-6@local>"),
                         ("cross-family fixture.", "same-family fixture."),
                         ("- green: placeholder\n", "".join(f"- {check}\n" for check in checks))):
            require(text.count(old) == 1, f"fixture no longer holds {old!r}")
            text = text.replace(old, new)
        path.write_text(text)
        self.git("commit", "-qam", f"{stage} checks")
        self.env["FAULT"] = fault
        self.shim_used.unlink(missing_ok=True)
        self.run([root / "scripts/card-test.sh", self.repo, path, "--timeout", timeout])
        require(self.shim_used.exists() == bool(fault), "card-test's launch no longer meets the fault stand-in")
        receipt = json.loads((self.repo / f"state/card-tests/{stage}.json").read_text())
        rows = {row["check"]: row for row in receipt["results"]}
        require(status(rows, "lint") == "PASS", f"{stage} fails strict lint: {rows['lint']}")
        return rows

    def attempts(self, count):
        """The outcomes of each registered group's killpg calls, in order."""
        found, self.times = {}, {}
        for line in self.calls.read_text().splitlines() if self.calls.exists() else ():
            group, result, called = line.split()
            self.times.setdefault(group, []).append(float(called))
            found.setdefault(group, []).append(result)
        require(len(found) == count, f"the fault saw {len(found)} groups, not {count}")
        return list(found.values())

    def close(self):
        for path in (self.groups, self.members):
            for pid in path.read_text().split() if path.exists() else ():
                try:
                    os.kill(int(pid), signal.SIGKILL)
                except ProcessLookupError:
                    pass


def row(rows, check, want, *parts):
    require(status(rows, check) == want and all(part in rows[check]["reason"] for part in parts),
            f"{check}: wanted {want} with {parts}: {rows[check]}")


def dead(pid):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        try:
            os.kill(int(pid), 0)
        except ProcessLookupError:
            return True
        time.sleep(0.05)
    return False


def case_gone(s):
    rows = s.replay("10-gone", "green: python3 gone.py 0")
    row(rows, "check-1", "PASS", "exit 0")
    # In the sandbox seat the refusal was taken for a missing launcher, and every later row was lost.
    rows = s.replay("17-seat", "green: python3 gone.py 0", "green: true", seat=True)
    row(rows, "sandbox-check-1", "PASS", "exit 0")
    row(rows, "sandbox-check-2", "PASS", "exit 0")
    require("sandbox" not in rows, f"the launcher is reported unavailable: {rows.get('sandbox')}")


def case_failing(s):
    rows = s.replay("11-failing", "green: python3 gone.py 3", "red: python3 gone.py 3", "green: false")
    row(rows, "check-1", "FAIL", "expected green, exit 3")
    row(rows, "check-2", "PASS", "expected red, exit 3")
    row(rows, "check-3", "FAIL", "expected green, exit 1")
    require(DENIED not in str(rows), f"a gone group is still reported: {rows}")


def case_brief(s):
    # A refusal that clears must not lose the kill or the time-out.
    rows = s.replay("12-brief", "green: python3 live.py stay", fault="brief", timeout=10)
    row(rows, "check-1", "FAIL", "timed out after 10 seconds")
    require(s.attempts(1)[0][:3] == ["PermissionError", "PermissionError", "sent"], f"no kill: {s.attempts(1)}")
    require(dead(s.groups.read_text().split()[0]), "the timed out command is still running")


def case_late(s):
    # The timed out leader dies before the signal: card-test itself must reap it.
    rows = s.replay("13-late", "green: python3 live.py stay", fault="late", timeout=10)
    row(rows, "check-1", "FAIL", "timed out after 10 seconds")
    s.attempts(1)


def case_held(s):
    # A live member that refuses the signal is reported, without waiting for it to end.
    started = time.monotonic()
    rows = s.replay("14-held", "green: python3 live.py leave", "green: python3 live.py stay", "green: true",
                    fault="held", timeout=10)
    row(rows, "check-1", "FAIL", DENIED)
    row(rows, "check-2", "FAIL", DENIED)
    row(rows, "check-3", "PASS")
    require(time.monotonic() - started < 100, "card-test waited for a member it could not stop")
    s.attempts(2)
    for times in s.times.values():
        lasted = times[-1] - times[0]
        require(4.5 <= lasted <= 10, f"card-test gave up after {lasted:.1f} seconds, not about 5")
        require(10 <= len(times) <= 600, f"{len(times)} signals in {lasted:.1f} seconds is not a brief pause")
    require(not dead(s.members.read_text().split()[0]), "fixture: the member was not alive")


def case_held_seat(s):
    # The sandbox seat reports the same refusal as its launcher WARN.
    rows = s.replay("18-held-seat", "green: python3 live.py leave", fault="held", seat=True)
    row(rows, "check-1", "FAIL", DENIED)
    row(rows, "sandbox", "WARN", DENIED)
    s.attempts(2)


def case_absent(s):
    rows = s.replay("15-absent", "green: python3 live.py exit", fault="absent")
    row(rows, "check-1", "PASS", "exit 0")
    require(s.attempts(1) == [["ProcessLookupError"]], f"a missing group was signalled again: {s.attempts(1)}")


def case_sent(s):
    rows = s.replay("16-sent", "green: python3 live.py leave", fault="none")
    row(rows, "check-1", "PASS", "exit 0")
    require(s.attempts(1) == [["sent"]], f"the group was not signalled once: {s.attempts(1)}")
    require(dead(s.members.read_text().split()[0]), "a member left behind is still running")


cases = dict(gone=case_gone, failing=case_failing, brief=case_brief, late=case_late,
             held=case_held, held_seat=case_held_seat, absent=case_absent, sent=case_sent)
if only and only not in cases:
    sys.exit(f"FAIL: {STAGE}: unknown case: {only}")
for name, run_case in cases.items():
    if only and only != name:
        continue
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temp:
        subscriber = Fixture(Path(temp).resolve())
        try:
            run_case(subscriber)
        except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
            sys.exit(f"FAIL: {STAGE}: {name}: {err}")
        finally:
            subscriber.close()
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 380-card-test-group-teardown"
