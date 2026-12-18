#!/usr/bin/env bash
# Frozen contract for stage card 329. A failed reassessment of a stage whose
# failure is already counted in the current run of consecutive failures does
# not count again. Everything else counts as before: a first failure, another
# stage's failure, a repair-route reassessment, a requeued attempt, a stage
# reassessed after a landing reset the count, and a stage whose failure was
# recorded before the change. The cap and the halt are unchanged.
#
# Every case builds its own throwaway subscriber and drives the real tick
# (_process_repo_locked), the real reassess and recovery-plan verbs and the
# real requeue. Each counted failure is produced by the tick itself; nothing
# seeds the counter. Only the verifier process, the network and the quota
# gate are stood in for.
#
# Usage: failure-cap-counts-a-stage-once-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 329-failure-cap-counts-a-stage-once: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/329-failure-cap-counts-a-stage-once.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$AUTOMETTA_ESCALATIONS" "$HOME" "$TMPDIR"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
pc="$root/scripts/phat-controller.sh"
# shellcheck source=./phat-controller.sh
source "$pc"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }
worker_id='Fixture Worker <worker@local>'
verifier_id='Claude Opus 5.5 <claude-opus-5-5@local>'

network_preflight_ok() { return 0; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }
spawn_worker_for_stage() { printf 'worker\n' >>"$case_dir/spawns"; return 1; }

# A verdict with criterion 1 failed and no failure class: the fix loop
# declines it, so the ordinary FAIL path settles it. `P` passes everything.
write_verdict() {
  local id="$1" code="$2"
  jq -n --arg id "$id" --arg code "$code" --arg who "$verifier_id" --arg ran "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    {stage_id:$id, verifier_identity:$who, verifier_invocation:"fixture", ran_at:$ran,
     criteria:[{id:1, name:"criterion 1", verdict:(if $code == "P" then "PASS" else "FAIL" end),
                evidence:(if $code == "P" then "fixture pass" else "fixture failure" end)}],
     additional_findings:"", overall:(if $code == "P" then "PASS" else "FAIL" end)}' \
    >"$repo/state/verifiers/$id.json"
}

# The stand-in verifier for a reassessment: it writes a FAIL and exits.
spawn_verifier_for_stage() {
  local sid
  sid="$(basename "$1" .md)"
  printf 'verifier %s\n' "$sid" >>"$case_dir/spawns"
  write_verdict "$sid" F
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = $p | .verifier_pid = 99999999)' \
    --arg id "$sid" --arg p "state/verifiers/$sid.json"
}

# A subscriber with one committed card per stage id and an empty queue.
new_repo() {
  local id
  case_dir="$scratch/$1"
  repo="$case_dir/repo"
  yaml="$repo/state/state.yaml"
  cap="$2"
  shift 2
  mkdir -p "$repo"
  git init -q -b dev "$repo"
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '/state\n' >"$repo/.gitignore"
  printf 'seed\n' >"$repo/README.md"
  for id in "$@"; do
    printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture Orchestrator <orchestrator@local>\n- **Worker:** %s\n- **Verifier:** %s\n- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n- **Dispatch:** serial\n\n## Deliverables\n\n1. `%s.txt`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
      "$id" "$worker_id" "$verifier_id" "$id" >"$repo/stage-cards/$id.md"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm base
  printf '{"version":1,"current_stage":null,"stages":[]}\n' >"$yaml"
  jq -n --arg day "$(date -u +%F)" --argjson cap "$cap" '{version:1,window_started_at:$day,token_cap_total:100000000,
    tokens_spent:0,clock_tick_cap:1000,clock_ticks_used:0,wall_clock_cap_seconds:100000,wall_clock_elapsed_seconds:0,
    consecutive_failures:0,consecutive_failure_cap:$cap,halted:false}' >"$repo/state/budget.json"
}

# An attempt whose worker passed and whose verifier has just exited with the
# given verdict, as the tick finds it on its next fire. Adds or updates the
# row by merging, so any field an earlier fire or verb left stays in place.
attempt() {
  local id="$1" code="$2" n="${3:-1}" work base
  ensure_run_worktree "$repo" "$id" dev "$repo/stage-cards/$id.md" >/dev/null || die "setup: no run worktree for $id"
  work="$(worktree_path_for_stage "$repo" "$id")"
  printf 'attempt %s of %s\n' "$n" "$id" >"$work/$id.txt"
  base="$(git -C "$work" rev-parse HEAD)"
  state_apply_json "$yaml" '
    (if any(.stages[]; .id == $id) then . else .stages += [{id:$id}] end)
    | (.stages[] | select(.id == $id)) |= (. + {run_id:"run-20261218-000000", worker:$w, verifier:$v,
        status:"in_progress", base_branch:"dev", dispatch_base_tip:$base, started_at:$start,
        verifier_started_at:$vstart, verifier_attempts:1, verifier_pid:99999999,
        verifier_artefact:("state/verifiers/" + $id + ".json")})
    | .current_stage = $id' \
    --arg id "$id" --arg w "$worker_id" --arg v "$verifier_id" --arg base "$base" \
    --arg start "$(date -u -v-2M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '2 minutes ago' +%Y-%m-%dT%H:%M:%SZ)" \
    --arg vstart "$(date -u -v-1M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '1 minute ago' +%Y-%m-%dT%H:%M:%SZ)"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:[($id + ".txt")],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  write_verdict "$id" "$code"
}

