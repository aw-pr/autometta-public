#!/usr/bin/env bash
# Frozen contract for stage card 439. When a pipeline pair's head or tail stops
# on a dispatch fault because its run worktree's state link is broken, the tick
# resolves the pair as every other failure does: a stopped head hands the
# current stage to its tail, and a stopped tail leaves no pair record behind.
#
# Every case builds a throwaway subscriber: real repositories and run
# worktrees, real queue insertion (add-stage.sh) and the tick's own fire
# (_process_repo_locked). The agents, the provider-window, spend and network
# gates and the state-branch snapshot are stood in for.
#
# Usage: stalled-head-hands-over-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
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
fail() { printf 'FAIL: 439-stalled-head-hands-over: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/439-stalled-head-hands-over-to-its-tail.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0
export AUTOMETTA_ESCALATIONS="$scratch/escalations" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME" "$AUTOMETTA_ESCALATIONS"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }


# A stand-in agent makes the stage's edit, reports and stays alive until the
# case ends it.
agent() {
  local id="$1" role="$2" pid
  printf '%s\n' "$id" >>"$marks/$role-starts"
  sleep 7195 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$state" "(.stages[] | select(.id == \$id)).${role}_pid = \$pid" --arg id "$id" --argjson pid "$pid"
}
spawn_worker_for_stage() {
  local id
  id="$(basename "$1" .md)"
  printf '%s changed\n' "$id" >"$3/$id.txt"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["fixture"],notes:"fixture worker"}' >"$repo/state/envelopes/$id.json"
  agent "$id" worker
}
spawn_verifier_for_stage() {
  local id
  id="$(basename "$1" .md)"
  agent "$id" verifier
  state_apply_json "$state" '(.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' --arg id "$id"
}

# Four independent claims-only cards, each with one file of its own.
new_repo() {
  local id family other
  name="$1"
  repo="$scratch/$name"
  state="$repo/state/state.yaml"
  marks="$scratch/marks-$name"
  log_file="$scratch/$name.tick.log"
  mkdir -p "$repo/stage-cards" "$marks"
  : >"$marks/worker-starts"
  : >"$marks/verifier-starts"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  for id in 01-a 02-b 03-c 04-d; do
    case "$id" in 01-a|03-c) family=Codex other=Claude ;; *) family=Claude other=Codex ;; esac
    printf 'base\n' >"$repo/$id.txt"
    {
      printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
      printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>'
      printf -- '- **Worker:** %s Fixture <worker-fixture@local>\n- **Verifier:** %s Fixture <verifier-fixture@local>\n' "$family" "$other"
      printf -- '- **Path claims:** %s.txt\n' "$id"
      printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
    } >"$repo/stage-cards/$id.md"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$state"
  # Three dispatches on record, so the tail's headroom can be judged.
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
  for id in 01-a 02-b 03-c 04-d; do
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >>"$scratch/$name.admit.log" 2>&1 || die "setup: $id was refused at admission"
  done
}
st() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }
started() { grep -Fxq -- "$1" "$marks/$2-starts"; }
tick() { ( set -e; _process_repo_locked "$repo" "" ) >>"$log_file" 2>&1 || true; }
tick_until() {
  local what="$1" i
  shift
  for i in 1 2 3 4; do
    tick
    "$@" && return 0
  done
  die "$what (tick log: $(tail -n 3 "$log_file" | tr '\n' ' '))"
}
end_role() {
  local pid i
  pid="$(st "$1" ".$2_pid")"
  [[ -n "$pid" ]] || die "setup: $1 has no $2"
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  for i in $(seq 1 100); do kill -0 "$pid" 2>/dev/null || return 0; sleep 0.1; done
  die "setup: the $1 $2 did not exit"
}
verdict() {
  jq -n '{overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$1.json"
  end_role "$1" verifier
}
break_link() {
  local work
  work="$(worktree_path_for_stage "$repo" "$1")"
  [[ -L "$work/state" ]] || die "setup: $1 has no state link"
  rm -f "$work/state"
  mkdir "$work/state"
}
operator_reset() { reset_repo_halt "$repo" false >>"$log_file" 2>&1 || die "setup: the halt was not reset"; }
# 01-a is being verified while 02-b's worker runs: the ordinary pair.
paired() {
  new_repo "$1"
  tick_until "setup: 01-a was not dispatched" started 01-a worker
  end_role 01-a worker
  tick_until "setup: 01-a was not sent to its verifier" started 01-a verifier
  started 02-b worker || tick_until "setup: 02-b was not started beside it" started 02-b worker
  [[ "$(top .pipeline_pair.head)/$(top .pipeline_pair.tail)/$(top .current_stage)" == 01-a/02-b/01-a ]] || die "setup: the pair did not form"
}
halted_on() {
  [[ "$(jq -r '.halt_reasons | join(",")' "$repo/state/budget.json")" == dispatch-configuration-fault && "$(st "$1" .status)" == stalled ]] \
    || die "setup: the fault did not stall $1 and halt the repo ($(st "$1" .status), tick log: $(tail -n 2 "$log_file" | tr '\n' ' '))"
}
# The fault is no failure of the card. ATTEMPTS is what the stage keeps.
counts_kept() {
  local id="$1" attempts="$2" what="$3"
  [[ "$(st "$id" .verifier_attempts)" == "$attempts" ]] || die "$what: $id has $(st "$id" .verifier_attempts) verifier attempt(s), want $attempts"
  [[ "$(jq -r .consecutive_failures "$repo/state/budget.json")" == 0 && "$(state_json "$state" | jq '[.stages[].pairing_failures // 0] | add')" == 0 ]] || die "$what: a failure was counted"
}
is_current() { [[ "$(top .current_stage)" == "$1" ]]; }

