#!/usr/bin/env bash
# Frozen contract for stage card 513. The fleet watcher proves its push route, corrects
# a stale reservation and knows two new signals; a worker reads a reservation from
# its card or live state.
# It looks for each rule's elements in the right place, in one list item or
# paragraph. The verifier reads the meaning.
#
# Usage: fleet-guidance-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/513-fleet-guidance.md
python3 -I - "$root" "$@" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
WATCH = "skills/watch-the-watchers/SKILL.md"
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


def item(name, heading, number):
    """The list items and paragraphs inside one numbered item."""
    parts = [part for part in re.split(r"(?m)^(?=\d+\. )", section(name, heading)) if part.startswith(f"{number}. ")]
    require(len(parts) == 1, f"{name}, {heading}: expected one item {number}")
    return units(parts[0])


def carried(where, candidates, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in candidates), key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


def case_push_route():  # P-20261229-3077
    carried(f"{WATCH}, step 3", item(WATCH, "Before the operator leaves", 3), r"\bpush\b", r"\btest\b[^.]*\bonce\b|\bonce\b[^.]*\btest\b|\bone test\b",
            r"\bbefore they (?:leave|go)\b|\bbefore the operator (?:leaves|goes)\b", r"\bnothing can reach\b|\bcannot be reached\b", r"\bwait\b")


def case_running_order():  # P-20261229-682c
    carried(f"{WATCH}, Talking to the repo chats", units(section(WATCH, "Talking to the repo chats")), r"\border\b", r"\bchanges?\b", r"\bcorrect\b",
            r"\b(?:every|each|any) shared file\b", r"\bhost\b", r"\bgpu\b", r"\breservations?\b", r"\bsame step\b")


def case_reservation_in_the_card():  # P-20261229-682c
    found = units(section(TEMPLATE, "Constraints"))
    after = [index for index, unit in enumerate(found) if "<<list-of-hard-constraints>>" in unit]
    require(len(after) == 1, f"{TEMPLATE}, Constraints: the placeholder is there {len(after)} times")
    carried(f"{TEMPLATE}, Constraints, after the placeholder", found[after[0] + 1:], r"\bhost\b", r"\bgpu\b", r"\breservations?\b", r"\bthis card\b",
            r"\blive state\b", r"\b(?:never|not)\b[^.]*\banother repo's handoff\b")


def case_new_signals():  # P-20261229-2eac, raised by card 512
    lines = section(WATCH, "Reading the picture").splitlines()
    for signal, words in (("fleet-owner-silent", (r"\btwo check-ins\b|\btwo check-in intervals\b", r"\breset\b")),
                          ("chat-held-at-prompt", (r"\bpermission\b", r"\bnever\b"))):
        rows = [line for line in lines if re.match(rf"\| [^|]*`{signal}`", line)]
        require(len(rows) == 1, f"{WATCH}: the signal table has {len(rows)} rows for {signal}, not one")
        cells = [cell.strip().lower() for cell in rows[0].strip().strip("|").split("|")]
        require(len(cells) == 3 and cells[1] == "the operator", f"{WATCH}: the {signal} row does not give the operator as its first owner")
        for word in words:
            require(re.search(word, cells[2]), f"{WATCH}: the {signal} row lacks {word}")


def case_kept():
    """Present before and after."""
    for name, heading, phrase in (
        (WATCH, "Before the operator leaves", "whether to send a push notification, for which of the cases under the operator, and any quiet hours"),
        (WATCH, "Talking to the repo chats", "a message carries no authority"),
        (WATCH, "Hard stops", "act on a repo whose chat is alive, beyond the one nudge and the answer to a question it sent you"),
        (TEMPLATE, "Constraints", "use plain rm with an explicit path inside the checkout"),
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
        print(f"FAIL: 513-fleet-guidance: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 513-fleet-guidance\n'
