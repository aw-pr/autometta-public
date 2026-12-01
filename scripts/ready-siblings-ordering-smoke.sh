#!/usr/bin/env bash
# Ordinary regressions for the ready-sibling pair path: a card with two
# Dispatch lines is refused at admission, a tail is paired only on its head's
# recorded dispatch base tip (including when the base moves during admission),
# legacy claims-only pairs ignore that tip, a tail never lands ahead of its
# head by the tick or by merge-awaiting, a linked tail lands behind a merged
# head only after a computable file-disjoint comparison, a failed head releases
# its tail, a head landed by merge-awaiting while its tail worked still forces
# the tail's rebase, a linked tail without its run worktree stalls, and every pair
# transition validates against the state schema.
# AUTOMETTA-CONTRACT-NONE reason=ordinary regression for repairs, no frozen acceptance
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$script_dir/.." && pwd -P)"
smoke_tmp="$(mktemp -d)"
trap 'rm -rf "$smoke_tmp"' EXIT
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$smoke_tmp/controller" PHAT_CONTROLLER_HOME="$smoke_tmp/controller"
mkdir -p "$smoke_tmp/controller"
# shellcheck source=./tick.sh
source "$script_dir/tick.sh"
eval "real_$(declare -f ensure_run_worktree)"
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
network_preflight_ok() { return 0; }
ensure_run_worktree() { printf '%s\n' "$1"; }
spawn_worker_for_stage() { touch "$fixture_repo/spawned"; }

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3 (got '$1', want '$2')"; }
commit_all() { git -C "$1" -c user.name=Fixture -c user.email=fixture@local commit -qm "$2"; }

