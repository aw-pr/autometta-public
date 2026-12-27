#!/usr/bin/env bash
# Frozen contract for stage card 368. Three gaps in wake-up delivery: a notice
# a prompt hook has shown does not wake the same chat again, a message from
# another session is not the operator, and the wake state says whether each
# action notice still stands, who was told of it and what holds the rest.
#
# Everything runs the real broker, hook and command line against a temporary
# controller home. The clock is patched and only session_context's process
# lookup is replaced, so no socket, network or process table is needed.
#
# Usage: wake-delivery-gaps-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/368-wake-delivery-gaps.md
python3 -IB - "$root" "${1:-}" <<'PY'
import fcntl
import json
import os
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

root, only = Path(sys.argv[1]), sys.argv[2]
sys.path.insert(0, str(root / "scripts/lib"))
for name in ("AUTOMETTA_ESCALATIONS", "AUTOMETTA_ESCALATION_HOOK", "CLAUDECODE", "CODEX_THREAD_ID", "CLAUDE_PROJECT_DIR"):
    os.environ.pop(name, None)
import lifecycle_events
import wakeups

RUN = "run-20261220-120543"
DAY = 86400
WRAP = """
import runpy, sys
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import session_context
session_context.headless_ancestor = lambda: False
script = sys.argv[1] + "/scripts/" + sys.argv[2]
sys.argv = [script] + sys.argv[3:]
runpy.run_path(script, run_name="__main__")
"""
case = "setup"


def fail(message):
    sys.exit(f"FAIL: 368-wake-delivery-gaps: {case}: {message}")


def need(ok, message):
    if not ok:
        fail(message)


def iso(at):
    return datetime.fromtimestamp(at, timezone.utc).isoformat()


