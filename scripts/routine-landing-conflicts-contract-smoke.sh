#!/usr/bin/env bash
# Frozen contract for stage card 457. The operator agrees this wording, so the
# cases compare it word for word. Line wrapping is free.
#
# Usage: routine-landing-conflicts-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/457-routine-landing-conflicts.md
python3 -IB - "$root" "${1:-}" <<'PY'
import hashlib
import re
import subprocess
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "457-routine-landing-conflicts"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    """The file as a reader sees it: no HTML comments."""
    return re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)


def blocks(text):
    """Paragraphs, list items and table rows in order. Line wrapping does not count."""
    parts = re.split(r"\n\s*\n|\n(?=\s*(?:- |\d+\. |\|))", text.strip("\n"))
    return [" ".join(part.split()) for part in parts if part.strip()]


def section(rel, heading):
    found = [p for p in re.split(r"(?m)^(?=## )", read(rel)) if p.split("\n", 1)[0] == "## " + heading]
    require(len(found) == 1, f"{rel}: expected one section '{heading}', found {len(found)}")
    return found[0].split("\n", 1)[1]


def between(rel, heading, after, before):
    heads = re.findall(r"(?m)^## (.+)$", read(rel))
    require(heads.index(after) < heads.index(heading) < heads.index(before),
            f"{rel}: '{heading}' is not between '{after}' and '{before}'")


def whole(rel, heading, text):
    """The section is the agreed text and nothing else."""
    have, want = blocks(section(rel, heading)), blocks(text)
    for index, block in enumerate(want):
        require(index < len(have) and have[index] == block, f"{rel}, {heading}: missing or changed: {block[:90]}")
    require(len(have) == len(want), f"{rel}, {heading}: extra text: {have[len(want):][:1]}")


def once(rel, heading, text):
    """Each agreed block appears once in the section, as a block of its own."""
    have = blocks(section(rel, heading))
    for block in blocks(text):
        require(have.count(block) == 1, f"{rel}, {heading}: want once, found {have.count(block)}: {block[:90]}")


def gone(rel, text):
    require(" ".join(text.split()) not in " ".join(read(rel).split()), f"{rel}: still says: {text[:90]}")


YOLO = "skills/yolo/SKILL.md"
QUESTION = """\
   - **Routine landing conflicts:** default yes: you may resolve one alone
     within the limits under Landing conflicts, behind a fresh independent
     PASS. A no parks every conflict, and so does leaving without an answer.
"""
LANDING = """\
If the operator accepted routine landing conflicts at the start prompt, you
may resolve one alone when all of these hold. Otherwise park it.

- Every conflicting line is one the harness writes for its own record: a
  `## Recovery log` entry or the `Recovery attempt` line in the stage's own
  card, or a line added to `memory/facts.jsonl`.
- The rest of that card is the same on both sides, its criteria and
  `Assertions digest` included.
- No other path overlaps, as the Awaiting integration row defines it. A
  conflict or overlap in source, a test, a frozen block or any other file
  always parks.

Then, logging each step:

1. Record the base branch's tip as `$base` and the verified run tip as
   `$run`. In a detached throwaway worktree on `$base`, run
   `git merge --no-ff --no-commit "$run"`. Keep every recovery entry and fact
   from both sides once, and the higher attempt number. Change nothing else.
   Commit the result there and record it as `$candidate`.
2. Show that you changed nothing else. Take Git's own merge with
   `tree=$(git merge-tree --write-tree "$base" "$run" | head -n 1)`, which
   reports the conflict and still prints a tree.
   `git diff --name-only "$tree" "$candidate"` must name only the files that
   conflicted.
3. Bound the spend before you start a verifier. Run
   `scripts/readiness-headroom.sh <repo> CARD BATCH 0`. CARD is the card's
   `Spend basis` in tokens. BATCH adds the `Spend basis` of every stage in
   flight and the tokens of every verifier you started this way today, which
   the repo's token cap does not count. Log the output. A card with no
   figure, a nonzero exit or any shortfall parks the landing. So does a halt,
   pause or hold in force, or a session at its ceiling.
4. Start one fresh verifier on `$candidate`, with the card's verifier
   identity and effort, by the manual dispatch pattern in Autometta's
   `CLAUDE.md`. Do not use `scripts/spawn-verifier.sh`, which would overwrite
   the recorded PASS. Register it with the card's verifier wall-clock and
   stop it by its process id when that runs out. Log its tokens and keep its
   verdict under `state/uat/<stage>/`.
5. Give it `$base`, `$run` and `$candidate`. It runs the card's Checks, judges
   every criterion and repeats step 2. For a scope criterion it uses
   `git diff --name-only "$base" "$candidate"` in place of the card's own
   diff, since the card's dispatch base would also show what others landed.
6. On a PASS, move the base branch to `$candidate` with
   `git merge --ff-only`, then run `merge-awaiting` to record the landing.

If the base branch is no longer at `$base` when the PASS arrives, that PASS
does not carry over. Test the conditions again and repeat the steps once,
with a second and last verifier. Two verifiers are the limit for one landing.
A FAIL, a missing verdict or a base branch that moves again parks it. Name
every conflict you resolved in the hand-back.
"""
STOP = """\
- queue a card the operator did not queue, or dispatch outside the tick,
  except a verifier that Landing conflicts allows, at most two per landing;
"""
OLD_STOP = """\
- queue a card the operator did not queue, or dispatch outside the tick;
"""
STEP = 1
BEFORE = "sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31"
AFTER = "sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723"
REST = "6785c09b29b15a32c9ee4edfddcb3c3190b4efea22b5d7fbd971d4056890df21"
NOTE = """\
Card 457 (P-20261224-1ac0) changes one bullet of the Never list in Hard stops of `skills/yolo/SKILL.md`, which this card's `scope_unchanged` case pins by hash: a verifier that Landing conflicts allows, at most two per landing, is now an exception to dispatching outside the tick. `NEVER_SHA` takes the hash of the new text. The case still proves that the list does not change unnoticed. Nothing else in the block changes.

Digest before: `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31`. Digest after: `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723`.
"""


