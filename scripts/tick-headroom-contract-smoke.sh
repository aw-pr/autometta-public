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
    env = dict(PATH=os.environ["PATH"], HOME=tmp, AUTOMETTA_HOME=tmp, PHAT_CONTROLLER_HOME=tmp)
    tokens = dict(cap=1000, spent=10, headroom=990, card_shortfall=0,
                  batch_shortfall=0, with_retry_shortfall=0)
    unknown = dict.fromkeys(tokens)
    unknown["cap"] = 1000
    base = dict(clock_tick_cap=100, clock_ticks_used=96, idle_ticks_used=700,
                tokens_spent=10, token_cap_total=1000)
    expected = dict(cap=100, used=96, remaining=4, demand=7, projected_remaining=0, shortfall=3)

    def utc_day():
        return dt.datetime.now(dt.timezone.utc).date()

    def check(label, estimate, ticks=None, *, status=0, token_report=tokens,
              age=0, omit=None, **changes):
        data = dict(base, **changes)
        for attempt in range(2):
            day = utc_day()
            data["window_started_at"] = (day - dt.timedelta(days=age)).isoformat()
            if omit:
                del data[omit]
            original = json.dumps(data)
            budget.write_text(original)
            args = ["scripts/readiness-headroom.sh", tmp, "10", "20", "5"]
            if estimate is not None:
                args.append(estimate)
            result = subprocess.run(args, capture_output=True, text=True, env=env)
            require(budget.read_bytes() == original.encode(), label + ": budget changed")
            if utc_day() == day:
                break
        else:
            require(False, label + ": unstable UTC date")
        require(result.returncode == status, f"{label}: exit {result.returncode}, expected {status}")
        if status == 2:
            require(result.stdout == "", label + ": unexpected stdout")
            return
        want = token_report.copy()
        if estimate is not None:
            reset = (day + dt.timedelta(days=1)).isoformat() + "T00:00:00Z"
            want["ticks"] = None if ticks is None else dict(ticks, reset_at=reset)
        try:
            report = json.loads(result.stdout)
        except ValueError:
            require(False, label + ": missing JSON report")
        require(json.dumps(report, sort_keys=True) == json.dumps(want, sort_keys=True),
                f"{label}: expected {want}, got {report}")

    check("advisory shortfall", "7", expected)
    check("decimal estimate", "007", expected)
    check("positive balance", "2", dict(expected, demand=2, projected_remaining=2, shortfall=0))
    check("over cap", "7", dict(expected, used=102, remaining=0, shortfall=7), clock_ticks_used=102)
    check("yesterday at cap", "7", dict(expected, used=0, remaining=100,
          projected_remaining=93, shortfall=0), age=1, clock_ticks_used=100)
    check("negative demand", "-1", status=2)
    for key in ("clock_ticks_used", "clock_tick_cap", "window_started_at"):
        check("missing " + key, "7", status=1, omit=key)
    check("string cap", "7", status=1, clock_tick_cap="100")
    check("unknown spend", "7", status=1, token_report=unknown, omit="tokens_spent")
    check("legacy", None, age=1, omit="clock_tick_cap")
    check("legacy unknown spend", None, status=1, token_report=unknown, omit="tokens_spent")
for skill in ("autometta-card-review", "autometta-run-design"):
    text = pathlib.Path("skills", skill, "SKILL.md").read_text()
    require("readiness-headroom.sh REPO CARD BATCH RETRY WORK_TICKS" in text, skill + " lacks forecast command")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 294-tick-headroom'
