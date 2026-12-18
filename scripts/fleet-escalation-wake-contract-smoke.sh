#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/284-fleet-escalation-wake.md
python3 -IB - "$root" <<'PY'
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

root = Path(sys.argv[1])
sys.path.insert(0, str(root / "scripts/lib"))
import lifecycle_events as events
import wakeups


def require(ok, message):
    if not ok:
        sys.exit(f"FAIL: 284-fleet-escalation-wake: {message}")


def iso(epoch):
    return datetime.fromtimestamp(epoch, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def run_case(case):
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp).resolve()
        controller, repo = folder / "controller", folder / "repo"
        pending = controller / "escalations/pending"
        env = dict(HOME=str(folder), AUTOMETTA_HOME=str(controller), PHAT_CONTROLLER_HOME=str(controller),
                   AUTOMETTA_ESCALATIONS=str(pending.parent), AUTOMETTA_WAKEUPS="1", AUTOMETTA_NOTIFY="0")
        with patch.dict(os.environ, env):
            now = int(time.time())
            (repo / "state").mkdir(parents=True)
            stage = dict(id="01-example", run_id="run-20261211-010101", status="in_progress",
                         started_at=iso(now - 300), verifier_started_at=iso(now - 240))
            failed = dict(stage, status="verifier_failed", blocked_at=iso(now - 40))
            (repo/"state/state.yaml").write_text(json.dumps({"stages":[failed]}))
            wakeups.directory().mkdir(parents=True)
            state = wakeups.initial()
            state["enabled"] = True
            wakeups.register(state, "fleet", "claude", "fleet-owner", now - 4000)
            wakeups.register(state, str(repo), "claude", "repo-owner", now - 4000)
            owner = state["owners"][str(repo)]
            if case in ("aged", "processed", "capacity"):
                subprocess.run(["bash", "-c", 'source "$1"; escalation_write "$2" 01-example verifier_failed "Fixture failure"',
                                "_", str(root/"scripts/escalations.sh"), str(repo)],
                               check=True, capture_output=True)
                entries = list(pending.glob("*.md"))
                require(len(entries) == 1, "escalation writer produced no pending item")
                entry = entries[0]
                entry.write_text(re.sub(r"(?m)^created:.*$", "created: " + json.dumps(iso(now - 1800)),
                                        entry.read_text()))
                if case == "processed":
                    entry.rename(pending.parent / "processed" / entry.name)
                if case == "capacity":
                    state["attempts"] = [dict(at=now - 150 - i, scope="fleet", session="prior")
                                         for i in range(wakeups.HOURLY_CAP)]
            else:
                events.stage_changes(repo, {"stages":[stage]}, {"stages":[failed]})
                if case == "latched":
                    owner["error"] = "fixture transport failure"
                if case in ("expired", "fresh"):
                    owner["pending"] = dict(id="old", status="ready",
                                            created_at=now - (wakeups.MAX_AGE + 1 if case == "expired" else 30))
            wakeups.save(state)

            def fire(at):
                with patch.object(wakeups, "repos", return_value=[str(repo)]), \
                     patch.object(wakeups.time, "time", return_value=at), \
                     patch.object(wakeups, "native_queue", side_effect=AssertionError("native transport called")):
                    wakeups.flush()
                return wakeups.load()

            if case == "aged":
                before = fire(now - 1)
                require(not before["attempts"], "escalation alerted before 30 minutes")
            after = fire(now + 60 if case != "aged" else now)
            fleet = after["owners"]["fleet"]["pending"]
            expected = case in ("aged", "latched", "expired")
            require(bool(fleet) == expected, f"{case}: fleet reservation was {fleet}")
            if expected:
                require(fleet["class"] == "action" and "01-example" in fleet["message"],
                        f"{case}: action did not identify the stage")
                require(len(after["attempts"]) == 1 and after["attempts"][0]["scope"] == "fleet",
                        f"{case}: duplicate or wrong-scope reservation")
                after["owners"]["fleet"]["pending"] = None
                wakeups.save(after)
                require(len(fire(now + 240)["attempts"]) == 1, f"{case}: replay reserved a duplicate action")
            elif case == "healthy":
                require(after["owners"][str(repo)]["pending"], "healthy repo owner was bypassed")
            else:
                require(len(after["attempts"]) == len(state["attempts"]), f"{case}: unexpected attempt")


for case in ("aged", "latched", "expired", "fresh", "healthy", "processed", "capacity"):
    run_case(case)
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 284 fleet escalation wakes'
