#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/285-idle-budget-wake.md
python3 -IB - "$root" <<'PY'
import json
import os
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

root = Path(sys.argv[1])
sys.path.insert(0, str(root / "scripts/lib"))
import wakeups


def require(ok, message):
    if not ok:
        sys.exit(f"FAIL: 285-idle-budget-wake: {message}")


with tempfile.TemporaryDirectory() as temp:
    folder = Path(temp).resolve()
    controller, repo = folder/"controller", folder/"repo"
    state_path = repo/"state/state.yaml"
    budget_path = repo/"state/budget.json"
    (repo/"state").mkdir(parents=True)
    controller.mkdir()
    state_path.write_text(json.dumps({"stages":[{"id":"01-done","status":"completed","run_id":"first"}]}))
    budget_path.write_text(json.dumps(dict(version=1, tokens_spent=110, token_cap_total=100,
                                           clock_tick_cap=1000, consecutive_failure_cap=10,
                                           window_started_at=datetime.now(timezone.utc).date().isoformat())))
    with patch.dict(os.environ, HOME=str(folder), AUTOMETTA_HOME=str(controller),
                    PHAT_CONTROLLER_HOME=str(controller), AUTOMETTA_ROOT=str(root), AUTOMETTA_WAKEUPS="1"):
        os.environ.pop("AUTOMETTA_HOST_TOKEN_CAP", None)
        now = int(time.time())
        wakeups.directory().mkdir()
        broker = wakeups.initial()
        broker["enabled"] = True
        wakeups.register(broker, str(repo), "claude", "owner", now - 180)
        wakeups.save(broker)

        def budget(command):
            return subprocess.run(["bash", "-c", 'source "$1"; ' + command,
                                   "_", str(root/"scripts/budget.sh"), str(repo)],
                                  capture_output=True, text=True)

        def fire(at):
            with patch.object(wakeups,"repos",return_value=[str(repo)]), \
                 patch.object(wakeups.time,"time",return_value=at), \
                 patch.object(wakeups,"native_queue",side_effect=AssertionError("unexpected native queue")):
                wakeups.flush()
            return wakeups.load()

        result = budget('budget_halt "$2" token-cap')
        require(result.returncode == 0, result.stderr)
        halt = json.loads(budget_path.read_text())
        require(halt["halted"] and halt["tokens_spent"] == 110 and halt.get("breaches"),
                "cap restoration did not retain a breach")
        idle = fire(now + 25)
        require(not idle["attempts"], "completed queue reserved a run-blocked wake")
        state_path.write_text(json.dumps({"stages":[{"id":"01-done","status":"completed","run_id":"first"},
            {"id":"02-queued","status":"pending","run_id":"second"}]}))
        result = budget('budget_gate_dispatch "$2" "fixture dispatch"')
        require(result.returncode != 0 and "token-cap" in result.stderr, "admission ignored token halt")
        held = fire(now + 160)
        reservation = held["owners"][str(repo)]["pending"]
        require(reservation and reservation["class"] == "action" and "run_blocked" in reservation["message"],
                "subsequent blocked work did not reserve a run-blocked wake")
        require(len(held["attempts"]) == 1, "duplicate blocked action")
        require(json.loads(budget_path.read_text()).get("breaches") == halt["breaches"],
                "wake processing rewrote the breach")
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 285 idle budget wakes'
