#!/usr/bin/env bash
# Frozen contract for stage card 359. Three smokes that later cards overtook
# exit 0 again, and each still fails when the behaviour it covers is broken.
#
# Usage: overtaken-smokes-contract-smoke.sh [case]
#   landing          landing-dispatch-smoke.sh exits 0
#   landing-control  it fails when the route check refuses, and when a stage
#                    whose gate is unmet is selected
#   ceiling          fix-round-ceiling-contract-smoke.sh exits 0 with no
#                    repair session in the environment
#   ceiling-control  its rounds case fails when every collection is refused,
#                    with and without the two-refusal stop
#   guidance         escalations-and-yolo-guidance-contract-smoke.sh exits 0
#   guidance-control it fails when the repair row loses a rule, and when the
#                    appendix passage goes
#   owners           each smoke's block matches its owning card's digest, and
#                    each changed block's old and new digests are on that card
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 359-overtaken-smokes: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/359-base-red-smokes-are-repaired.md
cases="landing landing-control ceiling ceiling-control guidance guidance-control owners"
[[ -z "$only" || " $cases " == *" $only "* ]] || fail "unknown case: $only"
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }

# No controller home, no operator home and no chat identity reaches a smoke.
quiet() {
  mkdir -p "$scratch/home" "$scratch/quota"
  env -u AUTOMETTA_HOME -u PHAT_CONTROLLER_HOME -u AUTOMETTA_ROOT \
    -u AUTOMETTA_REPAIR_SESSION -u CODEX_THREAD_ID -u CLAUDE_CODE_SESSION_ID \
    HOME="$scratch/home" AI_QUOTA_DIR="$scratch/quota" AUTOMETTA_NOTIFY=0 \
    AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0 \
    timeout 400 bash "$@" >"$scratch/out" 2>&1 </dev/null
}
green() { # case smoke
  local rc=0
  quiet "$root/scripts/$2" || rc=$?
  (( rc == 0 )) || fail "$1: $2 exited $rc: $(tail -n 1 "$scratch/out")"
}
# A copy of this checkout, working files included, that a control can break.
broken_tree() {
  tree="$scratch/$1"
  git clone -q --shared "$root" "$tree"
  cp -R "$root/scripts" "$root/skills" "$tree/"
}
caught() { # case smoke wanted-output [smoke-case]
  local rc=0
  quiet "$tree/scripts/$2" ${4:+"$4"} || rc=$?
  (( rc != 0 && rc != 124 )) || fail "$1: $2 exited $rc with the behaviour broken"
  [[ -z "$3" ]] || grep -Fq -- "$3" "$scratch/out" || fail "$1: $2 failed for another reason: $(tail -n 1 "$scratch/out")"
}

if run_case landing; then green landing landing-dispatch-smoke.sh; fi

if run_case landing-control; then
  broken_tree route
  printf '\nworker_admission_routes_ok() { return 1; }\n' >>"$tree/scripts/tick.sh"
  caught "landing-control: route" landing-dispatch-smoke.sh 'missing log line: worker 02-next'
  broken_tree gate
  # shellcheck disable=SC2016
  printf '\nselect_next_dispatchable_stage() {\n  state_json "$1" | jq -r '\''[.stages[] | select(.status == "pending")][0].id // empty'\''\n}\n' >>"$tree/scripts/tick.sh"
  caught "landing-control: gate" landing-dispatch-smoke.sh 'unmet-gate stage dispatched in landing fire'
fi

if run_case ceiling; then green ceiling fix-round-ceiling-contract-smoke.sh; fi

if run_case ceiling-control; then
  broken_tree refusing
  cat >>"$tree/scripts/phat-controller.sh" <<'MUTANT'

