#!/usr/bin/env bash
# Frozen contract for stage card 426. Each rule must sit where the author meets
# it, whole within three consecutive sentences. The cases name required
# elements, not sentences.
#
# Usage: oracle-race-values-and-neighbour-checks-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/426-oracle-race-values-and-neighbour-checks.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "426-oracle-race-values-and-neighbour-checks"
ORACLE = "skills/autometta-oracle/SKILL.md"
REVIEW = "skills/autometta-card-review/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)


def section(rel, start):
    """Body of the one level-2 section whose heading starts with `start`."""
    found = [part for part in re.split(r"(?m)^(?=## )", read(rel)) if part.startswith("## " + start)]
    require(len(found) == 1, f"{rel}: expected one section headed '{start}', found {len(found)}")
    return found[0].split("\n", 1)[1]


def oracle_step(number):
    found = [part for part in re.split(r"(?m)^(?=\d+\. )", section(ORACLE, "Procedure")) if part.startswith(f"{number}. ")]
    require(len(found) == 1, f"{ORACLE}: expected one Procedure step {number}")
    return found[0]


def sentences(text):
    """Lower-case sentences. A list item or paragraph always ends one."""
    out = []
    for block in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text):
        flat = " ".join(re.sub(r"[*`]", "", block).split())
        out += [part.lower() for part in re.split(r"(?<=[.!?:])\s+(?=[A-Z\"'(\[])", flat) if part]
    return out


def rule(text, where, *patterns):
    parts = sentences(text)
    best = list(patterns)
    for index in range(len(parts)):
        window = " ".join(parts[index:index + 3])
        lacks = [p for p in patterns if not re.search(p, window)]
        if not lacks:
            return
        best = min(best, lacks, key=len)
    raise AssertionError(f"{where}: no three consecutive sentences carry the rule; the closest lacks {best}")


PROBE = r"\b(?:named|name)\b[^.]*\bprobes?\b|\bprobes?\b[^.]*\bnam(?:e|ed|es)\b"


def case_race_needs_two_orders():  # P-20261223-6d0c
    where = "oracle step 6"
    rule(oracle_step(6), where, r"\bsignals?\b", r"\bconcurren\w+|\brac(?:e|es|ing)\b", r"\btwo\b[^.]*\bstand-ins?\b", r"\border",
         r"\bten\b[^.]*\b(?:runs?|times)\b", r"\beach\b|\bboth\b|\bapiece\b")
    rule(oracle_step(6), where, r"\bwitness\b[^.]*\bbefore\b[^.]*\bsignal|\bbefore\b[^.]*\bsignal\w*\b[^.]*\bwitness\b")
    rule(oracle_step(6), where, r"\bten\b[^.]*\b(?:runs?|times)\b", r"\b(?:again|repeat\w*|rerun|re-run)\b[^.]*\bcold read\b|\bcold read\b[^.]*\b(?:again|repeat\w*|rerun|re-run)\b")


def case_values_are_listed():  # P-20261223-c69a
    rule(oracle_step(4), "oracle step 4", r"\b(?:every|each|all)\b[^.]*\bvalues?\b", r"\binput\b", r"\bschema\b",
         r"\breal (?:record|report|output|file|example)", r"\bfreeze\b[^.]*\bcase\b|\bfrozen case\b|\bcase\b[^.]*\bfreeze\b", PROBE,
         r"\bbound(?:s|ary|aries)\b|\blimits?\b", r"\bpositions?\b", r"\brepeat\w*\b|\bduplicate\w*\b")


def case_named_gap_is_closed():  # P-20261223-c69a
    rule(section(REVIEW, "3. Cold read"), "card review section 3", r"\bgaps?\b", r"\b(?:every|each)\b", r"\bfrozen case\b|\bfreeze\b[^.]*\bcase\b", PROBE,
         r"\b(?:not|never)\b[^.]*\bread(?:ing|s)?\b|\bread(?:ing|s)?\b[^.]*\b(?:not|never)\b",
         r"\bprobes?\b[^.]*\binput\b[^.]*\bexpected\b", r"\bseat\b[^.]*\b(?:not|never|no)\b|\b(?:not|never|no)\b[^.]*\bseat\b")


def case_checks_include_neighbours():  # P-20261223-b8e7
    rule(oracle_step(7), "oracle step 7", r"\btheir checks\b|\bchecks\b[^.]*\b(?:of|from) (?:the|those|these|each|every)\b[^.]*\bcards?\b",
         r"\b(?:last|latest|recent)\b[^.]*\bfive\b|\bfive\b[^.]*\b(?:last|latest|recent)", r"\blanded\b", r"\b(?:each|every|same) (?:claimed |changed )?file\b|\bfiles? (?:this|the) card\b", r"\bgit log\b")


def case_checks_include_stubs():  # P-20261223-b8e7
    rule(oracle_step(7), "oracle step 7", r"\bcommand\b", r"\bcall(?:s|ed|ing)?\b", r"\b(?:every|each|all|any)\b[^.]*\b(?:smokes?|tests?)\b",
         r"\bstands? in for\b|\bstub(?:s|bed)?\b|\breplac(?:es|ing)\b|\bfakes?\b")


def case_left_out_is_named():  # P-20261223-b8e7
    rule(oracle_step(7), "oracle step 7", r"\b(?:leave|leaves|left|leaving) out\b|\bomit\w*\b|\bexclu\w+\b", r"\brun\b[^.]*\brehears\w+|\bresults?\b[^.]*\brehears\w+|\brehears\w+[^.]*\b(?:run|results?)\b",
         r"\b(?:reason|why)\b[^.]*\bcard\b|\bcard\b[^.]*\b(?:reason|why)\b", r"\bexception\b")


def case_neighbours_kept():
    """Rules beside the new ones, present before and after."""
    rule(oracle_step(4), "oracle step 4", r"\blist every level or state\b", r"\bas a gap on the card\b")
    rule(oracle_step(5), "oracle step 5", r"\bwitness for each case\b")
    rule(oracle_step(6), "oracle step 6", r"\boperator accepts a bounded attempt\b", r"\bcoverage exception\b")
    rule(oracle_step(7), "oracle step 7", r"\bfill in ## checks\b", r"\bexpected base outcomes\b", r"\bcommit the test and card together\b")
    rule(section(REVIEW, "3. Cold read"), "card review section 3", r"\bchanges what a criterion requires\b[^.]*\bnamed verifier check\b")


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
printf 'PASS: 426-oracle-race-values-and-neighbour-checks\n'
