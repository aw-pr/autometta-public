#!/usr/bin/env bash
# Frozen contract for stage card 379. A chat can register for one run beside the
# repo's own wake slot. The run's events go to it, and the fleet picture and the
# watcher skill count it as the owner of that run's work.
#
# Everything runs the real broker, hook, command line and fleet picture against a
# temporary controller home. The clock is patched and only session_context's
# process lookup is replaced, so no socket, network or process table is needed.
#
# Usage: wake-run-owner-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/379-wake-slot-for-a-run.md
python3 -IB - "$root" "${1:-}" <<'PY'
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
    sys.exit(f"FAIL: 379-wake-slot-for-a-run: {case}: {message}")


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

    def cli(self, *args):
        return subprocess.run([str(root / "scripts/wakeups.sh"), *args], cwd=self.repo, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)

    def status(self):
        done = self.cli("status")
        need(done.returncode == 0, "status exited non-zero")
        return json.loads(done.stdout)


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
        need(slots == [f"{fleet.repo}#{RUN}"], f"enable --run registered {slots}, expected the repo's path, # and the run id")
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
    fleet.own("fleet", "chat-f")
    fleet.edit(slot, error="fixture")
    fleet.routine()
    need(not woken(fleet), "a routine notice held by a latched run chat woke another chat")

    # A Codex chat in a run slot is woken through its own queue. Registering one
    # needs a live socket, which a sandbox cannot bind, so the family is set here.
    fleet, slot = joined()
    fleet.edit(slot, family="codex")
    fleet.blocked()
    sent = []
    fleet.fire(native=lambda owner, text: sent.append(owner["session"]))
    need(sent == ["chat-b"], f"a run's action was queued to {sent}, expected its Codex chat")
    batch = fleet.state()["owners"][slot]["pending"]["id"]
    fleet.prompt("chat-b", f"[AUTOMETTA_WAKE:{batch}] Autometta lifecycle update.", family="codex")
    need(fleet.state()["owners"][slot]["pending"] is None, "the marker prompt did not settle the run slot's wake")

    fleet, slot = joined()
    before = fleet.state()
    for args in (("--repo", str(fleet.repo), "--run", "run-20260101-000000"), ("--fleet", "--run", RUN), ("--repo", str(fleet.repo), "--run", "latest")):
        need(fleet.cli("enable", "claude", "--session", "chat-c", *args).returncode == 2, f"enable {' '.join(args)} was not refused as a usage error")
        need(fleet.state() == before, "a refused enable changed the state")
    for args in (("enable",), ("enable", "claude"), ("enable", "--session", "chat-c")):
        need(fleet.cli(*args, "--repo", str(fleet.repo), "--run", RUN).returncode == 2, f"{' '.join(args)} --run without a family and session was not refused as a usage error")
        need(fleet.state() == before, "an enable without a family and session changed the state")
    for command in ("disable", "status", "acknowledge", "flush", "hook", "wait", "limits", "renew", "release"):
        need(fleet.cli(command, "claude", "--session", "chat-b", "--run", RUN).returncode == 2, f"{command} --run was not refused as a usage error")
        need(fleet.state() == before, f"a refused {command} --run changed the state")
    fleet.prompt("chat-b", "carry on")
    need(fleet.state()["owners"][str(fleet.repo)]["session"] == "chat-a", "the run's chat took a repo slot that was still live")
    fleet.edit(str(fleet.repo), closed=True)
    fleet.prompt("chat-b", "carry on")
    need(fleet.state()["owners"][str(fleet.repo)]["session"] == "chat-b", "holding a run stopped a chat from taking the free repo slot")
    link = fleet.home / "link"
    link.symlink_to(fleet.repo)
    for args in (("--repo", str(link)), ()):
        fleet.edit(slot, session="chat-b")
        done = fleet.cli("enable", "claude", "--session", "chat-c", *args, "--run", RUN)
        need(done.returncode == 0 and set(fleet.state()["owners"]) == {str(fleet.repo), slot}
             and fleet.state()["owners"][slot]["session"] == "chat-c", "enable --run did not key the slot by the repo's resolved path")

    # Clean-up takes this repo's dead run slots, and never one that holds a wake.
    wake = dict(id="b", status="ready", created_at=int(time.time()) - 60, message="m")
    for fields, kept in ((dict(expires_at=1), False), (dict(closed=True), False), (dict(expires_at=1, pending=wake), True),
                         (dict(closed=True, pending=wake), True), (dict(), True)):
        fleet, slot = joined()
        fleet.stages.append(dict(id="09-next", run_id="run-20261221-000000", status="pending"))
        fleet.queue()
        fleet.edit(slot, **fields)
        other = f"/elsewhere#{OLD}"
        fleet.own(other, "chat-d")
        fleet.edit(other, closed=True)
        held = fleet.state()["owners"][slot]
        done = fleet.cli("enable", "claude", "--session", "chat-c", "--repo", str(fleet.repo), "--run", "run-20261221-000000")
        owners = fleet.state()["owners"]
        need(done.returncode == 0 and owners.get(slot) == (held if kept else None),
             f"a run slot with {sorted(fields) or 'a live lease'} was {'not kept' if kept else 'kept'} when the next run registered")
        need(other in owners and str(fleet.repo) in owners, "clean-up reached beyond this repo's run slots")

    # A run slot renews, releases, acknowledges and is bounded as any other slot.
    fleet, slot = joined()
    fleet.edit(slot, expires_at=fleet.now + 600)
    fleet.prompt("chat-b", "carry on")
    need(fleet.state()["owners"][slot]["expires_at"] > fleet.now + 47 * 3600, "the operator's prompt did not renew the run slot")
    fleet.edit(slot, expires_at=fleet.now + 600)
    need(fleet.cli("renew").returncode == 0 and fleet.state()["owners"][slot]["expires_at"] > fleet.now + 47 * 3600, "renew left the run slot out")
    fleet.edit(slot, pending=wake, error="fixture")
    need(fleet.cli("release", "claude", "--session", "chat-b").returncode != 0 and not fleet.state()["owners"][slot]["closed"],
         "a run slot was released with a wake outstanding")
    need(fleet.cli("acknowledge", "--session", "chat-b", "--batch", "b").returncode == 0, "acknowledge exited non-zero")
    need((fleet.state()["owners"][slot]["pending"], fleet.state()["owners"][slot]["error"]) == (None, None), "acknowledge left the run slot's wake")
    need(fleet.cli("release", "claude", "--session", "chat-b").returncode == 0 and fleet.state()["owners"][slot]["closed"], "release left the run slot open")
    need(not fleet.state()["owners"][str(fleet.repo)]["closed"], "release closed another chat's slot")
    fleet, slot = joined()
    end = fleet.now + 7200
    done = fleet.cli("enable", "claude", "--session", "chat-b", "--repo", str(fleet.repo), "--run", RUN, "--lease-until",
                     datetime.fromtimestamp(end, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
    need(done.returncode == 0 and fleet.state()["owners"][slot]["expires_at"] == end, "--lease-until did not set the run slot's end")
    fleet.prompt("chat-b", "carry on")
    need(fleet.state()["owners"][slot]["expires_at"] == end, "a prompt moved a run slot past its --lease-until")


def reports(new):
    """What the wake state says about a run slot."""
    def joined(**fields):
        fleet = new()
        slot = f"{fleet.repo}#{RUN}"
        fleet.stages = [dict(id="00-new", run_id=RUN, status="pending")]
        fleet.queue()
        fleet.own(slot, "chat-b")
        fleet.edit(slot, **fields)
        return fleet, slot

    def decision(fleet, event):
        return fleet.status().get("decisions", {}).get(event, {})

    for kind in ("blocked", "halt"):
        fleet, slot = joined()
        event = getattr(fleet, kind)()
        fleet.fire(ready=False)
        row = decision(fleet, event)
        need((row.get("scope"), row.get("session"), row.get("reason")) == (slot, "chat-b", "chat not listening"),
             f"the decision on a {kind} notice of the run names {row.get('scope')} and {row.get('session')}")
    fleet, slot = joined()
    event = fleet.blocked(run=OLD)
    fleet.fire(ready=False)
    need(decision(fleet, event).get("scope") == str(fleet.repo), "the decision on another run's notice does not name the repo slot")

    recent = int(time.time())
    fleet, slot = joined(last_sent=recent)
    fleet.edit(str(fleet.repo), session="chat-b")
    fleet.routine()
    held = fleet.status()["held_routine"]
    need([(row["scope"], row.get("scopes"), row["session"], row["events"]) for row in held] == [(slot, [slot], "chat-b", 1)],
         f"a held routine notice of the run is reported as {held}")
    # One chat, two slots, a held notice in each: one row that lists both slots.
    fleet, slot = joined(last_sent=recent)
    fleet.edit(str(fleet.repo), session="chat-b")
    fleet.routine("02-b")
    fleet.routine("03-c", run=OLD)
    held = fleet.status()["held_routine"]
    need([(row["scope"], row.get("scopes"), row["events"]) for row in held] == [(str(fleet.repo), [str(fleet.repo), slot], 2)],
         f"held notices in two slots of one chat are reported as {held}")


def picture(new):
    def joined(work, run=RUN, repo_owner=False, **slot):
        fleet = new(owners=("chat-a",) if repo_owner else ())
        fleet.own("fleet", "chat-f")
        fleet.stages = work
        fleet.queue()
        fleet.own(f"{fleet.repo}#{run}", "chat-b")
        fleet.edit(f"{fleet.repo}#{run}", **slot)
        return fleet

    def stage(name, run, status="pending"):
        return dict(id=name, run_id=run, status=status)

    def watch(fleet, *args, **env):
        quota = fleet.home / "quota.json"
        quota.write_text('{"families":{}}')
        done = subprocess.run([str(root / "scripts/fleet-watch.sh"), *args, "--quota-json", str(quota), "--now", str(fleet.now)],
                              cwd=fleet.repo, env=dict(os.environ, **env), capture_output=True, text=True, timeout=60)
        need(done.returncode == 0, "fleet-watch.sh exited non-zero")
        return done.stdout

    def look(fleet, **env):
        view = json.loads(watch(fleet, "--json", **env))
        return view["repos"][0], [(item["signal"], item["subject"]) for item in view["signals"] if item["scope"] == "repo"]

    def names(fleet):
        return [name for name, _ in look(fleet)[1]]

    def escalate(fleet, stage_id):
        folder = fleet.home / "escalations/pending"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "one.md").write_text(f'---\nrepo: "{fleet.repo}"\nstage: "{stage_id}"\nkind: "halted"\ncreated: "{iso(fleet.now - 60)}"\n---\n')

    fleet = joined([stage("01-a", RUN)])
    row, found = look(fleet)
    need("no-live-owner" not in dict(found), "a repo whose only queued run has its own live chat reads no-live-owner")
    need(row["owner"]["state"] == "none" and list(row["run_owners"]) == [RUN] and row["run_owners"][RUN]["state"] == "live",
         "the row does not list the run's chat beside the empty repo slot")
    need("no-live-owner" in names(joined([stage("01-a", RUN), stage("02-b", OLD)])), "queued work of a run with no chat no longer reads no-live-owner")
    need("no-live-owner" in names(joined([stage("01-a", RUN)], closed=True)), "a closed run chat still counts as an owner")
    need("no-live-owner" in names(joined([stage("01-a", RUN)], expires_at=1)), "a lapsed run chat still counts as an owner")
    need("no-live-owner" not in names(joined([stage("02-b", OLD)], repo_owner=True)), "control: a live repo chat no longer owns the repo's other runs")
    for stage_id, owned in (("01-a", True), ("00-z", False), ("", True)):
        fleet = joined([stage("00-z", OLD, "verifier_failed"), stage("01-a", RUN, "verifier_failed")])
        escalate(fleet, stage_id)
        need(("no-live-owner" not in names(fleet)) == owned, f"an escalation on {stage_id or 'the run queued last'} was given the wrong owner")

    ask = dict(type="assistant", isSidechain=False, timestamp=iso(int(time.time()) - 600), message=dict(id="m", role="assistant", content=[
        dict(type="tool_use", id="q", name="AskUserQuestion", input=dict(questions=[dict(question="Which route?")]))]))
    for repo_owner in (False, True):
        fleet = joined([stage("01-a", RUN)], repo_owner=repo_owner)
        if repo_owner:
            fleet.edit(str(fleet.repo), session="chat-b")
        folder = Path(os.environ["HOME"]) / ".claude/projects/-fixture"
        folder.mkdir(parents=True)
        (folder / "chat-b.jsonl").write_text(json.dumps(ask) + "\n")
        row, found = look(fleet, CLAUDE_CONFIG_DIR="", AUTOMETTA_CLAUDE_PROJECTS_DIR="")
        need(found.count(("chat-waiting-on-operator", "Which route?")) == 1, "a run's chat at a question is not reported exactly once")
        need(row["run_owners"][RUN].get("question", {}).get("text") == "Which route?", "the run's chat does not carry its question")
    for signal, fields in (("lease-ending", dict(expires_at=int(time.time()) + 600)), ("delivery-latched", dict(error="fixture")),
                           ("wake-unclaimed", dict(pending=dict(id="b", status="ready", created_at=int(time.time()) - 3600, message="m")))):
        need((signal, RUN) in look(joined([stage("01-a", RUN)], **fields))[1], f"{signal} is not raised for a run's chat")

    def cell(fleet):
        # The header row starts with "repo" as well.
        return [line for line in watch(fleet).splitlines() if line.startswith("repo ")][-1]
    need(" none +1 run " in cell(joined([stage("01-a", RUN)])), "the table does not show a run's chat beside an empty repo slot")
    fleet = joined([stage("01-a", RUN)], repo_owner=True)
    fleet.own(f"{fleet.repo}#{OLD}", "chat-c")
    need(" claude 40h00m +2 run " in cell(fleet), "the table does not count the runs' chats beside the repo's own")
    need("run" not in cell(joined([stage("01-a", RUN)], closed=True)), "the table counts a closed run chat")

    fleet = joined([stage("01-a", RUN)], last_sent=int(time.time()))
    fleet.blocked("02-b")
    fleet.routine("03-c")
    need(("routine-wake-held", "chat-b") in look(fleet)[1], "a run chat's held routine wake is not filed under its repo")


def skill(new):
    text = (root / "skills/watch-the-watchers/SKILL.md").read_text()
    rows = [line for line in text.splitlines() if line.startswith("| `no-live-owner` |")]
    need(len(rows) == 1 and "run" in rows[0].split("|")[3].split(), "the no-live-owner row does not say that a run can have a chat of its own")
    section = text.split("## Reading the picture\n", 1)[-1].split("| Signal |", 1)[0]
    need("`+N run`" in section and "registered for a run" in " ".join(section.split()), "nothing before the signal table explains a run's chat and `+N run`")
    rows = [line for line in text.splitlines() if line.startswith("| Work a repo's escalations")]
    need(len(rows) == 1 and "run" in rows[0].split("|")[2].split(), "the Standing authority row on escalations does not consider a run's own chat")


CASES = {"run-owner": run_owner, "reports": reports, "picture": picture, "skill": skill}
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
printf 'PASS: 379 wake slot for a run\n'
