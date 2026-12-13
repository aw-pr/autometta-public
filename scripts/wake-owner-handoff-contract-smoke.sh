#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/293-wake-owner-handoff.md
python3 -I - <<'PY'
from pathlib import Path
import re

def require(ok, reason):
    if not ok:
        raise SystemExit("FAIL: 293-wake-owner-handoff: " + reason)

skill = Path("skills/autometta-run-design/SKILL.md").read_text()
section = re.search(r"(?ms)^## 6\. Hand over[ \t]*\n(.*?)(?=^## |\Z)", skill)
require(section, "missing Hand over section")
text = " ".join(section[1].lower().replace("`", "").replace("*", "").split())
before, queue, after = text.partition("add-stage.sh")
require(queue and "queue" in before and "order" in after, "lost queue order instruction")
require("wakeups.sh status" in before, "no repo wake status check before enqueue")
for term in ("repo", "owner", "intended", "family", "exact session", "lease", "pending"):
    require(term in before, "pre-enqueue comparison lacks " + term)
for term in ("mismatch", "delegat", "authorised hand", "replac"):
    require(term in before, "owner transfer guidance lacks " + term)
require(re.search(r"hand[ -]?(off|over)", after) and "wakeups.sh status" in after,
        "missing handoff status recheck after enqueue")
require(re.search(r"repeat|recheck|re-check|again", after), "handoff must repeat the comparison")
for term in ("registration", "native wake receipt", "worker pickup", "separat", "last_received"):
    require(term in after, "handoff evidence lacks " + term)
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 293-wake-owner-handoff"
