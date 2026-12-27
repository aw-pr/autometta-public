#!/usr/bin/env bash
# Frozen contract for stage card 408. A worker that died without an envelope
# is retried once, although the reaper removed its run worktree in the fire
# that marked it stalled.
#
# Each case is a throwaway repository with a real run worktree, driven by
# whole fires (process_repo) with the real reaper and the real requeue. The
# provider and network gates, the state-branch snapshot, the tmux viewer and
# the spawn itself are stood in for.
#
# Usage: automatic-retry-after-reap-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/408-automatic-retry-after-reap.md
die() { printf '%s\n' "$1" >&2; exit 1; }
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" XDG_STATE_HOME="$scratch/user/state"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$scratch/transcripts" AUTOMETTA_CODEX_SESSIONS="$scratch/sessions"
export AUTOMETTA_CLAUDE_PROJECTS_DIR="$HOME/.claude/projects" AI_QUOTA_DIR="$scratch/quota"
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
unset AUTOMETTA_SILENCE_KILL_SECONDS AUTOMETTA_DRAIN_FILE AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP
mkdir -p "$HOME" "$AUTOMETTA_HOME/log" "$AUTOMETTA_HOME/subscribers" "$scratch/transcripts" "$scratch/sessions"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
commit_state_branch() { return 0; }
ensure_tmux_viewer() { return 0; }
worker_admission_routes_ok() { return 0; }