write_card() {
  local card="$1" id="$2" worker="$3" verifier="$4"
  shift 4
  printf '# Fixture\n- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>\n- **Worker:** %s Fixture\n- **Verifier:** %s Fixture\n' "$worker" "$verifier" >"$card"
  [[ $# -eq 0 ]] || printf '%s\n' "$@" >>"$card"
  : "$id"
}

new_fixture() {
  fixture_repo="$smoke_tmp/$1"
  fixture_state="$fixture_repo/state/state.yaml"
  mkdir -p "$fixture_repo/state" "$fixture_repo/stage-cards"
  git -C "$fixture_repo" init -qb dev
  git -C "$fixture_repo" config user.name Fixture
  git -C "$fixture_repo" config user.email fixture@local
  printf 'state/\nspawned\n' >"$fixture_repo/.gitignore"
  write_card "$fixture_repo/stage-cards/01-parent.md" 01-parent Codex Claude '- **Dispatch:** serial'
  write_card "$fixture_repo/stage-cards/02-head.md" 02-head Codex Claude \
    '- **Dispatch:** pipeline' '- **Path claims:** head.txt' '- **Depends on:** 01-parent'
  write_card "$fixture_repo/stage-cards/03-tail.md" 03-tail Claude Codex \
    '- **Dispatch:** pipeline' '- **Path claims:** tail.txt' '- **Depends on:** 01-parent'
  git -C "$fixture_repo" add .gitignore stage-cards
  commit_all "$fixture_repo" seed
  fixture_tip="$(git -C "$fixture_repo" rev-parse HEAD)"
  printf '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}\n' >"$fixture_state"
  printf '{"total_tokens":100}\n' >"$fixture_repo/state/cost-log.jsonl"
  printf '{"token_cap_total":4000,"tokens_spent":0,"consecutive_failures":0}\n' >"$fixture_repo/state/budget.json"
  for id in 01-parent 02-head 03-tail; do
    "$root/scripts/add-stage.sh" "$fixture_repo" "$fixture_repo/stage-cards/$id.md" >/dev/null
  done
  TIP="$fixture_tip" yq -i '
    .stages[0].status = "completed" | .stages[0].commit = strenv(TIP)
    | .stages[0].integration = {"state":"merged","head":strenv(TIP)}
    | .current_stage = "02-head" | .stages[1].status = "in_progress"
    | .stages[1].base_branch = "dev" | .stages[1].dispatch_base_tip = strenv(TIP)' "$fixture_state"
}

duplicate_dispatch_refused() {
  local order first second
  for order in 'pipeline:serial' 'serial:pipeline'; do
    first="${order%%:*}"
    second="${order##*:}"
    new_fixture "dup-${first}-${second}"
    write_card "$fixture_repo/stage-cards/04-dup.md" 04-dup Claude Codex \
      "- **Dispatch:** $first" "- **Dispatch:** $second" '- **Path claims:** dup.txt' '- **Depends on:** 01-parent'
    local before after rc=0
    before="$(shasum -a 256 <"$fixture_state")"
    "$root/scripts/add-stage.sh" "$fixture_repo" "$fixture_repo/stage-cards/04-dup.md" >/dev/null 2>&1 || rc=$?
    after="$(shasum -a 256 <"$fixture_state")"
    [[ "$rc" != 0 ]] || fail "card with Dispatch ${first} then ${second} was admitted"
    assert_eq "$after" "$before" "queue changed after refusing duplicate Dispatch (${first}, ${second})"
  done
}

moved_base_does_not_pair() {
  new_fixture moved-base
  printf 'moved\n' >"$fixture_repo/moved.txt"
  git -C "$fixture_repo" add moved.txt
  commit_all "$fixture_repo" 'dev moves after the head dispatched'
  if pipeline_try_dispatch_tail "$fixture_repo" "$fixture_state" 02-head ""; then
    fail "tail paired on a base that moved after the head dispatched"
  fi
  [[ ! -e "$fixture_repo/spawned" ]] || fail "tail worker spawned on a moved base"
  state_json "$fixture_state" | jq -e '.stages[2].status == "pending" and .pipeline_pair == null' >/dev/null \
    || fail "tail did not stay pending for serial dispatch"
}

unmoved_base_still_pairs() {
  new_fixture unmoved-base
  pipeline_try_dispatch_tail "$fixture_repo" "$fixture_state" 02-head "" >/dev/null \
    || fail "tail did not pair on the head's dispatch base tip"
  [[ -e "$fixture_repo/spawned" ]] || fail "tail worker was not spawned"
}

tail_landing_fixture() {
  new_fixture "$1"
  local work
  work="$(worktree_path_for_stage "$fixture_repo" 03-tail)"
  git -C "$fixture_repo" worktree add -q -b autometta/03-tail "$work" dev
  printf 'tail work\n' >"$work/tail.txt"
  TIP="$fixture_tip" yq -i '
    .stages[2].status = "in_progress" | .stages[2].base_branch = "dev"
    | .stages[2].worker = "Claude Fixture <claude-fixture@local>"
    | .stages[2].verifier = "Codex Fixture <codex-fixture@local>"
    | .stages[2].dispatch_base_tip = strenv(TIP) | .stages[2].lands_after = "02-head"
    | .stages[1].status = "completed" | .stages[1].commit = strenv(TIP)
    | .pipeline_pair = {"head":"02-head","tail":"03-tail","base_tip":strenv(TIP),"phase":"workers-overlapped","rebase_required":false}
    | .current_stage = "03-tail"' "$fixture_state"
  mkdir -p "$fixture_repo/state/verifiers"
  jq -n '{overall:"PASS",headline:"tail",criteria:[]}' >"$fixture_repo/state/verifiers/03-tail.json"
}

tail_waits_behind_awaiting_head() {
  tail_landing_fixture awaiting-head
  yq -i '.stages[1].integration = {"state":"awaiting","head":"x"}' "$fixture_state"
  pipeline_after_head_resolution "$fixture_state" 02-head
  assert_eq "$(state_json "$fixture_state" | jq -r '.pipeline_pair.phase')" head-awaiting "pair phase after awaiting head"
  local dev_before
  dev_before="$(git -C "$fixture_repo" rev-parse dev)"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(git -C "$fixture_repo" rev-parse dev)" "$dev_before" "tail landed on dev ahead of its awaiting head"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" awaiting "tail integration state"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].status')" completed "tail verdict is still recorded"
}

# The head's change lands on dev as a real commit, recorded the way a landing
# records it: the diff runs from the head's dispatch base tip to its run tip.
land_fixture_head() {
  local file="$1" head_commit
  printf 'head work\n' >"$fixture_repo/$file"
  git -C "$fixture_repo" add "$file"
  commit_all "$fixture_repo" "02-head: fixture"
  head_commit="$(git -C "$fixture_repo" rev-parse HEAD)"
  TIP="$fixture_tip" HEAD_COMMIT="$head_commit" yq -i '
    .stages[1].dispatch_base_tip = strenv(TIP) | .stages[1].commit = strenv(HEAD_COMMIT)
    | .stages[1].integration = {"state":"merged","base_branch":"dev","run_branch":"autometta/02-head","head":strenv(HEAD_COMMIT)}' "$fixture_state"
}

tail_lands_after_merged_head() {
  tail_landing_fixture merged-head
  land_fixture_head head.txt
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" merged "tail integration state behind a merged, file-disjoint head"
  [[ "$(git -C "$fixture_repo" show dev:tail.txt 2>/dev/null)" == "tail work" ]] || fail "tail did not land behind a merged head"
  [[ "$(git -C "$fixture_repo" show dev:head.txt 2>/dev/null)" == "head work" ]] || fail "dev lost the head's change"
  state_json "$fixture_state" | jq -e '.stages[2] | has("lands_after") | not' >/dev/null \
    || fail "the order link survived the tail's rebase onto its landed head"
}

tail_held_when_it_changes_its_merged_heads_file() {
  tail_landing_fixture same-file
  printf 'tail edit\n' >"$(worktree_path_for_stage "$fixture_repo" 03-tail)/shared.txt"
  land_fixture_head shared.txt
  local dev_before
  dev_before="$(git -C "$fixture_repo" rev-parse dev)"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(git -C "$fixture_repo" rev-parse dev)" "$dev_before" "tail landed with a file its head changed"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" awaiting "same-file tail integration state"
}

# A head that ended awaiting and then landed through merge-awaiting while its
# tail worked: the tail's rebase is read from the head's live integration
# record, not from the stale head-awaiting phase.
head_landed_after_awaiting_fixture() {
  tail_landing_fixture "$1"
  rm -f "$fixture_repo/state/verifiers/03-tail.json"
  yq -i '.stages[1].integration = {"state":"awaiting","head":"x"}' "$fixture_state"
  pipeline_after_head_resolution "$fixture_state" 02-head
  assert_eq "$(state_json "$fixture_state" | jq -r '.pipeline_pair.phase')" head-awaiting "pair phase after awaiting head"
  land_fixture_head "$2"
}

tail_rebased_when_awaiting_head_lands_mid_flight() {
  head_landed_after_awaiting_fixture mid-flight-disjoint head.txt
  pipeline_prepare_tail_rebase "$fixture_repo" "$fixture_state" 03-tail || fail "the disjoint tail was not rebased"
  assert_eq "$(state_json "$fixture_state" | jq -r '.pipeline_pair.phase')" tail-rebased "pair phase after a mid-flight head landing"
  assert_eq "$(cat "$(worktree_path_for_stage "$fixture_repo" 03-tail)/head.txt")" "head work" "rebased tail tree lacks its landed head"
  validate_state "after a mid-flight head landing"
}

tail_stalls_when_awaiting_head_lands_mid_flight_on_its_file() {
  head_landed_after_awaiting_fixture mid-flight-same-file shared.txt
  printf 'tail edit\n' >"$(worktree_path_for_stage "$fixture_repo" 03-tail)/shared.txt"
  local rc=0
  pipeline_prepare_tail_rebase "$fixture_repo" "$fixture_state" 03-tail || rc=$?
  assert_eq "$rc" 1 "tail rebase result on a shared file"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].status')" stalled "tail status on a shared file"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].stall_marker')" pipeline-actual-diff-overlap:shared.txt "stall marker"
}

