#!/usr/bin/env bash
# Frozen contract for stage card 493. Each rule must sit in the numbered item or
# section where its reader meets it. The cases name required elements, not sentences.
#
# Usage: guidance-where-the-reader-meets-it-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/493-guidance-where-the-reader-meets-it.md
python3 -I - "$root" "$@" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
REVIEW = "skills/autometta-card-review/SKILL.md"
ORACLE = "skills/autometta-oracle/SKILL.md"
YOLO = "skills/yolo/SKILL.md"
TEMPLATE = "templates/stage-card.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def section(name, heading):
    """The visible text under one second-level heading. A comment does not count: an author deletes it."""
    text = re.sub(r"<!--.*?-->", "", (root / name).read_text(encoding="utf-8"), flags=re.S)
    found = [part for part in re.split(r"(?m)^(?=## )", text) if part.split("\n", 1)[0] == f"## {heading}"]
    require(len(found) == 1, f"{name}: expected one section named {heading}")
    return found[0]


def units(text):
    """List items and paragraphs, each on one lower-case line without markup."""
    parts = re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text)
    return [" ".join(re.sub(r"[*`]", "", part).lower().split()) for part in parts if part.strip()]


def items(name, heading, *numbers):
    """The list items and paragraphs of the numbered items named."""
    parts = [part for part in re.split(r"(?m)^(?=\d+\. )", section(name, heading)) if re.match(r"\d+\. ", part)]
    found = [part for part in parts if int(part.split(".", 1)[0]) in numbers]
    require(len(found) == len(numbers), f"{name}, {heading}: expected one item for each of {numbers}")
    return [unit for part in found for unit in units(part)]


def carried(where, candidates, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in candidates),
               key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


def case_prose_claims():  # P-20261227-d00c
    carried(f"{REVIEW}, item 12", items(REVIEW, "1. Interview, briefly", 12), r"\b(?:prose|documentation)\b", r"\bworker\b",
            r"\bbreak\b|\bcounter-?examples?\b|\bdisprove\b", r"\b(?:numbers?|figures?)\b", r"\bbounds?\b",
            r"\buniversal\b", r"\bsizes?\b", r"\bstart", r"\brenderers?\b", r"\btypical")


def case_xctest_counts():  # P-20261228-fced
    carried(f"{ORACLE}, step 4 or 5", items(ORACLE, "Procedure", 4, 5), r"\bxctest\b", r"\basync", r"\bswift 6\.4\b", r"\bxcode 27\.0 beta 5\b",
            r"\bverdict\b|\bpass(?:es)? or fail", r"\bcounts?\b|\bhow many\b", r"@mainactor\b", r"\bclass\b",
            r"\b(?:above|outside|before)\b[^.]*\b(?:frozen|markers?)\b", r"\btoolchain\b", r"\bexception\b|\bpermitted\b|\ballowed\b")


def case_outside_the_markers():
    """The skill's own list of what may stay outside the frozen block names the annotation too."""
    carried(f"{ORACLE}, step 4", items(ORACLE, "Procedure", 4),
            r"\bonly paths, fail\(\), temp-dir setup\b[^.]*@mainactor\b[^.]*\bstay outside\b",
            r"\bonly paths\b[^.]*\bfinal pass line\b[^.]*\bstay outside\b")


REMOVAL = (r"\brm\b", r"\b(?:plain|own)\b", r"\bexplicit path\b", r"\binside the (?:run )?(?:checkout|worktree)\b",
           r"\b(?:never|not)\b[^.]*\bsh -c\b", r"\bbash -c\b", r"\binline script\b",
           r"\bprompts?\b", r"\bno\b[^.]*\brule\b|\brule\b[^.]*\b(?:cannot|can't|never)\b|\bcannot inspect\b")  # and why


def case_removal_in_the_card():  # P-20261228-0d32
    found = units(section(TEMPLATE, "Constraints"))
    after = [index for index, unit in enumerate(found) if "<<list-of-hard-constraints>>" in unit]
    require(len(after) == 1, f"{TEMPLATE}, Constraints: the placeholder is there {len(after)} times")
    carried(f"{TEMPLATE}, Constraints, after the placeholder", found[after[0] + 1:], *REMOVAL)


def case_removal_in_yolo():  # P-20261228-0d32
    carried(f"{YOLO}, Deciding alone", units(section(YOLO, "Deciding alone")), *REMOVAL)


def case_kept():
    """Present before and after."""
    for name, heading, phrase in (
        (REVIEW, "1. Interview, briefly", "require the worker to list each changed sentence stating a number or rate beside the code line it rests on"),
        (ORACLE, "Procedure", "confirm that the case goes red there"),
        (ORACLE, "Procedure", "everything that decides the verdict goes inside the markers"),
        (YOLO, "Deciding alone", "a notice or a wake-up is a cue, never the evidence"),
        (TEMPLATE, "Out of scope", "<<list-of-explicitly-excluded-items>>"),
    ):
        require(any(phrase in unit for unit in units(section(name, heading))), f"{name}, {heading} lost: {phrase}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = False
for name in chosen:
    try:
        cases[name]()
    except AssertionError as error:
        print(f"FAIL: 493-guidance-where-the-reader-meets-it: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 493-guidance-where-the-reader-meets-it\n'
