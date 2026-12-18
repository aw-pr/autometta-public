#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/305-hook-group-order.md
export HOME="$tmp" CLAUDE_CONFIG_DIR="$tmp/claude" CODEX_HOME="$tmp/codex"
export AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller" PYTHONDONTWRITEBYTECODE=1
if [[ "${1:-}" == regressions ]]; then
  python3 "$root/scripts/lib/test_wakeups.py" WakeupTests.test_only_claude_gets_async_rewake_and_install_preserves_other_hooks WakeupTests.test_installer_upgrades_all_old_waiters_once
  bash "$root/scripts/session-start-escalations-smoke.sh"
  exit 0
fi
python3 - "$root/scripts/install-escalation-hook.sh" "${1:-claude}" <<'PY'
import json, os, subprocess, sys
from pathlib import Path

installer, case = sys.argv[1:]
paths = {"claude": Path(os.environ["CLAUDE_CONFIG_DIR"]) / "settings.json",
         "codex": Path(os.environ["CODEX_HOME"]) / "hooks.json"}

def fail(reason):
    sys.exit(f"FAIL: 305-hook-group-order: {case}: {reason}")

def check(family, stale=None):
    def snapshot():
        return {p: p.read_bytes() for path in paths.values() for p in path.parent.glob("*") if p.is_file()}
    before = snapshot()
    run = subprocess.run([installer, "--check", "--family", family], capture_output=True, text=True)
    if snapshot() != before:
        fail("check changed settings or backups")
    if run.returncode != int(bool(stale)):
        fail(f"exit {run.returncode}: {run.stdout.strip()} {run.stderr.strip()}")
    for name in paths if family == "all" else [family]:
        status = "missing or stale" if name == stale else "installed"
        if f"{status}: {name} escalation hooks" not in run.stdout:
            fail(f"wrong status for {name}")

for family in paths:
    check(family, family)
subprocess.run([installer, "--family", "all"], check=True, stdout=subprocess.DEVNULL)
check("all")
other = {"matcher": "Bash", "hooks": [{"type": "command", "command": "other-tool"}]}
for family, path in paths.items():
    data = json.loads(path.read_text())
    groups = data["hooks"]
    if case == "guards":
        cases = ["missing", "duplicate", "timeout", "matcher", "extra", "mixed", "command", "marker"]
        if family == "claude":
            cases.extend(["swap", "async", "merge"])
        for mutation in cases:
            fresh = json.loads(path.read_text())
            hooks = fresh["hooks"]
            if mutation == "missing":
                hooks["SessionEnd"].pop()
            elif mutation == "duplicate":
                hooks["PostToolUse"].append(hooks["PostToolUse"][0])
            elif mutation == "timeout":
                hooks["Stop"][-1]["hooks"][0]["timeout"] = 1
            elif mutation == "matcher":
                hooks["SessionStart"][0]["matcher"] = "restricted"
            elif mutation == "mixed":
                hooks["PostToolUse"][0]["hooks"].extend(other["hooks"])
            elif mutation == "command":
                hooks["SessionStart"][0]["hooks"][0]["command"] += " --wrong"
            elif mutation == "marker":
                hooks["PreToolUse"] = [{"hooks": [{"type": "command", "command": "other scripts/wakeups.sh"}]}]
            elif mutation == "swap":
                hooks["SessionStart"].reverse()
            elif mutation == "async":
                hooks["Stop"][-1]["hooks"][0]["asyncRewake"] = False
            elif mutation == "merge":
                hooks["Stop"][0]["hooks"].extend(hooks["Stop"].pop()["hooks"])
            else:
                hooks["PreToolUse"] = [hooks["SessionStart"][0]]
            path.write_text(json.dumps(fresh))
            check("all", family)
            path.write_text(json.dumps(data))
    elif case in (family, "all", "install"):
        for event in ("SessionStart", "UserPromptSubmit", "PostToolUse", "Stop", "SessionEnd"):
            groups[event].insert(1, other)
        path.write_text(json.dumps(data))
        if case == "install":
            original = path.read_bytes()
            subprocess.run([installer, "--family", family], check=True, stdout=subprocess.DEVNULL)
            backups = list(path.parent.glob(path.name + ".bak-*"))
            if len(backups) != 1 or backups[0].read_bytes() != original:
                fail("expected one original backup")
            for items in groups.values():
                items.insert(0, items.pop(1))
            if json.loads(path.read_text()) != data:
                fail("install did not restore canonical order")
            check(family)
if case not in ("guards", "install"):
    check(case)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: hook group order\n'
