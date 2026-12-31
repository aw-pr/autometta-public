#!/usr/bin/env bash
# Frozen contract for stage card 508. The oracle and card review skills say how to guard
# a picture, a moved piece of code and a browser seat.
# It looks for each rule's elements in the right place, in one list item or
# paragraph. The verifier reads the meaning.
#
# Usage: ui-and-moved-code-guidance-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/508-ui-and-moved-code-guidance.md
python3 -I - "$root" "$@" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
ORACLE = "skills/autometta-oracle/SKILL.md"
REVIEW = "skills/autometta-card-review/SKILL.md"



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


def item(name, heading, number):
    """The list items and paragraphs inside one numbered item."""
    parts = [part for part in re.split(r"(?m)^(?=\d+\. )", section(name, heading)) if part.startswith(f"{number}. ")]
    require(len(parts) == 1, f"{name}, {heading}: expected one item {number}")
    return units(parts[0])


def carried(where, candidates, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in candidates), key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


def case_picture_unchanged():  # P-20261228-0bbb
    carried(f"{ORACLE}, Browser cases", units(section(ORACLE, "Browser cases")), r"\bunchanged\b", r"\bbase build\b", r"\bsame run\b",
            r"\b(?:hash|literal)\b", r"\bapproved\b", r"\bsupersed", r"\bcard\b")


def case_first_visit():  # P-20261228-64dc
    carried(f"{ORACLE}, Browser cases", units(section(ORACLE, "Browser cases")), r"\bfirst visit\b", r"\bno saved settings\b",
            r"\bat least one\b", r"\brender")


def case_opening_or_preset():  # P-20261228-64dc
    carried(f"{ORACLE}, Browser cases", units(section(ORACLE, "Browser cases")), r"\bopening\b", r"\bpresets?\b", r"\blist\b", r"\brerun\b",
            r"\bseed", r"\bcontracts?\b")


def case_moved_code():  # P-20261228-b3e8
    carried(f"{REVIEW}, item 5", item(REVIEW, "1. Interview, briefly", 5), r"\bmov(?:es|ed|ing)\b", r"\bmodules?\b", r"\bthreads?\b", r"\bworkers?\b",
            r"\bfrozen tests?\b", r"\bhooks?\b", r"\broutes?\b", r"\bpatch(?:es)?\b", r"\balready[- ]red\b", r"\beach\b", r"\bstill captures?\b")


def case_every_engine():  # the probe half of P-20261228-0ab4
    carried(f"{REVIEW}, item 2", item(REVIEW, "1. Interview, briefly", 2), r"\bui card\b", r"\bcodex verifier\b", r"\bevery browser engine\b",
            r"\bfrozen spec\b", r"\bdispatched codex seat\b", r"\bbefore queue?ing\b", r"\bcard-test\b[^.]*\b(?:skips?|does not)\b")


def case_said_once():
    """Each rule is in one of the three skills, not repeated across them."""
    text = {name: " ".join(re.sub(r"[*`]", "", (root / name).read_text()).lower().split())
            for name in (ORACLE, REVIEW, "skills/autometta-run-design/SKILL.md")}
    for phrase in ("no saved settings", "every browser engine", "still capture"):
        found = [name for name in text if phrase in text[name]]
        require(len(found) == 1, f"{phrase!r} is in {len(found)} of the three skills, not one: {found}")


def case_kept():
    """Present before and after."""
    for name, heading, phrase in (
        (ORACLE, "Browser cases", "read it over at least ten cold loads with other gpu work running"),
        (ORACLE, "Browser cases", "judge colour and visibility from screenshot pixels in webkit as well as chromium"),
        (REVIEW, "1. Interview, briefly", "check that the browser launches"),
        (REVIEW, "1. Interview, briefly", "ask which browser the operator uses for review"),
        (REVIEW, "1. Interview, briefly", "grep its consumers and read them"),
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
        print(f"FAIL: 508-ui-and-moved-code-guidance: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 508-ui-and-moved-code-guidance\n'
