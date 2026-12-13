#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/294-tick-headroom.md
python3 -I - <<'PY'
import datetime as dt
import json, os, pathlib, subprocess, sys, tempfile

def require(ok, reason):
    if not ok:
        sys.exit("FAIL: 294-tick-headroom: " + reason)

with tempfile.TemporaryDirectory() as tmp:
    repo = pathlib.Path(tmp)
    (repo / "state").mkdir()
    budget = repo / "state/budget.json"
    env = dict(os.environ, AUTOMETTA_HOME=tmp, PHAT_CONTROLLER_HOME=tmp)
    today = dt.datetime.now(dt.timezone.utc).date()
    reset = (today + dt.timedelta(days=1)).isoformat() + "T00:00:00Z"
    data = dict(window_started_at=today.isoformat(), clock_tick_cap=100,
                clock_ticks_used=96, idle_ticks_used=700, tokens_spent=10, token_cap_total=1000)
    def run(estimate, valid=True):
        original = json.dumps(data)
        budget.write_text(original)
        result = subprocess.run(["scripts/readiness-headroom.sh", tmp, "10", "20", "5", estimate],
                                capture_output=True, text=True, env=env)
        require(budget.read_text() == original, "forecast wrote the budget")
        if not valid:
            require(result.returncode > 0, "accepted invalid estimate or unknown work tick usage")
            return
        require(result.returncode == 0, "advisory batch work tick estimate rejected")
        try:
            report = json.loads(result.stdout)
        except ValueError:
            require(False, "missing JSON forecast")
        require(report.get("headroom") == 990, "token headroom changed")
        return report.get("ticks")

    expected = dict(cap=100, used=96, remaining=4, demand=7, projected_remaining=0,
                    shortfall=3, reset_at=reset)
    require(run("7") == expected, "shortfall, idle exclusion or UTC reset")
    require(run("2") == dict(expected, demand=2, projected_remaining=2, shortfall=0),
            "positive projected balance")
    run("-1", False)
    del data["clock_ticks_used"]
    run("7", False)
for skill in ("autometta-card-review", "autometta-run-design"):
    text = pathlib.Path("skills", skill, "SKILL.md").read_text()
    require("readiness-headroom.sh REPO CARD BATCH RETRY WORK_TICKS" in text, skill + " lacks forecast command")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 294-tick-headroom'
