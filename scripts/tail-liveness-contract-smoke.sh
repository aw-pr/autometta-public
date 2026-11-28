#!/usr/bin/env bash
# Frozen contract for stage card 195. A pipeline pair's head lands while its
# tail's worker is still running, through the tick's own fast-forward or
# through merge-awaiting. The tail worker then exits straight after each
# reading the tick takes of its liveness within one fire, and once more after
# the fire. Wherever the exit falls, the tail's verifier is never given a tree
# without the landed head. Each exit point runs in its own disposable
# subscriber: real git repositories and run worktrees, real queue insertion,
# the tick's own fire function (_process_repo_locked) and the real
# merge-awaiting verb. Only the providers, the spend, quota and network gates,
# the state-branch snapshot and the moment the tail worker exits are stood in
# for. A last case keeps the fire's stall checks: a tail worker past its wall
# clock is still stalled once its head has landed. The fixture builders repeat
# those frozen for card 194, so that this block decides its own verdict. Every
# failing exit point is reported.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local pid
  while IFS= read -r pid; do
    [[ -n "$pid" ]] && builtin kill "$pid" 2>/dev/null || true
  done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf '%s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/195-tail-verifier-waits-for-its-rebase.md
card_ref="stage-cards/195-tail-verifier-waits-for-its-rebase.md"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
mkdir -p "$AUTOMETTA_HOME"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

# Stand-ins for what a fixture cannot reach: provider windows, spend caps,
# the network and the state-branch snapshot.
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }

# The process table is the one actor a fixture cannot schedule. While a fire
# is watched, each reading the tick takes of the tail worker's liveness
# (`kill -0`) is answered truthfully, and straight after the chosen reading
# the worker exits: the exit falls between two readings of the same fire.
watch_pid=""
exit_after=0
kill() {
  local rc=0 readings i
  if [[ "${1:-}" != "-0" || -z "$watch_pid" || "${2:-}" != "$watch_pid" ]]; then
    builtin kill "$@"
    return
  fi
  builtin kill -0 "$watch_pid" 2>/dev/null || rc=$?
  (( rc == 0 )) || return "$rc"
  printf 'reading\n' >>"$scratch/marks/$name/readings"
  readings="$(wc -l <"$scratch/marks/$name/readings" | tr -d ' ')"
  if (( readings == exit_after )); then
    builtin kill "$watch_pid" 2>/dev/null || true
    wait "$watch_pid" 2>/dev/null || true
    for i in $(seq 1 100); do
      builtin kill -0 "$watch_pid" 2>/dev/null || break
      sleep 0.1
    done
    : >"$scratch/marks/$name/exited-in-fire"
  fi
  return 0
}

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

# A fake worker makes its planned edits in the real run worktree, then any
# planned rename, writes a valid envelope and stays alive until it is stopped.
spawn_worker_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid from to
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  : >"$scratch/marks/$fixture/$id.spawned"
  apply_plan "$fixture" "$id" "$work_dir"
  if [[ -f "$scratch/plans/$fixture/$id.rename" ]]; then
    IFS=$'\t' read -r from to <"$scratch/plans/$fixture/$id.rename"
    mv "$work_dir/$from" "$work_dir/$to"
  fi
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["fixture"],notes:"fixture worker"}' \
    >"$repo_root/state/envelopes/$id.json"
  sleep 7194 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).worker_pid = $pid' --arg id "$id" --argjson pid "$pid"
}

# A fake verifier records the tree it was given and waits for its verdict.
spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  cp "$work_dir/head.txt" "$scratch/marks/$fixture/$id.verified-head"
  sleep 7194 &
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
  mkdir -p "$repo/stage-cards" "$scratch/marks/$name" "$scratch/plans/$name"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  for file in head tail shared other; do
    : >"$repo/$file.txt"
    for n in 1 2 3 4 5 6 7 8 9; do printf '%s %s\n' "$file" "$n" >>"$repo/$file.txt"; done
  done
}

