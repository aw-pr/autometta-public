#!/usr/bin/env bash
# Frozen contract for stage card 514. The carding skills choose a route by size and risk
# before any preparation, and say when to stop preparing.
# It looks for each rule's elements in the right place. The verifier reads the meaning.
#
# Usage: choose-the-route-first-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/514-choose-the-route-first.md
python3 -I - "$root" "$@" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
REVIEW = "skills/autometta-card-review/SKILL.md"
DESIGN = "skills/autometta-run-design/SKILL.md"
ORACLE = "skills/autometta-oracle/SKILL.md"
WEEKLY = "skills/autometta-weekly-review/SKILL.md"
ROUTE = "Choose the route first"
LINK = "#choose-the-route-first"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def text(name):
    return re.sub(r"<!--.*?-->", "", (root / name).read_text(encoding="utf-8"), flags=re.S)


def section(name, heading):
    found = [part for part in re.split(r"(?m)^(?=## )", text(name)) if part.split("\n", 1)[0] == f"## {heading}"]
    require(len(found) == 1, f"{name}: expected one section named {heading}")
    return found[0]


def flat(value):
    return " ".join(re.sub(r"[*`]", "", value).lower().split())


def units(value):
    """List items, table rows and paragraphs, each on one lower-case line without markup."""
    return [flat(part) for part in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)|\n(?=\|)", value) if part.strip()]


def carried(where, candidates, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in candidates), key=len, default=list(patterns))
    require(not best, f"{where}: no single row, list item or paragraph carries the rule; the closest lacks {best}")


def route(*patterns):
    carried(f"{REVIEW}, {ROUTE}", units(section(REVIEW, ROUTE)), *patterns)


def case_comes_first():
    names = re.findall(r"(?m)^## (.*)$", text(REVIEW))
    require(ROUTE in names and names.index(ROUTE) < names.index("Preparation must earn its cost"),
            f"{REVIEW}: {ROUTE} does not stand before the preparation rules")
    route(r"\bsize\b", r"\brisk\b", r"\bnot\b[^.]*\b(?:folder|kind of file|file type)\b")


def case_in_chat():
    route(r"\bin chat\b", r"\boperator\b[^.|]*\b(?:present|here)\b", r"\bfew lines\b", r"\bno card\b", r"\bexisting tests?\b|\bby eye\b")


def case_small():
    route(r"\bsmall card\b", r"\b30\b[^.|]*\blines\b", r"\bnamed files\b", r"\bno (?:landed )?frozen test\b")


def case_never_small():
    route(r"\bnever\b", r"\btick\b", r"\blanding\b", r"\badmission\b", r"\bbudgets?\b|\bspend\b", r"\bcredentials?\b", r"\bpublish", r"\bstate\b")


def case_small_preparation():
    body = flat(section(REVIEW, ROUTE))
    for term in (r"\bone frozen test\b", r"\bbase[- ]red\b", r"\bone positive control\b", r"\bstrict lint\b", r"\bcard-test\b"):
        require(re.search(term, body), f"{REVIEW}, {ROUTE}: a small card's steps lack {term}")
    route(r"\bcold read\b", r"\bclaims closure\b", r"\boptional\b")
    route(r"\brehears", r"\bonly\b", r"\bread\b", r"\bchang")


def case_estimate():
    route(r"\bbefore\b[^.]*\b(?:author|writ|draft|prepar)", r"\btell the operator\b", r"\broute\b", r"\bpreparation\b", r"\bminutes\b|\btime\b",
          r"\bworker\b", r"\bverifier\b")


def case_stop():
    route(r"\btwice\b", r"\bstop\b", r"\bask\b|\boperator\b", r"\bqueue\b", r"\bin chat\b", r"\bcarry on\b|\bcontinue\b")


def case_finished_reference():
    route(r"\breference\b", r"\balready\b", r"\bfinished change\b", r"\boffer\b")


def case_operator_decides():
    route(r"\boperator\b", r"\bnames? (?:a|the) route\b|\basks? for a (?:card|route)\b", r"\bharness\b", r"\bword\b|\byes\b|\bapprov")


def case_tiers_follow():
    body = section(REVIEW, "Preparation by card tier")
    carried(f"{REVIEW}, Preparation by card tier", units(body), r"\bsmall\b", re.escape(LINK))


def case_pointers():
    for name, heading in ((DESIGN, "1. Decompose into cards"), (ORACLE, "Keep proof proportional"), (WEEKLY, "Procedure")):
        carried(f"{name}, {heading}", units(section(name, heading)), re.escape("autometta-card-review/skill.md" + LINK), r"\broute\b")
    carried(f"{DESIGN}, section 1", units(section(DESIGN, "1. Decompose into cards")), re.escape(LINK), r"\beach change\b", r"\bbefore\b")
    carried(f"{WEEKLY}, step 7", [u for u in units(section(WEEKLY, "Procedure")) if u.startswith("7.")], re.escape(LINK), r"\bin chat\b")


def case_kept():
    """Passes on the base: what bigger cards need does not change."""
    tier = flat(section(REVIEW, "Preparation by card tier"))
    for line in ("every card still requires strict lint", "base-red proof, a positive control and the oracle's negative-case cross-check"):
        require(line in tier, f"{REVIEW}: lost: {line}")
    require(re.search(r"full preparation is required on harness and ui cards", tier), f"{REVIEW}: larger harness and UI cards lost full preparation")


cases = {name[5:]: case for name, case in list(globals().items()) if name.startswith("case_")}
failed = 0
for name in sys.argv[2:] or cases:
    try:
        cases[name]()
        print(f"PASS {name}")
    except AssertionError as fault:
        failed += 1
        print(f"FAIL {name}: {fault}")
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
