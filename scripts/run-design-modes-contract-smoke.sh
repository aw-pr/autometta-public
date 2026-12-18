#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/309-run-design-modes.md
cd "$(dirname "$0")/.."
python3 -I - <<'PY'
from pathlib import Path
import re

def require(ok, message):
    if not ok:
        raise SystemExit("FAIL: 309-run-design-modes: " + message)

text = Path("skills/autometta-run-design/SKILL.md").read_text()
def section(n):
    match = re.search(rf"^## {n}\. .*?(?=^## |\Z)", text, re.M | re.S)
    require(match, f"missing section {n}")
    return " ".join(re.sub(r"[*`]", "", match[0]).lower().split())

plan = section(4)
for term in ("dispatch: stacked", "depends on", "snapshot", "sole unlanded",
             "replay", "dispatch: serial", "dispatch: pipeline", "path claims",
             "root", "sibling", "common base", "disjoint", "scripts/lib",
             "tick.sh", "tail", "p95", "quota", "network", "hold", "fix loop",
             "pipeline.pair_on", "autometta_pipeline_pair_on", "target"):
    require(term in plan, "section 4 lacks " + term)
require(re.search(r"default.{0,60}family|family.{0,60}default", plan),
        "missing family default")
require(re.search(r"\boff\b.{0,90}\bonly\b.{0,45}alternation", plan),
        "state that off skips only worker alternation")
require("a value other than exactly serial or pipeline" not in plan,
        "stale two-mode admission rule")
for stale in ("only ever these classes", "worker families alternate across the pair",
              "with two alternating worker families", "checking claims, alternating families",
              "a card without claims must declare dispatch: serial"):
    require(stale not in plan, "replace stale advice: " + stale)
for term in ("recorded dispatch", "claims-only", "optional", "prerequisite"):
    require(term in plan, "section 4 lacks " + term)
pairing = section(2)
require("pair_on" in pairing and "alternate the worker family across adjacent stages" not in pairing,
        "replace unconditional alternation in section 2 with configured advice")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 309-run-design-modes'
