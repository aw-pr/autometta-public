#!/usr/bin/env bash
# Frozen contract for stage card 199a. A stage that has not passed
# verification never carries an awaiting integration: the reaper does not
# record one for it, merge-awaiting refuses it by name and in the scan, and
# reassess accepts a failed stage that already carries a stale record and
# clears it as it arms the stage. A completed stage keeps today's behaviour.
#
# Every case builds its own throwaway subscriber under a temporary directory
# and drives the real scripts: reap-worktrees.sh, phat-controller.sh
# merge-awaiting and reassess by name, and for the last case the tick's own
# fire (_process_repo_locked) and its own reap (sweep_repo_retention). Only
# the verifier process, the network and the quota gate are stood in for.
#
# Usage: failed-stage-not-awaiting-contract-smoke.sh [case]
#   case: a, a-pinned, b, c-failed-named, c-failed-scan, c-completed, d-stale,
#         d-merged, e, or a letter to run every case that starts with it.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 199a-failed-stage-not-awaiting: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/199a-failed-stage-not-awaiting.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$HOME"
pc="$root/scripts/phat-controller.sh"
# shellcheck source=./phat-controller.sh
source "$pc"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }

# A subscriber with one committed card per stage id, dev checked out in the
# main checkout and state/ ignored, as dispatch leaves it.
new_repo() {
  local id
  repo="$scratch/$1/repo"
  yaml="$repo/state/state.yaml"
  shift
  mkdir -p "$repo"
  git init -q -b dev "$repo"
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '/state\n' >"$repo/.gitignore"
  printf 'seed\n' >"$repo/README.md"
  for id in "$@"; do
    printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture Orchestrator <orchestrator@local>\n- **Recovery attempt:** 1\n- **Recovery attempts:** 3\n\n## Acceptance criteria\n\n1. Show the result.\n' \
      "$id" >"$repo/stage-cards/$id.md"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse dev)"
  printf '{"version":1,"current_stage":null,"stages":[]}\n' >"$yaml"
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,token_cap_total:100000000,tokens_spent:0,
    clock_tick_cap:1000,clock_ticks_used:0,wall_clock_cap_seconds:100000,wall_clock_elapsed_seconds:0,
    consecutive_failures:0,consecutive_failure_cap:3,halted:false}' >"$repo/state/budget.json"
}

# The run worktree the tick cuts, with the worker's attempt committed on the
# run branch and pinned on wip/<id>-attempt-1 as a verifier FAIL pins it.
cut() {
  local id="$1" work
  ensure_run_worktree "$repo" "$id" dev "$repo/stage-cards/$id.md" >/dev/null || die "setup: no run worktree for $id"
  work="$(worktree_path_for_stage "$repo" "$id")"
  printf 'implementation of %s\n' "$id" >"$work/$id.txt"
  git -C "$work" add "$id.txt"
  git -C "$work" commit -qm "$id: preserved attempt"
  git -C "$repo" branch "wip/$id-attempt-1" "$(git -C "$work" rev-parse HEAD)"
  git -C "$work" rev-parse HEAD
}

# A repair commit directly on the preserved one: a reassessed candidate.
repair_commit() {
  local id="$1" work
  work="$(worktree_path_for_stage "$repo" "$id")"
  printf 'repair\n' >>"$work/$id.txt"
  git -C "$work" commit -qam "$id: repair"
  git -C "$work" rev-parse HEAD
}

row() {
  local id="$1" status="$2" wip="${3:-}"
  if [[ "$status" == completed ]]; then
    state_apply_json "$yaml" '.stages += [{id:$id,run_id:"run-20261130-000000",
      worker:"Fixture Worker <worker@local>",verifier:"Fixture Verifier <verifier@local>",
      status:"completed",base_branch:"dev",dispatch_base_tip:$base,started_at:"2026-01-01T00:00:00Z",
      verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,completed_at:"2026-01-01T00:02:00Z"}]' \
      --arg id "$id" --arg base "$base"
  else
    state_apply_json "$yaml" '.stages += [{id:$id,run_id:"run-20261130-000000",
      worker:"Fixture Worker <worker@local>",verifier:"Fixture Verifier <verifier@local>",
      status:$status,base_branch:"dev",dispatch_base_tip:$base,started_at:"2026-01-01T00:00:00Z",
      verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
      wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]' \
      --arg id "$id" --arg status "$status" --arg base "$base" --arg wip "$wip"
  fi
}

