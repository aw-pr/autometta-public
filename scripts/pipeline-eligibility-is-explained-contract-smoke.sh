#!/usr/bin/env bash
# Frozen contract for stage card 361. When two adjacent cards do not run side
# by side, something says so and why: add-stage.sh when a new dependant makes
# an eligible pair serial, and the tick for every pair it declines or never
# had a chance to try.
#
# Every case builds its own throwaway subscriber: real git repositories and
# run worktrees, real queue insertion (add-stage.sh) and the tick's own fire
# function (_process_repo_locked). The providers, the budget, quota and
# network gates and the state-branch snapshot are stood in for, and admit
# unless a case leaves a mark that holds one.
#
# Usage: pipeline-eligibility-is-explained-contract-smoke.sh [case]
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
fail() { printf 'FAIL: 361-pipeline-eligibility-is-explained: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/361-pipeline-eligibility-is-explained.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_ESCALATIONS="$scratch/escalations" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset AUTOMETTA_PIPELINE_PAIR_ON AUTOMETTA_CODEX_MODE AUTOMETTA_CLAUDE_MODE
mkdir -p "$AUTOMETTA_HOME" "$HOME"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

die() { printf '%s\n' "$1" >&2; exit 1; }
marked() { [[ -e "$scratch/marks/$name/$1" ]]; }

quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; ! marked "hold-quota-$3"; }
network_preflight_ok() {
  NETWORK_PREFLIGHT_REASON=""
  ! marked hold-network || { NETWORK_PREFLIGHT_REASON='fixture resolver down'; return 1; }
}
budget_hold_in_force() { marked hold-repo; }
worker_admission_routes_ok() { ! marked "hold-route-$2"; }
eval "$(declare -f ensure_run_worktree | sed '1s/^ensure_run_worktree/real_ensure_run_worktree/')"
ensure_run_worktree() {
  ! marked "defer-worktree-$2" || return 2
  real_ensure_run_worktree "$@"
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

st() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }
peak() { census "$state" >>"$marks/census"; }
# As process_repo runs it: errexit live, confined to a subshell.
tick() {
  local rc
  set +e
  ( set -e; quota_state_due=false; _process_repo_locked "$repo" "" ) >>"$scratch/$name.tick.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$scratch/$name.tick.log")"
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

queue() {
  local id
  for id in "$@"; do
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >>"$scratch/$name.admit.log" 2>&1 \
      || die "setup: ${id} was refused at admission"
  done
}
a_verifying() {
  tick_until "01-a was not dispatched" "$(status_is 01-a in_progress)"
  finish_worker 01-a
  tick_until "the 01-a verifier was not dispatched" "$(has_verifier 01-a)"
}
land_parent() {
  local tip
  tip="$(git -C "$repo" rev-parse dev)"
  record_stage_integration "$state" "$1" "$(integration_record merged dev "autometta/$1" "$tip" "")"
  state_apply_json "$state" \
    '(.stages[] | select(.id == $id)) |= (.status = "completed" | .commit = $tip | .completed_at = "2026-01-01T00:00:00Z")' \
    --arg id "$1" --arg tip "$tip"
}
# pair_repo <name> <02-b metadata line>...: two adjacent cards whose worker
# families alternate; 01-a claims a.txt.
pair_repo() {
  new_repo "$1"
  shift
  card 01-a Codex '- **Path claims:** a.txt'
  card 02-b Claude "$@"
  plan 01-a a.txt 1 'a change'
  plan 02-b b.txt 1 'b change'
}
# The lines about 01-a + 02-b in the tick log, whole or matching a pattern.
pair_lines() { grep -E 'pipeline pair 01-a \+ 02-b' "$scratch/$name.tick.log" | grep -Eic -- "${1:-.}" || true; }
# said <text>: lines that name the pair and go on with exactly this text.
said() { awk -v want="pipeline pair 01-a + 02-b $1" '{ at = index($0, want); if (at && substr($0, at) == want) n++ } END { print n + 0 }' "$scratch/$name.tick.log"; }
last_pair_line() { grep -E 'pipeline pair 01-a \+ 02-b' "$scratch/$name.tick.log" | tail -n 1 || true; }

