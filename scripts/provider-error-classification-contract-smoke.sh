#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 290-provider-error-classification: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/290-provider-error-classification.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_CODEX_SESSIONS="$scratch/sessions"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_WAKEUPS=0 AUTOMETTA_NOTIFY=0
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export AUTOMETTA_ROOT="$root" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$AUTOMETTA_HOME/log" "$AUTOMETTA_CODEX_SESSIONS"
unset AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_DRAIN_FILE AUTOMETTA_CONTROLLER_MANDATE
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" AI_QUOTA_DIR="$scratch/quota"
unset AUTOMETTA_CODEX_MODE AUTOMETTA_CLAUDE_MODE AUTOMETTA_IGNORE_RESERVE AUTOMETTA_IGNORE_PACE
source "$root/scripts/tick.sh"
set -euo pipefail
commit_state_branch() { return 0; }
stage=01-finished
now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
case_repo() {
  repo="$scratch/$1/repo"
  yaml="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  mkdir -p "$repo"/{state/{envelopes,logs,verifiers},stage-cards}
  git -C "$repo" init -qb dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\n' >"$repo/.gitignore"
  cat >"$repo/stage-cards/$stage.md" <<'CARD'
# Stage card 01: fixture
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Fix rounds:** 0
## Deliverables
1. `result.txt`
## Budget
- **Spend basis:** 4.3M tokens
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
CARD
  git -C "$repo" add .
  git -C "$repo" commit -qm seed
  base="$(git -C "$repo" rev-parse HEAD)"
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:1000000,clock_tick_cap:1000,clock_ticks_used:0,consecutive_failure_cap:10,
    consecutive_failures:0,halted:false}' >"$budget"
  jq -n --arg id "$stage" --arg now "$now" --arg base "$base" '{version:1,current_stage:$id,stages:[
    {id:$id,status:"in_progress",base_branch:"dev",worker:"Codex fixture <worker@local>",verifier:"Codex fixture <verifier@local>",
     dispatch_base_tip:$base, started_at:$now,verifier_started_at:$now,verifier_pid:99999999,verifier_attempts:1},
    {id:"02-next",status:"pending"}]}' >"$yaml"
  ensure_run_worktree "$repo" "$stage" dev >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  printf 'candidate\n' >"$work/result.txt"
}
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
trace="$scratch/trace"
network_preflight_ok() { touch "$scratch/start"; return 1; }
spawn_worker_for_stage() { touch "$scratch/start"; return 1; }
spawn_verifier_for_stage() { touch "$scratch/start"; return 1; }
fire() {
  local rc=0
  ( quota_state_due=false; _process_repo_locked "$repo" "" ) >"$trace" 2>&1 || rc=$?
  if (( rc != 0 )) || [[ -e "$scratch/start" ]]; then
    fail "tick rc=$rc or unexpected dispatch: $(tail -n 5 "$trace" | tr '\n' ' ')"
  fi
  jq -e '.paused_until == null and .paused_reason == null and .dispatch_pause == null and .halted == false' "$budget" >/dev/null ||
    fail "unexpected pause or halt: $(jq -c '{paused_until,paused_reason,dispatch_pause,halted}' "$budget")"
}
settled() {
  local pin
  jq -e '.tokens_spent == 72816 and .clock_ticks_used == 1 and .consecutive_failures == 1' "$budget" >/dev/null ||
    fail "wrong interrupted-role accounting: $(cat "$budget")"
  jq -se 'length == 1 and .[0].role == "verifier" and .[0].result == "aborted" and .[0].total_tokens == 72816' \
    "$repo/state/cost-log.jsonl" >/dev/null || fail 'missing or duplicate aborted verifier charge'
  state_json "$yaml" | jq -e --argjson attempt "$1" '.current_stage == null and (.stages[0] |
    .status == "stalled" and .verifier_pid == null and .verifier_attempts == $attempt and
    .verifier_tokens == 72816 and (.auto_retries // 0) == 0)' >/dev/null || fail "wrong stalled state on attempt $1"
  pin="$(state_json "$yaml" | jq -er '.stages[0].wip_commit')" || fail 'no preserved commit'
  [[ "$(git -C "$repo" rev-parse "refs/heads/wip/$stage-attempt-1")" == "$pin" &&
     "$(git -C "$repo" show "$pin:result.txt")" == candidate && "$(cat "$work/result.txt")" == candidate ]] ||
    fail 'candidate lost from pin or run tree'
}
# Stop at the first repair gate. Even a downstream requeue refusal must fail the terminal case.
retry_probe() (
  repair_worktree_available() { touch "$repo/retry"; return 1; }
  auto_retry_dead_workers "$repo" "$yaml"
)
case_repo echo
state_apply_json "$yaml" '.stages[0].verifier_attempts = 3'
printf '%s\n' user "$content" 'assistant continues' "    48	$content" 'ERROR: invalid request' 'tokens used' '72,816' >"$repo/state/logs/$stage-verifier.log"
fire
settled 3
grep -Fq "verifier attempt cap (3) reached for $stage" "$trace" || fail 'prompt echo or numbered quote became terminal'
retry_probe
[[ -f "$repo/retry" ]] || fail 'ordinary unmarked stall did not reach retry gate'

terminal() {
  fire
  settled 1
  state_json "$yaml" | jq -e '.stages[0].stall_marker == "verifier_content_refusal"' >/dev/null || fail 'missing terminal marker'
  grep -Eq "^[^ ]+ stage $stage stalled: verifier_content_refusal$" "$trace" || fail 'missing stage-specific refusal diagnostic'
  export AUTOMETTA_ESCALATIONS="$repo/escalations"
  escalations_scan "$repo" >/dev/null
  find "$AUTOMETTA_ESCALATIONS/pending" -name "*-$stage-stalled.md" | grep -q . || fail 'no stalled escalation'
  retry_probe
  [[ ! -e "$repo/retry" ]] || fail 'terminal stall reached next-tick retry gate'
  state_json "$yaml" | jq -e '.stages[0].stall_marker == "verifier_content_refusal"' >/dev/null || fail 'terminal marker cleared on retry scan'
  settled 1
}
case_repo refusal
printf '%s\n' "$excerpt" "$content" "$content More provider detail." 'tokens used' '72,816' >"$repo/state/logs/$stage-verifier.log"
terminal
case_repo banner
state_apply_json "$yaml" '.stages[0].verifier = "Claude fixture <verifier@local>"'
printf '%s\n' 'Total tokens: 72816' "$excerpt" "$content" >"$repo/state/logs/$stage-verifier.log"
terminal
printf '%s\n' "$excerpt" >"$probe"
miss "" source
printf '%s\n' "$excerpt" 'ERROR: invalid request' >"$probe"
miss "" invalid
printf '%s\n' "$excerpt" "$refusal" >"$probe"
[[ "$(usage_limit_hit "$probe")" == "$refusal" ]] || fail 'source masked real 429'
# AUTOMETTA-CONTRACT-END
echo 'PASS: 290-provider-error-classification'