# The failed episode a reassessment binds to: a returned worker envelope, the
# FAIL report (none for a stalled stage) and a stage evidence index.
episode() {
  local id="$1" status="$2"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:[($id+".txt")],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  if [[ "$status" == verifier_failed ]]; then
    jq -n --arg id "$id" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"fixture failure"}]}' \
      >"$repo/state/verifiers/$id.json"
  fi
  mkdir -p "$repo/state/uat/$id"
  printf 'Fixture evidence for %s. Repeat the measurement.\n' "$id" >"$repo/state/uat/$id/index.md"
}

awaiting_record() { record_stage_integration "$yaml" "$1" "$(integration_record awaiting dev "autometta/$1" "$2" "")"; }
merged_record() { record_stage_integration "$yaml" "$1" "$(integration_record merged dev "autometta/$1" "$2" "")"; }

plan_decision() {
  local id="$1" out="$2" route="${3:-evidence}" candidate="${4:-}"
  "$pc" recovery-plan "$repo" "$id" 2>/dev/null \
    | jq --arg e "state/uat/$id/index.md" --arg route "$route" --arg c "$candidate" \
        '.route=$route | .diagnosis="Fixture diagnosis" | .evidence=$e | if $c != "" then .candidate=$c else . end' \
        >"$out" || die "setup: recovery-plan failed for $id"
  [[ -s "$out" ]] || die "setup: recovery-plan wrote no decision for $id"
}

field() { state_json "$yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 | if . == null then \"\" else tostring end"; }
integration_absent() { state_json "$yaml" | jq -e --arg id "$1" '[.stages[] | select(.id == $id)][0] | has("id") and .integration == null' >/dev/null; }
dev_tip() { git -C "$repo" rev-parse dev; }
branch_tip() { git -C "$repo" rev-parse -q --verify "refs/heads/$1" 2>/dev/null || true; }
in_dev() { git -C "$repo" merge-base --is-ancestor "$1" dev 2>/dev/null; }
acted_for() {
  local journal
  journal="$(pc_journal_path "$repo")"
  [[ -f "$journal" ]] || return 1
  jq -s -e --arg id "$1" '
    ([.[] | select(.phase == "decision" and .verb == "merge-awaiting" and .stage_id == $id) | .decision_id]) as $ids
    | any(.[]; .phase == "outcome" and .result == "acted" and (.decision_id as $d | $ids | index($d)))' "$journal" >/dev/null
}
names_line() { grep -F -- "$2" "$1" | grep -Fq -- "$3"; }
record_json() { state_json "$yaml" | jq -cS --arg id "$1" '[.stages[] | select(.id == $id)][0].integration'; }
link_target() { readlink "$(worktree_path_for_stage "$repo" "$1")/state" 2>/dev/null || true; }

# A non-completed stage that merge-awaiting was asked to land is untouched:
# the refusal exits non-zero and the record, worktree and state link stand
# exactly as they were before the call.
assert_not_landed() {
  local id="$1" status="$2" candidate="$3" dev_before="$4" out="$5" rc="$6" record_before="$7" link_before="$8" work
  work="$(worktree_path_for_stage "$repo" "$id")"
  [[ "$rc" =~ ^[0-9]+$ ]] && (( rc != 0 )) || die "merge-awaiting exited 0 when asked to land the $status stage $id"
  [[ -n "$record_before" && "$record_before" != null && -n "$link_before" ]] || die "setup: no record or state link captured for $id"
  [[ -z "$dev_before" || "$(dev_tip)" == "$dev_before" ]] || die "merge-awaiting moved dev for the $status stage $id"
  ! in_dev "$candidate" || die "merge-awaiting put the $status candidate of $id on dev"
  [[ "$(field "$id" .status)" == "$status" ]] || die "merge-awaiting changed the status of $id to $(field "$id" .status)"
  [[ "$(field "$id" .integration.state)" != merged ]] || die "merge-awaiting closed the record of the $status stage $id to merged"
  [[ "$(record_json "$id")" == "$record_before" ]] || die "merge-awaiting changed the integration record of the $status stage $id"
  [[ -d "$work" ]] || die "merge-awaiting removed the run worktree of the $status stage $id"
  [[ -L "$work/state" && "$(link_target "$id")" == "$link_before" ]] || die "merge-awaiting removed or changed the state link of the $status stage $id"
  [[ "$(branch_tip "autometta/$id")" == "$candidate" ]] || die "merge-awaiting moved or deleted autometta/$id"
  ! acted_for "$id" || die "merge-awaiting journalled an acted outcome for the $status stage $id"
  names_line "$out" "$id" "$status" || die "merge-awaiting printed no line naming $id and its status $status"
}

