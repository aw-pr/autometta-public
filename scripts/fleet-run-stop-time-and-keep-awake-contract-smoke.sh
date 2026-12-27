#!/usr/bin/env bash
# Frozen contract for stage card 460. Each rule must sit in the section the
# fleet watcher reads at that step, whole within one paragraph or list item. The
# cases name required elements, not sentences.
#
# Usage: fleet-run-stop-time-and-keep-awake-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/460-fleet-run-stop-time-and-keep-awake.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "460-fleet-run-stop-time-and-keep-awake"
SKILL = "skills/autometta-fleet-run/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def text():
    return re.sub(r"<!--.*?-->", "", (root / SKILL).read_text(encoding="utf-8"), flags=re.S)


def section(heading):
    """Body of the one level-2 section with exactly this heading."""
    found = [part for part in re.split(r"(?m)^(?=## )", text()) if part.split("\n", 1)[0] == "## " + heading]
    require(len(found) == 1, f"{SKILL}: expected one section headed '{heading}', found {len(found)}")
    return found[0].split("\n", 1)[1]


def rules(body):
    """List items and paragraphs, each on one lower-case line without markup."""
    units = re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", body)
    return [" ".join(re.sub(r"[*`]", "", unit).lower().split()) for unit in units if unit.strip()]


def rule(heading, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in rules(section(heading))),
               key=len, default=list(patterns))
    require(not best, f"{heading}: no single paragraph or list item carries the rule; the closest lacks {best}")


def case_child_sets_the_stop_time():  # P-20261223-61c6
    rule("Start the chats", r"carr(?:y|ied)[- ]forward|notes", r"stop time", r"\bnames? (?:you|it|your session|its session)\b", r"lease_until",
         r"\b(?:not|differs?|missing|lacks?|other than)\b", r"--lease-until", r"own session", r"step 3", r"repo slot", r"run slot", r"--run(?![-\w])")


def case_left_alone_is_qualified():  # P-20261223-61c6
    bare = []
    for unit in rules(text()):
        hits = [part for part in re.split(r"(?<=[.!?:]) ", unit)
                if re.search(r"left alone|leaves? (?:it|that|the) (?:registration )?alone", part)
                and not re.search(r"another (?:live )?(?:chat|owner)", part)]
        if hits and not ("lease_until" in unit and "stop time" in unit):
            bare.append(unit)
    require(not bare, f"a registration is still left alone whatever its lease_until: {bare[:1]}")


def case_watcher_reads_lease_back():  # P-20261223-61c6
    rule("Take the watch", r"stop time", r"\b(?:each|every)\b[^.]*\blease_until\b|\blease_until\b[^.]*\b(?:each|every)\b",
         r"\blease_until\b[^.]*\b(?:equals?|matches|is)\b", r"\battending\b[^.]*\bslots?\b|\bslots?\b[^.]*\battending\b",
         r"\brepo slot\b[^.]*\brun slot\b|\brun slot\b[^.]*\brepo slot\b",
         r"another (?:live )?(?:chat|owner)", r"left alone|leaves? (?:it|that|the)[^.]*alone|as it is|unchanged|need not match|not required to match")


def case_mismatch_is_recovered():  # P-20261223-61c6
    rule("Take the watch", r"\bkeep\b", r"\bexists\b", r"lease_until", r"\bsend\b|\bmessage\b", r"--lease-until", r"own session",
         r"\boperator\b", r"attach|reconnect", r"read(?:s|ing)? (?:it |the slot |them )?back|read back",
         r"before (?:they|the operator) leaves?")


def case_keep_awake_end_is_read():  # P-20261223-4fed
    rule("Start the chats", r"\bhost\b", r"sleepdisabled", r"keep-awake", r"\bends?\b", r"scheduled start|run's start|start time",
         r"stop time", r"\bgap\b", r"\boperator\b", r"before (?:they|the operator) leaves?")


def case_neighbours_kept():
    """Rules beside the new ones, present before and after."""
    rule("Start the chats", r"register the calling chat first", r"the operator must be present", r"read status back")
    rule("Start the chats", r"the brief is the launch prompt", r"evaluated inside the child")
    rule("Start the chats", r"waiting for trust", r"first launch")
    rule("Take the watch", r"run the plan again", r"do not launch another chat", r"native receipt")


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
printf 'PASS: 460-fleet-run-stop-time-and-keep-awake\n'