# ---- Queue time: a dependant that makes an eligible pair serial ----
# admit <id>: queue one card, keeping its stderr.
admit() {
  local rc=0 before after
  before="$(state_json "$state" | jq '.stages | length')"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" >"$scratch/$name.$1.out" 2>"$scratch/$name.$1.err" || rc=$?
  (( rc == 0 )) || die "add-stage.sh exited $rc for $1"
  after="$(state_json "$state" | jq '.stages | length')"
  (( after == before + 1 )) || die "$1 was not queued once ($before to $after rows)"
  [[ "$(st "$1" .status)" == pending ]] || die "$1 was queued as $(st "$1" .status)"
}
# Lines that say the pair will run serially because of the dependant.
notices() { grep -E -- '01-a' "$scratch/$name.$1.err" | grep -E -- '02-b' | grep -E -- "$1" | grep -Eic 'serial' || true; }
dependant() { card "$1" Codex '- **Dispatch:** serial' "- **Depends on:** $2"; }

case_queue_two_roots() {
  pair_repo q-two '- **Path claims:** b.txt'
  dependant 03-c '01-a, 02-b'
  seed
  queue 01-a 02-b
  admit 03-c
  [[ "$(notices 03-c)" == 1 ]] || die "$(notices 03-c) lines say that queueing 03-c makes 01-a and 02-b serial, not one: $(tr '\n' '|' <"$scratch/$name.03-c.err")"
  # The notice is true: the tick declines the pair for that reason.
  a_verifying
  tick
  ! started 02-b || die "02-b started beside 01-a, so the notice was wrong"
  [[ "$(pair_lines 'refused: dependency graph member')" == 1 ]] || die "the tick did not decline the pair as graph members: $(last_pair_line)"
}
case_queue_one_root() {
  local which
  for which in 01-a 02-b; do
    pair_repo "q-one-$which" '- **Path claims:** b.txt'
    dependant 03-c "$which"
    seed
    queue 01-a 02-b
    [[ "$which" != 01-a ]] || state_apply_json "$state" '.stages[0].status = "in_progress"'
    admit 03-c
    [[ "$(notices 03-c)" == 1 ]] || die "$(notices 03-c) lines say that a dependant of $which alone makes the pair serial, not one"
  done
}
case_queue_quiet() {
  local variant
  for variant in overlap serial tick-claim landed formed plain elsewhere; do
    case "$variant" in
      overlap) pair_repo "q-$variant" '- **Path claims:** a.txt, b.txt' ;;
      serial) pair_repo "q-$variant" '- **Path claims:** b.txt' '- **Dispatch:** serial' ;;
      tick-claim) pair_repo "q-$variant" '- **Path claims:** scripts/tick.sh' ;;
      *) pair_repo "q-$variant" '- **Path claims:** b.txt' ;;
    esac
    dependant 03-c '01-a, 02-b'
    case "$variant" in
      plain) card 03-c Codex '- **Path claims:** c.txt' ;;
      elsewhere) card 00-z Codex '- **Dispatch:** serial'; dependant 03-c 00-z ;;
    esac
    seed
    [[ "$variant" != elsewhere ]] || queue 00-z
    queue 01-a 02-b
    case "$variant" in
      landed) land_parent 01-a ;;
      formed) state_apply_json "$state" '.stages[0].status = "in_progress" | .stages[1].status = "in_progress" | .pipeline_pair = {head:"01-a",tail:"02-b"}' ;;
    esac
    admit 03-c
    [[ "$(notices 03-c)" == 0 ]] || die "$variant: queueing 03-c was blamed for a pair it did not make serial"
  done
  # A second dependant changes nothing: the pair is serial already.
  pair_repo q-second '- **Path claims:** b.txt'
  dependant 03-c '01-a, 02-b'
  dependant 04-d '01-a, 02-b'
  seed
  queue 01-a 02-b 03-c
  admit 04-d
  [[ "$(notices 04-d)" == 0 ]] || die "second dependant: 04-d was blamed for a pair 03-c had already made serial"
}

