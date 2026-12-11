#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/236-effective-role-preflight.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: 236-effective-role-preflight: $*" >&2; exit 1; }
export AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null AUTOMETTA_NOTIFY=0
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_MODE=subscription
unset AUTOMETTA_CODEX_MODE_WORKER
export HOME="$tmp/home" REPO_ROOT="$tmp/repo" AUTOMETTA_ROOT="$root"
export AUTOMETTA_LOCAL_REFS="$tmp/refs" PATH="$tmp/bin:$PATH"
unset AUTOMETTA_CLAUDE_MODE AUTOMETTA_CLAUDE_MODE_WORKER AUTOMETTA_CLAUDE_MODE_VERIFIER
mkdir -p "$HOME" "$REPO_ROOT" "$tmp/bin"
: >"$AUTOMETTA_LOCAL_REFS"
for cmd in op-fetch claude codex; do
  printf '#!/bin/sh\ntouch "%s/started"\nexit 99\n' "$tmp" >"$tmp/bin/$cmd"
  chmod +x "$tmp/bin/$cmd"
done
cat >"$REPO_ROOT/.autometta.local.yaml" <<'YAML'
auth:
  claude:
    mode: subscription
    verifier:
      mode: local
YAML
auth() { "$root/bin/autometta" auth check claude "$@" >"$tmp/result" 2>&1; }
if [[ "${1:-}" != tick ]]; then
auth || fail 'legacy family check lost its subscription result'
grep -q subscription "$tmp/result" || fail 'legacy subscription missing'
auth --role worker || fail 'valid worker subscription refused'
grep -q subscription "$tmp/result" || fail 'worker subscription missing'
if auth --role verifier; then fail 'verifier check accepted the manifest local override'; fi
grep -q 'auth.claude.verifier.mode' "$tmp/result" || fail 'manifest role key missing'
grep -qi 'local' "$tmp/result" || fail 'local refusal missing'
if AUTOMETTA_CLAUDE_MODE_WORKER=local auth --role worker; then fail 'worker check accepted its local override'; fi
grep -q AUTOMETTA_CLAUDE_MODE_WORKER "$tmp/result" || fail 'worker override key missing'
AUTOMETTA_CLAUDE_MODE=subscription auth --role verifier || fail 'family override lost precedence over manifest'
if AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CLAUDE_MODE_VERIFIER=local auth --role verifier; then
  fail 'family override masked a verifier environment override'
fi
grep -q AUTOMETTA_CLAUDE_MODE_VERIFIER "$tmp/result" || fail 'verifier override key missing'
if AUTOMETTA_CLAUDE_MODE_VERIFIER=fixture-secret-canary auth --role verifier; then fail 'unknown mode accepted'; fi
grep -q AUTOMETTA_CLAUDE_MODE_VERIFIER "$tmp/result" || fail 'invalid-mode source missing'
! grep -q fixture-secret-canary "$tmp/result" || fail 'invalid-mode value leaked'
if auth --role other; then fail 'unknown role accepted'; fi
[[ ! -e "$tmp/started" ]] || fail 'subscription route check called a provider or secret helper'
fi

# Pending subscriber fixture with the stage 199 tick seam and fake worker.
source "$root/scripts/tick.sh"
set -euo pipefail
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }
spawn_worker_for_stage() { touch "$tmp/worker-started"; }
repo="$REPO_ROOT"
state="$repo/state/state.yaml"
stage=01-route
mkdir -p "$repo/stage-cards" "$repo/state"
git init -qb dev "$repo"
git -C "$repo" config user.name Fixture
git -C "$repo" config user.email fixture@local
printf '/state\n/.autometta.local.yaml\n' >"$repo/.gitignore"
cat >"$repo/stage-cards/$stage.md" <<'CARD'
# Stage card 01: route fixture
## Metadata
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Dispatch:** serial
## Budget
- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 10 minutes
CARD
git -C "$repo" add . && git -C "$repo" commit -qm seed
jq -n --arg id "$stage" '
  {version:1,current_stage:null,stages:[{id:$id,status:"pending",base_branch:"dev",
   worker:"GPT-6.2 Sol <gpt-6-2-sol@local>",verifier:"Claude Opus 5.5 <claude-opus-5-5@local>"}]}' >"$state"
jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:0,
  clock_tick_cap:100,clock_ticks_used:0,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:0,
  consecutive_failures:0,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
( _process_repo_locked "$repo" "" ) >"$tmp/tick" 2>&1
[[ ! -e "$tmp/worker-started" ]] || fail 'tick started the worker with an invalid effective verifier route'
[[ ! -e "$(worktree_path_for_stage "$repo" "$stage")" ]] || fail 'invalid route cut a run worktree'
yq -e '.current_stage == null and .stages[0].started_at == null' "$state" >/dev/null ||
  fail 'invalid route reserved a worker start'
grep -q 'auth.claude.verifier.mode' "$tmp/tick" || fail 'tick omitted the conflicting role key'
[[ ! -e "$tmp/started" ]] || fail 'tick started a provider or secret helper'
# AUTOMETTA-CONTRACT-END
echo 'PASS effective role preflight'
