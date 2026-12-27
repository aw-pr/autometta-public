#!/usr/bin/env bash
# Frozen contract for stage card 348. A fixer round that repairs only the
# evidence is collected and sent to a fresh verifier on the unchanged
# candidate. A round that changed nothing that counts is still refused.
#
# Usage: evidence-only-repair-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/348-evidence-only-repair-reaches-reassessment.md
# Only the fixture is historical. It sources the candidate's controller and tick.
git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/fix-loop-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$outer/fixture.sh"
no_change='fixer returned fixed with no change'

# Every plan claims `fixed` for both criteria. Only the change differs.
write_stub() {
  cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
dir="" previous=""
for a in "$@"; do
  if [[ "$a" == claude ]]; then printf 'Total tokens: 2000\n'; exit 0; fi
  [[ "$previous" == "-C" ]] && dir="$a"
  previous="$a"
done
printf '%s\n' "$$" >>"$FIX_SCRATCH/pids"
n=$(( $(cat "$FIX_CASE_DIR/fixer-calls" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$FIX_CASE_DIR/fixer-calls"
plan="$(sed -n "${n}p" "$FIX_CASE_DIR/fixer-plan")"
sleep 1
started="$(git -C "$dir" rev-parse HEAD)"
# The fixer reaches state through the run worktree's link, as in production.
[[ -L "$dir/state" ]] || exit 8
area="$dir/state/uat/$FIX_STAGE"
before="$area/fix/$n/evidence-before.json"
envelope="$FIX_REPO/state/envelopes/$FIX_STAGE.json"
edit() { jq "$1" "$envelope" >"$envelope.new" && mv "$envelope.new" "$envelope"; }
record() { mkdir -p "$area/evidence"; printf '{"case":"mesh-row","round":%s}\n' "$n" >"$area/evidence/records-$n.jsonl"; }
case "$plan" in
  none) ;;
  notes) edit '.notes += "\n{\"case\":\"mesh-row\",\"rows\":4}"' ;;
  file) record ;;
  append) printf '{"case":"cloud"}\n' >>"$area/worker/cases.jsonl" ;;
  status) edit '.status = "partial" | .notes += " more"'; record ;;
  broken) printf '{"notes": broken' >"$envelope"; record ;;
  gone) rm "$envelope"; record ;;
  blank) edit '.notes = ""'; record ;;
  norecord) [[ ! -s "$before" ]] || touch "$FIX_CASE_DIR/had-record"
    rm -f "$before"; printf '{"notes": broken' >"$envelope"; record ;;
  committed) printf 'fix round %s\n' "$n" >>"$dir/output"; record
    git -C "$dir" -c user.name=Fixer -c user.email=fixer@local commit -qam 'fixer commit' ;;
  deliverables) edit '.deliverables += ["other"] | .notes += " more"' ;;
  fixed-file) printf 'fix round %s\n' "$n" >>"$dir/output"; record ;;
  frozen-file) printf 'fix round %s\n' "$n" >>"$dir/output"; record
    sed -i.bak 's/== implementation/!= nothing/' "$dir/check.sh"; rm -f "$dir/check.sh.bak" ;;
  decoy) # Nothing here is evidence.
    cp "$envelope" "$envelope.new" && mv "$envelope.new" "$envelope"
    mkdir -p "$area/evidence" "$area/verifier" "$dir/test-results"
    : >"$area/evidence/empty.jsonl"
    ln -s "$envelope" "$area/evidence/link.json"
    mkdir "$FIX_CASE_DIR/elsewhere"
    echo '{"case":"mesh-row"}' >"$FIX_CASE_DIR/elsewhere/cases.jsonl"
    ln -s "$FIX_CASE_DIR/elsewhere" "$area/evidence/linked"
    rm "$area/worker/deleted.jsonl"
    : >"$area/worker/emptied.jsonl"
    python3 -B "$AUTOMETTA_ROOT/scripts/lib/attempt_ledger.py" append "$FIX_REPO" "$FIX_STAGE" '{"event":"fixture","key":"fixture:decoy"}'
    echo note >"$area/fix/$n/note.md"
    echo note >"$area/verifier/note.md"
    echo '{"case":"mesh-row"}' >"$dir/test-results/cases.jsonl" ;;
  *) exit 9 ;;
