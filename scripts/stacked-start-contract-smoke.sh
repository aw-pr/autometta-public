#!/usr/bin/env bash
# Frozen contract for stage card 206, stacked start. A stage that declares
# `Dispatch: stacked` and depends on the stage being verified starts its
# worker from a snapshot of that head's work, taken when the head's worker
# was reaped, and is never verified or landed until it has been replayed onto
# a base that holds the head's landed commit. A head that leaves verification
# without a PASS takes its started dependant's work off the queue's path to
# the base: the work is pinned, the dependant returns to pending, and no
# further stacked start is made in that run.
#
# Every case builds its own throwaway subscriber under a temporary directory:
# real git repositories and run worktrees, real queue insertion, the tick's
# own fire function (_process_repo_locked, fired with errexit live as
# production fires it), the tick's own escalation scan and reaper after every
# fire, and the real merge-awaiting, requeue, resume-to-verifier and reassess
# verbs. Only the providers, the spend, quota and network gates and the
# state-branch snapshot are stood in for. The stand-in verifier records, for
# every start, the stage, the HEAD and base tip it was started on and copies
# of the files the assertions read, so which tree a verifier saw is evidence.
#
# Usage: stacked-start-contract-smoke.sh [case ...]
#   With no case every case runs. Cases: adm-ok adm-no-dep adm-values start
#   start-quiet no-start-no-snapshot no-start-worker-running no-start-serial
#   no-start-headroom no-start-two-unlanded hold s4 s5-rebased s5-overlap s6
#   s6-running s6-then-lands s7 awaiting guards third-stage premises
#   frozen-others.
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

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/206-stacked-start.md
card_tag=206-stacked-start
stacked_line='- **Dispatch:** stacked'

validator=""
for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
  if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then validator="$candidate"; break; fi
done
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/user" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"
pc="$root/scripts/phat-controller.sh"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'

# Stand-ins for what a fixture cannot reach: provider windows, spend caps,
# the network and the state-branch snapshot. The p95 headroom rule is real.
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

edit_line() {
  awk -v n="$2" -v t="$3" 'NR == n { $0 = t } { print }' "$1" >"$1.next"
  mv "$1.next" "$1"
}

# A plan line is: file, then a line number to rewrite, `new` to create the
# file with the text, or `stage` to stage the file as it stands.
apply_plan() {
  local plan="$scratch/plans/$1/$2" file line text
  [[ -f "$plan" ]] || return 0
  while IFS=$'\t' read -r file line text; do
    case "$line" in
      new) printf '%s\n' "$text" >"$3/$file" ;;
      stage) git -C "$3" add -- "$file" ;;
      *) edit_line "$3/$file" "$line" "$text" ;;
    esac
  done <"$plan"
}

recorded_files=(head.txt head-new.txt head-staged.txt tail.txt tail-new.txt shared.txt other.txt junk.txt)
copy_tree() {
  local f
  mkdir -p "$2"
  for f in "${recorded_files[@]}"; do
    if [[ -f "$1/$f" ]]; then cp "$1/$f" "$2/$f"; fi
  done
  if ! git -C "$1" status --porcelain=v1 --untracked-files=all >"$2/.status" 2>/dev/null; then
    printf 'MISSING\n' >"$2/.status"
  fi
}
count_lines() { if [[ -f "$1" ]]; then wc -l <"$1" | tr -d ' '; else printf '0\n'; fi; }

# A fake worker records the tree it was started on, makes its planned edits
# in the real run worktree, writes a valid envelope and stays alive until the
# case finishes it. It writes the state the real launcher writes
# (spawn-worker.sh update_stage_worker_pid): worker_pid, worker_dispatch_id
# and current_stage set to the stage it starts.
spawn_worker_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid head n m
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  m="$scratch/marks/$fixture"
  head="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || printf 'MISSING')"
  n=$(( $(count_lines "$m/worker-starts") + 1 ))
  copy_tree "$work_dir" "$m/wstart-$n"
  printf '%s\t%s\t%s\n' "$id" "$head" "$m/wstart-$n" >>"$m/worker-starts"
  apply_plan "$fixture" "$id" "$work_dir"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["fixture"],notes:"fixture worker"}' \
    >"$repo_root/state/envelopes/$id.json"
  sleep 7194 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).worker_pid = $pid
     | (.stages[] | select(.id == $id)).worker_dispatch_id =
         ("worker:" + ((.stages[] | select(.id == $id)).started_at | tostring) + ":" + ($pid | tostring))
     | .current_stage = $id' --arg id "$id" --argjson pid "$pid"
}

# A fake verifier records, append-only, the stage, the HEAD of the tree it
# was given, the base tip at that moment and copies of the files the cases
# read, then waits for its verdict. Where a case asks, the head's verifier
# then writes to the head's worktree, as a verifier at work does.
spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id fixture pid head base n m row_tip
  id="$(basename "$card_path" .md)"
  fixture="$(basename "$repo_root")"
  m="$scratch/marks/$fixture"
  head="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || printf 'MISSING')"
  base="$(git -C "$repo_root" rev-parse dev 2>/dev/null || printf 'MISSING')"
  n=$(( $(count_lines "$m/verifier-starts") + 1 ))
  copy_tree "$work_dir" "$m/vstart-$n"
  row_tip="$(state_json "$repo_root/state/state.yaml" | jq -r --arg id "$id" \
    '[.stages[] | select(.id == $id)][0] | [(.dispatch_base_tip // "-"), (.stacked.rebased_onto // "-")] | join("\t")' \
    2>/dev/null || printf 'MISSING\tMISSING')"
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$head" "$base" "$m/vstart-$n" "$row_tip" >>"$m/verifier-starts"
  if [[ -f "$m/verifier-writes-$id" ]]; then
    printf 'junk from the verifier\n' >"$work_dir/junk.txt"
    edit_line "$work_dir/head.txt" 5 'verifier wrote this'
  fi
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
  m="$scratch/marks/$name"
  fires=0
  pairs=("02-head 03-tail")
  export AUTOMETTA_ESCALATIONS="$scratch/escalations/$name"
  mkdir -p "$repo/stage-cards" "$m" "$scratch/plans/$name" "$AUTOMETTA_ESCALATIONS"
  : >"$m/worker-starts"
  : >"$m/verifier-starts"
  : >"$m/violations"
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
  local cap="${1:-100000000}" spent="${2:-0}"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$state"
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  jq -n --argjson cap "$cap" --argjson spent "$spent" '{version:1,token_cap_total:$cap,tokens_spent:$spent,
    clock_tick_cap:1000,clock_ticks_used:0,idle_ticks_used:0,consecutive_failure_cap:3,consecutive_failures:0,
    wall_clock_cap_seconds:100000,wall_clock_elapsed_seconds:0,halted:false}' >"$repo/state/budget.json"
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
    printf '%s\n' '- **Recovery attempt:** 1' '- **Recovery attempts:** 3'
    for line in "$@"; do printf '%s\n' "$line"; done
    printf '\n## Acceptance criteria\n\n1. Show the result.\n'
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
  for id in "$@"; do
    admit "$id" || fail "setup: ${id} was refused at admission ($(grep -v '^[[:space:]]*$' "$scratch/$name.admit.log" | tail -n 1))"
  done
  validate "after queueing $*"
}
# Admission refused the card and left the queue bytes as they were.
refused() {
  local before after rc=0
  [[ -s "$state" ]] || fail "setup: no queue to compare"
  before="$(shasum -a 256 <"$state")"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" >>"$scratch/$name.admit.log" 2>&1 || rc=$?
  after="$(shasum -a 256 <"$state")"
  [[ "$rc" == 1 && "$after" == "$before" ]]
}

st() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }
row() { state_json "$state" | jq -cS --arg id "$1" '[.stages[] | select(.id == $id)][0]'; }
stages_json() { state_json "$state" | jq -cS '.stages'; }
budget_field() { jq -r --arg k "$1" '.[$k] | if . == null then "" else tostring end' "$repo/state/budget.json"; }
work_of() { worktree_path_for_stage "$repo" "$1"; }
branch_tip() { git -C "$repo" rev-parse -q --verify "refs/heads/$1" 2>/dev/null || true; }
dev_tip() { git -C "$repo" rev-parse dev; }
line_of() { sed -n "${2}p" "$1" 2>/dev/null || true; }
show_line() { git -C "$repo" show "$1:$2" 2>/dev/null | sed -n "${3}p"; }
on_dev() { git -C "$repo" show "dev:$1" 2>/dev/null | grep -Fxq -- "$2"; }
hex40() { [[ "$1" =~ ^[0-9a-f]{40}$ ]]; }
utc_stamp() { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?Z$ ]]; }
note_violation() { printf 'fire %s: %s\n' "$fires" "$1" >>"$m/violations"; }

validate() {
  [[ -n "$validator" ]] || fail "$1: no python with jsonschema and yaml to validate the state"
  "$validator" -I - "$root/schemas/state.yaml.json" "$state" 2>>"$scratch/$name.schema.log" <<'PY' \
    || fail "$1: the state fails schema validation ($(tail -n 1 "$scratch/$name.schema.log"))"
import json, sys, yaml, jsonschema
schema = json.load(open(sys.argv[1]))
errors = list(jsonschema.Draft202012Validator(schema).iter_errors(yaml.safe_load(open(sys.argv[2]))))
for error in errors[:3]:
    print(list(error.path), error.message, file=sys.stderr)
sys.exit(1 if errors else 0)
PY
}

# A stage that is in flight is the current stage or is in flight beside it;
# a stacked dependant is never left in_progress beside some other stage. While
# its head's fix loop is open the tick drives only that loop.
fire_invariants() {
  local pair h t cur
  cur="$(top .current_stage)"
  for pair in "${pairs[@]}"; do
    h="${pair%% *}"
    t="${pair##* }"
    if [[ "$(st "$t" .status)" == in_progress && "$cur" != "$h" && "$cur" != "$t" && "$(st "$h" .fix_loop.state)" != open ]]; then
      note_violation "$t is in_progress while current_stage is ${cur:-null}"
    fi
  done
}

