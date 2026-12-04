#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/235-fixer-dispute-evidence.md
python3 - <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

def check(ok, message):
    if not ok:
        sys.exit("FAIL: 235-fixer-dispute-evidence: " + message)

with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / "envelope.json"
    commit = "a" * 40
    plan = {"episode": {"stage": "99-example", "preserved": commit}, "failed_criteria": [{"id": 2}, {"id": 5}]}
    head = dict(stage_id="99-example", round=3, fixer_identity="Fixture", started_from=commit)
    step = dict(command="check", observed="output")
    fixed = dict(criterion="5", red=step, green=step, defect_class="punctuation", swept=[], sweep_note="only this line")
    disputed = dict(criterion="2", claim="scope uses the wrong revision", evidence="diff against the original base")
    mixed = dict(head, status="dispute", disputes=[disputed], criteria=[fixed])

    def inspect(data, *, stale=False):
        if data is None:
            path.unlink(missing_ok=True)
        else:
            path.write_text(json.dumps(data))
            os.utime(path, (100, 100))
        r = subprocess.run([sys.executable, "-B", "scripts/lib/reassessment.py", "fix-envelope",
                            str(path), "3", "101" if stale else "99"], input=json.dumps(plan),
                           text=True, capture_output=True, check=True)
        return json.loads(r.stdout)

    pure = dict(mixed)
    pure.pop("criteria")
    check(inspect(pure) == pure, "plain dispute changed")
    answer = inspect(mixed)
    check(answer.get("status") == "dispute", "mixed dispute read as " + str(answer.get("status")))
    check(answer.get("disputes") == [disputed], "lost disputed criterion or its evidence")
    check(answer.get("criteria") == [fixed], "lost supporting repair evidence")
    check(json.loads(path.read_text()) == mixed, "collector rewrote the original receipt")
    for name, bad in [
        ("missing disputes", {**mixed, "disputes": []}), ("extra key", {**mixed, "unknown": 1}),
        ("invalid supporting evidence", {**mixed, "criteria": [{}]}), ("empty criteria", {**mixed, "criteria": []}),
        ("wrong stage", {**mixed, "stage_id": "98-other"}), ("wrong round", {**mixed, "round": 2}),
        ("wrong candidate", {**mixed, "started_from": "b" * 40}), ("wrong status", {**mixed, "status": "fixed"}),
        ("blocked payload", {**mixed, "blocked_reason": "elsewhere"})]:
        check(inspect(bad).get("status") in ("missing", "refused"), name + " accepted")
    check(inspect(mixed, stale=True).get("status") in ("missing", "refused"), "stale dispute accepted")
    check(inspect(None).get("status") == "missing", "absent receipt accepted")
    both_fixed = dict(head, status="fixed", criteria=[{**fixed, "criterion": "2"}, fixed])
    check(inspect(both_fixed) == both_fixed, "valid fixed result changed")
    check(inspect({**both_fixed, "criteria": [fixed]}).get("status") == "refused", "partial fix accepted")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 235-fixer-dispute-evidence'