seed() {
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$state"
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
rename_after() { printf '%s\t%s\n' "$2" "$3" >"$scratch/plans/$name/$1.rename"; }

admit() { "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" >>"$scratch/$name.admit.log" 2>&1; }
queue() {
  local id
  for id in "$@"; do admit "$id" || fail "setup: ${id} was refused at admission"; done
}

st() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }
tick() { _process_repo_locked "$repo" "" >>"$scratch/$name.tick.log" 2>&1 || true; }
tick_until() {
  local i
  for i in 1 2 3 4; do
    tick
    state_json "$state" | jq -e "$2" >/dev/null 2>&1 && return 0
  done
  fail "setup: $1"
}
status_is() { printf '[.stages[] | select(.id == "%s")][0].status == "%s"' "$1" "$2"; }
has_verifier() { printf '([.stages[] | select(.id == "%s")][0].verifier_pid // null) != null' "$1"; }

stop_pid() {
  local i
  [[ -n "$1" ]] || return 0
  builtin kill "$1" 2>/dev/null || true
  wait "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    builtin kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  fail "setup: process $1 did not exit"
}
finish_worker() {
  local pid
  pid="$(st "$1" .worker_pid)"
  [[ -n "$pid" ]] || fail "setup: $1 has no live worker"
  stop_pid "$pid"
}
verdict() {
  local pid
  pid="$(st "$1" .verifier_pid)"
  [[ -n "$pid" ]] || fail "setup: $1 has no live verifier"
  jq -n --arg o "$2" --arg h "fixture $1" '{overall:$o,headline:$h,criteria:[]}' >"$repo/state/verifiers/$1.json"
  stop_pid "$pid"
}

move_dev() {
  edit_line "$repo/$1" "$2" "$3"
  git -C "$repo" commit -qam "dev moves: $1"
}
on_dev() { git -C "$repo" show "dev:$1" 2>/dev/null | grep -Fxq -- "$2"; }
merge_awaiting() { "$root/scripts/phat-controller.sh" merge-awaiting "$repo" "$@" >>"$scratch/$name.controller.log" 2>&1 || true; }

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
head_before_tail() {
  local h t hi ti
  h="$(git -C "$repo" log -1 --format=%H --grep='^02-head:' dev)"
  t="$(git -C "$repo" log -1 --format=%H --grep='^03-tail:' dev)"
  [[ -n "$h" && -n "$t" ]] || return 1
  hi="$(landing_index "$h")" || return 1
  ti="$(landing_index "$t")" || return 1
  (( hi < ti ))
}

validator=""
validate() {
  local candidate
  if [[ -z "$validator" ]]; then
    for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
      if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then validator="$candidate"; break; fi
    done
  fi
  [[ -n "$validator" ]] || fail "$1: no python with jsonschema and yaml to validate the state"
  "$validator" -I - "$root/schemas/state.yaml.json" "$state" 2>>"$scratch/$name.schema.log" <<'PY' \
    || fail "$1: the state fails schema validation (see the first errors above)"
import json, sys, yaml, jsonschema
schema = json.load(open(sys.argv[1]))
errors = list(jsonschema.Draft202012Validator(schema).iter_errors(yaml.safe_load(open(sys.argv[2]))))
for error in errors[:3]:
    print(list(error.path), error.message, file=sys.stderr)
sys.exit(1 if errors else 0)
PY
}

# Ready siblings on a landed parent. The tail's diff is file-disjoint from
# its head's, shares shared.txt with it in another hunk, or shares it under
# the name the head renamed it from.
siblings() {
  new_repo "$1"
  card 01-parent Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01-parent'
  seed
  queue 01-parent 02-head 03-tail
  land_parent 01-parent
  case "$2" in
    disjoint)
      plan 02-head head.txt 1 'head change'
      plan 03-tail tail.txt 1 'tail change'
      ;;
    same-file)
      plan 02-head head.txt 1 'head change' shared.txt 2 'shared by the head'
      plan 03-tail tail.txt 1 'tail change' shared.txt 8 'shared by the tail'
      ;;
    renamed)
      plan 02-head head.txt 1 'head change' shared.txt 2 'shared by the head'
      rename_after 02-head shared.txt moved-shared.txt
      plan 03-tail tail.txt 1 'tail change' shared.txt 8 'shared by the tail'
      ;;
    *) fail "setup: unknown tail diff $2" ;;
  esac
}

