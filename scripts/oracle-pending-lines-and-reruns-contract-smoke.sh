#!/usr/bin/env bash
# Frozen contract for stage card 482. Each rule must sit in the Procedure step
# where the author meets it. The cases name required elements, not sentences.
#
# Usage: oracle-pending-lines-and-reruns-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/482-oracle-pending-lines-and-reruns.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "482-oracle-pending-lines-and-reruns"
ORACLE = "skills/autometta-oracle/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def plain(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def step(number):
    text = re.sub(r"<!--.*?-->", "", (root / ORACLE).read_text(encoding="utf-8"), flags=re.S)
    section = [p for p in re.split(r"(?m)^(?=## )", text) if p.split("\n", 1)[0] == "## Procedure"]
    require(len(section) == 1, f"{ORACLE}: expected one Procedure section")
    found = [p for p in re.split(r"(?m)^(?=\d+\. )", section[0]) if p.startswith(f"{number}. ")]
    require(len(found) == 1, f"{ORACLE}: expected one Procedure step {number}")
    return found[0]


def units(text):
    """List items and paragraphs, each on one lower-case line without markup."""
    return [plain(u) for u in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text) if u.strip()]


def carried(where, candidates, *patterns):
    best = min(([p for p in patterns if not re.search(p, c)] for c in candidates),
               key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


def case_pending_until_evidence():  # P-20261124-31a4
    carried("step 7", units(step(7)), r"oracle proof", r"\bbase\w*\b[^.]*\bcounts?\b", r"cold read", r"preparation",
            r"\bpending\b", r"\bonly (?:once|after|when)\b[^.]*\b(?:evidence|run|observed)\b")


def case_sample_and_matrix_from_the_card():  # P-20261214-daab
    carried("step 6", units(step(6)), r"(?:iteration|small) sample", r"(?:final|full) matrix", r"\bruntime",
            r"\bseat", r"invalidat", r"\bcard\b")


def case_targeted_while_editing():  # P-20261214-daab
    carried("step 6", units(step(6)), r"\btargeted\b|(?:iteration|small) sample", r"while (?:editing|proving|iterating)",
            r"\breus\w+", r"same seat and (?:the same )?revision", r"invalidat")


def case_gates_kept():  # P-20261214-daab
    carried("step 6", units(step(6)), r"\bfrozen\b", r"\b(?:fresh|independent)\b[^.]*\bverifi",
            r"final candidate", r"\breus\w+|\brerun\w*", r"\bnever\b|\bevery\b|\bstill\b")


def case_kept():
    """Present before and after."""
    for number, phrase in (
        (5, "record the command and base sha, the actual red"),
        (6, "every frozen case must have passed once against a positive control before recording its digest"),
        (6, "run the existing tests against the stand-in as well"),
        (7, "scripts/check-contract-test-gate.sh print"),
        (7, "commit the test and card together"),
    ):
        require(phrase in plain(step(number)), f"step {number} lost: {phrase}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run in cases.items():
    if only and only != name:
        continue
    try:
        run()
    except AssertionError as error:
        print(f"FAIL: {CARD}: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 482-oracle-pending-lines-and-reruns\n'
