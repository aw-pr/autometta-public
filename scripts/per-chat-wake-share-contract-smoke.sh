#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/230-per-chat-wake-share.md
python3 -IB - "$root" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import unittest
from unittest.mock import patch

root=Path(sys.argv[1])
sys.path.insert(0,str(root/"scripts/lib"))
import wakeups
import lifecycle_events

class Share(unittest.TestCase):
    def setUp(self):
        import tempfile
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home=Path(temp.name).resolve()
        env=patch.dict(os.environ,AUTOMETTA_HOME=str(self.home),PHAT_CONTROLLER_HOME=str(self.home),
                       AUTOMETTA_CLAUDE_LIVE_READ="0",AUTOMETTA_CODEX_LIVE_READ="0")
        env.start(); self.addCleanup(env.stop)
        self.now=int(time.time())
        self.state=wakeups.initial()
        self.state["enabled"]=True
        self.scopes=[self.home/"one", self.home/"two"]
        wakeups.directory().mkdir(parents=True)
        (self.home/"subscribers").mkdir()
        for repo in self.scopes:
            (repo/"state").mkdir(parents=True)
            (repo/"state/state.yaml").write_text('{"stages":[]}')
            (self.home/"subscribers"/(repo.name+".yaml")).write_text(f'repo_path: "{repo}"\nenabled: true\n')
            wakeups.register(self.state,str(repo),"claude",repo.name,self.now-3500)
        self.state_path=wakeups.directory()/"state.json"
        self.limit_path=wakeups.directory()/"limits.json"
        self.limit_path.write_text(json.dumps(dict(hourly_cap=200,daily_cap=2000,routine_hourly_cap=120,
             routine_daily_cap=1500,card_hourly_cap=20,cooldown_seconds=120,per_flush=1)))
        wakeups.save(self.state)

    def cli(self,*args):
        return subprocess.run([root/"scripts/wakeups.sh",*args],capture_output=True,text=True)

    def event(self,index,action=False):
        repo=self.scopes[index]
        stage="01-head" if not action else "02-failed"
        if action:
            row={"id":stage,"status":"in_progress","run_id":"run-20261126-000100",
                 "started_at":"2026-11-26T00:01:00Z","verifier_started_at":"2026-11-26T00:02:00Z"}
            after={"stages":[dict(row,status="verifier_failed")]}
            (repo/"state/state.yaml").write_text(json.dumps(after))
            lifecycle_events.stage_changes(repo,{"stages":[row]},after)
        else:
            lifecycle_events.emit(repo,"worker_started",stage,stage,summary="Worker started",
                evidence=str(repo/"state/logs/worker.log"),run_id="run-20261126-000100")

    def history(self,n):
        self.state["attempts"]=[dict(at=self.now-4000-i,scope=str(self.scopes[0]),session="one",
                                     batch=str(i),cards=[]) for i in range(n)]
        wakeups.save(self.state)

    def fire(self):
        with patch.object(wakeups,"repos",return_value=list(map(str,self.scopes))), \
             patch.object(wakeups.time,"time",return_value=self.now+25), \
             patch.object(wakeups,"native_queue",side_effect=AssertionError("unexpected delivery")):
            wakeups.flush()
        return wakeups.load()

    def test_limits(self):
        raw=json.loads(self.cli("limits").stdout)
        self.assertEqual(raw["defaults"].get("chat_routine_daily_cap"),24)
        self.assertEqual(raw["allowed"]["chat_routine_daily_cap"],[0,10000])
        self.assertEqual(self.cli("limits","--set","chat_routine_daily_cap=5").returncode,0)
        self.assertEqual(json.loads(self.cli("limits").stdout)["in_force"]["chat_routine_daily_cap"],5)
        before=self.limit_path.read_bytes()
        for val in ["10001","-1","many"]:
            self.assertNotEqual(self.cli("limits","--set","chat_routine_daily_cap="+val).returncode,0)
            self.assertEqual(self.limit_path.read_bytes(),before)

    def test_busy_chat(self):
        self.history(24)
        for i in (0,1): self.event(i)
        owners=self.fire()["owners"]
        self.assertIsNone(owners[str(self.scopes[0])]["pending"])
        self.assertIsNotNone(owners[str(self.scopes[1])]["pending"])
        self.assertEqual(wakeups.load()["attempts"][-1]["family"],"claude")

    def test_shared_chat(self):
        self.state["owners"][str(self.scopes[1])]["session"]="one"
        self.history(24); self.event(1)
        self.assertIsNone(self.fire()["owners"][str(self.scopes[1])]["pending"])

    def test_fleet_backstop(self):
        self.history(1500); self.event(1)
        before=self.limit_path.read_bytes()
        self.assertIsNone(self.fire()["owners"][str(self.scopes[1])]["pending"])
        self.assertEqual(self.limit_path.read_bytes(),before)

    def test_action_at_cap(self):
        self.history(24); self.event(0,True)
        self.assertEqual(self.fire()["owners"][str(self.scopes[0])]["pending"]["class"],"action")

    def test_zero(self):
        self.assertEqual(self.cli("limits","--set","chat_routine_daily_cap=0").returncode,0)
        self.event(0)
        self.assertIsNone(self.fire()["owners"][str(self.scopes[0])]["pending"])
        self.event(0,True)
        self.assertEqual(self.fire()["owners"][str(self.scopes[0])]["pending"]["class"],"action")

    def test_held(self):
        from datetime import datetime, timezone
        raw=json.loads(self.cli("status").stdout)
        self.assertEqual(raw.get("held_routine"),[])
        self.event(0)
        emitted=list((self.home/"lifecycle-events").glob("*.json"))
        self.assertEqual(len(emitted),1)
        event=json.loads(emitted[0].read_text())
        created=self.now-90
        event["created_at"]=datetime.fromtimestamp(created,timezone.utc).isoformat()
        emitted[0].write_text(json.dumps(event))
        quota=self.home/"quota.json"
        quota.write_text('{"families":{}}')
        for reason,updates,history,waiting in [
            ("outstanding batch",{"pending":{"id":"fixture","class":"action","status":"ready","created_at":self.now}},0,True),
            ("chat cooldown",{"last_sent":self.now},0,False),
            ("chat routine daily cap",{},24,False),
            ("delivery error latched",{"error":"fixture"},0,False)]:
            owner=self.state["owners"][str(self.scopes[0])]
            owner.update(pending=None,error=None,last_sent=0)
            owner.update(updates); self.history(history)
            before=self.state_path.read_bytes()
            before_status=int(time.time())
            rows=json.loads(self.cli("status").stdout)["held_routine"]
            self.assertEqual(len(rows),1,reason)
            row=rows[0]
            self.assertEqual([row[k] for k in ("scope","session","family","events","reason","action_waiting")],
                             [str(self.scopes[0]),"one","claude",1,reason,waiting])
            self.assertIsInstance(row["oldest_age_seconds"],int)
            self.assertTrue(before_status-created-1<=row["oldest_age_seconds"]<=int(time.time())-created+1)
            cmd=[root/"scripts/fleet-watch.sh","--quota-json",quota]
            pic=json.loads(subprocess.check_output([*cmd,"--json"]))
            held=pic["wakeups"]["held_routine"][0]
            for key,value in row.items():
                if key!="oldest_age_seconds": self.assertEqual(held[key],value)
            self.assertEqual(any(s["signal"]=="routine-wake-held" for s in pic["signals"]),waiting)
            self.assertIn("held routine wake:",subprocess.check_output(cmd,text=True))
            self.assertEqual(before,self.state_path.read_bytes())

    def test_docs(self):
        s=(root/"docs/tick-loop.md").read_text()
        for term in ("chat_routine_daily_cap","held_routine"):self.assertTrue(term in s,term)

result=unittest.TextTestRunner(verbosity=0).run(unittest.defaultTestLoader.loadTestsFromTestCase(Share))
sys.exit(not result.wasSuccessful())
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 230 per-chat wake share'