# After the halt, the tail is the repo's one stage in hand and runs to landing.
tail_carries_on() {
  is_current 02-b || die "$1: the stopped head did not hand over: current stage '$(top .current_stage)', 02-b $(st 02-b .status)"
  [[ "$(top .pipeline_pair.phase)" == head-failed && "$(st 02-b .lands_after)" == "" ]] || die "$1: the pair is '$(top .pipeline_pair.phase)' and 02-b still lands after '$(st 02-b .lands_after)'"
  [[ "$(grep -c 'dropped to serial after stalled' "$log_file")" == 1 ]] || die "$1: want one tick-log line that the pair dropped to serial, found $(grep -c 'dropped to serial after stalled' "$log_file")"
  tick
  is_current 02-b && ! started 02-b verifier || die "$1: a halted repo moved on"
  operator_reset
  tick
  tick
  ! started 03-c worker || die "$1: a second worker started beside the tail's"
  end_role 02-b worker
  tick_until "$1: nothing sent the tail to its verifier" started 02-b verifier
  verdict 02-b
  tick_until "$1: the tail did not land" stage_landed 02-b
  tick_until "$1: the queue did not go on" started 03-c worker
  [[ "$(st 01-a .status)" == stalled && "$(grep -cx 02-b "$marks/worker-starts")" == 1 ]] || die "$1: the stopped head or the tail was started again"
}
stage_landed() { [[ "$(git -C "$repo" show "dev:$1.txt")" == "$1 changed" && "$(st "$1" .status)" == completed ]]; }

case_lost_verdict() {
  paired lost
  end_role 01-a verifier
  break_link 01-a
  tick
  halted_on 01-a
  counts_kept 01-a 0 "a verifier that ended without a verdict"
  tail_carries_on "a verifier that ended without a verdict"
}
# The same broken link, met before the head's next verifier starts.
case_refused_start() {
  local attempts
  paired refused
  attempts="$(st 01-a .verifier_attempts)"
  end_role 01-a verifier
  state_apply_json "$state" '(.stages[] | select(.id == "01-a")).verifier_pid = null'
  break_link 01-a
  tick
  halted_on 01-a
  [[ "$(grep -cx 01-a "$marks/verifier-starts")" == 1 ]] || die "setup: a verifier started on a broken link"
  counts_kept 01-a "$attempts" "a verifier that was not started"
  tail_carries_on "a verifier that was not started"
}
# The tail stops after its head has landed. Its pair must not outlive it, or
# no later card can pair.
case_stopped_tail() {
  paired tail
  verdict 01-a
  tick_until "setup: 01-a did not land" stage_landed 01-a
  is_current 02-b || die "setup: 02-b is not current"
  kill -0 "$(st 02-b .worker_pid)" 2>/dev/null || die "setup: 02-b's worker ended early"
  rm -f "$repo/state/envelopes/02-b.json"
  break_link 02-b
  end_role 02-b worker
  tick
  halted_on 02-b
  [[ "$(grep -c 'pipeline pair tail 02-b failed' "$log_file")" == 1 ]] || die "want one tick-log line for the stopped tail, found $(grep -c 'pipeline pair tail 02-b failed' "$log_file")"
  [[ "$(top .pipeline_pair)" == "" ]] || die "the stopped tail left its pair behind: $(top '.pipeline_pair | tojson')"
  [[ "$(top .current_stage)" == "" ]] || die "the stopped tail is still current"
  operator_reset
  tick_until "the queue did not go on" started 03-c worker
  end_role 03-c worker
  tick_until "03-c was not sent to its verifier" started 03-c verifier
  started 04-d worker || tick
  started 04-d worker || die "the next pair did not form"
}
# Control: with no pair, the queue has no current stage after the fault.
case_alone() {
  new_repo alone
  tick_until "setup: 01-a was not dispatched" started 01-a worker
  rm -f "$repo/state/envelopes/01-a.json"
  break_link 01-a
  end_role 01-a worker
  tick
  halted_on 01-a
  [[ "$(top .current_stage)" == "" && "$(top .pipeline_pair)" == "" ]] || die "a fault with no pair left '$(top .current_stage)' current"
}
# Control: a stage in an open fix loop keeps its place and its pair.
case_open_loop() {
  local fault
  for fault in lost refused; do
    paired "loop-$fault"
    end_role 01-a verifier
    break_link 01-a
    state_apply_json "$state" '(.stages[] | select(.id == "01-a")).fix_loop = {state:"open",opened_at:"2026-01-01T00:00:00Z",rounds_limit:3,allowance_tokens:9000000,spend_tokens:0,reason:null,cost_offset:0,failure_streaks:{}}'
    if [[ "$fault" == lost ]]; then
      handle_missing_completion_dispatch_fault "$repo" 01-a verifier "$repo/state/verifiers/01-a.json" >>"$log_file" 2>&1 || die "setup: no fault"
    else
      ! guard_run_worktree_state_before_dispatch "$repo" 01-a verifier >>"$log_file" 2>&1 || die "setup: no fault"
    fi
    is_current 01-a && [[ "$(st 01-a .status)" == in_progress && "$(top .pipeline_pair.phase)" == workers-overlapped ]] \
      || die "an open loop lost its place ($fault): current '$(top .current_stage)', $(st 01-a .status), pair '$(top .pipeline_pair.phase)'"
  done
}