eval "collect_for_real$(declare -f pc_fix_collect_locked | sed '1s/^pc_fix_collect_locked//')"
pc_fix_collect_locked() {
  collect_for_real "$@" || return
  state_apply_json "$1/state/state.yaml" '(.stages[] | select(.id == $id)).fix_loop.collection.outcome = "refused"' --arg id "$2"
}
MUTANT
  # The broken tree still runs the loop, so a failure below is the rounds'.
  quiet "$tree/scripts/fix-round-ceiling-contract-smoke.sh" zero_and_one ||
    fail "ceiling-control: the broken tree cannot run the smoke at all: $(tail -n 1 "$scratch/out")"
  caught "ceiling-control: refused rounds" fix-round-ceiling-contract-smoke.sh '' requeue_and_rounds
  cat >>"$tree/scripts/tick.sh" <<'MUTANT'

eval "stop_reason_for_real$(declare -f fix_loop_stop_reason | sed '1s/^fix_loop_stop_reason//')"
fix_loop_stop_reason() { stop_reason_for_real "$@" | sed '/^repeated-refusals$/d'; }
MUTANT
  caught "ceiling-control: refused rounds without the stop" fix-round-ceiling-contract-smoke.sh '' requeue_and_rounds
fi

if run_case guidance; then green guidance escalations-and-yolo-guidance-contract-smoke.sh; fi

if run_case guidance-control; then
  broken_tree guidance
  skill=skills/autometta-escalations/SKILL.md
  sed '/^| One reproducible implementation defect/s/preservation ref does not match/refusal/' "$root/$skill" >"$tree/$skill"
  ! cmp -s "$root/$skill" "$tree/$skill" || fail "guidance-control: the repair row no longer names the refusal"
  caught "guidance-control: row" escalations-and-yolo-guidance-contract-smoke.sh 'FAIL: 233: 1:'
  awk '/^For a repair from attempt 1 to 2/ {drop=1} /^For a chat-led reassessment/ {drop=0} !drop' "$root/$skill" >"$tree/$skill"
  ! cmp -s "$root/$skill" "$tree/$skill" || fail "guidance-control: the appendix passage is not where the repair row points"
  caught "guidance-control: passage" escalations-and-yolo-guidance-contract-smoke.sh 'FAIL: 233: 1:'
fi

if run_case owners; then
  # smoke, owning card, digest before this card, whether the block changes
  while read -r smoke owner before change; do
    printed="$("$root/scripts/check-contract-test-gate.sh" print "$root/scripts/$smoke")" || fail "owners: cannot digest $smoke"
    declared="$("$root/scripts/check-contract-test-gate.sh" --read-declaration "$root/stage-cards/$owner" | jq -r '.[1]')"
    [[ -n "$printed" && "$declared" == "$printed" ]] || fail "owners: $owner declares $declared and $smoke is $printed"
    if [[ "$change" == same ]]; then
      [[ "$printed" == "$before" ]] || fail "owners: the frozen block of $smoke changed"
    else
      [[ "$printed" != "$before" ]] || fail "owners: the frozen block of $smoke is not amended"
      note="$(awk '/^## / {note=0} /^## Orchestrator amendment for stage 359$/ {note=1} note' "$root/stage-cards/$owner")"
      [[ "$note" == *"$before"* && "$note" == *"$printed"* ]] || fail "owners: $owner does not record both digests under its stage 359 amendment"
    fi
  done < <(tr ' ' '\t' <<'ROWS'
landing-dispatch-smoke.sh 115-the-fire-that-lands-a-stage-starts-the-next.md sha256:5d02881896ba14887992a5706738572dfbcdbd44969741a753c66eafa8d81e8f same
fix-round-ceiling-contract-smoke.sh 228-fix-round-ceiling.md sha256:309bb67c9a7c45c78f080942848e7b8a74cc80bfb560919f1e91418a21891e71 amended
escalations-and-yolo-guidance-contract-smoke.sh 233-escalations-and-yolo-guidance.md sha256:98cda712778ca003866ff8b16a5b2810233293077893e8f88fd736526a927cf9 amended
ROWS
)
fi
# AUTOMETTA-CONTRACT-END
echo 'PASS: 359 overtaken smokes'
