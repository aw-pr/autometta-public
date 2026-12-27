#!/usr/bin/env bash
# Frozen contract for stage card 451. A candidate the contract check refuses
# only because two other files already disagreed is a card conflict: no fixer
# or referee is started on it. And a class hand-off that opens no loop leaves
# nothing behind to stop the next one.
#
# The gate cases use card 199's fixture and the stale-marker case card 344's
# and the referee fixture, each read from a pinned commit of this repository.
# The tick, the checker, admission and the verifier spawn are the real ones;
# provider CLIs are stubs that record whether an agent was started. Offline.
#
# Usage: card-conflict-opens-no-loop-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
outer="$(cd "$outer" && pwd -P)"
trap 'chmod -R u+w "$outer" 2>/dev/null || true; rm -rf "$outer"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/451-card-conflict-opens-no-loop.md
only="${1:-}"
die() { printf '%s\n' "$1" >&2; exit 1; }
old_smoke=scripts/old-smoke.sh
old_card=stage-cards/00-old.md
opt_out="# AUTOMETTA-CONTRACT-""NONE reason=regression suite"

gate_fixture() {
  scratch="$outer/$1"
  mkdir -p "$scratch"
  fail() { die "$1"; }
  git -C "$root" show f0ee1f6ed1cf3b2630341926cf7eb7c5b539694e:scripts/contract-check-fails-attempt-contract-smoke.sh |
    sed -n '/^validator=""/,/^# (a) The candidate changes/p' >"$scratch/fixture.sh"
  # shellcheck disable=SC1091
  source "$scratch/fixture.sh"
  open_case "$1" "$tree"
}
# The fixture's subscriber, with a card whose fix loop could open and an older
# smoke and card seeded by base_files before anything is queued.
seed() {
  eval "fixture_$(declare -f write_card)"
  write_card() {
    fixture_write_card "$@"
    printf -- '- **Spend basis:** 4M cache-inclusive tokens per pair.\n' >>"$repo/stage-cards/$1.md"
    mkdir -p "$repo/scripts"
    base_files
  }
  build_subscriber ""
  run_worker
  expect_candidate_only_refusal
  fire
  verdict="$repo/state/verifiers/$stage.json"
  [[ -s "$verdict" ]] || die "setup: the tick wrote no verdict; status $(st "$stage" .status)"
}
opted_out_smoke() { printf '#!/usr/bin/env bash\n%s\nexit 0\n' "$opt_out" >"$repo/$1"; }
frozen_smoke() { printf '#!/usr/bin/env bash\n# %sBEGIN card=%s\ntrue\n# %sEND\n' "$mark" "$2" "$mark" >"$repo/$1"; }
# older_card CARD TEST-FILE DIGEST
older_card() { printf '# Older card\n\n## Contract test\n\n- **Test file:** `%s`\n- **Assertions digest:** %s\n' "$2" "$3" >"$repo/$1"; }
class() { jq -r '[.criteria[] | select(.verdict == "FAIL") | .failure_class] | join(",")' "$verdict"; }
admission() { state_json "$state" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | .fix_loop_admission$1 // empty"; }
state_row_valid() {
  state_json "$state" | "$validator" -I -c '
import json, sys, jsonschema
schema = json.load(open(sys.argv[1]))
row = schema["properties"]["stages"]["items"]["properties"]["fix_loop_admission"]
found = [s["fix_loop_admission"] for s in json.load(sys.stdin)["stages"] if "fix_loop_admission" in s]
assert found
jsonschema.Draft202012Validator(row).validate(found[0])' "$root/schemas/state.yaml.json" 2>/dev/null
}

# expect_conflict PATH CARD...: the verdict and the record name every pair.
expect_conflict() {
  local word note
  [[ "$(class)" == card ]] || die "the refusal is classed '$(class)', not card"
  schema_valid "$verdict" || die "the verdict fails schemas/verifier.json"
  [[ "$(st "$stage" .status)" == verifier_failed ]] || die "the stage ended '$(st "$stage" .status)', not verifier_failed"
  [[ -z "$(st "$stage" .fix_loop)" && -z "$(st "$stage" .referee_round)" && -z "$(st "$stage" .fixer_pid)" ]] \
    || die "a fix loop, referee or fixer was started for a card conflict"
  [[ "$(admission .rule)" == card-conflict ]] || die "the stage records rule '$(admission .rule)', not card-conflict"
  state_row_valid || die "the fix_loop_admission record fails schemas/state.yaml.json"
  for word in "$1" "$2"; do
    [[ "$(admission .detail)" == *"$word"* ]] || die "the recorded detail does not name $word: $(admission .detail)"
  done
  for word in "$@"; do
    jq -r '.criteria[] | select(.verdict == "FAIL") | .evidence' "$verdict" | grep -F -- "$word" >/dev/null || die "the evidence does not name $word"
  done
  [[ "$(jq -r .consecutive_failures "$budget")" == 1 && "$(jq -r .halted "$budget")" == false ]] || die "the failure was not counted once, or the repo halted"
  [[ -n "$(st "$stage" .wip_commit)" ]] || die "the worker's candidate was not preserved"
  escalations_scan "$repo" >/dev/null 2>&1 || true
  note="$(cat "$AUTOMETTA_HOME"/escalations/pending/*"$stage"*.md 2>/dev/null || true)"
  [[ "$note" == *"No fix loop opened: card-conflict."* ]] || die "the escalation does not say why no loop opened"
  fire
  [[ "$(st "$next" .status)" == in_progress ]] || die "the next stage was not dispatched on the following fire"
  [[ ! -e "$STUB_MARKS/verifier-started" && ! -e "$STUB_MARKS/agent-started" ]] || die "an agent was started for a card conflict"
}
expect_implementation() {
  [[ "$(class)" == implementation ]] || die "$1 is classed '$(class)', not implementation"
  [[ "$(st "$stage" '.fix_loop.state')" == open ]] || die "$1 did not open a fix loop: $(admission .detail)"
}

case_card_conflict() {
  gate_fixture card-conflict
  base_files() { opted_out_smoke "$old_smoke"; older_card "$old_card" "$old_smoke" 'permitted on both credentials; api-sdk'; }
  worker_change() { printf 'feature v2\n' >"$1/src/feature.txt"; printf '# touched\n' >>"$1/$old_smoke"; }
  seed
  expect_conflict "$old_smoke" "$old_card"
}

case_two_card_conflicts() {
  gate_fixture two-card-conflicts
  base_files() {
    opted_out_smoke "$old_smoke"
    older_card "$old_card" "$old_smoke" 'see the prose above'
    opted_out_smoke scripts/other-smoke.sh
    older_card stage-cards/00-other.md scripts/other-smoke.sh 'see the prose above'
  }
  worker_change() { printf '# touched\n' >>"$1/$old_smoke"; printf '# touched\n' >>"$1/scripts/other-smoke.sh"; }
  seed
  expect_conflict "$old_smoke" "$old_card" scripts/other-smoke.sh stage-cards/00-other.md
}

# The checker prints the same sentence when the candidate itself strips a
# frozen block and opts the file out. That is the worker's doing.
case_worker_opts_a_frozen_test_out() {
  gate_fixture worker-opts-out
  base_files() { frozen_smoke "$old_smoke" "$old_card"; older_card "$old_card" "$old_smoke" "\`$("$checker" print "$repo/$old_smoke")\`"; }
  worker_change() { printf '#!/usr/bin/env bash\n%s\nexit 0\n' "$opt_out" >"$1/$old_smoke"; }
  seed
  jq -r '.criteria[].evidence' "$verdict" | grep -F "NONE contradicts $old_card" >/dev/null || die "setup: the checker did not report a contradiction"
  expect_implementation "a frozen test the worker opted out"
}

# So is a contradiction the candidate wrote into the other card.
case_worker_edits_the_other_card() {
  gate_fixture worker-edits-card
  base_files() { opted_out_smoke "$old_smoke"; older_card "$old_card" None 'None (no contract test)'; }
  worker_change() {
    printf '# touched\n' >>"$1/$old_smoke"
    printf '# Older card\n\n## Contract test\n\n- **Test file:** `%s`\n- **Assertions digest:** prose\n' "$old_smoke" >"$1/$old_card"
  }
  seed
  jq -r '.criteria[].evidence' "$verdict" | grep -F "NONE contradicts $old_card" >/dev/null || die "setup: the checker did not report a contradiction"
  expect_implementation "a contradiction the worker wrote"
}

case_conflict_beside_a_defect() {
  gate_fixture conflict-and-defect
  base_files() { opted_out_smoke "$old_smoke"; older_card "$old_card" "$old_smoke" 'see the prose above'; }
  worker_change() { printf '# touched\n' >>"$1/$old_smoke"; printf '#!/usr/bin/env bash\nexit 0\n' >"$1/scripts/unmarked-smoke.sh"; }
  seed
  jq -r '.criteria[].evidence' "$verdict" | grep -F "NONE contradicts $old_card" >/dev/null || die "setup: the checker did not report a contradiction"
  jq -r '.criteria[].evidence' "$verdict" | grep -F 'scripts/unmarked-smoke.sh: no ' >/dev/null || die "setup: the checker did not report the second finding"
  expect_implementation "a conflict beside a defect of the candidate"
}

# The tick starts a referee and dies before it opens the loop. The next fire
# collects the ruling with no loop open. Whatever that leaves must not stop
# the referee a later failure of the same stage is due. No tick is killed here:
# the loop is opened, and everything the opening wrote is then put back, which
# is the state such a death leaves. current_stage tells the two apart: opening
# clears it, and a dead tick leaves it naming the stage.
case_a_declined_hand_off_is_forgotten() {
  local case_name=declined rc=0 prior decision before
  git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/referee-contract-smoke.sh |
    sed '/^root=/d; /^all_cases=/,$d' >"$outer/setup"
  # The fixture's own exit trap would replace this case's exit status.
  export TMPDIR="$outer"
  # shellcheck disable=SC1091
  source "$outer/setup"
  trap - EXIT
  fixture "$sol" $'- **Amendment authority:** decide-and-flag\n- **Loop allowance:** 9000000'
  decision="$repo/state/uat/$stage/referee/1/decision.json"
  prior="$(git -C "$repo" commit-tree "$base^{tree}" -p "$base" -m predecessor)"
  git -C "$repo" merge --ff-only "$prior" >/dev/null
  git -C "$work" rebase --onto "$prior" "$base" >/dev/null
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" update-ref "refs/heads/wip/$stage-attempt-1" "$wip"
  state_apply_json "$yaml" '.stages[0] |= (.lands_after="98-head" | .wip_commit=$wip)
    | .stages += [{id:"98-head",status:"completed",integration:{state:"awaiting"},commit:$prior}]' --arg prior "$prior" --arg wip "$wip"
  jq '.criteria[0].failure_class="card"' "$verdict" >"$src/report"
  cp "$src/report" "$verdict"
  verdict_sha="$(shasum -a 256 <"$verdict" | awk '{print $1}')"
  ruling amend "$(jq -c '. + {evidence:"Only the reading changes"}' <<<"$amend")"
  state_apply_json "$yaml" '.current_stage = $id' --arg id "$stage"
  before="$(state_json "$yaml")"
  fix_loop_on_fail "$repo" "$yaml" "$stage" "$verdict" "" >/dev/null 2>&1 || die "setup: the first hand-off did not open"
  wait_referee >/dev/null 2>&1
  state_apply_json "$yaml" '.current_stage = $was.current_stage
    | reduce ("fix_loop", "verifier_attempt_cap", "verifier_attempt_cap_reason") as $key (.;
        if $was.stages[0] | has($key) then .stages[0][$key] = $was.stages[0][$key] else del(.stages[0][$key]) end)' --argjson was "$before"
  state_json "$yaml" | jq -e --arg id "$stage" '.current_stage == $id and .stages[0].status == "verifier_failed"
    and (.stages[0] | has("fix_loop") | not) and .stages[0].referee_round == 1' >/dev/null || die "setup: this is not the state a dead tick leaves"
  fix_loop_on_fail "$repo" "$yaml" "$stage" "$verdict" "" >/dev/null 2>&1 || rc=$?
  [[ "$rc" == 1 && -s "$decision" && "$(state_json "$yaml" | jq -r '.stages[0].fix_loop_admission.rule')" == referee-declined ]] \
    || die "setup: the interrupted hand-off was not declined with its ruling kept (rc $rc)"
  cp "$decision" "$outer/decision"
  state_apply_json "$yaml" '.stages[1].integration.state="merged"
    | .stages[0] |= (.verifier_started_at="2026-01-01T00:15:00Z" | .verifier_attempts=2)'
  rc=0
  fix_loop_on_fail "$repo" "$yaml" "$stage" "$verdict" "" >/dev/null 2>&1 || rc=$?
  state_json "$yaml" | jq -e '.stages[0] | .fix_loop.state == "open" and .referee_round == 2' >/dev/null && [[ "$rc" == 0 ]] \
    || die "a later class failure got no referee: rc $rc, $(state_json "$yaml" | jq -c '.stages[0] | {fix_loop, referee_round}')"
  cmp "$decision" "$outer/decision" || die "the first ruling's decision was changed"
}

case_docs_list_the_rule() {
  local file text
  for file in docs/tick-loop.md skills/autometta-escalations/SKILL.md; do
    text="$(tr -s '[:space:]' ' ' <"$root/$file")"
    [[ "$text" == *'`referee-declined`'*'`card-conflict`'* || "$text" == *'`card-conflict`'*'`referee-declined`'* ]] \
      || die "$file does not list card-conflict among the rules"
  done
}

export PYTHONDONTWRITEBYTECODE=1
cases=(card-conflict two-card-conflicts a-declined-hand-off-is-forgotten docs-list-the-rule worker-opts-a-frozen-test-out worker-edits-the-other-card conflict-beside-a-defect)
ran=0
reasons=()
for case_id in "${cases[@]}"; do
  if [[ -n "$only" && "$case_id" != "$only" ]]; then continue; fi
  ran=$((ran + 1))
  set +e
  ( set -e; "case_${case_id//-/_}"; : >"$outer/$case_id.done" ) >"$outer/$case_id.out" 2>"$outer/$case_id.err" </dev/null
  rc=$?
  set -e
  if (( rc != 0 )) || [[ ! -e "$outer/$case_id.done" ]]; then
    reasons+=("$case_id: $(grep -v '^[[:space:]]*$' "$outer/$case_id.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_id"
  fi
done
if (( ran == 0 )); then reasons+=("no such case: $only"); fi
if (( ${#reasons[@]} > 0 )); then
  printf 'FAIL: 451-card-conflict-opens-no-loop: %s\n' "$(IFS=';'; printf '%s' "${reasons[*]}")" >&2
  exit 1
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 451-card-conflict-opens-no-loop: %s case(s)\n' "$ran"