# The head is dispatched by the tick itself, so its dispatch base tip is the
# one the real dispatch path records. The pair forms and both run.
form_pair() {
  tick_until "the head was not dispatched" "$(status_is 02-head in_progress)"
  [[ -n "$(st 02-head .dispatch_base_tip)" ]] || fail "setup: the tick recorded no head dispatch base tip"
  finish_worker 02-head
  tick_until "the head verifier was not dispatched" "$(has_verifier 02-head)"
  tick
  [[ -f "$scratch/marks/$name/03-tail.spawned" && "$(st 03-tail .status)" == in_progress ]] \
    || fail "setup: the pair did not form"
}

# The head lands while the tail's worker is still running: by the tick's own
# fast-forward, or by merge-awaiting once the operator has cleared a conflict
# that left it awaiting.
head_lands_mid_flight() {
  case "$1" in
    tick)
      verdict 02-head PASS
      tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
      ;;
    merge-awaiting)
      move_dev head.txt 1 'dev rewrote the head line'
      verdict 02-head PASS
      tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
      [[ "$(st 02-head .integration.state)" == awaiting ]] || fail "setup: the head did not end awaiting integration"
      git -C "$repo" revert --no-edit "$(git -C "$repo" log -1 --format=%H --grep='^dev moves: head.txt' dev)" >/dev/null
      merge_awaiting
      ;;
    *) fail "setup: unknown landing $1" ;;
  esac
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land ($(st 02-head .integration.state))"
  on_dev head.txt 'head change' || fail "setup: dev lacks the landed head"
  [[ "$(st 03-tail .status)" == in_progress ]] || fail "setup: the tail left in_progress while its worker ran ($(st 03-tail .status))"
  [[ ! -e "$scratch/marks/$name/03-tail.verified-head" ]] || fail "setup: the tail reached its verifier while its worker ran"
  builtin kill -0 "$(st 03-tail .worker_pid)" 2>/dev/null || fail "setup: the tail worker is not running"
}

# One fire in which the tail worker exits straight after the tick's nth
# reading of its liveness. With n at 0 it outlives the fire, which must not
# dispatch its verifier, and it exits once the fire is over.
fire_with_exit_after() {
  watch_pid="$(st 03-tail .worker_pid)"
  exit_after="$1"
  : >"$scratch/marks/$name/readings"
  tick
  watch_pid=""
  if (( exit_after > 0 )); then
    [[ -e "$scratch/marks/$name/exited-in-fire" ]] \
      || fail "setup: the fire read the tail worker fewer than ${exit_after} times"
    return 0
  fi
  [[ ! -e "$scratch/marks/$name/03-tail.verified-head" ]] \
    || fail "the tail reached its verifier in a fire that left its worker running"
  finish_worker 03-tail
}

# L1: a file-disjoint tail is rebased before its verifier, which sees the
# landed head; it then lands after its head.
disjoint_tail_lands() {
  tick_until "the tail verifier was not dispatched (tail $(st 03-tail .status))" "$(has_verifier 03-tail)"
  grep -Fxq 'head change' "$scratch/marks/$name/03-tail.verified-head" \
    || fail "the tail was verified on a tree without its landed head"
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "a disjoint tail did not land after its head ($(st 03-tail .integration.state))"
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' || fail "dev lacks a landed change"
  head_before_tail || fail "the tail landed before its head"
  validate "both landed"
}

