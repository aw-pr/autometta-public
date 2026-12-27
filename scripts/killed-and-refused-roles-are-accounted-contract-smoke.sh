#!/usr/bin/env bash
# Frozen contract for stage card 360. What the tick does about a role that was
# killed or refused: a spend kill waits for a person, an instant provider
# refusal costs a verifier no attempt, and every role the tick kills is
# charged once.
#
# Every case is its own throwaway repository with a real run worktree, driven
# by whole fires (process_repo), so the real heartbeat makes the kills. The
# real reaper runs too, except in cases that keep the run worktree standing so
# that the automatic retry can act. Fake roles are single sleeping processes.
# The provider and network gates, the state-branch snapshot and the tmux
# viewer are stood in for.
#
# Usage: killed-and-refused-roles-are-accounted-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local pid
  while IFS= read -r pid; do
    [[ -n "$pid" ]] && kill "$pid" 2>/dev/null || true
  done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 360-killed-and-refused-roles-are-accounted: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/360-killed-and-refused-roles-are-accounted.md
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" XDG_STATE_HOME="$scratch/user/state"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$scratch/transcripts" AUTOMETTA_CODEX_SESSIONS="$scratch/sessions"
export AUTOMETTA_CLAUDE_PROJECTS_DIR="$HOME/.claude/projects" AI_QUOTA_DIR="$scratch/quota"
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
unset AUTOMETTA_SILENCE_KILL_SECONDS AUTOMETTA_OUTLIER_KILL_MULTIPLE AUTOMETTA_OUTLIER_TOTAL_KILL_MULTIPLE \
  AUTOMETTA_OUTLIER_MULTIPLE AUTOMETTA_OUTLIER_BASELINE_WINDOW AUTOMETTA_OUTLIER_MIN_SAMPLES \
  AUTOMETTA_API_ERROR_WINDOW_MIN AUTOMETTA_REPAIR_ATTEMPT_CAP PHAT_CONTROLLER_REPAIR_ATTEMPT_CAP \
  AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_DRAIN_FILE AUTOMETTA_IGNORE_PACE
mkdir -p "$HOME" "$AUTOMETTA_HOME/log" "$AUTOMETTA_HOME/subscribers" "$scratch/transcripts" "$scratch/sessions"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

die() { printf '%s\n' "$1" >&2; exit 1; }

quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
commit_state_branch() { return 0; }
ensure_tmux_viewer() { return 0; }
worker_admission_routes_ok() { return 0; }

stage=01-work
codex='GPT-6.2 Sol <gpt-6-2-sol@local>'
claude='Claude Opus 5.6 <claude-opus-5-6@local>'

