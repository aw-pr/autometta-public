#!/usr/bin/env bash
# Frozen contract for stage card 201. The tick runs the fix loop: on a FAIL
# whose failed criteria are all classed `implementation` it dispatches a
# fixer, collects its work, reassesses the candidate and verifies it again,
# round after round, inside the card's `Fix rounds` (default 10) and `Loop
# allowance` (default three times the card's spend basis). Rounds inside the
# loop are not run failures: `consecutive_failures` does not move and no
# escalation is written until the loop stops without a PASS, which counts
# once and escalates once. The loop's transitions are appended to the stage's
# attempt ledger, state/uat/<stage>/attempts.jsonl, and nowhere else.
#
# Every case builds its own throwaway subscriber whose stage has just been
# verified: the verifier has exited and its FAIL verdict is on disk. The
# tick's own fire function (_process_repo_locked, errexit live) and its
# escalation scan run after each other, fire after fire. The fixer is started
# through the real spawn path with a stub op-fetch on PATH; the verifier is a
# stand-in that writes the next verdict from the case's list. The quota gate,
# the network preflight, the budget gate and the state-branch snapshot are
# stood in for; the failure count is real.
#
# Usage: fix-loop-contract-smoke.sh [case]
#   case: one case name, or a prefix (a, b, c, d, e, f, g, h, i) to run every
#         case that starts with it.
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
fail() { printf 'FAIL: 201-fix-loop: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/201-fix-loop.md
validator=""
for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
  if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then validator="$candidate"; break; fi
done
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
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
trace_fail() { die "$1 (trace of $(wc -l <"$case_dir/trace" | tr -d ' ') fires, first three: $(head -n 3 "$case_dir/trace" | tr '\t\n' ' ;'))"; }
# Before the loop closes no failure is counted and nothing is escalated.
quiet_while_open() {
  awk -F'\t' '$3 != "closed" && ($1 != 0 || $2 != 0) { bad = 1 } END { exit bad }' "$case_dir/trace" \
    || trace_fail "$1: consecutive_failures or an escalation moved before the loop closed"
}
# After the loop closes without a PASS: one failure and one escalation, held.
counted_once() {
  grep -q $'\tclosed\t' "$case_dir/trace" || trace_fail "$1: the loop never closed"
  awk -F'\t' '$3 == "closed" && ($1 != 1 || $2 != 1) { bad = 1 } END { exit bad }' "$case_dir/trace" \
    || trace_fail "$1: after the loop closed consecutive_failures and escalations were not exactly 1 each"
}
# A FAIL that does not open the loop takes today's path.
todays_path() {
  [[ "$(count_event fix_loop_opened)" == 0 ]] || die "$1: the loop opened"
  [[ "$(field '.fixer_round // "none"')" == none && "$(cat "$case_dir/fixer-calls" 2>/dev/null || echo 0)" == 0 ]] || die "$1: a fixer was started"
  [[ "$(field .status)" == verifier_failed ]] || die "$1: the stage is $(field .status), not verifier_failed"
  awk -F'\t' '$1 != 1 || $2 != 1 { bad = 1 } END { exit bad }' "$case_dir/trace" || trace_fail "$1: the FAIL did not count once and escalate once"
}
stopped() {
  local label="$1" reason="$2" rounds="$3"
  counted_once "$label"
  [[ "$(closed_reason)" == "$reason" ]] || die "$label: the loop closed with reason $(closed_reason), not $reason"
  [[ "$(count_event fix_loop_closed)" == 1 ]] || die "$label: $(count_event fix_loop_closed) close events, not 1"
  [[ "$(count_event fixer_round)" == "$rounds" ]] || die "$label: $(count_event fixer_round) fixer_round events, not $rounds"
  [[ "$(field .status)" == verifier_failed ]] || die "$label: the stage is $(field .status), not verifier_failed"
  [[ -z "$(git -C "$repo" diff --name-only "$base" dev -- . ":(exclude)stage-cards/$stage.md")" ]] || die "$label: the base branch gained more than the card's Recovery log"
}

case_a_pass() {
  verdicts I1 I2 P; fixture; drive 30
  quiet_while_open "(a)"
  [[ "$(field .status)" == completed ]] || trace_fail "(a) the stage did not land after two fix rounds"
  [[ "$(field .fixer_round)" == 2 ]] || die "(a) fixer_round is $(field .fixer_round), not 2"
  git -C "$repo" show dev:output | grep -qx 'fix round 2' || die "(a) the landed output does not hold the second round's repair"
  awk -F'\t' '$1 != 0 || $2 != 0 { bad = 1 } END { exit bad }' "$case_dir/trace" || trace_fail "(a) a landed loop counted a failure or escalated"
  ev_is fix_loop_opened 'length == 1 and .[0].rounds_limit == 10 and .[0].allowance_tokens == 3000000' \
    || die "(a) fix_loop_opened is not one event with rounds_limit 10 and allowance_tokens 3000000: $(loop_events fix_loop_opened)"
  [[ "$(count_event fixer_round)" == 2 ]] || die "(a) the ledger holds $(count_event fixer_round) fixer_round events, not 2"
  loop_events fix_collected | jq -e 'length == 2 and ([.[].round] == [1,2]) and all(.[]; .outcome == "fixed" and (.candidate | test("^[0-9a-f]{40}$")))' >/dev/null \
    || die "(a) fix_collected is not two fixed rounds with candidate commits: $(loop_events fix_collected)"
  loop_events fix_loop_closed | jq -e 'length == 1 and .[0].reason == "passed" and .[0].rounds == 2 and (.[0].spend_tokens | type == "number" and . >= 4000)' >/dev/null \
    || die "(a) fix_loop_closed is not one passed event over two rounds with the fixers' spend: $(loop_events fix_loop_closed)"
  events | jq -s -e --arg s "$stage" '
    ([.[] | select(.event | IN("fix_loop_opened","fix_collected","fix_loop_closed"))]
      | all(.[]; .v == 1 and .stage == $s and .source == "live" and (.key | type == "string" and length > 0)))
    and ([.[].seq] as $q | ($q | length) > 0 and all(range(1; $q | length); $q[.] > $q[. - 1]))' >/dev/null \
    || die "(a) a loop event lacks v, stage, source or key, or seq does not increase"
  [[ ! -e "$repo/state/uat/$stage/fix-loop.jsonl" ]] || die "(a) a separate fix-loop.jsonl was written"
  grep -qx -- '- \*\*Recovery attempt:\*\* 1' "$card" || die "(a) the card's Recovery attempt line moved"
  [[ -n "$validator" ]] || die "(a) no python with jsonschema and yaml to validate the state"
  "$validator" - "$root/schemas/state.yaml.json" "$yaml" <<'PY' || die "(a) state.yaml does not validate against schemas/state.yaml.json"
import json, sys, yaml, jsonschema
errors = list(jsonschema.Draft202012Validator(json.load(open(sys.argv[1]))).iter_errors(yaml.safe_load(open(sys.argv[2]))))
sys.exit(1 if errors else 0)
PY
}

case_b_rounds() {
  verdicts I1 I2 I1 I2; meta=$'- **Recovery attempts:** 10\n- **Fix rounds:** 3' fixture; drive 40
  quiet_while_open "(b)"
  stopped "(b)" rounds-spent 3
  [[ "$(field .fixer_round)" == 3 ]] || die "(b) fixer_round is $(field .fixer_round), not 3"
  ev_is fix_loop_opened '[.[].rounds_limit] == [3]' || die "(b) fix_loop_opened does not carry rounds_limit 3"
}

case_b_default() {
  verdicts I1 I2; export FIX_ROUND_BASE=9; meta="" extra='{"fixer_round":9}' fixture; drive 20
  quiet_while_open "(b-default)"
  stopped "(b-default)" rounds-spent 1
  ev_is fix_loop_opened '[.[].rounds_limit] == [10]' || die "(b-default) a card with neither line did not get rounds_limit 10"
  [[ "$(count_event fixer_round)" == 1 && "$(field .fixer_round)" == 10 ]] || die "(b-default) the one round was not round 10"
}

case_c_allowance() {
  verdicts I1 I2 P; meta=$'- **Recovery attempts:** 10\n- **Loop allowance:** 1000' fixture; drive 20
  quiet_while_open "(c)"
  stopped "(c)" allowance 1
  ev_is fix_loop_opened '[.[].allowance_tokens] == [1000]' || die "(c) fix_loop_opened does not carry allowance_tokens 1000"
}

case_c_basis() {
  verdicts I1 I2 P; basis='0.0005M cache-inclusive tokens for one worker and verifier attempt' fixture; drive 20
  quiet_while_open "(c-basis)"
  stopped "(c-basis)" allowance 1
  ev_is fix_loop_opened '[.[].allowance_tokens] == [1500]' || die "(c-basis) a 0.0005M spend basis did not give allowance_tokens 1500"
}

case_c_none() {
  verdicts I1 P; basis='one attempt, about a morning' fixture; drive 4
  todays_path "(c-none) no allowance"
}

case_d_no_progress() {
  verdicts I1 I1 I1 P; fixture; drive 30
  quiet_while_open "(d)"
  stopped "(d)" no-progress 2
}

case_e_class() (
  verdicts 'I1 O2' P
  fixture
  mkdir "$case_dir/referee-bin"
  cat > "$case_dir/referee-bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
for arg in "$@"; do
  if [[ "$arg" == claude ]]; then
    printf 'called\n' >> "$FIX_CASE_DIR/referee-calls"
    printf 'Total tokens: 2000\n'
    exit 0
  fi
done
exec "$FIX_SCRATCH/bin/op-fetch" "$@"
STUB
  chmod +x "$case_dir/referee-bin/op-fetch"
  export PATH="$case_dir/referee-bin:$PATH" AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
  fire
  ev_is referee_dispatched 'length == 1 and .[0].trigger == "class"' || die "(e) opening oracle FAIL did not dispatch one class referee"
  [[ "$(loop_phase)" == open && "$(failures)" == 0 && "$(escalations)" == 0 ]] || trace_fail "(e) opening FAIL was counted before the ruling"
  local p
  p="$(field '.referee_pid // empty')"
  [[ "$p" =~ ^[0-9]+$ ]] || die "(e) no referee PID recorded"
  for _ in $(seq 1 100); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
  drive 6
  quiet_while_open "(e)"
  stopped "(e) referee exited without a ruling" class 0
  [[ "$(wc -l < "$case_dir/referee-calls" | tr -d ' ')" == 1 && ! -e "$case_dir/fixer-calls" ]] || die "(e) expected one referee and zero fixers"
)
case_e_unclassified() { verdicts U1 P; fixture; drive 4; todays_path "(e-unclassified) an unclassified criterion"; }
case_e_class_inside() {
  verdicts I1 E2 P; fixture; drive 20
  quiet_while_open "(e-inside)"
  stopped "(e-inside)" class 1
}

case_f_dispute() {
  verdicts I1 P; fixer_plan dispute; fixture; drive 20
  quiet_while_open "(f)"
  stopped "(f)" dispute 1
  ev_is fix_collected '[.[] | {round, outcome, candidate}] == [{"round":1,"outcome":"dispute","candidate":null}]' \
    || die "(f) fix_collected is not one dispute with no candidate: $(loop_events fix_collected)"
}

case_g_gate() {
  verdicts I1 P; fixture
  touch "$case_dir/quota-refuse"
  fire; fire; fire
  quiet_while_open "(g)"
  [[ "$(loop_phase)" == open ]] || trace_fail "(g) the loop is not open while the quota gate refuses"
  [[ "$(count_event fixer_round)" == 0 && "$(cat "$case_dir/fixer-calls" 2>/dev/null || echo 0)" == 0 ]] || die "(g) a fixer started while the quota gate refused"
  [[ "$(field .status)" == verifier_failed ]] || die "(g) the held stage is $(field .status)"
  rm -f "$case_dir/quota-refuse"
  drive 20
  quiet_while_open "(g)"
  [[ "$(field .status)" == completed && "$(field .fixer_round)" == 1 ]] || trace_fail "(g) the round did not run once the gate passed"
}

case_h_hold() {
  verdicts I1 I1 I1; with_other=1 fixture
  eval "real_$(declare -f spawn_worker_for_stage)"
  spawn_worker_for_stage() {
    local id pid
    id="$(basename "$1" .md)"
    if [[ "$id" != "$other" ]]; then real_spawn_worker_for_stage "$@"; return; fi
    loop_phase >>"$case_dir/other-starts"
    sleep 600 & pid=$!
    printf '%s\n' "$pid" >>"$scratch/pids"
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)).worker_pid = $pid | .current_stage = $id' --arg id "$other" --argjson pid "$pid"
  }
  drive 30
  quiet_while_open "(h)"
  [[ "$(closed_reason)" == no-progress ]] || trace_fail "(h) the loop did not close on no-progress"
  [[ -s "$case_dir/other-starts" ]] || die "(h) the independent stage was not dispatched after the loop closed"
  [[ "$(head -n 1 "$case_dir/other-starts")" == closed ]] || die "(h) the independent stage was dispatched while the loop was $(head -n 1 "$case_dir/other-starts")"
}

case_i_refused() {
  verdicts I1 P; fixer_plan frozen fixed; fixture; drive 30
  quiet_while_open "(i)"
  ev_is fix_collected '[.[] | {round, outcome}] == [{"round":1,"outcome":"refused"},{"round":2,"outcome":"fixed"}]' \
    || die "(i) fix_collected is not a refused round 1 then a fixed round 2: $(loop_events fix_collected)"
  [[ "$(field .status)" == completed && "$(closed_reason)" == passed ]] || trace_fail "(i) the second round did not land"
  [[ "$(git -C "$repo" show dev:check.sh)" == "$(git -C "$repo" show "$base:check.sh")" ]] || die "(i) the refused frozen edit reached the base branch"
}

all_cases=(a-pass b-rounds b-default c-allowance c-basis c-none d-no-progress e-class e-unclassified e-class-inside f-dispute g-gate h-hold i-refused)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  mkdir -p "$scratch/$name"
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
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
  printf 'PASS: 201-fix-loop: the tick runs bounded fix rounds, counts and escalates a stopped loop once, and records it in the attempt ledger (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 201-fix-loop\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
