#!/usr/bin/env bash
# Frozen contract for stage card 479. Each rule must sit where an attending chat
# meets it. The cases name required elements, not sentences.
#
# Usage: yolo-card-wording-permission-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/479-yolo-card-wording-permission.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import subprocess
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "479-yolo-card-wording-permission"
YOLO = "skills/yolo/SKILL.md"
NEW = "Card wording fixes"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def plain(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def section(heading):
    text = re.sub(r"<!--.*?-->", "", (root / YOLO).read_text(encoding="utf-8"), flags=re.S)
    found = [part for part in re.split(r"(?m)^(?=## )", text) if part.split("\n", 1)[0] == "## " + heading]
    require(len(found) == 1, f"{YOLO}: expected one section headed '{heading}', found {len(found)}")
    return found[0].split("\n", 1)[1]


def units(text):
    """List items and paragraphs, each on one lower-case line without markup."""
    return [plain(u) for u in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text) if u.strip()]


def carried(candidates, where, *patterns):
    best = min(([p for p in patterns if not re.search(p, c)] for c in candidates),
               key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


def step2():
    parts = re.split(r"(?m)^(?=\d+\. )", section("Before the operator leaves"))
    found = [part for part in parts if part.startswith("2. ")]
    require(len(found) == 1, f"{YOLO}: expected one step 2 before the operator leaves")
    return found[0]


def case_start_question():
    carried(units(step2()), "step 2", r"card wording", r"\bdefault(?: is)? no\b", r"\bpaths?\b", r"\bcommands?\b",
            r"\bcriteri", r"\bthresholds?\b", r"\bfrozen\b", r"\bnever\b")


def case_unanswered_means_no():
    carried(units(section("Run yolo, I'm off")), "Run yolo, I'm off", r"card wording",
            r"\bpark\w*\b|\bno permission\b|\bfix no\b")


def case_only_from_start_prompt():
    carried(units(section(NEW)), NEW, r"\bonly (?:if|when)\b", r"start prompt", r"\bfleet\b", r"\brelayed\b|\blater\b",
            r"\bgrants? (?:nothing|no)\b|\bcannot grant\b|\bdoes not grant\b|\bnever grants?\b")


def case_what_it_covers():
    carried(units(section(NEW)), NEW, r"\bpaths?\b", r"\bcommands?\b", r"cannot pass as written",
            r"\blanded code\b|\bcode (?:that )?has landed\b|\blanded\b[^.]*\bcontradict")


def case_what_it_never_touches():
    carried(units(section(NEW)), NEW, r"\bnever\b", r"\bobjective\b", r"\bcriteri", r"\bthresholds?\b", r"\bfrozen\b",
            r"\bdigest\b", r"path claims", r"\bchecks?\b", r"expected (?:colour|result|outcome)")


def case_doubt_parks():
    carried(units(section(NEW)), NEW, r"\bdoubt\b|\bunsure\b|\bnot certain\b|\bcannot tell\b",
            r"\bcode\b[^.]*\bwrong\b|\bwrong\b[^.]*\bcode\b", r"\bpark\w*\b")


def case_how_it_is_done():
    text = plain(section(NEW))
    for name, pattern in (("its own commit", r"\bcommit\b"), ("strict lint", r"card-lint\.sh --strict"),
                          ("budget kept on requeue", r"--keep-budget"), ("open fix loop left alone", r"open fix loop"),
                          ("old and new text logged", r"\bold\b[^.]*\bnew\b"),
                          ("code evidence", r"\bevidence\b|\bfile and line\b"),
                          ("listed at hand-back", r"hand-back"),
                          ("no amendment approval", r"(?:\bnever\b|\bnot\b)[^.]*approve-amendment"),
                          ("lifts nothing else", r"(?:lifts|raises|changes) no [^.]*attempt")):
        require(re.search(pattern, text), f"{NEW}: missing {name}")


ROW = ("| card defect, or a contract that contradicts a criterion | park. append propose-amendment; never apply it, "
       "unless the operator's own answer says so (see an answer given in another chat). a wording fix the start prompt "
       "allowed is made as card wording fixes says. |")
STOP = ("- edit a card's objective, criteria, specification or thresholds, or change what a frozen oracle accepts, "
        "unless the operator's own answer to that parked question says so (see an answer given in another chat). a "
        "wording correction that card wording fixes allows, by a yes at the start prompt, is the one other exception "
        "and reaches no criterion, threshold or frozen test;")


def case_defect_row():
    rows = [plain(line) for line in section("Deciding alone").splitlines() if line.startswith("| Card defect")]
    require(rows == [ROW], f"Deciding alone: the Card defect row is not the agreed line: {rows}")


def case_never_bullet():
    require(units(section("Hard stops")).count(STOP) == 1, "Hard stops: the first Never bullet is not the agreed text")


def case_owners():
    """The two earlier contracts this card amends record the amendment and carry the new digest."""
    for smoke, card, before, after, count in (
        ("yolo-start-checks", "271-yolo-start-checks",
         "402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723",
         "325d32b1cbc5665d701530a14127fd8bdbc5ba976331999f5749c94bd36192b0", 3),
        ("answers-from-another-chat", "456-answers-from-another-chat",
         "f66805a39d03bbb6dc7635763719a00cbac7f75069b6baa7eb153a26fcc927f0",
         "063a359b2e4a0d7a396f5704415f0580ff40bf9840c9202c94b821de711801ac", 1),
    ):
        gate, path = str(root / "scripts/check-contract-test-gate.sh"), str(root / f"scripts/{smoke}-contract-smoke.sh")
        now = subprocess.run([gate, "print", path], text=True, capture_output=True, timeout=60).stdout.strip()
        require(now == "sha256:" + after, f"{smoke}: digest is {now}, not the amended one")
        text = (root / f"stage-cards/{card}.md").read_text(encoding="utf-8")
        require(f"- **Assertions digest:** `sha256:{after}`" in text, f"{card}: does not declare the new digest")
        notes = re.split(r"(?m)^## Amendment, (?=\d+ [A-Z][a-z]+ \d{4}$)", text)[1:]
        require(len(notes) == count, f"{card}: expected {count} amendment notes, found {len(notes)}")
        require(f"Digest before: `sha256:{before}`. Digest after: `sha256:{after}`." in notes[-1]
                and "P-20261122-abed" in notes[-1], f"{card}: the last note does not record this amendment")


def case_kept():
    """Present before and after: the permission widens nothing else."""
    for heading, phrase in (
        ("Before the operator leaves", "routine landing conflicts: default yes"),
        ("Deciding alone", "| card defect, or a contract that contradicts a criterion | park. append propose-amendment; "
                           "never apply it, unless the operator's own answer says so"),
        ("Hard stops", "- edit a card's objective, criteria, specification or thresholds, or change what a frozen "
                       "oracle accepts, unless the operator's own answer to that parked question says so"),
        ("Asking the fleet chat", "never send up a changed requirement"),
        ("Run yolo, I'm off", "park every landing conflict"),
    ):
        require(phrase.replace("`", "") in plain(section(heading)), f"{heading} lost: {phrase}")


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
printf 'PASS: 479-yolo-card-wording-permission\n'
