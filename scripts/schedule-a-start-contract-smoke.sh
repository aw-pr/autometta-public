#!/usr/bin/env bash
# Frozen contract for stage card 411. `autometta schedule` sets or moves the
# time at which a repo's queued work starts. It never touches an operator hold
# and never shortens a pause that a provider or quota gate set.
#
# Usage: schedule-a-start-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/411-schedule-a-start.md
python3 -IB - "$root" "$@" <<'PY'
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

root = Path(sys.argv[1])
NOW = datetime.now(timezone.utc).replace(second=0, microsecond=0)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def said(done):
    return next(iter((done.stderr or done.stdout).splitlines()), "nothing")[:200]


def at(hours, seconds=None):
    """The --at text and the epoch of a time some hours from now."""
    when = NOW + timedelta(hours=hours, seconds=seconds or 0)
    return when.strftime("%Y-%m-%dT%H:%MZ" if seconds is None else "%Y-%m-%dT%H:%M:%SZ"), int(when.timestamp())


def full(epoch):
    return datetime.fromtimestamp(epoch, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class Repo:
    def __init__(self, work):
        self.home, self.repo = work / "controller", work / "repos/fixture"
        for path in (self.home / "subscribers", self.home / "escalations", self.repo / "state", work / "home"):
            path.mkdir(parents=True)
        (self.home / "subscribers/registered.yaml").write_text(f'repo_path: "{self.repo}"\nenabled: true\n')
        self.budget = self.repo / "state/budget.json"
        self.env = dict(PATH=os.environ["PATH"], HOME=str(work / "home"), TMPDIR=str(work), AUTOMETTA_ROOT=str(root),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home), AUTOMETTA_NOTIFY="0",
                        AUTOMETTA_WAKEUPS="0", AUTOMETTA_ESCALATIONS=str(self.home / "escalations"))
        self.write(version=1, token_cap_total=1000, tokens_spent=10, clock_tick_cap=100, clock_ticks_used=4,
                   consecutive_failure_cap=3, consecutive_failures=1, halted=False, window_started_at=NOW.strftime("%Y-%m-%d"))

    def write(self, **fields):
        self.budget.write_text(json.dumps(fields) + "\n")

    def read(self):
        return json.loads(self.budget.read_text())

    def update(self, **fields):
        self.write(**{**self.read(), **fields})

    def run(self, *argv, env=None):
        return subprocess.run([str(a) for a in argv], cwd=self.repo.parent, env=env or self.env, text=True,
                              stdin=subprocess.DEVNULL, capture_output=True, timeout=120)

    def schedule(self, *argv, repo=None, env=None):
        return self.run(root / "bin/autometta", "schedule", repo or self.repo, *argv, env=env)

    def sourced(self, script):
        """Run the harness's own budget functions on this repo."""
        done = self.run("bash", "-c", 'source "$1/scripts/budget.sh"; repo="$2"; ' + script, "budget", root, self.repo)
        require(done.returncode == 0, f"fixture: {script}: {done.stderr[-200:]}")
        return done.stdout.strip()

    def notices(self, kind="dispatch_paused"):
        found = self.run(sys.executable, "-B", "-c", "import json, sys\nsys.path.insert(0, sys.argv[1])\n"
                         "from lifecycle_events import records\nprint(json.dumps(records([sys.argv[2]])))",
                         root / "scripts/lib", self.repo)
        return [row for row in json.loads(found.stdout) if row["kind"] == kind]

    def accepted(self, label, when, *argv, reason="scheduled start", repo=None):
        """The start is `when`, announced once with that time, and nothing else moved."""
        text, epoch = when
        before, told = self.read(), {row["id"] for row in self.notices()}
        done = self.schedule("--at", text, *argv, repo=repo)
        require(done.returncode == 0, f"{label}: schedule exited {done.returncode}: {said(done)}")
        after = self.read()
        require(after.get("paused_until") == epoch, f"{label}: paused_until is {after.get('paused_until')}, not {epoch}")
        require(after["paused_reason"] == reason, f"{label}: paused_reason is {after['paused_reason']!r}, not {reason!r}")
        pause = after["dispatch_pause"]
        require((pause["until_epoch"], pause["window"], pause["reason"]) == (epoch, "scheduled", reason),
                f"{label}: the notice episode is {pause}")
        require(pause["id"] != (before.get("dispatch_pause") or {}).get("id"), f"{label}: the old notice episode was kept")
        for name in ("paused_until", "paused_reason", "dispatch_pause"):
            before.pop(name, None), after.pop(name)
        require(after == before, f"{label}: something else in the budget changed: {after}")
        new = [row for row in self.notices() if row["id"] not in told]
        require(len(new) == 1 and new[0]["until_epoch"] == epoch and new[0]["reason"] == reason and new[0]["window"] == "scheduled",
                f"{label}: the new notices are {new}")
        require(f"scheduled start: {full(epoch)}" in done.stdout.splitlines(), f"{label}: the output is {done.stdout!r}")
        require(not (self.repo / "state/.tick.lock").exists(), f"{label}: the lock was left behind")
        return done

    def refused(self, label, code, *argv, words=(), env=None, repo=None):
        before, told = self.budget.read_bytes() if self.budget.exists() else None, len(self.notices())
        done = self.schedule(*argv, env=env, repo=repo)
        require(done.returncode == code, f"{label}: exited {done.returncode}, not {code}: {said(done)}")
        require((self.budget.read_bytes() if self.budget.exists() else None) == before, f"{label}: the budget changed")
        require(len(self.notices()) == told, f"{label}: a refusal was announced")
        require("scheduled start:" not in done.stdout, f"{label}: a refusal was reported as done")
        for word in words:
            require(word in done.stderr, f"{label}: the reason lacks {word!r}: {said(done)}")