tail_held_when_head_diff_cannot_be_computed() {
  tail_landing_fixture unreadable-head
  land_fixture_head head.txt
  yq -i '.stages[1].integration.head = "0000000000000000000000000000000000000000"' "$fixture_state"
  local dev_before
  dev_before="$(git -C "$fixture_repo" rev-parse dev)"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(git -C "$fixture_repo" rev-parse dev)" "$dev_before" "tail landed although its head's landed diff could not be read"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" awaiting "tail integration state with an unreadable head commit"
  yq -i 'del(.stages[1].dispatch_base_tip)' "$fixture_state"
  [[ -n "$(pipeline_tail_landing_hold_reason "$fixture_repo" "$fixture_state" 03-tail dev autometta/03-tail || true)" ]] \
    || fail "tail was not held when its head records no dispatch base tip"
}

failed_head_releases_tail_for_good() {
  tail_landing_fixture failed-head
  yq -i '.stages[1].status = "verifier_failed" | del(.pipeline_pair)' "$fixture_state"
  pipeline_after_member_failure "$fixture_state" 02-head
  state_json "$fixture_state" | jq -e '.stages[2] | has("lands_after") | not' >/dev/null \
    || fail "the order link survived the head's consumed failure"
  yq -i '.stages[1].status = "pending"' "$fixture_state"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" merged "released tail integration state after its head was requeued"
}

