#!/usr/bin/env bash
# Frozen contract for stage card 432. The worker prompt keeps every worker out
# of its own card's frozen block, and lets it into an earlier card's only where
# the card names the amendment. The cases name required elements, not sentences.
#
# Usage: worker-prompt-named-amendment-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/432-worker-prompt-named-amendment.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "432-worker-prompt-named-amendment"
TEMPLATE = "templates/worker-prompt.md"
raw = (root / TEMPLATE).read_bytes()


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def prefix():
    """What every worker receives: no comments, no per-dispatch block."""
    return re.sub(r"<!--.*?-->", "", raw.decode(), flags=re.S).split("\n## This dispatch")[0]


def rule():
    """The one hard rule about frozen blocks."""
    part = re.search(r"(?ms)^## Hard rules for every dispatch$(.*?)(?=^## |\Z)", prefix())
    require(part, f"{TEMPLATE}: the hard rules are gone")
    lines = [line for line in part[1].splitlines() if "AUTOMETTA-CONTRACT-" + "BEGIN" in line]
    require(len(lines) == 1, f"{TEMPLATE}: expected one hard rule about frozen blocks, found {len(lines)}")
    return re.sub(r"[*`]", "", lines[0]).lower()


def has(where, *patterns):
    for pattern in patterns:
        require(re.search(pattern, where), f"{TEMPLATE}: the rule about frozen blocks lacks {pattern}: {where}")


def case_old_rule_gone():
    """Every sentence that forbids editing a frozen block says whose block it means."""
    bars = [part for line in prefix().splitlines() for part in re.split(r"(?<=[.])[*]*\s+", line)
            if re.search(r"(?i)\b(?:do not|never|no)\b", part) and re.search(r"(?i)\bedit\b", part) and re.search(r"(?i)\bfrozen\b", part)]
    require(len(bars) >= 2, f"{TEMPLATE}: a sentence that protects the frozen block is gone")
    for part in bars:
        require(re.search(r"\bcard['\u2019]s\b", part) and "any contract test" not in part, f"{TEMPLATE}: still bars a worker from every frozen block: {part}")


def case_amendment_is_named():
    has(rule(), r"\b(?:except|unless|only)\b[^.]*\b(?:earlier|another|other) card", r"\b(?:this|the|your) card\b[^.]*\b(?:nam\w+|amend\w*)\b",
        r"\bamend\w*\b", r"\bnam(?:e|es|ed)\b")


def case_own_block_is_closed():
    """Nothing in the rule opens the card's own block, and the way out stays."""
    has(rule(), r"\bfrozen\b", r"\b(?:do not|never|no)\b", r"\bautometta-contract-end\b", r"\bchang\w+ your implementation\b", r"\bsurface a blocker\b")
    opened = re.search(r"\b(?:except|unless|only)\b[^.]*\b(?:own|yours|(?:this|the|your) card['\u2019]s)\b", rule())
    require(not opened, f"{TEMPLATE}: the exception reaches the card's own frozen block: {rule()}")


def case_cap_is_met():
    require(len(raw) <= 11000, f"{TEMPLATE}: {len(raw)} bytes, over the 11000 that card 333 froze")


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
printf 'PASS: 432-worker-prompt-named-amendment\n'
