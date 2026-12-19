#!/usr/bin/env bash
# Frozen contract for stage card 340. A pipeline tail whose order link is gone
# and whose verifier is live may head the next pair, so three or more
# independent claims-only cards overlap as a rolling chain. Never more than
# one worker and one verifier alive, never more than two stages in progress,
# head first at every landing, and no new dispatch while a pipeline tail is
# still in progress.
#
# Every case builds its own throwaway subscriber: real git repositories and
# run worktrees, real queue insertion (add-stage.sh) and the tick's own fire
# function (_process_repo_locked). Only the providers, the spend-cap, quota
# and network gates and the state-branch snapshot are stood in for; the
# twice-p95 headroom rule is real and reads the fixture's own budget and
# cost log. The quota and network stand-ins admit unless a case holds them.
#
# Usage: rolling-pipeline-chain-contract-smoke.sh [case]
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
fail() { printf 'FAIL: 340-rolling-pipeline-chain: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/340-rolling-pipeline-chain.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0
mkdir -p "$AUTOMETTA_HOME" "$HOME"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

die() { printf '%s\n' "$1" >&2; exit 1; }

# Stand-ins for what a fixture cannot reach. The quota and network gates
# admit unless the case has left a hold mark for the stage being started.
quota_gate_role_dispatch() {
  QUOTA_GATE_RESOLVED_WINDOW=normal
  [[ ! -e "$scratch/marks/$name/hold-quota-$3" ]]
}
network_preflight_ok() {
  NETWORK_PREFLIGHT_REASON=""
  if [[ -e "$scratch/marks/$name/hold-network" ]]; then
    NETWORK_PREFLIGHT_REASON="fixture resolver down"
    return 1
  fi
}
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }

edit_line() {
  awk -v n="$2" -v t="$3" 'NR == n { $0 = t } { print }' "$1" >"$1.next"
  mv "$1.next" "$1"
}

apply_plan() {
  local plan="$scratch/plans/$1/$2" file line text
  [[ -f "$plan" ]] || return 0
  while IFS=$'\t' read -r file line text; do
    edit_line "$3/$file" "$line" "$text"
  done <"$plan"
}

# Live roles and stages in progress, read from the recorded pids.
census() {
  local yaml="$1" extra_worker="${2:-0}" row pid workers=0 verifiers=0 active
  active="$(state_json "$yaml" | jq '[.stages[] | select(.status == "in_progress")] | length')"
  while IFS=$'\t' read -r row pid; do
    [[ -n "$pid" ]] || continue
    if kill -0 "$pid" 2>/dev/null; then
      if [[ "$row" == worker ]]; then workers=$((workers + 1)); else verifiers=$((verifiers + 1)); fi
    fi
  done < <(state_json "$yaml" | jq -r '.stages[]
    | (["worker", (.worker_pid // "" | tostring)], ["verifier", (.verifier_pid // "" | tostring)]) | @tsv')
  printf '%s\t%s\t%s\n' "$active" "$((workers + extra_worker))" "$verifiers"
}

# A fake worker records the census at its start, makes its planned edits in
# the real run worktree, writes a valid envelope and stays alive until the
# case finishes it.
spawn_worker_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  printf '%s\n' "$id" >>"$scratch/marks/$fixture/worker-starts"
  census "$repo_root/state/state.yaml" 1 >>"$scratch/marks/$fixture/census"
  apply_plan "$fixture" "$id" "$work_dir"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["fixture"],notes:"fixture worker"}' \
    >"$repo_root/state/envelopes/$id.json"
  sleep 7195 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).worker_pid = $pid' --arg id "$id" --argjson pid "$pid"
}

# A fake verifier records the census, the files of the tree it was given and
# what the state said about every stage when it started, then waits.
spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid file
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  printf '%s\n' "$id" >>"$scratch/marks/$fixture/verifier-starts"
  census "$repo_root/state/state.yaml" >>"$scratch/marks/$fixture/census"
  mkdir -p "$scratch/marks/$fixture/$id-verified"
  for file in a b c d; do cp "$work_dir/$file.txt" "$scratch/marks/$fixture/$id-verified/$file.txt"; done
  state_json "$repo_root/state/state.yaml" >"$scratch/marks/$fixture/$id-verified/state.json"
  sleep 7195 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).verifier_pid = $pid
     | (.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' \
    --arg id "$id" --argjson pid "$pid"
}

