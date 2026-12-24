#!/usr/bin/env bash
# Frozen contract for stage card 459. Each rule must sit in the section the
# author reads at that step, whole within one list item or paragraph. The cases
# name required elements, not sentences.
#
# Usage: oracle-browser-evidence-and-refreeze-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/459-oracle-browser-evidence-and-refreeze.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "459-oracle-browser-evidence-and-refreeze"
ORACLE = "skills/autometta-oracle/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def section(heading):
    """Body of the one level-2 section with exactly this heading."""
    text = re.sub(r"<!--.*?-->", "", (root / ORACLE).read_text(encoding="utf-8"), flags=re.S)
    found = [part for part in re.split(r"(?m)^(?=## )", text) if part.split("\n", 1)[0] == "## " + heading]
    require(len(found) == 1, f"{ORACLE}: expected one section headed '{heading}', found {len(found)}")
    return found[0].split("\n", 1)[1]


def step(number):
    found = [part for part in re.split(r"(?m)^(?=\d+\. )", section("Procedure")) if part.startswith(f"{number}. ")]
    require(len(found) == 1, f"{ORACLE}: expected one Procedure step {number}")
    return found[0]


def rules(text):
    """List items and paragraphs, each on one lower-case line without markup."""
    units = re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text)
    return [" ".join(re.sub(r"[*`]", "", unit).lower().split()) for unit in units if unit.strip()]


def rule(text, where, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in rules(text)),
               key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


def case_scrollbars_around_hydration():  # P-20261224-6d9d
    rule(section("Browser cases"), "Browser cases", r"hydrat", r"before and after", r"horizontal", r"position", r"width",
         r"with and without", r"scrollbar", r"--hide-scrollbars", r"innerwidth", r"clientwidth",
         r"(?:each|both|every) (?:browser )?engine", r"breakpoint", r"neighbour|either side")


def case_trace_capture_rehearsed():  # P-20261224-8866
    rule(section("Browser cases"), "Browser cases", r"\btrac(?:e|es|ing)\b", r"custom (?:browser )?(?:context|fixture)",
         r"rehears", r"trace mode|tracing on|with tracing", r"runtime", r"\b(?:open|inspect)\w*\b[^.]*\b(?:artefact|artifact|archive|trace)",
         r"\brecord\w*\b[^.]*\bversion\b|\bversion\b[^.]*\brecord\w*\b", r"\bbefore\b[^.]*\brequir\w*|\brequir\w*[^.]*\bbefore\b",
         r"\b(?:library|playwright)\b[^.]*\btrac\w+|\bcontext trac\w+", r"\bfail\w*\b", r"same actions")


def case_clipped_edges_probed():  # P-20261224-131c
    rule(section("Browser cases"), "Browser cases", r"clipped|cropped", r"\bedges?\b", r"\bpixels?\b", r"screenshot",
         r"\bangles\b", r"both engines|each engine", r"fallback", r"\bcontrol\b", r"unsupported", r"\bfail\w*\b", r"known-good")


def case_export_probe_compiles_both_ways():  # P-20261224-b208
    rule(step(4), "oracle step 4", r"typescript", r"\bexport\b", r"type-?check|compil", r"\babsent\b",
         r"\bcallable\b|\bconcrete\b", r"stand-in", r"before (?:you |the )?freez\w+", r"\blookup\b", r"production|consumer")


def case_moved_case_map():  # P-20261208-b19d
    rule(section("Superseding frozen assertions"), "Superseding frozen assertions", r"\bbatch\b", r"re-?fr(?:ee|o)z\w+",
         r"moved-case map|map of (?:the )?moved cases", r"removed from|moves? from|leaves", r"before\b[^.]*\bdispatch",
         r"oracle authors?", r"\bamend\w+", r"\breceiv\w+")


def case_neighbours_kept():
    """Rules beside the new ones, present before and after."""
    rule(section("Browser cases"), "Browser cases", r"computed style does not prove", r"webkit", r"chromium", r"siblings")
    rule(section("Browser cases"), "Browser cases", r"steady layout", r"position", r"tested width")
    rule(step(4), "oracle step 4", r"validate representative fixture records", r"production schema")
    rule(section("Superseding frozen assertions"), "Superseding frozen assertions",
         r"a worker never edits its own card's frozen block", r"old digest", r"owners case")
    rule(section("Superseding frozen assertions"), "Superseding frozen assertions", r"grep every frozen test", r"carried forward")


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
printf 'PASS: 459-oracle-browser-evidence-and-refreeze\n'