# One fire as production makes it: the locked fire in a subshell with
# errexit live and not under any condition, then the escalation scan and the
# reaper. The state is validated after every fire.
reap_in_fire=true
fire() {
  local rc=0
  fires=$((fires + 1))
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$scratch/$name.tick.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || fail "fire ${fires} exited ${rc} with errexit live, as production fires it"
  validate "straight after fire ${fires}"
  escalations_scan "$repo" >>"$scratch/$name.tick.log" 2>&1 || note_violation "the escalation scan failed"
  if [[ "$reap_in_fire" == true ]]; then sweep_repo_retention "$repo" >>"$scratch/$name.tick.log" 2>&1; fi
  validate "after fire ${fires}, its escalation scan and reaper"
  fire_invariants
}
fires_n() { local i; for (( i = 0; i < $1; i++ )); do fire; done; }
fire_until() {
  local desc="$1" i
  shift
  for i in 1 2 3 4; do
    fire
    if "$@"; then return 0; fi
  done
  fail "setup: $desc"
}
# A transition the card requires within four fires; failing it is a finding,
# not a setup fault.
await() {
  local desc="$1" i
  shift
  for i in 1 2 3 4; do
    fire
    if "$@"; then return 0; fi
  done
  fail "$desc"
}
status_is() { [[ "$(st "$1" .status)" == "$2" ]]; }
has_verifier() { [[ -n "$(st "$1" .verifier_pid)" ]]; }
verifier_starts() { awk -F'\t' -v id="$1" '$1 == id' "$m/verifier-starts" | wc -l | tr -d ' '; }
worker_starts() { awk -F'\t' -v id="$1" '$1 == id' "$m/worker-starts" | wc -l | tr -d ' '; }
verifier_started() { (( $(verifier_starts "$1") > 0 )); }
# Field N of the last start record for a stage: 2 HEAD, 3 base tip, 4 copies,
# 5 the row's dispatch_base_tip and 6 its stacked.rebased_onto at the start.
last_vstart() { awk -F'\t' -v id="$1" -v f="$2" '$1 == id { v = $f } END { print v }' "$m/verifier-starts"; }
last_wstart() { awk -F'\t' -v id="$1" -v f="$2" '$1 == id { v = $f } END { print v }' "$m/worker-starts"; }
escalated() { grep -lFx "stage: \"$1\"" "$AUTOMETTA_ESCALATIONS"/pending/*.md >/dev/null 2>&1; }
refusal_logged() { grep -Eq -- "stacked start $1 \\+ $2 refused: *[^ ]" "$scratch/$name.tick.log"; }
landed_commit() { git -C "$repo" log -1 --format=%H --grep="^$1:" dev 2>/dev/null || true; }
# H's landed commit as the dependency inspector reads it (rebased_tip, else
# commit, else integration.head), only once H is completed, not awaiting and
# that commit is on the base.
head_landed() {
  local tip
  tip="$(state_json "$state" | jq -r --arg id "$1" '[.stages[] | select(.id == $id)][0]
    | select(.status == "completed" and (.integration.state // "") != "awaiting")
    | (.integration.rebased_tip // .commit // .integration.head // empty)')"
  hex40 "$tip" && git -C "$repo" merge-base --is-ancestor "$tip" dev 2>/dev/null && printf '%s\n' "$tip"
}
status_paths() { sed -E 's/^.. //; s/.* -> //' "$1/.status" | grep -vx 'state' | sort | paste -sd, -; }
changed_paths() { git -C "$repo" diff --no-renames --name-only "$1" "$2" | sort | paste -sd, -; }

# Every recorded verifier start of a stacked dependant was on a tree whose
# HEAD holds its head's landed commit; a start with no landed head is false.
# The row read at the start agrees: its dispatch_base_tip is that HEAD, and
# its stacked.rebased_onto is that HEAD or absent.
starts_after_landed_head() {
  local h="$1" t="$2" landed id head base copies tip onto
  landed="$(head_landed "$h" || true)"
  while IFS=$'\t' read -r id head base copies tip onto; do
    [[ "$id" == "$t" ]] || continue
    [[ -n "$landed" ]] || return 1
    git -C "$repo" merge-base --is-ancestor "$landed" "$head" 2>/dev/null || return 1
    [[ "$tip" == "$head" ]] || return 1
    [[ "$onto" == "$head" || "$onto" == - ]] || return 1
  done <"$m/verifier-starts"
  return 0
}
after_case() {
  local pair
  [[ ! -s "$m/violations" ]] || fail "$(head -n 1 "$m/violations")"
  for pair in "${pairs[@]}"; do
    starts_after_landed_head "${pair%% *}" "${pair##* }" \
      || fail "a verifier of ${pair##* } was started on a tree without ${pair%% *}'s landed commit"
  done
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
merge_awaiting() {
  "$pc" merge-awaiting "$repo" "$@" >>"$scratch/$name.controller.log" 2>&1 || true
  validate "after merge-awaiting"
}
requeue() {
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" "$1" >>"$scratch/$name.requeue.log" 2>&1 \
    || fail "setup: $1 could not be requeued"
  validate "after requeue"
}
record_integration() {
  local tip
  tip="$(dev_tip)"
  record_stage_integration "$state" "$1" "$(integration_record "$2" dev "autometta/$1" "$tip" "")"
  state_apply_json "$state" \
    '(.stages[] | select(.id == $id)) |= (.status = "completed" | .commit = $tip | .completed_at = "2026-01-01T00:00:00Z")' \
    --arg id "$1" --arg tip "$tip"
  validate "after recording $1 $2"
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
lands_before() {
  local h t hi ti
  h="$(landed_commit "$1")"
  t="$(landed_commit "$2")"
  [[ -n "$h" && -n "$t" ]] || return 1
  hi="$(landing_index "$h")" || return 1
  ti="$(landing_index "$t")" || return 1
  (( hi < ti ))
}

# ---- Fixtures ----------------------------------------------------------------

head_plan() {
  plan 02-head head.txt 1 'head change' head-new.txt new 'head new file' \
    head-staged.txt new 'head staged file' head-staged.txt stage -
}
tail_plan() { plan 03-tail tail.txt 1 'tail change' tail-new.txt new 'tail new file'; }

# H (serial) and T, which depends on H and declares the given dispatch. A
# case that queues more stages later names their cards in more_cards, so
# that every dispatched card is committed on the base.
more_cards=""
head_card_extra=""
stacked_pair() {
  new_repo "$1"
  card 02-head Codex '- **Dispatch:** serial' ${head_card_extra:+"$head_card_extra"}
  card 03-tail Claude "${2:-$stacked_line}" '- **Depends on:** 02-head'
  if [[ "$more_cards" == *second-pair* ]]; then
    card 04-head2 Codex '- **Dispatch:** serial'
    card 05-tail2 Claude "$stacked_line" '- **Depends on:** 04-head2'
  fi
  if [[ "$more_cards" == *third-stage* ]]; then card 04-other Codex '- **Dispatch:** serial'; fi
  seed "${3:-100000000}" "${4:-0}"
  queue 02-head 03-tail
  head_plan
  tail_plan
}

head_dispatched() {
  fire_until "the head was not dispatched" status_is 02-head in_progress
  hex40 "$(st 02-head .dispatch_base_tip)" || fail "setup: the tick recorded no head dispatch base tip"
}
# H's worktree as git sees it: HEAD, run branch tip, status, index, staged
# and unstaged diffs.
capture_head() {
  local w d="$1"
  w="$(work_of 02-head)"
  mkdir -p "$d"
  git -C "$w" rev-parse HEAD >"$d/head"
  branch_tip autometta/02-head >"$d/branch"
  git -C "$w" status --porcelain=v1 --untracked-files=all >"$d/status"
  git -C "$w" diff --cached --binary >"$d/staged"
  git -C "$w" diff --binary >"$d/unstaged"
  git -C "$w" ls-files -s >"$d/index"
}
# H's worker exits; the next fire reaps it and opens H's verifier.
head_reaped() {
  finish_worker 02-head
  capture_head "$m/head-before"
  fire_until "the head verifier was not dispatched" has_verifier 02-head
}
t_in_flight() { status_is 03-tail in_progress && (( $(worker_starts 03-tail) == 1 )); }
# The start is made in a later fire than the reap that took the snapshot and
# opened H's verifier, within four fires, and leaves current_stage on H.
started() {
  head_dispatched
  head_reaped
  [[ "$(worker_starts 03-tail)" == 0 ]] || fail "T was started in the fire that reaped H's worker"
  await "T is not in_progress within four fires of H's reap (status $(st 03-tail .status), worker starts $(worker_starts 03-tail))" t_in_flight
  [[ "$(top .current_stage)" == 02-head ]] || fail "current_stage is '$(top .current_stage)' after T's worker started, want H"
  cut="$(st 03-tail .stacked.cut_commit)"
  hex40 "$cut" || fail "T records no stacked.cut_commit ($cut)"
}
# T has not started: pending, no worker, no run worktree or branch.
not_started() {
  status_is 03-tail pending || fail "$1: T left pending ($(st 03-tail .status))"
  [[ "$(worker_starts 03-tail)" == 0 ]] || fail "$1: a T worker was started"
  [[ ! -e "$(work_of 03-tail)" ]] || fail "$1: a T run worktree stands"
  [[ -z "$(branch_tip autometta/03-tail)" ]] || fail "$1: a T run branch stands"
}

# T waits on its snapshot after its worker exited: still in flight, nothing
# reserved, stalled, counted or escalated, and no verifier.
waiting_on_snapshot() {
  status_is 03-tail in_progress || fail "$1: T left in_progress while waiting ($(st 03-tail .status))"
  [[ -z "$(st 03-tail .stall_marker)" ]] || fail "$1: T carries a stall marker ($(st 03-tail .stall_marker))"
  [[ "$(verifier_starts 03-tail)" == 0 ]] || fail "$1: a T verifier was started"
  [[ "$(st 03-tail '.verifier_attempts // 0')" == 0 ]] || fail "$1: a T verifier attempt was reserved"
  [[ "$(budget_field consecutive_failures)" == 0 ]] || fail "$1: a failure was counted ($(budget_field consecutive_failures))"
  if escalated 03-tail; then fail "$1: an escalation names T"; fi
  [[ "$(st 03-tail .dispatch_base_tip)" == "$cut" ]] || fail "$1: T left its snapshot before its head landed"
}

# The replayed T reached its verifier: HEAD, run branch and dispatch base
# tip are the base tip L, which holds the landed head and T's own change.
replayed_and_verified() {
  local copies head base
  fire_until "T's verifier was not started after its head landed (T $(st 03-tail .status) $(st 03-tail .stall_marker))" \
    verifier_started 03-tail
  [[ "$(verifier_starts 03-tail)" == 1 ]] || fail "T's verifier was started more than once"
  head="$(last_vstart 03-tail 2)"
  base="$(last_vstart 03-tail 3)"
  copies="$(last_vstart 03-tail 4)"
  hex40 "$head" && [[ "$head" == "$base" ]] || fail "T's verifier was started on ${head}, not on the base tip ${base}"
  git -C "$repo" merge-base --is-ancestor "$(head_landed 02-head)" "$head" || fail "T's verifier HEAD lacks H's landed commit"
  [[ "$(last_vstart 03-tail 5)" == "$base" ]] || fail "T's dispatch_base_tip read at its verifier start is not the base tip it was replayed onto"
  [[ "$(last_vstart 03-tail 6)" == "$base" ]] || fail "stacked.rebased_onto read at T's verifier start is not the base tip ($(last_vstart 03-tail 6))"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$base" ]] || fail "T's dispatch_base_tip is not the base tip it was replayed onto"
  [[ "$(st 03-tail .stacked.rebased_onto)" == "$base" ]] || fail "stacked.rebased_onto is not the base tip ($(st 03-tail .stacked.rebased_onto))"
  [[ "$(branch_tip autometta/03-tail)" == "$base" ]] || fail "T's run branch is not the base tip"
  [[ "$(line_of "$copies/head.txt" 1)" == 'head change' && "$(cat "$copies/head-new.txt" 2>/dev/null)" == 'head new file' ]] \
    || fail "T's verifier saw a tree without H's change"
  [[ "$(line_of "$copies/tail.txt" 1)" == 'tail change' && "$(cat "$copies/tail-new.txt" 2>/dev/null)" == 'tail new file' ]] \
    || fail "T's verifier saw a tree without T's own change"
  [[ "$(status_paths "$copies")" == 'tail-new.txt,tail.txt' ]] \
    || fail "T's replayed tree is not the base plus T's own uncommitted change ($(status_paths "$copies"))"
}
t_lands_after_head() {
  local t
  verdict 03-tail PASS
  fire_until "T's verdict was not consumed" status_is 03-tail completed
  [[ "$(st 03-tail .integration.state)" == merged ]] || fail "T did not land ($(st 03-tail .integration.state))"
  lands_before 02-head 03-tail || fail "T did not land after H"
  t="$(landed_commit 03-tail)"
  [[ "$(changed_paths "$t^" "$t")" == 'tail-new.txt,tail.txt' ]] || fail "T's landed commit changes more than T's files ($(changed_paths "$t^" "$t"))"
  status_is 02-head completed || fail "H is not completed"
}

# H fails after T's worker has exited `pass`: T is held, its work pinned.
held_after_head_failed() {
  local wip wip_commit
  fire_until "T was not returned to pending after its head failed ($(st 03-tail .status))" status_is 03-tail pending
  [[ -z "$(top .current_stage)" ]] || fail "current_stage is $(top .current_stage) after T was held"
  [[ "$(st 03-tail .stacked.result)" == head-failed ]] || fail "stacked.result is '$(st 03-tail .stacked.result)', want head-failed"
  [[ "$(st 03-tail .stacked.head)" == 02-head && "$(st 03-tail .stacked.cut_commit)" == "$cut" ]] \
    || fail "the stacked record did not stay on the held row"
  wip="$(st 03-tail .wip_branch)"
  wip_commit="$(st 03-tail .wip_commit)"
  [[ "$wip" =~ ^wip/03-tail-attempt-[1-9][0-9]*$ ]] || fail "T's work is not pinned on a wip ref ($wip)"
  hex40 "$wip_commit" && [[ "$(branch_tip "$wip")" == "$wip_commit" ]] || fail "the wip ref does not hold the recorded wip_commit"
  git -C "$repo" merge-base --is-ancestor "$cut" "$wip_commit" || fail "the pinned work does not sit on the snapshot"
  [[ "$(changed_paths "$cut" "$wip_commit")" == 'tail-new.txt,tail.txt' ]] \
    || fail "the pinned range cut..wip is not T's own change ($(changed_paths "$cut" "$wip_commit"))"
  [[ "$(show_line "$wip_commit" head.txt 1)" == 'head change' ]] || fail "the pinned tree does not hold H's failed work"
  [[ "$(show_line "$wip_commit" tail.txt 1)" == 'tail change' && "$(show_line "$wip_commit" tail-new.txt 1)" == 'tail new file' ]] \
    || fail "the pinned commit does not hold T's content"
  [[ "$(st 03-tail '.integration // empty')" == "" ]] || fail "the held T carries an integration record"
  [[ "$(budget_field consecutive_failures)" == 1 ]] || fail "consecutive_failures is $(budget_field consecutive_failures), want 1 (H's)"
  [[ "$(top .stacked_disabled.run_id)" == "$(st 03-tail .run_id)" && -n "$(st 03-tail .run_id)" ]] \
    || fail "stacked_disabled.run_id is not T's run ($(top .stacked_disabled.run_id))"
  [[ "$(top .stacked_disabled.stage)" == 03-tail && "$(top .stacked_disabled.reason)" == head-failed ]] \
    || fail "stacked_disabled does not name T and head-failed"
  utc_stamp "$(top .stacked_disabled.at)" || fail "stacked_disabled.at is not a UTC timestamp"
  [[ "$(verifier_starts 03-tail)" == 0 ]] || fail "a T verifier was started after its head failed"
  if escalated 03-tail; then fail "the held T wrote an escalation of its own"; fi
}
base_stays_put() {
  local before
  before="$(dev_tip)"
  fires_n 4
  [[ "$(dev_tip)" == "$before" ]] || fail "the base moved after H failed"
  status_is 03-tail pending || fail "the held T left pending ($(st 03-tail .status))"
  [[ "$(verifier_starts 03-tail)" == 0 && "$(worker_starts 03-tail)" == 1 ]] || fail "the held T was started or verified again"
  if on_dev head.txt 'head change'; then fail "H's failed work reached the base"; fi
}
s6_flow() {
  stacked_pair "$1"
  started
  finish_worker 03-tail
  verdict 02-head FAIL
  fire_until "the head verdict was not consumed" status_is 02-head verifier_failed
  held_after_head_failed
}

# After the cut the base moves on two files T also changed; H lands.
s5_overlap_flow() {
  stacked_pair "$1"
  plan 03-tail tail.txt 1 'tail change' other.txt 9 'other by the tail' tail-new.txt new 'tail new file'
  started
  move_dev tail.txt 5 'tail by the head after the cut'
  move_dev other.txt 1 'other by the head after the cut'
  finish_worker 03-tail
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: H did not land"
  fire_until "T was not stalled after its head landed ($(st 03-tail .status))" status_is 03-tail stalled
}

# H passes but waits for integration behind a base change to its file; T's
# worker has exited.
awaiting_hold_flow() {
  stacked_pair "$1"
  started
  finish_worker 03-tail
  move_dev head.txt 9 'dev moved the head file'
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  [[ "$(st 02-head .integration.state)" == awaiting ]] || fail "setup: H did not end awaiting integration"
}

decision_for() {
  local out="$scratch/$name.decision.json"
  mkdir -p "$repo/state/uat/$1"
  printf 'Fixture evidence for %s.\n' "$1" >"$repo/state/uat/$1/index.md"
  if ! "$pc" recovery-plan "$repo" "$1" 2>/dev/null \
      | jq --arg e "state/uat/$1/index.md" '.route="evidence" | .diagnosis="Fixture diagnosis" | .evidence=$e' >"$out" 2>/dev/null \
      || [[ ! -s "$out" ]]; then
    jq -n --arg e "state/uat/$1/index.md" '{route:"evidence",diagnosis:"Fixture diagnosis",evidence:$e}' >"$out"
  fi
  printf '%s\n' "$out"
}
# T's worktree as the verbs may not change it: HEAD, status and state link.
t_tree() {
  local w
  w="$(work_of 03-tail)"
  printf '%s|%s|%s|%s\n' "$(git -C "$w" rev-parse HEAD 2>/dev/null)" "$(branch_tip autometta/03-tail)" \
    "$(git -C "$w" status --porcelain=v1 --untracked-files=all 2>/dev/null | paste -sd, -)" "$(readlink "$w/state" 2>/dev/null)"
}
# A controller verb is refused for T on its snapshot: non-zero, and T's row,
# worktree, branch and state link and the current stage unchanged.
verb_refused() {
  local label="$1" before current tree rc=0
  shift
  before="$(row 03-tail)"
  current="$(top .current_stage)"
  tree="$(t_tree)"
  [[ -n "$before" && "$before" != null ]] || fail "setup: no T row"
  [[ "$tree" =~ ^[0-9a-f]{40}\|[0-9a-f]{40}\|.*\|.+$ ]] || fail "setup: T has no worktree, branch or state link ($tree)"
  "$@" >>"$scratch/$name.controller.log" 2>&1 || rc=$?
  (( rc != 0 )) || fail "$label exited 0 for T on its snapshot"
  [[ "$(row 03-tail)" == "$before" ]] || fail "$label changed T's row"
  [[ "$(t_tree)" == "$tree" ]] || fail "$label changed T's worktree, branch or state link"
  [[ "$(top .current_stage)" == "$current" ]] || fail "$label changed the current stage"
}

# ---- Cases -------------------------------------------------------------------

case_adm_ok() {
  new_repo adm-ok
  card 02-head Codex '- **Dispatch:** serial'
  card 03-tail Claude "$stacked_line" '- **Depends on:** 02-head'
  seed
  queue 02-head
  admit 03-tail || fail "a stacked card with a Depends on line was refused at admission"
  [[ "$(st 03-tail .dispatch)" == stacked ]] || fail "the admitted row does not record dispatch stacked"
  [[ "$(st 03-tail '.depends_on | join(",")')" == 02-head ]] || fail "the admitted row lost its prerequisite"
  validate "stacked row admitted"
}

case_adm_no_dep() {
  new_repo adm-no-dep
  card 02-head Codex '- **Dispatch:** serial'
  card 03-tail Claude "$stacked_line"
  seed
  queue 02-head
  refused 03-tail || fail "a stacked card without a Depends on line was admitted, changed the queue or did not exit 1"
  card 03-claims Claude "$stacked_line" '- **Path claims:** tail.txt'
  refused 03-claims || fail "a stacked card with path claims and no Depends on line was admitted, changed the queue or did not exit 1"
}

case_adm_values() {
  new_repo adm-values
  card 02-head Codex '- **Dispatch:** serial'
  card 03-serial Claude '- **Dispatch:** serial' '- **Depends on:** 02-head'
  card 03-pipeline Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 02-head'
  card 03-upper Claude '- **Dispatch:** Stacked' '- **Depends on:** 02-head'
  card 03-other Claude '- **Dispatch:** stack' '- **Depends on:** 02-head'
  seed
  queue 02-head
  admit 03-serial || fail "a serial dependency card was refused"
  [[ "$(st 03-serial .dispatch)" == serial ]] || fail "the serial row does not record dispatch serial"
  admit 03-pipeline || fail "a pipeline dependency card with claims was refused"
  [[ "$(st 03-pipeline .dispatch)" == pipeline ]] || fail "the pipeline row does not record dispatch pipeline"
  refused 03-upper || fail "Dispatch value Stacked was admitted or changed the queue"
  refused 03-other || fail "Dispatch value stack was admitted or changed the queue"
  validate "values admitted"
}

case_start() {
  local tw hw
  stacked_pair start
  started
  tw="$(work_of 03-tail)"
  hw="$(work_of 02-head)"
  [[ "$(top .current_stage)" == 02-head ]] || fail "current_stage is $(top .current_stage), want H"
  [[ "$(st 03-tail .stacked.head)" == 02-head ]] || fail "stacked.head is '$(st 03-tail .stacked.head)'"
  [[ "$(git -C "$repo" rev-parse -q --verify "$cut^{commit}")" == "$cut" ]] || fail "cut_commit does not resolve"
  hex40 "$(st 03-tail .stacked.cut_tree)" && [[ "$(git -C "$repo" rev-parse "$cut^{tree}")" == "$(st 03-tail .stacked.cut_tree)" ]] \
    || fail "cut_tree is not the tree of cut_commit"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$cut" ]] || fail "dispatch_base_tip is not cut_commit"
  [[ "$(st 02-head .stack_snapshot)" == "$cut" ]] || fail "H's stack_snapshot is not T's cut_commit"
  [[ "$(git -C "$repo" rev-parse -q --verify refs/autometta/stacked/02-head)" == "$cut" ]] \
    || fail "refs/autometta/stacked/02-head does not hold the snapshot"
  [[ "$(git -C "$repo" rev-parse "$cut^")" == "$(st 02-head .dispatch_base_tip)" ]] || fail "the snapshot's parent is not H's HEAD"
  [[ "$(show_line "$cut" head.txt 1)" == 'head change' && "$(show_line "$cut" head-new.txt 1)" == 'head new file' \
     && "$(show_line "$cut" head-staged.txt 1)" == 'head staged file' ]] || fail "the snapshot lacks H's tracked, staged or untracked work"
  if git -C "$repo" ls-tree -r --name-only "$cut" | grep -Eq '^state(/|$)'; then fail "the snapshot holds the state link"; fi
  [[ "$(git -C "$tw" rev-parse HEAD)" == "$cut" && "$(branch_tip autometta/03-tail)" == "$cut" ]] || fail "T's worktree or branch is not cut from the snapshot"
  [[ "$(last_wstart 03-tail 2)" == "$cut" ]] || fail "T's worker was started on $(last_wstart 03-tail 2), not the snapshot"
  [[ "$(line_of "$tw/head.txt" 1)" == 'head change' && "$(cat "$tw/head-new.txt" 2>/dev/null)" == 'head new file' ]] \
    || fail "T's worktree does not hold H's file and H's untracked file"
  [[ -s "$m/head-before/staged" && -s "$m/head-before/status" ]] || fail "setup: H had no staged change or status to compare"
  capture_head "$m/head-after"
  [[ "$(cat "$m/head-before/head")" == "$(st 02-head .dispatch_base_tip)" && "$(cat "$m/head-before/branch")" == "$(st 02-head .dispatch_base_tip)" ]] \
    || fail "setup: H's HEAD and branch were not its dispatch base tip"
  local f
  for f in head branch status staged unstaged index; do
    cmp -s "$m/head-before/$f" "$m/head-after/$f" || fail "taking the snapshot changed H's ${f}"
  done
  validate "T started"
}

case_start_quiet() {
  local tw
  stacked_pair start-quiet
  : >"$m/verifier-writes-02-head"
  head_dispatched
  head_reaped
  [[ -f "$(work_of 02-head)/junk.txt" && "$(line_of "$(work_of 02-head)/head.txt" 5)" == 'verifier wrote this' ]] \
    || fail "setup: H's verifier did not write to H's worktree"
  [[ "$(worker_starts 03-tail)" == 0 ]] || fail "T was started in the fire that reaped H's worker"
  await "T is not in_progress within four fires of H's reap (status $(st 03-tail .status))" t_in_flight
  [[ "$(top .current_stage)" == 02-head ]] || fail "current_stage is '$(top .current_stage)' after T's worker started, want H"
  cut="$(st 03-tail .stacked.cut_commit)"
  hex40 "$cut" || fail "T records no stacked.cut_commit"
  tw="$(work_of 03-tail)"
  if git -C "$repo" ls-tree -r --name-only "$cut" | grep -Fxq junk.txt; then fail "the cut holds a file H's verifier wrote"; fi
  [[ "$(show_line "$cut" head.txt 5)" == 'head 5' && "$(show_line "$cut" head.txt 1)" == 'head change' ]] \
    || fail "the cut holds H's verifier's change, or lacks H's own"
  [[ ! -e "$tw/junk.txt" && "$(line_of "$tw/head.txt" 5)" == 'head 5' ]] || fail "T's worktree holds what H's verifier wrote"
  [[ "$(git -C "$repo" rev-parse "$cut^{tree}")" == "$(st 03-tail .stacked.cut_tree)" ]] || fail "cut_tree is not the snapshot's tree"
  [[ "$(st 02-head .stack_snapshot)" == "$cut" ]] || fail "H's stack_snapshot is not T's cut_commit"
}

case_no_start_no_snapshot() {
  local before
  new_repo no-start-no-snapshot
  card 02-head Codex '- **Dispatch:** serial'
  card 03-tail Claude "$stacked_line" '- **Depends on:** 02-head'
  seed
  queue 02-head
  head_plan
  tail_plan
  head_dispatched
  head_reaped
  queue 03-tail
  before="$(row 02-head)"
  fires_n 3
  not_started "queued after H's reap"
  [[ -z "$(st 02-head .stack_snapshot)" ]] || fail "a snapshot was taken after H's verifier had started"
  [[ "$(row 02-head)" == "$before" ]] || fail "a refused start changed H's row"
  refusal_logged 02-head 03-tail || fail "no refusal line for a start with no snapshot"
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  fire_until "T was not dispatched once H had landed" status_is 03-tail in_progress
  [[ "$(st 03-tail '.stacked // empty')" == "" ]] || fail "T dispatched after H landed carries a stacked record"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$(dev_tip)" && "$(last_wstart 03-tail 2)" == "$(dev_tip)" ]] \
    || fail "T was not dispatched from the base"
}

case_no_start_worker_running() {
  stacked_pair no-start-worker-running
  head_dispatched
  fires_n 2
  not_started "H's worker still running"
  head_reaped
  await "T did not start once H's worker had exited and its verifier opened ($(st 03-tail .status))" t_in_flight
  [[ "$(st 03-tail .stacked.head)" == 02-head ]] || fail "T started without a stacked record naming H"
}

case_no_start_serial() {
  stacked_pair no-start-serial '- **Dispatch:** serial'
  head_dispatched
  head_reaped
  fires_n 3
  not_started "T declares serial"
  [[ -z "$(st 02-head .stack_snapshot)" ]] || fail "a snapshot was taken for a serial dependant"
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  fire_until "the serial T was not dispatched once H had landed" status_is 03-tail in_progress
  [[ "$(last_wstart 03-tail 2)" == "$(dev_tip)" ]] || fail "the serial T was not dispatched from the base"
}

case_no_start_headroom() {
  local before
  stacked_pair no-start-headroom '' 1000 801
  head_dispatched
  head_reaped
  [[ "$(jq -cs '[.[] | select(((.total_tokens // 0) + (.input_tokens // 0) + (.output_tokens // 0)) > 0) | .total_tokens]' \
        "$repo/state/cost-log.jsonl")" == '[100,100,100]' ]] || fail "setup: the cost log no longer gives a p95 of 100"
  [[ "$(budget_field tokens_spent)" == 801 && "$(budget_field token_cap_total)" == 1000 ]] || fail "setup: headroom is not 199"
  before="$(stages_json)"
  fires_n 2
  not_started "headroom 199 below twice p95"
  [[ "$(stages_json)" == "$before" ]] || fail "a refused start changed a stage"
  refusal_logged 02-head 03-tail || fail "no refusal line for a start without headroom"
  jq '.tokens_spent = 800' "$repo/state/budget.json" >"$repo/state/budget.json.next"
  mv "$repo/state/budget.json.next" "$repo/state/budget.json"
  await "T did not start once headroom reached twice p95 ($(st 03-tail .status))" t_in_flight
}

case_no_start_two_unlanded() {
  local before
  new_repo no-start-two-unlanded
  card 01-other Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** serial'
  card 03-tail Claude "$stacked_line" '- **Depends on:** 02-head, 01-other'
  seed
  queue 01-other 02-head 03-tail
  record_integration 01-other awaiting
  head_plan
  tail_plan
  head_dispatched
  head_reaped
  [[ "$(st 01-other .integration.state)" == awaiting ]] || fail "setup: the second prerequisite no longer awaits integration"
  before="$(stages_json)"
  fires_n 2
  [[ "$(st 01-other .integration.state)" == awaiting ]] || fail "setup: the second prerequisite stopped awaiting during the refusal fires"
  not_started "a second prerequisite has not landed"
  [[ "$(stages_json)" == "$before" ]] || fail "a refused start changed a stage"
  refusal_logged 02-head 03-tail || fail "no refusal line for a start with two unlanded prerequisites"
  record_integration 01-other merged
  await "T did not start once H was its only unlanded prerequisite ($(st 03-tail .status))" t_in_flight
}

case_hold() {
  local i
  stacked_pair hold
  started
  finish_worker 03-tail
  for i in 1 2 3 4; do
    fire
    waiting_on_snapshot "hold fire $i"
    [[ "$(top .current_stage)" == 02-head ]] || fail "hold fire $i: current_stage is $(top .current_stage), want H"
  done
}

case_s4() {
  stacked_pair s4
  started
  finish_worker 03-tail
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: H did not land"
  replayed_and_verified
  [[ "$(st 03-tail .stacked.result)" == landed-as-cut ]] || fail "stacked.result is '$(st 03-tail .stacked.result)', want landed-as-cut"
  t_lands_after_head
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' || fail "the base lacks a landed change"
  validate "both landed"
}

# H's verifier fails one criterion as an implementation defect; the tick's
# fix loop sends H a fixer, which changes H's tree after the cut, and the
# fresh verifier passes.
head_fixed_after_the_cut() {
  mkdir -p "$scratch/bin-$name"
  cat >"$scratch/bin-$name/op-fetch" <<'STUB'
#!/usr/bin/env bash
dir="" previous=""
for a in "$@"; do [[ "$previous" == "-C" ]] && dir="$a"; previous="$a"; done
awk 'NR == 3 { $0 = "other changed by H after the cut" } { print }' "$dir/other.txt" >"$dir/other.txt.next"
mv "$dir/other.txt.next" "$dir/other.txt"
jq -n --argjson r "$AUTOMETTA_FIX_ROUND" --arg c "$AUTOMETTA_FIX_START" \
  '{stage_id:"02-head",round:$r,fixer_identity:"Codex Fixture <codex-fixture@local>",started_from:$c,status:"fixed",
    criteria:[{criterion:"1",red:{command:"cat other.txt",observed:"wrong"},defect_class:"fixture",swept:[],
      sweep_note:"one member",green:{command:"cat other.txt",observed:"right"}}]}' >"$FIXTURE_REPO/state/fixers/02-head.json"
STUB
  chmod +x "$scratch/bin-$name/op-fetch"
  export PATH="$scratch/bin-$name:$PATH" FIXTURE_REPO="$repo"
  mkdir -p "$repo/state/fixers"
  jq -n '{stage_id:"02-head",overall:"FAIL",headline:"fixture 02-head",criteria:[{id:1,name:"criterion 1",verdict:"FAIL",
    evidence:"fixture finding",failure_class:"implementation",defect_class:"fixture defect",breaks:"criterion 1"}]}' \
    >"$repo/state/verifiers/02-head.json"
  stop_pid "$(st 02-head .verifier_pid)"
  fire_until "the head's fixer round was not collected" eval '[[ -n "$(st 02-head .reassessment.candidate)" ]]'
  fire_until "the head's fresh verifier was not started after its fixer" eval '(( $(verifier_starts 02-head) == 2 ))'
  jq -n '{stage_id:"02-head",overall:"PASS",headline:"fixture 02-head",criteria:[]}' >"$repo/state/verifiers/02-head.json"
  stop_pid "$(st 02-head .verifier_pid)"
}

case_s5_rebased() {
  head_card_extra='- **Loop allowance:** 1000000'
  stacked_pair s5-rebased
  started
  finish_worker 03-tail
  head_fixed_after_the_cut
  fire_until "the head verdict was not consumed" status_is 02-head completed
  [[ "$(st 02-head .integration.state)" == merged ]] && on_dev other.txt 'other changed by H after the cut' \
    || fail "setup: H did not land with its final content"
  replayed_and_verified
  [[ "$(line_of "$(last_vstart 03-tail 4)/other.txt" 3)" == 'other changed by H after the cut' ]] \
    || fail "T's verifier did not see H's final content"
  [[ "$(st 03-tail .stacked.result)" == rebased ]] || fail "stacked.result is '$(st 03-tail .stacked.result)', want rebased"
  t_lands_after_head
}

case_s5_overlap() {
  local wip_commit
  s5_overlap_flow s5-overlap
  [[ "$(st 03-tail .stall_marker)" == 'stacked-rebase-overlap:other.txt' ]] \
    || fail "stall marker is '$(st 03-tail .stall_marker)', want stacked-rebase-overlap:other.txt"
  [[ "$(verifier_starts 03-tail)" == 0 ]] || fail "an overlapping T reached its verifier"
  [[ -z "$(top .current_stage)" ]] || fail "current_stage is $(top .current_stage) after the stall"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$cut" ]] || fail "the stalled T's tree was not put back on its snapshot"
  wip_commit="$(st 03-tail .wip_commit)"
  [[ "$(st 03-tail .wip_branch)" =~ ^wip/03-tail-attempt-[1-9][0-9]*$ ]] && hex40 "$wip_commit" \
    && [[ "$(branch_tip "$(st 03-tail .wip_branch)")" == "$wip_commit" ]] || fail "T's work is not pinned on its wip ref"
  git -C "$repo" merge-base --is-ancestor "$cut" "$wip_commit" || fail "the pinned work does not sit on the snapshot"
  [[ "$(changed_paths "$cut" "$wip_commit")" == 'other.txt,tail-new.txt,tail.txt' ]] \
    || fail "the pinned work is not T's own change ($(changed_paths "$cut" "$wip_commit"))"
  [[ "$(show_line "$wip_commit" tail.txt 1)" == 'tail change' && "$(show_line "$wip_commit" tail.txt 5)" == 'tail 5' \
     && "$(show_line "$wip_commit" other.txt 9)" == 'other by the tail' && "$(show_line "$wip_commit" other.txt 1)" == 'other 1' \
     && "$(show_line "$wip_commit" tail-new.txt 1)" == 'tail new file' ]] \
    || fail "the pinned tree is not T's content as it was before the replay"
  [[ "$(budget_field consecutive_failures)" == 0 ]] || fail "the stacked stall counted a failure"
  [[ "$(budget_field halted)" == false ]] || fail "the stacked stall halted the repo ($(budget_field halt_reason))"
  [[ "$(st 03-tail .stacked.result)" == rebase-stalled ]] || fail "stacked.result is '$(st 03-tail .stacked.result)'"
  [[ "$(top .stacked_disabled.run_id)" == "$(st 03-tail .run_id)" && -n "$(st 03-tail .run_id)" ]] \
    || fail "stacked_disabled.run_id is not T's run"
  [[ "$(top .stacked_disabled.stage)" == 03-tail && "$(top .stacked_disabled.reason)" == rebase-stalled ]] \
    || fail "stacked_disabled does not name T and rebase-stalled"
  [[ "$(st 03-tail '.integration // empty')" == "" ]] || fail "the stalled T carries an integration record"
  utc_stamp "$(top .stacked_disabled.at)" || fail "stacked_disabled.at is not a UTC timestamp"
  escalated 03-tail || fail "the stacked stall wrote no stalled-stage escalation"
  if on_dev tail.txt 'tail change'; then fail "an overlapping T reached the base"; fi
}

case_s6() {
  s6_flow s6
  base_stays_put
}

case_s6_running() {
  stacked_pair s6-running
  started
  verdict 02-head FAIL
  fire_until "the head verdict was not consumed" status_is 02-head verifier_failed
  [[ "$(top .current_stage)" == 03-tail ]] || fail "T did not become current when H's FAIL was consumed ($(top .current_stage))"
  kill -0 "$(st 03-tail .worker_pid)" 2>/dev/null || fail "setup: T's worker is not running"
  [[ "$(top .stacked_disabled.run_id)" == "$(st 03-tail .run_id)" && -n "$(st 03-tail .run_id)" ]] \
    || fail "stacked_disabled was not written when H's FAIL was consumed"
  fires_n 2
  status_is 03-tail in_progress && [[ "$(top .current_stage)" == 03-tail ]] || fail "T with a running worker left in_progress or current"
  [[ "$(verifier_starts 03-tail)" == 0 ]] || fail "a T verifier was started while its worker ran"
  finish_worker 03-tail
  held_after_head_failed
  base_stays_put
}

case_s6_then_lands() {
  local cut_before
  s6_flow s6-then-lands
  cut_before="$cut"
  requeue 02-head
  fire_until "the requeued head was not dispatched" status_is 02-head in_progress
  head_reaped
  fires_n 3
  status_is 03-tail pending && [[ "$(worker_starts 03-tail)" == 1 ]] || fail "T was started stacked again in a disabled run"
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: the requeued H did not land"
  fire_until "T was not dispatched once H had landed" status_is 03-tail in_progress
  [[ "$(worker_starts 03-tail)" == 2 && "$(last_wstart 03-tail 2)" == "$(dev_tip)" ]] || fail "T was not dispatched from the base"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$(dev_tip)" ]] || fail "T's dispatch_base_tip is not the base"
  [[ "$(st 03-tail '.stacked.cut_commit // empty')" == "" || "$(st 03-tail .stacked.cut_commit)" == "$cut_before" ]] \
    || fail "T was given a new stacked record"
  [[ "$(st 03-tail .dispatch_base_tip)" != "$(st 03-tail '.stacked.cut_commit // empty')" ]] || fail "T was dispatched on its snapshot"
  finish_worker 03-tail
  fire_until "T's verifier was not started" verifier_started 03-tail
  t_lands_after_head
}

second_pair() {
  plan 04-head2 shared.txt 1 'head2 change'
  plan 05-tail2 shared.txt 9 'tail2 change'
  queue 04-head2 05-tail2
  pairs+=("04-head2 05-tail2")
}
head2_verifying() {
  fire_until "the second head was not dispatched" status_is 04-head2 in_progress
  finish_worker 04-head2
  fire_until "the second head's verifier was not dispatched" has_verifier 04-head2
}
set_run_id() {
  state_apply_json "$state" '(.stages[] | select(.id == $id)).run_id = $run' --arg id "$1" --arg run "$2"
  validate "after setting the run of $1"
}
# After a trigger has disabled T's run: a pair in that run is not started
# stacked; the same pair under a later run is. The later run is a literal id
# no clock can mint today, so it differs from the disabled run for certain.
s7_both_directions() {
  local disabled
  disabled="$(top .stacked_disabled.run_id)"
  [[ "$disabled" =~ ^run-[0-9]{8}-[0-9]{6}$ && "$disabled" == "$(st 03-tail .run_id)" ]] || fail "$1: stacked_disabled does not hold T's run"
  second_pair
  set_run_id 04-head2 "$disabled"
  set_run_id 05-tail2 "$disabled"
  head2_verifying
  fires_n 3
  status_is 05-tail2 pending && [[ "$(worker_starts 05-tail2)" == 0 && ! -e "$(work_of 05-tail2)" ]] \
    || fail "$1: a stacked start was made in a run whose stacked starts are disabled"
  refusal_logged 04-head2 05-tail2 || fail "$1: no refusal line for a stacked start in a disabled run"
  set_run_id 05-tail2 run-20991231-235959
  await "$1: the pair under a later run_id did not start stacked ($(st 05-tail2 .status))" status_is 05-tail2 in_progress
  [[ "$(st 05-tail2 .stacked.head)" == 04-head2 && "$(top .current_stage)" == 04-head2 ]] \
    || fail "$1: the later-run pair did not start stacked behind its head"
}
case_s7() {
  more_cards=second-pair
  s6_flow s7-after-head-failed
  s7_both_directions "after a head failure"
  after_case
  s5_overlap_flow s7-after-stall
  s7_both_directions "after a stacked stall"
}

case_awaiting() {
  local i
  awaiting_hold_flow awaiting
  for i in 1 2 3 4; do
    fire
    waiting_on_snapshot "awaiting fire $i"
    [[ "$(top .current_stage)" == 03-tail ]] || fail "awaiting fire $i: current_stage is '$(top .current_stage)', want T"
  done
  merge_awaiting 02-head
  [[ "$(st 02-head .integration.state)" == merged ]] || fail "setup: merge-awaiting did not land H"
  replayed_and_verified
  [[ "$(line_of "$(last_vstart 03-tail 4)/head.txt" 9)" == 'dev moved the head file' ]] || fail "T's verifier did not see the moved base"
  t_lands_after_head
}

case_guards() {
  local dev_before decision
  awaiting_hold_flow guards-awaiting
  fire
  waiting_on_snapshot "guards setup"
  verb_refused resume-to-verifier "$pc" resume-to-verifier "$repo" 03-tail
  decision="$(decision_for 03-tail)"
  verb_refused reassess "$pc" reassess "$repo" 03-tail "$decision"
  dev_before="$(dev_tip)"
  verb_refused merge-awaiting "$pc" merge-awaiting "$repo" 03-tail
  [[ "$(dev_tip)" == "$dev_before" ]] || fail "merge-awaiting named for T moved the base"
  fires_n 2
  [[ "$(verifier_starts 03-tail)" == 0 ]] || fail "T reached its verifier after a refused verb"
  after_case
  reap_in_fire=false
  s5_overlap_flow guards-stalled
  [[ -d "$(work_of 03-tail)" && -n "$(branch_tip autometta/03-tail)" && -f "$repo/state/envelopes/03-tail.json" ]] \
    || fail "setup: the stalled T's worktree, branch or envelope is gone"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$cut" ]] || fail "setup: the stalled T is not on its snapshot"
  verb_refused resume-to-verifier "$pc" resume-to-verifier "$repo" 03-tail
  fire
  [[ "$(verifier_starts 03-tail)" == 0 ]] || fail "the stalled T reached its verifier after resume-to-verifier"
  decision="$(decision_for 03-tail)"
  verb_refused reassess "$pc" reassess "$repo" 03-tail "$decision"
  requeue 03-tail
  status_is 03-tail pending || fail "the requeued T is not pending ($(st 03-tail .status))"
  [[ "$(st 03-tail .dispatch_base_tip)" != "$(st 03-tail '.stacked.cut_commit // empty')" \
     || -z "$(st 03-tail '.stacked.cut_commit // empty')" ]] || fail "the requeue left T on its snapshot"
  fire_until "the requeued T was not dispatched" status_is 03-tail in_progress
  hex40 "$(st 03-tail .dispatch_base_tip)" && [[ "$(st 03-tail .dispatch_base_tip)" == "$(dev_tip)" ]] \
    || fail "the requeued T was not dispatched from the base tip"
  [[ "$(st 03-tail .dispatch_base_tip)" != "$cut" && "$(last_wstart 03-tail 2)" == "$(dev_tip)" ]] \
    || fail "the requeued T was dispatched on its old cut"
}

# A PASS artefact appears by hand for T on its snapshot, with T's worker
# exited and H's verifier open, recorded where a verifier records it. It is
# never consumed into a landing.
inject_pass() {
  jq -n --arg id 03-tail '{stage_id:$id,overall:"PASS",headline:"injected",criteria:[]}' >"$repo/state/verifiers/03-tail.json"
  state_apply_json "$state" '(.stages[] | select(.id == "03-tail")).verifier_artefact = "state/verifiers/03-tail.json"'
}
case_injected_pass() {
  local before
  stacked_pair injected-pass
  started
  finish_worker 03-tail
  fire
  before="$(dev_tip)"
  inject_pass
  fires_n 4
  [[ "$(st 03-tail .status)" != completed ]] || fail "an injected PASS completed T on its snapshot"
  [[ "$(st 03-tail '.integration // empty')" == "" ]] || fail "an injected PASS gave T an integration record"
  [[ "$(dev_tip)" == "$before" ]] || fail "an injected PASS moved the base"
  if on_dev tail.txt 'tail change'; then fail "T's change reached the base"; fi
  status_is 02-head in_progress && has_verifier 02-head || fail "setup: H's verifier is no longer open"
}

case_third_stage() {
  more_cards=third-stage
  stacked_pair third-stage
  plan 04-other other.txt 5 'other change'
  queue 04-other
  started
  verdict 02-head PASS
  fire_until "the head verdict was not consumed" status_is 02-head completed
  [[ "$(top .current_stage)" == 03-tail ]] || fail "T did not become current when H landed ($(top .current_stage))"
  fires_n 2
  status_is 04-other pending && [[ "$(worker_starts 04-other)" == 0 ]] || fail "U was dispatched while T was in flight"
  finish_worker 03-tail
  replayed_and_verified
  [[ "$(worker_starts 04-other)" == 0 ]] || fail "U was dispatched while T was in flight"
  t_lands_after_head
  fire_until "U was not dispatched after T landed" status_is 04-other in_progress
}

# The same recorders against today's pipeline tail: they trip when a tail's
# verifier starts before its head has landed, the predicate behind the
# per-case check reads false there, and the verbs guards calls accept the
# same shapes for a stage that is not on a snapshot.
pipeline_pair() {
  new_repo "$1"
  card 01-parent Claude '- **Dispatch:** serial'
  card 02-head Codex '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  card 03-tail Claude '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01-parent'
  seed
  queue 01-parent 02-head 03-tail
  record_integration 01-parent merged
  plan 02-head head.txt 1 'head change'
  if [[ "${2:-}" == overlapping ]]; then
    plan 03-tail tail.txt 1 'tail change' head.txt 9 'head line by the tail'
  else
    plan 03-tail tail.txt 1 'tail change'
  fi
  head_dispatched
  head_reaped
  fire
  status_is 03-tail in_progress || fail "premise setup: the pipeline pair did not form"
  finish_worker 03-tail
}
errexit_probe() { false; : >"$scratch/probe-ran-on"; }
case_premises() {
  local rc=0
  set +e
  ( set -e; errexit_probe )
  rc=$?
  set -e
  (( rc != 0 )) && [[ ! -e "$scratch/probe-ran-on" ]] || fail "premise: errexit is not live inside a fire"
  pipeline_pair premise-failed-head
  verdict 02-head FAIL
  fire_until "premise: the failed head's verdict was not consumed" status_is 02-head verifier_failed
  fire_until "premise: a failed head did not release its pipeline tail to a verifier" verifier_started 03-tail
  if starts_after_landed_head 02-head 03-tail; then fail "premise: the per-case check passed a tail verified without its head"; fi
  pipeline_pair premise-awaiting-head
  move_dev head.txt 1 'dev rewrote the head line'
  verdict 02-head PASS
  fire_until "premise: the head verdict was not consumed" status_is 02-head completed
  [[ "$(st 02-head .integration.state)" == awaiting && "$(top .current_stage)" == 03-tail ]] \
    || fail "premise setup: the head is not awaiting with the tail current"
  "$pc" resume-to-verifier "$repo" 03-tail >>"$scratch/$name.controller.log" 2>&1 \
    || fail "premise: resume-to-verifier refused a current tail whose worker exited"
  validate "after resume-to-verifier"
  fire_until "premise: an awaiting head did not let its tail's verifier start" verifier_started 03-tail
  if starts_after_landed_head 02-head 03-tail; then fail "premise: the per-case check passed a tail verified before its head landed"; fi
  reap_in_fire=false
  pipeline_pair premise-stalled-tail overlapping
  verdict 02-head PASS
  fire_until "premise: the head verdict was not consumed" status_is 02-head completed
  fire_until "premise setup: an overlapping tail was not stalled" status_is 03-tail stalled
  [[ -z "$(top .current_stage)" && -d "$(work_of 03-tail)" ]] || fail "premise setup: the stalled tail is current or lost its worktree"
  "$pc" resume-to-verifier "$repo" 03-tail >>"$scratch/$name.controller.log" 2>&1 \
    || fail "premise: resume-to-verifier refused a stalled tail whose worker exited"
  validate "after resume-to-verifier"
  escalated 03-tail || fail "premise: the escalation recorder did not see the stalled tail"
}
case_frozen_others() {
  [[ "$("$root/scripts/check-contract-test-gate.sh" print "$root/scripts/ready-siblings-landing-contract-smoke.sh")" \
     == 'sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e' ]] || fail "card 194's frozen test changed"
  [[ "$("$root/scripts/check-contract-test-gate.sh" print "$root/scripts/tail-liveness-contract-smoke.sh")" \
     == 'sha256:fdabce7be2ad2d58d69864d7647b24adb2af878d88adc2b990617fe93f986953' ]] || fail "card 195's frozen test changed"
}

all_cases=(adm-ok adm-no-dep adm-values start start-quiet no-start-no-snapshot no-start-worker-running
  no-start-serial no-start-headroom no-start-two-unlanded hold s4 s5-rebased s5-overlap s6 s6-running
  s6-then-lands s7 awaiting guards injected-pass third-stage premises frozen-others)
selected=()
if (( $# == 0 )); then
  selected=("${all_cases[@]}")
else
  for arg in "$@"; do
    known=false
    for c in "${all_cases[@]}"; do [[ "$c" == "$arg" ]] && known=true; done
    [[ "$known" == true ]] || fail "FAIL: ${card_tag}: no such case: ${arg}"
    for c in "${selected[@]+"${selected[@]}"}"; do [[ "$c" != "$arg" ]] || continue 2; done
    selected+=("$arg")
  done
fi
# Cases share nothing but the controller home, so they run side by side. Each
# writes its own exit status: bash 3.2 forgets or replaces what `wait PID`
# returns once a later child is given a finished case's pid.
max_jobs=8
for c in "${selected[@]}"; do
  while (( $(jobs -pr | wc -l) >= max_jobs )); do sleep 0.2; done
  (
    set +e
    ( set -e; "case_${c//-/_}"; [[ "$c" == premises ]] || [[ -z "${m:-}" ]] || after_case )
    printf '%s\n' "$?" >"$scratch/$c.rc"
  ) >"$scratch/$c.out" 2>"$scratch/$c.err" &
done
wait
reasons=()
for c in "${selected[@]}"; do
  rc="$(cat "$scratch/$c.rc" 2>/dev/null || true)"
  if [[ -z "$rc" ]]; then
    reasons+=("$c: the case recorded no exit status")
  elif [[ "$rc" != 0 ]]; then
    reasons+=("$c: $(grep -v '^[[:space:]]*$' "$scratch/$c.err" | tail -n 1 || true)")
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "FAIL: ${card_tag}: $(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( $# == 0 )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: %s\n' "$card_tag"
else
  printf 'PASS (partial, %s of %s cases: %s): %s\n' "${#selected[@]}" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")" "$card_tag"
fi
