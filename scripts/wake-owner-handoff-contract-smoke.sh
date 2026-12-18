#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/293-wake-owner-handoff.md
python3 -I - "${1:-all}" <<'PY'
from pathlib import Path
import re
import sys

def require(ok, reason):
    if not ok:
        raise SystemExit("FAIL: 293-wake-owner-handoff: " + reason)

skill = Path("skills/autometta-run-design/SKILL.md").read_text()
section = re.search(r"(?ms)^## 6\. Hand over[ \t]*\n(.*?)(?=^## |\Z)", skill)
require(section, "missing Hand over section")
def normalise(text):
    return " ".join(text.lower().replace("`", "").replace("*", "").split())

paragraphs = [normalise(p) for p in re.split(r"\n[ \t]*\n", section[1]) if p.strip()]

def step(label):
    rows = [i for i, p in enumerate(paragraphs) if p.startswith(label)]
    require(len(rows) == 1, "expected one paragraph starting " + label)
    return rows[0]

def needs(index, *terms):
    for term in terms:
        require(term in paragraphs[index], paragraphs[index].split(",")[0] + " lacks " + term)

queue = step("queue the cards with add-stage.sh in gate order,")
needs(queue, "confirm the ticker's next section", "shows the intended order",
      "hand the queue to the tick and the operator's escalation chat",
      "not driving dispatches by hand")
learning = step("where the harness got in the way")
needs(learning, "autometta-learning-log")
require(queue < learning, "learning guidance displaced")
if sys.argv[1] == "order":
    sys.exit(0)
require(sys.argv[1] == "all", "unknown case")

before = step("before enqueue,")
transfer = step("on mismatch,")
handoff = step("at handoff,")
require(before < transfer < queue < handoff < learning, "wake checks out of sequence")
needs(before, "scripts/wakeups.sh status", "compare", "intended", "repo", "owners",
      "family", "exact session", "lease", "closed", "expires_at", "pending")
needs(transfer, "report", "delegat", "operator", "authorised handoff", "replac", "pending")
needs(handoff, "scripts/wakeups.sh status", "repeat", "registration", "native wake receipt",
      "worker pickup", "separat", "last_received", "unverified", "worker_started")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 293-wake-owner-handoff ${1:-all}"