failed_head_swept_at_next_fire() {
  tail_landing_fixture swept-head
  yq -i '.stages[1].status = "stalled"' "$fixture_state"
  pipeline_release_tails_of_failed_heads "$fixture_state"
  state_json "$fixture_state" | jq -e '.stages[2] | has("lands_after") | not' >/dev/null \
    || fail "the order link to a stalled head was not swept"
}

superseded_head_releases_without_dropping() {
  tail_landing_fixture superseded-head
  yq -i '.stages[1].status = "superseded"' "$fixture_state"
  pipeline_release_tails_of_failed_heads "$fixture_state"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].lands_after')" 02-head "order link after its head was superseded"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" merged "tail integration state behind a superseded head"
}

linked_tail_without_worktree_stalls() {
  tail_landing_fixture missing-worktree
  record_stage_integration "$fixture_state" 02-head \
    "$(integration_record awaiting dev autometta/02-head "$fixture_tip" "")"
  git -C "$fixture_repo" worktree remove --force "$(worktree_path_for_stage "$fixture_repo" 03-tail)"
  printf 'operator edit\n' >"$fixture_repo/operator.txt"
  local dev_before
  dev_before="$(git -C "$fixture_repo" rev-parse dev)"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(git -C "$fixture_repo" rev-parse dev)" "$dev_before" "a linked tail without its run worktree moved dev"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].status')" stalled "status of a linked tail without its run worktree"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].stall_marker')" pipeline-tail-run-worktree-missing "stall marker"
  [[ -z "$(git -C "$fixture_repo" log --format=%H dev -- operator.txt)" ]] || fail "the operator's file was committed under the tail"
  validate_state "linked tail stalled without its run worktree"
}

validate_state() {
  local label="$1" py='' candidate
  for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
    if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then py="$candidate"; break; fi
  done
  [[ -n "$py" ]] || fail "no python with jsonschema and yaml; put one on PATH (for example the jupyterlab libexec interpreter)"
  "$py" -I - "$root/schemas/state.yaml.json" "$fixture_state" <<'PY' || fail "state fails schema validation: ${label}"
import json, sys, yaml, jsonschema
schema = json.load(open(sys.argv[1]))
errors = list(jsonschema.Draft202012Validator(schema).iter_errors(yaml.safe_load(open(sys.argv[2]))))
for e in errors[:5]:
    print(f"  {list(e.path)}: {e.message}", file=sys.stderr)
sys.exit(1 if errors else 0)
PY
}

base_moves_during_admission() {
  new_fixture admission-race
  local real_network_preflight_ok
  real_network_preflight_ok="$(declare -f network_preflight_ok)"
  ensure_run_worktree() { real_ensure_run_worktree "$@"; }
  network_preflight_ok() {
    printf 'moved\n' >"$fixture_repo/moved.txt"
    git -C "$fixture_repo" add moved.txt
    commit_all "$fixture_repo" 'dev moves during network preflight'
    return 0
  }
  local rc=0
  pipeline_try_dispatch_tail "$fixture_repo" "$fixture_state" 02-head "" >/dev/null 2>&1 || rc=$?
  ensure_run_worktree() { printf '%s\n' "$1"; }
  eval "$real_network_preflight_ok"
  [[ "$rc" != 0 ]] || fail "tail paired although the base moved during admission"
  [[ ! -e "$fixture_repo/spawned" ]] || fail "tail worker spawned on a base that moved during admission"
  [[ ! -d "$(worktree_path_for_stage "$fixture_repo" 03-tail)" ]] || fail "tail worktree left standing after the base moved"
  git -C "$fixture_repo" rev-parse -q --verify refs/heads/autometta/03-tail >/dev/null \
    && fail "tail run branch left standing after the base moved"
  state_json "$fixture_state" | jq -e '.stages[2].status == "pending" and .pipeline_pair == null' >/dev/null \
    || fail "tail did not stay pending after the base moved during admission"
}

