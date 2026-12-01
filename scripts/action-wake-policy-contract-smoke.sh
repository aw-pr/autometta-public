#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/190-action-wake-capacity.md
python3 -B - "$root" <<'PY'
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(sys.argv[1]) / "scripts/lib"))
import lifecycle_events
import wakeups


def iso(at):
    return datetime.fromtimestamp(at, timezone.utc).isoformat()


class Policy(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        host = Path(temp.name).resolve()
        env = patch.dict(os.environ, AUTOMETTA_HOME=str(host / "controller"), AUTOMETTA_WAKEUPS="1")
        env.start()
        self.addCleanup(env.stop)
        self.now = int(time.time())
        self.repos = [host / "routine-repo", host / "action-repo"]
        wakeups.directory().mkdir(parents=True)
        state = wakeups.initial()
        state["enabled"] = True
        for repo in self.repos:
            (repo / "state").mkdir(parents=True)
            (repo / "state/state.yaml").write_text('{"stages":[]}')
            wakeups.register(state, str(repo), "claude", repo.name, self.now - 3500)
        wakeups.save(state)

    def history(self, ages, same_card=0):
        state = wakeups.load()
        state["attempts"] = [
            dict(at=self.now-age, scope=str(self.repos[1]), session="past", batch=str(i),
                 cards=[json.dumps([str(self.repos[1]), "01-head" if i < same_card else f"{i+10}-other"])])
            for i,age in enumerate(ages)
        ]
        wakeups.save(state)

    def event(self, repo, blocked, stage="01-head"):
        before = dict(stages=[dict(id=stage, status="in_progress", run_id="run-20261126-000100",
                                   started_at=iso(self.now-60), verifier_started_at=iso(self.now-40))])
        if blocked:
            after = dict(stages=[dict(before["stages"][0], status="verifier_failed")])
            (repo/"state/state.yaml").write_text(json.dumps(after))
            lifecycle_events.stage_changes(repo, before, after)
        else:
            lifecycle_events.emit(repo,"worker_started",stage,stage,summary="Worker started",
                                  evidence=str(repo/"state/logs/worker.log"),run_id="run-20261126-000100")

    def fire(self, at):
        with patch.object(wakeups,"repos",return_value=[str(p) for p in self.repos]), \
             patch.object(wakeups.time,"time",return_value=at), \
             patch.object(wakeups,"native_queue",side_effect=AssertionError("unexpected native queue")):
            wakeups.flush()
        return wakeups.load()

    def test_replay_four_appearances_at_five_fleet_wakes(self):
        self.history([150,650,1150,1850,2750],same_card=4)
        self.event(self.repos[0],False)
        self.event(self.repos[1],True)
        state=self.fire(self.now+20)
        pending=state["owners"][str(self.repos[1])]["pending"]
        self.assertIsNotNone(pending,"blocked card did not get the remaining slot ahead of another chat's routine start")
        self.assertIn("stage_blocked",pending["message"])
        self.assertIsNone(state["owners"][str(self.repos[0])]["pending"])
        self.assertEqual(len(state["attempts"]),6)

    def test_rolling_boundaries(self):
        for age,limit,blocked in [(300,6,False),(4500,24,False),(300,15,True),(4500,72,True)]:
            for count,expected in [(limit-1,1),(limit,0)]:
                with self.subTest(age=age,limit=limit,count=count):
                    repo=self.repos[1]
                    for path in (wakeups.home()/"lifecycle-events").glob("*.json"): path.unlink()
                    state=wakeups.load()
                    owner=state["owners"][str(repo)]
                    owner.update(pending=None,last_sent=0,seen={})
                    wakeups.save(state)
                    self.history([age+3*i for i in range(count)])
                    self.event(repo,blocked,f"{limit}{count}-boundary")
                    after=self.fire(self.now+20)
                    self.assertEqual(len(after["attempts"])-count,expected)

    def test_action_does_not_spend_a_routine_slot_or_same_card_appearance(self):
        repo=self.repos[1]
        self.history([200,450,800,1500,2400],same_card=3)
        self.event(repo,True)
        first=self.fire(self.now+20)
        self.assertIn("stage_blocked",first["owners"][str(repo)]["pending"]["message"])
        first["owners"][str(repo)]["pending"]=None
        wakeups.save(first)
        state_path=repo/"state/state.yaml"
        state=json.loads(state_path.read_text())
        state["stages"][0]["status"]="in_progress"
        state_path.write_text(json.dumps(state))
        self.event(repo,False)
        second=self.fire(self.now+145)
        self.assertIsNotNone(second["owners"][str(repo)]["pending"],"an action consumed the final routine slot")
        self.assertIn("worker_started",second["owners"][str(repo)]["pending"]["message"])
        second["owners"][str(repo)]["pending"]=None
        wakeups.save(second)
        self.event(repo,False,"10-next")
        third=self.fire(self.now+270)
        self.assertIsNone(third["owners"][str(repo)]["pending"])

    def check_landing(self, marked, successor, expect_wake):
        repo=self.repos[1]
        cards=repo/"stage-cards"
        cards.mkdir()
        card=cards/"01-head.md"
        card.write_text("# Stage card 01-head\n\n## Metadata\n\n- **Worker:** Codex fixture\n"
                        "- **Verifier:** Claude fixture\n- **Dispatch:** serial\n"
                        + ("- **Landing action:** queue-successor\n" if marked else ""))
        subprocess.run([str(Path(sys.argv[1])/"scripts/add-stage.sh"),str(repo),str(card)],
                       check=True,capture_output=True)
        path=repo/"state/state.yaml"
        before=json.loads(subprocess.check_output(["yq","-o=json",".",str(path)]))
        before["stages"][0].update(status="in_progress",started_at=iso(self.now-180))
        after=json.loads(json.dumps(before))
        tip="a"*40
        after["stages"][0].update(status="completed",completed_at=iso(self.now),commit=tip,
                                  integration={"state":"merged","head":tip})
        path.write_text(json.dumps(after))
        lifecycle_events.stage_changes(repo,before,after)
        if successor:
            follow=cards/"02-next.md"
            follow.write_text("# Stage card 02-next\n- **Worker:** Claude fixture\n- **Verifier:** Codex fixture\n- **Dispatch:** serial\n")
            subprocess.run([str(Path(sys.argv[1])/"scripts/add-stage.sh"),str(repo),str(follow)],check=True,capture_output=True)
        self.history([200,450,800,1100,1500,2400])
        reservation=self.fire(self.now+20)["owners"][str(repo)]["pending"]
        self.assertEqual(reservation is not None,expect_wake)
        if reservation:
            self.assertIn("stage_landed",reservation["message"])

    def test_marked_waiting_landing(self):
        self.check_landing(True,False,True)

    def test_unmarked_terminal_landing(self):
        self.check_landing(False,False,False)

    def test_successor_already_admitted(self):
        self.check_landing(True,True,False)

    def test_capacity_hold_survives_restart_until_action_is_resolved(self):
        repo=self.repos[1]
        self.history([86400-600-i for i in range(72)])
        self.event(repo,True)
        self.assertIsNone(self.fire(self.now+20)["owners"][str(repo)]["pending"])
        after=self.fire(self.now+1100)
        pending=after["owners"][str(repo)]["pending"]
        self.assertIsNotNone(pending,"unresolved action expired during the hold")
        self.assertIn("stage_blocked",pending["message"])
        after["owners"][str(repo)]["pending"]=None
        wakeups.save(after)
        self.assertIsNone(self.fire(self.now+2200)["owners"][str(repo)]["pending"],"same action woke twice")

    def test_resolution_during_the_hold_discards_the_deferred_action(self):
        repo=self.repos[1]
        self.history([86400-600-i for i in range(72)])
        self.event(repo,True)
        self.fire(self.now+20)
        path=repo/"state/state.yaml"
        state=json.loads(path.read_text())
        state["stages"][0]["status"]="pending"
        path.write_text(json.dumps(state))
        after=self.fire(self.now+1100)
        self.assertIsNone(after["owners"][str(repo)]["pending"])
        self.assertEqual(after["attempts"],[])


if __name__ == "__main__":
    unittest.main(argv=["policy"],verbosity=2)
PY
# AUTOMETTA-CONTRACT-END
