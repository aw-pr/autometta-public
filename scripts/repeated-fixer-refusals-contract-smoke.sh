#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/347-repeated-fixer-refusals.md
# Only the fixture is historical. It sources the candidate's controller and tick.
git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/fix-loop-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$outer/fixture.sh"

until_collected() {
  local i
  for ((i=0; i<15; i++)); do
    fire
    if [[ "$(count_event fix_collected)" == "$1" ]]; then return; fi
    [[ "$(loop_phase)" != closed ]] || break
  done
  trace_fail "did not collect round $1: $(loop_events fix_collected)"
}

check_pair() {
  local r sha
  ev_is fix_collected 'length == 2 and map(.round) == [1,2] and
    all(.[]; .outcome == "refused" and (.reason | type == "string" and length > 0))' ||
    die "expected two refusals with reasons: $(loop_events fix_collected)"
  for r in 1 2; do
    sha="$(git -C "$repo" rev-parse --verify "refs/autometta/fixes/$stage/refused-$r^{commit}")"
    ev_is fix_collected ".[ $r - 1 ].candidate == \"$sha\"" &&
      [[ "$(git -C "$repo" show "$sha:output" | tail -1)" == "fix round $r" ]] ||
      die "round $r lost its own candidate"
  done
  [[ "$(field .fix_loop.state)" == closed && "$(closed_reason)" == repeated-refusals ]] ||
    die "two refused rounds retained but loop is $(field .fix_loop.state), reason $(closed_reason)"
  fire; fire
  quiet_while_open pair
  counted_once pair
  [[ "$(field .status)" == verifier_failed && "$(field .fix_loop.reason)" == repeated-refusals &&
     "$(field .fixer_round)" == 2 && "$(cat "$case_dir/fixer-calls")" == 2 &&
     "$(cat "$case_dir/verifier-calls")" == 1 && "$(count_event fix_loop_closed)" == 1 ]] ||
    trace_fail "expected a single failed close and no further start"
  "$validator" - "$root" "$yaml" "$ledger" <<'PY'
import json, sys, yaml, jsonschema
root, state, ledger = sys.argv[1:]
def check(name, records):
    schema = json.load(open(root + "/schemas/" + name + ".json"))
    validator = jsonschema.Draft202012Validator(schema)
    for record in records:
        validator.validate(record)
check("state.yaml", [yaml.safe_load(open(state))])
check("attempt-ledger", map(json.loads, open(ledger)))
PY
}

run_case() {
  # shellcheck source=/dev/null
  source "$outer/fixture.sh"
  case_name="$1"
  case "$case_name" in
    pair)
      verdicts I1 P; fixer_plan frozen frozen; fixture
      until_collected 2
      check_pair ;;
    reset)
      verdicts I1 I2 P; fixer_plan frozen fixed frozen fixed; fixture
      drive 24
      quiet_while_open reset
      ev_is fix_collected 'map(.outcome) == ["refused","fixed","refused","fixed"]' &&
        [[ "$(field .status)" == completed && "$(closed_reason)" == passed ]] ||
        die "intervening repair did not reset: $(loop_events fix_collected)" ;;
    reopen)
      verdicts I1 P; fixer_plan frozen frozen fixed; fixture
      until_collected 1
      [[ "$(field .fix_loop.state)" == open ]] || die "first refusal closed the loop"
      # Replace the loop as at fresh admission, keeping stage history and round numbering.
      settings="$(fix_loop_row "$yaml" "$stage" | jq -c '.fix_loop | {rounds_limit,allowance_tokens}')"
      fix_loop_open "$repo" "$yaml" "$stage" "$settings" '{"1":1}'
      drive 18
      quiet_while_open reopen
      [[ "$(count_event fix_loop_opened)" == 2 && "$(field .status)" == completed ]] &&
        ev_is fix_collected 'map(.outcome) == ["refused","refused","fixed"]' ||
        die "new loop inherited a refusal: $(loop_events fix_collected)" ;;
    allowance)
      verdicts I1 P; fixer_plan frozen frozen; fixture
      until_collected 1
      fire
      [[ "$(cat "$case_dir/fixer-calls")" == 2 ]] || die "retry did not start"
      state_apply_json "$yaml" '.stages[0].fix_loop.allowance_tokens = 1'
      until_collected 2
      ev_is fix_collected 'map(.outcome) == ["refused","refused"]' &&
        [[ "$(closed_reason)" == allowance ]] || die "allowance lost precedence: $(closed_reason)" ;;
    *) die "unknown case $case_name" ;;
  esac
}

cases=(reset reopen allowance pair)
if (( $# )); then cases=("$@"); fi
for label in "${cases[@]}"; do
  set +e
  ( set -e; run_case "$label" ) >"$outer/log" 2>&1
  rc=$?
  set -e
  if (( rc )); then
    printf 'FAIL: 347-repeated-fixer-refusals: %s: %s\n' "$label" "$(tail -1 "$outer/log")" >&2
    exit 1
  fi
  echo "ok $label"
done
# AUTOMETTA-CONTRACT-END
