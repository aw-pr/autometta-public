#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 342-recovery-counts: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/342-recovery-counts.md
export HOME="$tmp/home" AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller"
export PHAT_CONTROLLER_HOME="$AUTOMETTA_HOME" AUTOMETTA_ESCALATIONS="$tmp/escalations"
export AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
repo="$tmp/subscriber"
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$repo"/{stage-cards,state/verifiers}
cat >"$repo/state/state.yaml" <<'YAML'
current_stage: null
stages:
  - id: 21-closed
    status: verifier_failed
    started_at: "2026-12-19T10:00:00Z"
    verifier_attempts: 2
    fixer_round: 1
    fix_loop: {state: closed, opened_at: "2026-12-19T10:01:00Z", rounds_limit: 2, allowance_tokens: 9000, spend_tokens: 9000, reason: allowance}
  - id: 22-spent
    status: stalled
    started_at: "2026-12-19T11:00:00Z"
    verifier_attempts: 1
    fixer_round: 2
  - id: 23-legacy
    status: verifier_failed
    started_at: "2026-12-19T12:00:00Z"
    verifier_attempts: 1
YAML
card() {
  printf '# Fixture\n\n## Metadata\n\n- **Recovery attempt:** %s\n- **Recovery attempts:** %s\n' "$2" "$3" >"$repo/stage-cards/$1.md"
}
card 21-closed 1 3
card 22-spent 4 4
printf '# Legacy\n' >"$repo/stage-cards/23-legacy.md"
for id in 21-closed 23-legacy; do
  printf '{"stage_id":"%s","verdict":"FAIL","criteria":[]}\n' "$id" >"$repo/state/verifiers/$id.json"
done
ledger="$repo/state/uat/21-closed/attempts.jsonl"
mkdir -p "$(dirname "$ledger")"
cat >"$ledger" <<'JSON'
{"v":1,"seq":1,"stage":"21-closed","event":"worker_started","attempt":1,"key":"w1"}
{"v":1,"seq":2,"stage":"21-closed","event":"worker_started","attempt":2,"key":"w2"}
JSON
cp -R "$repo" "$tmp/before"
(
  source "$root/scripts/escalations.sh"
  escalations_scan "$repo"
) >"$tmp/scan" || fail "escalations_scan"
for id in 21-closed 22-spent 23-legacy; do
  "$root/scripts/phat-controller.sh" recovery-plan "$repo" "$id" >"$tmp/$id.json" || fail "$id recovery-plan"
done
for input in state/state.yaml stage-cards state/uat state/verifiers; do
  diff -qr "$tmp/before/$input" "$repo/$input" || fail "changed $input"
done

python3 -IB - "$tmp" <<'PY'
import json
import sys
from pathlib import Path

tmp = Path(sys.argv[1])
errors = []

def check(stage, status, attempt, cap, left, rounds, verifier_left, facts):
    files = list((tmp / "escalations/pending").glob(f"*-subscriber-{stage}-{status}.md"))
    if len(files) != 1:
        sys.exit(f"FAIL: 342-recovery-counts: {stage} expected one escalation, saw {len(files)}")
    text = files[0].read_text()
    plan = json.loads((tmp / f"{stage}.json").read_text())
    if plan["episode"]["stage"] != stage or plan["episode"]["status"] != status:
        sys.exit(f"FAIL: 342-recovery-counts: {stage} wrong episode")
    actual = text.partition(f"Stage {stage} entered {status}\n\n")[2].partition("\nPinned:")[0]
    if actual != facts:
        errors.append(f"{stage} escalation got {actual!r}")
    expected = dict(implementation_attempt=attempt, implementation_cap=cap,
                    worker_attempt=attempt, worker_attempt_cap=cap, worker_attempts_left=left,
                    fixer_rounds_used=rounds, verifier_cap=3, verifier_attempts_left=verifier_left,
                    route="park")
    for key, want in expected.items():
        got = plan.get(key)
        if type(got) != type(want) or got != want:
            errors.append(f"{stage} {key} expected {want}, got {got!r}")
    if "fixer_round" in plan:
        errors.append(f"{stage} plan sets fixer decision key")

check("21-closed", "verifier_failed", 1, 3, 2, 1, 1,
      "Worker recovery attempts (card only)\nAttempt: 1 of 3, 2 left\n"
      "Worker starts: 2 recorded, card says attempt 1\nFixer rounds used: 1")
check("22-spent", "stalled", 4, 4, 0, 2, 2,
      "Worker recovery attempts (card only)\nAttempt: 4 of 4, 0 left\nFixer rounds used: 2")
check("23-legacy", "verifier_failed", 1, 10, 9, 0, 2,
      "Attempt: 1 of 10, 9 left (default attempt and limit)")
if errors:
    sys.exit("FAIL: 342-recovery-counts: " + " | ".join(errors))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 342-recovery-counts: 3 cases\n'
