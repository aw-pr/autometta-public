#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 291-panel-failure-criteria: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/291-panel-failure-criteria.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
repo="$scratch/repo"
stage=01-votes
panel="$repo/state/verifiers/$stage.panel"
report="$repo/state/verifiers/$stage.json"
yaml="$repo/state/state.yaml"
card="$repo/stage-cards/$stage.md"
mkdir -p "$HOME" "$panel" "$repo/state/logs" "$repo/stage-cards" "$AUTOMETTA_HOME"
printf '%s\n' '- **Fix rounds:** 2' '- **Spend basis:** 100000 tokens' >"$card"
echo '{"clock_tick_cap":100,"clock_ticks_used":0}' >"$repo/state/budget.json"
source "$root/scripts/tick.sh"
# Load the real panel functions without starting the command-line dispatcher.
sed '/^script_dir=/d; /^trap .*reserve_refusal_status/,$d' "$root/scripts/spawn-verifier-panel.sh" >"$scratch/functions"
agent-whoami() { printf 'Fixture <%s@local>\n' "$2"; }
source "$scratch/functions"
PANEL_LESSONS="" PANEL_CLAUDE_AUTH_PAIRS="" PANEL_CODEX_AUTH_PAIRS=""
PANEL_SDK_SCRIPT=fixture PANEL_ARTEFACT_GLOB=fixture PANEL_CODEX_HOME_OVERRIDE="" PANEL_CODEX_SANDBOX=read-only
render_panel_prompt() { echo fixture; }
op-fetch() {
  local seat=codex
  case "$*" in
    *opus.json*) seat=opus ;;
    *sonnet.json*) seat=sonnet ;;
  esac
  [[ -f "$scratch/$seat" ]] || return 1
  cp "$scratch/$seat" "$panel/$seat.json"
}
fix_loop_referee_handoff() { echo declined; }
vote() {
  if [[ "$2" == absent ]]; then rm -f "$scratch/$1"; return; fi
  jq -n --arg overall "$2" --argjson criteria "$3" '{overall:$overall,criteria:$criteria}' >"$scratch/$1"
}
synth() {
  run_panel "$card" "$repo" "$repo" "$stage" "$panel" "$report" "" 15 1 2>"$scratch/log"
  jq -e --arg result "$1" --argjson count "$2" --arg reason "$3" '
    .overall == $result and .quorum == {required:2,achieved:$count} and
    (.additional_findings | startswith("[Panel synthesis — " + $reason + "]"))' "$report" >/dev/null || fail "vote changed: $3"
}
pass='[{"id":1,"name":"output","verdict":"PASS","evidence":"ok"}]'
one='{"id":1,"name":"output","verdict":"FAIL","failure_class":"implementation","evidence":"wrong bytes","defect_class":"encoding","breaks":"output"}'
two='{"id":2,"name":"exit","verdict":"FAIL","failure_class":"implementation","evidence":"status 3"}'
vote opus PASS "$pass"
vote sonnet PASS "$pass"
vote codex FAIL "[$two]"
synth PASS 3 'majority PASS'
jq -e --argjson expected "$pass" '.criteria == $expected' "$report" >/dev/null || fail 'PASS criteria changed'
vote sonnet absent
vote codex absent
synth FAIL 1 'no quorum'
jq -e '[.criteria[] | select(.verdict=="FAIL")] == []' "$report" >/dev/null || fail 'invented failed criterion'
vote sonnet FAIL "[$one]"
vote codex FAIL "[$two]"
synth FAIL 3 'majority FAIL'
echo '{"current_stage":"01-votes","stages":[{"id":"01-votes","status":"in_progress","verifier_attempts":1}]}' >"$yaml"
rc=0
fix_loop_on_fail "$repo" "$yaml" "$stage" "$report" "" 2>"$scratch/intake" || rc=$?
row="$(fix_loop_row "$yaml" "$stage")"
[[ "$rc" == 0 ]] || fail "PASS-first majority FAIL declined: $(jq -r '.fix_loop_admission.rule // "fixture error"' <<<"$row")"
jq -e '.fix_loop.state=="open" and .fix_loop.failure_streaks=={"1":1,"2":1}' <<<"$row" >/dev/null || fail 'missing failure streaks'
jq -e --argjson expected "[$one,$two]" '[.criteria[]|select(.verdict=="FAIL")] | sort_by(.id)==$expected' "$report" >/dev/null || fail 'lost failure detail'
vote codex absent
synth FAIL 2 tie
jq -e --argjson item "$one" '[.criteria[]|select(.verdict=="FAIL")]==[$item]' "$report" >/dev/null || fail 'tie lost failure'
other='{"id":1,"name":"output","verdict":"FAIL","failure_class":"environment","evidence":"missing locale"}'
vote codex FAIL "[$other]"
synth FAIL 3 'majority FAIL'
jq -e --argjson expected "[$other,$one]" '[.criteria[]|select(.verdict=="FAIL")] | sort_by(.failure_class)==$expected' "$report" >/dev/null || fail 'same ID hid a different failure class'
# AUTOMETTA-CONTRACT-END
echo 'PASS: 291-panel-failure-criteria'
