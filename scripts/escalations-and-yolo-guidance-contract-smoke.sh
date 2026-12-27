#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/233-escalations-and-yolo-guidance.md
python3 -I - "${1:-all}" <<'PYTHON'
from pathlib import Path
import re
import sys

def read(path):
    return Path(path).read_text()

def terms(text, *patterns):
    flat=" ".join(text.lower().replace("**","").split())
    for pattern in patterns:
        if not re.search(pattern,flat):
            raise ValueError(f"missing {pattern}")

def exact(condition, label):
    if not condition:
        raise ValueError(label)

escalations=read("skills/autometta-escalations/SKILL.md")
yolo=read("skills/yolo/SKILL.md")

def case_1():
    row=next(line for line in escalations.splitlines() if line.startswith("| One reproducible implementation defect"))
    terms(row, 'own branch', 'wip/', 'preserved commit', 'preservation ref does not match', 'appendix format below')
    start=escalations.index("For a repair from attempt 1 to 2", escalations.index(row))
    end=escalations.index("For a chat-led reassessment", start)
    terms(escalations[start:end], 'recovery log', 'fresh heading', 'end of the card',
          'blank line', 'under the old heading is refused')

def case_2():
    terms(escalations, 'fix round', 'in flight', 'amend', 'fix-refused', 'collected')

def case_3():
    terms(yolo, 'before arming', 'repair', 'failing reproduction', 'regression probe', 'preserved commit', 'already accepted')

def case_4():
    terms(yolo, 'never', 'oracle', 'red check', 'dispatch', 'autometta hold', 'before', 'queue')

def case_5():
    terms(yolo, 'fresh chat', 'compaction', 'multi-day', 'successor', 'second compaction', 'eight hours', 'caps', 'queue position', 'open items', 'lease', 'wakeups.sh enable')

def case_policy_control():
    terms(escalations,"ten total implementation attempts per stage")
    terms(yolo,"the ceiling is ten","autometta hold <repo> --on-next-pause","across the gap")

cases={key.removeprefix("case_"):value for key,value in globals().copy().items() if key.startswith("case_")}
selected=sys.argv[1]
if selected!="all" and selected not in cases:
    sys.exit("unknown case "+selected)
failed=False
for key,run in cases.items():
    if selected in ("all",key):
        try:
            run()
        except (ValueError,IndexError,StopIteration) as exc:
            print(f"FAIL: 233: {key}: {exc}",file=sys.stderr)
            failed=True
sys.exit(int(failed))
PYTHON
# AUTOMETTA-CONTRACT-END
echo 'PASS: 233 guidance'