ago() { python3 -c 'import sys,datetime as d; print((d.datetime.now(d.timezone.utc)-d.timedelta(seconds=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"; }
age_file() { python3 -c 'import os,sys,time; t=time.time()-int(sys.argv[2]); os.utime(sys.argv[1],(t,t))' "$1" "$2"; }

# A process that is not this shell's child, so a kill leaves no zombie that
# still answers kill -0.
live_pid() {
  local pid
  pid="$(sleep 7195 >/dev/null 2>&1 & printf '%s' "$!")"
  printf '%s\n' "$pid" >>"$scratch/pids"
  printf '%s' "$pid"
}
dead_pid() { # <n>: distinct and never a real process
  printf '%s' "$((99990000 + $1))"
}
gone() {
  local _
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  return 1
}

# new_repo <name> <worker-identity> <verifier-identity>
new_repo() {
  name="$1"
  repo="$scratch/repos/$name"
  yaml="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  marks="$scratch/marks/$name"
  mkdir -p "$repo/stage-cards" "$marks"
  : >"$marks/worker-starts"
  : >"$marks/verifier-starts"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf 'state/**\n' >"$repo/.gitignore"
  printf 'seed\n' >"$repo/result.txt"
  {
    printf '# Stage card 01: fixture\n\n## Metadata\n\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n- **Fix rounds:** 0\n' "$2" "$3"
    printf '\n## Deliverables\n\n1. `result.txt`\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$stage.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo"/state/{envelopes,verifiers,logs,active-agents,recent-agents}
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:900000000,clock_tick_cap:100000,clock_ticks_used:0,idle_ticks_used:0,consecutive_failure_cap:50,
    consecutive_failures:0,wall_clock_cap_seconds:864000,wall_clock_elapsed_seconds:0,halted:false}' >"$budget"
  : >"$repo/state/cost-log.jsonl"
  jq -n --arg id "$stage" --arg w "$2" --arg v "$3" --arg tip "$(git -C "$repo" rev-parse HEAD)" --arg now "$(ago 0)" '
    {version:1,current_stage:$id,tick_count:0,last_tick_at:$now,stages:[{id:$id,status:"in_progress",base_branch:"dev",
     worker:$w,verifier:$v,dispatch_base_tip:$tip,started_at:$now,worker_pid:null,verifier_pid:null,verifier_attempts:0}]}' >"$yaml"
  work="$(ensure_run_worktree "$repo" "$stage" dev)"
}
row() { state_json "$yaml" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | $1"; }
set_row() { state_apply_json "$yaml" "(.stages[] | select(.id == \"$stage\")) |= ($1)"; }

# running <role> <pid> <started-at> [quota-start-json] [registered-at]: record a live or dead
# role in the state and, as the spawn scripts do, in the agent registry.
running() {
  local role="$1" pid="$2" started="$3" quota="${4:-null}" registered="${5:-$3}" identity family field=started_at
  identity="$(row ".$role")"
  family=codex
  [[ "$identity" != Claude* ]] || family=claude
  if [[ "$role" == verifier ]]; then
    field=verifier_started_at
    printf '{"stage_id":"%s","status":"pass","deliverables":["result.txt"],"notes":"fixture"}\n' "$stage" \
      >"$repo/state/envelopes/$stage.json"
    set_row ".verifier_attempts = 1"
  fi
  set_row ".${role}_pid = $pid | .$field = \"$started\""
  : >"$repo/state/logs/$stage-$role.log"
  register "$role" "$pid" "$registered" "$family" "$identity" "$quota"
}
register() {
  jq -n --argjson pid "$2" --arg role "$1" --arg started "$3" --arg family "$4" --arg identity "$5" --argjson quota "$6" \
    --arg stage "$stage" --arg log "$repo/state/logs/$stage-$1.log" --arg wd "$work" '
    {pid:$pid,family:$family,role:$role,identity:$identity,stage_id:$stage,card_path:($stage + ".md"),log_path:$log,
     started_at:$started,budget_seconds:1800,working_dir:$wd,log_streams:true}
    + (if $quota == null then {} else {quota_start:$quota} end)' >"$repo/state/active-agents/$2.json"
}

# Re-dispatched roles are recorded. The worker stays alive; the verifier does
# what the case asked for.
spawn_worker_for_stage() {
  printf 'start\n' >>"$marks/worker-starts"
  set_row ".worker_pid = $(live_pid)"
}
verifier_mode=live
spawn_verifier_for_stage() {
  local n
  printf 'start\n' >>"$marks/verifier-starts"
  n="$(grep -c . "$marks/verifier-starts")"
  if [[ "$verifier_mode" == refused ]]; then
    printf 'You\047ve hit your session limit\n' >"$repo/state/logs/$stage-verifier.log"
    set_row ".verifier_pid = $(dead_pid "$n")"
  else
    : >"$repo/state/logs/$stage-verifier.log"
    set_row ".verifier_pid = $(live_pid)"
  fi
}
starts() { grep -c . "$marks/$1-starts" || true; }

fires=0
# Not `process_repo ... || die`: that would suspend errexit all the way down,
# and the tick runs with it live.
fire() {
  local rc
  fires=$((fires + 1))
  set +e
  ( set -e; process_repo "$repo" "" ) >>"$marks/fire.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "fire $fires exited $rc: $(tail -n 1 "$marks/fire.log")"
}
fire_with=fire
# try_fire: a fire that may stop early, as one that cannot write its ledger may.
try_fire() {
  fires=$((fires + 1))
  set +e
  ( set -e; process_repo "$repo" "" ) >>"$marks/fire.log" 2>&1
  set -e
}
unpause() { budget_write_atomic "$repo" 'del(.paused_until, .paused_reason)'; }

# charged <role> <tokens>: one aborted ledger row for the killed role, one charge.
charged() {
  local rows spent
  rows="$(jq -sc --arg role "$1" '[.[] | select(.fixture != true and .role == $role) | {total_tokens, result}]' "$repo/state/cost-log.jsonl")"
  spent="$(jq -r .tokens_spent "$budget")"
  [[ "$(jq length <<<"$rows")" == 1 ]] || die "$(jq length <<<"$rows") cost-log rows for the $1, not one (budget charged $spent)"
  [[ "$(jq '.[0].total_tokens' <<<"$rows")" == "$2" ]] || die "the cost-log row holds $(jq '.[0].total_tokens' <<<"$rows") tokens, not $2"
  [[ "$(jq -r '.[0].result' <<<"$rows")" == aborted ]] || die "the killed $1's row says $(jq -r '.[0].result' <<<"$rows"), not aborted"
  [[ "$spent" == "$2" ]] || die "the budget was charged $spent tokens, not $2"
}

# transcript <input> <cached> <output>: this dispatch's Codex usage.
transcript() {
  {
    jq -nc --arg cwd "$work" --arg ts "$(ago 0)" '{type:"session_meta",payload:{cwd:$cwd,timestamp:$ts}}'
    jq -nc --argjson i "$1" --argjson c "$2" --argjson o "$3" '{type:"event_msg",payload:{type:"token_count",info:{total_token_usage:
      {input_tokens:($i + $c),cached_input_tokens:$c,output_tokens:$o,total_tokens:($i + $c + $o)}}}}'
  } >"$scratch/transcripts/$name.jsonl"
}
# Six ordinary dispatches of 1.8M tokens, so 45.8M is about 25 times the median.
history() {
  local n
  for n in 1 2 3 4 5 6; do
    jq -nc --arg role "$1" --arg id "ordinary-$n" '{fixture:true,stage_id:$id,role:$role,total_tokens:1800000,usage_status:"recorded"}'
  done >"$repo/state/cost-log.jsonl"
}
outlier_tokens=45758708
# spend_kill <outlier|quota> <role> [row-filter]: one fire in which the
# heartbeat kills. The registry stamps a start of its own, after the row's.
spend_kill() {
  local pid quota=null reset
  pid="$(live_pid)"
  if [[ "$1" == outlier ]]; then
    history "$2"
    running "$2" "$pid" "$(ago 4)" null "$(ago 2)"
    transcript 1000000 44000000 758708
  else
    reset="$(( $(date +%s) + 259200 ))"
    quota="$(jq -nc --arg r "$(date -u -r "$reset" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$reset" +%Y-%m-%dT%H:%M:%SZ)" '{used:5,run_cap_percent:7,week_resets_at:$r}')"
    running "$2" "$pid" "$(ago 4)" "$quota" "$(ago 2)"
    transcript 1000 2000 300
    jq -nc --arg ts "$(ago 0)" --argjson r "$reset" '{timestamp:$ts,payload:{rate_limits:{secondary:{used_percent:13,window_minutes:10080,resets_at:$r}}}}' \
      >"$scratch/sessions/rollout-$name.jsonl"
  fi
  [[ -z "${3:-}" ]] || set_row "$3"
  "$fire_with"
  killed_pid="$pid"
  gone "$pid" || die "setup: the heartbeat did not kill the $2: $(grep heartbeat "$marks/fire.log" | tail -n 1)"
  grep -q 'heartbeat: KILLED: ' "$marks/fire.log" || die "setup: no heartbeat kill line"
  rm -f "$scratch/sessions/rollout-$name.jsonl"
}
# The reaper removes a preserved worktree in the fire that stalls the stage,
# and the automatic retry then declines for want of a worktree. A case that
# needs the retry to act keeps the worktree standing.
keep_worktree() { sweep_repo_retention() { return 0; }; }
repair_pass() {
  printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$AUTOMETTA_HOME/subscribers/$name.yaml"
  local rc
  set +e
  ( set -e; repair_mode ) >"$marks/repair.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "the repair pass exited $rc"
  rm -f "$AUTOMETTA_HOME/subscribers/$name.yaml"
}
# held <role> <tokens>: what a spend kill must leave, fire after fire, and
# through the unattended repair pass.
held() {
  fire; fire; fire
  [[ "$(starts worker)$(starts verifier)" == 00 ]] || die "a killed $1 was dispatched again ($(starts worker) worker and $(starts verifier) verifier starts)"
  [[ "$(row .status)" == stalled ]] || die "the stage is $(row .status), not stalled"
  repair_pass
  [[ "$(row .status)" == stalled ]] || die "the unattended repair pass requeued the killed stage: $(grep "$stage" "$marks/repair.log" | tail -n 1)"
  [[ "$(row .stall_marker)" == heartbeat_spend_kill ]] || die "the stall marker is $(row .stall_marker), not heartbeat_spend_kill"
  charged "$1" "$2"
  [[ "$(jq -r .consecutive_failures "$budget")" == 1 ]] || die "$(jq -r .consecutive_failures "$budget") failures counted for one kill"
  [[ "$(find "$AUTOMETTA_ESCALATIONS/pending" -name "*$name*$stage-stalled*" | grep -c .)" == 1 ]] || die "the kill did not raise one escalation"
}

