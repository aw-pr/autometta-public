#!/usr/bin/env bash
# Frozen contract for stage card 414. Each rule must sit where the author,
# the attending chat or the fixer meets it, whole within three consecutive
# sentences. The cases name required elements, not sentences.
#
# Usage: author-fixer-and-cutover-guidance-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/414-author-fixer-and-cutover-guidance.md
python3 -B - "$root" "$scratch" "${1:-}" <<'PY'
import json
import os
import re
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "414-author-fixer-and-cutover-guidance"
ORACLE = "skills/autometta-oracle/SKILL.md"
REVIEW = "skills/autometta-card-review/SKILL.md"
YOLO = "skills/yolo/SKILL.md"
TEMPLATE = "templates/stage-card.md"
FIXER = "templates/fixer-prompt.md"
CONTROL = r"\bpositive controls?\b"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel, comments=False):
    text = (root / rel).read_text(encoding="utf-8")
    return text if comments else re.sub(r"<!--.*?-->", "", text, flags=re.S)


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


def silent(text, where, *patterns):
    for sentence in sentences(text):
        for pattern in patterns:
            require(not re.search(pattern, sentence), f"{where}: still says: {sentence[:160]}")


def case_positive_control():  # P-20261218-aa3e
    rule(oracle_step(6), "oracle step 6", CONTROL, r"\b(?:every|each)\b[^.]*\bcase\b", r"\bbefore\b[^.]*\bdigest\b",
         r"\bpass(?:es|ed|ing)?\b", r"\bstub\b", r"\bthrowaway\b|\bdisposable\b", r"\bprerequisite\b")
    rule(oracle_step(6), "oracle step 6", r"\bred\b[^.]*\b(?:not|cannot|never|alone)\b", r"\bcan pass\b|\bcould pass\b|\bpassable\b")


def case_missing_control_is_a_question():  # P-20261218-aa3e
    rule(section(REVIEW, "2. The oracle"), "card review section 2", CONTROL, r"\bopen decisions?\b", r"\blands?\b",
         r"\b(?:not|never)\b[^.]*\bnote\b", r"\boperator\b")


def case_old_default_gone():  # P-20261218-aa3e
    silent(oracle_step(6), "oracle step 6", r"\bbase red and assertion review are the default proof\b",
           r"\bwhen the card names a risk that needs a positive control\b")
    silent(re.sub(r"<!--|-->", "\n\n", read(TEMPLATE, comments=True)), TEMPLATE, r"\badd positive proof if\b")
    proof = re.search(r"(?s)<!--((?:(?!-->).)*?Oracle proof(?:(?!-->).)*)-->\s*- \*\*Oracle proof:\*\*", read(TEMPLATE, comments=True))
    require(proof, f"{TEMPLATE}: the Oracle proof line lost its instruction")
    rule(proof[1], f"{TEMPLATE}, Oracle proof", r"\bfails on the base\b", CONTROL)
    every = [s for s in sentences(section(REVIEW, "Preparation by card tier")) if s.startswith("every card still requires")]
    require(len(every) == 1 and re.search(CONTROL, every[0]), "card review, card tiers: the every-card steps omit the positive control")
    require(all(re.search(p, every[0]) for p in ("strict lint", "card-test", "base-red", "cross-check")), "card review, card tiers: an every-card step is gone")
    rule(section(ORACLE, "Done when"), "oracle, Done when", CONTROL, r"\b(?:every|each)\b[^.]*\bcase\b")


def case_exception_kept():  # P-20261218-aa3e
    rule(oracle_step(6), "oracle step 6", r"\boperator accepts a bounded attempt\b", r"\bcoverage exception\b")
    require("larger test, reference implementation" in " ".join(section(ORACLE, "Keep proof proportional").split()),
            "oracle, Keep proof proportional: the named-risk rule for a larger build is gone")


def superseding():
    return section(ORACLE, "Superseding frozen assertions")


def case_named_amendment():  # P-20261222-9b86
    where = "oracle, Superseding"
    rule(superseding(), where, r"\bworker\b", r"\bearlier card", r"\bnew card\b[^.]*\bnam|\bnam\w+\b[^.]*\bnew card\b|\bauthoris\w+\b[^.]*\bnew card\b",
         r"\b(?:every|each) (?:change|assertion|row)\b", r"\bno others?\b|\bnothing else\b|\bclosed\b", r"\bold digest\b",
         r"\b(?:its|the|that card's|that) (?:frozen |contract )?test\b", r"\bold and new\b|\bbefore and after\b|\bold\b[^.]*\bexpect\w*\b[^.]*\bnew\b")
    rule(superseding(), where, r"\bowners\b[^.]*\bcase\b|\bcase\b[^.]*\bowners\b", r"\bnew digest\b", r"\bverifier\b[^.]*\bcompares?\b")