def case_question():  # P-20261224-1ac0
    once(YOLO, "Before the operator leaves", QUESTION)
    step = [s for s in re.split(r"(?m)^(?=\d+\. )", section(YOLO, "Before the operator leaves")) if s.startswith("2. ")]
    require(len(step) == 1 and blocks(QUESTION)[0] in blocks(step[0]), "the choice is not among the start questions of step 2")


def case_operator_gone():  # P-20261224-1ac0
    text = " ".join(section(YOLO, "Run yolo, I'm off").split())
    require(text.count("Park every landing conflict, because no start prompt allowed resolving one.") == 1, "Run yolo, I'm off: it does not say once that conflicts park")


def case_landing():  # P-20261224-1ac0
    whole(YOLO, "Landing conflicts", LANDING)
    between(YOLO, "Landing conflicts", "Deciding alone", "Parking an open fix loop")


def case_hard_stop():  # P-20261224-1ac0
    once(YOLO, "Hard stops", STOP)
    gone(YOLO, OLD_STOP)
    stops = section(YOLO, "Hard stops")
    require("- resolve a landing conflict, unless the start prompt allows it." in stops, "Hard stops: the rule on landing conflicts is gone")


def case_owners():
    """Card 271 records this amendment, and every later one links on to the digest in force."""
    gate, smoke = str(root / "scripts/check-contract-test-gate.sh"), str(root / "scripts/yolo-start-checks-contract-smoke.sh")
    now = subprocess.run([gate, "print", smoke], text=True, capture_output=True, timeout=60).stdout.strip()
    text = (root / "stage-cards/271-yolo-start-checks.md").read_text(encoding="utf-8")
    own, *notes = re.split(r"(?m)^## Amendment, (?=\d+ [A-Z][a-z]+ \d{4}$)", text)
    links = [re.findall(r"Digest before: `(sha256:[0-9a-f]{64})`\. Digest after: `(sha256:[0-9a-f]{64})`\.", n) for n in notes]
    require(len(links) > STEP and all(len(found) == 1 for found in links), "card 271 lacks this card's dated amendment")
    chain = [found[0] for found in links]
    require(chain[STEP] == (BEFORE, AFTER), f"card 271's amendment does not go from {BEFORE} to {AFTER}")
    require(all(a[1] == b[0] for a, b in zip(chain, chain[1:])), "card 271's amendments do not follow on from each other")
    require(now == chain[-1][1], f"card 271's test has digest {now}, not the one its last amendment records")
    require(re.findall(r"(?m)^- \*\*Assertions digest:\*\* `(.+)`$", own) == [now], "card 271 does not declare its test's digest")
    require(blocks(notes[STEP].split("\n", 1)[1]) == blocks(NOTE), "card 271's note is not the text on this card")
    masked = re.sub(r"(?m)^(- \*\*Assertions digest:\*\* ).+$", r"\1-", own).rstrip("\n")
    require(hashlib.sha256(masked.encode()).hexdigest() == REST, "the rest of card 271 changed")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run in cases.items():
    if only and only != name:
        continue
    try:
        run()
    except (AssertionError, OSError, ValueError) as error:
        print(f"FAIL: {CARD}: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 457-routine-landing-conflicts\n'
