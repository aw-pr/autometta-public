#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/236a-verifier-route-recovery.md
tmp="$(mktemp -d)"
tmp="$(cd "$tmp" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: 236a-verifier-route-recovery: $*" >&2; exit 1; }
export HOME="$tmp/home" AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null AUTOMETTA_NOTIFY=0
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_LOCAL_REFS="$tmp/refs" AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export PATH="$tmp/bin:$PATH"
unset AUTOMETTA_CODEX_MODE_WORKER AUTOMETTA_VERIFIER_PANEL
mkdir -p "$HOME" "$tmp/bin" "$AUTOMETTA_HOME/subscribers"
: >"$AUTOMETTA_LOCAL_REFS"
for cmd in op-fetch codex claude; do
  printf '#!/bin/sh\ntouch "%s/provider-called"\nexit 99\n' "$tmp" >"$tmp/bin/$cmd"
  chmod +x "$tmp/bin/$cmd"
done
source "$root/scripts/tick.sh"
set -euo pipefail
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }
repo="$tmp/repo"
stage=01-handoff
state="$repo/state/state.yaml"
budget="$repo/state/budget.json"
envelope="$repo/state/envelopes/$stage.json"
card="$repo/stage-cards/$stage.md"
queue="$AUTOMETTA_HOME/tick-requests"
mkdir -m 0700 "$queue"
mkdir -p "$repo/state/envelopes" "$repo/state/verifiers" "$repo/state/logs" "$repo/stage-cards"
printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$AUTOMETTA_HOME/subscribers/fixture.yaml"
git init -qb dev "$repo"
git -C "$repo" config user.name Fixture
git -C "$repo" config user.email fixture@local
printf '/state\n' >"$repo/.gitignore"
cat >"$card" <<'CARD'
# Stage card 01: handoff
## Metadata
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Dispatch:** serial
## Budget
- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 10 minutes
CARD
git -C "$repo" add . && git -C "$repo" commit -qm seed
base="$(git -C "$repo" rev-parse HEAD)"
work="$(ensure_run_worktree "$repo" "$stage" dev "$card")"
printf 'candidate\n' >"$work/output"
jq -n --arg id "$stage" --arg base "$base" --arg now "$(date -u +%FT%TZ)" '
  {version:1,current_stage:$id,stages:[{id:$id,run_id:"run-20261206-120000",status:"in_progress",
    base_branch:"dev",dispatch_base_tip:$base,started_at:$now,verifier_attempts:0,
    worker:"GPT-6.2 Sol <gpt-6-2-sol@local>",verifier:"Claude Opus 5.5 <claude-opus-5-5@local>"}]}' >"$state"
jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"preserve me"}' >"$envelope"
jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:0,
  clock_tick_cap:100,clock_ticks_used:0,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:0,
  consecutive_failures:0,consecutive_failure_cap:5,halted:false}' >"$budget"
cp "$envelope" "$tmp/original"
export AUTOMETTA_CLAUDE_MODE_VERIFIER='fixture-secret-canary'
( _process_repo_locked "$repo" "" ) >"$tmp/tick" 2>&1
jq -e '.halted and (.halt_reasons | index("dispatch-configuration-fault") != null)' "$budget" >/dev/null ||
  fail 'setup: tick did not latch verifier configuration fault'
yq -e '.stages[0].stall_marker == "dispatch_configuration_fault:verifier" and .stages[0].verifier_attempts == 0' "$state" >/dev/null ||
  fail 'verifier refusal did not return its reservation'
cmp -s "$envelope" "$tmp/original" || fail 'refusal changed the worker envelope'
yq -o=json '.' "$state" | jq -e '.stages[0] | tostring | contains("AUTOMETTA_CLAUDE_MODE_VERIFIER")' >/dev/null ||
  fail 'verifier route source absent from stalled stage'
! grep -Rq fixture-secret-canary "$repo/state" "$tmp/tick" || fail 'unsafe mode value persisted'
episode="$(jq -er .halted_at "$budget")"
resume() { "$root/bin/autometta" phat-controller resume-to-verifier "$repo" "$stage" --dispatch-fault "$1" >"$tmp/resume" 2>&1; }
refuse() {
  cp "$state" "$tmp/state.before"
  cp "$budget" "$tmp/budget.before"
  if resume "$1"; then fail "accepted $2"; fi
  cmp -s "$state" "$tmp/state.before" && cmp -s "$budget" "$tmp/budget.before" ||
    fail "$2 changed state or budget"
  [[ ! -e "$queue/pending" ]] || fail "$2 requested a tick"
}
refuse "$episode" 'still invalid route'
export AUTOMETTA_CLAUDE_MODE_VERIFIER=subscription
refuse '2026-01-01T00:00:00Z' 'stale halt episode'
cp "$budget" "$tmp/fault"
budget_write_atomic "$repo" '.halt_reason = "token-cap" | .halt_reasons = ["token-cap"]'
refuse "$episode" 'separate budget halt'
cp "$tmp/fault" "$budget"
budget_write_atomic "$repo" '.halted_at = "2026-12-06T23:59:59Z"'
refuse "$episode" 'new halt of the same category'
cp "$tmp/fault" "$budget"
jq '.notes = "changed under the same stage id"' "$tmp/original" >"$envelope"
refuse "$episode" 'changed worker envelope with matching stage id'
printf '{"stage_id":"another-stage","status":"pass"}\n' >"$envelope"
refuse "$episode" 'replaced worker envelope'
cp "$tmp/original" "$envelope"
acquire_repo_lock "$repo" || fail 'setup: cannot acquire repo lock'
refuse "$episode" 'busy repo'
release_repo_lock "$repo"
resume "$episode" || fail 'matching halt and preserved worker could not resume'
yq -e '.current_stage == "01-handoff" and .stages[0].status == "in_progress" and .stages[0].verifier_attempts == 0' "$state" >/dev/null ||
  fail 'resume did not arm only the verifier'
jq -e '(.halted == false) and .token_cap_total == 100000000 and .consecutive_failure_cap == 5' "$budget" >/dev/null ||
  fail 'matching halt remained or budget caps changed'
cmp -s "$envelope" "$tmp/original" || fail 'resume changed worker envelope'
[[ "$(cat "$work/output")" == candidate && "$(git -C "$work" rev-parse HEAD)" == "$base" ]] || fail 'candidate changed'
[[ -d "$queue/pending" ]] || fail 'resume did not request verifier visit'
rmdir "$queue/pending"
refuse "$episode" 'duplicate recovery'
[[ ! -e "$tmp/provider-called" ]] || fail 'refusal or recovery launched a provider'
# AUTOMETTA-CONTRACT-END
echo 'PASS guarded verifier route recovery'
