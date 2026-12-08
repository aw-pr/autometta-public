#!/usr/bin/env bash
# Frozen contract for stage card 252. When a verifier FAIL reaches the tick
# with a failed criterion that has no valid failure_class, the tick asks the
# verifier's family and model for the missing classes in the same visit,
# while the verifier's log and the run worktree still stand. Only the missing
# classification fields are merged into the artefact; verdicts and evidence
# are kept. A collected class then routes as if the verifier had written it.
# A failed, partial or invalid answer, or no verifier log, leaves today's
# path: decline as unclassified, count once, escalate once. The ask happens
# once per verdict. The fixture is card 201's: the tick's own fire against a
# throwaway subscriber; op-fetch is a stub that answers the classify call.
#
# Usage: collect-missing-failure-class-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do [[ -n "$p" ]] && kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
only="${1:-}"
fail() { printf 'FAIL: 252-collect-missing-failure-class: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/252-collect-missing-failure-class.md
validator=""
for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
  if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then validator="$candidate"; break; fi
done
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export FIX_SCRATCH="$scratch" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$HOME" "$scratch/bin" "$TMPDIR"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"

# The stub fixer. Its Nth start in a case follows line N of the case's fixer
# plan (default `fixed`): `fixed` adds a line to the deliverable, `frozen`
# does that and also edits the frozen block, `dispute` changes nothing and
# disputes. It writes the fix envelope for its round and a Codex token line.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$FIX_SCRATCH/pids"
dir="" previous=""
for a in "$@"; do [[ "$previous" == "-C" ]] && dir="$a"; previous="$a"; done
n=$(( $(cat "$FIX_CASE_DIR/fixer-calls" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$FIX_CASE_DIR/fixer-calls"
plan="$(sed -n "${n}p" "$FIX_CASE_DIR/fixer-plan" 2>/dev/null || true)"
plan="${plan:-fixed}"
round=$(( FIX_ROUND_BASE + n ))
sleep 1
case "$plan" in
  fixed) printf 'fix round %s\n' "$round" >>"$dir/output" ;;
  frozen) printf 'fix round %s\n' "$round" >>"$dir/output"
          sed -i.bak 's/== implementation/!= nothing/' "$dir/check.sh"; rm -f "$dir/check.sh.bak" ;;
esac
printf 'tokens used\n2,000\n'
started="$(git -C "$dir" rev-parse HEAD)"
if [[ "$plan" == dispute ]]; then
  jq -n --arg id "$FIX_STAGE" --argjson r "$round" --arg w "$FIX_WORKER" --arg c "$started" \
    '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"dispute",
      disputes:[{criterion:"1",claim:"the test reads the wrong line",evidence:"head -n 1 output"}]}'
else
  jq -n --arg id "$FIX_STAGE" --argjson r "$round" --arg w "$FIX_WORKER" --arg c "$started" \
    '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"fixed",criteria:([1,2] | map(tostring) | map({criterion:.,
      red:{command:"cat output",observed:"wrong"},defect_class:"stale output",swept:[],sweep_note:"one member",
      green:{command:"cat output",observed:"right"}}))}'
fi >"$FIX_REPO/state/fixers/$FIX_STAGE.json"
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'