# (a) The reaper over a failed or stalled stage whose run tip is a reassessed
# candidate: a child of the pinned wip_commit, not on dev.
case_a() {
  local status id wip candidate work out
  for status in verifier_failed stalled; do
    id="01-${status#verifier_}"
    new_repo "a-$status" "$id"
    wip="$(cut "$id")"
    candidate="$(repair_commit "$id")"
    row "$id" "$status" "$wip"
    work="$(worktree_path_for_stage "$repo" "$id")"
    out="$scratch/a-$status/reap.out"
    "$root/scripts/reap-worktrees.sh" "$repo" >"$out" 2>&1 || die "(a) the reaper exited non-zero over a $status stage"
    integration_absent "$id" || die "(a) the reaper recorded integration '$(field "$id" .integration.state)' on a $status stage"
    [[ "$(field "$id" .status)" == "$status" ]] || die "(a) the reaper changed the status of a $status stage"
    [[ -d "$work" && -L "$work/state" ]] || die "(a) the reaper removed the run worktree or its state link of a $status stage"
    [[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" ]] || die "(a) the $status run worktree no longer stands at its candidate"
    [[ "$(branch_tip "autometta/$id")" == "$candidate" ]] || die "(a) the reaper moved or deleted the run branch of a $status stage"
    [[ "$(branch_tip "wip/$id-attempt-1")" == "$wip" ]] || die "(a) the wip pin of a $status stage moved"
    [[ "$(dev_tip)" == "$base" ]] || die "(a) the reaper moved dev"
    grep -Fq -- "$id" "$out" || die "(a) the reaper did not say what it left standing for a $status stage"
  done
}

# (a-pinned) The reaper over a failed stage pinned at its wip_commit that
# carries a stale awaiting record: nothing merged, so no merged record, and
# the stale awaiting record is gone.
case_a_pinned() {
  local id=01-pinned wip out
  new_repo a-pinned "$id"
  wip="$(cut "$id")"
  row "$id" verifier_failed "$wip"
  awaiting_record "$id" "$wip"
  [[ "$(field "$id" .integration.state)" == awaiting ]] || die "(a-pinned) setup: no stale awaiting record"
  out="$scratch/a-pinned/reap.out"
  "$root/scripts/reap-worktrees.sh" "$repo" >"$out" 2>&1 || die "(a-pinned) the reaper exited non-zero"
  [[ "$(field "$id" .integration.state)" != merged ]] || die "(a-pinned) the reaper closed a failed stage's stale awaiting record to merged"
  integration_absent "$id" || die "(a-pinned) the reaper left integration '$(field "$id" .integration.state)' on a failed stage pinned at its wip_commit"
  [[ "$(field "$id" .status)" == verifier_failed ]] || die "(a-pinned) the reaper changed the status of the failed stage"
  [[ "$(branch_tip "wip/$id-attempt-1")" == "$wip" ]] || die "(a-pinned) the wip pin moved"
  [[ "$(dev_tip)" == "$base" ]] || die "(a-pinned) the reaper moved dev"
  grep -Fq -- "$id" "$out" || die "(a-pinned) the reaper said nothing about the failed stage"
}

# (b) The reaper over a completed stage whose run tip is not on dev records
# awaiting, as today, and leaves the worktree and branch standing.
case_b() {
  local id=02-completed tip work
  new_repo b "$id"
  tip="$(cut "$id")"
  git -C "$repo" branch -D "wip/$id-attempt-1" >/dev/null
  row "$id" completed
  work="$(worktree_path_for_stage "$repo" "$id")"
  "$root/scripts/reap-worktrees.sh" "$repo" >"$scratch/b/reap.out" 2>&1 || die "(b) the reaper exited non-zero"
  [[ "$(field "$id" .integration.state)" == awaiting ]] || die "(b) a completed stage off dev was not recorded awaiting (got '$(field "$id" .integration.state)')"
  [[ "$(field "$id" .integration.head)" == "$tip" ]] || die "(b) the awaiting record does not name the run tip"
  [[ "$(field "$id" .integration.base_branch)" == dev && "$(field "$id" .integration.run_branch)" == "autometta/$id" ]] \
    || die "(b) the awaiting record does not name dev and the run branch"
  [[ "$(field "$id" .status)" == completed ]] || die "(b) the reaper changed a completed stage's status"
  [[ -d "$work" && "$(branch_tip "autometta/$id")" == "$tip" ]] || die "(b) the reaper removed an awaiting worktree or branch"
  [[ "$(dev_tip)" == "$base" ]] || die "(b) the reaper moved dev"
}

# (c) merge-awaiting named for a failed stage that carries an awaiting record.
case_c_failed_named() {
  local id=03-failed wip candidate dev_before out rc record_before link_before
  new_repo c-failed-named "$id"
  wip="$(cut "$id")"
  candidate="$(repair_commit "$id")"
  row "$id" verifier_failed "$wip"
  awaiting_record "$id" "$candidate"
  printf 'operator change\n' >"$repo/operator.txt"
  git -C "$repo" add operator.txt
  git -C "$repo" commit -qm 'operator moves dev'
  dev_before="$(dev_tip)"
  record_before="$(record_json "$id")"
  link_before="$(link_target "$id")"
  out="$scratch/c-failed-named/merge.out"
  rc=0
  "$pc" merge-awaiting "$repo" "$id" >"$out" 2>&1 || rc=$?
  assert_not_landed "$id" verifier_failed "$candidate" "$dev_before" "$out" "$rc" "$record_before" "$link_before"
}

# (c) The scan over a failed, a stalled and a completed stage, each carrying
# an awaiting record: only the completed one lands.
case_c_failed_scan() {
  local failed=04-failed stalled=05-second done_id=06-completed wip_f cand_f wip_s cand_s tip_p out rc dev_before
  local rec_f rec_s link_f link_s
  new_repo c-failed-scan "$failed" "$stalled" "$done_id"
  wip_f="$(cut "$failed")"
  cand_f="$(repair_commit "$failed")"
  wip_s="$(cut "$stalled")"
  cand_s="$(repair_commit "$stalled")"
  tip_p="$(cut "$done_id")"
  git -C "$repo" branch -D "wip/$done_id-attempt-1" >/dev/null
  row "$failed" verifier_failed "$wip_f"
  row "$stalled" stalled "$wip_s"
  row "$done_id" completed
  awaiting_record "$failed" "$cand_f"
  awaiting_record "$stalled" "$cand_s"
  printf 'operator change\n' >"$repo/operator.txt"
  git -C "$repo" add operator.txt
  git -C "$repo" commit -qm 'operator moves dev'
  rec_f="$(record_json "$failed")"
  rec_s="$(record_json "$stalled")"
  link_f="$(link_target "$failed")"
  link_s="$(link_target "$stalled")"
  # A scan that holds only the failed and stalled records refuses, non-zero.
  dev_before="$(dev_tip)"
  out="$scratch/c-failed-scan/merge-failed-only.out"
  rc=0
  "$pc" merge-awaiting "$repo" >"$out" 2>&1 || rc=$?
  assert_not_landed "$failed" verifier_failed "$cand_f" "$dev_before" "$out" "$rc" "$rec_f" "$link_f"
  assert_not_landed "$stalled" stalled "$cand_s" "$dev_before" "$out" "$rc" "$rec_s" "$link_s"
  # Beside a completed awaiting stage, the scan lands that one only.
  awaiting_record "$done_id" "$tip_p"
  out="$scratch/c-failed-scan/merge.out"
  "$pc" merge-awaiting "$repo" >"$out" 2>&1 || true
  in_dev "$tip_p" || die "(c) the scan did not land the completed stage beside the failed ones"
  [[ "$(field "$done_id" .integration.state)" == merged ]] || die "(c) the scan did not close the completed stage's record to merged"
  assert_not_landed "$failed" verifier_failed "$cand_f" "" "$out" 1 "$rec_f" "$link_f"
  assert_not_landed "$stalled" stalled "$cand_s" "" "$out" 1 "$rec_s" "$link_s"
  ! in_dev "$cand_f" && ! in_dev "$cand_s" || die "(c) the scan put a failed candidate on dev"
}

# (c) merge-awaiting still lands a completed stage by name, as today.
case_c_completed() {
  local id=07-completed tip
  new_repo c-completed "$id"
  tip="$(cut "$id")"
  git -C "$repo" branch -D "wip/$id-attempt-1" >/dev/null
  row "$id" completed
  awaiting_record "$id" "$tip"
  printf 'operator change\n' >"$repo/operator.txt"
  git -C "$repo" add operator.txt
  git -C "$repo" commit -qm 'operator moves dev'
  "$pc" merge-awaiting "$repo" "$id" >"$scratch/c-completed/merge.out" 2>&1 \
    || die "(c) merge-awaiting refused a completed, conflict-free awaiting stage"
  in_dev "$tip" || die "(c) merge-awaiting did not land a completed stage"
  [[ "$(field "$id" .integration.state)" == merged ]] || die "(c) a landed completed stage was not closed to merged"
  acted_for "$id" || die "(c) merge-awaiting did not journal the landing as acted"
}

# (d) reassess on a failed or stalled stage carrying a stale awaiting record
# is accepted, and the record is gone once the stage is armed.
case_d_stale() {
  local status id wip out decision
  for status in verifier_failed stalled; do
    id="08-${status#verifier_}"
    new_repo "d-stale-$status" "$id"
    wip="$(cut "$id")"
    row "$id" "$status" "$wip"
    episode "$id" "$status"
    awaiting_record "$id" "$wip"
    decision="$scratch/d-stale-$status/decision.json"
    plan_decision "$id" "$decision"
    out="$scratch/d-stale-$status/reassess.out"
    "$pc" reassess "$repo" "$id" "$decision" >"$out" 2>&1 \
      || die "(d) reassess refused a $status stage with a stale awaiting record: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
    [[ "$(field "$id" .status)" == in_progress && "$(state_json "$yaml" | jq -r '.current_stage // ""')" == "$id" ]] \
      || die "(d) reassess did not arm the $status stage"
    [[ "$(field "$id" .reassessment.candidate)" == "$wip" ]] || die "(d) the armed $status stage records no reassessment of its candidate"
    integration_absent "$id" || die "(d) the stale awaiting record survived arming a $status stage ($(field "$id" .integration.state))"
  done
}

# (d) A merged record still refuses, and for that reason: the same episode
# arms once the record is removed.
case_d_merged() {
  local id=09-merged wip out decision
  new_repo d-merged "$id"
  wip="$(cut "$id")"
  row "$id" verifier_failed "$wip"
  episode "$id" verifier_failed
  merged_record "$id" "$wip"
  decision="$scratch/d-merged/decision.json"
  plan_decision "$id" "$decision"
  out="$scratch/d-merged/reassess.out"
  if "$pc" reassess "$repo" "$id" "$decision" >"$out" 2>&1; then
    die "(d) reassess accepted a stage whose integration reads merged"
  fi
  grep -Fq 'resolve the prior integration first' "$out" || die "(d) a merged record was refused for another reason: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
  [[ "$(field "$id" .status)" == verifier_failed && "$(field "$id" .integration.state)" == merged ]] \
    || die "(d) a refused reassessment changed the stage or its merged record"
  [[ -z "$(field "$id" .reassessment)" ]] || die "(d) a refused reassessment recorded a reassessment"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= del(.integration)' --arg id "$id"
  "$pc" reassess "$repo" "$id" "$decision" >"$out" 2>&1 \
    || die "(d) setup: the merged-record fixture does not arm without its record: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
  [[ "$(field "$id" .status)" == in_progress ]] || die "(d) setup: the merged-record fixture did not arm without its record"
}

# (e) A reassessed repair candidate gets a FAIL through the tick's own fire,
# the tick's own reap runs, and a second reassess is accepted.
case_e() {
  local id=10-repaired wip candidate work out first second
  new_repo e "$id"
  wip="$(cut "$id")"
  row "$id" verifier_failed "$wip"
  episode "$id" verifier_failed
  first="$scratch/e/first.json"
  plan_decision "$id" "$first"
  candidate="$(repair_commit "$id")"
  sed -i.bak 's/^- \*\*Recovery attempt:\*\* 1$/- **Recovery attempt:** 2/' "$repo/stage-cards/$id.md"
  rm -f "$repo/stage-cards/$id.md.bak"
  jq --arg c "$candidate" '.route="repair" | .candidate=$c' "$first" >"$first.next"
  mv "$first.next" "$first"
  out="$scratch/e/first.out"
  "$pc" reassess "$repo" "$id" "$first" >"$out" 2>&1 \
    || die "(e) setup: the first reassessment did not arm: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
  [[ "$(field "$id" .reassessment.candidate)" == "$candidate" ]] || die "(e) setup: the first reassessment is not at the repair candidate"

  network_preflight_ok() { return 0; }
  quota_gate_role_dispatch() { return 0; }
  spawn_worker_for_stage() { printf 'worker\n' >>"$scratch/e/spawns"; return 1; }
  spawn_verifier_for_stage() {
    local sid
    sid="$(basename "$1" .md)"
    printf 'verifier\n' >>"$scratch/e/spawns"
    jq -n --arg id "$sid" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"the repair did not hold"}]}' \
      >"$repo/state/verifiers/$sid.json"
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = $p | .verifier_pid = 99999999)' \
      --arg id "$sid" --arg p "state/verifiers/$sid.json"
  }
  _process_repo_locked "$repo" "" >>"$scratch/e/tick.log" 2>&1 || true
  _process_repo_locked "$repo" "" >>"$scratch/e/tick.log" 2>&1 || true
  [[ "$(cat "$scratch/e/spawns" 2>/dev/null)" == verifier ]] || die "(e) setup: the tick did not dispatch exactly one verifier"
  [[ "$(field "$id" .status)" == verifier_failed ]] || die "(e) setup: the FAIL on the candidate was not consumed (status $(field "$id" .status))"
  sweep_repo_retention "$repo" >>"$scratch/e/tick.log" 2>&1 || true
  integration_absent "$id" \
    || die "(e) the tick's own reap left integration '$(field "$id" .integration.state)' on the failed stage before the second reassess"

  work="$(worktree_path_for_stage "$repo" "$id")"
  [[ -d "$work" && -L "$work/state" && "$(branch_tip "autometta/$id")" == "$candidate" ]] \
    || die "(e) the tick's reap removed the failed candidate's worktree, state link or branch"
  [[ "$(dev_tip)" == "$base" ]] || die "(e) dev moved after a FAIL"
  second="$scratch/e/second.json"
  plan_decision "$id" "$second"
  printf 'Second diagnosis evidence.\n' >>"$repo/state/uat/$id/index.md"
  out="$scratch/e/second.out"
  "$pc" reassess "$repo" "$id" "$second" >"$out" 2>&1 \
    || die "(e) a second reassess after a FAIL on a reassessed candidate was refused: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
  [[ "$(field "$id" .status)" == in_progress && "$(field "$id" .reassessment.candidate)" == "$candidate" ]] \
    || die "(e) the second reassess did not arm the stage at its candidate"
  [[ "$(field "$id" .verifier_attempts)" == 2 ]] || die "(e) the second reassess changed the verifier attempt count"
  integration_absent "$id" || die "(e) the re-armed stage carries an integration record ($(field "$id" .integration.state))"
  [[ "$(dev_tip)" == "$base" ]] || die "(e) dev moved during the second reassessment"
}

all_cases=(a a-pinned b c-failed-named c-failed-scan c-completed d-stale d-merged e)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  set +e
  ( set -e; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 199a-failed-stage-not-awaiting: a stage that has not passed verification is never recorded or merged as awaiting integration, and a stale record does not block its reassessment (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 199a-failed-stage-not-awaiting\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
