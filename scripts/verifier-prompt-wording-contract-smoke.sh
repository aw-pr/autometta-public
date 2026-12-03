#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/234-verifier-prompt-wording.md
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

prompt=read("templates/verifier-prompt.md")

def case_1():
    terms(prompt,"may","untracked","state","symlink","deletions","state/envelopes/readme[.]md","not a candidate change|neither[^.]*candidate","git status","scope")
    exact("in every run worktree" not in " ".join(prompt.lower().replace("**","").split()),"unconditional state substitution")

def case_2():
    terms(prompt, 'reassessment', 'independent reassessment', 'git diff', 'dispatch(?:_base_tip| base)', 'candidate', 'empty', 'scope', 'clean', 'separate')

def case_rules():
    exact(re.findall(r"^(\d+)\. ",prompt,re.M)==[str(i) for i in range(1,13)],"rules 1 to 12")
    terms(prompt.split("\n11.",1)[1].split("\n12.",1)[0],"follow-up:")

def case_verdict_fields():
    terms(prompt, "failure_class","defect_class","breaks","implementation","oracle","card","environment")
def case_placeholders():
    before,dispatch=re.split(r"(?m)^## This dispatch$",prompt)
    exact(not re.search(r"^## ",dispatch,re.M),"dispatch must be last")
    for key in ("stage-id","stage-card-path","artefact-path","verifier-tier","orchestrator-identity","family-specific-notes-or-none","established-facts-section"):
        marker="<<"+key+">>"
        exact(prompt.count(marker)==1,"placeholder "+key)
        exact(marker in (before if key=="established-facts-section" else dispatch),"placement "+key)

def case_scope():
    terms(prompt, 'state/envelopes', 'state/verifiers', 'state/cost-log', 'scope')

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
            print(f"FAIL: 234: {key}: {exc}",file=sys.stderr)
            failed=True
sys.exit(int(failed))
PYTHON
# AUTOMETTA-CONTRACT-END
echo 'PASS: 234 guidance'