new_repo() {
  local file n
  name="$1"
  repo="$scratch/$name"
  state="$repo/state/state.yaml"
  marks="$scratch/marks/$name"
  mkdir -p "$repo/stage-cards" "$marks" "$scratch/plans/$name"
  : >"$marks/worker-starts"
  : >"$marks/verifier-starts"
  : >"$marks/census"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  for file in a b c d other; do
    : >"$repo/$file.txt"
    for n in 1 2 3 4 5 6 7 8 9; do printf '%s %s\n' "$file" "$n" >>"$repo/$file.txt"; done
  done
}

seed() {
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$state"
  # Three dispatches of 100 tokens: the repo p95 is 100, so a tail needs 200
  # tokens of headroom under the fixture's own cap.
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
}

card() {
  local id="$1" family="$2" other=Claude line
  shift 2
  [[ "$family" == Claude ]] && other=Codex
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>'
    printf -- '- **Worker:** %s Fixture <%s-fixture@local>\n' "$family" "$(printf '%s' "$family" | tr '[:upper:]' '[:lower:]')"
    printf -- '- **Verifier:** %s Fixture <%s-fixture@local>\n' "$other" "$(printf '%s' "$other" | tr '[:upper:]' '[:lower:]')"
    for line in "$@"; do printf '%s\n' "$line"; done
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
}

