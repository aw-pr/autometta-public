#!/usr/bin/env bash
# Usage: oracle-fixture-controls-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/372-oracle-fixture-controls.md
python3 -I - "${1:-all}" <<'PYTHON'
from pathlib import Path
import re
import sys

STAGE = "372-oracle-fixture-controls"
skill = Path("skills/autometta-oracle/SKILL.md").read_text()


def section(text, heading):
    """Body of the one level-2 heading matching the pattern."""
    found = [part for part in re.split(r"(?m)^## ", text)[1:]
             if re.search(heading, part.split("\n", 1)[0], re.I)]
    if len(found) != 1:
        raise ValueError(f"{len(found)} sections have a heading matching '{heading}', want 1")
    return found[0].split("\n", 1)[1]


def step(number):
    """Numbered step of the Procedure, up to the next step."""
    parts = re.split(r"(?m)^(\d+)\. ", section(skill, r"^procedure$"))
    bodies = [body for key, body in zip(parts[1::2], parts[2::2]) if key == str(number)]
    if len(bodies) != 1:
        raise ValueError(f"the Procedure has {len(bodies)} steps numbered {number}, want 1")
    return bodies[0]


def rules(text):
    """List items and paragraphs, each on one line without markup."""
    units = re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text)
    return [" ".join(re.sub(r"[*`]", "", unit).lower().split()) for unit in units if unit.strip()]


def one_rule(text, where, *patterns):
    """One list item or paragraph states every part of the rule."""
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in rules(text)),
               key=len, default=list(patterns))
    if best:
        raise ValueError(f"{where} has no single rule covering all parts; the closest lacks {best}")


def in_order(*headings):
    """The sections with these headings follow one another in this order."""
    titles = re.findall(r"(?m)^## (.*)$", skill)
    places = [next((n for n, title in enumerate(titles) if re.search(h, title, re.I)), -1) for h in headings]
    if -1 in places or places != sorted(places):
        raise ValueError(f"the sections {headings} are missing or out of order")


def linked(text, where, heading):
    """A Markdown link in text resolves to the one section with that heading."""
    section(skill, heading)
    title = next(line[3:] for line in skill.splitlines()
                 if line.startswith("## ") and re.search(heading, line[3:], re.I))
    slug = re.sub(r"[^\w\- ]", "", title.strip().lower()).replace(" ", "-")
    if f"](#{slug})" not in text:
        raise ValueError(f"{where} does not link to #{slug}")


def case_reported_wording():  # P-20261125-d241
    one_rule(step(4), "step 4", r"report", r"wording", r"unshortened|verbatim|in full|exact", r"negative", r"accepted")


def case_injection():  # P-20261126-e4a4
    one_rule(step(4), "step 4", r"inject", r"delay", r"failure", r"\bpaths?\b", r"each|every", r"control")


def case_banned_pattern():  # P-20261218-7528
    one_rule(step(4), "step 4", r"grep|search", r"banned", r"pattern|regex", r"card", r"literals", r"before")


def case_fixture_schema():  # P-20261126-fd6e, P-20261201-68f5
    one_rule(step(4), "step 4", r"fixture", r"validate", r"production schema", r"writer", r"before")


def case_precision():  # P-20261123-575b
    one_rule(step(4), "step 4", r"reference", r"precision", r"seeds", r"units", r"band|threshold|bound", r"before")


def case_retention_clock():  # P-20261218-d0fd
    one_rule(step(4), "step 4", r"retention|history window|age limit", r"relative", r"clock", r"fixed date")


def case_outside_repository():  # P-20261219-700d
    one_rule(step(4), "step 4", r"\b(no|not|never|nothing)\b[^.]*outside the repository", r"sibling", r"card-test")


def case_launch_forms():  # P-20261129-7b16
    one_rule(step(4), "step 4", r"launch", r"\b(each|every)\b", r"script", r"module", r"fails? closed", r"wrong")


def case_file_identity():  # P-20261216-4565
    one_rule(step(4), "step 4", r"inode", r"mtime", r"rename", r"round trip", r"same-byte", r"control")


def case_untouched_directory():  # P-20261216-a92b
    one_rule(step(4), "step 4", r"untouched", r"loader", r"empty program|no-op", r"environment", r"extra (write|file)")


def case_control_mutant():  # P-20261208-c791
    one_rule(step(5), "step 5", r"control", r"negative", r"skips", r"\bgate\b", r"\bred\b", r"\bbase\b")


def case_supersede():  # P-20261124-9224
    heading = r"^supersed"
    body = section(skill, heading)
    linked(step(3), "step 3", heading)
    in_order(r"disputes the test$", heading)
    where = "the superseding section"
    one_rule(body, where, r"operator", r"written", r"quote", r"only")
    one_rule(body, where, r"authorised change", r"weaken", r"historical", r"forbidden|never|not allowed", r"without")
    one_rule(body, where, r"grep", r"every frozen test", r"moves", r"carried forward")
    one_rule(body, where, r"earlier card", r"\bold\b", r"\bnew\b", r"digests?")
    one_rule(body, where, r"\bred\b", r"until", r"lands", r"green")
    one_rule(body, where, r"orchestrator", r"worker", r"\b(never|not)\b")


cases = {name.removeprefix("case_"): run for name, run in list(globals().items())
         if name.startswith("case_")}
selected = sys.argv[1]
if selected != "all" and selected not in cases:
    sys.exit(f"unknown case {selected}")
failed = False
for name, run in cases.items():
    if selected in ("all", name):
        try:
            run()
        except ValueError as error:
            print(f"FAIL: {STAGE}: {name}: {error}", file=sys.stderr)
            failed = True
        else:
            print(f"PASS {name}")
sys.exit(int(failed))
PYTHON
# AUTOMETTA-CONTRACT-END

printf 'PASS: 372-oracle-fixture-controls\n'
