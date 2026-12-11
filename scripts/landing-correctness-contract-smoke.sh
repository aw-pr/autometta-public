#!/usr/bin/env bash
# Frozen contract for stage card 215. Landing correctness, three ways:
#
#   - merge-awaiting lands a run branch only while its tip is the head its
#     awaiting record names. A branch that moved after the record is
#     surfaced: nothing lands, nothing changes, and the refusal names the
#     stage and both commits. The tick's own awaiting records name the tip
#     the run branch stands at, so a branch the tick rebased still lands.
#   - The landing reads a path that the base and the run branch both changed
#     as an overlap only when its content differs between the two tips.
#   - Starting a pipeline tail does not move current_stage off the head, and
#     the tail is never verified while its head still is.
#
# Every case builds its own throwaway subscriber under a temporary directory
# and drives the real scripts: queue insertion (add-stage.sh), the tick's own
# fire (_process_repo_locked), the real worker launcher (spawn-worker.sh
# through the tick's spawn_worker_for_stage, with a stub op-fetch on PATH in
# place of the agent) and the real merge-awaiting verb. Only the verifier
# process, the provider-window, spend and network gates and the state-branch
# snapshot are stood in for. The test plays the worker: it edits the run
# worktree, writes the envelope and stops the launched process.
#
# Usage: landing-correctness-contract-smoke.sh [case]
#   case: one case name, or a prefix (ma, overlap, pair) to run every case
#         that starts with it.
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
fail() { printf 'FAIL: 215-landing-correctness: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/215-landing-correctness.md
only="${1:-}"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_ALLOW_PROTOCOL=file PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 LANDING_PIDS="$scratch/pids"
mkdir -p "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$HOME" "$scratch/bin"
# The agent stand-in: whatever the launcher starts through op-fetch records
# its pid for cleanup and waits to be stopped.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$LANDING_PIDS"
exec sleep 7194
STUB
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
chmod +x "$scratch/bin/op-fetch" "$scratch/bin/git-push-check"
export PATH="$scratch/bin:$PATH"
pc="$root/scripts/phat-controller.sh"
# shellcheck source=./phat-controller.sh
source "$pc"
set -euo pipefail
IFS=$'\n\t'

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

die() { printf '%s\n' "$1" >&2; exit 1; }
codex_worker='GPT-6.2 Sol <gpt-6-2-sol@local>'
claude_worker='Claude Opus 5.5 <claude-opus-5-5@local>'

# A fake verifier: records the stage, the HEAD it was given and the files the
# cases read, then waits for the verdict the case writes.
spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3" id pid marks
  id="$(basename "$card_path" .md)"
  marks="$(dirname "$repo_root")/marks"
  mkdir -p "$marks/$id-verified"
  git -C "$work_dir" rev-parse HEAD >"$marks/$id-verified/HEAD" 2>/dev/null || true
  cp "$work_dir"/*.txt "$marks/$id-verified/" 2>/dev/null || true
  printf '%s\n' "$id" >>"$marks/verifier-starts"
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
  repo="$scratch/$name/repo"
  yaml="$repo/state/state.yaml"
  marks="$scratch/$name/marks"
  mkdir -p "$repo/stage-cards" "$marks"
  : >"$marks/verifier-starts"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  for file in head tail work other; do
    : >"$repo/$file.txt"
    for n in 1 2 3 4 5 6 7 8 9; do printf '%s %s\n' "$file" "$n" >>"$repo/$file.txt"; done
  done
}

seed() {
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
}

# card ID WORKER VERIFIER [metadata lines...]
card() {
  local id="$1" worker="$2" verifier="$3" line
  shift 3
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker" "$verifier"
    for line in "$@"; do printf '%s\n' "$line"; done
    printf '\n## Deliverables\n\n1. `work.txt`\n\n## Acceptance criteria\n\n1. Show the result.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
}

queue() {
  local id
  git -C "$repo" add stage-cards
  git -C "$repo" diff --cached --quiet || git -C "$repo" commit -qm cards
  for id in "$@"; do
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >>"$scratch/$name/admit.log" 2>&1 \
      || die "setup: $id was refused at admission: $(tail -n 1 "$scratch/$name/admit.log")"
  done
}

st() { state_json "$yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$yaml" | jq -r "$1 // empty"; }
tick() { _process_repo_locked "$repo" "" >>"$scratch/$name/tick.log" 2>&1 || true; }
tick_until() {
  local i
  for i in 1 2 3 4 5; do
    tick
    state_json "$yaml" | jq -e "$2" >/dev/null 2>&1 && return 0
  done
  die "setup: $1 (see $(tail -n 3 "$scratch/$name/tick.log" | tr '\n' ' '))"
}
status_is() { printf '[.stages[] | select(.id == "%s")][0].status == "%s"' "$1" "$2"; }
has_verifier() { printf '([.stages[] | select(.id == "%s")][0].verifier_pid // null) != null' "$1"; }
alive() { [[ -n "$1" ]] && builtin kill -0 "$1" 2>/dev/null; }
stop_pid() {
  local i
  [[ -n "$1" ]] || return 0
  builtin kill "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    builtin kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  die "setup: process $1 did not exit"
}
edit_line() {
  awk -v n="$2" -v t="$3" 'NR == n { $0 = t } { print }' "$1" >"$1.next"
  mv "$1.next" "$1"
}
work_dir_of() { worktree_path_for_stage "$repo" "$1"; }

# The test plays the worker the launcher started: FILE LINE TEXT triples are
# written into the run worktree, the envelope is written and the launched
# process is stopped.
work_as_worker() {
  local id="$1" work pid
  shift
  work="$(work_dir_of "$id")"
  [[ -d "$work" ]] || die "setup: no run worktree for $id"
  while (( $# >= 3 )); do
    edit_line "$work/$1" "$2" "$3"
    shift 3
  done
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  pid="$(st "$id" .worker_pid)"
  [[ -n "$pid" ]] || die "setup: $id has no worker_pid; the launcher did not start it"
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
dev_tip() { git -C "$repo" rev-parse dev; }
branch_tip() { git -C "$repo" rev-parse -q --verify "refs/heads/$1" 2>/dev/null || true; }
in_dev() { git -C "$repo" merge-base --is-ancestor "$1" dev 2>/dev/null; }
on_dev() { git -C "$repo" show "dev:$1" 2>/dev/null | grep -Fxq -- "$2"; }
record_json() { state_json "$yaml" | jq -cS --arg id "$1" '[.stages[] | select(.id == $id)][0].integration'; }

# One completed stage whose verified run tip H1 is recorded awaiting, then a
# further commit H2 on its run branch, made after the record. MODE says how
# the base can be advanced: ff (dev has not moved), merge (dev moved and is
# checked out in the main checkout) or detached (dev moved and no worktree
# has it checked out).
moved_after_record() {
  local mode="$1" id=01-moved work
  new_repo "$2"
  card "$id" "$codex_worker" "$claude_worker" '- **Path claims:** work.txt'
  seed
  queue "$id"
  tick_until "the stage was not dispatched" "$(status_is "$id" in_progress)"
  work_as_worker "$id" work.txt 1 'verified change'
  tick_until "the verifier was not dispatched" "$(has_verifier "$id")"
  if [[ "$mode" == ff ]]; then
    # Hold the fast-forward: an uncommitted edit in the main checkout to the
    # file the run branch changes, cleared once the record exists.
    edit_line "$repo/work.txt" 9 'operator edit in progress'
  else
    # An overlapping base movement parks the stage; the operator then
    # reverts it, so dev has moved but merges cleanly.
    move_dev work.txt 9 'dev rewrote the last line'
  fi
  verdict "$id" PASS
  tick_until "the PASS was not consumed" "$(status_is "$id" completed)"
  if [[ "$mode" == ff ]]; then
    git -C "$repo" checkout -q -- work.txt
  else
    git -C "$repo" revert --no-edit "$(git -C "$repo" log -1 --format=%H --grep='^dev moves: work.txt' dev)" >/dev/null
  fi
  [[ "$(st "$id" .integration.state)" == awaiting ]] || die "setup: the stage did not end awaiting ($(st "$id" .integration.state))"
  h1="$(st "$id" .integration.head)"
  [[ -n "$h1" && "$(branch_tip "autometta/$id")" == "$h1" ]] || die "setup: the awaiting record does not name the run tip"
  work="$(work_dir_of "$id")"
  [[ -d "$work" ]] || die "setup: the awaiting run worktree is gone"
  printf 'unverified\n' >"$work/unverified.txt"
  git -C "$work" add unverified.txt
  git -C "$work" commit -qm 'unverified commit after the awaiting record'
  h2="$(git -C "$work" rev-parse HEAD)"
  if [[ "$mode" == detached ]]; then
    git -C "$repo" checkout -q --detach dev
  fi
  stage="$id"
}

# The refusal for a moved run branch: non-zero, nothing landed or changed,
# and a line naming the stage and both commits.
assert_moved_refused() {
  local label="$1" rc="$2" out="$3" dev_before="$4" record_before="$5"
  [[ "$rc" == 3 ]] || die "merge-awaiting exited $rc for a run branch that moved after its awaiting record (expected 3)"
  jq -se --arg id "$stage" '
    [.[] | select(.phase == "decision" and .verb == "merge-awaiting" and .stage_id == $id)] | last | .decision_id
  ' "$(pc_journal_path "$repo")" >"$out.decision" || die "$label: no merge decision"
  jq -se --arg id "$(jq -r . "$out.decision")" 'any(.[]; .phase == "outcome" and .result == "refused" and .decision_id == $id)' \
    "$(pc_journal_path "$repo")" >/dev/null || die "$label: no refused outcome for the merge decision"
  [[ "$(dev_tip)" == "$dev_before" ]] || die "$label: merge-awaiting moved dev for a moved run branch"
  ! in_dev "$h2" || die "$label: the unverified commit reached dev"
  ! in_dev "$h1" || die "$label: merge-awaiting landed part of a moved run branch"
  [[ "$(record_json "$stage")" == "$record_before" ]] || die "$label: merge-awaiting changed the integration record of a moved run branch"
  [[ "$(branch_tip "autometta/$stage")" == "$h2" ]] || die "$label: merge-awaiting moved or deleted the run branch"
  [[ -d "$(work_dir_of "$stage")" && "$(git -C "$(work_dir_of "$stage")" rev-parse HEAD)" == "$h2" ]] || die "$label: merge-awaiting removed the run worktree or changed its HEAD"
  git -C "$(work_dir_of "$stage")" status --porcelain=v1 -z --untracked-files=all >"$out.status-after" || die "$label: could not inspect the run worktree"
  cmp -s "$out.status-before" "$out.status-after" || die "$label: merge-awaiting changed run worktree status"
  local lines
  lines="$(grep -F -- "$stage" "$out" | grep -F -- "${h2:0:7}")" || die "$label: no output line names the stage and live tip"
  if [[ "${recorded_head_absent:-false}" == false ]]; then
    grep -Fq -- "${h1:0:7}" <<<"$lines" || die "$label: refusal omits the recorded tip"
  fi
}

case_ma_moved_ff() {
  local out rc=0 dev_before record_before
  moved_after_record ff ma-moved-ff
  dev_before="$(dev_tip)"
  record_before="$(record_json "$stage")"
  out="$scratch/$name/merge.out"
  git -C "$(work_dir_of "$stage")" status --porcelain=v1 -z --untracked-files=all >"$out.status-before" || die "could not snapshot the run worktree"
  "$pc" merge-awaiting "$repo" "$stage" >"$out" 2>&1 || rc=$?
  assert_moved_refused "ma-moved-ff" "$rc" "$out" "$dev_before" "$record_before"
}

case_ma_missing_head() {
  local out rc=0 dev_before record_before recorded_head_absent=true
  moved_after_record ff ma-missing-head
  state_apply_json "$yaml" 'del(.stages[0].integration.head)'
  dev_before="$(dev_tip)"
  record_before="$(record_json "$stage")"
  out="$scratch/$name/merge.out"
  git -C "$(work_dir_of "$stage")" status --porcelain=v1 -z --untracked-files=all >"$out.status-before" || die "could not snapshot the run worktree"
  "$pc" merge-awaiting "$repo" "$stage" >"$out" 2>&1 || rc=$?
  assert_moved_refused ma-missing-head "$rc" "$out" "$dev_before" "$record_before"
}

case_ma_moved_merge() {
  local out rc=0 dev_before record_before
  moved_after_record merge ma-moved-merge
  dev_before="$(dev_tip)"
  record_before="$(record_json "$stage")"
  out="$scratch/$name/merge.out"
  git -C "$(work_dir_of "$stage")" status --porcelain=v1 -z --untracked-files=all >"$out.status-before" || die "could not snapshot the run worktree"
  # The scan, with no stage named, takes the same rule.
  "$pc" merge-awaiting "$repo" >"$out" 2>&1 || rc=$?
  assert_moved_refused "ma-moved-merge" "$rc" "$out" "$dev_before" "$record_before"
}

case_ma_moved_detached() {
  local out rc=0 dev_before record_before
  moved_after_record detached ma-moved-detached
  dev_before="$(dev_tip)"
  record_before="$(record_json "$stage")"
  out="$scratch/$name/merge.out"
  git -C "$(work_dir_of "$stage")" status --porcelain=v1 -z --untracked-files=all >"$out.status-before" || die "could not snapshot the run worktree"
  "$pc" merge-awaiting "$repo" "$stage" >"$out" 2>&1 || rc=$?
  assert_moved_refused "ma-moved-detached" "$rc" "$out" "$dev_before" "$record_before"
}

# A run branch still at its recorded head lands, as today.
case_ma_unmoved() {
  local id=01-unmoved head out
  new_repo ma-unmoved
  card "$id" "$codex_worker" "$claude_worker" '- **Path claims:** work.txt'
  seed
  queue "$id"
  tick_until "the stage was not dispatched" "$(status_is "$id" in_progress)"
  work_as_worker "$id" work.txt 1 'verified change'
  tick_until "the verifier was not dispatched" "$(has_verifier "$id")"
  move_dev work.txt 9 'dev rewrote the last line'
  verdict "$id" PASS
  tick_until "the PASS was not consumed" "$(status_is "$id" completed)"
  [[ "$(st "$id" .integration.state)" == awaiting ]] || die "setup: an overlapping stage did not end awaiting"
  git -C "$repo" revert --no-edit "$(git -C "$repo" log -1 --format=%H --grep='^dev moves: work.txt' dev)" >/dev/null
  head="$(st "$id" .integration.head)"
  out="$scratch/$name/merge.out"
  "$pc" merge-awaiting "$repo" "$id" >"$out" 2>&1 || die "merge-awaiting refused a run branch still at its recorded head: $(tail -n 1 "$out")"
  in_dev "$head" || die "merge-awaiting did not land a run branch still at its recorded head"
  [[ "$(st "$id" .integration.state)" == merged ]] || die "merge-awaiting did not close the record to merged"
  on_dev work.txt 'verified change' || die "dev lacks the landed change"
}

# The tick rebases a disjoint run branch onto a moved base, but cannot
# fast-forward (the main checkout holds an uncommitted edit to a file the run
# branch changes). Its awaiting record must name the tip the run branch now
# stands at, so merge-awaiting lands it once the edit is cleared.
case_ma_after_tick_rebase() {
  local id=01-rebased tip head out
  new_repo ma-after-tick-rebase
  card "$id" "$codex_worker" "$claude_worker" '- **Path claims:** work.txt'
  seed
  queue "$id"
  tick_until "the stage was not dispatched" "$(status_is "$id" in_progress)"
  work_as_worker "$id" work.txt 1 'verified change'
  tick_until "the verifier was not dispatched" "$(has_verifier "$id")"
  move_dev other.txt 1 'dev moved after dispatch'
  edit_line "$repo/work.txt" 9 'operator edit in progress'
  verdict "$id" PASS
  tick_until "the PASS was not consumed" "$(status_is "$id" completed)"
  [[ "$(st "$id" .integration.state)" == awaiting ]] || die "setup: the rebased stage did not end awaiting ($(st "$id" .integration.state))"
  tip="$(branch_tip "autometta/$id")"
  git -C "$repo" merge-base --is-ancestor dev "$tip" || die "setup: the tick did not rebase the run branch onto the moved base"
  head="$(st "$id" .integration.head)"
  [[ -n "$head" && "$head" != "$tip" ]] || die "setup: the awaiting record's head is not the verified tip from before the rebase"
  [[ "$(st "$id" .integration.rebased_tip)" == "$tip" && "$(st "$id" .integration.rebased)" == true ]] \
    || die "the tick's awaiting record does not name the rebased run tip ${tip:0:7} the branch stands at (rebased_tip '$(st "$id" .integration.rebased_tip)')"
  git -C "$repo" checkout -q -- work.txt
  out="$scratch/$name/merge.out"
  "$pc" merge-awaiting "$repo" "$id" >"$out" 2>&1 || die "merge-awaiting refused the branch the tick rebased: $(tail -n 1 "$out")"
  in_dev "$tip" && [[ "$(st "$id" .integration.state)" == merged ]] || die "merge-awaiting did not land the branch the tick rebased"
}

# dev moved after dispatch with a change to the stage's own card and to
# other.txt; the run branch carries byte-identical changes to both, plus its
# own work. SAME says whether the card bytes match.
card_on_both_sides() {
  local same="$1" id=01-card work
  new_repo "$2"
  card "$id" "$codex_worker" "$claude_worker" '- **Path claims:** work.txt'
  seed
  queue "$id"
  tick_until "the stage was not dispatched" "$(status_is "$id" in_progress)"
  work="$(work_dir_of "$id")"
  printf '\nReferee ruling: the test changed.\n' >>"$work/stage-cards/$id.md"
  if [[ "$same" == same ]]; then
    work_as_worker "$id" work.txt 1 'verified change' other.txt 5 'the same line on both sides'
  else
    printf 'The run branch says more.\n' >>"$work/stage-cards/$id.md"
    work_as_worker "$id" work.txt 1 'verified change'
  fi
  tick_until "the verifier was not dispatched" "$(has_verifier "$id")"
  printf '\nReferee ruling: the test changed.\n' >>"$repo/stage-cards/$id.md"
  [[ "$same" != same ]] || edit_line "$repo/other.txt" 5 'the same line on both sides'
  git -C "$repo" commit -qam 'referee ruling on the base'
  verdict "$id" PASS
  tick_until "the PASS was not consumed" "$(status_is "$id" completed)"
  stage="$id"
}

case_overlap_identical() {
  card_on_both_sides same overlap-identical
  [[ "$(st "$stage" .integration.state)" == merged ]] \
    || die "a run branch whose shared paths hold the same bytes as the base was left $(st "$stage" .integration.state): $(grep -F 'overlapping path' "$scratch/$name/tick.log" | tail -n 1)"
  on_dev work.txt 'verified change' || die "dev lacks the stage's work"
  on_dev other.txt 'the same line on both sides' || die "dev lost the shared change to other.txt"
  on_dev "stage-cards/$stage.md" 'Referee ruling: the test changed.' || die "dev lost the card change"
  [[ "$(git -C "$repo" show "dev:stage-cards/$stage.md" | grep -c 'Referee ruling')" == 1 ]] || die "the card change is duplicated on dev"
  [[ -z "$(branch_tip "autometta/$stage")" ]] || die "the landed run branch was left standing"
}

# A real difference on a path both sides changed still parks, as today.
case_overlap_different() {
  card_on_both_sides different overlap-different
  [[ "$(st "$stage" .integration.state)" == awaiting ]] \
    || die "a run branch whose card differs from the base's was not left awaiting ($(st "$stage" .integration.state))"
  ! on_dev work.txt 'verified change' || die "an overlapping run branch landed"
  grep -Fq "overlapping path stage-cards/$stage.md" "$scratch/$name/tick.log" \
    || die "the tick did not name the overlapping card path"
}

case_overlap_mode() { check_entry_conflict mode; }
case_overlap_delete() { check_entry_conflict delete; }
check_entry_conflict() {
  local kind="$1" id=01-entry work base
  new_repo "overlap-$kind"
  card "$id" "$codex_worker" "$claude_worker" '- **Path claims:** work.txt, other.txt'
  seed
  queue "$id"
  tick_until "the stage was not dispatched" "$(status_is "$id" in_progress)"
  work="$(work_dir_of "$id")"
  if [[ "$kind" == mode ]]; then
    edit_line "$work/other.txt" 1 'shared bytes'
    chmod +x "$work/other.txt"
  else
    rm "$work/other.txt"
  fi
  work_as_worker "$id" work.txt 1 'verified change'
  tick_until "the verifier was not dispatched" "$(has_verifier "$id")"
  move_dev other.txt 1 'shared bytes'
  base="$(dev_tip)"
  verdict "$id" PASS
  tick_until "the PASS was not consumed" "$(status_is "$id" completed)"
  [[ "$(st "$id" .integration.state)" == awaiting && "$(dev_tip)" == "$base" ]] || die "$kind conflict did not preserve the base and awaiting record"
  grep -Fq "overlapping path other.txt" "$scratch/$name/tick.log" || die "$kind conflict was not reported on other.txt"
}

# A pipeline pair formed by the tick with the real launcher: the head is in
# verification when the tail starts.
case_pair_current_stage() {
  local head=01-head tail=02-tail head_verifier
  new_repo pair-current-stage
  card "$head" "$codex_worker" "$claude_worker" '- **Path claims:** head.txt'
  card "$tail" "$claude_worker" "$codex_worker" '- **Path claims:** tail.txt'
  seed
  queue "$head" "$tail"
  tick_until "the head was not dispatched" "$(status_is "$head" in_progress)"
  [[ "$(top .current_stage)" == "$head" ]] || die "a lone worker start no longer leaves current_stage on its stage ($(top .current_stage))"
  work_as_worker "$head" head.txt 1 'head change'
  tick_until "the head verifier was not dispatched" "$(has_verifier "$head")"
  head_verifier="$(st "$head" .verifier_pid)"
  tick_until "the pair did not form" "$(status_is "$tail" in_progress)"
  [[ -n "$(st "$tail" .worker_pid)" ]] || die "setup: the tail has no worker_pid; the launcher did not start it"
  [[ "$(top .current_stage)" == "$head" ]] \
    || die "starting the tail moved current_stage to '$(top .current_stage)' while the head $head is in verification"
  work_as_worker "$tail" tail.txt 1 'tail change'
  tick
  tick
  alive "$head_verifier" || die "setup: the head's verifier stopped on its own"
  ! grep -Fxq "$tail" "$marks/verifier-starts" || die "the tail's verifier started while its head was still in verification"
  [[ "$(st "$head" .status)" == in_progress ]] || die "the head left in_progress before its verdict ($(st "$head" .status))"
  [[ "$(top .current_stage)" == "$head" ]] || die "current_stage moved to '$(top .current_stage)' while the head is in verification"
  verdict "$head" PASS
  tick_until "the head's PASS was not consumed" "$(status_is "$head" completed)"
  [[ "$(st "$head" .integration.state)" == merged ]] || die "the head did not land ($(st "$head" .integration.state))"
  tick_until "the tail's verifier was not started after its head landed" "$(has_verifier "$tail")"
  grep -Fxq 'head change' "$marks/$tail-verified/head.txt" || die "the tail was verified on a tree without its landed head"
  verdict "$tail" PASS
  tick_until "the tail's PASS was not consumed" "$(status_is "$tail" completed)"
  [[ "$(st "$tail" .integration.state)" == merged ]] || die "the tail did not land ($(st "$tail" .integration.state))"
  on_dev head.txt 'head change' && on_dev tail.txt 'tail change' || die "dev lacks a landed change"
}

all_cases=(ma-moved-ff ma-moved-merge ma-moved-detached ma-missing-head ma-unmoved ma-after-tick-rebase
  overlap-identical overlap-different overlap-mode overlap-delete pair-current-stage)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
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
  printf 'PASS: 215-landing-correctness: merge-awaiting lands only the recorded head, identical bytes are not an overlap, and a pipeline tail neither moves current_stage nor reaches its verifier before its head (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 215-landing-correctness\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
