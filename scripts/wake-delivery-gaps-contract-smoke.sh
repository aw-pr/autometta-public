#!/usr/bin/env bash
# Frozen contract for stage card 368. Four gaps in wake-up delivery: a notice a
# prompt hook has shown does not wake the same chat again, a run's events go to
# the chat registered for that run, a message from another session is not the
# operator, and the wake state says what became of each action notice.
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

RUN, OLD = "run-20261220-120543", "run-20261219-080000"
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

    def fire(self, at=0, ready=True):
        """One broker pass at `now + at`; returns the attempts it added."""
        count = len(self.state()["attempts"])
        with patch.object(wakeups, "repos", return_value=[str(self.repo)]), \
             patch.object(wakeups.time, "time", return_value=self.now + at), \
             patch.object(wakeups, "native_queue", side_effect=AssertionError("native transport called")):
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


def run_owner(new):
    def joined(**kwargs):
        fleet = new(**kwargs)
        fleet.stages = [dict(id="00-old", run_id=OLD, status="completed"), dict(id="00-new", run_id=RUN, status="pending")]
        fleet.queue()
        before = fleet.state()["owners"].get(str(fleet.repo))
        done = fleet.cli("enable", "claude", "--session", "chat-b", "--repo", str(fleet.repo), "--run", RUN)
        need(done.returncode == 0, f"enable --run exited {done.returncode}: {(done.stderr.strip().splitlines() or [''])[-1]}")
        need(fleet.state()["owners"].get(str(fleet.repo)) == before, "enable --run changed the repo's own slot")
        slots = [scope for scope, owner in fleet.state()["owners"].items() if owner["session"] == "chat-b"]
        need(len(slots) == 1, "enable --run did not register exactly one slot")
        fleet.edit(slots[0], registered_at=fleet.now - 3600)
        return fleet, slots[0]

    def woken(fleet):
        return [row["session"] for row in fleet.fire()]

    for kind in ("blocked", "routine", "halt"):
        fleet, _ = joined()
        getattr(fleet, kind)()
        need(woken(fleet) == ["chat-b"], f"a {kind} notice of the run did not go to the chat registered for it")
    for kind in ("blocked", "routine"):
        fleet, _ = joined()
        getattr(fleet, kind)(run=OLD)
        need(woken(fleet) == ["chat-a"], f"a {kind} notice of another run left the repo owner")
    fleet, slot = joined()
    fleet.stages.append(dict(id="09-next", run_id="run-20261221-000000", status="pending"))
    fleet.queue()
    fleet.halt()
    need(woken(fleet) == ["chat-a"], "a halt went to the chat of a run that is no longer the latest")
    for gone in (dict(expires_at=1), dict(closed=True)):
        fleet, slot = joined()
        fleet.edit(slot, **gone)
        fleet.blocked()
        need(woken(fleet) == ["chat-a"], "with the run's chat gone its action did not fall back to the repo owner")
    fleet, slot = joined(owners=())
    fleet.own("fleet", "chat-f")
    fleet.edit(slot, closed=True)
    fleet.blocked()
    need(woken(fleet) == ["chat-f"], "with neither owner live the action did not reach the fleet owner")
    fleet, slot = joined()
    fleet.own("fleet", "chat-f")
    fleet.edit(slot, error="fixture")
    fleet.blocked()
    need(woken(fleet) == ["chat-f"], "an action held by a latched run chat did not reach the fleet owner")

    fleet, slot = joined()
    before = fleet.state()
    for args in (("--repo", str(fleet.repo), "--run", "run-20260101-000000"), ("--fleet", "--run", RUN), ("--repo", str(fleet.repo), "--run", "latest")):
        need(fleet.cli("enable", "claude", "--session", "chat-c", *args).returncode != 0, f"enable {' '.join(args)} was accepted")
        need(fleet.state() == before, "a refused enable changed the state")
    fleet.prompt("chat-b", "carry on")
    need(fleet.state()["owners"][str(fleet.repo)]["session"] == "chat-a", "the run's chat took a repo slot that was still live")
    fleet.edit(str(fleet.repo), closed=True)
    fleet.prompt("chat-b", "carry on")
    need(fleet.state()["owners"][str(fleet.repo)]["session"] == "chat-b", "holding a run stopped a chat from taking the free repo slot")

    fleet, slot = joined()
    fleet.stages.append(dict(id="09-next", run_id="run-20261221-000000", status="pending"))
    fleet.queue()
    fleet.edit(slot, expires_at=1)
    done = fleet.cli("enable", "claude", "--session", "chat-c", "--repo", str(fleet.repo), "--run", "run-20261221-000000")
    need(done.returncode == 0 and slot not in fleet.state()["owners"], "a lapsed run slot was kept when the next run registered")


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
        row(fleet, event, outcome="waiting", reason=reason)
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

    fleet, event = waits("fleet hourly cap", lambda f: f.spend(*range(200, 200 + wakeups.HOURLY_CAP)))
    first = fleet.decision(event)
    need(first["eligible_at"] == fleet.now and first["kind"] == "stage_blocked" and first["stage"] == "01-a"
         and first["repo"] == str(fleet.repo) and first["session"] == "chat-a", "the row does not identify the notice, its chat and when it became eligible")
    need(fleet.fire(3700), "control: a held action was not reserved once the hour had passed")
    held = row(fleet, event, outcome="reserved", reason=None, eligible_at=fleet.now, batch=fleet.state()["attempts"][-1]["batch"])
    fleet.edit(str(fleet.repo), pending=dict(fleet.state()["owners"][str(fleet.repo)]["pending"], created_at=int(time.time())))
    done = fleet.python("lib/wakeups.py", "wait", "claude", payload=dict(session_id="chat-a", hook_event_name="Stop"))
    need(done.returncode == 2 and held["batch"] in done.stderr, "control: the waiter did not claim the wake")
    row(fleet, event, outcome="received", batch=held["batch"])

    fleet = new()
    fleet.edit(str(fleet.repo), family="codex", pending=dict(id="cafe", status="queued", created_at=fleet.now, message="m"))
    event = fleet.blocked()
    state = fleet.state()
    state["attempts"] = [dict(at=fleet.now, scope=str(fleet.repo), session="chat-a", family="codex", batch="cafe",
                              cards=[], event_ids=[event], **{"class": "action"})]
    state["seen_actions"] = {event: fleet.now}
    fleet.save(state)
    fleet.fire(5)
    row(fleet, event, outcome="reserved", batch="cafe")
    fleet.prompt("chat-a", "[AUTOMETTA_WAKE:cafe] Autometta lifecycle update.", family="codex")
    row(fleet, event, outcome="received")

    fleet, event = waits("chat not listening", ready=False)
    need([item["id"] for item in fleet.status()["undelivered_actions"]] == [event], "status does not list a waiting action as undelivered")
    fleet.fire(DAY + 1000, ready=False)
    row(fleet, event, outcome="expired", reason="chat not listening")
    before = (fleet.home / "wakeups/state.json").read_bytes()
    need([(item["id"], item["outcome"]) for item in fleet.status()["undelivered_actions"]] == [(event, "expired")],
         "status does not list an action that expired undelivered")
    need((fleet.home / "wakeups/state.json").read_bytes() == before, "status changed the state")

    fleet = new()
    event = fleet.blocked()
    need(fleet.fire(), "control: no wake was reserved")
    fleet.fire(DAY + 1000)
    row(fleet, event, outcome="expired")

    fleet, event = waits("chat not listening", ready=False)
    fleet.stages[0].update(status="in_progress")
    fleet.queue()
    fleet.fire(300, ready=False)
    row(fleet, event, outcome="resolved")
    need(not fleet.status()["undelivered_actions"], "an action that was dealt with is still listed as undelivered")

    fleet = new()
    event = fleet.blocked()
    fleet.show("chat-a")
    fleet.fire()
    row(fleet, event, outcome="hook")

    fleet = new()
    fleet.routine()
    fleet.fire(ready=False)
    need(not fleet.status().get("decisions"), "a routine notice was given a decision")

    fleet = new()
    state = fleet.state()
    old = dict(kind="stage_blocked", repo=str(fleet.repo), stage="00-x", outcome="received", eligible_at=1, at=1)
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


CASES = {"hook-shown": hook_shown, "run-owner": run_owner, "peer-prompt": peer_prompt, "decisions": decisions}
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
