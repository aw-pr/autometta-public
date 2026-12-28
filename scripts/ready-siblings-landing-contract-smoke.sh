#!/usr/bin/env bash
# Frozen contract for stage card 194. Each row of the card's admission (A),
# formation (F) and landing (L) tables runs in its own disposable subscriber:
# real git repositories and run worktrees, real queue insertion, the tick's own
# fire function (_process_repo_locked) and the real merge-awaiting and requeue
# verbs. Only the providers, the spend, quota and network gates and the
# state-branch snapshot are stood in for. Every failing row is reported.
#
# Usage: ready-siblings-landing-contract-smoke.sh [formation|landing-1|landing-2]
# Omit the group to run every row.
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
fail() { printf '%s\n' "$1" >&2; exit 1; }

select_rows() {
  local row group
  local selected=()
  for row in "${rows[@]}"; do
    case "$row" in
      A[1-9]|A1[0-2]|F[1-9]|F10) group=formation ;;
      L[1-4]|L8|L9|L10) group=landing-1 ;;
      L1[1-8]) group=landing-2 ;;
      *) fail "No group for row $row" ;;
    esac
    if [[ "$group" == "$1" ]]; then selected+=("$row"); fi
  done
  (( ${#selected[@]} )) || fail "No rows for group $1"
  rows=("${selected[@]}")
}

if (( $# )); then
  (( $# == 1 )) || fail "Expected one group"
  case "$1" in
    formation|landing-1|landing-2) ;;
    *) fail "Unknown group: $1" ;;
  esac
  # Run this file's frozen body with one call inserted before its row loop.
  awk '
    /^# AUTOMETTA-CONTRACT-[B]EGIN/ { body = 1 }
    body { print }
    /^rows=\(/ { print "select_rows \"$1\""; found++ }
    END { if (found != 1) exit 1 }
  ' "${BASH_SOURCE[0]}" >"$scratch/group.sh"
  source "$scratch/group.sh"
  exit 0
fi

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/194-ready-siblings-land-in-order.md
card_ref="stage-cards/194-ready-siblings-land-in-order.md"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
mkdir -p "$AUTOMETTA_HOME"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
eval "real_$(declare -f ensure_run_worktree)"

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

# Moving the base between the last comparison and the cut is the admission
# race F4 names, so it happens inside the cut, before the real worktree add.
ensure_run_worktree() {
  local fixture
  fixture="$(basename "$1")"
  if [[ "$2" == 03-tail && -f "$scratch/marks/$fixture/move-before-cut" ]]; then
    rm -f "$scratch/marks/$fixture/move-before-cut"
    edit_line "$1/other.txt" 2 'dev moved during the cut'
    git -C "$1" commit -qam 'dev moves during the tail cut' >&2
    real_ensure_run_worktree "$@" && : >"$scratch/marks/$fixture/cut-made"
    return
  fi
  real_ensure_run_worktree "$@"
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

# A fake worker makes its planned edits in the real run worktree, writes a
# valid envelope and stays alive until the row finishes it.
spawn_worker_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  : >"$scratch/marks/$fixture/$id.spawned"
  apply_plan "$fixture" "$id" "$work_dir"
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
  printf '%s\n' "${2:-state/**}" >"$repo/.gitignore"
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

admit() { "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" >>"$scratch/$name.admit.log" 2>&1; }
queue() {
  local id
  for id in "$@"; do admit "$id" || fail "setup: ${id} was refused at admission"; done
}
# Admission refused the card and left the queue bytes as they were.
refused() {
  local before after rc=0 out
  before="$(shasum -a 256 <"$state")"
  out="$("$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" 2>&1)" || rc=$?
  printf '%s\n' "$out" >>"$scratch/$name.admit.log"
  after="$(shasum -a 256 <"$state")"
  [[ "$rc" == 1 && "$after" == "$before" ]] && grep -q 'refusing' <<<"$out"
}
no_dispatch_key() { state_json "$state" | jq -e --arg id "$1" '[.stages[] | select(.id == $id)][0] | has("dispatch") | not' >/dev/null; }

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
  kill "$1" 2>/dev/null || true
  wait "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    kill -0 "$1" 2>/dev/null || return 0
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
requeue() { "$root/scripts/requeue-stage.sh" --keep-budget "${@:2}" "$repo" "$1" >>"$scratch/$name.requeue.log" 2>&1; }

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

siblings() {
  new_repo "$1" "${2:-}"
  card 01-parent Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01-parent'
  seed
  queue 01-parent 02-head 03-tail
  land_parent 01-parent
  plan 02-head head.txt 1 'head change'
  plan 03-tail tail.txt 1 'tail change'
}
legacy_pair() {
  new_repo "$1" "${2:-}"
  card 02-head Codex '- **Path claims:** head.txt'
  card 03-tail Claude '- **Path claims:** tail.txt'
  seed
  queue 02-head 03-tail
  plan 02-head head.txt 1 'head change'
  plan 03-tail tail.txt 1 'tail change'
}

# The head is dispatched by the tick itself, so its dispatch base tip is the
# one the real dispatch path records; its verifier is then left running.
head_verifying() {
  tick_until "the head was not dispatched" "$(status_is 02-head in_progress)"
  [[ -n "$(st 02-head .dispatch_base_tip)" ]] || fail "setup: the tick recorded no head dispatch base tip"
  finish_worker 02-head
  tick_until "the head verifier was not dispatched" "$(has_verifier 02-head)"
}
paired() { [[ -f "$scratch/marks/$name/03-tail.spawned" && "$(st 03-tail .status)" == in_progress ]]; }
form_pair() {
  head_verifying
  tick
  paired || fail "setup: the pair did not form"
}
no_pair() {
  [[ ! -e "$scratch/marks/$name/03-tail.spawned" ]] || fail "the tail worker was spawned"
  [[ "$(st 03-tail .status)" == pending ]] || fail "the tail left pending ($(st 03-tail .status))"
  [[ ! -d "$(worktree_path_for_stage "$repo" 03-tail)" ]] || fail "a tail run worktree was left standing"
  if git -C "$repo" rev-parse -q --verify refs/heads/autometta/03-tail >/dev/null; then
    fail "a tail run branch was left standing"
  fi
}
tail_verifying() {
  tick_until "the tail verifier was not dispatched (tail $(st 03-tail .status))" "$(has_verifier 03-tail)"
}
# Head verified and awaiting integration behind a conflicting base change;
# tail verified and its verdict consumed.
awaiting_pair_until_tail_verdict() {
  move_dev head.txt 1 'dev rewrote the head line'
  verdict 02-head PASS
  tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
  [[ "$(st 02-head .integration.state)" == awaiting ]] || fail "setup: the head did not end awaiting integration"
  validate "head awaiting"
  tail_verifying
  verdict 03-tail PASS
}
awaiting_pair() {
  awaiting_pair_until_tail_verdict
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
}

admission_repo() {
  new_repo "$1"
  card 01-parent Claude '- **Dispatch:** serial'
  seed
  queue 01-parent
}

# ---- Table A: admission ------------------------------------------------------

row_A1() {
  admission_repo a1
  card 02-x Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  admit 02-x || fail "a dependency card with Dispatch pipeline and Path claims was refused"
  [[ "$(st 02-x .dispatch)" == pipeline ]] || fail "the admitted row does not record dispatch pipeline"
  [[ "$(st 02-x '.path_claims | join(",")')" == head.txt ]] || fail "the admitted row lost its path claims"
  [[ "$(st 02-x '.depends_on | join(",")')" == 01-parent ]] || fail "the admitted row lost its prerequisites"
}
row_A2() {
  admission_repo a2
  card 02-x Codex '- **Dispatch:** pipeline' '- **Depends on:** 01-parent'
  refused 02-x || fail "Dispatch pipeline without Path claims was admitted or changed the queue"
}
row_A3() {
  admission_repo a3
  card 02-x Codex '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  refused 02-x || fail "Path claims without a Dispatch line were admitted or changed the queue"
}
row_A4() {
  admission_repo a4
  card 02-x Codex '- **Dispatch:** serial' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  refused 02-x || fail "Dispatch serial with Path claims was admitted or changed the queue"
}
row_A5() {
  admission_repo a5
  card 02-x Codex '- **Dispatch:** serial' '- **Depends on:** 01-parent'
  admit 02-x || fail "a serial dependency card without claims was refused"
  [[ "$(st 02-x .dispatch)" == serial ]] || fail "the serial dependency row does not record dispatch serial"
}
row_A6() {
  admission_repo a6
  card 02-x Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent' \
    '- **Gate:** stage-completed: 01-parent'
  refused 02-x || fail "a dependency card with a stage-completed Gate was admitted or changed the queue"
  card 02-y Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent' \
    '- **Gate:** queue-empty'
  refused 02-y || fail "a dependency card with a queue-empty Gate was admitted or changed the queue"
}
row_A7() {
  admission_repo a7
  card 02-x Codex '- **Dispatch:** serial' '- **Dispatch:** serial' '- **Path claims:** head.txt'
  refused 02-x || fail "a card with two Dispatch lines and no prerequisites was admitted or changed the queue"
  card 02-y Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent' \
    '- **Dispatch:** serial'
  refused 02-y || fail "a dependency card with Dispatch pipeline then serial was admitted or changed the queue"
  card 02-z Codex '- **Dispatch:** serial' '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  refused 02-z || fail "a dependency card with Dispatch serial then pipeline was admitted or changed the queue"
  card 02-w Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent' \
    '' '```' '- **Dispatch:** pipeline' '```'
  refused 02-w || fail "a second Dispatch line inside a fenced block was not counted"
}
row_A8() {
  admission_repo a8
  card 02-x Codex '- **Dispatch:** Pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  refused 02-x || fail "a dependency card with Dispatch value Pipeline was admitted or changed the queue"
  card 02-y Codex '- **Dispatch:** pipeline ' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  refused 02-y || fail "a dependency card with a trailing space after pipeline was admitted or changed the queue"
}
row_A9() {
  admission_repo a9
  card 02-x Codex '- **Path claims:** head.txt'
  admit 02-x || fail "a claims-only card was refused"
  no_dispatch_key 02-x || fail "a claims-only row records a dispatch field"
  [[ "$(st 02-x '.path_claims | join(",")')" == head.txt ]] || fail "the claims-only row lost its path claims"
}
row_A10() {
  admission_repo a10
  card 02-x Codex '- **Dispatch:** serial' '- **Path claims:** head.txt'
  admit 02-x || fail "a serial card with claims and no prerequisites was refused"
  [[ "$(st 02-x .dispatch)" == serial ]] || fail "the serial row does not record dispatch serial"
  [[ "$(st 02-x '.path_claims | join(",")')" == head.txt ]] || fail "the serial row lost its path claims"
}
row_A11() {
  admission_repo a11
  card 02-x Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt'
  admit 02-x || fail "a pipeline card with claims and no prerequisites was refused"
  no_dispatch_key 02-x || fail "a pipeline card without prerequisites was not recorded as claims-only"
  [[ "$(st 02-x '.path_claims | join(",")')" == head.txt ]] || fail "the claims-only row lost its path claims"
}
row_A12() {
  admission_repo a12
  card 02-x Codex '- **Dispatch:** pipeline'
  refused 02-x || fail "a card with neither claims nor Dispatch serial was admitted or changed the queue"
}

# ---- Table F: pair formation -------------------------------------------------

row_F1() {
  local head_tip tail_tree
  siblings f1
  form_pair
  [[ "$(top .current_stage)" == 02-head ]] || fail "the head stopped being the current stage when the pair formed"
  head_tip="$(st 02-head .dispatch_base_tip)"
  tail_tree="$(worktree_path_for_stage "$repo" 03-tail)"
  [[ "$(git -C "$tail_tree" rev-parse HEAD)" == "$head_tip" ]] || fail "the tail worktree was not cut at the head's dispatch base tip"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$head_tip" ]] || fail "the tail did not record the head's dispatch base tip"
  validate "pair formed"
}
row_F2() {
  siblings f2
  head_verifying
  state_apply_json "$state" '(.stages[] | select(.id == "02-head")) |= del(.dispatch_base_tip)'
  tick
  tick
  no_pair
}
row_F3() {
  siblings f3
  head_verifying
  move_dev other.txt 1 'dev moved after the head dispatched'
  tick
  tick
  no_pair
}
row_F4() {
  siblings f4
  head_verifying
  : >"$scratch/marks/$name/move-before-cut"
  tick
  [[ ! -e "$scratch/marks/$name/move-before-cut" ]] || fail "setup: the tail cut was never attempted"
  [[ -e "$scratch/marks/$name/cut-made" ]] || fail "setup: the real tail cut did not complete after the base moved"
  git -C "$repo" log --format=%s dev | grep -Fxq 'dev moves during the tail cut' || fail "setup: the base did not move during the cut"
  tick
  no_pair
}
row_F5() {
  new_repo f5
  card 01-parent Claude '- **Dispatch:** serial'
  card 01b-other Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01-parent, 01b-other'
  seed
  queue 01-parent 01b-other 02-head 03-tail
  land_parent 01-parent
  land_parent 01b-other
  head_verifying
  tick
  tick
  no_pair
}
row_F6() {
  new_repo f6
  card 01-parent Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01-parent, 02-head'
  seed
  queue 01-parent 02-head 03-tail
  land_parent 01-parent
  head_verifying
  tick
  tick
  no_pair
}
row_F7() {
  new_repo f7
  card 01-parent Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** serial' '- **Depends on:** 01-parent'
  seed
  queue 01-parent 02-head 03-tail
  land_parent 01-parent
  head_verifying
  tick
  tick
  no_pair
}
row_F8() {
  new_repo f8
  card 01-parent Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** shared.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** shared.txt' '- **Depends on:** 01-parent'
  seed
  queue 01-parent 02-head 03-tail
  land_parent 01-parent
  head_verifying
  tick
  tick
  no_pair
}
row_F9() {
  local moved
  legacy_pair f9
  head_verifying
  move_dev other.txt 1 'dev moved after the head dispatched'
  moved="$(git -C "$repo" rev-parse dev)"
  tick
  paired || fail "a claims-only pair no longer forms after the base moved"
  [[ "$(git -C "$(worktree_path_for_stage "$repo" 03-tail)" rev-parse HEAD)" == "$moved" ]] \
    || fail "the claims-only tail was not cut at the current base"
}

row_F10() {
  new_repo f10
  card 01-parent Claude '- **Dispatch:** serial'
  card 01b-other Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent, 01b-other'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01b-other, 01-parent'
  seed
  queue 01-parent 01b-other 02-head 03-tail
  land_parent 01-parent
  land_parent 01b-other
  plan 02-head head.txt 1 'head change'
  plan 03-tail tail.txt 1 'tail change'
  form_pair
}

# ---- Table L: landing --------------------------------------------------------

row_L1() {
  siblings l1
  form_pair
  finish_worker 03-tail
  verdict 02-head PASS
  tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land"
  tail_verifying
  grep -Fxq 'head change' "$scratch/marks/$name/03-tail.verified-head" \
    || fail "the tail was verified on a tree without its landed head"
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "a disjoint tail did not land after its head"
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' || fail "dev lacks a landed change"
  head_before_tail || fail "the tail landed before its head"
  validate "both landed"
}
row_L2() {
  siblings l2
  form_pair
  finish_worker 03-tail
  move_dev other.txt 1 'dev moved with an unrelated file'
  verdict 02-head PASS
  tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land by its disjoint rebase"
  tail_verifying
  grep -Fxq 'head change' "$scratch/marks/$name/03-tail.verified-head" \
    || fail "the tail was verified on a tree without its head, which landed by a disjoint rebase"
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "the tail did not land after a head that landed by a disjoint rebase"
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' \
    && on_dev other.txt 'dev moved with an unrelated file' || fail "dev lacks a landed change"
  head_before_tail || fail "the tail landed before its head"
}
row_L3() {
  siblings l3
  plan 02-head head.txt 1 'head change' shared.txt 1 'shared by the head'
  plan 03-tail tail.txt 1 'tail change' shared.txt 9 'shared by the tail'
  form_pair
  finish_worker 03-tail
  verdict 02-head PASS
  tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land"
  tick
  tick
  [[ "$(st 03-tail .status)" == stalled ]] || fail "a tail that changed its head's file was not escalated ($(st 03-tail .status))"
  grep -Fq 'shared.txt' <<<"$(st 03-tail .stall_marker)" || fail "the escalation does not name the shared file ($(st 03-tail .stall_marker))"
  [[ ! -e "$scratch/marks/$name/03-tail.verified-head" ]] || fail "a tail that changed its head's file reached its verifier"
  if on_dev tail.txt 'tail change'; then fail "a tail that changed its head's file reached dev"; fi
}
row_L4() {
  local dev_before
  siblings l4
  form_pair
  finish_worker 03-tail
  awaiting_pair
  [[ "$(st 03-tail .integration.state)" == awaiting ]] || fail "the tail of an awaiting head is not awaiting ($(st 03-tail .integration.state))"
  if on_dev tail.txt 'tail change'; then fail "the tail landed ahead of its awaiting head"; fi
  validate "tail held"
  dev_before="$(git -C "$repo" rev-parse dev)"
  merge_awaiting
  [[ "$(git -C "$repo" rev-parse dev)" == "$dev_before" ]] || fail "L5: merge-awaiting moved dev while the head still conflicted"
  [[ "$(st 02-head .integration.state)" == awaiting && "$(st 03-tail .integration.state)" == awaiting ]] \
    || fail "L5: merge-awaiting changed an integration record while the head still conflicted"
  merge_awaiting 03-tail
  [[ "$(git -C "$repo" rev-parse dev)" == "$dev_before" ]] || fail "L6: merge-awaiting named for the tail landed it ahead of its head"
  [[ "$(st 03-tail .integration.state)" == awaiting ]] || fail "L6: merge-awaiting named for the tail changed its record"
  git -C "$repo" revert --no-edit "$(git -C "$repo" log -1 --format=%H --grep='^dev moves: head.txt' dev)" >/dev/null
  merge_awaiting
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "L7: the head did not land once its conflict cleared"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "L7: the tail did not land after its head"
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' || fail "L7: dev lacks a landed change"
  head_before_tail || fail "L7: the tail landed before its head"
  validate "L7: ordered merge-awaiting"
}
row_L8() {
  siblings l8
  plan 02-head head.txt 1 'head change' shared.txt 1 'shared by the head'
  plan 03-tail tail.txt 1 'tail change' shared.txt 9 'shared by the tail'
  form_pair
  finish_worker 03-tail
  awaiting_pair
  git -C "$repo" revert --no-edit "$(git -C "$repo" log -1 --format=%H --grep='^dev moves: head.txt' dev)" >/dev/null
  merge_awaiting
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land once its conflict cleared"
  [[ "$(st 03-tail .integration.state)" == awaiting ]] || fail "merge-awaiting landed a tail that changed a file its head changed"
  if on_dev tail.txt 'tail change'; then fail "a tail that changed its head's file reached dev"; fi
  grep -F '03-tail' "$scratch/$name.controller.log" | grep -Fq 'shared.txt' || fail "merge-awaiting did not name the shared file for the tail"
}
row_L9() {
  siblings l9
  form_pair
  finish_worker 03-tail
  verdict 02-head FAIL
  tick_until "the head verdict was not consumed" "$(status_is 02-head verifier_failed)"
  tail_verifying
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "a verified tail did not land after its head failed ($(st 03-tail .integration.state))"
  on_dev tail.txt 'tail change' || fail "dev lacks the released tail"
  if on_dev head.txt 'head change'; then fail "the failed head's change reached dev"; fi
  [[ "$(git -C "$repo" log -1 --format=%s dev)" == 03-tail:* && "$(git -C "$repo" rev-list --parents -n 1 dev | wc -w | tr -d ' ')" == 2 ]] \
    || fail "the released tail did not land by a plain fast-forward"
  validate "head failed, tail landed"
}
row_L10() {
  siblings l10
  form_pair
  finish_worker 03-tail
  verdict 02-head FAIL
  tick_until "the head verdict was not consumed" "$(status_is 02-head verifier_failed)"
  tail_verifying
  requeue 02-head || fail "setup: the failed head could not be requeued"
  [[ "$(st 02-head .status)" == pending ]] || fail "setup: the requeued head is not pending"
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "requeueing the failed head held its released tail ($(st 03-tail .integration.state))"
  on_dev tail.txt 'tail change' || fail "dev lacks the released tail"
}
row_L11() {
  legacy_pair l11 'state'
  form_pair
  finish_worker 03-tail
  verdict 02-head PASS
  tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land"
  tick
  tick
  [[ -e "$scratch/marks/$name/03-tail.verified-head" ]] \
    || fail "a disjoint tail under a literal state ignore was not rebased to its verifier ($(st 03-tail .status) $(st 03-tail .stall_marker))"
  grep -Fxq 'head change' "$scratch/marks/$name/03-tail.verified-head" || fail "the tail was verified on a tree without its landed head"
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  on_dev tail.txt 'tail change' || fail "the tail did not land under a literal state ignore"
  if git -C "$repo" log --all --format= --name-only | grep -Eq '^state(/|$)'; then
    fail "a commit on some ref holds the run worktree state link"
  fi
}
row_L12() {
  new_repo l12
  card 02-solo Codex '- **Dispatch:** serial'
  seed
  queue 02-solo
  plan 02-solo shared.txt 9 'shared by the stage'
  tick_until "the stage was not dispatched" "$(status_is 02-solo in_progress)"
  finish_worker 02-solo
  tick_until "the stage verifier was not dispatched" "$(has_verifier 02-solo)"
  move_dev shared.txt 1 'shared by dev'
  verdict 02-solo PASS
  tick_until "the stage verdict was not consumed" "$(status_is 02-solo completed)"
  [[ "$(st 02-solo .integration.state)" == awaiting ]] || fail "setup: the stage did not end awaiting integration"
  merge_awaiting
  [[ "$(st 02-solo .integration.state)" == merged ]] || fail "merge-awaiting no longer merges an awaiting stage outside any pair"
  on_dev shared.txt 'shared by the stage' && on_dev shared.txt 'shared by dev' || fail "dev lacks one side of the merge"
}
row_L13() {
  legacy_pair l13
  form_pair
  finish_worker 03-tail
  awaiting_pair
  [[ "$(st 03-tail .integration.state)" == awaiting ]] || fail "a claims-only tail is not awaiting behind its awaiting head ($(st 03-tail .integration.state))"
  if on_dev tail.txt 'tail change'; then fail "a claims-only tail landed ahead of its awaiting head"; fi
  validate "claims-only tail held"
}
row_L14() {
  siblings l14
  form_pair
  finish_worker 03-tail
  awaiting_pair
  requeue 03-tail --discard || fail "setup: the held tail could not be requeued"
  tick_until "the requeued tail was not dispatched again" "$(status_is 03-tail in_progress)"
  finish_worker 03-tail
  tail_verifying
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "a tail dispatched again outside its pair still waited behind its old head ($(st 03-tail .integration.state))"
  on_dev tail.txt 'tail change' || fail "dev lacks the requeued tail"
  [[ "$(st 02-head .integration.state)" == awaiting ]] || fail "setup: the old head's integration changed"
}

row_L15() {
  siblings l15
  form_pair
  finish_worker 03-tail
  verdict 02-head PASS
  tick_until "the head verdict was not consumed" "$(status_is 02-head completed)"
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land"
  tail_verifying
  grep -Fxq 'head change' "$scratch/marks/$name/03-tail.verified-head" || fail "the tail was verified on a tree without its landed head"
  move_dev other.txt 1 'dev moved after the tail was rebased'
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  if [[ "$(st 03-tail .integration.state)" == awaiting ]]; then merge_awaiting; fi
  [[ "$(st 03-tail .integration.state)" == merged ]] \
    || fail "a tail already rebased onto its landed head never landed after the base moved ($(st 03-tail .integration.state))"
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' \
    && on_dev other.txt 'dev moved after the tail was rebased' || fail "dev lacks a landed change"
}

row_L16() {
  siblings l16
  form_pair
  finish_worker 03-tail
  awaiting_pair_until_tail_verdict
  git -C "$repo" worktree remove --force "$(worktree_path_for_stage "$repo" 03-tail)"
  printf 'operator edit\n' >"$repo/operator.txt"
  local dev_before
  dev_before="$(git -C "$repo" rev-parse dev)"
  tick
  tick
  [[ "$(git -C "$repo" rev-parse dev)" == "$dev_before" ]] || fail "a linked tail without its run worktree moved the base"
  [[ -z "$(git -C "$repo" log --format=%H dev -- operator.txt)" ]] || fail "the tick committed the operator's file under the tail"
  [[ "$(st 03-tail .integration.state)" != merged ]] || fail "a linked tail without its run worktree was recorded as merged"
}
row_L17() {
  siblings l17
  plan 02-head head.txt 1 'head change' shared.txt 1 'shared by the head'
  plan 03-tail tail.txt 1 'tail change' shared.txt 9 'shared by the tail'
  form_pair
  finish_worker 03-tail
  awaiting_pair
  git -C "$repo" revert --no-edit "$(git -C "$repo" log -1 --format=%H --grep='^dev moves: head.txt' dev)" >/dev/null
  git -C "$repo" checkout -q -b operator-elsewhere
  merge_awaiting
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the head did not land through the unchecked-out base"
  [[ "$(st 03-tail .integration.state)" == awaiting ]] || fail "merge-awaiting landed a tail that changed its head's file through the unchecked-out base"
  if on_dev tail.txt 'tail change'; then fail "a tail that changed its head's file reached the unchecked-out base"; fi
}
row_L18() {
  siblings l18
  form_pair
  finish_worker 03-tail
  state_apply_json "$state" '(.stages[] | select(.id == "02-head")).verifier_started_at = "2026-01-01T00:00:00Z"'
  tick_until "the head verifier was not stalled" "$(status_is 02-head stalled)"
  tail_verifying
  verdict 03-tail PASS
  tick_until "the tail verdict was not consumed" "$(status_is 03-tail completed)"
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "a tail did not land after its head stalled ($(st 03-tail .integration.state))"
  on_dev tail.txt 'tail change' || fail "dev lacks the released tail"
}

rows=(A1 A2 A3 A4 A5 A6 A7 A8 A9 A10 A11 A12 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 L1 L2 L3 L4 L8 L9 L10 L11 L12 L13 L14 L15 L16 L17 L18)
failed=0
for row in "${rows[@]}"; do
  set +e
  ( set -e; "row_$row" ) >"$scratch/$row.out" 2>"$scratch/$row.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    failed=$((failed + 1))
    reason="$(grep -v '^[[:space:]]*$' "$scratch/$row.err" | tail -n 1 || true)"
    printf 'FAIL: %s: %s: %s\n' "$card_ref" "$row" "${reason:-exited $rc}"
  fi
done
(( failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: ready siblings pair on a proven base and every pair lands head first\n'