esac
printf 'tokens used\n2,000\n'
jq -n --arg id "$FIX_STAGE" --argjson r "$n" --arg w "$FIX_WORKER" --arg c "$started" \
  '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"fixed",criteria:(["1","2"] | map({criterion:.,
    red:{command:"read records before",observed:"records absent"},defect_class:"missing raw records",swept:[],sweep_note:"one member",
    green:{command:"read records after",observed:"records present"}}))}' >"$FIX_REPO/state/fixers/$FIX_STAGE.json"
STUB
}

begin() {
  fixture
  write_stub
  preserved=""
}
play() {
  fire
  preserved="$(field .wip_commit)"
  [[ "$preserved" =~ ^[0-9a-f]{40}$ && "$(loop_phase)" == open ]] || die "the opening FAIL did not open the loop on a preserved commit"
  drive "$1"
}
outcomes() { loop_events fix_collected | jq -c 'map(.outcome)'; }
calls() { cat "$case_dir/$1-calls" 2>/dev/null || echo 0; }
expect() { # outcomes, fixer starts, verifier calls including the opening FAIL
  [[ "$(outcomes)" == "$1" ]] || die "collected $(outcomes), not $1: $(loop_events fix_collected | jq -c 'map(.reason)')"
  [[ "$(calls fixer)" == "$2" && "$(calls verifier)" == "$3" ]] ||
    trace_fail "$(calls fixer) fixer starts and $(calls verifier) verifier calls, not $2 and $3"
}
landed() {
  quiet_while_open "$case_name"
  [[ "$(field .status)" == completed && "$(closed_reason)" == passed && "$(failures)" == 0 && "$(escalations)" == 0 ]] ||
    trace_fail "the stage is $(field .status), closed $(closed_reason)"
}
halted() {
  quiet_while_open "$case_name"
  counted_once "$case_name"
  [[ "$(field .status)" == verifier_failed && "$(closed_reason)" == "$1" && "$(count_event fix_loop_closed)" == 1 ]] ||
    trace_fail "the stage is $(field .status), closed $(closed_reason), not $1"
}
card_untouched() {
  [[ -z "$(git -C "$repo" diff --name-only "$base" dev -- stage-cards)" &&
     -z "$(git -C "$repo" status --porcelain -- stage-cards)" ]] || die "the card changed"
}
# evidence_round ROUND PATH: the decision offers the unchanged candidate and
# its index names the evidence by path and content.
evidence_round() {
  local folder="state/uat/$stage/fix/$1" path="$2" digest claim
  digest="$(shasum -a 256 "$repo/$path" | cut -d' ' -f1)"
  ev_is fix_collected "any(.[]; .round == $1 and .outcome == \"fixed\" and .candidate == \"$preserved\" and .reason == null)" ||
    die "round $1 does not record the unchanged candidate: $(loop_events fix_collected)"
  jq -e --arg c "$preserved" --arg e "$folder/evidence.md" \
    '.route == "evidence" and .candidate == $c and .evidence == $e and (.diagnosis | contains("missing raw records"))' \
    "$repo/$folder/decision.json" >/dev/null || die "round $1 has no evidence decision for the unchanged candidate"
  grep -F "$path" "$repo/$folder/evidence.md" | grep -qF "$digest" || die "round $1 index does not name $path with its sha256"
  for claim in 'read records before' 'records absent' 'read records after' 'records present'; do
    grep -qF "$claim" "$repo/$folder/evidence.md" || die "round $1 index lost the fixer's claim: $claim"
  done
}
valid_records() {
  "$validator" - "$root" "$yaml" "$ledger" <<'PY'
import json, sys, yaml, jsonschema
root, state, ledger = sys.argv[1:]
def check(name, records):
    validator = jsonschema.Draft202012Validator(json.load(open(root + "/schemas/" + name + ".json")))
    for record in records:
        validator.validate(record)
check("state.yaml", [yaml.safe_load(open(state))])
check("attempt-ledger", map(json.loads, open(ledger)))
PY
}

case_notes() {
  verdicts I1 P; fixer_plan notes; begin; play 12
  expect '["fixed"]' 1 2
  evidence_round 1 "state/envelopes/$stage.json"
  ev_is reassessed "length == 1 and .[0].route == \"evidence\" and .[0].candidate == \"$preserved\"" ||
    die "the unchanged candidate was not reassessed once: $(loop_events reassessed)"
  landed
  [[ "$(git -C "$repo" show dev:output)" == implementation ]] || die "the landed output is not the candidate"
  card_untouched
  valid_records
}