plan() {
  local stage="$1"
  shift
  : >"$scratch/plans/$name/$stage"
  while (( $# >= 3 )); do
    printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$scratch/plans/$name/$stage"
    shift 3
  done
}

queue() {
  local id
  for id in "$@"; do
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >>"$scratch/$name.admit.log" 2>&1 \
      || die "setup: ${id} was refused at admission"
  done
}

st() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }
peak() { census "$state" >>"$marks/census"; }
tick() {
  _process_repo_locked "$repo" "" >>"$scratch/$name.tick.log" 2>&1 || true
  peak
}
tick_until() {
  local i
  for i in 1 2 3 4; do
    tick
    state_json "$state" | jq -e "$2" >/dev/null 2>&1 && return 0
  done
  die "setup: $1"
}
status_is() { printf '[.stages[] | select(.id == "%s")][0].status == "%s"' "$1" "$2"; }
has_verifier() { printf '([.stages[] | select(.id == "%s")][0].verifier_pid // null) != null' "$1"; }
started() { grep -Fxq -- "$1" "$marks/worker-starts"; }
starts_of() { grep -Fxc -- "$1" "$marks/$2-starts" || true; }
logged() { grep -Eq -- "$1" "$scratch/$name.tick.log"; }
# Lines naming a held card and the pipeline tail in progress it waits for.
held_lines() {
  grep -E -- "pipeline tail $2([^0-9a-z-]|\$)" "$scratch/$name.tick.log" | grep -Ec -- "(^|[^0-9a-z-])$1([^0-9a-z-]|\$)" || true
}

stop_pid() {
  local i
  [[ -n "$1" ]] || return 0
  kill "$1" 2>/dev/null || true
  wait "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  die "setup: process $1 did not exit"
}
finish_worker() {
  local pid
  pid="$(st "$1" .worker_pid)"
  [[ -n "$pid" ]] || die "setup: $1 has no live worker"
  stop_pid "$pid"
}
verdict() {
  local pid
  pid="$(st "$1" .verifier_pid)"
  [[ -n "$pid" ]] || die "setup: $1 has no live verifier"
  jq -n --arg o "$2" --arg h "fixture $1" '{overall:$o,headline:$h,criteria:[]}' >"$repo/state/verifiers/$1.json"
  stop_pid "$pid"
}
move_dev() {
  edit_line "$repo/$1" "$2" "$3"
  git -C "$repo" commit -qam "dev moves: $1"
}
land_parent() {
  local tip
  tip="$(git -C "$repo" rev-parse dev)"
  record_stage_integration "$state" "$1" "$(integration_record merged dev "autometta/$1" "$tip" "")"
  state_apply_json "$state" \
    '(.stages[] | select(.id == $id)) |= (.status = "completed" | .commit = $tip | .completed_at = "2026-01-01T00:00:00Z")' \
    --arg id "$1" --arg tip "$tip"
}

# The first-parent position on dev at which a commit became reachable.
landing_index() {
  local c i=0
  while IFS= read -r c; do
    if git -C "$repo" merge-base --is-ancestor "$1" "$c" 2>/dev/null; then
      printf '%s\n' "$i"
      return 0
    fi
    i=$((i + 1))
  done < <(git -C "$repo" rev-list --first-parent --reverse dev)
  return 1
}
landed_at() {
  local c
  c="$(git -C "$repo" log -1 --format=%H --grep="^$1:" dev)"
  [[ -n "$c" ]] || return 1
  landing_index "$c"
}

# Peak rule over every recorded census row: at most two stages in progress,
# one live worker and one live verifier. A chain must also have reached two
# stages in progress at least once, so the rule is never met vacuously.
assert_peak() {
  local active workers verifiers overlapped=false
  [[ -s "$marks/census" ]] || die "no census was recorded"
  while IFS=$'\t' read -r active workers verifiers; do
    (( active <= 2 )) || die "a fire had ${active} stages in progress"
    (( workers <= 1 )) || die "a fire had ${workers} live workers"
    (( verifiers <= 1 )) || die "a fire had ${verifiers} live verifiers"
    (( active == 2 )) && overlapped=true
  done <"$marks/census"
  [[ "$overlapped" == true || "${1:-}" == quiet ]] || die "no fire ever overlapped two stages"
}

no_start() {
  ! started "$1" || die "$2: the ${1} worker was started"
  [[ "$(st "$1" .status)" == pending ]] || die "$2: ${1} left pending ($(st "$1" .status))"
  [[ ! -d "$(worktree_path_for_stage "$repo" "$1")" ]] || die "$2: a ${1} run worktree was cut"
  if git -C "$repo" rev-parse -q --verify "refs/heads/autometta/$1" >/dev/null; then
    die "$2: a ${1} run branch was left standing"
  fi
}

# Three or four independent claims-only cards with disjoint claims and
# alternating worker families: 01-a (Codex), 02-b (Claude), 03-c (Codex),
# 04-d (Claude). Each edits line 1 of its own file.
chain_repo() {
  new_repo "$1"
  card 01-a Codex '- **Path claims:** a.txt'
  card 02-b Claude '- **Path claims:** b.txt'
  card 03-c Codex "- **Path claims:** ${3:-c.txt}"
  card 04-d Claude '- **Path claims:** d.txt'
  seed
  if [[ "${2:-3}" == 4 ]]; then queue 01-a 02-b 03-c 04-d; else queue 01-a 02-b 03-c; fi
  plan 01-a a.txt 1 'a change'
  plan 02-b b.txt 1 'b change'
  plan 03-c c.txt 1 'c change'
  plan 04-d d.txt 1 'd change'
}

a_verifying() {
  tick_until "01-a was not dispatched" "$(status_is 01-a in_progress)"
  finish_worker 01-a
  tick_until "the 01-a verifier was not dispatched" "$(has_verifier 01-a)"
}
pair_ab() {
  tick
  started 02-b && [[ "$(top .pipeline_pair.tail)" == 02-b ]] || die "setup: the 01-a + 02-b pair did not form"
}
# 01-a lands; 02-b is rebased onto it, loses its order link and is verified.
b_verifying_after_a_landed() {
  finish_worker 02-b
  verdict 01-a PASS
  tick_until "the 01-a verdict was not consumed" "$(status_is 01-a completed)"
  [[ "$(st 01-a .integration.state)" == merged ]] || die "setup: 01-a did not land ($(st 01-a .integration.state))"
  tick_until "the 02-b verifier was not dispatched" "$(has_verifier 02-b)"
  [[ -z "$(st 02-b .lands_after)" ]] || die "setup: 02-b still carries its order link to $(st 02-b .lands_after)"
  grep -Fxq 'a change' "$marks/02-b-verified/a.txt" || die "setup: 02-b was verified without 01-a's landed change"
}
assert_chained() {
  local head="$1" tail="$2" what="$3"
  started "$tail" || die "$what: no ${tail} worker started while ${head}'s verifier ran"
  [[ "$(st "$tail" .status)" == in_progress ]] || die "$what: ${tail} is $(st "$tail" .status), not in_progress"
  [[ "$(top .pipeline_pair.head)" == "$head" && "$(top .pipeline_pair.tail)" == "$tail" ]] \
    || die "$what: the pair is $(top .pipeline_pair.head) + $(top .pipeline_pair.tail), not ${head} + ${tail}"
  [[ "$(st "$tail" .lands_after)" == "$head" ]] || die "$what: ${tail}'s order link names '$(st "$tail" .lands_after)', not ${head}"
  [[ "$(top .current_stage)" == "$head" ]] || die "$what: current_stage moved to '$(top .current_stage)' off ${head}"
  kill -0 "$(st "$head" .verifier_pid)" 2>/dev/null || die "$what: ${head}'s verifier is not alive"
  [[ "$(starts_of "$tail" worker)" == 1 ]] || die "$what: ${tail} was started $(starts_of "$tail" worker) times"
}

# ---- Criterion 1: a rebased tail heads the next pair ------------------------
case_chain_after_rebase() {
  chain_repo c1-rebased
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  tick
  assert_chained 02-b 03-c "criterion 1"
}

# ---- Criterion 1: a tail released by its head's failure heads the next pair --
case_chain_after_release() {
  chain_repo c1-released
  a_verifying
  pair_ab
  finish_worker 02-b
  verdict 01-a FAIL
  tick_until "the 01-a FAIL was not consumed" "$(status_is 01-a verifier_failed)"
  [[ -z "$(st 02-b .lands_after)" ]] || die "setup: 02-b was not released by 01-a's failure"
  tick_until "the 02-b verifier was not dispatched" "$(has_verifier 02-b)"
  tick
  assert_chained 02-b 03-c "criterion 1 (released)"
}

# ---- Criterion 2: a standing order link holds the next card -----------------
case_link_standing() {
  chain_repo c2-link
  a_verifying
  pair_ab
  finish_worker 02-b
  move_dev a.txt 1 'dev rewrote a'
  verdict 01-a PASS
  tick_until "the 01-a verdict was not consumed" "$(status_is 01-a completed)"
  [[ "$(st 01-a .integration.state)" == awaiting ]] || die "setup: 01-a did not end awaiting integration"
  tick_until "the 02-b verifier was not dispatched" "$(has_verifier 02-b)"
  [[ "$(st 02-b .lands_after)" == 01-a ]] || die "setup: 02-b lost its order link to an unlanded head"
  tick
  tick
  no_start 03-c "criterion 2"
  logged 'pipeline pair 02-b \+ 03-c refused: .*01-a' \
    || die "criterion 2: no tick log line refuses 02-b + 03-c naming 01-a"
}

# ---- Criteria 3 and 4: four cards roll, land in order and verify rebased ---
case_rolling_four() {
  local x y
  chain_repo c34-four 4
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  tick
  assert_chained 02-b 03-c "criterion 3"
  finish_worker 03-c
  verdict 02-b PASS
  tick_until "the 02-b verdict was not consumed" "$(status_is 02-b completed)"
  [[ "$(st 02-b .integration.state)" == merged ]] || die "criterion 4: 02-b did not land ($(st 02-b .integration.state))"
  tick_until "the 03-c verifier was not dispatched" "$(has_verifier 03-c)"
  jq -e '[.stages[] | select(.id == "02-b")][0] | .status == "completed" and .integration.state == "merged"' \
    "$marks/03-c-verified/state.json" >/dev/null || die "criterion 4: 03-c's verifier started before 02-b had landed"
  grep -Fxq 'b change' "$marks/03-c-verified/b.txt" || die "criterion 4: 03-c was verified on a tree without 02-b's landed change"
  tick
  assert_chained 03-c 04-d "criterion 3 (second link)"
  finish_worker 04-d
  verdict 03-c PASS
  tick_until "the 03-c verdict was not consumed" "$(status_is 03-c completed)"
  [[ "$(st 03-c .integration.state)" == merged ]] || die "criterion 4: 03-c did not land ($(st 03-c .integration.state))"
  tick_until "the 04-d verifier was not dispatched" "$(has_verifier 04-d)"
  jq -e '[.stages[] | select(.id == "03-c")][0] | .status == "completed" and .integration.state == "merged"' \
    "$marks/04-d-verified/state.json" >/dev/null || die "criterion 4: 04-d's verifier started before 03-c had landed"
  grep -Fxq 'c change' "$marks/04-d-verified/c.txt" || die "criterion 4: 04-d was verified on a tree without 03-c's landed change"
  verdict 04-d PASS
  tick_until "the 04-d verdict was not consumed" "$(status_is 04-d completed)"
  [[ "$(st 04-d .integration.state)" == merged ]] || die "criterion 4: 04-d did not land ($(st 04-d .integration.state))"
  for x in 01-a 02-b 03-c 04-d; do
    [[ "$(starts_of "$x" verifier)" == 1 ]] || die "criterion 4: ${x} had $(starts_of "$x" verifier) verifier starts"
  done
  x="$(landed_at 01-a)" || die "criterion 4: 01-a is not on dev"
  for y in 02-b 03-c 04-d; do
    local next
    next="$(landed_at "$y")" || die "criterion 4: ${y} is not on dev"
    (( x < next )) || die "criterion 4: ${y} reached dev no later than its predecessor"
    x="$next"
  done
  assert_peak
}

# ---- Criterion 4: the next card may change a file the landed grandparent changed
case_grandparent_file() {
  chain_repo c4-grandparent 3 'c.txt, a.txt'
  plan 03-c c.txt 1 'c change' a.txt 5 'c also edits a'
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  tick
  assert_chained 02-b 03-c "criterion 4 (grandparent file)"
  finish_worker 03-c
  verdict 02-b PASS
  tick_until "the 02-b verdict was not consumed" "$(status_is 02-b completed)"
  [[ "$(st 02-b .integration.state)" == merged ]] || die "setup: 02-b did not land"
  tick
  tick
  [[ "$(st 03-c .status)" == in_progress ]] \
    || die "criterion 4: 03-c, which changed a file only 01-a had changed, was escalated ($(st 03-c .status) $(st 03-c .stall_marker))"
  [[ -n "$(st 03-c .verifier_pid)" ]] || die "criterion 4: 03-c was not verified after 02-b landed"
  grep -Fxq 'c also edits a' "$marks/03-c-verified/a.txt" && grep -Fxq 'a change' "$marks/03-c-verified/a.txt" \
    || die "criterion 4: 03-c's verified tree lacks its own or 01-a's change to a.txt"
  verdict 03-c PASS
  tick_until "the 03-c verdict was not consumed" "$(status_is 03-c completed)"
  [[ "$(st 03-c .integration.state)" == merged ]] || die "criterion 4: 03-c did not land after 02-b ($(st 03-c .integration.state))"
}

# ---- Criterion 5: no new dispatch while a pipeline tail is in progress -----
# The head's verdict is consumed by the same calls the current-stage path
# makes, then the landing path's pending dispatch runs, with the tail's
# worker still alive.
case_guard_consumed_head() {
  chain_repo c5-consumed
  a_verifying
  pair_ab
  jq -n '{overall:"PASS",headline:"fixture 01-a",criteria:[]}' >"$repo/state/verifiers/01-a.json"
  stop_pid "$(st 01-a .verifier_pid)"
  consume_verifier_artefact "$repo" "$state" 01-a state/verifiers/01-a.json "" >>"$scratch/$name.tick.log" 2>&1 \
    || die "setup: the 01-a verdict could not be consumed"
  [[ "$(st 01-a .status)" == completed ]] || die "setup: 01-a did not complete"
  kill -0 "$(st 02-b .worker_pid)" 2>/dev/null || die "setup: the 02-b worker is not alive"
  [[ "$(top .current_stage)" == 02-b ]] || die "setup: consuming the head did not hand current_stage to its tail"
  dispatch_pending_stage_if_available "$repo" "$state" "" >>"$scratch/$name.tick.log" 2>&1 || true
  no_start 03-c "criterion 5"
  [[ "$(top .current_stage)" == 02-b ]] || die "criterion 5: current_stage moved to '$(top .current_stage)' off the tail 02-b"
  [[ "$(held_lines 03-c 02-b)" == 1 ]] \
    || die "criterion 5: want one line naming 03-c held behind pipeline tail 02-b, found $(held_lines 03-c 02-b)"
  peak
  assert_peak
}

# The same guard on a whole fire: the head's verifier dies without a verdict
# while its run worktree state link is broken, the repo halts with the tail
# still running, and the operator resets the halt.
case_guard_after_fault() {
  chain_repo c5-fault
  a_verifying
  pair_ab
  stop_pid "$(st 01-a .verifier_pid)"
  rm -f "$(worktree_path_for_stage "$repo" 01-a)/state"
  mkdir "$(worktree_path_for_stage "$repo" 01-a)/state"
  tick
  [[ "$(st 01-a .status)" == stalled && "$(st 02-b .status)" == in_progress ]] \
    || die "setup: the fault did not stall 01-a with 02-b still in progress ($(st 01-a .status)/$(st 02-b .status))"
  reset_repo_halt "$repo" false >>"$scratch/$name.tick.log" 2>&1
  tick
  tick
  no_start 03-c "criterion 5 (after a fault)"
  [[ "$(top .current_stage)" != 03-c ]] || die "criterion 5 (after a fault): current_stage moved to 03-c"
  [[ "$(held_lines 03-c 02-b)" == 2 ]] \
    || die "criterion 5 (after a fault): want one line per held fire naming 03-c behind pipeline tail 02-b (2 fires), found $(held_lines 03-c 02-b)"
  assert_peak
}

# Precision: a pair record whose tail was rewound to pending does not hold
# that tail's own fresh dispatch.
case_guard_pending_tail() {
  chain_repo c5-pending
  plan 02-b
  a_verifying
  pair_ab
  verdict 01-a PASS
  tick_until "the 01-a verdict was not consumed" "$(status_is 01-a completed)"
  stop_pid "$(st 02-b .worker_pid)"
  rm -f "$repo/state/envelopes/02-b.json"
  state_apply_json "$state" '(.stages[] | select(.id == "02-b")) |= (.status = "pending" | .worker_pid = null | .started_at = null)
    | .current_stage = null'
  [[ "$(top .pipeline_pair.tail)" == 02-b ]] || die "setup: the pair record no longer names 02-b"
  dispatch_pending_stage_if_available "$repo" "$state" "" >>"$scratch/$name.tick.log" 2>&1 || true
  [[ "$(starts_of 02-b worker)" == 2 && "$(st 02-b .status)" == in_progress ]] \
    || die "criterion 5 (precision): a rewound tail was not dispatched again ($(st 02-b .status))"
  [[ -z "$(top .pipeline_pair)" ]] || die "criterion 5 (precision): the pair record outlived the tail's fresh dispatch"
  [[ "$(top .current_stage)" == 02-b ]] || die "criterion 5 (precision): current_stage is '$(top .current_stage)'"
  ! grep -Eq 'pipeline tail 02-b' "$scratch/$name.tick.log" \
    || die "criterion 5 (precision): a held-dispatch line was logged although no tail was in progress"
}

# ---- Criterion 4: a chained tail that changed its own head's file stops ----
case_chain_head_overlap() {
  chain_repo c4-head-overlap
  plan 03-c c.txt 1 'c change' b.txt 5 'c also edits b'
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  tick
  assert_chained 02-b 03-c "criterion 4 (head overlap)"
  finish_worker 03-c
  verdict 02-b PASS
  tick_until "the 02-b verdict was not consumed" "$(status_is 02-b completed)"
  [[ "$(st 02-b .integration.state)" == merged ]] || die "setup: 02-b did not land"
  tick
  tick
  [[ "$(st 03-c .status)" == stalled ]] \
    || die "criterion 4: 03-c, which changed b.txt that its head 02-b changed, was not stopped ($(st 03-c .status))"
  grep -Fq 'pipeline-actual-diff-overlap' <<<"$(st 03-c .stall_marker)" && grep -Fq 'b.txt' <<<"$(st 03-c .stall_marker)" \
    || die "criterion 4: the stop does not name the overlap on b.txt ($(st 03-c .stall_marker))"
  [[ "$(starts_of 03-c verifier)" == 0 ]] || die "criterion 4: 03-c reached its verifier over a real overlap"
  ! landed_at 03-c >/dev/null || die "criterion 4: 03-c reached dev over a real overlap"
}

# ---- Criterion 4: an uncomputable comparison holds the tail ----------------
# The rebased head's recorded landed run tip names a commit the repository
# does not hold, so its landed diff cannot be computed.
case_chain_head_uncomputable() {
  chain_repo c4-uncomputable
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  tick
  assert_chained 02-b 03-c "criterion 4 (uncomputable)"
  verdict 02-b PASS
  tick_until "the 02-b verdict was not consumed" "$(status_is 02-b completed)"
  [[ "$(st 02-b .integration.state)" == merged ]] || die "setup: 02-b did not land"
  [[ "$(st 03-c .status)" == in_progress ]] || die "setup: 03-c left in_progress before its worker returned"
  state_apply_json "$state" '(.stages[] | select(.id == "02-b")).integration.head = "0123456789abcdef0123456789abcdef01234567"'
  ! git -C "$repo" cat-file -e '0123456789abcdef0123456789abcdef01234567^{commit}' 2>/dev/null \
    || die "setup: the unreadable commit exists"
  finish_worker 03-c
  tick
  tick
  [[ "$(st 03-c .status)" == stalled ]] \
    || die "criterion 4: 03-c was not held when its head's landed diff could not be computed ($(st 03-c .status))"
  [[ "$(st 03-c .stall_marker)" == pipeline-rebase-input-missing* ]] \
    || die "criterion 4: the hold is not marked pipeline-rebase-input-missing ($(st 03-c .stall_marker))"
  [[ "$(starts_of 03-c verifier)" == 0 ]] || die "criterion 4: 03-c reached its verifier on an uncomputable comparison"
  ! landed_at 03-c >/dev/null || die "criterion 4: 03-c reached dev on an uncomputable comparison"
}

# ---- Deliverables 6 and 8: the written rule ---------------------------------
case_docs_and_skill() {
  local file text
  for file in docs/dependency-graph.md skills/autometta-run-design/SKILL.md; do
    text="$(tr -s '[:space:]' ' ' <"$root/$file" | tr -d '*`')"
    ! grep -Fqi 'a tail does not head the next pair' <<<"$text" || die "${file} still says a tail does not head the next pair"
    grep -Fq 'A claims-only tail whose order link is gone and whose verifier is live may head the next pair. Ready siblings never chain.' <<<"$text" \
      || die "${file} lacks the chain rule"
  done
}

# ---- Criterion 6: every tail gate holds the next card ----------------------
case_gates_hold() {
  local cap
  chain_repo c6-gates
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  cap="$(jq -r .token_cap_total "$repo/state/budget.json")"
  jq --argjson spent "$((cap - 150))" '.tokens_spent = $spent' "$repo/state/budget.json" >"$repo/state/budget.next"
  mv "$repo/state/budget.next" "$repo/state/budget.json"
  tick
  no_start 03-c "criterion 6 (headroom)"
  logged 'pipeline pair 02-b \+ 03-c refused: budget headroom 150 is below two p95 dispatches \(200\)' \
    || die "criterion 6: the twice-p95 headroom refusal for 02-b + 03-c was not logged"
  jq '.tokens_spent = 0' "$repo/state/budget.json" >"$repo/state/budget.next"
  mv "$repo/state/budget.next" "$repo/state/budget.json"
  : >"$marks/hold-quota-03-c"
  tick
  no_start 03-c "criterion 6 (quota)"
  logged 'pipeline pair 02-b \+ 03-c refused: provider-window reserve held' \
    || die "criterion 6: the provider-window refusal for 02-b + 03-c was not logged"
  rm -f "$marks/hold-quota-03-c"
  : >"$marks/hold-network"
  tick
  no_start 03-c "criterion 6 (network)"
  logged 'dispatch deferred: network preflight failed \(fixture resolver down\); pipeline pair 02-b \+ 03-c not formed' \
    || die "criterion 6: the network deferral for 02-b + 03-c was not logged"
  rm -f "$marks/hold-network"
  tick
  assert_chained 02-b 03-c "criterion 6 (gates lifted)"
}

# ---- Constraint: ready siblings do not chain -------------------------------
case_no_sibling_chain() {
  new_repo c7-siblings
  card 00-p Claude '- **Dispatch:** serial'
  card 01-a Codex '- **Dispatch:** pipeline' '- **Path claims:** a.txt' '- **Depends on:** 00-p'
  card 02-b Claude '- **Dispatch:** pipeline' '- **Path claims:** b.txt' '- **Depends on:** 00-p'
  card 03-c Codex '- **Dispatch:** pipeline' '- **Path claims:** c.txt' '- **Depends on:** 00-p'
  seed
  queue 00-p 01-a 02-b 03-c
  land_parent 00-p
  plan 01-a a.txt 1 'a change'
  plan 02-b b.txt 1 'b change'
  plan 03-c c.txt 1 'c change'
  a_verifying
  pair_ab
  finish_worker 02-b
  verdict 01-a FAIL
  tick_until "the 01-a FAIL was not consumed" "$(status_is 01-a verifier_failed)"
  tick_until "the 02-b verifier was not dispatched" "$(has_verifier 02-b)"
  [[ -z "$(st 02-b .lands_after)" ]] || die "setup: 02-b was not released by 01-a's failure"
  tick
  tick
  no_start 03-c "constraint (ready siblings)"
  assert_peak
}

# ---- Constraint: a root a later card depends on does not join a chain ------
case_no_root_chain() {
  chain_repo c8-root
  card 04-d Claude '- **Dispatch:** serial' '- **Depends on:** 03-c'
  queue 04-d
  a_verifying
  pair_ab
  b_verifying_after_a_landed
  tick
  tick
  no_start 03-c "constraint (root with a dependant)"
  assert_peak
}

all_cases=(chain-after-rebase chain-after-release link-standing rolling-four grandparent-file
  chain-head-overlap chain-head-uncomputable guard-consumed-head guard-after-fault guard-pending-tail
  gates-hold no-sibling-chain no-root-chain docs-and-skill)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for case_name in "${selected[@]}"; do
  set +e
  ( set -e; "case_${case_name//-/_}" ) >"$scratch/$case_name.out" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 340-rolling-pipeline-chain: a tail whose order link is gone heads the next pair, one worker and one verifier at most, head first (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 340-rolling-pipeline-chain\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