legacy_claims_pair_ignores_moved_base() {
  fixture_repo="$smoke_tmp/legacy-pair"
  fixture_state="$fixture_repo/state/state.yaml"
  mkdir -p "$fixture_repo/state" "$fixture_repo/stage-cards"
  git -C "$fixture_repo" init -qb dev
  printf 'state/\nspawned\n' >"$fixture_repo/.gitignore"
  write_card "$fixture_repo/stage-cards/02-head.md" 02-head Codex Claude '- **Path claims:** head.txt'
  write_card "$fixture_repo/stage-cards/03-tail.md" 03-tail Claude Codex '- **Path claims:** tail.txt'
  git -C "$fixture_repo" add .gitignore stage-cards
  commit_all "$fixture_repo" seed
  local tip
  tip="$(git -C "$fixture_repo" rev-parse HEAD)"
  printf '{"stages":[],"current_stage":null}\n' >"$fixture_state"
  printf '{"total_tokens":100}\n' >"$fixture_repo/state/cost-log.jsonl"
  printf '{"token_cap_total":4000,"tokens_spent":0,"consecutive_failures":0}\n' >"$fixture_repo/state/budget.json"
  for id in 02-head 03-tail; do
    "$root/scripts/add-stage.sh" "$fixture_repo" "$fixture_repo/stage-cards/$id.md" >/dev/null
  done
  state_json "$fixture_state" | jq -e '[.stages[] | has("dispatch")] | any | not' >/dev/null \
    || fail "legacy fixture rows unexpectedly carry a dispatch field"
  TIP="$tip" yq -i '.current_stage = "02-head" | .stages[0].status = "in_progress"
    | .stages[0].base_branch = "dev" | .stages[0].dispatch_base_tip = strenv(TIP)' "$fixture_state"
  printf 'moved\n' >"$fixture_repo/moved.txt"
  git -C "$fixture_repo" add moved.txt
  commit_all "$fixture_repo" 'dev moves after the legacy head dispatched'
  pipeline_try_dispatch_tail "$fixture_repo" "$fixture_state" 02-head "" >/dev/null 2>&1 \
    || fail "legacy claims-only pair was refused after the base moved"
  [[ -e "$fixture_repo/spawned" ]] || fail "legacy claims-only tail worker was not spawned"
}

