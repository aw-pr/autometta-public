#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/232-oracle-and-card-review-guidance.md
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

oracle=read("skills/autometta-oracle/SKILL.md")
review=read("skills/autometta-card-review/SKILL.md")
design=read("skills/autometta-run-design/SKILL.md")

def case_1():
    terms(oracle, 'never', 'level', 'state', 'gap', 'card')

def case_2():
    terms(oracle, 'green[- ]path', 'timeout', 'stub', 'passing build')

def case_3():
    terms(oracle, 'replay', 'playback position', 'round', 'cycle', 'decod')

def case_4():
    terms(oracle, 'refusal', 'worktree', 'status', 'before', 'after', 'control')

def case_5():
    terms(oracle, 'literal', 'declared', 'post-dispatch', 'production parser', 'termination')

def case_6():
    terms(oracle, 'grammar', 'table', 'row', 'assertion')

def case_7():
    terms(review, 'grammar', 'table', 'parser', 'admission', 'fence', 'duplicate', 'whitespace', 'missing')

def case_8():
    terms(review, 'every frozen contract', 'excluded', 'baseline', 'full[- ]suite', 'authoring')

def case_9():
    terms(review, 'exit code', 'installed checker')

def case_10():
    terms(review.split("## 3. Cold read by the other family",1)[1].split("## 4. Lint, then queue",1)[0], 'codex exec', '-m', 'model_reasoning_effort', 'medium')

def case_11():
    terms(review, 'stagger', 'draft', 'receipt', 'early')

def case_12():
    terms(design, 're-pin', 'regression', 'depends on', 'dependency')

def case_review_control():
    exact('10. **A finish line for verifier judgement.** A criterion the verifier\n   judges with fixtures of its own is a closed list of named cases. Say\n   in the criterion that the list is the whole of it, and that anything\n   further the verifier finds goes in `additional_findings` as a proposed\n   follow-up with its reproduction, failing the stage only when it breaks\n   a listed case or another criterion. A universal claim ("no path lets\n   X") is judged by the diff and the listed cases. A re-brief never asks\n   the verifier to hunt for "other members of the class". Card 199 failed\n   seven attempts and emergence-lab 170 and 171 three each because each\n   verdict found a new, narrower case (P-20261130-b587).\n11. **Amendment authority.** The tick\'s fix loop and its referee can\n   change a frozen test or criterion. Ask whether this card needs\n   `Amendment authority: park`. The default, `decide-and-flag`, lets the\n   referee apply a proven correction and flag it for the operator, which\n   suits a card with exact criteria. A card whose criteria are\n   judgement-heavy, or whose oracle is thin, should park, so a human\n   decides any change to what counts as done.' in review, "item 10 changed")
    terms(read("templates/verifier-prompt.md").split("\n11.",1)[1].split("\n12.",1)[0],"follow-up:")

def case_attempt_control():
    terms(read("skills/autometta-escalations/SKILL.md"), "ten total implementation attempts")
    terms(read("skills/yolo/SKILL.md"), "the ceiling is ten")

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
            print(f"FAIL: 232: {key}: {exc}",file=sys.stderr)
            failed=True
sys.exit(int(failed))
PYTHON
# AUTOMETTA-CONTRACT-END
echo 'PASS: 232 guidance'
