#!/usr/bin/env bash
# Subscriber and worker-result fixture adapted from stage 201.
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
fail() { printf 'FAIL: 237a-reassess-same-visit: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/237a-reassess-same-visit.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_LOCAL_REFS="$scratch/refs" AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
unset AUTOMETTA_CLAUDE_MODE_VERIFIER AUTOMETTA_CODEX_MODE_WORKER
: >"$AUTOMETTA_LOCAL_REFS"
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
for arg in "$@"; do
  if [[ "$arg" == claude ]]; then
    row="$FIX_REPO/state/state.yaml"
    candidate="$(yq -r '.stages[0].wip_commit' "$row")"
    who="Claude Fable 5.2 <claude-fable-5-2@local>"
    verdict="$FIX_REPO/state/verifiers/$FIX_STAGE.json"
    digest="$(shasum -a 256 <"$verdict" | awk '{print $1}')"
    jq -n --arg id "$FIX_STAGE" --arg who "$who" --arg c "$candidate" --arg v "$digest" '
      {stage_id:$id,round:1,referee_identity:$who,candidate:$c,verdict_sha256:$v,
        kind:"reverify",criteria:["2"],reason:"fixture",evidence:"fixture evidence"}'       >"$FIX_REPO/state/uat/$FIX_STAGE/referee/1/ruling.json"
    echo 'Total tokens: 2000'
    exit 0
  fi
done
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
network_preflight_ok() { [[ ! -f "$FIX_CASE_DIR/network-refuse" ]] || { NETWORK_PREFLIGHT_REASON=fixture; return 1; }; }
# Isolate a refusal at dispatch from limits that stop collection itself.
budget_gate_dispatch() {
  [[ ! -e "$FIX_CASE_DIR/budget-refuse" || "$(field '.reassessment.candidate // empty')" == "" ]]
}
budget_ensure_window() { return 0; }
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
fire() {
  local p rc=0
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$case_dir/tick.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc with errexit live: $(tail -n 1 "$case_dir/tick.log")"
  p="$(field '.fixer_pid // ""')"
  if [[ -n "$p" && "$p" != null ]]; then
    for _ in $(seq 1 100); do kill -0 "$p" 2>/dev/null || return 0; sleep 0.1; done
    fail "setup: fixture fixer did not exit"
  fi
}
cases=(open quota network budget hold referee)
if (( $# )); then cases=("$@"); fi
for gate in "${cases[@]}"; do (
  case_name="$gate"
  case "$gate" in
    open|quota|network|budget|hold) verdicts I1 P ;;
    referee) verdicts 'I1 O2' P ;;
    *) fail "unknown case: $gate" ;;
  esac
  fixture
  fire
  [[ "$(field .status)" == verifier_failed ]] || fail 'setup: initial FAIL was not collected'
  if [[ "$gate" == referee ]]; then
    pid="$(field '.referee_pid // ""')"
    [[ "$pid" =~ ^[1-9][0-9]*$ ]] || fail 'setup: referee was not dispatched'
    for _ in $(seq 1 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
    ! kill -0 "$pid" 2>/dev/null || fail 'setup: fixture referee did not exit'
    [[ -s "$repo/state/uat/$stage/referee/1/ruling.json" ]] || fail 'setup: referee ruling missing'
  else
    if [[ "$(field '.fixer_pid // 0')" == 0 ]]; then fire; fi
    [[ "$(field .fixer_round)" == 1 && -s "$repo/state/fixers/$stage.json" ]] || fail 'setup: fixer result missing'
  fi
  envelope="$repo/state/envelopes/$stage.json"
  cp "$envelope" "$case_dir/envelope.before"
  case "$gate" in
    quota|network) touch "$case_dir/$gate-refuse" ;;
    budget) touch "$case_dir/budget-refuse" ;;
    hold) budget_set_hold "$repo" held '' "$(date -u +%FT%TZ)" ;;
  esac
  fire
  [[ "$(field .status)" == in_progress && "$(field '.reassessment.candidate // ""')" != "" ]] ||
    fail "$gate: collection did not arm reassessment"
  cmp -s "$envelope" "$case_dir/envelope.before" || fail "$gate: worker envelope changed"
  if [[ "$gate" == open || "$gate" == referee ]]; then
    [[ "$(cat "$case_dir/verifier-calls")" == 2 ]] || fail 'collection armed reassessment but did not start its verifier in this visit'
    fire
    [[ "$(cat "$case_dir/verifier-calls")" == 2 ]] || fail 'next visit duplicated the verifier'
  else
    [[ "$(cat "$case_dir/verifier-calls")" == 1 && "$(field .verifier_attempts)" == 1 ]] ||
      fail "$gate: held verifier started or consumed an attempt"
  fi
); done
# AUTOMETTA-CONTRACT-END
echo 'PASS gated reassessment in the collecting visit'
