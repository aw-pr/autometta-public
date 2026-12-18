#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/312-overlap-report.md
cd "$(dirname "$0")/.."
python3 -I - <<'PY'
import json, subprocess, sys, tempfile
from pathlib import Path

def check(ok, message):
    if not ok:
        raise SystemExit("FAIL: 312-overlap-report: " + message)

report = Path("scripts/overlap-report.py").resolve()
check(report.is_file(), "missing offline report entry point")
def row(stage, role, end, seconds, result="pass", repo="demo"):
    return json.dumps(dict(repo=repo, stage_id=stage, role=role, result=result,
                           ts=f"2026-12-14T00:00:{end:02d}Z", wall_clock_s=seconds))

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    log = root / "history sample.jsonl"
    def run(lines, expected):
        if lines is None:
            log.unlink(missing_ok=True)
        else:
            log.write_bytes(lines if isinstance(lines, bytes) else ("\n".join(lines) + "\n").encode())
        def snapshot():
            return {f.name: (f.read_bytes() if f.is_file() else None, f.stat().st_mtime_ns)
                    for f in root.iterdir()}
        before = snapshot()
        p = subprocess.run([sys.executable, "-IB", str(report), str(log)],
                           cwd=root, env=dict(HOME=tmp, AUTOMETTA_HOME=tmp),
                           capture_output=True, text=True, timeout=10)
        check(before == snapshot(),
              "fixture or home changed")
        if expected is None:
            check(p.returncode > 0 and not p.stdout and p.stderr.strip(), "expected input refusal")
            return
        check(p.returncode == 0, p.stderr[:180])
        try:
            result = json.loads(p.stdout)
        except ValueError:
            check(False, "expected JSON")
        check(json.dumps(result, sort_keys=True) == json.dumps(expected, sort_keys=True), f"unexpected report: {result!r}")

    rows = [row("B","worker",13,7), row("A","verifier",10,10),
            row("C","worker",10,2), row("B","fixer",15,2),
            row("A","referee",18,1), row("B","verifier",23,5),
            row("D","worker",29,4)]
    summary = dict(basis="reap_estimate", ignored=0, interrupted=0, valid=7, rejected=0, incomplete=False,
                   span_s=29, busy_s=25, idle_s=4, overlap_s=4,
                   measured=[["A","B",4], ["A","C",2]],
                   hypothetical=[["B","D",4]])
    run(rows, summary)
    run(rows[::-1], summary)
    bad = ["{", "{}", row("X","worker",30,-1), row("X","worker",31,True),
           row("X","worker",32,"2"), row("X","worker",99,2),
           row("X","worker",33,1.5), "[]", row("X","other",33,1)]
    run(rows + bad, dict(summary, rejected=9, incomplete=True, hypothetical=[]))
    empty = dict(basis="reap_estimate", ignored=0, interrupted=0, valid=0, rejected=0, incomplete=True,
                 span_s=None, busy_s=None, idle_s=None, overlap_s=None,
                 measured=[], hypothetical=[])
    ignored = [row("Z","worker",55,0), row("P","phat-controller",52,17)]
    run(rows + ignored, dict(summary, ignored=2))
    run(ignored, dict(empty, ignored=2))
    run([], empty)
    run(bad, dict(empty, rejected=9))
    run([row("A","worker",6,6), row("A","verifier",9,5), row("B","worker",11,2)],
        dict(summary, valid=3, span_s=11, busy_s=11, idle_s=0, overlap_s=0,
             measured=[], hypothetical=[["A","B",2]]))
    run([row("A","verifier",6,6,"aborted"), row("B","worker",8,4,"refused"),
         row("C","fixer",5,4), row("D","worker",10,2)],
        dict(summary, valid=4, interrupted=2, span_s=10, busy_s=10, idle_s=0,
             overlap_s=2, measured=[["A","B",2]], hypothetical=[]))
    run([row("A","verifier",4,4), row("B","worker",5,3),
         row("A","verifier",10,4), row("B","worker",11,3)],
        dict(summary, valid=4, span_s=11, busy_s=10, idle_s=1,
             measured=[["A","B",2],["A","B",2]], hypothetical=[]))
    run([row("A","verifier",5,5), row("Z","worker",7,1),
         row("B","worker",10,4), row("B","worker",8,2)],
        dict(summary, valid=4, span_s=10, busy_s=9, idle_s=1, overlap_s=0,
             measured=[], hypothetical=[["A","B",2]]))
    run([row("A","verifier",4,4), row("B","worker",6,2,"refused"),
         row("C","worker",9,3), row("D","verifier",12,3,"aborted"),
         row("E","worker",13,1)],
        dict(summary, valid=5, interrupted=2, span_s=13, busy_s=13, idle_s=0,
             overlap_s=0, measured=[], hypothetical=[["A","C",3]]))
    run(rows + [row("X","worker",33,3,repo="other")], None)
    run(b"{}\n\xff\n", None)
    run(None, None)
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 312-overlap-report'