# ---- The tick: a pair no fire could try ----
untried='not attempted: the verifier for 01-a ended before any tick found it running'
case_never_tried_is_logged() {
  local overall
  for overall in PASS FAIL; do
    pair_repo "n-$overall" '- **Path claims:** b.txt'
    seed
    queue 01-a 02-b
    a_verifying
    verdict 01-a "$overall"
    tick
    [[ "$(st 01-a .status)" != in_progress ]] || die "setup: the $overall verdict was not consumed"
    [[ "$(said "$untried")" == 1 ]] \
      || die "01-a's verifier ended ($overall) before any fire saw it running, and $(said "$untried") lines say the pair was not attempted, not one"
    tick
    [[ "$(pair_lines)" == 1 ]] || die "$(pair_lines) lines name the pair after $overall, not one"
  done
}
# A pair the cards themselves rule out is not reported as a missed chance.
case_never_tried_names_the_card_rule() {
  local rule want
  for rule in serial overlap tick-claim graph; do
    case "$rule" in
      serial) want='declares serial dispatch'; pair_repo "r-$rule" '- **Path claims:** b.txt' '- **Dispatch:** serial' ;;
      overlap) want='path claims overlap'; pair_repo "r-$rule" '- **Path claims:** a.txt, b.txt' ;;
      tick-claim) want='serial-only'; pair_repo "r-$rule" '- **Path claims:** scripts/tick.sh' ;;
      graph) want='dependency graph member'; pair_repo "r-$rule" '- **Path claims:** b.txt'; dependant 03-c '01-a, 02-b' ;;
    esac
    seed
    queue 01-a 02-b
    [[ "$rule" != graph ]] || queue 03-c
    a_verifying
    verdict 01-a PASS
    tick
    [[ "$(pair_lines "$want")" == 1 && "$(pair_lines)" == 1 ]] || die "$rule: want one line naming the pair and '$want', found $(pair_lines): $(last_pair_line)"
  done
}
case_tried_is_not_reported_untried() {
  pair_repo t-formed '- **Path claims:** b.txt'
  seed
  queue 01-a 02-b
  a_verifying
  tick
  started 02-b || die "setup: the pair did not form"
  verdict 01-a PASS
  tick
  [[ "$(st 01-a .status)" == completed ]] || die "setup: 01-a did not land"
  [[ "$(pair_lines 'not attempted')" == 0 ]] || die "a pair that formed was reported as not attempted"

  pair_repo t-refused '- **Path claims:** b.txt'
  seed
  queue 01-a 02-b
  a_verifying
  touch "$marks/hold-quota-02-b"
  tick
  [[ "$(pair_lines 'refused: provider-window reserve held')" == 1 ]] || die "setup: the quota refusal was not logged"
  verdict 01-a PASS
  tick
  [[ "$(st 01-a .status)" == completed ]] || die "setup: 01-a did not land"
  [[ "$(pair_lines 'not attempted')" == 0 ]] || die "a pair refused while the verifier ran was reported as not attempted"

  pair_repo t-alone '- **Path claims:** b.txt'
  seed
  queue 01-a
  a_verifying
  verdict 01-a PASS
  tick
  ! grep -q 'pipeline pair' "$scratch/$name.tick.log" || die "a card with no pending neighbour was given a pair line"
}
# What counts as earlier. One attempt at a pair is one run of its head, from
# the dispatch of the head's worker: a second verifier in that run changes
# nothing, and a requeue of the head, or another neighbour, starts afresh.
case_earlier_attempt_boundary() {
  local first
  pair_repo b-retry '- **Path claims:** b.txt'
  seed
  queue 01-a 02-b
  a_verifying
  touch "$marks/hold-quota-02-b"
  tick
  [[ "$(said 'refused: provider-window reserve held')" == 1 ]] || die "setup: the quota refusal was not logged"
  first="$(st 01-a .verifier_pid)"
  stop_pid "$first"
  tick_until "no second verifier for 01-a" "$(has_verifier 01-a)"
  [[ "$(st 01-a .verifier_pid)" != "$first" ]] || die "setup: the second verifier has the first one's pid"
  verdict 01-a PASS
  tick
  [[ "$(st 01-a .status)" == completed ]] || die "setup: 01-a did not land"
  [[ "$(pair_lines 'not attempted')" == 0 ]] || die "a pair refused beside the head's first verifier was reported as not attempted after its second"

  pair_repo b-requeue '- **Path claims:** b.txt'
  seed
  queue 01-a 02-b
  a_verifying
  touch "$marks/hold-quota-02-b"
  tick
  verdict 01-a FAIL
  tick
  [[ "$(pair_lines 'not attempted')" == 0 ]] || die "a pair refused in the head's first run was reported as not attempted"
  sleep 1
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" 01-a >"$scratch/$name.requeue.log" 2>&1 || die "setup: requeue-stage.sh exited $?"
  a_verifying
  verdict 01-a PASS
  tick
  [[ "$(st 01-a .status)" == completed ]] || die "setup: the requeued 01-a did not land"
  [[ "$(said "$untried")" == 1 ]] || die "the refusal in 01-a's first run hid that its second run never tried the pair ($(said "$untried") lines)"

  pair_repo b-neighbour '- **Path claims:** b.txt'
  card 03-c Claude '- **Path claims:** c.txt'
  seed
  queue 01-a 02-b 03-c
  a_verifying
  touch "$marks/hold-quota-02-b"
  tick
  state_apply_json "$state" 'del(.stages[] | select(.id == "02-b"))'
  verdict 01-a PASS
  tick
  [[ "$(grep -Fc 'pipeline pair 01-a + 03-c not attempted: the verifier for 01-a ended before any tick found it running' "$scratch/$name.tick.log")" == 1 ]] \
    || die "the refusal of 02-b hid that 03-c, now next to 01-a, was never tried"
}
# Cards without claims never enter pairing, and the tick says nothing.
case_no_claims_stays_silent() {
  pair_repo s-claimless '- **Dispatch:** serial'
  seed
  queue 01-a 02-b
  a_verifying
  tick
  verdict 01-a PASS
  tick
  [[ "$(st 01-a .status)" == completed ]] || die "setup: 01-a did not land"
  [[ "$(pair_lines)" == 0 ]] || die "a neighbour without path claims was given a pair line: $(last_pair_line)"
  # Nor do the gates that are new to the log speak for them.
  pair_repo s-gates '- **Dispatch:** serial'
  card 03-c Codex '- **Path claims:** c.txt'
  seed
  queue 01-a 02-b 03-c
  a_verifying
  state_apply_json "$state" '(.stages[] | select(.id == "03-c")).fix_loop = {state:"open"}'
  ! pipeline_try_dispatch_tail "$repo" "$state" 01-a "" >>"$scratch/$name.tick.log" 2>&1 || die "setup: the pair formed"
  state_apply_json "$state" '(.stages[] | select(.id == "03-c")) |= (del(.fix_loop) | .status = "in_progress" | .dispatch_base_tip = "abc" | .stacked = {head:"01-a",cut_commit:"abc"})'
  ! pipeline_try_dispatch_tail "$repo" "$state" 01-a "" >>"$scratch/$name.tick.log" 2>&1 || die "setup: the pair formed"
  [[ "$(pair_lines)" == 0 ]] || die "a gate gave a pair without path claims a line: $(last_pair_line)"
}
# The dependency graph is inspected before the claims, so a graph refusal is
# logged for a card without claims while the head's verifier runs. That stays;
# the report of a pair never tried is for claimed pairs only.
case_claimless_graph_refusal_kept() {
  local when
  for when in tried never; do
    pair_repo "s-graph-$when" '- **Dispatch:** serial'
    dependant 03-c 02-b
    seed
    queue 01-a 02-b 03-c
    a_verifying
    if [[ "$when" == tried ]]; then
      tick
      [[ "$(pair_lines 'refused: dependency graph member')" == 1 && "$(pair_lines)" == 1 ]] || die "the graph refusal of a card without claims is no longer logged once ($(pair_lines) lines)"
      verdict 01-a PASS
      tick
      [[ "$(pair_lines)" == 1 ]] || die "the verdict gave a card without claims a second line: $(last_pair_line)"
    else
      verdict 01-a PASS
      tick
      [[ "$(pair_lines)" == 0 ]] || die "a card without claims was given a line at the verdict: $(last_pair_line)"
    fi
    [[ "$(st 01-a .status)" == completed ]] || die "setup: 01-a did not land"
  done
}

