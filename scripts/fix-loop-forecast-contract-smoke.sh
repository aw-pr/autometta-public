#!/usr/bin/env bash
# Frozen contract for stage card 330. Before a fixer round starts inside an
# open fix loop, the tick compares the allowance left with the projected
# cost of that round and its verifier. The projection is the largest fixer
# spend recorded in this loop (cost-log rows at or after the loop's
# cost_offset) plus the largest verifier spend recorded for the stage anywhere
# in the cost log. With no fixer row in this loop there is no projection and
# the round starts under today's rule. A shortfall (allowance left strictly
# less than the projection) closes the loop with reason `forecast` and starts
# no fixer; every existing stop reason still wins, so no round starts that
# today's rule refuses.
#
# Every case builds a throwaway subscriber with the fix loop's own frozen
# fixture (pinned below), lets one real fire open the loop, then seeds the
# cost log and the loop's figures and runs one more real fire.
#
# Usage: fix-loop-forecast-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
fail() { printf 'FAIL: 330-fix-loop-headroom-forecast: %s\n' "$1" >&2; exit 1; }
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/330-fix-loop-headroom-forecast.md
load_fixture() {
  local setup="$outer/fixture.sh"
  git -C "$root" show c3c4a567c8212d64e772e2842f8937f81a412775:scripts/fix-loop-contract-smoke.sh |
    sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$setup"
  # shellcheck source=/dev/null
  source "$setup"
}

# open_seeded ALLOWANCE ROUND PRE LOOP [EXTRA]: PRE and LOOP are space-separated
# role:tokens[:stage] cost rows written before and after the loop's cost
# offset; the stage defaults to the case's own.
open_seeded() {
  local allowance="$1" round="$2" pre="$3" loop="$4" seed_extra="${5:-.}" row log offset
  export FIX_ROUND_BASE="$round"
  verdicts I1 I2; fixture
  fire
  [[ "$(loop_phase)" == open && ! -e "$case_dir/fixer-calls" ]] || die "setup: the opening fire did not leave an open loop with no fixer"
  log="$repo/state/cost-log.jsonl"
  : >"$log"
  IFS=' '
  for row in $pre; do cost_row "$row" >>"$log"; done
  offset="$(wc -c <"$log" | tr -d ' ')"
  for row in $loop; do cost_row "$row" >>"$log"; done
  IFS=$'\n\t'
  state_apply_json "$yaml" "(.stages[] | select(.id == \$id)) |= (.fixer_round = \$round
    | .fix_loop.allowance_tokens = \$allowance | .fix_loop.rounds_limit = 10 | .fix_loop.cost_offset = \$offset) | $seed_extra" \
    --arg id "$stage" --argjson round "$round" --argjson allowance "$allowance" --argjson offset "$offset"
}
cost_row() {
  local role="${1%%:*}" rest="${1#*:}" tokens row_stage="$stage"
  tokens="${rest%%:*}"
  [[ "$rest" != *:* ]] || row_stage="${rest#*:}"
  printf '{"stage_id":"%s","role":"%s","total_tokens":%s}\n' "$row_stage" "$role" "$tokens"
}
calls() { cat "$case_dir/fixer-calls" 2>/dev/null || echo 0; }
loop_field() { yq -o=json ".stages[] | select(.id == \"$stage\") | .fix_loop" "$yaml"; }
schemas_hold() {
  [[ -n "$validator" ]] || die "$1: no python with jsonschema and yaml to validate against the schemas"
  "$validator" - "$root/schemas/state.yaml.json" "$yaml" "$root/schemas/attempt-ledger.json" "$ledger" <<'PY' \
    || die "$1: state.yaml or the attempt ledger does not validate against its schema"
import json, sys, yaml, jsonschema
state = jsonschema.Draft202012Validator(json.load(open(sys.argv[1])))
ledger = jsonschema.Draft202012Validator(json.load(open(sys.argv[3])))
bad = list(state.iter_errors(yaml.safe_load(open(sys.argv[2]))))
for line in open(sys.argv[4]):
    if line.strip():
        bad += list(ledger.iter_errors(json.loads(line)))
sys.exit(1 if bad else 0)
PY
}
# A forecast whose projected_tokens is not an integer fails each schema.
schemas_reject_bad_forecast() {
  "$validator" - "$root/schemas/state.yaml.json" "$yaml" "$root/schemas/attempt-ledger.json" "$ledger" "$case_dir/accepted" <<'PY' \
    || die "$1: a forecast with a non-integer projected_tokens still validates against the $(cat "$case_dir/accepted" 2>/dev/null) schema"
import json, sys, yaml, jsonschema
def accepted(which):
    open(sys.argv[5], "w").write(which)
    sys.exit(1)
state = yaml.safe_load(open(sys.argv[2]))
row = next(s for s in state["stages"] if (s.get("fix_loop") or {}).get("forecast"))
row["fix_loop"]["forecast"]["projected_tokens"] = "many"
if not list(jsonschema.Draft202012Validator(json.load(open(sys.argv[1]))).iter_errors(state)):
    accepted("state")
events = [json.loads(l) for l in open(sys.argv[4]) if l.strip()]
event = [e for e in events if e.get("event") == "fix_loop_closed"][-1]
event["forecast"]["projected_tokens"] = "many"
if not list(jsonschema.Draft202012Validator(json.load(open(sys.argv[3]))).iter_errors(event)):
    accepted("ledger")
PY
}

