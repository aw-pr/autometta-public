#!/usr/bin/env bash
# Frozen contract for stage card 477. Each rule must sit where an attending chat
# meets it. The cases name required elements, not sentences.
#
# Usage: session-rules-need-a-window-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/477-session-rules-need-a-window.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "477-session-rules-need-a-window"
YOLO = "skills/yolo/SKILL.md"
TEMPLATE = "templates/phat-controller-mandate.yaml.tpl"
ABSENT = r"(?:\bno|\bwithout(?: a| any)?) (?:claude )?5-hour window"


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


def step(number):
    parts = re.split(r"(?m)^(?=\d+\. )", section("Before the operator leaves"))
    found = [part for part in parts if part.startswith(f"{number}. ")]
    require(len(found) == 1, f"{YOLO}: expected one step {number} before the operator leaves")
    return found[0]


def units(text):
    """List items and paragraphs, each on one lower-case line without markup."""
    return [plain(u) for u in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text) if u.strip()]


def pairs(text):
    """Each two adjacent sentences."""
    found = re.split(r"(?<=[.!?]) ", plain(text))
    return [" ".join(found[i:i + 2]) for i in range(len(found))]


def carried(candidates, where, *patterns):
    best = min(([p for p in patterns if not re.search(p, c)] for c in candidates),
               key=len, default=list(patterns))
    require(not best, f"{where}: no single passage carries the rule; the closest lacks {best}")


def up_to_ceiling_question():
    found = units(step(2))
    at = [i for i, u in enumerate(found) if "claude session ceiling:" in u]
    require(len(at) == 1, "step 2: expected one Claude session ceiling question")
    return found[:at[0] + 1]


def case_start_gate():
    carried(up_to_ceiling_question(), "step 2, up to the ceiling question",
            r"quota-window\.py", r"\b(?:known|fresh)\b", r"5-hour", r"\bwindow\b", r"\bonly (?:when|if|where)\b")


def case_unknown_reading():
    carried(up_to_ceiling_question(), "step 2, up to the ceiling question", r"5-hour", r"\bunknown\b", r"\bstale\b",
            r"\bkeep\b|\bkept\b|\bstill (?:appl|ask)|\bask (?:them|both) anyway")


def case_questions_skipped():
    carried(units(step(2)), "step 2", ABSENT, r"\bceiling\b", r"\bcarry",
            r"\b(?:skip|leave out|omit|drop|do not ask|don't ask|ask neither)\b",
            r"\breserve\b", r"\bunchanged\b|\bin force\b|\bas it (?:is|stands)\b|\bleave\b")


def case_setting_not_added():
    carried(pairs(step(3)), "step 3", r"claude_window", ABSENT, r"\b(?:never|do not|don't)\b")


def case_no_arm_when_absent():
    carried(units(section("Run yolo, I'm off")), "Run yolo, I'm off", r"on-next-pause",
            ABSENT + r"|\bonly (?:when|where|if)\b[^.]*5-hour")


def case_session_holds_gated():
    carried(units(section("Session holds"))[:1], "first passage of Session holds", r"5-hour window",
            r"\bonly (?:when|where|if)\b|\bwith no\b|\bwithout\b", r"\bweekly\b", r"\breset", r"\bends?\b")


def case_template_says():
    text = (root / TEMPLATE).read_text(encoding="utf-8")
    blocks = [[]]
    for line in text.splitlines():
        body = line.strip()
        if body.startswith("#") and body.strip("# "):
            blocks[-1].append(body.lstrip("#"))
        else:
            blocks.append([])
    carried([plain(" ".join(b)) for b in blocks if b], TEMPLATE + " comments", r"claude_window", ABSENT,
            r"\bholds? no\b|\bholds? nothing\b|\bprotects? nothing\b", r"\bempty\b")


def case_kept():
    """Present before and after: the rules come back unchanged with the window."""
    step2, step3 = plain(step(2)), plain(step(3))
    for phrase in ("claude session ceiling: default 90% used",
                   "carry on into the next claude session window? default yes",
                   "a weekly or model-scoped limit, whose reset is days away, still ends the run",
                   "codex ceiling:", "attempts per stage: default ten"):
        require(phrase in step2, f"step 2 lost: {phrase}")
    for phrase in ("claude_window: 5-hour", "autometta hold <repo> --on-next-pause"):
        require(phrase in step3, f"step 3 lost: {phrase}")
    off = plain(section("Run yolo, I'm off"))
    for phrase in ("default carry-over to no", "autometta hold <repo> --on-next-pause", "park every landing conflict"):
        require(phrase in off, f"Run yolo, I'm off lost: {phrase}")
    holds = plain(section("Session holds"))
    for phrase in ("under a hold reserve the tick refuses new work", "with carry-over agreed:",
                   "take the restart time from the record", "if carry-over was declined",
                   "if the window at its limit is not the session"):
        require(phrase in holds, f"Session holds lost: {phrase}")
    template = (root / TEMPLATE).read_text(encoding="utf-8")
    for field in ("percent", "action", "claude_window"):
        require(re.search(rf"(?m)^  {field}: +#", template), f"{TEMPLATE}: window_reserve.{field} is no longer empty")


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
printf 'PASS: 477-session-rules-need-a-window\n'