fire() { _process_repo_locked "$repo" "" >>"$case_dir/tick.log" 2>&1 || true; }
field() { state_json "$yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 | if . == null then \"\" else tostring end"; }
count() { jq -r '.consecutive_failures' "$repo/state/budget.json"; }
expect_count() {
  local want="$1" what="$2" got
  got="$(count)"
  [[ "$got" =~ ^[0-9]+$ ]] || die "$what: consecutive_failures unreadable ('$got')"
  [[ "$got" == "$want" ]] || die "$what: consecutive_failures is $got, expected $want"
}
expect_not_halted() { [[ "$(jq -r '.halted' "$repo/state/budget.json")" == false ]] || die "$1: repo halted ($(jq -r '.halt_reason' "$repo/state/budget.json"))"; }

# The tick settles a FAIL verdict on an attempt as a failed stage.
fail_once() {
  local id="$1" n="${2:-1}"
  attempt "$id" F "$n"
  fire
  [[ "$(field "$id" .status)" == verifier_failed ]] || die "setup: the tick did not settle the FAIL of $id (status $(field "$id" .status))"
  [[ -n "$(field "$id" .wip_commit)" ]] || die "setup: the tick did not preserve the work of $id"
}

# Arm a reassessment through the real verbs and let the tick run its verifier
# and settle the FAIL. route is evidence or repair.
reassess_fails() {
  local id="$1" route="${2:-evidence}" k decision out candidate="" work
  k=$(( $(cat "$case_dir/reassessments" 2>/dev/null || echo 0) + 1 ))
  echo "$k" >"$case_dir/reassessments"
  mkdir -p "$repo/state/uat/$id"
  printf 'Fixture evidence %s for %s.\n' "$k" "$id" >>"$repo/state/uat/$id/index.md"
  decision="$case_dir/decision-$k.json"
  "$pc" recovery-plan "$repo" "$id" 2>/dev/null \
    | jq --arg e "state/uat/$id/index.md" '.route="evidence" | .diagnosis="Fixture diagnosis" | .evidence=$e' \
    >"$decision" || die "setup: recovery-plan failed for $id"
  [[ -s "$decision" ]] || die "setup: recovery-plan wrote no decision for $id"
  if [[ "$route" == repair ]]; then
    work="$(worktree_path_for_stage "$repo" "$id")"
    printf 'repair %s\n' "$k" >>"$work/$id.txt"
    git -C "$work" commit -qam "$id: repair $k"
    candidate="$(git -C "$work" rev-parse HEAD)"
    sed -i.bak "s/^- \*\*Recovery attempt:\*\* [0-9]*$/- **Recovery attempt:** $(( $(sed -n 's/^- \*\*Recovery attempt:\*\* //p' "$repo/stage-cards/$id.md") + 1 ))/" "$repo/stage-cards/$id.md"
    rm -f "$repo/stage-cards/$id.md.bak"
    jq --arg c "$candidate" '.route="repair" | .candidate=$c' "$decision" >"$decision.next"
    mv "$decision.next" "$decision"
  fi
  out="$case_dir/reassess-$k.out"
  "$pc" reassess "$repo" "$id" "$decision" >"$out" 2>&1 \
    || die "setup: reassess $k of $id did not arm: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
  [[ "$(field "$id" .status)" == in_progress && -n "$(field "$id" .reassessment.candidate)" ]] \
    || die "setup: reassess $k of $id did not arm the stage"
  fire
  fire
  [[ "$(grep -c "^verifier $id\$" "$case_dir/spawns" 2>/dev/null)" == "$k" ]] || die "setup: the tick did not run the verifier of reassessment $k of $id"
  [[ "$(field "$id" .status)" == verifier_failed ]] || die "setup: the tick did not settle the FAIL of reassessment $k of $id (status $(field "$id" .status))"
}

# A stage that the tick lands on a PASS.
land() {
  local id="$1"
  attempt "$id" P
  fire
  [[ "$(field "$id" .status)" == completed ]] || die "setup: the tick did not land $id (status $(field "$id" .status))"
}

# (first) A first failure counts.
case_first() {
  new_repo first 3 01-alpha
  fail_once 01-alpha
  expect_count 1 "(first) a first failure"
}

# (once) Failed evidence reassessments of a stage already counted in this run
# of failures do not count again, and with a cap of 2 the repo is not halted.
case_once() {
  new_repo once 2 01-alpha
  fail_once 01-alpha
  expect_count 1 "(once) setup: the first failure"
  reassess_fails 01-alpha
  expect_count 1 "(once) a failed reassessment of a stage already counted"
  reassess_fails 01-alpha
  expect_count 1 "(once) a second failed reassessment of the same stage"
  fire
  expect_not_halted "(once) after failed reassessments of one stage under a cap of 2"
}