# The round starts: one fixer call, the next round recorded, the loop open.
started() {
  local label="$1" round="$2"
  [[ "$(calls)" == 1 ]] || die "$label: $(calls) fixer starts, not 1"
  [[ "$(field .fixer_round)" == $((round + 1)) ]] || die "$label: fixer_round is $(field .fixer_round), not $((round + 1))"
  [[ "$(loop_phase)" == open && "$(count_event fix_loop_closed)" == 0 ]] || die "$label: the loop closed with reason $(closed_reason)"
}

# refused LABEL ROUND ALLOWANCE SPEND REMAINING PROJECTED FIXER VERIFIER
refused() {
  local label="$1" round="$2" allowance="$3" spend="$4" remaining="$5" projected="$6" fixer="$7" verifier="$8" want
  [[ "$(calls)" == 0 ]] || die "$label: a fixer started on a projected shortfall ($(calls) starts)"
  [[ "$(field .fixer_round)" == "$round" && "$(count_event fixer_round)" == 0 ]] || die "$label: fixer_round moved to $(field .fixer_round)"
  [[ "$(closed_reason)" == forecast ]] || die "$label: the loop closed with reason $(closed_reason), not forecast"
  [[ "$(count_event fix_loop_closed)" == 1 ]] || die "$label: $(count_event fix_loop_closed) close events, not 1"
  want="{\"remaining_tokens\":$remaining,\"projected_tokens\":$projected,\"fixer_tokens\":$fixer,\"verifier_tokens\":$verifier}"
  loop_events fix_loop_closed | jq -e --argjson w "$want" --argjson r "$round" --argjson s "$spend" \
    '.[0] | .reason == "forecast" and .rounds == $r and .spend_tokens == $s and .forecast == $w' >/dev/null \
    || die "$label: fix_loop_closed does not carry rounds $round, spend $spend and forecast $want: $(loop_events fix_loop_closed)"
  loop_field | jq -e --argjson w "$want" --argjson a "$allowance" \
    '.state == "closed" and .reason == "forecast" and .forecast == $w and .allowance_tokens == $a and .rounds_limit == 10' >/dev/null \
    || die "$label: state fix_loop is not closed on forecast with $want, allowance $allowance and rounds_limit 10: $(loop_field | jq -c .)"
  [[ "$(field .status)" == verifier_failed ]] || die "$label: the stage is $(field .status), not verifier_failed"
  [[ "$(failures)" == 1 && "$(escalations)" == 1 ]] || die "$label: consecutive_failures $(failures) and escalations $(escalations), not 1 and 1"
  [[ "$(jq -r .consecutive_failure_cap "$repo/state/budget.json")" == 5 ]] || die "$label: the failure cap changed"
  schemas_hold "$label"
}

