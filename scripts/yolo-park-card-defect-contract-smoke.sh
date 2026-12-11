#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 277-yolo-park-card-defect: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/277-yolo-park-card-defect.md
case "${1:-}" in
  ""|fixer_gate|park_clause) ;;
  *) fail "unknown case: $1" ;;
esac

if [[ -z "${1:-}" || "$1" == fixer_gate ]]; then
  export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0
  repo="$scratch/repo"
  mkdir -p "$HOME" "$AUTOMETTA_HOME" "$repo/state"
  fixture_gate() (
    source "$root/scripts/tick.sh"
    source "$root/scripts/phat-controller.sh" --tick-repair-library
    set -euo pipefail
    pc_repair_quota_gate() { printf 'quota reached\n'; }
    budget_gate_dispatch() { return 0; }
    network_preflight_ok() { return 0; }
    pc_fixer_dispatch_gate "$repo" "$repo/state/state.yaml" 01-fixture
  )
  printf '{}\n' >"$repo/state/budget.json"
  [[ "$(fixture_gate)" == "quota reached" ]] || fail "fixer_gate: unheld control did not reach quota"
  printf '%s\n' '{"operator_hold":{"state":"held","set_at":"2026-01-01T00:00:00Z","held_at":"2026-01-01T00:00:00Z","cause":"operator"}}' >"$repo/state/budget.json"
  rc=0
  output="$(fixture_gate 2>"$scratch/gate.err")" || rc=$?
  [[ "$rc" == 3 && -z "$output" ]] || fail "fixer_gate: held fixture did not refuse before quota"
  grep -Fq 'operator hold: refusing start for 01-fixture' "$scratch/gate.err" ||
    fail "fixer_gate: hold refusal missing"
  printf 'PASS fixer_gate\n'
fi

if [[ -z "${1:-}" || "$1" == park_clause ]]; then
  python3 - "$root/skills/yolo/SKILL.md" <<'PY'
from pathlib import Path
import re
import sys

heading = "## Parking an open fix loop"
next_heading = "## Session holds"
clauses = {
    "eligibility": (
        "After rechecking the current episode, an unattended chat may use "
        "`autometta hold <repo>` to park a stage with an open fix loop it has "
        "classified as a card defect, only when it can establish that no other "
        "queued stage can move."
    ),
    "uncertainty": (
        "If the classification, loop status or queue eligibility is uncertain, "
        "do not place a hold and record the decision needed from the operator."
    ),
    "effect": (
        "Confirm the repo-wide hold is in force. It blocks new fixer dispatches. "
        "Work already in flight can continue."
    ),
    "hand_back": (
        "Log the stage, diagnosis, queue evidence and confirmed hold. "
        "Leave the hold for the operator and give `autometta release <repo>` "
        "at hand-back."
    ),
}


def problem(text):
    sections = re.split(r"(?m)^(## [^\n]+)\n", text)
    if sections.count(heading) != 1:
        return "missing or repeated Parking an open fix loop section"
    index = sections.index(heading)
    if sections[index + 2:index + 3] != [next_heading]:
        return "parking section must immediately precede Session holds"
    paragraphs = [" ".join(p.split()) for p in re.split(r"\n\s*\n", sections[index + 1].strip())]
    for name, clause in clauses.items():
        if clause not in paragraphs:
            return f"missing {name} paragraph"
    if len(paragraphs) != len(clauses):
        return "unexpected prose in the parking section"
    return None


def require(condition, reason):
    if not condition:
        sys.exit(f"FAIL: 277-yolo-park-card-defect: park_clause: {reason}")


body = "\n\n".join(clauses.values())
control = f"{heading}\n\n{body}\n\n{next_heading}\n"
require(problem(control) is None, "valid clause fixture rejected")
near_misses = {
    "eligibility": ("only when it can establish that no other queued stage can move.", "when no other stage is running."),
    "uncertainty": ("do not place a hold", "hold the repo as a precaution"),
    "effect": ("Work already in flight can continue.", "This stops all work in flight."),
    "hand_back": ("give `autometta release <repo>`", "release the hold yourself"),
}
for name, (valid, invalid) in near_misses.items():
    require(problem(control.replace(valid, invalid)) == f"missing {name} paragraph",
            f"{name} near miss did not trip its assertion")
require(problem(f"{heading}\n\n{next_heading}\n\n{body}\n") == "missing eligibility paragraph",
        "clause outside its section was accepted")
require(problem(control.replace(next_heading, f"## Unrelated\n\n{next_heading}")) ==
        "parking section must immediately precede Session holds", "misplaced section was accepted")

result = problem(Path(sys.argv[1]).read_text(encoding="utf-8"))
require(result is None, result)
print("PASS park_clause")
PY
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 277-yolo-park-card-defect\n'