# (between) Another stage's failure in between still counts; the reassessed
# stage stays counted once; a third distinct stage halts on failure-cap.
case_between() {
  new_repo between 3 01-alpha 02-beta 03-gamma
  fail_once 01-alpha
  fail_once 02-beta
  expect_count 2 "(between) a different stage's failure"
  reassess_fails 01-alpha
  expect_count 2 "(between) a failed reassessment of a stage counted before another stage failed"
  fail_once 03-gamma
  expect_count 3 "(between) a third distinct stage"
  fire
  [[ "$(jq -r '.halted' "$repo/state/budget.json")" == true ]] || die "(between) three distinct failures under a cap of 3 did not halt"
  [[ "$(jq -r '.halt_reason' "$repo/state/budget.json")" == failure-cap ]] \
    || die "(between) the halt reason is $(jq -r '.halt_reason' "$repo/state/budget.json"), expected failure-cap"
}

# (landing) A landing still resets the count, and a stage reassessed after it
# counts again, once.
case_landing() {
  new_repo landing 3 01-alpha 02-beta 03-gamma
  fail_once 01-alpha
  land 02-beta
  expect_count 0 "(landing) a landing"
  fail_once 03-gamma
  expect_count 1 "(landing) setup: a failure after the landing"
  reassess_fails 01-alpha
  expect_count 2 "(landing) a failed reassessment of a stage last counted before a landing"
  reassess_fails 01-alpha
  expect_count 2 "(landing) a further failed reassessment of that stage"
}

# (reset) A stage reassessed straight after a landing reset the count counts
# again, once, although nothing else has failed since.
case_reset() {
  new_repo reset 3 01-alpha 02-beta
  fail_once 01-alpha
  land 02-beta
  expect_count 0 "(reset) a landing"
  reassess_fails 01-alpha
  expect_count 1 "(reset) a failed reassessment as the first failure after a landing"
  reassess_fails 01-alpha
  expect_count 1 "(reset) a further failed reassessment of that stage"
}

# (repair) A repair-route reassessment spends an implementation attempt and
# counts as today.
case_repair() {
  new_repo repair 3 01-alpha
  fail_once 01-alpha
  reassess_fails 01-alpha repair
  expect_count 2 "(repair) a failed repair-route reassessment"
}

# (requeue) A requeued attempt that keeps the budget counts as today, and its
# own reassessment is then counted once.
case_requeue() {
  new_repo requeue 3 01-alpha
  fail_once 01-alpha
  reassess_fails 01-alpha
  expect_count 1 "(requeue) setup: a failed reassessment of the first attempt"
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" 01-alpha >"$case_dir/requeue.out" 2>&1 \
    || die "setup: requeue refused: $(tail -n 1 "$case_dir/requeue.out")"
  [[ "$(field 01-alpha .status)" == pending ]] || die "setup: requeue did not reset the stage"
  expect_count 1 "(requeue) setup: requeue with --keep-budget"
  fail_once 01-alpha 2
  expect_count 2 "(requeue) a failure of the requeued attempt"
  reassess_fails 01-alpha
  expect_count 2 "(requeue) a failed reassessment of the requeued attempt"
}

# (unmarked) A stage failed before the change, with nothing recorded about
# its count, counts on its failed reassessment.
case_unmarked() {
  local id=01-alpha work
  new_repo unmarked 3 "$id" 02-beta
  fail_once 02-beta
  expect_count 1 "(unmarked) setup: another stage's failure"
  ensure_run_worktree "$repo" "$id" dev "$repo/stage-cards/$id.md" >/dev/null || die "setup: no run worktree for $id"
  work="$(worktree_path_for_stage "$repo" "$id")"
  printf 'attempt 1 of %s\n' "$id" >"$work/$id.txt"
  git -C "$work" add "$id.txt"
  git -C "$work" commit -qm "$id: preserved attempt"
  git -C "$repo" branch "wip/$id-attempt-1" "$(git -C "$work" rev-parse HEAD)"
  state_apply_json "$yaml" '.stages += [{id:$id,run_id:"run-20261218-000000",worker:$w,verifier:$v,
      status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,started_at:"2026-01-01T00:00:00Z",
      verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,wip_commit:$wip,
      wip_branch:("wip/" + $id + "-attempt-1"),verifier_artefact:("state/verifiers/" + $id + ".json")}]' \
    --arg id "$id" --arg w "$worker_id" --arg v "$verifier_id" --arg base "$(git -C "$repo" rev-parse dev)" \
    --arg wip "$(git -C "$work" rev-parse HEAD)"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:[($id + ".txt")],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  write_verdict "$id" F
  reassess_fails "$id"
  expect_count 2 "(unmarked) a failed reassessment of a stage failed before the change"
}

all_cases=(first between landing reset repair requeue unmarked once)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  set +e
  ( set -e; "case_$name" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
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
  printf 'PASS: 329-failure-cap-counts-a-stage-once (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases): 329-failure-cap-counts-a-stage-once\n' "$ran" "${#all_cases[@]}"
fi