case_outlier_worker_held() {
  new_repo outlier-worker "$codex" "$claude"
  printf 'half done\n' >"$work/result.txt"
  spend_kill outlier worker
  held worker "$outlier_tokens"
  [[ "$(git -C "$repo" show "$(row .wip_commit):result.txt")" == 'half done' ]] || die "the killed worker's output was not preserved"
}
case_quota_worker_held() {
  new_repo quota-worker "$codex" "$claude"
  keep_worktree
  spend_kill quota worker
  held worker 3300
}
case_outlier_verifier_held() {
  new_repo outlier-verifier "$claude" "$codex"
  printf 'candidate\n' >"$work/result.txt"
  spend_kill outlier verifier
  held verifier "$outlier_tokens"
}
case_quota_verifier_held() {
  new_repo quota-verifier "$claude" "$codex"
  spend_kill quota verifier
  held verifier 3300
}
# The hold belongs to the killed run. Once a person requeues the stage, the
# next worker's ordinary death gets its one automatic retry.
case_requeue_clears_hold() {
  new_repo requeued "$codex" "$claude"
  keep_worktree
  spend_kill outlier worker
  fire
  sleep 1
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" "$stage" >"$marks/requeue.log" 2>&1 || die "setup: requeue-stage.sh exited $?"
  rm -f "$scratch/transcripts/$name.jsonl"
  fire
  [[ "$(starts worker)" == 1 ]] || die "$(starts worker) workers started after the operator's requeue, not one"
  kill "$(row .worker_pid)"
  gone "$(row .worker_pid)" || die "setup: the second worker would not die"
  fire
  [[ "$(row .stall_marker)" != heartbeat_spend_kill ]] || die "an old kill was blamed for the next worker's death"
  fire
  [[ "$(starts worker)" == 2 ]] || die "the next worker's ordinary death was not retried ($(starts worker) starts, status $(row .status))"
}
# The operating system reuses process ids. A record of an earlier kill does not
# hold a later run that was given the same one, in either role.
requeue_killed() {
  fire
  sleep 1
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" "$stage" >"$marks/requeue.log" 2>&1 || die "setup: requeue-stage.sh exited $?"
  rm -f "$scratch/transcripts/$name.jsonl"
  fire
  [[ "$(starts worker)" == 1 ]] || die "$(starts worker) workers started after the operator's requeue, not one"
}
# dies_as <role> <pid>: the running role dies, and its row holds that pid.
dies_as() {
  local live
  live="$(row ".$1_pid")"
  kill "$live"
  gone "$live" || die "setup: the second $1 would not die"
  set_row ".$1_pid = $2"
}
case_reused_pid_is_not_held() {
  local killed first
  for first in worker verifier; do
    if [[ "$first" == worker ]]; then new_repo "reused-after-$first" "$codex" "$claude"; else new_repo "reused-after-$first" "$claude" "$codex"; fi
    keep_worktree
    spend_kill outlier "$first"
    killed="$killed_pid"
    requeue_killed
    printf '{"stage_id":"%s","status":"pass","deliverables":["result.txt"],"notes":"fixture"}\n' "$stage" >"$repo/state/envelopes/$stage.json"
    kill "$(row .worker_pid)"
    gone "$(row .worker_pid)" || die "setup: the second worker would not die"
    fire
    [[ "$(starts verifier)" == 1 ]] || die "setup: the later verifier was not dispatched"
    dies_as verifier "$killed"
    fire
    [[ "$(row .stall_marker)" != heartbeat_spend_kill ]] || die "a killed $first's record held a later verifier with the same pid"
    [[ "$(starts verifier)" == 2 && "$(row .status)" == in_progress ]] || die "a later verifier with a killed $first's pid was not dispatched again ($(starts verifier) starts, status $(row .status))"
  done
  new_repo reused-by-worker "$codex" "$claude"
  keep_worktree
  spend_kill outlier worker
  killed="$killed_pid"
  requeue_killed
  dies_as worker "$killed"
  fire
  [[ "$(row .stall_marker)" != heartbeat_spend_kill ]] || die "a killed worker's record held a later worker with the same pid"
  fire
  [[ "$(starts worker)" == 2 ]] || die "a later worker with a killed worker's pid was not retried ($(starts worker) starts, status $(row .status))"
}
# A role that finished before the kill landed keeps its result.
finished_row() {
  local results
  results="$(jq -sr --arg role "$1" '[.[] | select(.fixture != true and .role == $role) | .result] | join(",")' "$repo/state/cost-log.jsonl")"
  [[ "$results" == "$2" ]] || die "the row of a $1 that finished before the kill says '$results', not $2"
}
case_finished_role_is_honoured() {
  new_repo finished-worker "$codex" "$claude"
  printf 'finished\n' >"$work/result.txt"
  printf '{"stage_id":"%s","status":"pass","deliverables":["result.txt"],"notes":"fixture"}\n' "$stage" >"$repo/state/envelopes/$stage.json"
  spend_kill outlier worker
  fire
  [[ "$(row .status)" == in_progress && "$(starts verifier)" == 1 ]] || die "a worker that had written its envelope is $(row .status) with $(starts verifier) verifier starts"
  finished_row worker pass
  new_repo finished-verifier "$claude" "$codex"
  printf '{"stage_id":"%s","overall":"FAIL","criteria":[{"id":1,"verdict":"FAIL","failure_class":"environment","evidence":"fixture"}]}\n' "$stage" \
    >"$repo/state/verifiers/$stage.json"
  set_row '.verifier_artefact = "state/verifiers/01-work.json"'
  spend_kill outlier verifier
  fire
  [[ "$(row .status)" == verifier_failed && "$(starts verifier)" == 0 ]] || die "a verifier that had written its verdict left the stage $(row .status) with $(starts verifier) verifier starts"
  finished_row verifier fail
}
case_ordinary_death_retries() {
  new_repo ordinary-reaped "$codex" "$claude"
  running worker "$(dead_pid 500)" "$(ago 5)"
  fire
  repair_pass
  [[ "$(row .status)" == pending || "$(row .status)" == in_progress ]] || die "the repair pass left an ordinary dead worker $(row .status)"
  new_repo ordinary-worker "$codex" "$claude"
  keep_worktree
  running worker "$(dead_pid 501)" "$(ago 5)"
  fire; fire; fire
  [[ "$(starts worker)" == 1 ]] || die "an ordinary dead worker was started $(starts worker) times, not once"
  new_repo ordinary-verifier "$claude" "$codex"
  running verifier "$(dead_pid 502)" "$(ago 5)"
  fire
  [[ "$(starts verifier)" == 1 && "$(row .verifier_attempts)" == 2 ]] || die "an ordinary dead verifier: $(starts verifier) starts, $(row .verifier_attempts) attempts"
}

