#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/312-overlap-report.md
cd "$(dirname "$0")/.."
python3 -I - <<'PY'
import json, os, subprocess, sys, tempfile
from pathlib import Path

def check(ok, message):
    if not ok:
        raise SystemExit("FAIL: 312-overlap-report: " + message)

report = Path("scripts/overlap-report.py").resolve()
check(report.is_file(), "missing offline report entry point")
def row(stage, role, end, seconds):
    return json.dumps(dict(repo="demo", stage_id=stage, role=role,
                           ts=f"2026-12-14T00:00:{end:02d}Z", wall_clock_s=seconds))

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    log = root / "history sample.jsonl"
    def run(lines, expected):
        log.write_text("\n".join(lines) + "\n")
        before = (log.read_bytes(), log.stat().st_mtime_ns)
        p = subprocess.run([sys.executable, "-IB", str(report), str(log)],
                           cwd=root, env=dict(HOME=tmp, AUTOMETTA_HOME=tmp),
                           capture_output=True, text=True, timeout=10)
        check(list(root.iterdir()) == [log] and before == (log.read_bytes(), log.stat().st_mtime_ns),
              "fixture or home changed")
        check(p.returncode == 0, p.stderr[:180])
        try:
            result = json.loads(p.stdout)
        except ValueError:
            check(False, "expected JSON")
        check(result == expected, f"unexpected report: {result!r}")

    rows = [row("B","worker",13,7), row("A","verifier",10,10),
            row("C","worker",10,2), row("B","fixer",15,2),
            row("A","referee",18,1), row("B","verifier",23,5),
            row("D","worker",29,4)]
    summary = dict(basis="reap_estimate", valid=7, rejected=0, incomplete=False,
                   span_s=29, busy_s=25, idle_s=4, overlap_s=4,
                   measured=[["A","B",4], ["A","C",2]],
                   hypothetical=[["B","D",4]])
    run(rows, summary)
    run(rows[::-1], summary)
    bad = ["{", "{}", row("X","worker",30,-1), row("X","worker",31,True),
           row("X","worker",32,0), row("X","worker",99,2)]
    run(rows + bad, dict(summary, rejected=6, incomplete=True, hypothetical=[]))
    empty = dict(basis="reap_estimate", valid=0, rejected=0, incomplete=True,
                 span_s=None, busy_s=None, idle_s=None, overlap_s=None,
                 measured=[], hypothetical=[])
    run([], empty)
    run(bad, dict(empty, rejected=6))
    run([row("A","worker",6,6), row("A","verifier",9,5), row("B","worker",11,2)],
        dict(summary, valid=3, span_s=11, busy_s=11, idle_s=0, overlap_s=0,
             measured=[], hypothetical=[["A","B",2]]))
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 312-overlap-report'