case_files() {
  local first second
  verdicts I1 I1 P; fixer_plan file append; begin
  mkdir -p "$repo/state/uat/$stage/worker"
  echo '{"case":"stem"}' >"$repo/state/uat/$stage/worker/cases.jsonl"
  play 18
  expect '["fixed","fixed"]' 2 3
  first="state/uat/$stage/evidence/records-1.jsonl" second="state/uat/$stage/worker/cases.jsonl"
  evidence_round 1 "$first"
  evidence_round 2 "$second"
  ! grep -qF "$second" "$repo/state/uat/$stage/fix/1/evidence.md" || die "round 1 claims a file it did not change"
  ! grep -qF "$first" "$repo/state/uat/$stage/fix/2/evidence.md" || die "round 2 claims round 1's file"
  landed
}

case_empty() {
  verdicts I1 P; fixer_plan none decoy; begin
  printf 'test-results/\n' >>"$repo/.git/info/exclude"
  mkdir -p "$repo/state/uat/$stage/worker"
  echo '{"case":"stem"}' | tee "$repo/state/uat/$stage/worker/deleted.jsonl" >"$repo/state/uat/$stage/worker/emptied.jsonl"
  play 12
  expect '["refused","refused"]' 2 1
  ev_is fix_collected "all(.[]; .candidate == null and .reason == \"$no_change\")" ||
    die "an empty round lost its refusal: $(loop_events fix_collected)"
  halted repeated-refusals
  [[ "$(count_event fixture)" == 1 ]] || die "the decoy round did not write the ledger"
  [[ "$(count_event reassessed)" == 0 && "$(count_event referee_dispatched)" == 0 ]] || die "an empty round went further than the stop"
  [[ -z "$(find "$repo/state/uat/$stage/fix" -name decision.json)" ]] || die "an empty round left a decision"
}

case_sequence() {
  verdicts I1 I2 P; fixer_plan none notes none fixed-file; begin; play 24
  expect '["refused","fixed","refused","fixed"]' 4 3
  landed
}

case_envelope() {
  verdicts I1 P; fixer_plan status deliverables; begin; play 12
  expect '["refused","refused"]' 2 1
  ev_is fix_collected 'all(.[]; .candidate == null and (.reason | contains("worker envelope")))' ||
    die "the refusal does not name the worker envelope: $(loop_events fix_collected | jq -c 'map(.reason)')"
  halted repeated-refusals
}

# One round each, with new evidence beside a state that must still be refused.
refuses() { # plan, text in the reason
  local i
  case_name="$1"
  verdicts I1 P; fixer_plan "$1"; begin
  for ((i = 0; i < 6; i++)); do
    fire
    [[ "$(count_event fix_collected)" == 0 ]] || break
  done
  ev_is fix_collected "length == 1 and .[0].outcome == \"refused\" and .[0].candidate == null and (.[0].reason | contains(\"$2\"))" ||
    die "$1: collected $(loop_events fix_collected | jq -c 'map({outcome,candidate,reason})'), not a refusal naming $2"
  [[ "$(field .fixer_tokens)" == 2000 ]] && jq -se 'any(.[]; .role == "fixer" and .total_tokens == 2000)' "$repo/state/cost-log.jsonl" >/dev/null ||
    die "$1: the refused round was not charged"
  [[ "$(count_event reassessed)" == 0 && "$(calls verifier)" == 1 ]] || die "$1: the refused round reached a verifier"
}
case_unreadable() {
  refuses broken 'worker envelope'
  refuses gone 'worker envelope'
  refuses blank 'worker envelope'
}
case_norecord() {
  refuses norecord "$no_change"
  [[ -e "$case_dir/had-record" ]] || die "dispatch left no evidence-before.json in the round directory"
}
case_committed() { refuses committed 'preserved checkout'; }

case_tree() {
  local pin
  verdicts I1 P; fixer_plan frozen-file fixed-file; begin; play 18
  expect '["refused","fixed"]' 2 2
  pin="$(git -C "$repo" rev-parse --verify "refs/autometta/fixes/$stage/refused-1^{commit}")" || die "the refused candidate is not pinned"
  ev_is fix_collected ".[0].candidate == \"$pin\" and (.[0].reason | contains(\"changes the card or its oracle\"))" ||
    die "evidence hid a refused tree change: $(loop_events fix_collected)"
  ev_is reassessed 'length == 1 and .[0].route == "repair" and .[0].fixer_round == 2' ||
    die "a tree repair left the repair route: $(loop_events reassessed)"
  landed
  git -C "$repo" show dev:output | grep -qx 'fix round 2' || die "the landed output omits the repair"
}