# refused_verifier <started seconds ago> <log last written seconds ago>
refused_verifier() {
  running verifier "$(dead_pid 600)" "$(ago "$1")"
  printf 'You\047ve hit your session limit\n' >"$repo/state/logs/$stage-verifier.log"
  age_file "$repo/state/logs/$stage-verifier.log" "$2"
}
case_refusals_cost_no_attempt() {
  local n before
  new_repo refused-verifier "$codex" "$claude"
  refused_verifier 5 2
  verifier_mode=refused
  for n in 1 2 3 4 5; do
    fire
    [[ "$(row .status)" == in_progress ]] || die "the stage is $(row .status) after refusal $n though no verifier ran: $(grep "$stage" "$marks/fire.log" | tail -n 1)"
    before="$(row .verifier_attempts)"
    jq -e '.paused_until > now and .consecutive_failures == 0' "$budget" >/dev/null || die "refusal $n did not pause the repo without a failure"
    unpause
    fire
    [[ "$(row .status)" == in_progress ]] || die "the stage is $(row .status) after $n refusals though no verifier ran: $(grep "$stage" "$marks/fire.log" | tail -n 1)"
    [[ "$(row .verifier_attempts)" == "$((before + 1))" ]] || die "the dispatch after refusal $n was not counted"
  done
  [[ "$(row .verifier_attempts)" == 1 ]] || die "five refusals and one waiting verifier left verifier_attempts at $(row .verifier_attempts), not 1"
  [[ "$(jq -s '[.[] | select(.role == "verifier" and .result == "refused")] | length' "$repo/state/cost-log.jsonl")" == 5 ]] || die "five refusals did not leave five refused rows"
}
case_refusal_returns_one_attempt() {
  new_repo refused-second "$codex" "$claude"
  refused_verifier 5 2
  set_row '.verifier_attempts = 2'
  fire
  [[ "$(row .verifier_attempts)" == 1 ]] || die "a refusal on the second attempt left $(row .verifier_attempts), not the one real attempt"
}
# The pattern also matches a verifier's own output, so a run that had time to
# work keeps its attempt and the cap still bounds it.
case_late_match_keeps_attempt() {
  new_repo late-match "$codex" "$claude"
  refused_verifier 900 700
  fire
  [[ "$(row .verifier_attempts)" == 1 ]] || die "a limit match 200s into the run left $(row .verifier_attempts) attempts, not 1"
  new_repo bound-inside "$codex" "$claude"
  refused_verifier 300 265
  fire
  [[ "$(row .verifier_attempts)" == 0 ]] || die "a limit match about 35s into the run kept its attempt"
  new_repo unknown-age "$codex" "$claude"
  refused_verifier 5 2
  set_row '.verifier_started_at = "not a time"'
  fire
  [[ "$(row .verifier_attempts)" == 1 ]] || die "a refusal of unknown age left $(row .verifier_attempts) attempts, not 1"
}