def case_no_other_edit():  # P-20261222-9b86
    where = "oracle, Superseding"
    front = " ".join(read(ORACLE).split("\n# ")[0].lower().split())
    require(re.search(r"\bworker\b[^.]*\b(?:never|not)\b[^.]*\bown\b", front),
            f"{ORACLE}: the description still bars a worker from every frozen block")
    silent(superseding(), where, r"^(?:a|the) worker never edits (?:the|a|any) frozen block\.$")
    rule(superseding(), where, r"\bworker\b[^.]*\b(?:never|not)\b[^.]*\bedits?\b[^.]*\bfrozen\b|\bworker\b[^.]*\bedits?\b[^.]*\bonly\b",
         r"\b(?:never|not)\b[^.]*\b(?:its|the new card's|this card's) own\b", r"\borchestrator\b")
    rule(superseding(), where, r"\bstays red until\b", r"\bbefore queueing\b|\borchestrator\b", r"\bgreen\b[^.]*\bcheck\b")


def case_route_teardown():  # P-20261223-1afa
    rule(section(ORACLE, "Browser cases"), "oracle, Browser cases", r"\broute\b", r"\bbefore\b[^.]*\b(?:ends|closes)\b",
         r"\bunrouteall\(\{ ?behavior: ?[\"']ignoreerrors[\"'] ?\}\)", r"\bprefetch\b|\blate\b")


def case_cutover_rehearsal():  # P-20261223-67e0
    where = "yolo, Deciding alone"
    text = section(YOLO, "Deciding alone")
    rule(text, where, r"\bbuild clone\b", r"\b(?:each|every) landing\b", r"\blive\b[^.]*\bbranch\b|\bbranch\b[^.]*\blive\b", r"\bbefore the cutover\b")
    rule(text, where, r"\bfetch\w*\b", r"\blive\b", r"\bgit merge\b[^.]*--no-commit\b", r"\bgit merge\b[^.]*--no-ff\b", r"\bdetached\b", r"\bthrowaway\b[^.]*\bworktree\b")
    rule(text, where, r"\bconflict\w*\b[^.]*\boperator\b|\boperator\b[^.]*\bconflict", r"\b(?:never|not)\b[^.]*\b(?:resolve|commit)", r"\bfiles?\b")


def instructions():
    return read(FIXER).split("## This dispatch")[0]


def case_unreproduced_criterion():  # P-20261223-dc84
    rule(instructions(), FIXER, r"\b(?:every|each) failed criterion\b[^.]*\bown entry\b", r"\bcriteria\b",
         r"\b(?:not|never|cannot)\b[^.]*\breproduc|\breproduc\w*\b[^.]*\b(?:not|never|cannot)\b", r"\bred\b", r"\battempts\b[^.]*\bload\b|\bload\b[^.]*\battempts\b")
    rule(instructions(), FIXER, r"\breproduc\w*\b[^.]*\bbefore editing\b", r"\b(?:if|unless|except|when|where)\b[^.]*\b(?:not|cannot|never)\b[^.]*\breproduc|\b(?:if|unless|except|when|where)\b[^.]*\breproduc\w*[^.]*\b(?:not|cannot|never|fails?)\b")
    rule(instructions(), FIXER, r"\breproduc", r"\bdispatch base\b", r"\bgreen\b", r"\bswe(?:pt|ep)\b")


def case_form_is_collected():  # P-20261223-dc84
    """The form the prompt gives is one the collector accepts. Without the entry it refuses."""
    path, commit = scratch / "envelope.json", "a" * 40
    plan = {"episode": {"stage": "99-example", "preserved": commit}, "failed_criteria": [{"id": 8}, {"id": 10}]}
    run = dict(command="bash check.sh", observed="exit 0, 21 passed")
    repaired = dict(criterion="10", red=dict(run, observed="exit 1"), green=run, defect_class="prefix rule", swept=[], sweep_note="one caller")
    absent = dict(criterion="8", red=dict(run, observed="did not reproduce in 4 attempts at load 12 to 34"), green=run,
                  defect_class="not reproduced", swept=[dict(run, member="the same command on the dispatch base")])

    def collect(criteria):
        data = dict(stage_id="99-example", round=1, fixer_identity="Fixture", started_from=commit, status="fixed", criteria=criteria)
        path.write_text(json.dumps(data))
        os.utime(path, (100, 100))
        result = subprocess.run([sys.executable, "-B", str(root / "scripts/lib/reassessment.py"), "fix-envelope", str(path), "1", "99"],
                                input=json.dumps(plan), text=True, capture_output=True, timeout=60)
        require(result.returncode == 0, "the collector did not run: " + result.stderr.strip()[-200:])
        return json.loads(result.stdout)["status"]

    require(collect([absent, repaired]) == "fixed", "the collector refuses an entry for a criterion that did not reproduce")
    require(collect([repaired]) == "refused", "the collector accepts a round with no entry for a failed criterion")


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
printf 'PASS: 414-author-fixer-and-cutover-guidance\n'
