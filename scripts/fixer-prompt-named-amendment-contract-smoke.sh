#!/usr/bin/env bash
# Frozen contract for stage card 433. The fixer prompt keeps a fixer out of its
# own card and that card's frozen block, and lets it into an earlier card's
# only where the card names the amendment. Cases name elements, not sentences.
#
# Usage: fixer-prompt-named-amendment-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/433-fixer-prompt-named-amendment.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "433-fixer-prompt-named-amendment"
TEMPLATE = "templates/fixer-prompt.md"
EXCEPT = r"\b(?:except|unless|only)\b"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def paragraphs():
    """What every fixer receives: no comments, no per-dispatch block."""
    text = re.sub(r"<!--.*?-->", "", (root / TEMPLATE).read_text(), flags=re.S).split("\n## This dispatch")[0]
    return [" ".join(re.sub(r"[*`]", "", part).split()).lower() for part in text.split("\n\n")]


def sentences(text):
    return re.split(r"(?<=[.])\s+", text)


def rule():
    """The one paragraph about frozen blocks and Git state."""
    found = [part for part in paragraphs() if "frozen" in part and "block" in part and "git state" in part]
    require(len(found) == 1, f"{TEMPLATE}: expected one paragraph on frozen blocks and Git state, found {len(found)}")
    return found[0]


def case_old_rule_gone():
    """Every sentence that forbids editing a frozen block says whose block it means."""
    bars = [part for text in paragraphs() for part in sentences(text)
            if re.search(r"\b(?:do not|never|no)\b", part) and re.search(r"\bedit\b", part) and re.search(r"\bfrozen\b[^.]*\bblock", part)]
    require(bars, f"{TEMPLATE}: no sentence protects a frozen block")
    for part in bars:
        require(re.search(r"\b(?:this|your|own|earlier) card\b|\bcard['\u2019]s\b", part) and not re.search(r"\bor (?:a|any) frozen\b", part),
                f"{TEMPLATE}: still bars a fixer from every frozen block: {part}")


def case_amendment_is_named():
    lines = [part for part in sentences(rule()) if re.search(EXCEPT + r"[^.]*\b(?:earlier|another|other) card", part)]
    require(len(lines) == 1, f"{TEMPLATE}: the rule opens no earlier card's block: {rule()}")
    for pattern in (r"\bfrozen\b|\bblock\b", r"\b(?:this|the|your) card\b[^.]*\b(?:nam\w+|amend\w*)\b", r"\bamend\w*\b", r"\bnam(?:e|es|ed)\b"):
        require(re.search(pattern, lines[0]), f"{TEMPLATE}: the exception lacks {pattern}: {lines[0]}")


def case_only_listed_assertions():
    """Inside the earlier block, the fixer stays within what the amendment lists."""
    limits = [part for part in sentences(rule()) if re.search(r"\b(?:only\b[^.]*\bassertions?|no other assertions?|nothing)\b[^.]*\bamendment\b[^.]*\b(?:lists?|names?|covers?|allows?|leaves out|omits?)\b", part)]
    require(limits, f"{TEMPLATE}: the exception is not limited to the assertions the amendment lists: {rule()}")


def case_own_card_is_closed():
    """The fixer's own card and its block stay shut, and no exception reaches them."""
    own = [part for part in sentences(rule()) if re.search(r"\b(?:do not|never)\b[^.]*\bedit (?:the|this|your)(?: own)? card\b(?!['\u2019]s)[^.]*\bfrozen\b", part)]
    require(own, f"{TEMPLATE}: the fixer's own card and frozen block are not both closed: {rule()}")
    opened = re.search(EXCEPT + r"[^.]*\b(?:own|yours|(?:this|the|your) card['\u2019]s)\b", rule())
    require(not opened, f"{TEMPLATE}: the exception reaches the fixer's own card: {rule()}")


def case_rest_is_kept():
    """The limits beside the rule stay whole."""
    whole = " ".join(paragraphs())
    for text in ("never run commands that write git state, including commit, add, stash, checkout, reset and clean.",
                 "never remove or replace the state link.", "never edit the oracle or move head to make the command pass.",
                 "repair within the card's deliverables.", "for each error in the test or card. leave both untouched."):
        require(text in whole, f"{TEMPLATE}: lost: {text}")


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
printf 'PASS: 433-fixer-prompt-named-amendment\n'
