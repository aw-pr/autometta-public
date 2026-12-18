#!/usr/bin/env bash
# Frozen contract for stage card 202. `phat-controller.sh referee` is one
# entry point a chat or the tick calls with a stage and its latest FAIL
# verdict. With no referee running it dispatches one in the other family from
# the fixer; once that referee has exited it reads the ruling the referee
# wrote and applies what the ruling's kind allows, and nothing more.
#
# The referee's judgement is not tested: a stub op-fetch on PATH stands in for
# the model and copies a ruling the case wrote into the round directory. What
# is tested is the mechanics: what the dispatch reads and records, the ruling
# schema, what each ruling kind may change, the refusal of a change to a
# frozen test or a criterion that carries no flag, the amendment authority,
# the one-tier step-up and the flag reaching the hand-back list.
#
# Usage: referee-contract-smoke.sh [case]
#   case: one case name, or a prefix (a, b, c, d, e, f, g, h, k, s) to run
#         every case that starts with it.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
cleanup() {
  local p
  if [[ -f "$scratch/pids" ]]; then
    while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  fi
  rm -rf "$scratch"
}
trap cleanup EXIT
only="${1:-}"
fail() { printf 'FAIL: 202-referee: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/202-referee.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
export AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_REPAIR_SESSION=alice REF_CAPTURE="$scratch/capture" REF_PIDS="$scratch/pids"
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$AUTOMETTA_ESCALATIONS" "$HOME" "$TMPDIR" "$REF_CAPTURE" "$scratch/bin"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
# The stub referee records how it was started, waits while the case holds it
# (STUB_HOLD names a file the case creates to release it), then copies the
# ruling the case prepared (and a replacement test beside it) into the round
# directory.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$REF_PIDS"
n="$(find "$REF_CAPTURE" -name 'argv-*' | wc -l | tr -d ' ')"
printf '%s\n' "$@" >"$REF_CAPTURE/argv-$n"
[[ -t 0 ]] || cat >>"$REF_CAPTURE/argv-$n" 2>/dev/null || true
while [[ -n "${STUB_HOLD:-}" && ! -e "$STUB_HOLD" ]]; do sleep 0.1; done
if [[ -n "${STUB_TAMPER:-}" ]]; then printf 'tampered\n' >>"$STUB_TAMPER"; fi
if [[ -n "${RULING_SRC:-}" && -f "$RULING_SRC" ]]; then
  mkdir -p "$(dirname "$RULING_DST")"
  [[ ! -f "$(dirname "$RULING_SRC")/test-file" ]] || cp "$(dirname "$RULING_SRC")/test-file" "$(dirname "$RULING_DST")/test-file"
  cp "$RULING_SRC" "$RULING_DST"
fi
printf 'Total tokens: 2000\n'
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { return 0; }
network_preflight_ok() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
ctl() { "$root/bin/autometta" phat-controller "$@"; }
stage=99-ruled
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
astra='GPT-6.3 Astra <gpt-6-3-astra@local>'
astra62='GPT-6.2 Astra <gpt-6-2-astra@local>'
fable='Claude Fable 5.2 <claude-fable-5-2@local>'
marker=AUTOMETTA-CONTRACT-

# A subscriber whose stage failed verification: the preserved commit on a wip
# branch, the run worktree standing on it, a FAIL verdict and a budget. No
# repair claim is held and no fixer or referee has run.
fixture() {
  local worker="${1:-$sol}" extra="${2:-}"
  worker_id="$worker"
  repo="$scratch/$case_name/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  verdict="$repo/state/verifiers/$stage.json"
  src="$scratch/$case_name/src"
  out="$scratch/$case_name/referee.out"
  loop="$repo/state/uat/$stage/attempts.jsonl"
  flags="$repo/state/referee-flags.jsonl"
  mkdir -p "$repo" "$src"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  old_digest="$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")"
  printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n%s\n## Objective\n\nThe output shows the result.\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
    "$worker" "$extra" "$old_digest" >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  git -C "$work" add output
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" branch "wip/$stage-attempt-1" "$wip"
  jq -n --arg id "$stage" --arg base "$base" --arg wip "$wip" --arg w "$worker" \
    '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261128-120000",worker:$w,
    verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
    wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"output reads impl",
    failure_class:"oracle",defect_class:"exact match on a prefix",breaks:"criterion 1"}]}' >"$verdict"
  verdict_sha="$(shasum -a 256 <"$verdict" | awk '{print $1}')"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  gates_before="$(gates)"
  cp "$card" "$scratch/$case_name/card.before"
  export RULING_DST="$repo/state/uat/$stage/referee/1/ruling.json"
  unset RULING_SRC STUB_TAMPER STUB_HOLD
}
gates() { jq -c '[.token_cap_total, .clock_tick_cap, .wall_clock_cap_seconds, .consecutive_failure_cap, .consecutive_failures, .halted]' "$repo/state/budget.json"; }
field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
set_field() { STAGE="$stage" yq -i "(.stages[] | select(.id == strenv(STAGE))) |= ($1)" "$yaml"; }
row_without() { yq -o=json -I=0 ".stages[] | select(.id == \"$stage\") | with_entries(select(.key | test(\"$1\") | not))" "$yaml"; }
captures() { find "$REF_CAPTURE" -name 'argv-*' | wc -l | tr -d ' '; }
result() { grep '^{' "$out" | tail -n 1; }
referee() {
  local status=0
  set +e
  ( main referee "$repo" "$stage" "$@" ) >"$out" 2>"$out.err"
  status=$?
  set -e
  return "$status"
}
wait_referee() {
  local p i
  p="$(field '.referee_pid // ""')"
  [[ "$p" =~ ^[0-9]+$ ]] || die "no referee_pid recorded after dispatch: $(tail -n 1 "$out.err")"
  for i in $(seq 1 75); do kill -0 "$p" 2>/dev/null || return 0; sleep 0.2; done
  die "the stub referee did not exit"
}
# A ruling of the given kind for round ROUND, with extra JSON merged in.
ruling() {
  local kind="$1" extra="${2:-}" r="${3:-1}"
  [[ -n "$extra" ]] || extra='{}'
  jq -n --arg id "$stage" --arg who "$fable" --arg c "$wip" --arg v "$verdict_sha" --arg k "$kind" --argjson r "$r" --argjson x "$extra" \
    '{stage_id:$id,round:$r,referee_identity:$who,candidate:$c,verdict_sha256:$v,kind:$k,criteria:["1"],reason:("REASON-"+$k)} + $x' >"$src/ruling.json"
  export RULING_SRC="$src/ruling.json"
}
proofs='{"evidence":"EVIDENCE-text","test_file":"test-file","proofs":{"requirement":"criterion 1 asks that the output show the result","valid_rejected_before":"old test rejects impl: exit 1","valid_accepted_after":"new test accepts impl: exit 0","invalid_rejected_after":"new test rejects wrong: exit 1"}}'
tighten_proofs='{"evidence":"EVIDENCE-text","test_file":"test-file","proofs":{"requirement":"criterion 1 asks that the output show the result and nothing else","invalid_accepted_before":"printf implementation\\nstray\\n >output: old test exit 0","invalid_rejected_after":"same output: new test exit 1","valid_accepted_after":"printf implementation\\n >output: new test exit 0"}}'
replacement() { printf '# %sBEGIN card=stage-cards/%s.md\n%s\n# %sEND\n' "$marker" "$stage" "$1" "$marker" >"$src/test-file"; }
# Dispatch the referee, let the stub exit, then collect its ruling.
rule() {
  local rc=0
  referee "${1:-class}" || rc=$?
  [[ "$rc" == 0 ]] || die "referee dispatch exited $rc on an eligible stage: $(tail -n 1 "$out.err")"
  [[ -z "${STUB_HOLD:-}" ]] || touch "$STUB_HOLD"
  wait_referee
  rc=0
  referee || rc=$?
  collected_rc="$rc"
}
unmoved() {
  local label="$1"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] || die "$label: the run worktree is not on the preserved commit"
  [[ -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" && -L "$work/state" ]] || die "$label: the run worktree is dirty or lost its state link"
  cmp -s "$work/check.sh" "$repo/check.sh" && [[ "$(git -C "$repo" show dev:check.sh)" == "$(git -C "$repo" show "$base:check.sh")" ]] || die "$label: the frozen test changed"
  [[ "$(field .status)" == verifier_failed ]] || die "$label: the stage left verifier_failed"
  [[ "$(gates)" == "$gates_before" ]] || die "$label: a budget gate or the failure count changed"
}
no_flag() { [[ ! -s "$flags" ]] || ! jq -e --arg s "$stage" 'select(.stage_id == $s)' "$flags" >/dev/null 2>&1 || die "$1: a flag was written to the hand-back list"; }
# The last referee event of card 207's ledger shape in the stage's attempt ledger.
last_loop() {
  jq -c --arg s "$stage" 'select((.event | tostring | startswith("referee_")) and .v == 1 and .stage == $s and .source == "live"
    and (.seq | type) == "number" and (.ts | type) == "string" and (.key | type) == "string" and (.key | length) > 0 and has("attempt"))' \
    "$loop" 2>/dev/null | tail -n 1 || true
}
refused() {
  local label="$1"
  [[ "$collected_rc" == 3 ]] || die "$label: the ruling was not refused with exit 3 (exit $collected_rc)"
  [[ "$(result | jq -r .status)" == refused ]] || die "$label: the printed status is not refused: $(result)"
  [[ ! -e "$repo/state/uat/$stage/referee/1/decision.json" ]] || die "$label: a decision was written for a refused ruling"
  [[ "$(field '.referee_pid // "null"')" == null ]] || die "$label: referee_pid was left set"
  last_loop | jq -e '.event == "referee_ruling" and .status == "refused" and .next == "park"' >/dev/null 2>&1 || die "$label: no refused line in the attempt ledger"
  no_flag "$label"
}
# A frozen-test change applied: one referee commit on the preserved commit
# changing only the test and the card, the digests on the card and in the
# trailer, the primary card equal to the candidate's, a flag and a decision
# that reassess arms.
applied_test_change() {
  local kind="$1" meaning="$2" candidate new_digest decision
  [[ "$collected_rc" == 0 ]] || die "($kind) referee exited $collected_rc on a valid $kind ruling: $(tail -n 1 "$out.err")"
  result | jq -e --arg k "$kind" '.status == "ruled" and .kind == $k and .next == "reassess" and .flagged == true' >/dev/null 2>&1 || die "($kind) printed result is wrong: $(result)"
  decision="$(result | jq -r .decision)"; [[ "$decision" == /* ]] || decision="$repo/$decision"
  candidate="$(git -C "$work" rev-parse HEAD)"
  [[ "$candidate" != "$wip" && "$(git -C "$work" rev-parse "$candidate^")" == "$wip" ]] || die "($kind) no child commit of the preserved commit"
  [[ "$(git -C "$work" show -s --format='%an <%ae>' "$candidate")" == "$fable" ]] || die "($kind) the commit is not authored by the referee"
  [[ "$(git -C "$work" diff --name-only "$wip" "$candidate" | sort | tr '\n' ' ')" == "check.sh stage-cards/$stage.md " ]] || die "($kind) the commit changes more than the test and the card"
  cmp -s "$work/check.sh" "$src/test-file" || die "($kind) the committed test is not the referee's replacement"
  new_digest="$("$root/scripts/check-contract-test-gate.sh" print "$work/check.sh")"
  git -C "$work" show -s --format=%B "$candidate" | grep -qxF "Autometta-Contract-Amended: $old_digest $new_digest" || die "($kind) the commit carries no Autometta-Contract-Amended trailer with both digests"
  python3 - "$scratch/$case_name/card.before" "$work/stage-cards/$stage.md" "$old_digest" "$new_digest" <<'PY' || die "($kind) the card is not the old card with the new digest and one Referee ruling section"
import re, sys
before, after, old, new = open(sys.argv[1]).read(), open(sys.argv[2]).read(), sys.argv[3], sys.argv[4]
if f"- **Assertions digest:** `{new}`" not in after:
    sys.exit("new digest missing")
head = before.replace(old, new).rstrip("\n")
if not after.startswith(head):
    sys.exit("card changed before the appendix")
tail = after[len(head):]
if not tail.startswith("\n\n## Referee ruling\n") or re.search(r"^#", tail[len("\n\n## Referee ruling\n"):], re.M):
    sys.exit("appendix is not one Referee ruling section")
if old not in tail or new not in tail:
    sys.exit("section lacks both digests")
PY
  [[ "$(git -C "$repo" show "dev:stage-cards/$stage.md")" == "$(cat "$work/stage-cards/$stage.md")" ]] || die "($kind) the primary card is not committed with the candidate's card"
  local keys='["requirement","valid_rejected_before","valid_accepted_after","invalid_rejected_after"]'
  [[ "$kind" != tighten ]] || keys='["requirement","invalid_accepted_before","invalid_rejected_after","valid_accepted_after"]'
  jq -e --arg c "$candidate" --argjson k "$keys" '. as $d | .route == "oracle" and .candidate == $c and ([$k[] | $d[.] | type == "string" and length > 0] | all)' "$decision" >/dev/null 2>&1 \
    || die "($kind) the decision is not an oracle decision for the candidate with the four proofs of a $kind"
  jq -se --arg s "$stage" --arg k "$kind" --arg o "$old_digest" --arg n "$new_digest" --argjson m "$meaning" \
    'any(.[]; .stage_id == $s and .round == 1 and .kind == $k and .old_digest == $o and .new_digest == $n and .meaning_changed == $m)' "$flags" >/dev/null 2>&1 \
    || die "($kind) no flag for the change on the hand-back list"
  last_loop | jq -e --arg k "$kind" '.event == "referee_ruling" and .round == 1 and .kind == $k and .next == "reassess" and .flagged == true' >/dev/null 2>&1 || die "($kind) no ruling line in the attempt ledger"
  [[ "$(field '.referee_pid // "null"')" == null && "$(field .status)" == verifier_failed ]] || die "($kind) referee left referee_pid set or changed status"
  [[ "$(gates)" == "$gates_before" ]] || die "($kind) a budget gate or the failure count changed"
  applied_decision="$decision"; applied_candidate="$candidate"; applied_digest="$new_digest"
}
arms() {
  ctl reassess "$repo" "$stage" "$applied_decision" >"$scratch/$case_name/reassess.out" 2>&1 || die "$1: reassess refused the referee's decision: $(tail -n 1 "$scratch/$case_name/reassess.out")"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$applied_candidate" ]] || die "$1: reassess did not arm the candidate"
}

case_a_start() {
  fixture
  export STUB_HOLD="$scratch/$case_name/release"
  local rc=0 before p entry
  before="$(row_without '^referee_')"
  referee class || rc=$?
  [[ "$rc" == 0 ]] || die "(a) referee exited $rc on an eligible stage: $(tail -n 1 "$out.err")"
  result | jq -e --arg r "state/uat/$stage/referee/1/ruling.json" '.status == "dispatched" and .round == 1 and (.ruling | endswith($r))' >/dev/null 2>&1 \
    || die "(a) the printed result does not say dispatched with the round-1 ruling path: $(result)"
  [[ "$(captures)" == 1 ]] || die "(a) expected one referee dispatch, saw $(captures)"
  grep -qx claude "$REF_CAPTURE/argv-0" || die "(a) the referee of a GPT worker was not started in the claude family"
  for want in "stage-cards/$stage.md" "state/verifiers/$stage.json" "state/uat/$stage/attempts.jsonl" "state/uat/$stage/referee/1/ruling.json"; do
    grep -qF "$want" "$REF_CAPTURE/argv-0" || die "(a) the referee prompt does not name $want"
  done
  p="$(field .referee_pid)"
  [[ "$(field .referee_identity)" == "$fable" && "$(field .referee_round)" == 1 && "$(field .referee_trigger)" == class ]] \
    || die "(a) referee_identity, referee_round or referee_trigger is wrong"
  [[ "$(row_without '^referee_')" == "$before" ]] || die "(a) dispatch changed a stage property outside referee_*"
  entry="$repo/state/active-agents/$p.json"
  jq -e --arg l "state/logs/$stage-referee.log" '.role == "referee" and (.log_path // .log | endswith($l))' "$entry" >/dev/null 2>&1 \
    || die "(a) the referee is not registered with role referee and its log"
  last_loop | jq -e '.event == "referee_dispatched" and .round == 1 and .trigger == "class"' >/dev/null 2>&1 || die "(a) no dispatch line in the attempt ledger"
  [[ "$(gates)" == "$gates_before" ]] || die "(a) dispatch changed a budget gate"
  rc=0; before="$(row_without '^$')"
  referee || rc=$?
  [[ "$rc" == 3 && "$(result | jq -r .status)" == running && "$(captures)" == 1 && "$(row_without '^$')" == "$before" ]] \
    || die "(a) a call while the referee runs did not hold with status running and change nothing (exit $rc)"
  touch "$STUB_HOLD"
  wait_referee
}
check_codex_referee() {
  local expected="$1" model="$2" extra="${3:-}"
  fixture "$fable" "$extra"
  referee class || die "Codex referee refused: $(tail -1 "$out.err")"
  wait_referee
  [[ "$(field .referee_identity)" == "$expected" ]] || die "wrong Codex referee: $(field .referee_identity)"
  [[ "$(captures)" == 1 ]] && grep -qx codex "$REF_CAPTURE/argv-0" &&
    awk -v want="$model" '$0 == "--model" { getline; count++; if ($0 == want) ok=1 } END {exit !(ok && count == 1)}' "$REF_CAPTURE/argv-0" ||
    die "expected a single Codex launch with --model $model"
}
case_a_codex() { check_codex_referee "$astra" gpt-6.3-astra; }
case_a_pinned() { check_codex_referee "$astra62" gpt-6.2-astra "- **Referee:** $astra62"; }
case_b_family() {
  fixture "$sol" "- **Referee:** $astra"
  local rc=0 before; before="$(row_without '^$')"
  referee class || rc=$?
  [[ "$rc" == 3 && "$(captures)" == 0 && "$(row_without '^$')" == "$before" ]] || die "(b-family) a Referee in the fixer's family was not refused with nothing started (exit $rc)"
}
case_b_gates() {
  local i rc before sleeper
  for i in status fixer claim halted pass; do
    case_name="b-gates-$i"; fixture
    case "$i" in
      status) set_field '.status = "completed"' ;;
      fixer) sleep 30 & sleeper=$!; printf '%s\n' "$sleeper" >>"$REF_PIDS"; set_field ".fixer_pid = $sleeper" ;;
      claim) ctl recovery-plan "$repo" "$stage" >"$scratch/$case_name/form.json"
             AUTOMETTA_REPAIR_SESSION=bob ctl repair-activity "$repo" "$stage" claim "$scratch/$case_name/form.json" Bob >/dev/null ;;
      halted) jq '.halted = true | .halt_reason = "token-cap"' "$repo/state/budget.json" >"$scratch/b.json" && mv "$scratch/b.json" "$repo/state/budget.json" ;;
      pass) jq '.overall = "PASS"' "$verdict" >"$scratch/v.json" && mv "$scratch/v.json" "$verdict" ;;
    esac
    rc=0; before="$(row_without '^$')"
    referee class || rc=$?
    [[ "$rc" == 3 ]] || die "(b-gates) $i: referee exited $rc, not 3"
    [[ "$(captures)" == 0 && "$(row_without '^$')" == "$before" ]] || die "(b-gates) $i: something was started or the stage changed"
  done
}
case_c_reverify() {
  fixture; ruling reverify '{"evidence":"EVIDENCE-reverify"}'; rule
  [[ "$collected_rc" == 0 ]] || die "(c-reverify) referee exited $collected_rc: $(tail -n 1 "$out.err")"
  result | jq -e '.status == "ruled" and .kind == "reverify" and .next == "reassess" and .flagged == false' >/dev/null 2>&1 || die "(c-reverify) printed result is wrong: $(result)"
  applied_decision="$(result | jq -r .decision)"; [[ "$applied_decision" == /* ]] || applied_decision="$repo/$applied_decision"
  jq -e --arg c "$wip" '.route == "evidence" and .candidate == $c' "$applied_decision" >/dev/null 2>&1 || die "(c-reverify) the decision is not an evidence decision on the preserved commit"
  unmoved "(c-reverify)"; cmp -s "$card" "$scratch/$case_name/card.before" || die "(c-reverify) the card changed"
  no_flag "(c-reverify)"
  last_loop | jq -e '.event == "referee_ruling" and .kind == "reverify" and .next == "reassess"' >/dev/null 2>&1 || die "(c-reverify) no ruling line in the attempt ledger"
  jq -se 'any(.[]; .role == "referee")' "$repo/state/cost-log.jsonl" >/dev/null 2>&1 || die "(c-reverify) the referee's spend has no cost-log row"
  applied_candidate="$wip"; arms "(c-reverify)"
}
case_c_correct() {
  fixture; replacement '[[ "$(head -n 1 output)" == impl* ]]'; ruling correct "$proofs"; rule
  applied_test_change correct false
  ctl referee-flags "$repo" >"$scratch/$case_name/flags.out" 2>&1 || die "(c-correct) referee-flags failed"
  grep -qF "$stage" "$scratch/$case_name/flags.out" && grep -qF "$applied_digest" "$scratch/$case_name/flags.out" || die "(c-correct) referee-flags does not list the flag"
  arms "(c-correct)"
}
case_c_tighten() {
  fixture; replacement '[[ "$(head -n 1 output)" == implementation ]]
[[ "$(wc -l <output)" -eq 1 ]]'; ruling tighten "$tighten_proofs"; rule
  applied_test_change tighten false
  arms "(c-tighten)"
}
case_d_tighten_drops() {
  fixture; replacement '[[ "$(wc -l <output)" -eq 1 ]]'; ruling tighten "$tighten_proofs"; rule
  refused "(d-tighten-drops)"; unmoved "(d-tighten-drops)"; cmp -s "$card" "$scratch/$case_name/card.before" || die "(d-tighten-drops) the card changed"
}
case_d_ruling() {
  local i
  for i in extra amend-on-correct candidate verdict no-proofs tamper; do
    case_name="d-ruling-$i"; fixture; replacement '[[ "$(head -n 1 output)" == impl* ]]'
    case "$i" in
      extra) ruling reverify '{"evidence":"E","loop_allowance":99}' ;;
      amend-on-correct) ruling correct "$(jq -c '. + {amendment:{criterion:"1",reads_now:"Show the result.",reads_after:"anything"}}' <<<"$proofs")" ;;
      candidate) ruling reverify '{"evidence":"E"}'; jq --arg b "$base" '.candidate = $b' "$src/ruling.json" >"$src/r" && mv "$src/r" "$src/ruling.json" ;;
      verdict) ruling reverify '{"evidence":"E"}'; jq '.verdict_sha256 = ("0" * 64)' "$src/ruling.json" >"$src/r" && mv "$src/r" "$src/ruling.json" ;;
      no-proofs) ruling correct "$(jq -c 'del(.proofs)' <<<"$proofs")" ;;
      tamper) ruling reverify '{"evidence":"E"}'; export STUB_TAMPER="$card" STUB_HOLD="$scratch/$case_name/release" ;;
    esac
    rule
    refused "(d-ruling) $i"
    [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" && "$(field .status)" == verifier_failed ]] || die "(d-ruling) $i: the run worktree moved or the stage left verifier_failed"
    [[ "$(gates)" == "$gates_before" ]] || die "(d-ruling) $i: a budget gate changed"
  done
}
case_d_unflagged() {
  fixture; replacement '[[ "$(head -n 1 output)" == impl* ]]'; ruling correct "$proofs"; rule
  applied_test_change correct false
  : >"$flags"
  ctl reassess "$repo" "$stage" "$applied_decision" >"$scratch/$case_name/reassess.out" 2>&1 && die "(d-unflagged) reassess armed a referee's test change with no flag on the hand-back list"
  [[ "$(field .status)" == verifier_failed ]] || die "(d-unflagged) the stage left verifier_failed"
}
amend='{"amendment":{"criterion":"1","reads_now":"Show the result.","reads_after":"READS-AFTER show the result or its prefix"}}'
case_e_amend() {
  fixture; replacement '[[ "$(head -n 1 output)" == impl* ]]'; ruling amend "$(jq -c ". + $amend" <<<"$proofs")"; rule
  applied_test_change amend true
  grep -qF READS-AFTER "$card" || die "(e-amend) the amended reading is not on the card"
  arms "(e-amend)"
  python3 -c 'import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]); import reassessment as r; print(r.verifier_context(Path(sys.argv[2]), sys.argv[3]))' \
    "$root/scripts/lib" "$repo" "$stage" >"$scratch/$case_name/context.out" 2>&1 || die "(e-amend) verifier_context failed"
  grep -qF READS-AFTER "$scratch/$case_name/context.out" && grep -q Objective "$scratch/$case_name/context.out" \
    || die "(e-amend) the verifier is not told the amended reading and to judge it against the Objective"
}
parked_amendment() {
  local label="$1"
  [[ "$collected_rc" == 3 ]] || die "$label: an amendment under park authority exited $collected_rc, not 3"
  result | jq -e '.status == "ruled" and .kind == "amend" and .next == "park" and .flagged == false' >/dev/null 2>&1 || die "$label: printed result is wrong: $(result)"
  unmoved "$label"; no_flag "$label"
  [[ ! -e "$repo/state/uat/$stage/referee/1/decision.json" ]] || die "$label: a decision was written for a parked amendment"
  git -C "$repo" show "dev:stage-cards/$stage.md" | grep -q PROPOSED-AMENDMENT && grep -qF READS-AFTER "$card" || die "$label: the amendment was not proposed on the card"
  grep -qF -e "- **Assertions digest:** \`$old_digest\`" "$card" || die "$label: the card's digest changed"
}
case_e_park_card() {
  fixture "$sol" '- **Amendment authority:** park'; replacement '[[ "$(head -n 1 output)" == impl* ]]'
  ruling amend "$(jq -c ". + $amend" <<<"$proofs")"; rule
  parked_amendment "(e-park-card)"
}
case_e_park_run() {
  fixture; yq -i '.amendment_authority = "park"' "$yaml"; replacement '[[ "$(head -n 1 output)" == impl* ]]'
  ruling amend "$(jq -c ". + $amend" <<<"$proofs")"; rule
  parked_amendment "(e-park-run)"
}
case_f_rebrief() {
  fixture; ruling rebrief '{"brief":"BRIEF-sharper: sweep every prefix"}'; rule
  [[ "$collected_rc" == 0 ]] || die "(f-rebrief) referee exited $collected_rc: $(tail -n 1 "$out.err")"
  result | jq -e --arg w "$sol" '.status == "ruled" and .next == "fix" and .fixer_identity == $w' >/dev/null 2>&1 || die "(f-rebrief) printed result is wrong: $(result)"
  local brief; brief="$(result | jq -r .brief)"; [[ "$brief" == /* ]] || brief="$repo/$brief"
  grep -qF BRIEF-sharper "$brief" 2>/dev/null || die "(f-rebrief) the brief file does not hold the referee's brief"
  [[ "$(field '.fixer_step_up // "null"')" == null ]] || die "(f-rebrief) a step-up was recorded without one being ruled"
  unmoved "(f-rebrief)"; cmp -s "$card" "$scratch/$case_name/card.before" || die "(f-rebrief) the card changed"; no_flag "(f-rebrief)"
}
case_f_step_up() {
  fixture; ruling rebrief '{"brief":"BRIEF-one","step_up":true}'; rule
  [[ "$collected_rc" == 0 ]] || die "(f-step-up) a one-tier step-up was refused: $(tail -n 1 "$out.err")"
  result | jq -e --arg w "$astra" '.next == "fix" and .fixer_identity == $w' >/dev/null 2>&1 || die "(f-step-up) the fixer was not stepped up to GPT-6.3 Astra: $(result)"
  [[ "$(field .fixer_step_up.from)" == "$sol" && "$(field .fixer_step_up.to)" == "$astra" ]] || die "(f-step-up) fixer_step_up does not record Sol to Astra"
  unmoved "(f-step-up)"
  local rc=0
  export RULING_DST="$repo/state/uat/$stage/referee/2/ruling.json"; ruling rebrief '{"brief":"BRIEF-two","step_up":true}' 2
  referee class || rc=$?; [[ "$rc" == 0 ]] || die "(f-step-up) the second referee round was not dispatched (exit $rc)"
  wait_referee; rc=0; referee || rc=$?
  [[ "$rc" == 3 && "$(result | jq -r .status)" == refused ]] || die "(f-step-up) a second step-up on the stage was not refused (exit $rc)"
  [[ "$(field .fixer_step_up.to)" == "$astra" ]] || die "(f-step-up) the second step-up changed fixer_step_up"
  case_name="f-step-up-top"; fixture "$astra"; ruling rebrief '{"brief":"BRIEF-top","step_up":true}'; rule
  [[ "$collected_rc" == 3 && "$(field '.fixer_step_up // "null"')" == null ]] || die "(f-step-up) a step-up from the top rung was not refused"
}
case_g_park() {
  fixture; ruling park '{"park":{"decision":"DECISION-allow-a-prefix","recommended":"RECOMMENDED-yes"}}'; rule
  [[ "$collected_rc" == 3 ]] || die "(g-park) a park ruling exited $collected_rc, not 3"
  result | jq -e '.status == "ruled" and .kind == "park" and .next == "park"' >/dev/null 2>&1 || die "(g-park) printed result is wrong: $(result)"
  grep -qF DECISION-allow-a-prefix "$out" && grep -qF RECOMMENDED-yes "$out" || die "(g-park) the decision and the recommended answer were not printed"
  unmoved "(g-park)"; cmp -s "$card" "$scratch/$case_name/card.before" || die "(g-park) the card changed"; no_flag "(g-park)"
  last_loop | jq -e '.event == "referee_ruling" and .kind == "park" and .next == "park"' >/dev/null 2>&1 || die "(g-park) no ruling line in the attempt ledger"
}
case_g_none() {
  fixture; rule
  [[ "$collected_rc" == 1 && "$(result | jq -r .status)" == failed ]] || die "(g-none) a referee that wrote no ruling did not fail with exit 1 (exit $collected_rc)"
  [[ "$(field '.referee_pid // "null"')" == null ]] || die "(g-none) referee_pid was left set"
  last_loop | jq -e '.event == "referee_ruling" and .status == "failed"' >/dev/null 2>&1 || die "(g-none) no failed line in the attempt ledger"
  unmoved "(g-none)"
}
case_h_lint() {
  fixture
  grep -q '^- \*\*Amendment authority:\*\*' "$root/templates/stage-card.md" && grep -q '^- \*\*Referee:\*\*' "$root/templates/stage-card.md" \
    || die "(h) the card template has no Amendment authority or Referee line"
  local lint_card="$scratch/$case_name/lint.md" lint_out
  lint_with() { sed "s/^- \*\*Recovery attempts:\*\* 10$/- **Recovery attempts:** 10\\
$1/" "$card" >"$lint_card"; "$root/scripts/card-lint.sh" "$lint_card" 2>&1 || true; }
  lint_out="$(lint_with '- **Amendment authority:** sometimes')"
  grep -q 'Amendment authority' <<<"$lint_out" || die "(h) card-lint accepted Amendment authority: sometimes"
  for ok in park decide-and-flag; do
    lint_out="$(lint_with "- **Amendment authority:** $ok")"
    ! grep -q 'Amendment authority' <<<"$lint_out" || die "(h) card-lint reported Amendment authority: $ok"
  done
  lint_out="$(lint_with "- **Referee:** $astra")"
  grep -q 'Referee' <<<"$lint_out" || die "(h) card-lint did not report a Referee in the worker's family"
  lint_out="$(lint_with "- **Referee:** $fable")"
  ! grep -q 'Referee' <<<"$lint_out" || die "(h) card-lint reported a Referee in the other family"
}
case_k_readers() {
  fixture
  sleep 30 & local p=$!; printf '%s\n' "$p" >>"$REF_PIDS"
  "$root/scripts/register-agent.sh" "$repo" "$p" referee claude "$fable" "$card" "$repo/state/logs/$stage-referee.log" 300 "$work" >/dev/null 2>&1 \
    || die "(k) register-agent refused role referee"
  kill "$p" 2>/dev/null || true
  set_field ".referee_pid = $p | .referee_round = 2 | .fixer_step_up = {\"from\": \"$sol\", \"to\": \"$astra\", \"round\": 1}"
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" "$stage" >/dev/null 2>&1 || die "(k) requeue-stage.sh failed"
  [[ "$(field '.referee_pid // "null"')" == null ]] || die "(k) requeue-stage.sh left referee_pid set"
  [[ "$(field .fixer_step_up.to)" == "$astra" ]] || die "(k) requeue-stage.sh cleared fixer_step_up, so a stage could step up twice"
}
case_s_schemas() {
  fixture
  local py=python3
  "$py" -c 'import jsonschema, yaml' 2>/dev/null || py="$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"
  "$py" - "$root/schemas/state.yaml.json" "$root/schemas/referee-ruling.json" "$yaml" "$wip" "$verdict_sha" "$proofs" "$tighten_proofs" <<'PY' 2>"$scratch/$case_name/py.err" || die "(s) $(tail -n 1 "$scratch/$case_name/py.err")"
import copy, json, sys, yaml, jsonschema
state_schema, ruling_path, state_path, wip, vsha, proofs, tighten_proofs = sys.argv[1:]
def errors(schema, doc):
    return len(list(jsonschema.Draft202012Validator(schema).iter_errors(doc)))
schema = json.load(open(state_schema))
state = yaml.safe_load(open(state_path))
base = errors(schema, state)
good = copy.deepcopy(state)
good["amendment_authority"] = "park"
good["stages"][0].update(referee_pid=123, referee_identity="Claude Fable 5.2 <claude-fable-5-2@local>",
                         referee_started_at="2026-01-01T00:02:00Z", referee_round=1, referee_trigger="class",
                         fixer_step_up={"from": "GPT-6.2 Sol <gpt-6-2-sol@local>", "to": "GPT-6.2 Astra <gpt-6-2-astra@local>", "round": 1})
if errors(schema, good) != base:
    sys.exit("state schema rejects the referee properties, fixer_step_up or amendment_authority")
for key, value in (("referee_round", 0), ("referee_trigger", "whenever")):
    bad = copy.deepcopy(good); bad["stages"][0][key] = value
    if errors(schema, bad) <= base:
        sys.exit("state schema accepts " + key + " " + str(value))
bad = copy.deepcopy(good); bad["amendment_authority"] = "sometimes"
if errors(schema, bad) <= base:
    sys.exit("state schema accepts amendment_authority sometimes")
try:
    rs = json.load(open(ruling_path))
except OSError:
    sys.exit("schemas/referee-ruling.json is missing")
head = dict(stage_id="99-ruled", round=1, referee_identity="Claude Fable 5.2 <claude-fable-5-2@local>", candidate=wip,
            verdict_sha256=vsha, criteria=["1"], reason="r")
p = json.loads(proofs)
tp = json.loads(tighten_proofs)
amendment = dict(criterion="1", reads_now="a", reads_after="b")
valid = dict(reverify=dict(head, kind="reverify", evidence="e"), correct=dict(head, kind="correct", **p),
             tighten=dict(head, kind="tighten", **tp), rebrief=dict(head, kind="rebrief", brief="b", step_up=True),
             amend=dict(head, kind="amend", amendment=amendment, **p), park=dict(head, kind="park", park=dict(decision="d", recommended="r")))
for name, doc in valid.items():
    if errors(rs, doc):
        sys.exit("ruling schema rejects a valid " + name + " ruling")
invalid = (("an unknown property", dict(valid["reverify"], loop_allowance=9)), ("an unknown kind", dict(valid["reverify"], kind="waive")),
           ("correct without proofs", {k: v for k, v in valid["correct"].items() if k != "proofs"}),
           ("correct with an amendment", dict(valid["correct"], amendment=amendment)),
           ("tighten with a correction's proofs", dict(head, kind="tighten", **p)), ("correct with a tightening's proofs", dict(head, kind="correct", **tp)), ("a short candidate", dict(valid["park"], candidate="abc")),
           ("step_up on a park ruling", dict(valid["park"], step_up=True)), ("rebrief without a brief", {k: v for k, v in valid["rebrief"].items() if k != "brief"}))
for name, doc in invalid:
    if not errors(rs, doc):
        sys.exit("ruling schema accepts " + name)
PY
}

all_cases=(a-start a-codex a-pinned b-family b-gates c-reverify c-correct c-tighten d-tighten-drops d-ruling d-unflagged e-amend e-park-card e-park-run f-rebrief f-step-up g-park g-none h-lint k-readers s-schemas)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  rm -rf "$REF_CAPTURE"; mkdir -p "$REF_CAPTURE" "$scratch/$name"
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
  printf 'PASS: 202-referee: the referee dispatches, rules and applies only what its kind and authority allow (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 202-referee\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