quota_gate_role_dispatch() { [[ ! -f "$FIX_CASE_DIR/quota-refuse" ]] || return 1; QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { return 0; }
budget_gate_dispatch() { return 0; }
budget_ensure_window() { return 0; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
stage=99-fixer
other=98-other
worker_id='GPT-6.2 Astra <gpt-6-2-astra@local>'
marker=AUTOMETTA-CONTRACT-

# A verdict code is `P`, or space-separated failed criteria such as `I1 O2`:
# the letter is the failure class (I implementation, O oracle, E environment,
# C card, U unclassified, which carries no class at all) and the digit is the
# criterion. Criteria 1 and 2 not named fail nothing.
write_verdict() {
  jq -n --arg id "$stage" --arg code "$1" --arg ran "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    def crit($n): ($code | split(" ")) as $t
      | ([$t[] | select(length > 1 and .[1:] == ($n | tostring))] | .[0]) as $f
      | {id:$n, name:("criterion " + ($n | tostring)), verdict:(if $f then "FAIL" else "PASS" end),
         evidence:(if $f then "fixture finding " + $f else "fixture pass" end)}
        + (if $f == null or $f[0:1] == "U" then {} else
            {failure_class:({"I":"implementation","O":"oracle","E":"environment","C":"card"}[$f[0:1]]),
             defect_class:"fixture defect", breaks:("criterion " + ($n | tostring))} end);
    {stage_id:$id, verifier_identity:"Claude Opus 5.5 <claude-opus-5-5@local>", verifier_invocation:"fixture",
     ran_at:$ran, criteria:[crit(1), crit(2)], additional_findings:"", overall:(if $code == "P" then "PASS" else "FAIL" end)}' \
    >"$repo/state/verifiers/$stage.json"
}

# The stand-in verifier writes the next verdict of the case's list and exits.
spawn_verifier_for_stage() {
  local n code
  n=$(( $(cat "$FIX_CASE_DIR/verifier-calls") + 1 ))
  echo "$n" >"$FIX_CASE_DIR/verifier-calls"
  code="$(sed -n "${n}p" "$FIX_CASE_DIR/verdicts")"
  write_verdict "${code:-P}"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$stage"
}

# A subscriber whose stage's worker passed and whose verifier has just exited
# with the case's first verdict. meta: Metadata lines after Recovery attempt;
# basis: the Spend basis value; extra: jq merged into the stage row;
# with_other: also queue an independent pending stage.
fixture() {
  local meta="${meta-"- **Recovery attempts:** 10"}" basis="${basis:-1M cache-inclusive tokens for one worker and verifier attempt}" extra="${extra:-}"
  [[ -n "$extra" ]] || extra='{}'
  case_dir="$scratch/$case_name"
  repo="$case_dir/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  ledger="$repo/state/uat/$stage/attempts.jsonl"
  export FIX_CASE_DIR="$case_dir" FIX_REPO="$repo" FIX_STAGE="$stage" FIX_WORKER="$worker_id" FIX_ROUND_BASE="${FIX_ROUND_BASE:-0}"
  export AUTOMETTA_ESCALATIONS="$case_dir/escalations"
  mkdir -p "$repo" "$AUTOMETTA_ESCALATIONS"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/fixers" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  if [[ -n "${with_other:-}" ]]; then
    printf '# Stage card 98: independent\n\n## Metadata\n\n- **Worker:** %s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Dispatch:** serial\n\n## Deliverables\n\n1. `other`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
      "$worker_id" >"$repo/stage-cards/$other.md"
  fi
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  {
    printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n' "$worker_id"
    printf -- '- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** 1\n'
    [[ -z "$meta" ]] || printf '%s\n' "$meta"
    printf -- '- **Dispatch:** serial\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n2. Show it twice.\n\n'
    printf '## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n' "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")"
    printf '## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n- **Spend basis:** %s\n' "$basis"
  } >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  jq -n --arg id "$stage" --arg base "$base" --arg w "$worker_id" --argjson extra "$extra" \
    '{version:1,current_stage:$id,stages:[({id:$id,run_id:"run-20261130-120000",worker:$w,
    verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"in_progress",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-11-30T12:00:00Z",verifier_started_at:"2026-11-30T12:10:00Z",verifier_attempts:1,
    verifier_pid:99999999,verifier_artefact:("state/verifiers/" + $id + ".json")} + $extra)]}' >"$yaml"
  [[ -z "${with_other:-}" ]] || state_apply_json "$yaml" '.stages += [{id:$id,status:"pending"}]' --arg id "$other"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  write_verdict "$(head -n 1 "$case_dir/verdicts")"
  echo 1 >"$case_dir/verifier-calls"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:2000000000,tokens_spent:0,
    clock_tick_cap:1000,clock_ticks_used:0,wall_clock_cap_seconds:600000,wall_clock_elapsed_seconds:0,
    consecutive_failures:0,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
}
verdicts() { mkdir -p "$scratch/$case_name"; printf '%s\n' "$@" >"$scratch/$case_name/verdicts"; }
fixer_plan() { mkdir -p "$scratch/$case_name"; printf '%s\n' "$@" >"$scratch/$case_name/fixer-plan"; }

field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
failures() { jq -r '.consecutive_failures' "$repo/state/budget.json"; }
escalations() { find "$AUTOMETTA_ESCALATIONS/pending" -type f -name "*-repo-$stage-*" 2>/dev/null | wc -l | tr -d ' '; }
events() { [[ -f "$ledger" ]] || return 0; jq -cR 'fromjson? | select(type == "object")' "$ledger"; }
count_event() { events | jq -s --arg e "$1" '[.[] | select(.event == $e)] | length'; }
loop_events() { events | jq -s -c --arg e "$1" '[.[] | select(.event == $e)]'; }
ev_is() { loop_events "$1" | jq -e "$2" >/dev/null 2>&1; }
loop_phase() {
  events | jq -rs '[.[] | .event] as $e
    | if ($e | index("fix_loop_closed")) != null then "closed" elif ($e | index("fix_loop_opened")) != null then "open" else "none" end'
}
closed_reason() { events | jq -rs '[.[] | select(.event == "fix_loop_closed")] | if length == 0 then "none" else .[-1].reason end'; }