# ---- The tick: every gate that declines a pair names it ----
# declined_by <mark> <the rest of the line, exactly>
declined_by() {
  pair_repo "g-$1" '- **Path claims:** b.txt'
  seed
  queue 01-a 02-b
  a_verifying
  touch "$marks/$1"
  tick
  ! started 02-b || die "setup: $1 did not hold 02-b"
  [[ "$(said "$2")" == 1 && "$(pair_lines)" == 1 ]] || die "$1: want one line 'pipeline pair 01-a + 02-b $2', found $(said "$2") of $(pair_lines): $(last_pair_line)"
}
case_gate_operator_hold() { declined_by hold-repo 'refused: operator hold in force'; }
case_gate_route() { declined_by hold-route-02-b 'refused: route preflight failed for 02-b'; }
case_gate_worktree() { declined_by defer-worktree-02-b 'refused: run worktree for 02-b is not ready'; }
# Lines that were there before keep their wording, "not formed" included.
case_existing_gate_lines_unchanged() {
  declined_by hold-network 'not formed'
  grep -Fq 'dispatch deferred: network preflight failed (fixture resolver down); pipeline pair 01-a + 02-b not formed' "$scratch/$name.tick.log" || die "the network gate's line changed: $(last_pair_line)"
  declined_by hold-quota-02-b 'refused: provider-window reserve held'
}
# try <filter>: one direct attempt in the state the filter makes.
try() {
  pair_repo "$1" '- **Path claims:** b.txt'
  card 03-c Codex '- **Path claims:** c.txt'
  seed
  queue 01-a 02-b 03-c
  a_verifying
  state_apply_json "$state" "$2"
  ! pipeline_try_dispatch_tail "$repo" "$state" 01-a "" >>"$scratch/$name.tick.log" 2>&1 || die "setup: the pair formed"
}
case_gate_fix_loop() {
  try g-loop '(.stages[] | select(.id == "03-c")).fix_loop = {state:"open"}'
  [[ "$(said 'refused: a fix loop is open on 03-c')" == 1 ]] || die "an open fix loop on 03-c held the pair and the log does not say so"
}
case_gate_stacked() {
  try g-stacked '(.stages[] | select(.id == "03-c")) |= (.status = "in_progress" | .dispatch_base_tip = "abc" | .stacked = {head:"01-a",cut_commit:"abc"})'
  [[ "$(said 'refused: stacked card 03-c is already running')" == 1 ]] || die "the running stacked card 03-c held the pair and the log does not say so"
}

