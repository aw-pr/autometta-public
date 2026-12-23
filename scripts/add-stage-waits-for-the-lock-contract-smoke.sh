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
STALE = "stale tick lock for "
PATIENCE = 60  # how long to wait for an event that ends the case as soon as it comes
MARGIN = 5  # seconds a refusal may come after the limit, on the best of three runs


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
        self.log, self.out, self.sleeps = work / "stderr", work / "stdout", work / "sleeps"
        self.script = root / "scripts/add-stage.sh"
        # Every sleep is real and leaves a line, so "does not wait" needs no clock.
        (work / "bin").mkdir()
        (work / "bin/sleep").write_text(f'#!/bin/sh\necho "$*" >>"{self.sleeps}"\nexec "{shutil.which("sleep")}" "$@"\n')
        (work / "bin/sleep").chmod(0o755)
        self.env["PATH"] = f"{work / 'bin'}:{self.env['PATH']}"

    def hold(self, pid=None):
        self.lock.mkdir()
        (self.lock / "pid").write_text(f"{pid or os.getpid()}\n")

    def start(self, *before):
        self.sleeps.unlink(missing_ok=True)
        with open(self.log, "w") as log, open(self.out, "w") as out:
            return subprocess.Popen([str(self.script), *before, str(self.repo), str(self.card)],
                                    env=self.env, cwd=self.repo, stdin=subprocess.DEVNULL,
                                    stdout=out, stderr=log)

    def finish(self, process, timeout=180):
        """The exit code and the lines on stderr. The waiting notice belongs there."""
        try:
            code = process.wait(timeout)
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
        require("waiting" not in self.out.read_text(), "the waiting notice is on stdout")
        return code, self.log.read_text().splitlines()

    def add(self, *before):
        return self.finish(self.start(*before))

    def until_waiting(self, process, seconds):
        """Reachability: the command has met the held lock and is waiting."""
        deadline = time.monotonic() + PATIENCE
        while NOTICE.format(seconds) not in self.log.read_text().splitlines():
            require(process.poll() is None, f"add-stage exited {process.returncode} on a held lock: {self.log.read_text().splitlines()[-1:]}")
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


def did_not_wait(s, label, lines):
    require(not any("waiting" in line for line in lines), f"{label}: a wait was announced")
    require(not s.sleeps.exists(), f"{label}: add-stage slept")


def case_waits(work):
    """With no setting, a lock that clears after a few seconds costs nothing."""
    s = Subscriber(work)
    s.hold()
    process = s.start()
    s.until_waiting(process, 60)
    time.sleep(4)
    shutil.rmtree(s.lock)
    code, lines = s.finish(process)
    require(code == 0 and f"added: {STAGE}" in lines, f"exit {code} after the lock cleared: {lines[-1:]}")
    require([row["id"] for row in s.rows()] == [STAGE], "the stage is not queued once")
    require(lines.count(NOTICE.format(60)) == 1, "the wait is not announced once")
    require(REFUSAL not in lines, "a refusal was printed before the card was queued")
    require(not s.lock.exists(), "add-stage left its lock behind")


def case_bounded(work):
    """Timed between two writes to stderr, the notice and the refusal, so neither
    a slow start nor a slow test counts. A late run is taken again, because a
    busy host only ever adds time. An early one fails at once: SECONDS counts
    whole seconds, so a wait may be up to one second short."""
    for limit in (3, 8):
        for attempt in range(3):
            s = Subscriber(work / f"{limit}-{attempt}", str(limit))
            s.hold()
            before = s.yaml.read_bytes()
            process = s.start()
            s.until_waiting(process, limit)
            began = s.log.stat().st_mtime
            seen_in_time = REFUSAL not in s.log.read_text()
            code, lines = s.finish(process)
            took = s.log.stat().st_mtime - began
            s.refused(f"told to wait {limit} seconds", code, lines, before)
            require(lines.count(NOTICE.format(limit)) == 1, "the wait is not announced once")
            if not seen_in_time:
                continue
            require(took >= limit - 1.1, f"told to wait {limit} seconds, add-stage refused after {took:.1f}")
            if took <= limit + MARGIN:
                break
        else:
            raise AssertionError(f"told to wait {limit} seconds, add-stage came in late or unseen, last after {took:.1f}, in each of three runs")


def case_zero(work):
    for value in ("0", "00"):
        s = Subscriber(work / value, value)
        s.hold()
        before = s.yaml.read_bytes()
        code, lines = s.add()
        s.refused(f"{value}: told not to wait", code, lines, before)
        did_not_wait(s, f"{value}: told not to wait", lines)


