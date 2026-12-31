#!/usr/bin/env bash
# Frozen contract for stage card 495. The review skill carries a standing yes
# with an end date, its limits and its report. The test finds each element in
# one section; the verifier reads the meaning.
#
# Usage: review-standing-yes-contract-smoke.sh [case]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/495-review-standing-yes.md
python3 -I -S -B - "$root" "${1:-}" <<'PY'
from pathlib import Path
import re, sys

root, only = Path(sys.argv[1]), sys.argv[2]
SKILL = "skills/autometta-weekly-review/SKILL.md"
LOG = "docs/learning-log.md"


class Missing(Exception):
    pass


def need(found, message):
    if not found:
        raise Missing(message)


def text(path):
    return (root / path).read_text(encoding="utf-8")


def section():
    parts = re.findall(r"(?ms)^## (Standing yes[^\n]*)\n(.*?)(?=^## |\Z)", text(SKILL))
    need(len(parts) == 1, "the review skill has no single section named Standing yes")
    return " ".join(parts[0][1].split())


def flat(path):
    return " ".join(text(path).split())


def term():
    body = section()
    need("14 January 2027" in body, "the section gives no end date of 14 January 2027")
    need(re.search(r"(?i)laps|expire|ends", body), "the section does not say the authority ends")
    need(re.search(r"(?i)renew", body), "the section does not say how it is renewed")
    need(re.search(r"\bdate\b[^.]*\bUTC\b|`date -u", body), "the section does not have the chat check today's date")


def grant():
    body = section()
    need(re.search(r"(?i)non-policy|not (?:of kind )?`policy`", body), "the section does not limit approval to non-policy items")
    need(re.search(r"(?i)opened[^.]*evidence|evidence[^.]*opened", body), "the section does not require the evidence to be opened")
    need(re.search(r"(?i)real cost|measured (?:cost|loss)", body), "the section does not require a real cost")
    need(re.search(r"(?i)recurr", body), "the section does not accept a recurrence")
    need(re.search(r"(?i)\beight cards\b", body), "the section does not cap a review at eight cards")


def queue():
    body = section()
    need(re.search(r"(?i)may (?:also )?queue", body), "the section does not let the chat queue cards")
    need(re.search(r"(?i)may (?:also )?queue[^.]*\bapproved\b", body), "the section does not tie queueing to what the chat approved")
    need(re.search(r"(?i)fresh chat", body), "the section does not keep preparation in a fresh chat")
    need(re.search(r"(?i)still queued", body), "the section does not say an overruled card stays queued")
    need(re.search(r"(?i)idle (?:build )?clone", body), "the section does not ask for an idle clone")
    need("autometta-card-review" in body, "the section does not require the card review before queueing")
    need(re.search(r"(?i)within the caps", body), "the section does not keep queueing within the caps in force")
    for word in ("drain", "hold"):
        need(re.search(rf"(?i)\b(?:no|never|not|nor)\b[^.]*\b{word}\b", body), f"the section does not rule out touching a {word}")
    need("autometta hold" in body, "the section does not say how to stop a queued card that is overruled")


def kept_back():
    body = section()
    for word, pattern in {"policy": r"`policy`", "gates": r"(?i)\bgates?\b", "caps": r"(?i)\bcaps?\b",
                          "frozen tests": r"(?i)frozen tests?", "the cutover": r"(?i)cutover",
                          "open decisions": r"(?i)open decision", "coverage exceptions": r"(?i)coverage exception",
                          "this section": r"(?i)this (?:section|authority)"}.items():
        need(re.search(pattern, body), f"the section does not keep back {word}")
    need(re.search(r"(?i)`?yolo`?", body), "the section does not exclude a chat attending a run")


def record():
    body = section()
    need("P-20261229-6bf5" in body, "the note does not cite the approval of the trial")
    need(re.search(r"(?i)digest", body), "the section does not ask for a digest")
    need(re.search(r"(?i)overrul", body), "the section does not say the operator may overrule")
    need("proposals.sh reject" in body, "the section does not say how an overruled item is recorded")
    need(re.search(r"(?i)\blanded\b[^.]*\b(?:new|further|revert\w*)\b|\b(?:new|revert\w*)\b[^.]*\blanded\b", body),
         "the section does not say what an overruled item that has landed needs")


def agrees():
    skill, log = flat(SKILL), flat(LOG)
    for line in re.findall(r"Never approve on the operator's behalf[^.]*\.", skill):
        need("Standing yes" in line, "step 5 still forbids what the section allows")
    need(re.search(r"Never approve on the operator's behalf", skill), "step 5 lost its rule")
    need("Standing yes" in log or "standing yes" in log, "docs/learning-log.md does not describe the standing yes")
    need("14 January 2027" in log, "docs/learning-log.md does not give the end date")


# Control: green on the base as well.
def kept():
    skill = flat(SKILL)
    for line in ("Never approve a `policy` item on the strength of a recommendation alone; quote the yes in the note.",
                 "A proposal with no openable evidence is held or rejected, never approved.",
                 "The review never edits the harness directly.",
                 "it needs the operator's yes quoted like any other policy item."):
        need(line in skill, f"the review skill lost: {line}")
    need("and never from inside a run." in flat("skills/yolo/SKILL.md"), "the yolo skill lost its rule")


cases = dict(term=term, grant=grant, queue=queue, kept_back=kept_back, record=record, agrees=agrees, kept=kept)
chosen = {name: case for name, case in cases.items() if only in ("", name)}
failed = not chosen
for name, case in chosen.items():
    try:
        case()
        print(f"PASS {name}")
    except Missing as error:
        failed = True
        print(f"FAIL: 495-review-standing-yes: {name}: {error}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 495-review-standing-yes\n'