stage=01-work
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
# Not this shell's child, so a kill leaves no zombie that still answers kill -0.
live_pid() {
  local pid
  pid="$(sleep 7195 >/dev/null 2>&1 & printf '%s' "$!")"
  printf '%s\n' "$pid" >>"$scratch/pids"
  printf '%s' "$pid"
}
gone() {
  local _
  for _ in $(seq 1 30); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done
  return 1
}
# new_repo <name> [worker]: a stage whose worker has died and written no envelope.
new_repo() {
  repo="$scratch/repos/$1" yaml="$scratch/repos/$1/state/state.yaml" log_file="$scratch/$1.log" starts_file="$scratch/$1.starts"
  local now worker="${2:-$sol}"; now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  : >"$log_file"; : >"$starts_file"
  mkdir -p "$repo/stage-cards"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\n' >"$repo/.gitignore"
  printf 'seed\n' >"$repo/result.txt"
  printf '# Stage card 01: fixture\n\n## Metadata\n\n- **Worker:** %s\n- **Verifier:** %s\n\n## Deliverables\n\n1. `result.txt`\n\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n' \
    "$worker" "$opus" >"$repo/stage-cards/$stage.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo"/state/{envelopes,verifiers,logs,active-agents,recent-agents}
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:900000000,clock_tick_cap:100000,clock_ticks_used:0,idle_ticks_used:0,consecutive_failure_cap:50,
    consecutive_failures:0,wall_clock_cap_seconds:864000,wall_clock_elapsed_seconds:0,halted:false}' >"$repo/state/budget.json"
  jq -n --arg id "$stage" --arg w "$worker" --arg v "$opus" --arg tip "$(git -C "$repo" rev-parse HEAD)" --arg now "$now" '
    {version:1,current_stage:$id,tick_count:0,last_tick_at:$now,stages:[{id:$id,status:"in_progress",base_branch:"dev",
     worker:$w,verifier:$v,dispatch_base_tip:$tip,started_at:$now,worker_pid:99990001,verifier_pid:null,verifier_attempts:0}]}' >"$yaml"
  : >"$repo/state/logs/$stage-worker.log"
  work="$(ensure_run_worktree "$repo" "$stage" dev)"
}
row() { state_json "$yaml" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | $1"; }
set_row() { state_apply_json "$yaml" "(.stages[] | select(.id == \"$stage\")) |= ($1)"; }
# A second worker that dies as the first did, unless the case wants it alive.
second=99990002
spawn_worker_for_stage() {
  printf 'start\n' >>"$starts_file"
  : >"$repo/state/logs/$stage-worker.log"
  [[ "$second" != live ]] || second="$(live_pid)"
  set_row ".worker_pid = $second"
}
starts() { grep -c . "$starts_file" || true; }
pins() { git -C "$repo" for-each-ref --format='%(refname)' "refs/heads/wip/$stage-attempt-*" | grep -c . || true; }
fire() {
  local rc
  set +e
  ( set -e; process_repo "$repo" "" ) >>"$log_file" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$log_file")"
}
stalled_and_reaped() {
  fire
  [[ "$(row .status)" == stalled && "$(row .stall_marker)" == worker_envelope_missing_after_exit ]] || die "setup: the dead worker's stage is $(row .status)"
  [[ ! -d "$work" ]] || die "setup: the reaper left the run worktree standing"
}
retried() { # <why>
  [[ "$(row .auto_retries)" == 1 ]] || die "$1: not retried (status $(row .status)): $(grep 'automatic retry' "$log_file" | tail -n 1)"
  [[ "$(starts)" == 1 ]] || die "$1: $(starts) workers started, not 1"
}

case_pinned() {
  new_repo pinned
  printf 'half done\n' >"$work/result.txt"
  stalled_and_reaped
  local pin; pin="$(row .wip_commit)"
  [[ "$(git -C "$repo" show "$pin:result.txt")" == 'half done' ]] || die "setup: the stall did not pin the attempt"
  fire
  retried "a pinned and reaped attempt"
  [[ "$(row .wip_commit)" == "$pin" && "$(pins)" == 1 ]] || die "the retry moved the pin or made another ($(pins) wip branches)"
  grep 'automatic retry 1' "$log_file" | grep -Fq "$pin" || die "the retry's log line does not name the pinned commit"
  [[ "$(jq .consecutive_failures "$repo/state/budget.json")" == 1 ]] || die "the retry changed the failure count"
  [[ "$(cat "$work/result.txt")" == seed ]] || die "the retried worker did not start from the base"
}
case_clean() {
  new_repo clean
  stalled_and_reaped
  fire
  retried "a clean and reaped attempt"
  [[ "$(pins)" == 0 ]] || die "the retry pinned a clean attempt"
  grep 'automatic retry 1' "$log_file" | grep -q 'preserved commit none' || die "the retry's log line does not say that no commit was kept"
  [[ "$(jq .consecutive_failures "$repo/state/budget.json")" == 1 && "$(cat "$work/result.txt")" == seed ]] || die "the retry of a clean attempt moved the failure count or did not start from the base"
}
case_once() {
  new_repo once
  stalled_and_reaped
  fire
  retried "the first death"
  fire; fire; fire
  [[ "$(starts)" == 1 && "$(row .status)" == stalled ]] || die "a second death was retried: $(starts) starts, status $(row .status)"
}
# The API-error rule reads the transcripts of the run worktree's path, which
# the retry shares with the worker that was stalled for its errors.
api_errors() { # <seconds ago> <session>
  local dir="$AUTOMETTA_CLAUDE_PROJECTS_DIR/${work//\//-}" n at
  at="$(date -u -r $(( $(date +%s) - $1 )) +%Y-%m-%dT%H:%M:%SZ)"
  mkdir -p "$dir"
  for n in 1 2 3 4 5 6; do jq -nc --arg ts "$at" '{type:"system",subtype:"api_error",timestamp:$ts}'; done >"$dir/$2.jsonl"
}
case_api_errors() {
  new_repo api_errors "$opus"
  local first; first="$(live_pid)"
  set_row ".worker_pid = $first | .started_at = \"$(date -u -r $(( $(date +%s) - 300 )) +%Y-%m-%dT%H:%M:%SZ)\""
  api_errors 60 first
  fire
  gone "$first" && [[ "$(row .status)" == stalled && ! -d "$work" ]] || die "setup: the worker with API errors is $(row .status)"
  second=live
  fire
  retried "a worker stalled for API errors"
  second="$(row .worker_pid)"
  fire
  [[ "$(row .status)" == in_progress ]] && kill -0 "$second" 2>/dev/null || die "the retried worker was ended for its predecessor's API errors: $(row .status), $(grep -c 'api errors' "$log_file") API-error stalls"
  # Its own errors still count, whatever the worker before it did in the same
  # transcript, as a resumed session has it.
  sleep 1
  api_errors 0 second
  local own; own="$(cat "$AUTOMETTA_CLAUDE_PROJECTS_DIR/${work//\//-}/second.jsonl")"
  { jq -nc --arg ts "$(date -u -r $(( $(date +%s) - 240 )) +%Y-%m-%dT%H:%M:%SZ)" '{type:"assistant",timestamp:$ts,message:{content:[{type:"tool_use",name:"Bash"}]}}'
    printf '%s\n' "$own"; } >"$AUTOMETTA_CLAUDE_PROJECTS_DIR/${work//\//-}/second.jsonl"
  fire
  gone "$second" && [[ "$(row .status)" == stalled ]] || die "the retried worker's own API errors no longer stall it"
  # A start that cannot be read leaves the ten-minute window as it was.
  new_repo unread_start "$opus"
  second="$(live_pid)"
  set_row ".worker_pid = $second | .started_at = \"not a time\""
  api_errors 60 first
  fire
  gone "$second" && [[ "$(row .status)" == stalled ]] || die "with an unreadable start the API errors no longer stall the worker"
}
case_docs() {
  python3 - "$root/docs/tick-loop.md" <<'PY' || exit 1
import re, sys
part = re.search(r"(?m)^\*\*Automatic retry\.\*\*.*$", open(sys.argv[1]).read())
if not part or not re.search(r"\breape[rd]\b", part.group()):
    sys.exit("docs/tick-loop.md, Automatic retry, does not say what happens once the worktree is reaped")
PY
}
# Controls: green on the base as well.
case_held() {
  # Commits left on the run branch and pinned nowhere are never thrown away.
  new_repo unpinned
  stalled_and_reaped
  local tip
  tip="$(git -C "$repo" commit-tree "dev^{tree}" -p dev -m 'work nobody pinned')"
  git -C "$repo" branch -f "$(run_branch_for_stage "$stage")" "$tip"
  fire; fire
  [[ "$(starts)" == 0 && "$(git -C "$repo" rev-parse "$(run_branch_for_stage "$stage")")" == "$tip" ]] || die "unpinned commits on the run branch were discarded"
  # A fault that another attempt cannot clear is left for a person.
  new_repo terminal
  stalled_and_reaped
  set_row '.stall_marker = "heartbeat_spend_kill"'
  fire; fire
  [[ "$(starts)" == 0 && "$(row .status)" == stalled ]] || die "a spend kill was retried"
}
case_standing() {
  # A worktree that still stands is preserved first, and a refusal stops there.
  sweep_repo_retention() { return 0; }
  new_repo standing
  printf 'half done\n' >"$work/result.txt"
  fire
  printf 'later work\n' >"$work/result.txt"
  fire
  retried "a standing worktree"
  [[ "$(git -C "$repo" show "$(row .wip_commit):result.txt")" == 'later work' ]] || die "work in a standing worktree was not preserved before the retry"
  new_repo refused
  fire
  git -C "$work" checkout -q --detach
  printf 'half done\n' >"$work/result.txt"
  fire
  [[ "$(starts)" == 0 && "$(cat "$work/result.txt")" == 'half done' ]] || die "a standing worktree that could not be preserved was discarded"
}

cases=(pinned clean once api_errors docs held standing)
failed=0 ran=0
for name in "${cases[@]}"; do
  [[ -z "$only" || "$only" == "$name" ]] || continue
  ran=1
  set +e
  ( set -e; "case_$name" ) >"$scratch/case.log" 2>&1
  code=$?
  set -e
  if (( code == 0 )); then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL: 408-automatic-retry-after-reap: %s: %s\n' "$name" "$(tail -n 1 "$scratch/case.log")" >&2
    failed=1
  fi
done
(( ran == 1 && failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: 408-automatic-retry-after-reap\n'