# One fire: the tick's own repo pass with errexit live and under no condition,
# as production fires it, then its escalation scan, then a wait for any fixer
# it started. A fire that exits non-zero fails the case. Each fire leaves a
# trace line: consecutive_failures, pending escalations for the stage, loop
# phase, status.
fire() {
  local p rc=0
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$case_dir/tick.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc with errexit live: $(tail -n 1 "$case_dir/tick.log")"
  escalations_scan "$repo" >>"$case_dir/tick.log" 2>&1 || true
  p="$(field '.fixer_pid // ""')"
  if [[ -n "$p" && "$p" != null ]]; then
    for _ in $(seq 1 150); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
  fi
  printf '%s\t%s\t%s\t%s\n' "$(failures)" "$(escalations)" "$(loop_phase)" "$(field .status)" >>"$case_dir/trace"
}
# Fire until the loop closes or the stage lands, then twice more.
drive() {
  local i
  for ((i = 1; i <= $1; i++)); do
    fire
    [[ "$(loop_phase)" == closed || "$(field .status)" == completed ]] && break
  done
  fire; fire
}

# The classify stub: a claude call whose arguments name the classify output
# is answered from the case's classify-answer file (absent: exit 1 with no
# answer). Any other claude call is a referee, recorded and exited.
classify_stub() {
  mkdir -p "$case_dir/classify-bin"
  cat > "$case_dir/classify-bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
is_claude=0 is_classify=0
for arg in "$@"; do
  [[ "$arg" == claude ]] && is_claude=1
  [[ "$arg" == *"$FIX_STAGE-classify.json"* ]] && is_classify=1
done
if (( is_claude && is_classify )); then
  printf '%s\n' "$*" >> "$FIX_CASE_DIR/classify-calls"
  [[ -f "$FIX_CASE_DIR/classify-answer" ]] || exit 1
  cp "$FIX_CASE_DIR/classify-answer" "$FIX_REPO/state/verifiers/$FIX_STAGE-classify.json"
  printf 'Total tokens: 1000\n'
  exit 0
fi
if (( is_claude )); then
  printf 'called\n' >> "$FIX_CASE_DIR/referee-calls"
  printf 'Total tokens: 2000\n'
  exit 0
fi
exec "$FIX_SCRATCH/bin/op-fetch" "$@"
STUB
  chmod +x "$case_dir/classify-bin/op-fetch"
  export PATH="$case_dir/classify-bin:$PATH" AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
}
verifier_log() { printf 'verifier finished\n' >"$repo/state/logs/$stage-verifier.log"; }
answer() { jq -n "$1" >"$case_dir/classify-answer"; }
asks() { if [[ -f "$case_dir/classify-calls" ]]; then wc -l <"$case_dir/classify-calls" | tr -d ' '; else echo 0; fi; }
criterion() { jq -c --arg n "$1" '.criteria[] | select((.id | tostring) == $n)' "$repo/state/verifiers/$stage.json"; }
kept() {
  local label="$1" n="$2" c
  c="$(criterion "$n")"
  jq -e '.verdict == "FAIL" and (.evidence | startswith("fixture finding"))' <<<"$c" >/dev/null \
    || die "$label: criterion $n's verdict or evidence changed: $c"
  jq -e '.overall == "FAIL"' "$repo/state/verifiers/$stage.json" >/dev/null || die "$label: overall changed"
}
# Today's path: no loop, no referee, no fixer, counted once and escalated once.
today() {
  local label="$1"
  [[ "$(count_event fix_loop_opened)" == 0 && "$(count_event referee_dispatched)" == 0 ]] || die "$label: a loop opened or a referee was dispatched"
  [[ "$(cat "$case_dir/fixer-calls" 2>/dev/null || echo 0)" == 0 ]] || die "$label: a fixer was started"
  [[ "$(field .status)" == verifier_failed ]] || die "$label: the stage is $(field .status), not verifier_failed"
  awk -F'\t' '$1 != 1 || $2 != 1 { bad = 1 } END { exit bad }' "$case_dir/trace" || trace_fail "$label: the FAIL did not count once and escalate once"
}
implementation_answer='{criteria:[{id:1, failure_class:"implementation", defect_class:"stale output", breaks:"criterion 1"}]}'

