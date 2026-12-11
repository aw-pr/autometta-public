#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 280-pause-accounting: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/280-pause-accounting.md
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
network_preflight_ok() { fail "network preflight during pause"; }
spawn_worker_for_stage() { fail "worker start during pause"; }
spawn_verifier_for_stage() { fail "verifier start during pause"; }
fix_loop_referee_handoff() { touch "$scratch/unexpected-start"; fail "referee admission during pause"; }
fix_loop_drive() { touch "$scratch/unexpected-start"; fail "fix loop driven during pause"; }
collect_missing_failure_classes() {
  if jq -e '.criteria[] | select(.verdict == "FAIL" and .failure_class == null)' "$1/$4" >/dev/null; then
    touch "$scratch/unexpected-start"
    fail "classification requested during pause"
  fi
  return 0
}

stage=01-finished
until_epoch="$(( $(date +%s) + 3600 ))"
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
- **Fix rounds:** 0
## Deliverables
1. `result.txt`
## Budget
- **Spend basis:** 4.3M tokens
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
CARD
  cp "$repo/stage-cards/$stage.md" "$repo/stage-cards/02-next.md"
  git -C "$repo" add .
  git -C "$repo" commit -qm seed
  base="$(git -C "$repo" rev-parse HEAD)"
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:1000000,clock_tick_cap:1000,clock_ticks_used:0,consecutive_failure_cap:10,
    consecutive_failures:0,halted:false}' >"$budget"
  jq -n --arg id "$stage" --arg now "$now" --arg base "$base" '{version:1,current_stage:$id,stages:[
    {id:$id,status:"in_progress",base_branch:"dev",worker:"Codex fixture <worker@local>",verifier:"Claude fixture <verifier@local>",
     dispatch_base_tip:$base, started_at:$now,verifier_started_at:$now,verifier_attempts:1},
    {id:"02-next",status:"pending"}]}' >"$yaml"
  ensure_run_worktree "$repo" "$stage" dev >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  printf 'candidate\n' >"$work/result.txt"
  budget_pause_until "$repo" "$until_epoch" "fixture session pause"
}
fire() {
  ( quota_state_due=false; _process_repo_locked "$repo" "" )
  [[ ! -e "$scratch/unexpected-start" ]] || fail "new role requested"
  escalations_scan "$repo"
  jq -e --argjson until "$until_epoch" '.paused_until == $until' "$budget" >/dev/null || fail "pause cleared"
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] || fail "PASS integrated during pause"
  state_json "$yaml" | jq -e '.stages[1].status == "pending"' >/dev/null || fail "successor moved"
}
charge() {
  jq -e --argjson expected "$1" '.tokens_spent == $expected' "$budget" >/dev/null ||
    fail "$role charge: expected $1, observed $(jq -r .tokens_spent "$budget")"
  jq -se --arg role "$role" --argjson expected "$1" 'length == 1 and
    .[0].role == $role and .[0].total_tokens == $expected' "$repo/state/cost-log.jsonl" >/dev/null ||
    fail "$role cost row absent, duplicated or wrong"
}
for result in FAIL PASS worker; do
  case_repo "$result"
  if [[ "$result" == worker ]]; then
    role=worker
    printf '{"stage_id":"01-finished","status":"pass","deliverables":["result.txt"],"notes":"fixture"}\n' >"$repo/state/envelopes/$stage.json"
    state_apply_json "$yaml" '.stages[0] |= (.worker_pid = 99999999 | del(.verifier_started_at))'
  else
    role=verifier
    printf '{"stage_id":"01-finished","overall":"%s","criteria":[{"id":1,"verdict":"%s","failure_class":"environment","evidence":"fixture"}]}\n' "$result" "$result" >"$repo/state/verifiers/$stage.json"
    state_apply_json "$yaml" '.stages[0] |= (.verifier_pid = 99999999 | .verifier_artefact = "state/verifiers/01-finished.json")'
  fi
  printf 'Total tokens: 321\n' >"$repo/state/logs/$stage-$role.log"
  if [[ "$result" == worker ]]; then
    evidence="$repo/state/envelopes/$stage.json"
  else
    evidence="$repo/state/verifiers/$stage.json"
  fi
  cp "$evidence" "$scratch/original-evidence"
  fire
  charge 321
  if [[ "$result" == FAIL ]]; then
    state_json "$yaml" | jq -e '.stages[0].status == "verifier_failed" and .current_stage == null' >/dev/null ||
      fail "FAIL did not settle"
    pin="$(state_json "$yaml" | jq -er '.stages[0].wip_commit')" || fail "failed candidate has no pin"
    [[ "$(git -C "$repo" show "$pin:result.txt")" == candidate ]] || fail "failed diff was not pinned"
    [[ -n "$(find "$AUTOMETTA_ESCALATIONS/pending" -name '*-01-finished-verifier_failed.md' -print)" ]] ||
      fail "FAIL did not escalate"
  else
    state_json "$yaml" | jq -e '.stages[0].status == "in_progress"' >/dev/null || fail "$result cannot resume"
    [[ "$(cat "$work/result.txt")" == candidate ]] || fail "$result candidate disappeared"
  fi
  fire
  charge 321
  if [[ "$result" != FAIL ]]; then
    cmp -s "$scratch/original-evidence" "$evidence" || fail "$role evidence changed during pause"
  fi
done
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 280 pause accounting'
