#!/usr/bin/env bash
# Usage: yolo-amend-and-upgrade-docs-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/254-yolo-amend-and-upgrade-docs.md
python3 -IB - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
only = sys.argv[2]


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def paragraphs(text):
    return [" ".join(block.split()) for block in re.split(r"\n\s*\n", text) if block.strip()]


def section(text, heading):
    match = re.search(rf"^## {re.escape(heading)}[^\n]*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return match.group(1) if match else ""


def case_referee_amend_route():
    yolo = (root / "skills/yolo/SKILL.md").read_text()
    hits = [p for p in paragraphs(yolo)
            if re.search(r"referee", p, re.I) and re.search(r"amend", p, re.I)
            and re.search(r"meaning[_ -]chang", p, re.I)]
    require(hits, "yolo skill has no paragraph on a meaning-changing referee amend")
    rule = " ".join(hits)
    require(re.search(r"harness", rule, re.I), "the amend paragraph does not say it is the harness's route")
    require(re.search(r"without waiting|does not wait|do not wait|not hold|never hold|no wait", rule, re.I),
            "the amend paragraph does not say landing proceeds without waiting")
    require(re.search(r"\bflag", rule, re.I), "the amend paragraph does not say the chat flags it")
    require(re.search(r"\blog", rule, re.I), "the amend paragraph does not say the chat logs it")
    require(re.search(r"operator", rule, re.I), "the amend paragraph does not name the operator as the flag's reader")


def case_chat_amend_still_parked():
    yolo = (root / "skills/yolo/SKILL.md").read_text()
    rows = [line for line in yolo.splitlines() if line.startswith("|") and re.search(r"card defect", line, re.I)]
    require(len(rows) == 1, f"expected one 'Card defect' row in the Deciding alone table, got {len(rows)}")
    require(re.search(r"park", rows[0], re.I) and re.search(r"never apply", rows[0], re.I),
            f"the chat's own card-defect rule no longer parks and never applies: {rows[0]}")


def case_upgrade_section():
    claude = (root / "CLAUDE.md").read_text()
    body = section(claude, "Upgrading the local install")
    require(body.strip(), "CLAUDE.md lost its 'Upgrading the local install' section")
    require("autometta check-build" in body, "the upgrade section does not name autometta check-build")
    require(not re.search(r"--version[^\n]*should match", body),
            "the upgrade section still offers autometta --version as the stale-build check")
    require(re.search(r"install-homebrew-local\.sh", body), "the upgrade section lost the reinstall command")


def case_agents_is_claude():
    agents = root / "AGENTS.md"
    require(agents.is_symlink() and agents.resolve() == (root / "CLAUDE.md").resolve(),
            "AGENTS.md is no longer a symlink to CLAUDE.md")


cases = dict(referee_amend_route=case_referee_amend_route, chat_amend_still_parked=case_chat_amend_still_parked,
             upgrade_section=case_upgrade_section, agents_is_claude=case_agents_is_claude)
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, OSError) as err:
        sys.exit(f"FAIL: 254-yolo-amend-and-upgrade-docs: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 254-yolo-amend-and-upgrade-docs\n'