# ---- docs/tick-loop.md agrees with the installer ----
case_docs_interval() {
  local default section word
  default="$(sed -n 's/^default_interval=\([0-9][0-9]*\)$/\1/p' "$root/scripts/install-launchagent.sh")"
  [[ "$default" =~ ^[0-9]+$ ]] || die "setup: the installer default was not found"
  section="$(awk '/^### The effective period/ {p=1; print; next} p && /^##/ {exit} p' "$root/docs/tick-loop.md" | tr '\n' ' ')"
  [[ -n "$section" ]] || die "docs/tick-loop.md has no effective period section"
  grep -Eq "(^|[^0-9])$default ?(s|seconds)([^a-z]|\$)" <<<"$section" || die "the effective period section does not give the installer's ${default} second default"
  ! grep -Eiq '(^|[^0-9])30[ -]?(s|seconds?)([^a-z]|$)' <<<"$section" || die "the effective period section still gives a 30 second interval"
  # The period is the longer of the two terms, so either can be the lever.
  grep -Fq 'effective_period × (3..5)' <<<"$section" || die "the effective period section does not give the latency as effective_period × (3..5)"
  for word in 'only lever' 'never the binding' 'fire_duration × (3..5)'; do
    ! tr -s ' ' <<<"$section" | grep -Fq -- "$word" || die "the effective period section still says '$word'"
  done
  section="$(sed -n '/^### Pipeline pairs/,/^### [^P]/p' "$root/docs/tick-loop.md" | tr '\n' ' ')"
  grep -Fq 'not attempted' <<<"$section" || die "the pipeline pairs section does not explain the not attempted line"
}

risks=(queue-two-roots queue-one-root never-tried-is-logged never-tried-names-the-card-rule earlier-attempt-boundary
  gate-operator-hold gate-route gate-worktree gate-fix-loop gate-stacked docs-interval)
controls=(queue-quiet tried-is-not-reported-untried no-claims-stays-silent claimless-graph-refusal-kept existing-gate-lines-unchanged)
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

printf 'PASS: 361-pipeline-eligibility-is-explained (%s of %s cases)\n' "${#selected[@]}" "${#all_cases[@]}"
