#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/229-tick-loop-signals.md
load_fixture() {
  local setup
  setup="$(mktemp)"
  git -C "$root" show "c5364911c4adde283ae22c3ebe8599ea050aa95e:scripts/$1-contract-smoke.sh" |
    sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$setup"
  source "$setup"
  rm "$setup"
}
admission_case() (
  local kind="$1" expected ids='[]' meta='- **Recovery attempts:** 10' initial=I1
  load_fixture fix-loop
  case_name="admit-$kind"
  case "$kind" in
    unclassified) expected=unclassified; ids='["7","9"]'; initial='U1 U2' ;;
    mixed) expected=unclassified; ids='["5"]'; initial='I1 U2' ;;
    ceiling) expected=ceiling-zero; meta='- **Recovery attempts:** 1' ;;
    settings) expected=settings-invalid; meta='- **Loop allowance:** invalid' ;;
    opens) expected=open ;;
  esac
  verdicts "$initial" P
  fixture
  local report="$repo/state/verifiers/$stage.json"
  case "$kind" in
    unclassified) jq '.criteria[0].id=7 | .criteria[1].id=9' "$report" >"$report.tmp"; mv "$report.tmp" "$report" ;;
    mixed) jq '.criteria[0].id=3 | .criteria[1].id=5' "$report" >"$report.tmp"; mv "$report.tmp" "$report" ;;
  esac
  fire
  if [[ "$kind" == opens ]]; then
    [[ "$(loop_phase)" == open && "$(field .fix_loop_admission)" == null ]] || { echo "FAIL: 229: opens: no open loop, or a refusal was recorded" >&2; exit 1; }
    drive 20
    [[ "$(field .status)" == completed && "$(field .fix_loop_admission)" == null ]] || { echo "FAIL: 229: opens: the stage did not complete, or a refusal was recorded" >&2; exit 1; }
    exit
  fi
  local record id detail
  record="$(yq -o=json '.stages[0].fix_loop_admission' "$yaml")"
  jq -e --arg rule "$expected" --argjson ids "$ids" '
    .rule==$rule and .unclassified==$ids and (.detail|type=="string" and length<=240 and (contains("\n")|not))
    and (.decided_at|test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"))' <<<"$record" >/dev/null ||
    die "FAIL: 229: $kind: expected $expected and $ids, observed $record"
  [[ "$(failures)" == 1 && "$(escalations)" == 1 && "$(count_event fix_loop_opened)" == 0 ]] || { echo "FAIL: 229: $kind: want one failure, one escalation and no opened loop" >&2; exit 1; }
  detail="$(jq -r .detail <<<"$record")"
  id="$("$root/scripts/escalations.sh" list)"
  "$root/scripts/escalations.sh" show "$id" >"$case_dir/episode.before"
  grep -Fq "No fix loop opened: $expected. $detail" "$case_dir/episode.before"
  case "$kind" in
    unclassified) grep -Fq 'Unclassified criteria: 7, 9.' "$case_dir/episode.before" ;;
    mixed) grep -Fq 'Unclassified criteria: 5.' "$case_dir/episode.before" ;;
    settings) [[ "$detail" == *'invalid Loop allowance'* ]] || { echo "FAIL: 229: settings: the recorded detail does not name the invalid Loop allowance" >&2; exit 1; } ;;
  esac
  fire
  [[ "$(escalations)" == 1 && "$(failures)" == 1 && "$(yq -o=json '.stages[0].fix_loop_admission' "$yaml")" == "$record" ]] || { echo "FAIL: 229: $kind: a second fire changed the counts or the record" >&2; exit 1; }
  "$root/scripts/escalations.sh" show "$id" >"$case_dir/episode.after"
  cmp "$case_dir/episode.before" "$case_dir/episode.after"
)
stack_case() (
  local kind="$1"
  load_fixture stacked-start
  stacked_pair "$kind"; started; finish_worker 03-tail
  if [[ "$kind" == failed ]]; then
    verdict 02-head FAIL; fire; fire
    held_after_head_failed
    exit
  fi
  if [[ "$kind" == solo ]]; then
    state_apply_json "$state" '.stages |= map(select(.id != "03-tail"))'
  elif [[ "$kind" == budget ]]; then
    budget_gate_dispatch() { [[ "$2" != *'verifier dispatch for 03-tail'* ]]; }
  elif [[ "$kind" == hold ]]; then
    "$root/scripts/hold.sh" hold "$repo" >/dev/null
  fi
  verdict 02-head PASS; fire
  status_is 02-head completed || fail "FAIL: 229: $kind: head did not land"
  if [[ "$kind" == solo ]]; then
    [[ "$(verifier_starts 03-tail)" == 0 ]]; exit
  fi
  if [[ "$kind" == budget || "$kind" == hold ]]; then
    [[ "$(verifier_starts 03-tail)" == 0 && "$(st 03-tail .status)" == in_progress ]] || { echo "FAIL: 229: $kind: the tail's verifier started, or the tail left in_progress" >&2; exit 1; }
    if [[ "$kind" == hold ]]; then "$root/bin/autometta" release "$repo"; else budget_gate_dispatch() { return 0; }; fi
    fire
  fi
  [[ "$(verifier_starts 03-tail)" == 1 ]] || fail "FAIL: 229: $kind: no same-visit verifier"
  [[ "$(st 03-tail .dispatch_base_tip)" == "$(dev_tip)" ]] || { echo "FAIL: 229: $kind: the tail does not record dev's tip as its dispatch base" >&2; exit 1; }
  fire
  [[ "$(verifier_starts 03-tail)" == 1 ]]
)
for kind in unclassified mixed ceiling settings opens; do admission_case "$kind"; done
for kind in ready budget hold failed solo; do stack_case "$kind"; done
# AUTOMETTA-CONTRACT-END
echo 'PASS: 229 tick loop signals'