def case_set(work):
    r = Repo(work)
    r.accepted("a minute", at(5))
    r = Repo(work / "second")
    r.accepted("seconds, a reason and a registry name", at(6, 7), "--reason", "after the evening build",
               reason="scheduled start: after the evening build", repo="registered")
    r = Repo(work / "order")
    text, epoch = at(3)
    done = r.schedule("--reason", "quota reserve: claude 5-hour; resets at soon", "--at", text)
    require(done.returncode == 0 and r.read()["paused_until"] == epoch, f"options in the other order: {done.stderr!r}")
    require(r.read()["paused_reason"].startswith("scheduled start: "), "a reason can pass for a quota reserve pause, which the tick clears early")


def case_move(work):
    r = Repo(work)
    r.accepted("set", at(5))
    r.accepted("a day later", at(29))
    r.accepted("earlier", at(2))
    r.accepted("the same time with a reason", at(2), "--reason", "go", reason="scheduled start: go")
    require(len(r.notices()) == 4, f"{len(r.notices())} notices for four times")
    before = r.budget.read_bytes()
    done = r.schedule("--at", at(2)[0], "--reason", "go")
    require(done.returncode == 0 and f"scheduled start: {full(at(2)[1])}" in done.stdout, f"unchanged: {done.returncode} {done.stdout!r}")
    require(r.budget.read_bytes() == before and len(r.notices()) == 4, "a schedule with nothing to change wrote or announced something")
    r = Repo(work / "by-hand")
    r.sourced(f'budget_pause_until "$repo" {at(8)[1]} "set by a chat" false scheduled')
    r.accepted("a start that a chat set by hand", at(4))
    r = Repo(work / "moved-by-hand")
    for hours in (6, 8):
        r.sourced(f'budget_pause_until "$repo" {at(hours)[1]} "set by a chat" false scheduled')
    r.accepted("a start that a chat moved by hand", at(4))


def case_hold(work):
    stamp = full(at(-1)[1])
    base = dict(set_at=stamp, at=None, held_at=None, cause=None, pause_reason=None)
    for name, hold, words in (
            ("armed", dict(base, state="armed"), "armed for the next pause"),
            ("held", dict(base, state="held", held_at=stamp, cause="operator"), f"held since {stamp}"),
            ("cutoff to come", dict(base, state="scheduled", at=full(at(9)[1])), f"cutoff at {full(at(9)[1])}"),
            ("cutoff passed", dict(base, state="scheduled", at=stamp), f"held since {stamp}"),
            ("none", None, None)):
        r = Repo(work / name.replace(" ", "-"))
        if hold:
            r.update(operator_hold=hold)
        for label, when in (("set", at(5)), ("moved", at(7))):
            done = r.accepted(f"{name}, {label}", when)
            require((f"operator hold: {words}" in done.stdout) if hold else ("operator hold" not in done.stdout),
                    f"{name}, {label}: the output is {done.stdout!r}")
        require(r.read().get("operator_hold") == hold, f"{name}: the operator hold changed")