# A paired fixture with real run branches: head awaiting integration (in
# conflict with a moved dev when $2 is "conflict"), tail verified and held.
awaiting_pair_fixture() {
  new_fixture "$1"
  pipeline_try_dispatch_tail "$fixture_repo" "$fixture_state" 02-head "" >/dev/null \
    || fail "fixture pair did not form"
  validate_state "pair formation"
  local head_work tail_work head_tip
  head_work="$(worktree_path_for_stage "$fixture_repo" 02-head)"
  tail_work="$(worktree_path_for_stage "$fixture_repo" 03-tail)"
  git -C "$fixture_repo" worktree add -q -b autometta/02-head "$head_work" "$fixture_tip"
  printf 'head work\n' >"$head_work/head.txt"
  git -C "$head_work" add head.txt
  commit_all "$head_work" 'head work'
  head_tip="$(git -C "$head_work" rev-parse HEAD)"
  fixture_head_tip="$head_tip"
  git -C "$fixture_repo" worktree add -q -b autometta/03-tail "$tail_work" "$fixture_tip"
  printf 'tail work\n' >"$tail_work/tail.txt"
  if [[ "$2" == conflict ]]; then
    printf 'dev head\n' >"$fixture_repo/head.txt"
    git -C "$fixture_repo" add head.txt
  else
    printf 'moved\n' >"$fixture_repo/moved.txt"
    git -C "$fixture_repo" add moved.txt
  fi
  commit_all "$fixture_repo" 'dev moves while the pair runs'
  TIP="$fixture_tip" HEADTIP="$head_tip" yq -i '
    .stages[1].status = "completed" | .stages[1].commit = strenv(HEADTIP)
    | .stages[2].worker = "Claude Fixture <claude-fixture@local>"
    | .stages[2].verifier = "Codex Fixture <codex-fixture@local>"' "$fixture_state"
  record_stage_integration "$fixture_state" 02-head \
    "$(integration_record awaiting dev autometta/02-head "$head_tip" "")"
  pipeline_after_head_resolution "$fixture_state" 02-head
  assert_eq "$(state_json "$fixture_state" | jq -r '.pipeline_pair.phase')" head-awaiting "pair phase after awaiting head"
  validate_state "head awaiting"
  mkdir -p "$fixture_repo/state/verifiers"
  jq -n '{overall:"PASS",headline:"tail",criteria:[]}' >"$fixture_repo/state/verifiers/03-tail.json"
  _process_verifier_artefact "$fixture_repo" "$fixture_state" 03-tail state/verifiers/03-tail.json ""
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" awaiting "tail integration state"
  validate_state "tail held behind awaiting head"
  pipeline_after_tail_resolution "$fixture_state" 03-tail
  state_json "$fixture_state" | jq -e '.pipeline_pair == null' >/dev/null || fail "pair record survived the tail verdict"
  validate_state "pair cleared after tail verdict"
}

run_merge_awaiting() {
  AUTOMETTA_CONTROLLER_HOME="$smoke_tmp/controller" "$root/scripts/phat-controller.sh" merge-awaiting "$@" >/dev/null 2>&1 || true
}

merge_awaiting_keeps_tail_behind_conflicted_head() {
  awaiting_pair_fixture conflicted-head conflict
  run_merge_awaiting "$fixture_repo"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[1].integration.state')" awaiting "conflicted head integration state"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" awaiting "tail integration state after merge-awaiting"
  git -C "$fixture_repo" merge-base --is-ancestor autometta/03-tail dev \
    && fail "merge-awaiting landed the tail ahead of its conflicted head"
  run_merge_awaiting "$fixture_repo" 03-tail
  git -C "$fixture_repo" merge-base --is-ancestor autometta/03-tail dev \
    && fail "merge-awaiting named for the tail landed it ahead of its conflicted head"
  validate_state "after merge-awaiting on a conflicted head"
}

merge_awaiting_lands_head_then_tail() {
  awaiting_pair_fixture clean-head clean
  run_merge_awaiting "$fixture_repo" 03-tail
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" awaiting "tail named first must still wait for its head"
  run_merge_awaiting "$fixture_repo"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[1].integration.state')" merged "head integration state"
  assert_eq "$(state_json "$fixture_state" | jq -r '.stages[2].integration.state')" merged "tail integration state after its head landed"
  git -C "$fixture_repo" merge-base --is-ancestor "$fixture_head_tip" dev || fail "head is not on dev"
  git -C "$fixture_repo" merge-base --is-ancestor "$(git -C "$fixture_repo" log -1 --format=%H --grep=03-tail dev)" dev
  validate_state "after ordered merge-awaiting"
}

duplicate_dispatch_refused
moved_base_does_not_pair
unmoved_base_still_pairs
base_moves_during_admission
legacy_claims_pair_ignores_moved_base
merge_awaiting_keeps_tail_behind_conflicted_head
merge_awaiting_lands_head_then_tail
tail_waits_behind_awaiting_head
tail_lands_after_merged_head
tail_held_when_it_changes_its_merged_heads_file
tail_held_when_head_diff_cannot_be_computed
tail_rebased_when_awaiting_head_lands_mid_flight
tail_stalls_when_awaiting_head_lands_mid_flight_on_its_file
failed_head_releases_tail_for_good
failed_head_swept_at_next_fire
superseded_head_releases_without_dropping
linked_tail_without_worktree_stalls
echo 'PASS: ready sibling duplicate Dispatch, moved base, legacy pairs, landing order, order link and schema'