# L3: a tail that changed a file its head changed escalates before its
# verifier, naming the file.
overlapping_tail_stalls() {
  tick
  tick
  [[ ! -e "$scratch/marks/$name/03-tail.verified-head" ]] \
    || fail "a tail that changed its landed head's file reached its verifier"
  [[ "$(st 03-tail .status)" == stalled ]] \
    || fail "a tail that changed its landed head's file was not escalated ($(st 03-tail .status))"
  grep -Fq 'shared.txt' <<<"$(st 03-tail .stall_marker)" \
    || fail "the escalation does not name the shared file ($(st 03-tail .stall_marker))"
  if on_dev tail.txt 'tail change'; then fail "a tail that changed its landed head's file reached dev"; fi
  on_dev head.txt 'head change' || fail "dev lost the landed head"
  validate "tail escalated"
}

exit_point() {
  local landing="$1" diff="$2" n="$3"
  siblings "$landing-$diff-$n" "$diff"
  form_pair
  head_lands_mid_flight "$landing"
  fire_with_exit_after "$n"
  if [[ "$diff" == disjoint ]]; then disjoint_tail_lands; else overlapping_tail_stalls; fi
}

# The fire that defers the tail's rebase still runs its stall checks: a tail
# worker past its wall clock is stalled although its head has landed.
overdue_worker_stalls() {
  siblings tick-disjoint-overdue disjoint
  form_pair
  head_lands_mid_flight tick
  state_apply_json "$state" '(.stages[] | select(.id == "03-tail")).started_at = "2026-01-01T00:00:00Z"'
  tick
  tick
  [[ "$(st 03-tail .status)" == stalled ]] \
    || fail "a tail worker past its wall clock was not stalled once its head had landed ($(st 03-tail .status))"
  [[ ! -e "$scratch/marks/$name/03-tail.verified-head" ]] || fail "a stalled tail reached its verifier"
  if on_dev tail.txt 'tail change'; then fail "a stalled tail reached dev"; fi
  validate "tail stalled on its wall clock"
}

cases=(
  'tick same-file'
  'tick disjoint'
  'merge-awaiting same-file'
  'merge-awaiting renamed'
  'merge-awaiting disjoint'
)
max_readings=8
failed=0
report() {
  failed=$((failed + 1))
  printf 'FAIL: %s: head landed by %s, %s tail, %s\n' "$card_ref" "$landing" "$diff" "$1"
}
# Each case first runs with the worker outliving the fire, which counts the
# fire's liveness readings. An exit after the last reading is that same run,
# so the worker then exits after each earlier reading in turn.
for case_spec in "${cases[@]}"; do
  IFS=' ' read -r landing diff <<<"$case_spec"
  readings=1
  n=0
  while (( n < readings )); do
    point="$landing-$diff-$n"
    when="worker exit after liveness reading $n"
    (( n > 0 )) || when="worker exit after the fire"
    set +e
    ( set -e; exit_point "$landing" "$diff" "$n" ) >"$scratch/$point.out" 2>"$scratch/$point.err"
    rc=$?
    set -e
    if (( rc != 0 )); then
      reason="$(grep -v '^[[:space:]]*$' "$scratch/$point.err" | tail -n 1 || true)"
      report "$when: ${reason:-exited $rc}"
    fi
    if (( n == 0 )); then
      readings=0
      if [[ -f "$scratch/marks/$point/readings" ]]; then
        readings="$(wc -l <"$scratch/marks/$point/readings" | tr -d ' ')"
      fi
      if (( readings == 0 && rc == 0 )); then
        report "the fire never read the running tail worker, so no exit point was tested"
      elif (( readings > max_readings )); then
        report "one fire read the tail worker ${readings} times; only the first ${max_readings} exit points are tested"
        readings="$max_readings"
      fi
    fi
    n=$((n + 1))
  done
done
landing=tick
diff=disjoint
set +e
( set -e; overdue_worker_stalls ) >"$scratch/overdue.out" 2>"$scratch/overdue.err"
rc=$?
set -e
if (( rc != 0 )); then
  reason="$(grep -v '^[[:space:]]*$' "$scratch/overdue.err" | tail -n 1 || true)"
  report "worker past its wall clock: ${reason:-exited $rc}"
fi
(( failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: a tail whose head landed mid-flight never reaches its verifier without it, wherever its worker exits\n'