def case_setting(work):
    """What each accepted form means, read from the notice."""
    for index, (value, seconds) in enumerate((("", 60), ("08", 8), ("0010", 10), ("3600", 3600))):
        s = Subscriber(work / str(index), value)
        s.hold()
        process = s.start()
        s.until_waiting(process, seconds)
        shutil.rmtree(s.lock)
        code, lines = s.finish(process)
        require(code == 0 and f"added: {STAGE}" in lines, f"{value!r}: exit {code}: {lines[-1:]}")


def case_invalid(work):
    """Refused before the lock is asked for: the lock helper records its calls.
    The last value is 1 in 64-bit arithmetic that wraps."""
    tree = work / "tree"
    for part in ("scripts", "schemas", "templates"):
        shutil.copytree(root / part, tree / part, symlinks=True)
    calls = work / "calls"
    with open(tree / "scripts/subscribers.sh", "a") as helper:
        helper.write(f'\neval "real_$(declare -f acquire_repo_lock)"\n'
                     f'acquire_repo_lock() {{ echo asked >>"{calls}"; real_acquire_repo_lock "$@"; }}\n')
    s = Subscriber(work / "valid", "5")
    s.script = tree / "scripts/add-stage.sh"
    code, lines = s.add()
    require(code == 0 and calls.exists(), f"fixture: the recording helper is not used: exit {code}: {lines[-1:]}")
    calls.unlink()
    for index, value in enumerate(("soon", "-1", "1.5", "5s", " 5", "3601", str(2 ** 64 + 1))):
        for mode in ((), ("--locked",)):
            label = f"{value!r} {' '.join(mode)}".strip()
            s = Subscriber(work / f"{index}{len(mode)}", value)
            s.script = tree / "scripts/add-stage.sh"
            if mode:
                s.hold()
            before = s.yaml.read_bytes()
            code, lines = s.add(*mode)
            require(code == 1 and any(WAIT in line and value in line for line in lines), f"{label}: exit {code}: {lines[-1:]}")
            require(not calls.exists(), f"{label}: the lock was asked for first")
            require(s.yaml.read_bytes() == before and s.lock.exists() == bool(mode), f"{label}: something was queued, locked or unlocked")


def case_card_read_after_the_wait(work):
    s = Subscriber(work, "60")
    s.hold()
    process = s.start()
    s.until_waiting(process, 60)
    s.card.write_text(card_text("b") + "\nEdited while add-stage waited.\n")
    shutil.rmtree(s.lock)
    code, lines = s.finish(process)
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
    code, lines = s.finish(process)
    require(code == 0 and f"exists: {STAGE}" in lines, f"exit {code}: {lines[-1:]}")
    require(s.yaml.read_bytes() == before, "a stage queued during the wait was queued again")


def case_interrupted(work):
    s = Subscriber(work, "60")
    s.hold()
    before = s.yaml.read_bytes()
    process = s.start()
    s.until_waiting(process, 60)
    process.send_signal(signal.SIGTERM)
    code, _ = s.finish(process)
    require(code != 0, "an interrupted wait exited 0")
    require((s.lock / "pid").exists() and (s.lock / "pid").read_text() == f"{os.getpid()}\n",
            "an interrupted wait removed or changed the holder's lock")
    require(s.yaml.read_bytes() == before, "an interrupted wait changed the state file")


def case_controls(work):
    """Nothing to wait for: a free lock, a dead holder, and the controller's own lock."""
    s = Subscriber(work / "free")
    code, lines = s.add()
    require(code == 0 and f"added: {STAGE}" in lines, f"free: exit {code}: {lines[-1:]}")
    did_not_wait(s, "free", lines)
    s = Subscriber(work / "dead")
    s.hold(2147483647)
    code, lines = s.add()
    require(code == 0 and f"added: {STAGE}" in lines, f"dead: exit {code}: {lines[-1:]}")
    require(sum(line.startswith(STALE) for line in lines) == 1, "dead: the stale lock is not reported once as reclaimed")
    did_not_wait(s, "dead", lines)
    s = Subscriber(work / "controller-lock")
    s.hold()
    code, lines = s.add("--locked")
    require(code == 0 and f"added: {STAGE}" in lines, f"--locked: exit {code}: {lines[-1:]}")
    did_not_wait(s, "--locked", lines)
    require((s.lock / "pid").exists(), "--locked: the controller's lock was released")
    code, lines = s.add("--locked")
    require(code == 10, f"--locked duplicate: exit {code}, not 10")
    s = Subscriber(work / "not-the-holder")
    s.hold(os.getppid())
    before = s.yaml.read_bytes()
    code, lines = s.add("--locked")
    require(code == 1 and "parent does not hold the repository lock" in lines[-1], f"--locked without the lock: exit {code}: {lines[-1:]}")
    did_not_wait(s, "--locked without the lock", lines)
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