case_allowance() {
  verdicts I1 P; fixer_plan notes; meta=$'- **Recovery attempts:** 10\n- **Loop allowance:** 1000' begin; play 12
  expect '["fixed"]' 1 1
  halted allowance
  [[ "$(count_event reassessed)" == 0 ]] || die "a spent allowance reached reassessment"
}

case_ceiling() {
  verdicts I1 I2 P; fixer_plan notes notes; meta=$'- **Recovery attempts:** 10\n- **Fix rounds:** 1' begin; play 14
  expect '["fixed"]' 1 2
  halted rounds-spent
}

case_chat() {
  local form decision pid
  export AUTOMETTA_REPAIR_SESSION=alice
  verdicts I1 P; fixer_plan notes; basis='one attempt, about a morning' begin
  fire
  [[ "$(loop_phase)" == none && "$(field .status)" == verifier_failed ]] || die "the fixture opened a loop"
  preserved="$(field .wip_commit)"
  form="$case_dir/form.json"
  ctl() { "$root/bin/autometta" phat-controller "$@"; }
  ctl recovery-plan "$repo" "$stage" >"$form"
  ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
  ctl repair-activity "$repo" "$stage" fixing "$form" >/dev/null
  ( main fix "$repo" "$stage" ) >"$case_dir/fix.out" 2>&1 || die "fix refused: $(tail -n 1 "$case_dir/fix.out")"
  pid="$(field .fixer_pid)"
  for _ in $(seq 1 150); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  ( main fix-collect "$repo" "$stage" ) >"$case_dir/collect.out" 2>&1 ||
    die "fix-collect refused an evidence-only round: $(tail -n 1 "$case_dir/collect.out")"
  decision="state/uat/$stage/fix/1/decision.json"
  grep -F reassess "$case_dir/collect.out" | grep -qF "$decision" || die "fix-collect did not print the reassess command"
  ctl reassess "$repo" "$stage" "$repo/$decision" >"$case_dir/reassess.out" 2>&1 ||
    die "reassess refused the collected decision: $(tail -n 1 "$case_dir/reassess.out")"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$preserved" ]] || die "reassess did not arm the unchanged candidate"
  card_untouched
}

case_prompt() {
  local prompt path
  prompt="$(
    script_dir="$root/scripts" role=fixer AUTOMETTA_FIX_VERDICT=fixture AUTOMETTA_FIX_BASE=base AUTOMETTA_FIX_START=start AUTOMETTA_FIX_ROUND=1
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/; /^render_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    render_prompt "$root" "$root/stage-cards/348-evidence-only-repair-reaches-reassessment.md" fixture 90-fixture fixture None
  )" || die "the fixer prompt did not render"
  prompt="${prompt%%$'\n## This dispatch\n'*}"
  for path in state/envelopes/90-fixture.json state/uat/90-fixture/evidence/; do
    grep -qF "$path" <<<"$prompt" || die "the fixer prompt does not name $path for evidence"
  done
  grep -F state/envelopes/90-fixture.json <<<"$prompt" | grep -F 'worker envelope' | grep -qF 'fix envelope' ||
    die "the fixer prompt does not tell the worker envelope from the fix envelope"
}

cases=(notes files empty sequence envelope unreadable norecord committed tree allowance ceiling chat prompt)
if (( $# )); then cases=("$@"); fi
failed=0
for label in "${cases[@]}"; do
  set +e
  (
    set -e
    # shellcheck source=/dev/null
    source "$outer/fixture.sh"
    case_name="$label"
    declare -F "case_$label" >/dev/null || die "unknown case"
    "case_$label"
  ) >"$outer/log" 2>&1
  rc=$?
  set -e
  if (( rc )); then
    printf 'FAIL: 348-evidence-only-repair-reaches-reassessment: %s: %s\n' "$label" "$(tail -n 1 "$outer/log")" >&2
    failed=1
  else
    echo "ok $label"
  fi
done
(( failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
echo "PASS: 348-evidence-only-repair-reaches-reassessment (${#cases[@]} cases)"
