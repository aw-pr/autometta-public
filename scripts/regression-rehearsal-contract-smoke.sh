#!/usr/bin/env bash
# Frozen contract for stage card 398. The rehearsal rules must sit where a card
# author meets them, each whole within three consecutive sentences. The cases
# name required elements, not sentences.
#
# Usage: regression-rehearsal-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/398-regression-rehearsal.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "398-regression-rehearsal"
REVIEW = "skills/autometta-card-review/SKILL.md"
ORACLE = "skills/autometta-oracle/SKILL.md"
STAND = r"\bstand-in\b"
EVERY = r"\b(?:every|each|all)\b"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)


def section(rel, start):
    """Body of the one level-2 section whose heading starts with `start`."""
    found = [part for part in re.split(r"(?m)^(?=## )", read(rel)) if part.startswith("## " + start)]
    require(len(found) == 1, f"{rel}: expected one section headed '{start}', found {len(found)}")
    return found[0]


def step(number):
    """One numbered step of the oracle Procedure."""
    found = [part for part in re.split(r"(?m)^(?=\d+\. )", section(ORACLE, "Procedure"))
             if part.startswith(f"{number}. ")]
    require(len(found) == 1, f"{ORACLE}: expected one Procedure step {number}")
    return found[0]


def sentences(text):
    text = re.sub(r"\]\([^)]*\)", "]", text)
    flat = " ".join(re.sub(r"[*`]", "", text).split())
    return [part.lower() for part in re.split(r"(?<=[.!?])\s+(?=[A-Z\"'(\[])", flat)]


def rule(text, where, *patterns):
    parts = sentences(text)
    for index in range(len(parts)):
        window = " ".join(parts[index:index + 3])
        if all(re.search(pattern, window) for pattern in patterns):
            return
    raise AssertionError(f"{where}: no three consecutive sentences carry all of {list(patterns)}")


def links(text, target):
    """The text links to the heading `target` names, and that heading exists."""
    rel, anchor = target
    found = re.findall(r"\]\(([^)#\s]*)#([\w-]+)\)", text)
    require(any(name == anchor and (path or rel).endswith(rel) for path, name in found),
            f"no link to #{anchor} in {rel}")
    headings = {re.sub(r"[^a-z0-9 -]", "", head.lower()).strip().replace(" ", "-")
                for head in re.findall(r"(?m)^#{2,3} (.*)$", read("skills/" + rel))}
    require(anchor in headings, f"{rel} has no heading for #{anchor}")


def rehearsal():
    """The body of `### Regression rehearsal`, inside card review section 2."""
    found = re.split(r"(?m)^### Regression rehearsal\s*$", section(REVIEW, "2. The oracle"))
    require(len(found) == 2, f"{REVIEW}: section 2 has {len(found) - 1} headings '### Regression rehearsal', want 1")
    return re.split(r"(?m)^### ", found[1])[0]


def case_admission():
    rule(rehearsal(), "Regression rehearsal", STAND,
         r"\b(?:not|never)\b[^.]*\b(?:admit\w*|queued?)\b[^.]*\b(?:until|before)\b|\b(?:admit\w*|queued?)\b[^.]*\bonly (?:after|once|when)\b",
         EVERY + r"[^.]*\btests?\b[^.]*\b(?:break|breaks|turn red)\b", r"\b(?:run|ran)\b")


def case_checks_as_written():
    rule(rehearsal(), "Regression rehearsal", STAND, EVERY + r"[^.;]*## checks",
         r"## checks[^.;]*(?:as written|exactly|literal)|(?:as written|exact|literal)[^.;]*## checks", r"regression")


def case_tests_outside_checks():
    rule(rehearsal(), "Regression rehearsal", STAND, r"## checks",
         r"\b(?:every|each|all|any) other\b[^.;]*\btests?\b[^.;]*\b(?:reads?|runs?|exercises?|covers?|uses?)\b[^.;]*\bchang")