def case_limits(work):
    """A pause that a gate set is waited out, however the start is moved."""
    limit = at(4)[1]
    r = Repo(work / "refusal")
    r.sourced(f'budget_pause_until "$repo" {limit} "You have hit your session limit" true 5-hour')
    r.update(pause_windows=[dict(started_at=at(-1)[1], until=limit, reason="You have hit your session limit")])
    r.refused("before a provider limit ends", 1, "--at", at(3)[0], words=(full(limit),))
    r.accepted("after it ends", at(6))
    r.refused("moved back before it ends", 1, "--at", at(3)[0], words=(full(limit),))
    r.accepted("moved to its end", at(4))
    r = Repo(work / "reserve")
    r.sourced(f'budget_pause_until "$repo" {limit} "quota reserve: claude 5-hour; resets at {full(limit)}" true 5-hour')
    r.refused("before a quota reserve pause ends", 1, "--at", at(3)[0], words=(full(limit),))
    r.accepted("when it ends", at(4))
    r = Repo(work / "over")
    r.accepted("a start", at(5))
    r.sourced(f'budget_pause_until "$repo" {limit} "You have hit your weekly limit" true weekly')
    r.refused("before a limit that replaced a start", 1, "--at", at(3)[0], words=(full(limit),))
    r = Repo(work / "ledger")
    r.update(pause_windows=[dict(started_at=at(-1)[1], until=limit, reason="You have hit your session limit")])
    r.refused("before a recorded refusal ends", 1, "--at", at(3)[0], words=(full(limit),))
    r = Repo(work / "past")
    r.update(paused_until=at(-2)[1], paused_reason="an old limit",
             pause_windows=[dict(started_at=at(-3)[1], until=at(-2)[1], reason="an old limit")])
    r.accepted("limits that are over", at(1))


def case_covered(work):
    """A start that replaced a limit remembers when the limit ends."""
    limit = at(4)[1]
    quota = f'budget_pause_until "$repo" {limit} "quota reserve: claude 5-hour; resets at {full(limit)}" true 5-hour'
    r = Repo(work / "later")
    r.sourced(quota)
    r.accepted("a start after a quota pause", at(6))
    r.refused("moved before the quota pause ends", 1, "--at", at(3)[0], words=(full(limit),))
    r.accepted("moved later still", at(8))
    r.accepted("the same time with a reason", at(8), "--reason", "go", reason="scheduled start: go")
    r.refused("moved back after two moves", 1, "--at", at(3)[0], words=(full(limit),))
    r.accepted("moved to its end", at(4))
    r.refused("moved back from its end", 1, "--at", at(3)[0], words=(full(limit),))
    r = Repo(work / "same-end")
    r.accepted("a start", at(4))
    r.sourced(quota)
    r.refused("before a limit with the end of the start it replaced", 1, "--at", at(3)[0], words=(full(limit),))
    r.accepted("the time of both", at(4))
    r.refused("moved back from the time of both", 1, "--at", at(3)[0], words=(full(limit),))
    r = Repo(work / "two")
    r.sourced(quota)
    r.accepted("a start", at(6))
    r.sourced(f'budget_pause_until "$repo" {at(2)[1]} "You have hit your session limit" true 5-hour')
    r.refused("before the later of two limits", 1, "--at", at(3)[0], words=(full(limit),))
    r = Repo(work / "lifted")
    r.sourced(quota)
    r.accepted("a start", at(6))
    r.update(paused_until=None, paused_reason=None)
    r.accepted("no pause is active any more", at(3))
    r.accepted("moved earlier", at(2))


def case_schema(work):
    """The schema refuses undeclared fields, so it declares what is written."""
    schema = json.loads((root / "schemas/budget.json").read_text())["properties"]
    declared = schema.get("dispatch_pause", {}).get("properties", {})
    missing = {"id", "until_epoch", "window", "reason", "notified", "started"} - set(declared)
    require(not missing, f"dispatch_pause does not declare {sorted(missing)}")
    r = Repo(work)
    r.sourced(f'budget_pause_until "$repo" {at(4)[1]} "quota reserve: claude 5-hour; resets at soon" true 5-hour')
    r.accepted("a start after a quota pause", at(6))
    require(not set(r.read()) - set(schema), f"undeclared: {sorted(set(r.read()) - set(schema))}")
    extra = set(r.read()["dispatch_pause"]) - set(declared)
    require(not extra, f"undeclared in dispatch_pause: {sorted(extra)}")
    for name in ("paused_until", "paused_reason"):
        require("scheduled start" in schema[name]["description"] or "autometta schedule" in schema[name]["description"],
                f"{name} is still described as a provider limit only")


