#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/228-fix-round-ceiling.md
settings_cases() (
  python3 -IB - "$root" <<'PY'
from pathlib import Path
import json, subprocess, sys, tempfile
script=Path(sys.argv[1])/"scripts/lib/reassessment.py"
cases=[(10,1,None,9),(5,4,None,1),(5,5,None,0),(5,7,None,0),
       (None,None,None,9),(10,1,3,3),(5,4,8,1),(10,1,0,0),
       (10,1,101,None),(10,1,-1,None),(10,1,"two",None)]
with tempfile.TemporaryDirectory() as temp:
    path=Path(temp)/"card.md"
    for cap, attempt, rounds, expected in cases:
        fields=[("Recovery attempts",cap),("Recovery attempt",attempt),("Fix rounds",rounds),("Spend basis","1M")]
        path.write_text("".join(f"- **{k}:** {v}\n" for k,v in fields if v is not None))
        r=subprocess.run([sys.executable,script,"fix-loop-settings",path],capture_output=True,text=True)
        ok=(r.returncode!=0 and "invalid Fix rounds" in r.stderr) if expected is None else (
            r.returncode==0 and json.loads(r.stdout)["rounds_limit"]==expected)
        if not ok: sys.exit(f"FAIL: 228: cap={cap} attempt={attempt} rounds={rounds}: expected {expected}, got {r.stdout}{r.stderr}")
PY
)
# These existing frozen fixtures supply the actual tick and offline role stand-ins.
load_fixture() {
  local setup
  setup="$(mktemp)"
  git -C "$root" show "c5364911c4adde283ae22c3ebe8599ea050aa95e:scripts/$1-contract-smoke.sh" |
    sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$setup"
  source "$setup"
  rm "$setup"
}
zero_and_one() (
  load_fixture fix-loop
  case_name=no-rounds; verdicts I1; meta='- **Recovery attempts:** 1' fixture
  fire; fire
  todays_path zero-no-loop
  [[ "$(field '.referee_pid // "none"')" == none && "$(count_event referee_started)" == 0 ]] || { echo "FAIL: 228: a referee started when no fix round was allowed" >&2; exit 1; }
  case_name=one-round; verdicts I1 P; meta='- **Recovery attempts:** 2' fixture
  fire
  ev_is fix_loop_opened 'length == 1 and .[0].rounds_limit == 1'
)
requeue_and_rounds() (
  load_fixture fix-loop
  case_name=requeue; verdicts I1 I2 I1 I2 I1 I2
  extra='{"fixer_round":3,"fix_loop":{"state":"closed"},"fixer_pid":99999999}' fixture
  "$root/scripts/requeue-stage.sh" --keep-budget --discard "$repo" "$stage" >/dev/null
  [[ "$(field .fixer_round)" == 3 && "$(yq -o=json ' .stages[0]' "$yaml" | jq '[.fixer_pid,.fix_loop,.reassessment] | all(. == null)')" == true ]] || { echo "FAIL: 228: a requeue lost the fixer round or kept live fixer fields" >&2; exit 1; }
  case_name=next-attempt; export FIX_ROUND_BASE=3
  verdicts I1 I2 I1 I2 I1 I2; extra='{"fixer_round":3}' fixture
  sed -i.bak 's/Recovery attempt:\*\* 1$/Recovery attempt:** 2/' "$card"
  rm "$card.bak"
  git -C "$repo" commit -qam 'record attempt two'
  base="$(git -C "$repo" rev-parse HEAD)"
  git -C "$work" merge -q --ff-only "$base"
  state_apply_json "$yaml" '.stages[0].dispatch_base_tip = $base' --arg base "$base"
  drive 50
  ev_is fix_loop_opened 'length == 1 and .[0].rounds_limit == 8'
  stopped cumulative rounds-spent 5
  ev_is fix_collected 'map(.round) == [4,5,6,7,8] and all(.[]; .outcome == "fixed")'
)
round_checks() (
  load_fixture fix-collect
  case_name=exhausted; fixture 10 10
  local denied=0
  ctl fix "$repo" "$stage" >"$out" 2>&1 || denied=$?
  [[ "$denied" != 0 ]] && grep -Fq 'fixer round limit reached' "$out" || return 1
  local n
  for n in 8 9; do
    case_name="round-$n"; fixture 2 10
    set_field ".fixer_round = $((n-1))"
    local plan_rc=0
    python3 "$root/scripts/lib/reassessment.py" fixable "$repo" "$stage" "$card" "$repo/state/envelopes/$stage.json" 3 >"$out" 2>&1 || plan_rc=$?
    if [[ "$n" == 8 ]]; then
      [[ "$plan_rc" == 0 ]] && jq -e '.round==8' "$out" >/dev/null
    else
      [[ "$plan_rc" != 0 ]] && grep -Fq 'fixer round limit reached' "$out"
    fi || return 1
    round_dir="$repo/state/uat/$stage/fix/$n"
    fixer_ran fixed "$n"; set_field ".fixer_round = $n"; echo right >>"$work/output"
    cp "$card" "$scratch/$case_name/card.before"
    local rc=0; collect || rc=$?
    if [[ "$n" == 8 ]]; then
      [[ "$rc" == 0 ]]
      ctl reassess "$repo" "$stage" "$round_dir/decision.json" >/dev/null
    else
      [[ "$rc" != 0 ]] && grep -Eq 'invalid fixer round|fixer round limit reached' "$out"
    fi || return 1
  done
)
archive_cases() (
  export AUTOMETTA_REPAIR_SESSION=ceiling-archive
  local dir="$root/scripts"
  local setup
  setup="$(mktemp)"
  git -C "$root" show c5364911c4adde283ae22c3ebe8599ea050aa95e:scripts/reassessment-smoke.sh |
    sed -e '/^dir=/d' -e '/^fixture$/,$d' >"$setup"
  source "$setup"
  rm "$setup"
  fixture
  local hist="$repo/state/uat/$stage/reassessments/$(printf '%064d' 1)"
  mkdir -p "$hist"
  plan
  cp "$decision" "$hist/decision.json"
  cp "$report" "$hist/verifier.json"
  local hash
  hash="$(shasum -a 256 "$report" | awk '{print $1}')"
  jq '.headline="live preferred"' "$report" >"$tmp/live"; cp "$tmp/live" "$report"
  plan; jq -e --arg h "$hash" '.episode.report_sha256 != null and .episode.report_sha256 != $h' "$decision" >/dev/null
  rm "$report"; plan
  jq -e --arg h "$hash" '.episode.report_sha256 == $h' "$decision" >/dev/null
  ctl repair-activity "$repo" "$stage" claim "$decision" fixture >/dev/null
  ctl repair-activity "$repo" "$stage" fixing "$decision" >/dev/null
  cp "$hist/verifier.json" "$tmp/original"
  cp "$tmp/live" "$hist/verifier.json"
  refuse arm
  cp "$tmp/original" "$hist/verifier.json"; arm
  [[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]] || { echo "FAIL: 228: arming from the archived report did not put the stage in progress" >&2; exit 1; }
  fixture; rm "$report"; plan
  jq -e '.episode.report_sha256 == null' "$decision" >/dev/null
  refuse arm
)
ran=false
for testcase in settings_cases zero_and_one requeue_and_rounds round_checks archive_cases; do
  [[ $# == 0 || "$1" == "$testcase" ]] || continue
  (set -e; "$testcase")
  ran=true
done
[[ "$ran" == true ]] || { echo "FAIL: 228: no test case ran" >&2; exit 1; }
# AUTOMETTA-CONTRACT-END
echo 'PASS: 228 fix round ceiling'