case_stage_49() {
  open_seeded 9000000 2 "verifier:2254912" "fixer:2916556 fixer:2640028 verifier:3076278"; fire
  refused "(stage-49) third round" 2 9000000 8632862 367138 5992834 2916556 3076278
  schemas_reject_bad_forecast "(stage-49)"
}
case_stage_49_round_2() {
  open_seeded 9000000 1 "verifier:2254912" "fixer:2916556"; fire
  started "(stage-49-round-2) second round" 1
}
case_largest() {
  open_seeded 16000 2 "verifier:6000" "fixer:3000 verifier:2000 fixer:1000 verifier:2000"; fire
  refused "(largest)" 2 16000 8000 8000 9000 3000 6000
}
case_equal() {
  open_seeded 10000 1 "verifier:3000" "fixer:2000 verifier:3000"; fire
  started "(equal) remaining equal to the projection" 1
}
case_first_round() {
  open_seeded 9000 0 "fixer:50000 verifier:50000" ""; fire
  started "(first-round) no fixer in this loop" 0
}
case_used_up() {
  open_seeded 5000 1 "verifier:3000" "fixer:2000 verifier:3000"; fire
  [[ "$(calls)" == 0 && "$(closed_reason)" == allowance ]] || die "(used-up) the loop closed with reason $(closed_reason) after $(calls) fixer starts, not allowance after 0"
  loop_events fix_loop_closed | jq -e '.[0] | .spend_tokens == 5000 and (has("forecast") | not)' >/dev/null \
    || die "(used-up) an allowance stop carries a forecast or the wrong spend: $(loop_events fix_loop_closed)"
  loop_field | jq -e '.reason == "allowance" and (has("forecast") | not)' >/dev/null || die "(used-up) state fix_loop carries a forecast on an allowance stop"
}
case_rounds_win() {
  local p
  open_seeded 9000 10 "verifier:3000" "fixer:2000 verifier:3000"; fire
  [[ "$(closed_reason)" != forecast ]] || die "(rounds-win) a spent round ceiling closed as forecast"
  ev_is referee_dispatched 'length == 1 and .[0].trigger == "rounds-spent"' || die "(rounds-win) a spent round ceiling did not go to the referee: $(loop_events referee_dispatched)"
  p="$(field '.referee_pid // ""')"
  if [[ "$p" =~ ^[0-9]+$ ]]; then for _ in $(seq 1 100); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done; fi
  drive 6
  loop_field | jq -e 'has("forecast") | not' >/dev/null || die "(rounds-win) a spent round ceiling recorded a forecast"
  [[ "$(field .fixer_round)" == 10 && "$(count_event fixer_round)" == 0 ]] || die "(rounds-win) a fixer round ran past the ceiling"
  loop_events fix_loop_closed | jq -e 'length == 1 and .[0].reason == "rounds-spent" and (.[0] | has("forecast") | not)' >/dev/null \
    || die "(rounds-win) a close event is not rounds-spent or carries a forecast: $(loop_events fix_loop_closed)"
}
case_other_stage() {
  open_seeded 9000 1 "verifier:3000 verifier:90000:98-other" "fixer:2000 fixer:50000:98-other verifier:3000 verifier:70000:98-other"; fire
  refused "(other-stage) rows of another stage" 1 9000 5000 4000 5000 2000 3000
}
case_no_verifier() {
  open_seeded 3500 1 "" "fixer:2000"; fire
  refused "(no-verifier) no verifier row" 1 3500 2000 1500 2000 2000 0
}
case_referee_fix() {
  open_seeded 9000 1 "verifier:3000" "fixer:2000 verifier:3000" \
    '(.stages[] | select(.id == $id)) |= (.referee_round = 1 | .referee_trigger = "dispute" | .fix_loop.referee_next = "fix")'
  mkdir -p "$repo/state/uat/$stage/referee/1"
  printf 'Repair criterion 1.\n' >"$repo/state/uat/$stage/referee/1/brief.md"
  fire
  refused "(referee-fix) a referee's fix ruling" 1 9000 5000 4000 5000 2000 3000
}
case_docs() {
  grep -q '`forecast`' "$root/docs/tick-loop.md" || die "(docs) docs/tick-loop.md does not name the forecast stop reason"
  grep -q '`forecast`' "$root/skills/autometta-escalations/SKILL.md" || die "(docs) the escalations skill does not list the forecast stop reason"
}

all_cases=(stage-49 stage-49-round-2 largest equal first-round used-up rounds-win other-stage no-verifier referee-fix docs)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for name in "${selected[@]}"; do
  set +e
  ( set -e; load_fixture; case_name="$name"; "case_${name//-/_}" ) >"$outer/$name.out" 2>"$outer/$name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$outer/$name.err" | tail -n 1 || true)")
  fi
done
(( ${#reasons[@]} == 0 )) || fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 330-fix-loop-headroom-forecast: a fixer round starts only when the allowance left covers its projected round and verifier (%s cases)\n' "${#selected[@]}"