class Fleet:
    """One subscriber repo and a controller home; `owners` are Claude chats unless told otherwise."""

    def __init__(self, folder, owners=("chat-a",), registered=-3600):
        self.now = int(time.time())
        self.home, self.repo = folder / "home", folder / "repo"
        os.environ.update(HOME=str(folder / "user"), AUTOMETTA_HOME=str(self.home),
                          PHAT_CONTROLLER_HOME=str(self.home), AUTOMETTA_WAKEUPS="1")
        for path in (folder / "user", self.home / "subscribers", self.home / "wakeups", self.repo / "state"):
            path.mkdir(parents=True)
        (self.home / "subscribers/repo.yaml").write_text(f'repo_path: "{self.repo}"\nenabled: true\n')
        self.stages = []
        self.queue()
        state = wakeups.initial()
        state["enabled"] = True
        self.save(state)
        for session in owners:
            self.own(str(self.repo), session, registered)

    def save(self, state):
        (self.home / "wakeups/state.json").write_text(json.dumps(state))

    def state(self):
        return json.loads((self.home / "wakeups/state.json").read_text())

    def edit(self, scope, **fields):
        state = self.state()
        state["owners"][scope].update(fields)
        self.save(state)

    def own(self, scope, session, registered=-3600, family="claude"):
        state = self.state()
        state["owners"][scope] = dict(family=family, session=session, socket=None, pid=None,
                                      registered_at=self.now + registered, expires_at=self.now + 40 * 3600, seen={},
                                      pending=None, error=None, last_sent=0, closed=False)
        self.save(state)

    def spend(self, *ages):
        state = self.state()
        state["attempts"] = [dict(at=self.now - age, scope="elsewhere", session="other", family="claude",
                                  batch=f"old-{age}", cards=[]) for age in ages]
        self.save(state)

    def queue(self):
        (self.repo / "state/state.yaml").write_text(json.dumps({"stages": self.stages}))

    def date(self, before, at):
        """Date the one event written since `before`."""
        new = [path for path in (self.home / "lifecycle-events").glob("*.json") if path not in before]
        need(len(new) == 1, f"the fixture wrote {len(new)} events, expected one")
        record = json.loads(new[0].read_text())
        record["created_at"] = iso(self.now + at)
        new[0].write_text(json.dumps(record))
        return record["id"]

    def events(self):
        return set((self.home / "lifecycle-events").glob("*.json"))

    def blocked(self, stage="01-a", run=RUN, at=-30):
        row = dict(id=stage, run_id=run, status="in_progress", started_at=iso(self.now - 7200),
                   verifier_started_at=iso(self.now - 5400))
        failed = dict(row, status="verifier_failed", blocked_at=iso(self.now + at))
        before = self.events()
        lifecycle_events.stage_changes(self.repo, {"stages": [row]}, {"stages": [failed]})
        self.stages.append(failed)
        self.queue()
        return self.date(before, at)

    def routine(self, stage="02-b", run=RUN, at=-30):
        before = self.events()
        lifecycle_events.emit(self.repo, "worker_started", stage, stage, summary="Worker started", evidence="log", run_id=run)
        return self.date(before, at)

    def halt(self, at=-30):
        budget = dict(halted=True, halted_at=iso(self.now + at), halt_reason="failure-cap")
        (self.repo / "state/budget.json").write_text(json.dumps(budget))
        before = self.events()
        lifecycle_events.emit(self.repo, "run_blocked", lifecycle_events.halt_episode(budget), wake_action=True,
                              summary="Run blocked: failure-cap", evidence="state/budget.json")
        return self.date(before, at)

    def fire(self, at=0, ready=True, native=AssertionError("native transport called")):
        """One broker pass at `now + at`; returns the attempts it added."""
        count = len(self.state()["attempts"])
        with patch.object(wakeups, "repos", return_value=[str(self.repo)]), \
             patch.object(wakeups.time, "time", return_value=self.now + at), \
             patch.object(wakeups, "native_queue", side_effect=native):
            wakeups.flush(lambda owner: ready)
        attempts = self.state()["attempts"]
        return attempts[count:] if len(attempts) > count else []

    def python(self, script, *args, payload):
        payload = dict(dict(cwd=str(self.repo), hook_event_name="UserPromptSubmit"), **payload)
        return subprocess.run([sys.executable, "-c", WRAP, str(root), script, *args], cwd=self.repo,
                              input=json.dumps(payload), capture_output=True, text=True, timeout=60)

    def prompt(self, session, text, family="claude"):
        done = self.python("lib/wakeups.py", "hook", family, payload=dict(session_id=session, prompt=text))
        need(done.returncode == 0, f"the prompt hook exited {done.returncode}")

    def show(self, session):
        """Run the installed context hook; returns what it put in front of the chat."""
        done = self.python("hooks/escalation-context.py", "claude", payload=dict(session_id=session, prompt="status?"))
        need(done.returncode == 0, f"the context hook exited {done.returncode}")
        return json.loads(done.stdout)["hookSpecificOutput"]["additionalContext"] if done.stdout.strip() else ""

    def cli(self, *args):
        return subprocess.run([str(root / "scripts/wakeups.sh"), *args], cwd=self.repo, capture_output=True, text=True, timeout=60)

    def status(self):
        done = self.cli("status")
        need(done.returncode == 0, "status exited non-zero")
        return json.loads(done.stdout)

    def decision(self, event):
        rows = self.status().get("decisions")
        need(isinstance(rows, dict), "status has no decisions")
        need(event in rows, "no decision was recorded for the action notice")
        return rows[event]

    def told(self, event):
        """Who was told, as sorted (session, outcome) pairs."""
        return sorted((item["session"], item["outcome"]) for item in self.decision(event)["deliveries"])

    def undelivered(self):
        return [item["id"] for item in self.status()["undelivered_actions"]]

    def claim(self, session, batch):
        """Let the real Claude waiter take the wake just reserved for `session`."""
        state = self.state()
        for owner in state["owners"].values():
            if owner["session"] == session:
                owner["pending"]["created_at"] = int(time.time())
        self.save(state)
        done = self.python("lib/wakeups.py", "wait", "claude", payload=dict(session_id=session, hook_event_name="Stop"))
        need(done.returncode == 2 and batch in done.stderr, "control: the waiter did not claim the wake")


