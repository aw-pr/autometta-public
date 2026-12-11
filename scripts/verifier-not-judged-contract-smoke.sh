#!/usr/bin/env bash
# Frozen contract for stage card 251. A verifier criterion may be NOT JUDGED
# (this seat was meant to judge it and could not) or OPERATOR (the card
# assigns it to the operator; no seat judges it). NOT JUDGED blocks an overall
# PASS and goes to the referee like an environment-class FAIL: no fixer, no
# failure counted and no escalation before the ruling. OPERATOR, on a
# criterion the card declares in `Operator criteria`, does not block PASS and
# is named in the landing notice; on an undeclared criterion it counts as NOT
# JUDGED. The fixture is card 201's: the tick's own fire against a
# throwaway subscriber whose verifier has just written its verdict.
#
# Usage: verifier-not-judged-contract-smoke.sh [case]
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
fail() { printf 'FAIL: 251-verifier-not-judged: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/251-verifier-not-judged.md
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

# A verdict code is `P`, or an overall word followed by criterion tokens such
# as `FAIL I1 N2` or `PASS R2`. The letter is the verdict of that criterion:
# I a FAIL of class implementation, N NOT JUDGED, R OPERATOR. The digit is
# the criterion; criteria 1 and 2 not named are PASS.
write_verdict() {
  jq -n --arg id "$stage" --arg code "$1" --arg ran "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    ($code | split(" ")) as $all
    | (if $code == "P" then "PASS" else $all[0] end) as $overall
    | (if $code == "P" then [] else $all[1:] end) as $t
    | def crit($n): ([$t[] | select(.[1:] == ($n | tostring))] | .[0]) as $f
      | {id:$n, name:("criterion " + ($n | tostring)),
         verdict:({"I":"FAIL","N":"NOT JUDGED","R":"OPERATOR"}[($f // "P")[0:1]] // "PASS"),
         evidence:(if $f then "fixture finding " + $f else "fixture pass" end)}
        + (if ($f // "")[0:1] == "I" then {failure_class:"implementation", defect_class:"fixture defect",
             breaks:("criterion " + ($n | tostring))} else {} end);
    {stage_id:$id, verifier_identity:"Claude Opus 5.5 <claude-opus-5-5@local>", verifier_invocation:"fixture",
     ran_at:$ran, criteria:[crit(1), crit(2)], additional_findings:"", overall:$overall}' \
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

landing_events() {
  local dir="$AUTOMETTA_HOME/lifecycle-events"
  [[ -d "$dir" ]] || { printf '[]'; return; }
  find "$dir" -name '*.json' -exec cat {} + | jq -s --arg s "$stage" --arg r "$repo" '[.[] | select(.repo == $r and .stage == $s and (.kind | IN("stage_landed","stage_awaiting_integration","stage_finished")))]'
}
referee_stub() {
  mkdir -p "$case_dir/referee-bin"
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
}
# The first fire hands the stage to one class referee, starts no fixer,
# counts nothing and escalates nothing.
to_referee() {
  local label="$1" p
  referee_stub
  fire
  [[ "$(field .status)" != completed ]] || die "$label: the stage landed"
  ev_is referee_dispatched 'length == 1 and .[0].trigger == "class"' \
    || die "$label: no class referee was dispatched (stage $(field .status), loop $(loop_phase), declines $(loop_events fix_loop_declined))"
  [[ "$(failures)" == 0 && "$(escalations)" == 0 ]] || trace_fail "$label: a failure was counted or escalated before the ruling"
  [[ "$(cat "$case_dir/fixer-calls" 2>/dev/null || echo 0)" == 0 ]] || die "$label: a fixer was started"
  sealed "$label"
  p="$(field '.referee_pid // ""')"
  [[ -z "$p" ]] || for _ in $(seq 1 100); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
}
# The verdict the tick acts on is the one it sealed: the completion receipt's
# digest is the live artefact's, its overall is FAIL, and the recovery report
# accepted it.
sealed() {
  local label="$1" live
  live="$(shasum -a 256 <"$repo/state/verifiers/$stage.json" | awk '{print $1}')"
  [[ "$(field '.verifier_completed_receipt.sha256 // ""')" == "$live" ]] \
    || die "$label: the completion receipt does not seal the artefact the tick acted on"
  jq -e '.overall == "FAIL"' "$repo/state/verifiers/$stage.json" >/dev/null || die "$label: the sealed artefact's overall is not FAIL"
  ! grep -q 'recovery report could not record' "$case_dir/tick.log" || die "$label: the recovery report rejected the verdict"
}
lands() {
  local label="$1"
  fire; fire
  [[ "$(field .status)" == completed ]] || trace_fail "$label: the stage did not land (status $(field .status))"
  [[ "$(failures)" == 0 && "$(escalations)" == 0 ]] || trace_fail "$label: a failure was counted or escalated"
}
operator_meta='- **Recovery attempts:** 10
- **Operator criteria:** 2'

case_not_judged_fail() { verdicts 'FAIL N2' P; fixture; to_referee "not-judged-fail"; }
case_not_judged_overall_pass() {
  verdicts 'PASS N2' P; fixture; to_referee "not-judged-overall-pass"
  local kept="$repo/state/verifiers/$stage.as-written.json"
  [[ -f "$kept" ]] && jq -e '.overall == "PASS" and (.criteria[1].verdict == "NOT JUDGED")' "$kept" >/dev/null \
    || die "not-judged-overall-pass: the verifier's own bytes were not kept as $stage.as-written.json"
}
case_not_judged_beside_implementation() { verdicts 'FAIL I1 N2' P; fixture; to_referee "not-judged-beside-implementation"; }
case_operator_undeclared() { verdicts 'PASS R2' P; fixture; to_referee "operator-undeclared"; }
case_operator_declared_lands() {
  verdicts 'PASS R2'; meta="$operator_meta" fixture
  lands "operator-declared"
  local events
  events="$(landing_events)"
  jq -e 'length == 1' <<<"$events" >/dev/null || die "operator-declared: expected one landing notice, got $(jq -c '[.[].kind]' <<<"$events")"
  jq -e '.[0].operator_criteria | type == "array" and (map(tostring) == ["2"])' <<<"$events" >/dev/null \
    || die "operator-declared: the landing notice does not list operator criterion 2: $(jq -c '.[0] | {kind, operator_criteria}' <<<"$events")"
}
case_plain_pass_no_operator() {
  verdicts P; fixture
  lands "plain-pass"
  local events
  events="$(landing_events)"
  jq -e 'length == 1 and ((.[0].operator_criteria // []) | length == 0)' <<<"$events" >/dev/null \
    || die "plain-pass: a landing with no operator criteria listed some: $(jq -c '[.[] | {kind, operator_criteria}]' <<<"$events")"
}
case_operator_beside_implementation() {
  verdicts 'FAIL I1 R2' P; meta="$operator_meta" fixture
  fire
  ev_is fix_loop_opened 'length == 1' || die "operator-beside-implementation: the fix loop did not open for an implementation FAIL beside a declared operator criterion (declines $(loop_events fix_loop_declined))"
  [[ "$(count_event referee_dispatched)" == 0 ]] || die "operator-beside-implementation: a referee was dispatched"
}
case_schema_and_text() {
  jq -e '[.. | objects | select(has("enum")) | .enum] | any(index("NOT JUDGED") and index("OPERATOR") and index("PASS") and index("FAIL"))' \
    "$root/schemas/verifier.json" >/dev/null || die "schema: no criterion verdict enum admits PASS, FAIL, NOT JUDGED and OPERATOR"
  jq -e '[.. | objects | select(has("enum")) | .enum | select(index("PASS") and index("FAIL") and (length == 2))] | length >= 1' \
    "$root/schemas/verifier.json" >/dev/null || die "schema: overall is no longer PASS or FAIL only"
  grep -q 'NOT JUDGED' "$root/templates/verifier-prompt.md" && grep -q 'OPERATOR' "$root/templates/verifier-prompt.md" \
    || die "prompt: templates/verifier-prompt.md does not name NOT JUDGED and OPERATOR"
  grep -q '\*\*Operator criteria:\*\*' "$root/templates/stage-card.md" || die "template: templates/stage-card.md does not document Operator criteria"
}

all_cases=(not-judged-fail not-judged-overall-pass not-judged-beside-implementation operator-undeclared operator-declared-lands plain-pass-no-operator operator-beside-implementation schema-and-text)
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
printf 'PASS: 251-verifier-not-judged (%s cases)\n' "${#selected[@]}"