def case_pinned_digest():
    rule(rehearsal(), "Regression rehearsal", STAND, r"\bamend", r"\bold digest\b", r"\b(?:pin|pins|pinned|carry|carries|names?)\b",
         r"\b(?:search|searching|grep)\b", r"\bscripts/", r"\bstage-cards/")


def case_uncommitted():
    rule(rehearsal(), "Regression rehearsal", STAND, r"\buncommitted\b", r"\b(?:worker|candidate)\b", r"\bhead\b")


def case_new_red():
    rule(rehearsal(), "Regression rehearsal", STAND, r"\bgreen\b[^.]*\bbase\b", r"\bred\b", r"\bdesign\b", r"\bamendment\b",
         r"\bon the card\b", r"\b(?:run|rerun)\b[^.]*\bagain\b|\brerun\b")
    links(rehearsal(), ("autometta-oracle/SKILL.md", "superseding-frozen-assertions"))


def case_recorded():
    rule(rehearsal(), "Regression rehearsal", r"\brecord\b", EVERY + r"[^.]*\bcommand", r"\bbase\b[^.]*\bstand-in\b[^.]*\bexit|\bexit[^.]*\bbase\b[^.]*\bstand-in\b")


def case_tier_and_cost():
    text = rehearsal()
    links(text, ("autometta-card-review/SKILL.md", "preparation-by-card-tier"))
    own = r"card's (?:own )?(?:frozen )?test"
    rule(text, "Regression rehearsal", STAND, r"\b(?:reason|risk|justif\w+)\b",
         r"\bsmallest\b[^.]*(?:" + own + r"[^.]*\b(?:green|pass(?:es)?)\b|\b(?:green|pass(?:es)?)\b[^.]*" + own + ")",
         r"\bdisposable|\bscratch|\bthrowaway")
    for sentence in sentences(text):
        require(not (re.search(r"\bevery card\b|\bordinary\b", sentence) and re.search(STAND + r"|rehears", sentence)),
                "Regression rehearsal: restates which tiers rehearse: " + sentence)


def case_unrehearsed():
    """No stand-in: blocked unless the existing exception is authorised, then a gap with its reason."""
    text = rehearsal()
    links(text, ("autometta-oracle/SKILL.md", "keep-proof-proportional"))
    rule(text, "Regression rehearsal", STAND, r"\bmost of the worker's job\b",
         r"(?=[^.]*\b(?:blocked|do not admit|not admitted)\b)(?=[^.]*\b(?:unless|until|without)\b)"
         r"(?=[^.]*\bauthoris)(?=[^.]*\bbounded attempt\b)(?=[^.]*\bcoverage exception\b)",
         r"\brecord\b[^.]*\bcard\b", r"\brecord\b[^.]*\bgap\b", r"\brecord\b[^.]*\breason\b")


def case_review_done_when():
    rule(section(REVIEW, "Done when"), "card review, Done when",
         EVERY + r"[^.]*\btests?\b[^.]*\bbreak\b[^.]*\brun\b[^.]*\bstand-in\b",
         r"\bred\b[^.]*\b(?:designed out|resolved|design change|fixed)\b[^.]*\bamendment\b",
         r"\bgap\b[^.]*\bauthoris|\bauthoris[^.]*\bgap\b")


def case_oracle_step_six():
    text = step(6)
    rule(text, "oracle step 6", STAND, r"\bexisting tests\b", r"\bnot enough\b|\bnot sufficient\b|\bas well\b|\btoo\b", r"\brehears")
    links(text, ("autometta-card-review/SKILL.md", "regression-rehearsal"))


def case_oracle_superseding():
    rule(section(ORACLE, "Superseding frozen assertions"), "oracle, Superseding frozen assertions",
         r"\b(?:search|grep)\b", r"\btests\b", r"\bcards\b", r"\bold digest\b", r"\b(?:another|other) card", r"\bpin",
         r"\bamend (?:that|it|each|every|the)\b", r"\brepeat\b|\bagain\b|\bin turn\b")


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
printf 'PASS: 398-regression-rehearsal\n'
