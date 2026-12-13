#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 290-provider-error-classification: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/290-provider-error-classification.md
# Reuse the frozen finished-role fixture, stopping before its paused scenarios.
sed -n '/^export HOME=/,/^fire() {/ { /^fire() {/d; p; }' "$root/scripts/pause-accounting-contract-smoke.sh" >"$scratch/setup"
source "$scratch/setup"
excerpt=$'    48\tRATE_LIMIT = re.compile(r"\\b429\\b")\n    89\t    cause = "rate_limit"'
content='ERROR: This content was flagged for possible cybersecurity risk.'
probe="$scratch/probe"
miss() {
  local rc=0 line
  line="$(usage_limit_hit "$probe" "$1")" || rc=$?
  [[ "$rc" == 1 && -z "$line" ]] || fail "$2 returned $rc [$line]"
}
for refusal in "You've hit your session limit" "ERROR: You've hit your usage limit. Try again at 3:49 PM." 'ERROR: HTTP 429 Too Many Requests'; do
  printf '%s\n' "$refusal" >"$probe"
  [[ "$(usage_limit_hit "$probe")" == "$refusal" ]] || fail "lost $refusal"
  miss "$probe" completed
done
printf '%s\n' "$content" >"$probe"
miss "" content
case_repo refusal
jq 'del(.paused_until,.pause_reason)' "$budget" >"$scratch/new"
mv "$scratch/new" "$budget"
state_apply_json "$yaml" '.stages[0].verifier_pid = 99999999'
logfile="$repo/state/logs/$stage-verifier.log"
printf '%s\n' "$excerpt" "$content" >"$logfile"
( quota_state_due=false; _process_repo_locked "$repo" "" ) >"$scratch/trace" 2>&1 || fail "fixture tick failed"
jq -e '(.paused_until // 0) == 0' "$budget" >/dev/null || fail 'numbered source plus content refusal paused quota'
state_json "$yaml" | jq -e '.current_stage == null and .stages[0].status == "stalled" and
  .stages[0].verifier_pid == null and .stages[0].verifier_attempts == 1' >/dev/null || fail 'content refusal did not settle on first exit'
escalations_scan "$repo" >/dev/null
find "$AUTOMETTA_ESCALATIONS/pending" -name "*-$stage-stalled.md" | grep -q . || fail 'no stalled escalation'
grep -Ei 'content (refusal|policy)|provider[- ](content[- ])?refusal' "$scratch/trace" >/dev/null || fail 'no distinct refusal diagnostic'
[[ "$(cat "$work/result.txt")" == candidate ]] || fail 'candidate lost'
printf '%s\n' "$excerpt" >"$probe"
miss "" source
printf '%s\n' "$excerpt" 'ERROR: invalid request' >"$probe"
miss "" invalid
printf '%s\n' "$excerpt" "$refusal" >"$probe"
[[ "$(usage_limit_hit "$probe")" == "$refusal" ]] || fail 'source masked real 429'
# AUTOMETTA-CONTRACT-END
echo 'PASS: 290-provider-error-classification'