def hook_shown(new):
    fleet = new()
    fleet.blocked()
    need(len(fleet.fire()) == 1, "control: an action the hook has not shown no longer wakes its chat")
    for kind in ("blocked", "routine"):
        fleet = new()
        event = getattr(fleet, kind)()
        need(event in fleet.show("chat-a"), f"control: the hook did not show the {kind} notice")
        need(not fleet.fire(), f"a {kind} notice the hook had shown woke the same chat")
        if kind == "blocked":
            need(not fleet.fire(1200), "an action the hook had shown woke the same chat 20 minutes later")
            need(not fleet.fire(DAY), "an action the hook had shown woke the same chat a day later")
    fleet = new()
    event = fleet.blocked()
    need(event in fleet.show("chat-b"), "control: the hook did not show the other chat the notice")
    need([row["session"] for row in fleet.fire()] == ["chat-a"], "a notice shown to another chat was withheld from the owner")
    fleet = new()
    fleet.own("fleet", "chat-f")
    event = fleet.blocked()
    need(event in fleet.show("chat-a"), "control: the hook did not show the notice")
    fleet.edit(str(fleet.repo), error="fixture")
    need([row["session"] for row in fleet.fire()] == ["chat-f"], "a notice shown to a chat that then latched no longer reaches the fleet owner")
    fleet = new()
    stages = [f"{number:02}-card" for number in range(12)]
    for number, stage in enumerate(stages):
        fleet.routine(stage, at=-60 + number)
    text = fleet.show("chat-a")
    hidden = [stage for stage in stages if stage not in text]
    need(len(hidden) == 2, f"control: the hook left out {len(hidden)} notices, expected two")
    added = fleet.fire()
    need(len(added) == 1, "notices the hook left out no longer wake the chat")
    need(sorted(json.loads(card)[1] for card in added[0]["cards"]) == hidden, "the wake does not carry exactly the notices the hook left out")
    fleet = new()
    event = fleet.blocked()
    with (fleet.home / "wakeups/state.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        need(event in fleet.show("chat-a"), "a busy wake lock stopped the hook from showing a notice")
    fleet = new()
    (fleet.home / "wakeups/state.json").unlink()
    event = fleet.blocked()
    need(event in fleet.show("chat-a"), "with no wake state the hook showed nothing")
    need(not (fleet.home / "wakeups/state.json").exists(), "the hook created a wake state")


def peer_prompt(new):
    peer = ('Another Claude session sent a message:\n<cross-session-message from="uds:/tmp/cc-socks/1.sock" '
            'from-name="other">\nFor information.\n</cross-session-message>')
    agent = 'Another Claude session sent a message:\n<agent-message from="ac0b47239e690d1e8">\nDone.\n</agent-message>'
    for text in (peer, agent):
        fleet = new()
        scope = str(fleet.repo)
        fleet.edit(scope, expires_at=fleet.now + 600)
        fleet.prompt("chat-a", text)
        need(fleet.state()["owners"][scope]["expires_at"] == fleet.now + 600, "a message from another session renewed a live lease")
        fleet.edit(scope, expires_at=fleet.now - 600)
        fleet.prompt("chat-a", text)
        need(fleet.state()["owners"][scope]["expires_at"] == fleet.now - 600, "a message from another session revived a lapsed lease")
        fleet = new(owners=())
        fleet.prompt("chat-a", text)
        need(not fleet.state()["owners"], "a message from another session registered a chat")
    for text in ("Another Claude session sent a message: what should I do with it?", "What does this mean?\n" + peer):
        fleet = new()
        fleet.edit(str(fleet.repo), expires_at=fleet.now - 600)
        fleet.prompt("chat-a", text)
        need(fleet.state()["owners"][str(fleet.repo)]["expires_at"] > fleet.now + 47 * 3600, "a human prompt that quotes a session message no longer renews")


def decisions(new):
    def row(fleet, event, **expected):
        found = fleet.decision(event)
        for key, value in expected.items():
            need(found.get(key) == value, f"{key} is {found.get(key)!r}, expected {value!r}")
        return found

    def waits(reason, prepare=None, at=0, ready=True, event_at=-30, **kwargs):
        fleet = new(**kwargs)
        event = fleet.blocked(at=event_at)
        if prepare:
            prepare(fleet)
        need(not fleet.fire(at, ready), f"control: a wake was reserved despite {reason}")
        row(fleet, event, status="open", reason=reason, deliveries=[])
        return fleet, event

    def outstanding(fleet):
        fleet.edit(str(fleet.repo), pending=dict(id="b", status="queued", created_at=fleet.now - 60, message="m"))

    fleet, event = waits("no live owner", owners=())
    row(fleet, event, scope=None, session=None)
    waits("registered later", registered=-10)
    waits("delivery error latched", lambda f: f.edit(str(f.repo), error="fixture"))
    waits("outstanding batch", outstanding)
    waits("chat not listening", ready=False)
    waits("fleet cooldown", lambda f: f.spend(60))
    waits("chat cooldown", lambda f: f.edit(str(f.repo), last_sent=f.now - 60))
    waits("fleet hourly cap", lambda f: f.spend(*range(200, 200 + wakeups.HOURLY_CAP)))
    waits("fleet daily cap", lambda f: f.spend(*range(4000, 4000 + wakeups.DAILY_CAP)))
    waits("debounce", event_at=-3)

    def both(fleet):
        fleet.edit(str(fleet.repo), error="fixture")
        fleet.spend(60)
    waits("delivery error latched", both)

    # Held, then reserved, then claimed by the Claude waiter.
    fleet, event = waits("fleet hourly cap", lambda f: f.spend(*range(200, 200 + wakeups.HOURLY_CAP)))
    row(fleet, event, eligible_at=fleet.now, kind="stage_blocked", stage="01-a", repo=str(fleet.repo),
        scope=str(fleet.repo), family="claude", session="chat-a")
    need(fleet.undelivered() == [event], "status does not list a waiting action as undelivered")
    need(fleet.fire(3700), "control: a held action was not reserved once the hour had passed")
    batch = fleet.state()["attempts"][-1]["batch"]
    held = row(fleet, event, status="open", reason=None, eligible_at=fleet.now)
    need(held["deliveries"] == [dict(outcome="reserved", at=fleet.now + 3700, scope=str(fleet.repo), family="claude",
                                     session="chat-a", batch=batch)], f"the reservation is recorded as {held['deliveries']}")
    fleet.claim("chat-a", batch)
    need(fleet.told(event) == [("chat-a", "received")], "a claimed wake is not recorded as received")
    need(not fleet.undelivered(), "a received action is still listed as undelivered")

    # Codex: the marker prompt is the receipt; a refused native queue is a failure.
    fleet = new()
    fleet.edit(str(fleet.repo), family="codex")
    event = fleet.blocked()
    batch = fleet.fire(native=lambda *args, **kwargs: None)[0]["batch"]
    need(fleet.told(event) == [("chat-a", "reserved")], "a queued Codex wake is not recorded as reserved")
    fleet.prompt("chat-a", f"[AUTOMETTA_WAKE:{batch}] Autometta lifecycle update.", family="codex")
    need(fleet.told(event) == [("chat-a", "received")], "a Codex wake that arrived is not recorded as received")
    fleet = new()
    fleet.edit(str(fleet.repo), family="codex")
    event = fleet.blocked()
    fleet.fire(native=OSError("fixture"))
    need(fleet.told(event) == [("chat-a", "failed")] and fleet.undelivered() == [event],
         "a wake the native queue refused is not recorded as failed and undelivered")

    # One record per recipient: the first chat's outcome survives the fallback.
    fleet = new()
    fleet.own("fleet", "chat-f")
    event = fleet.blocked()
    fleet.show("chat-a")
    fleet.fire()
    row(fleet, event, status="open", reason=None)
    need(fleet.told(event) == [("chat-a", "hook")] and not fleet.undelivered(), "a notice the hook showed is not recorded as such")
    fleet.edit(str(fleet.repo), error="fixture")
    batch = fleet.fire(300)[0]["batch"]
    need(fleet.told(event) == [("chat-a", "hook"), ("chat-f", "reserved")], f"the fallback is recorded as {fleet.told(event)}")
    fleet.claim("chat-f", batch)
    fleet.fire(600)
    need(fleet.told(event) == [("chat-a", "hook"), ("chat-f", "received")], f"after the fallback arrived the row reads {fleet.told(event)}")

    # A reservation nobody claimed is released, and the next wake is a new record.
    fleet = new()
    event = fleet.blocked(at=-1100)
    first = fleet.fire(-1000)[0]["batch"]
    waiter = subprocess.Popen([sys.executable, "-c", WRAP, str(root), "lib/wakeups.py", "wait", "claude"], cwd=fleet.repo,
                              stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, text=True)
    try:
        waiter.stdin.write(json.dumps(dict(cwd=str(fleet.repo), session_id="chat-a", hook_event_name="Stop")))
        waiter.stdin.close()
        limit = time.time() + 30
        while fleet.state()["owners"][str(fleet.repo)]["pending"] and time.time() < limit:
            time.sleep(0.1)
    finally:
        waiter.kill()
        waiter.wait()
    need(fleet.state()["owners"][str(fleet.repo)]["pending"] is None, "control: the waiter did not release a stale reservation")
    need(fleet.told(event) == [("chat-a", "unclaimed")] and fleet.undelivered() == [event], "a released reservation is not recorded as unclaimed")
    second = fleet.fire()
    need(len(second) == 1 and second[0]["batch"] != first, "a released reservation was not offered again")
    fleet.fire(5)
    need([(item["batch"], item["outcome"]) for item in fleet.decision(event)["deliveries"]]
         == [(first, "unclaimed"), (second[0]["batch"], "reserved")], "the two wakes do not each keep a record of their own on a later pass")

    # Ended, out of time, or not knowable: three different things.
    fleet, event = waits("chat not listening", ready=False)
    fleet.fire(DAY + 1000, ready=False)
    row(fleet, event, status="expired", reason="chat not listening", deliveries=[])
    before = (fleet.home / "wakeups/state.json").read_bytes()
    need(fleet.undelivered() == [event], "status does not list an action that expired undelivered")
    need((fleet.home / "wakeups/state.json").read_bytes() == before, "status changed the state")

    fleet, event = waits("chat not listening", ready=False)
    fleet.stages[0].update(status="in_progress")
    fleet.queue()
    fleet.fire(300, ready=False)
    row(fleet, event, status="resolved", reason=None)
    need(not fleet.undelivered(), "an action that was dealt with is still listed as undelivered")

    for damage in ("{", '{"stages": "x"}', None, "twice", "integration"):
        fleet, event = waits("chat not listening", ready=False)
        path = fleet.repo / "state/state.yaml"
        if damage == "twice":
            damage = json.dumps({"stages": fleet.stages * 2})
        elif damage == "integration":
            damage = json.dumps({"stages": [dict(fleet.stages[0], integration="x")]})
        path.unlink() if damage is None else path.write_text(damage)
        need(not fleet.fire(300), "control: a wake was reserved from a queue nobody could read")
        row(fleet, event, status="unreadable", reason="state unreadable")
        need(fleet.undelivered() == [event], "an action whose queue cannot be read is not listed as undelivered")
        fleet.queue()
        need(fleet.fire(600), "control: the action did not wake once the queue was readable")
        row(fleet, event, status="open")
    fleet = new()
    event = fleet.halt()
    for damage in ("{", "[]", '{"halted": "yes"}'):
        (fleet.repo / "state/budget.json").write_text(damage)
        fleet.fire()
        row(fleet, event, status="unreadable", reason="state unreadable")
    (fleet.repo / "state/budget.json").write_text('{"halted": false}')
    fleet.fire(300)
    row(fleet, event, status="resolved")

    fleet = new()
    fleet.routine()
    fleet.fire(ready=False)
    need(not fleet.status().get("decisions"), "a routine notice was given a decision")

    # A damaged record is replaced and never costs a wake.
    for damage in ([], "x", {"a": 1, "b": {"deliveries": "x"}}, "own"):
        fleet = new()
        event = fleet.blocked()
        state = fleet.state()
        state["decisions"] = {event: {"status": "open"}} if damage == "own" else damage
        fleet.save(state)
        need(fleet.undelivered() == [], "status could not read past a malformed decisions value")
        need(len(fleet.fire()) == 1, "a malformed decisions value stopped a wake")
        need(list(fleet.status()["decisions"]) == [event] and fleet.told(event) == [("chat-a", "reserved")],
             "a malformed decisions value was not replaced")

    fleet = new()
    state = fleet.state()
    old = dict(kind="stage_blocked", repo=str(fleet.repo), stage="00-x", status="resolved", reason=None,
               scope=None, family=None, session=None, eligible_at=1, at=1, deliveries=[])
    state["decisions"] = {f"r{n}": dict(old, created_at=iso(fleet.now - 1000 + n)) for n in range(250)}
    state["decisions"]["ancient"] = dict(old, created_at=iso(fleet.now - 8 * DAY))
    fleet.save(state)
    event = fleet.blocked()
    fleet.fire(ready=False)
    rows = fleet.status()["decisions"]
    need(len(rows) == 200 and event in rows and "r249" in rows and "r0" not in rows, f"{len(rows)} decisions were kept, expected the newest 200")
    fleet = new()
    state = fleet.state()
    state["decisions"] = {"ancient": dict(old, created_at=iso(fleet.now - 8 * DAY))}
    fleet.save(state)
    fleet.fire(ready=False)
    need(not fleet.status()["decisions"], "a decision older than seven days was kept")


CASES = {"hook-shown": hook_shown, "peer-prompt": peer_prompt, "decisions": decisions}
if only and only not in CASES:
    fail(f"unknown case {only}")
for case, check in CASES.items():
    if only and only != case:
        continue
    with tempfile.TemporaryDirectory() as temp:
        made = []

        def new(**kwargs):
            folder = Path(temp).resolve() / str(len(made))
            made.append(folder)
            return Fleet(folder, **kwargs)
        check(new)
    print("PASS", case, flush=True)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 368 wake delivery gaps\n'
