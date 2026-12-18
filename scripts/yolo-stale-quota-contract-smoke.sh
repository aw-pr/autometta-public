#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/278-yolo-stale-quota.md
python3 -I - "$root/skills/yolo/SKILL.md" <<'PY'
from pathlib import Path
import sys
import re

def fail(why):
    sys.exit("FAIL: 278-yolo-stale-quota: " + why)

shared = ("For either carry-over choice, record a stale or unknown quota reading. "
          "If it still prevents dispatch after 30 minutes without a start, end the run. "
          "A tick-by-tick refusal can leave the operator hold armed.")
declined = ("If carry-over was declined, before signing off for that refusal, "
            "run `autometta hold <repo>` and confirm `operator_hold.state` is `held`. "
            "If confirmation fails, alert the operator that dispatch may resume. "
            "Log the result and leave release to the operator with `autometta release <repo>`.")
def inspect(text):
    chunks = re.split(r"(?m)^## Session holds\s*$", text)
    if len(chunks) != 2:
        return "Session holds heading"
    section = re.split(r"(?m)^## ", chunks[1], maxsplit=1)[0]
    paragraphs = [" ".join(p.split()) for p in re.split(r"\n\s*\n", section)]
    for label, clause in (("shared stale rule", shared), ("declined hand-back", declined)):
        if paragraphs.count(clause) != 1:
            return label

    flat = " ".join(section.split())
    if "With carry-over agreed:" not in flat or flat.index(declined) > flat.index("With carry-over agreed:") or flat.index(shared) > flat.index(declined):
        return "order"
    if "after 30 minutes with no dispatch end the run" in flat:
        return "old timeout"

control = "## Session holds\n\n" + shared + "\n\n" + declined + "\n\nWith carry-over agreed:"
if inspect(control + " after 30 minutes with no dispatch end the run.") != "old timeout":
    fail("duplicate control")
if inspect(control.replace("With carry-over agreed:", "").replace(shared, "With carry-over agreed:\n\n" + shared)) != "order":
    fail("order control")
if inspect(control) or inspect(control.replace("30 minutes", "three hours")) != "shared stale rule":
    fail("duration control")
if inspect(control.replace("is `held`", "is `armed`")) != "declined hand-back":
    fail("hold control")
reason = inspect(Path(sys.argv[1]).read_text())
if reason:
    fail(reason)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: yolo-stale-quota\n'