# tick_kill <role> <silence|clock|api> [identity-filter]
tick_kill() {
  local role="$1" how="$2" pid started limit=0 dir n
  pid="$(live_pid)"
  started="$(ago 600)"
  [[ "$how" != clock ]] || started="$(ago 7200)"
  running "$role" "$pid" "$started"
  printf 'Total tokens: 410797\n' >"$repo/state/logs/$stage-$role.log"
  if [[ "$how" == silence ]]; then
    limit=120
    age_file "$repo/state/logs/$stage-$role.log" 300
  elif [[ "$how" == api ]]; then
    dir="$AUTOMETTA_CLAUDE_PROJECTS_DIR/${work//\//-}"
    mkdir -p "$dir"
    for n in 1 2 3 4 5 6; do jq -nc --arg ts "$(ago 30)" '{type:"system",subtype:"api_error",timestamp:$ts}'; done >"$dir/session.jsonl"
  fi
  [[ -z "${3:-}" ]] || set_row "$3"
  export AUTOMETTA_SILENCE_KILL_SECONDS="$limit"
  fire
  gone "$pid" || die "setup: the tick did not kill the $role ($how)"
  [[ "$(row .status)" == stalled ]] || die "the killed $role left the stage $(row .status), not stalled"
}
# The charge is there when the stage stalls, and neither the retry, which
# deletes the log, nor a later fire repeats or loses it.
killed_role_is_charged() {
  tick_kill "$1" "$2"
  charged "$1" 410797
  [[ "$(jq -r .consecutive_failures "$budget")" == 1 ]] || die "$(jq -r .consecutive_failures "$budget") failures counted for one kill"
  fire; fire
  charged "$1" 410797
}
case_silent_worker_charged() { new_repo silent-worker "$codex" "$claude"; keep_worktree; killed_role_is_charged worker silence; [[ "$(starts worker)" == 1 ]] || die "the silent worker's automatic retry changed: $(starts worker) starts"; }
case_overrun_worker_charged() { new_repo overrun-worker "$codex" "$claude"; killed_role_is_charged worker clock; }
case_api_error_worker_charged() { new_repo api-worker "$claude" "$codex"; killed_role_is_charged worker api; }
case_silent_verifier_charged() { new_repo silent-verifier "$codex" "$claude"; killed_role_is_charged verifier silence; }
case_overrun_verifier_charged() { new_repo overrun-verifier "$codex" "$claude"; killed_role_is_charged verifier clock; }
# account_lines <role> [text]: the lines that say a role could not be charged.
account_lines() { grep -F "cannot account interrupted $stage/$1: ${2:-}" "$marks/fire.log" | grep -c . || true; }
# Accounting never stops a kill: a row that cannot be charged still stalls.
# The API-error kill applies only to a worker whose family is known, so that
# row loses its start time instead of its identity.
case_unaccountable_kill_still_stalls() {
  local role how filter
  while IFS=' ' read -r role how filter <&3; do
    if [[ "$how" == api ]]; then new_repo "bare-$role-$how" "$claude" "$codex"; else new_repo "bare-$role-$how" "$codex" "$claude"; fi
    tick_kill "$role" "$how" "del(.$filter)"
  done 3<<<'worker clock worker
worker silence worker
worker api started_at
verifier clock verifier
verifier silence verifier'
}
# A spend kill with no identity is held too. The verifier is the hard one: an
# ordinary dead verifier that cannot be charged ends the fire before it stalls.
case_unaccountable_spend_kill_is_held() {
  local role
  for role in worker verifier; do
    if [[ "$role" == worker ]]; then new_repo "bare-spend-$role" "$codex" "$claude"; else new_repo "bare-spend-$role" "$claude" "$codex"; fi
    spend_kill outlier "$role" "del(.$role)"
    fire; fire
    [[ "$(starts worker)$(starts verifier)" == 00 ]] || die "a killed $role with no recorded identity was dispatched again"
    [[ "$(row .status) $(row .stall_marker)" == 'stalled heartbeat_spend_kill' ]] || die "a killed $role with no recorded identity is $(row .status) ($(row .stall_marker)), not stalled heartbeat_spend_kill"
  done
}
# A ledger that is a directory can be neither read nor written.
break_ledger() { mv "$repo/state/cost-log.jsonl" "$marks/ledger"; mkdir "$repo/state/cost-log.jsonl"; }
mend_ledger() { rmdir "$repo/state/cost-log.jsonl"; mv "$marks/ledger" "$repo/state/cost-log.jsonl"; }
write_fault='ledger or budget write failed'
case_failed_charge_still_stalls() {
  local role how
  while IFS=' ' read -r role how <&3; do
    if [[ "$how" == api ]]; then new_repo "unwritable-$role-$how" "$claude" "$codex"; else new_repo "unwritable-$role-$how" "$codex" "$claude"; fi
    break_ledger
    tick_kill "$role" "$how"
    [[ "$(account_lines "$role" "$write_fault")" == 1 ]] || die "$(account_lines "$role" "$write_fault") lines say that the $role killed for $how could not be charged, not one"
    [[ "$(jq -r .consecutive_failures "$budget")" == 1 ]] || die "the uncharged $role kill counted $(jq -r .consecutive_failures "$budget") failures"
  done 3<<<'worker clock
worker silence
worker api
verifier clock
verifier silence'
  new_repo unwritable-budget "$codex" "$claude"
  budget_record_dispatch_charge() { return 1; }
  tick_kill worker clock
  [[ "$(account_lines worker "$write_fault")" == 1 ]] || die "a failed budget write left $(account_lines worker "$write_fault") lines, not one"
}
# After a spend kill the charge stays owed: nothing is dispatched while the
# ledger cannot be written, and the kill is charged once when it can.
case_spend_kill_charge_stays_owed() {
  local role
  for role in worker verifier; do
    if [[ "$role" == worker ]]; then new_repo "owed-$role" "$codex" "$claude"; else new_repo "owed-$role" "$claude" "$codex"; fi
    break_ledger
    fire_with=try_fire
    spend_kill quota "$role"
    fire_with=fire
    try_fire; try_fire
    [[ "$(starts worker)$(starts verifier)" == 00 ]] || die "a killed $role was dispatched again while its charge could not be written"
    mend_ledger
    held "$role" 3300
  done
}
# A loop verifier the tick kills was charged before this card, and once.
case_loop_verifier_charged_once() {
  local pid
  new_repo loop-verifier "$codex" "$claude"
  pid="$(live_pid)"
  running verifier "$pid" "$(ago 600)"
  printf 'Total tokens: 410797\n' >"$repo/state/logs/$stage-verifier.log"
  age_file "$repo/state/logs/$stage-verifier.log" 300
  set_row '.fixer_round = 1 | .fix_loop = {state:"open",cost_offset:0,spend_tokens:0,allowance_tokens:900000000,rounds_limit:3,failure_streaks:{}}'
  export AUTOMETTA_SILENCE_KILL_SECONDS=120
  fire
  gone "$pid" || die "setup: the tick did not kill the loop verifier"
  charged verifier 410797
  fire
  charged verifier 410797
}
# The value has to stand with the kills: the section already gives `aborted`
# for a dead verifier, and that sentence proves nothing about these.
case_cost_log_doc() {
  local section word
  section="$(sed -n '/^### Interrupted dispatch accounting/,/^##* [^I]/p' "$root/docs/cost-log.md" | tr '\n' ' ' | awk '{ gsub(/[.] +/, ".\n"); print }')"
  for word in 'wall-clock' 'silen' 'API'; do
    grep -i -- "$word" <<<"$section" | grep -Fq 'result: "aborted"' || die "no sentence in the interrupted dispatch section gives result: \"aborted\" for the $word kill"
  done
}

risks=(outlier-worker-held quota-worker-held outlier-verifier-held quota-verifier-held
  refusals-cost-no-attempt refusal-returns-one-attempt late-match-keeps-attempt
  silent-worker-charged overrun-worker-charged api-error-worker-charged silent-verifier-charged overrun-verifier-charged
  unaccountable-spend-kill-is-held failed-charge-still-stalls spend-kill-charge-stays-owed
  requeue-clears-hold reused-pid-is-not-held cost-log-doc)
controls=(finished-role-is-honoured ordinary-death-retries loop-verifier-charged-once
  unaccountable-kill-still-stalls)
all_cases=("${risks[@]}" "${controls[@]}")
selected=()
for case_name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$case_name" == "$only" ]]; then selected+=("$case_name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for case_name in "${selected[@]}"; do
  set +e
  ( set -e; "case_${case_name//-/_}" ) >"$scratch/$case_name.out" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 360-killed-and-refused-roles-are-accounted (%s of %s cases)\n' "${#selected[@]}" "${#all_cases[@]}"
