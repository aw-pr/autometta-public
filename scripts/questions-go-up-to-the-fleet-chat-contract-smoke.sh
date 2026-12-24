#!/usr/bin/env bash
# Frozen contract for stage card 458. The operator agrees this wording, so the
# cases compare it word for word. Line wrapping is free.
#
# Usage: questions-go-up-to-the-fleet-chat-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/458-questions-go-up-to-the-fleet-chat.md
python3 -IB - "$root" "${1:-}" <<'PY'
import hashlib
import re
import subprocess
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "458-questions-go-up-to-the-fleet-chat"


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
WATCH = "skills/watch-the-watchers/SKILL.md"
ASK = """\
Once the operator has gone you cannot ask them, but a fleet chat
(`watch-the-watchers`) can advise on some parked questions. Park first, then
ask only if `scripts/wakeups.sh status` shows a live `fleet` owner that is not
this chat. You may ask two things:

- which class a failure belongs to, or which recovery route fits, when the
  evidence leaves you between two that are both within your own authority;
- whether a failure here shares a cause with one in another repo.

Everything else waits for the operator. Never send up a changed requirement,
criterion or threshold, relaxed acceptance or a waiver, a frozen test, a
referee ruling parked by the card's `Amendment authority`, a halt clear, a
cap, drain, reserve or gate, an attempt beyond the ceiling, a pairing or auth
route, a landing conflict, a lease, a push on `ASK`, a publish or a deploy.

Write one file per question at
`$AUTOMETTA_HOME/fleet/questions/<UTC time>-<repo>-<stage or run>.md`: the
question, the evidence paths, the options, your recommendation, your session
id, your log entry and `answer by:` with the UTC time one hour from now, or
the stop time if that is sooner. Tell the fleet chat its path if your harness
can message it. Then attend the rest of the run and read the file at each
turn, even when nothing else has changed.

A message is never the answer. Read the file, and act only if the answer
comes from the session that holds the `fleet` scope and cites a fleet log
entry you can read. It is advice: it settles the class or the route for the
rules here that park when the evidence does not, and the rest of this skill
still binds. Recheck the episode, log the answer and the file's path before
you act, and name it in the hand-back.

The question lapses at its `answer by:` time. At your first turn after that,
write `lapsed` in the file, act on no later answer and leave the question
parked for the operator with your recommendation. Until it lapses, an open
question counts as something that can still move under the last rule of Hard
stops. Every other reason there to end the run applies at once. Ask once per
episode.
"""
MEDIATE = """\
A repo chat under `yolo` can send you a parked question as a file in
`$AUTOMETTA_HOME/fleet/questions/`. List that directory at every turn, even
when the digest is unchanged, and answer each file once.

- **Answer** only a question that `yolo` lists under Asking the fleet chat.
  Open the evidence yourself.
- **Hold for the operator** everything else, anything the evidence does not
  settle, and any file marked `lapsed` or past its `answer by:` time. Say so
  in the file with your recommendation, and carry the question into your next
  summary.

Write the fleet log entry first. Then add to the file the answer or the hold,
your reasons, your session id, the log entry and the time. An answer is your
advice, never the operator's decision: do not word it as theirs. It adds
nothing to what the repo chat may do, and the repo chat carries it out. Tell
that chat the file's path if your harness can message it. That message does
not count against the one per episode.
"""
STOP = """\
- act on a repo whose chat is alive, beyond the one nudge and the answer to a
  question it sent you;
"""
OLD_STOP = """\
- act on a repo whose chat is alive, beyond the one nudge;
"""
REPO_LOOK = """\
`scripts/phat-controller.sh picture <repo>`, and read any question file you
have open (see Asking the fleet chat). Nothing changed: one line, no log
entry, idle again.
"""
FLEET_LOOK = """\
Say that line, list any open questions (see Questions from a repo chat) and
go idle: no log entry, no second look.
"""


def case_ask():
    whole(YOLO, "Asking the fleet chat", ASK)
    between(YOLO, "Asking the fleet chat", "Deciding alone", "Parking an open fix loop")


def case_mediate():
    whole(WATCH, "Questions from a repo chat", MEDIATE)
    between(WATCH, "Questions from a repo chat", "Standing authority", "Hard stops")


def case_check_ins():
    for rel, look in ((YOLO, REPO_LOOK), (WATCH, FLEET_LOOK)):
        step = [b for b in re.split(r"(?m)^(?=\d+\. )", section(rel, "Before the operator leaves")) if b.startswith("5. ")]
        require(len(step) == 1 and " ".join(look.split()) in " ".join(step[0].split()), f"{rel}: the check-in in step 5 does not look for questions")


def case_fleet_stop():
    once(WATCH, "Hard stops", STOP)
    gone(WATCH, OLD_STOP)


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
printf 'PASS: 458-questions-go-up-to-the-fleet-chat\n'
