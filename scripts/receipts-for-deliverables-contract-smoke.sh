#!/usr/bin/env bash
# Frozen contract for stage card 396. The stage card template tells an author
# to ask for receipts only from commands that produce a deliverable. The cases
# name required elements, not a sentence.
#
# Usage: receipts-for-deliverables-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/396-receipts-for-deliverables.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "396-receipts-for-deliverables"
TEMPLATE = "templates/stage-card.md"
raw = (root / TEMPLATE).read_text()


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def sentences(text):
    flat = " ".join(re.sub(r"<!--|-->|[*`]", " ", text).split()).lower()
    return re.split(r"(?<=[.])\s+", flat)


def section(heading):
    part = re.search(rf"(?ms)^## {heading}$(.*?)(?=^## |\Z)", raw)
    require(part, f"{TEMPLATE}: the section {heading} is gone")
    return part[1]


def receipts(text):
    return [part for part in sentences(text) if re.search(r"\breceipts?\b", part)]


def case_rule():
    """One sentence, in the instructions an author reads beside the criteria."""
    instructions = "\n\n".join(re.findall(r"<!--.*?-->", section("Acceptance criteria"), flags=re.S))
    found = receipts(instructions)
    require(len(found) == 1, f"{TEMPLATE}: want one sentence about receipts in the Acceptance criteria instructions, found {len(found)}")
    for pattern in (r"\bonly\b", r"\bcommands?\b", r"\bproduc\w+\b[^.]*\bdeliverables?\b"):
        require(re.search(pattern, found[0]), f"{TEMPLATE}: the rule about receipts lacks {pattern}: {found[0]}")
    require(not re.search(r"\bnot only\b|\bonly if possible\b", found[0]), f"{TEMPLATE}: the rule sets no limit: {found[0]}")


def case_beside_the_evidence_rule():
    """It follows the sentence about evidence directly, in the same comment."""
    for comment in re.findall(r"<!--.*?-->", section("Acceptance criteria"), flags=re.S):
        parts = [part.strip() for part in sentences(comment) if part.strip()]
        for before, after in zip(parts, parts[1:]):
            if before.endswith("the command that produces its evidence."):
                require(receipts(after), f"{TEMPLATE}: the sentence after the evidence rule is not the one about receipts: {after}")
                return
    require(False, f"{TEMPLATE}: no sentence follows the evidence rule")


def case_said_once():
    """No other sentence in the template speaks of receipts, so none can ask for more."""
    count = len(receipts(raw))
    require(count <= 1, f"{TEMPLATE}: {count} sentences speak of receipts")


def case_neighbours_kept():
    """The rules beside it, and the placeholder an author fills in, stay."""
    text = " ".join(sentences(section("Acceptance criteria")))
    for kept in ("each criterion names the seat that judges it and the command that produces its evidence.",
                 "its result (red or green) is recorded beside the criterion.",
                 "a criterion proving a new file names its exact path", "<<numbered-list-of-acceptance-criteria>>"):
        require(kept in text, f"{TEMPLATE}: lost: {kept}")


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
printf 'PASS: 396-receipts-for-deliverables\n'