# Card 340's block changes in the one assertion card 439 names, and its card
# carries the new digest and the note. The rest of that card stays as written.
note340() {
  cat <<'NOTE'
Card 439 (P-20261219-fd56), which quotes the operator's approval of this amendment, makes the change this card left under Out of scope: a head stopped by a dispatch fault hands the current stage to its tail. In `guard-after-fault` the last assertion wanted one log line per fire naming 03-c behind `pipeline tail 02-b`, which the tick writes only while no stage is current. It now wants 02-b to be the current stage. The case still proves that no 03-c worker starts and that 03-c does not become current. Nothing else in the block changes, and `guard-consumed-head` still proves the log line. Criterion 5 and the Oracle proof above describe the assertion as it was.

Digest before: `sha256:d6bd1597355c7a1210ee32e171fe860dab38c0ad68163823a9b3e26dec7e0837`. Digest after: `sha256:3ac9b1ced64f52beb5d184e6a2dfa1068e41d03f6ecf6357618a9cd94516c361`.
NOTE
}
case_owners() {
  local gate="$root/scripts/check-contract-test-gate.sh" smoke="$root/scripts/rolling-pipeline-chain-contract-smoke.sh"
  local card="$root/stage-cards/340-rolling-pipeline-chain.md" printed declared note kept
  printed="$("$gate" print "$smoke")" || die "cannot digest card 340's smoke"
  [[ "$printed" != sha256:d6bd1597355c7a1210ee32e171fe860dab38c0ad68163823a9b3e26dec7e0837 ]] || die "card 340's smoke is not amended"
  [[ "$printed" == sha256:3ac9b1ced64f52beb5d184e6a2dfa1068e41d03f6ecf6357618a9cd94516c361 ]] || die "card 340's smoke changed beyond the one assertion: $printed"
  declared="$("$gate" --read-declaration "$card" | jq -r '.[1]')" || die "cannot read card 340's digest"
  [[ "$declared" == "$printed" ]] || die "card 340 declares $declared"
  note="$(awk '/^## Amendment, / {on=1} on' "$card")"
  [[ "${note%%$'\n'*}" =~ ^##\ Amendment,\ [0-9]+\ [A-Z][a-z]+\ [0-9]{4}$ ]] || die "card 340 has no dated Amendment section"
  [[ "${note#*$'\n'}" == $'\n'"$(note340)" ]] || die "card 340's note is not the text on card 439"
  kept="$(awk '/^## Amendment, / {exit} {sub(/^- \*\*Assertions digest:\*\* `sha256:[0-9a-f]+`/, "- **Assertions digest:** `-`"); print}' "$card")"
  kept="$(printf '%s\n' "$kept" | shasum -a 256 | cut -d' ' -f1)"
  [[ "$kept" == 6ea7c360344a08f490550f10c5e0ce8143845bb34f613ecbdd259e4c86572f57 ]] || die "the rest of card 340 changed: $kept"
}
all_cases=(lost_verdict refused_start stopped_tail alone open_loop owners)
selected=("$@")
(( $# )) || selected=("${all_cases[@]}")
[[ "${selected[*]}" != controls ]] || selected=(alone open_loop)
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.out" 2>"$scratch/$case_name.err"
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
printf 'PASS: 439-stalled-head-hands-over: %s case(s)\n' "${#selected[@]}"