def case_starts(work):
    """The pause is the tick's own: it holds, survives a new day and ends."""
    r = Repo(work)
    r.accepted("a start tomorrow", at(26))
    r.update(window_started_at="2026-01-01")
    r.sourced('budget_ensure_window "$repo"')
    require(r.read()["window_started_at"] != "2026-01-01" and r.read()["paused_until"] == at(26)[1], "a new day dropped the start")
    active = 'if budget_pause_active "$repo" 2>/dev/null; then echo paused; else echo open; fi'
    require(r.sourced(active) == "paused", "dispatch is not paused before the start")
    when = int(time.time()) + 4
    done = r.schedule("--at", full(when))
    require(done.returncode == 0, f"a start in four seconds: {done.stderr!r}")
    require(r.sourced('budget_dispatch_started "$repo" 01-first worker') == "" and not r.notices("dispatch_resumed"), "resumed while paused")
    time.sleep(max(0, when - time.time()) + 1.1)
    require(r.sourced(active) == "open" and r.read()["paused_until"] is None, "the start did not end the pause")
    r.sourced('budget_dispatch_started "$repo" 01-first worker')
    require([row["stage"] for row in r.notices("dispatch_resumed")] == ["01-first"], "the first start after the pause was not announced")


def case_usage(work):
    r = Repo(work)
    good = at(5)[0]
    for argv in ((), ("--reason", "x"), ("--at",), ("--at", at(-1)[0]), ("--at", "22:00"), ("--at", good[:-1]),
                 ("--at", good[:-1] + "+01:00"), ("--at", "2099-02-30T10:00Z"), ("--at", good, "--at", good), ("--at", good, "extra"),
                 ("--at", good, "--reason"), ("--at", good, "--reason", " "), ("--at", good, "--reason", "a\nb"),
                 ("--at", good, "--reason", "a", "--reason", "b"), ("--at", good, "--now", "x")):
        r.refused(repr(argv), 2, *argv, words=("autometta schedule REPO --at UTC [--reason TEXT]",))
    done = r.run(root / "bin/autometta", "schedule")
    require(done.returncode == 2, f"schedule with no REPO exited {done.returncode}, not 2")


def case_unsaved(work):
    r = Repo(work)
    real = r.run("sh", "-c", "command -v mv").stdout.strip()
    shim = work / "bin"
    shim.mkdir()
    (shim / "mv").write_text(f'#!/bin/sh\ncase " $* " in *"/state/budget.json "*) echo "mv: no space" >&2; exit 1;; esac\nexec "{real}" "$@"\n')
    (shim / "mv").chmod(0o755)
    r.refused("the budget cannot be replaced", 1, "--at", at(5)[0], env=dict(r.env, PATH=f"{shim}:{r.env['PATH']}"))
    r.budget.write_text("{")
    r.refused("an unreadable budget", 1, "--at", at(5)[0], words=("budget",))
    r.budget.unlink()
    r.refused("no budget", 1, "--at", at(5)[0], words=("budget",))


def case_lock(work):
    r = Repo(work)
    lock = r.repo / "state/.tick.lock"
    lock.mkdir()
    (lock / "pid").write_text(f"{os.getpid()}\n")
    before = r.budget.read_bytes()
    waiting = subprocess.Popen([root / "bin/autometta", "schedule", r.repo, "--at", at(5)[0]], env=r.env, text=True,
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        time.sleep(3)
        require(waiting.poll() is None, f"schedule did not wait for the lock: exited {waiting.returncode}")
        require(r.budget.read_bytes() == before, "schedule wrote while another process held the lock")
        (lock / "pid").unlink()
        lock.rmdir()
        out, err = waiting.communicate(timeout=60)
    finally:
        if waiting.poll() is None:
            waiting.kill()
            waiting.communicate()
    require(waiting.returncode == 0 and r.read().get("paused_until") == at(5)[1], f"after the wait: {waiting.returncode} {err!r}")


def case_guide(work):
    text = subprocess.run([root / "bin/autometta", "--help"], capture_output=True, text=True, stdin=subprocess.DEVNULL).stdout
    require("  autometta schedule REPO --at UTC [--reason TEXT]" in text, "the usage text does not list schedule")
    manual = next((line for line in (root / "MANUAL.md").read_text().splitlines() if line.startswith("| `autometta schedule REPO --at UTC")), "")
    for words in ("move", "operator hold", "provider or quota pause", "registry name"):
        require(words in manual, f"the MANUAL.md row lacks {words!r}")
    docs = (root / "docs/tick-loop.md").read_text()
    passage = next((line for line in docs.splitlines() if line.startswith("**Scheduled start.**")), "")
    for words in ("autometta schedule REPO --at", "move", "operator_hold", "provider or quota pause", "a verifier included"):
        require(words in passage, f"the Scheduled start paragraph lacks {words!r}")
    require(any(line.startswith("| `autometta schedule REPO --at UTC") for line in docs.splitlines()), "the table of verbs has no row for schedule")
    notice = docs[docs.index("- A repo-scoped `dispatch_paused` notice"):]
    require("autometta schedule" in notice[:notice.index("\n- ")], "the dispatch_paused notice does not name the verb")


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
        print(f"FAIL: 411-schedule-a-start: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 411-schedule-a-start\n'
