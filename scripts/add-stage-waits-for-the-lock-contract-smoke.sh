#!/usr/bin/env bash
# Frozen contract for stage card 405. `add-stage.sh` waits a bounded time for
# the repository lock, then refuses as it did before.
#
# Usage: add-stage-waits-for-the-lock-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/405-add-stage-waits-for-the-lock.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time

root = Path(sys.argv[1])
STAGE = "01-first"
WAIT = "AUTOMETTA_ADD_STAGE_LOCK_WAIT_SECONDS"
REFUSAL = f"cannot queue {STAGE}: repository is locked; retry after the lock clears"
NOTICE = "waiting up to {} seconds for the repository lock"
SLACK = 40  # room for a busy host


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def card_text(digest="a"):
    return ("# Stage card 01\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
            "- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n- **Dispatch:** serial\n\n"
            "## Contract test\n\n- **Test file:** `scripts/fixture-smoke.sh`\n"
            f"- **Assertions digest:** `sha256:{digest * 64}`\n")


class Subscriber:
    def __init__(self, work, wait=None):
        self.repo, self.home = work / "repo", work / "controller"
        for path in (self.repo / "stage-cards", self.repo / "state", self.home / "escalations", work / "home"):
            path.mkdir(parents=True)
        self.env = dict(PATH=os.environ["PATH"], HOME=str(work / "home"), TMPDIR=str(work),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(self.home / "escalations"), AUTOMETTA_NOTIFY="0",
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        if wait is not None:
            self.env[WAIT] = wait
        self.yaml = self.repo / "state/state.yaml"
        self.yaml.write_text("version: 1\ncurrent_stage: null\nstages: []\n")
        self.card = self.repo / f"stage-cards/{STAGE}.md"
        self.card.write_text(card_text())
        subprocess.run(["git", "init", "-q", "-b", "dev", str(self.repo)], env=self.env, check=True)
        self.lock = self.repo / "state/.tick.lock"
        self.log = work / "stderr"

    def hold(self, pid=None):
        self.lock.mkdir()
        (self.lock / "pid").write_text(f"{pid or os.getpid()}\n")

    def start(self, *before):
        self.began = time.monotonic()
        with open(self.log, "w") as log:
            return subprocess.Popen([str(root / "scripts/add-stage.sh"), *before, str(self.repo), str(self.card)],
                                    env=self.env, cwd=self.repo, stdin=subprocess.DEVNULL,
                                    stdout=log, stderr=log)

    def finish(self, process, timeout=180):
        try:
            code = process.wait(timeout)
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
        return code, time.monotonic() - self.began, self.log.read_text().splitlines()

    def add(self, *before):
        return self.finish(self.start(*before))

    def until_waiting(self, process, seconds):
        """Reachability: the command has met the held lock and is waiting."""
        deadline = time.monotonic() + SLACK
        while NOTICE.format(seconds) not in self.log.read_text().splitlines():
            require(process.poll() is None, f"add-stage exited {process.returncode} on a held lock: {self.log.read_text().strip()[-200:]}")
            require(time.monotonic() < deadline, "add-stage never said that it is waiting")
            time.sleep(0.1)

    def rows(self):
        return json.loads(subprocess.check_output(["yq", "-o=json", ".stages", str(self.yaml)], env=self.env))

    def refused(self, label, code, lines, before):
        require(code == 1, f"{label}: add-stage exited {code}, not 1")
        require(lines[-1:] == [REFUSAL], f"{label}: the last line is {lines[-1:]}")
        require(self.yaml.read_bytes() == before, f"{label}: the refusal changed the state file")
        require(self.lock.is_dir() and (self.lock / "pid").read_text() == f"{os.getpid()}\n",
                f"{label}: the holder's lock is gone or changed")


def case_waits(work):
    """With no setting, a lock that clears after a few seconds costs nothing."""
    s = Subscriber(work)
    s.hold()
    process = s.start()
    s.until_waiting(process, 60)
    time.sleep(4)
    shutil.rmtree(s.lock)
    code, _, lines = s.finish(process)
    require(code == 0 and f"added: {STAGE}" in lines, f"exit {code} after the lock cleared: {lines[-1:]}")
    require([row["id"] for row in s.rows()] == [STAGE], "the stage is not queued once")
    require(lines.count(NOTICE.format(60)) == 1, "the wait is not announced once")
    require(REFUSAL not in lines, "a refusal was printed before the card was queued")
    require(not s.lock.exists(), "add-stage left its lock behind")


def case_bounded(work):
    s = Subscriber(work, "3")
    s.hold()
    before = s.yaml.read_bytes()
    code, took, lines = s.add()
    s.refused("told to wait 3 seconds", code, lines, before)
    require(NOTICE.format(3) in lines, "the wait is not announced")
    require(2 <= took < SLACK, f"told to wait 3 seconds, add-stage refused after {took:.0f}")


def case_default(work):
    s = Subscriber(work)
    s.hold()
    before = s.yaml.read_bytes()
    code, took, lines = s.add()
    s.refused("no setting", code, lines, before)
    require(58 <= took < 60 + SLACK, f"with no setting add-stage refused after {took:.0f} seconds, not 60")


def case_zero(work):
    s = Subscriber(work, "0")
    s.hold()
    before = s.yaml.read_bytes()
    code, took, lines = s.add()
    s.refused("told not to wait", code, lines, before)
    require(took < SLACK and not any("waiting" in line for line in lines), "told not to wait, add-stage waited")


def case_invalid(work):
    for index, value in enumerate(("soon", "-1", "1.5", "5s")):
        s = Subscriber(work / str(index), value)
        before = s.yaml.read_bytes()
        code, _, lines = s.add()
        require(code == 1 and any(WAIT in line and value in line for line in lines), f"{value!r}: exit {code}: {lines[-1:]}")
        require(s.yaml.read_bytes() == before and not s.lock.exists(), f"{value!r}: something was queued or locked")


def case_card_read_after_the_wait(work):
    s = Subscriber(work, "60")
    s.hold()
    process = s.start()
    s.until_waiting(process, 60)
    s.card.write_text(card_text("b") + "\nEdited while add-stage waited.\n")
    shutil.rmtree(s.lock)
    code, _, lines = s.finish(process)
    require(code == 0 and f"added: {STAGE}" in lines, f"exit {code}: {lines[-1:]}")
    row = s.rows()[0]
    require(row["queued_card_sha256"] == hashlib.sha256(s.card.read_bytes()).hexdigest(),
            "the row holds the digest of the card as it was before the wait")
    require(row["queued_assertions_digest"] == "sha256:" + "b" * 64,
            "the row holds the assertions digest as it was before the wait")


def case_queued_by_another(work):
    s = Subscriber(work, "60")
    s.hold()
    process = s.start()
    s.until_waiting(process, 60)
    s.yaml.write_text(f"version: 1\ncurrent_stage: null\nstages:\n  - id: {STAGE}\n    status: pending\n")
    before = s.yaml.read_bytes()
    shutil.rmtree(s.lock)
    code, _, lines = s.finish(process)
    require(code == 0 and f"exists: {STAGE}" in lines, f"exit {code}: {lines[-1:]}")
    require(s.yaml.read_bytes() == before, "a stage queued during the wait was queued again")


def case_interrupted(work):
    s = Subscriber(work, "60")
    s.hold()
    before = s.yaml.read_bytes()
    process = s.start()
    s.until_waiting(process, 60)
    process.send_signal(signal.SIGTERM)
    code, _, _ = s.finish(process)
    require(code != 0, "an interrupted wait exited 0")
    require((s.lock / "pid").exists() and (s.lock / "pid").read_text() == f"{os.getpid()}\n",
            "an interrupted wait removed or changed the holder's lock")
    require(s.yaml.read_bytes() == before, "an interrupted wait changed the state file")


def case_controls(work):
    """Nothing to wait for: a free lock, a dead holder, and the controller's own lock."""
    s = Subscriber(work / "free")
    code, took, lines = s.add()
    require(code == 0 and f"added: {STAGE}" in lines and took < SLACK, f"free: exit {code} after {took:.0f}: {lines[-1:]}")
    require(not any("waiting" in line for line in lines), "free: a wait was announced")
    s = Subscriber(work / "dead")
    s.hold(2147483647)
    code, took, lines = s.add()
    require(code == 0 and f"added: {STAGE}" in lines and took < SLACK, f"dead: exit {code} after {took:.0f}: {lines[-1:]}")
    require(not any("waiting" in line for line in lines), "dead: a wait was announced")
    s = Subscriber(work / "controller-lock")
    s.hold()
    code, _, lines = s.add("--locked")
    require(code == 0 and f"added: {STAGE}" in lines, f"--locked: exit {code}: {lines[-1:]}")
    require((s.lock / "pid").exists(), "--locked: the controller's lock was released")
    code, _, lines = s.add("--locked")
    require(code == 10, f"--locked duplicate: exit {code}, not 10")
    s = Subscriber(work / "not-the-holder")
    s.hold(os.getppid())
    before = s.yaml.read_bytes()
    code, took, lines = s.add("--locked")
    require(code == 1 and "parent does not hold the repository lock" in lines[-1] and took < SLACK,
            f"--locked without the lock: exit {code} after {took:.0f}: {lines[-1:]}")
    require(s.yaml.read_bytes() == before, "--locked without the lock changed the state file")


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
    except (AssertionError, OSError, ValueError, KeyError, IndexError, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 405-add-stage-waits-for-the-lock: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 405-add-stage-waits-for-the-lock\n'