case_collected_implementation() {
  verdicts U1 P; fixture; verifier_log; classify_stub; answer "$implementation_answer"
  fire
  [[ "$(asks)" == 1 ]] || die "collected-implementation: expected one classify ask in the first visit, got $(asks)"
  grep -qi 'opus' "$case_dir/classify-calls" || die "collected-implementation: the ask did not use the verifier's model: $(cat "$case_dir/classify-calls")"
  jq -e '.failure_class == "implementation" and .defect_class == "stale output" and .breaks == "criterion 1"' <<<"$(criterion 1)" >/dev/null \
    || die "collected-implementation: the collected class was not merged: $(criterion 1)"
  kept "collected-implementation" 1
  local live
  live="$(shasum -a 256 <"$repo/state/verifiers/$stage.json" | awk '{print $1}')"
  [[ "$(field '.verifier_completed_receipt.sha256 // ""')" == "$live" ]] \
    || die "collected-implementation: the completion receipt does not seal the merged artefact"
  jq -e '.criteria[0] | has("failure_class") | not' "$repo/state/verifiers/$stage.as-written.json" >/dev/null 2>&1 \
    || die "collected-implementation: the verifier's own bytes were not kept as $stage.as-written.json"
  ! grep -q 'recovery report could not record' "$case_dir/tick.log" || die "collected-implementation: the recovery report rejected the verdict"
  ev_is failure_class_asked 'length == 1' || die "collected-implementation: no failure_class_asked ledger event"
  ev_is fix_loop_opened 'length == 1' || die "collected-implementation: the fix loop did not open in the same visit"
  ev_is failure_class_collected 'length == 1 and (.[0].criteria | map(tostring)) == ["1"]' \
    || die "collected-implementation: the attempt ledger has no failure_class_collected event naming criterion 1: $(loop_events failure_class_collected)"
  [[ "$(failures)" == 0 && "$(escalations)" == 0 ]] || trace_fail "collected-implementation: counted or escalated"
  drive 20
  [[ "$(field .status)" == completed ]] || trace_fail "collected-implementation: the stage did not land after the fix round"
  [[ "$(asks)" == 1 ]] || die "collected-implementation: asked again later ($(asks))"
}
case_collected_environment() {
  verdicts U1 P; fixture; verifier_log; classify_stub
  answer '{criteria:[{id:1, failure_class:"environment", defect_class:"no display", breaks:"criterion 1"}]}'
  fire
  ev_is referee_dispatched 'length == 1 and .[0].trigger == "class"' || die "collected-environment: no class referee after an environment class was collected"
  [[ "$(cat "$case_dir/fixer-calls" 2>/dev/null || echo 0)" == 0 ]] || die "collected-environment: a fixer was started"
  [[ "$(failures)" == 0 && "$(escalations)" == 0 ]] || trace_fail "collected-environment: counted or escalated before the ruling"
}
case_ask_fails() {
  verdicts U1 P; fixture; verifier_log; classify_stub
  drive 4
  [[ "$(asks)" == 1 ]] || die "ask-fails: expected exactly one ask across the visits, got $(asks)"
  today "ask-fails"
  kept "ask-fails" 1
}
case_answer_invalid() {
  verdicts U1 P; fixture; verifier_log; classify_stub
  answer '{criteria:[{id:1, failure_class:"product", defect_class:"x", breaks:"y"}]}'
  drive 4
  [[ "$(asks)" == 1 ]] || die "answer-invalid: expected exactly one ask, got $(asks)"
  today "answer-invalid"
  jq -e 'has("failure_class") | not' <<<"$(criterion 1)" >/dev/null || die "answer-invalid: an invalid class was merged: $(criterion 1)"
}
case_answer_partial() {
  verdicts 'U1 U2' P; fixture; verifier_log; classify_stub; answer "$implementation_answer"
  drive 4
  [[ "$(asks)" == 1 ]] || die "answer-partial: expected exactly one ask, got $(asks)"
  today "answer-partial"
}
case_answer_cannot_change_verdict() {
  verdicts U1 P; fixture; verifier_log; classify_stub
  answer '{criteria:[{id:1, verdict:"PASS", evidence:"rewritten", failure_class:"implementation", defect_class:"stale output", breaks:"criterion 1"}], overall:"PASS"}'
  fire
  [[ "$(asks)" == 1 ]] || die "answer-cannot-change-verdict: expected one ask, got $(asks)"
  kept "answer-cannot-change-verdict" 1
  [[ "$(field .status)" != completed ]] || die "answer-cannot-change-verdict: the stage landed on a rewritten verdict"
}
case_no_verifier_log() {
  verdicts U1 P; fixture; classify_stub; answer "$implementation_answer"
  drive 4
  [[ "$(asks)" == 0 ]] || die "no-verifier-log: asked without the verifier's log"
  today "no-verifier-log"
}
case_classified_not_asked() {
  verdicts I1 P; fixture; verifier_log; classify_stub; answer "$implementation_answer"
  fire
  [[ "$(asks)" == 0 ]] || die "classified-not-asked: asked although every failed criterion had a class"
  ev_is fix_loop_opened 'length == 1' || die "classified-not-asked: the fix loop did not open"
}

all_cases=(collected-implementation collected-environment ask-fails answer-invalid answer-partial answer-cannot-change-verdict no-verifier-log classified-not-asked)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for name in "${selected[@]}"; do
  mkdir -p "$scratch/$name"
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 252-collect-missing-failure-class (%s cases)\n' "${#selected[@]}"
