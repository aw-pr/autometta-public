#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 291-panel-failure-criteria: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/291-panel-failure-criteria.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
repo="$scratch/repo"
stage=01-votes
panel="$repo/state/verifiers/$stage.panel"
report="$repo/state/verifiers/$stage.json"
yaml="$repo/state/state.yaml"
card="$repo/stage-cards/$stage.md"
mkdir -p "$HOME" "$panel" "$repo/state/logs" "$repo/stage-cards" "$AUTOMETTA_HOME"
printf '%s\n' '## Metadata' '- **Operator criteria:** 5' '- **Fix rounds:** 2' '- **Spend basis:** 100000 tokens' >"$card"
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
# Exercise the real class hand-off up to the point of dispatch.
pc_referee_locked() {
  [[ "$1" == "$repo" && "$2" == "$stage" && "$4" == "$report" ]] || return 1
  printf '%s\n' "$3" >>"$scratch/triggers"
  echo '{"status":"running"}'
}
admit() {
  local rc=0 row
  : >"$scratch/triggers"
  echo '{"current_stage":"01-votes","stages":[{"id":"01-votes","status":"in_progress","verifier_attempts":1}]}' >"$yaml"
  fix_loop_on_fail "$repo" "$yaml" "$stage" "$report" "" 2>"$scratch/intake" || rc=$?
  row="$(fix_loop_row "$yaml" "$stage")"
  [[ "$(cat "$scratch/triggers")" == "$1" ]] || fail "$order unexpected referee trigger, expected [$1]"
  if [[ "$2" == decline ]]; then
    [[ "$rc" == 1 ]] && jq -e '.fix_loop_admission.rule=="malformed-verdict" and .fix_loop==null' <<<"$row" >/dev/null ||
      fail "$order empty synthesis admitted"
    return
  fi
  [[ "$rc" == 0 ]] || fail "$order declined: $(jq -r '.fix_loop_admission.rule // "fixture error"' <<<"$row")"
  jq -e --argjson streaks "$2" '.fix_loop.state=="open" and .fix_loop.failure_streaks==$streaks' <<<"$row" >/dev/null ||
    fail "$order wrong failure streaks"
}
vote() {
  if [[ "$2" == X ]]; then rm -f "$scratch/$1"; return; fi
  local overall=PASS
  [[ "$2" != F ]] || overall=FAIL
  jq -n --arg overall "$overall" --arg seat "$1" --argjson criteria "$3" \
    '{overall:$overall,criteria:$criteria,additional_findings:$seat}' >"$scratch/$1"
}
synth() {
  local order="$1" first="$2" result="$3" count="$4" reason="$5" expected="$6"
  vote opus "${order:0:1}" "$7"
  vote sonnet "${order:1:1}" "$8"
  vote codex "${order:2:1}" "$9"
  rm -f "$report"
  run_panel "$card" "$repo" "$repo" "$stage" "$panel" "$report" "" 15 1 2>"$scratch/log"
  jq -e --arg result "$result" --argjson count "$count" --arg reason "$reason" --arg first "$first" '
    .overall == $result and .quorum == {required:2,achieved:$count} and
    .additional_findings == ("[Panel synthesis — " + $reason + "] " + $first)' "$report" >/dev/null ||
    fail "$order vote, quorum or first findings changed"
  if [[ $# == 11 ]]; then admit "${10}" "${11}"; fi
  jq -e --argjson expected "$expected" '.criteria == $expected' "$report" >/dev/null ||
    fail "$order wrong criteria: $(jq -c .criteria "$report")"
}
p='{"id":1,"name":"output","verdict":"PASS","evidence":"ok"}'
q='{"id":2,"name":"exit","verdict":"PASS","evidence":"clean"}'
r='{"id":3,"name":"path","verdict":"PASS","evidence":"present"}'
a='{"id":3,"name":"path","verdict":"FAIL","failure_class":"implementation","evidence":"absent"}'
b='{"id":1,"name":"output","verdict":"FAIL","failure_class":"implementation","evidence":"wrong bytes","defect_class":"encoding","breaks":"output"}'
c='{"id":2,"name":"exit","verdict":"FAIL","failure_class":"implementation","evidence":"status 3"}'
# Literal outcomes in Opus, Sonnet, Codex order. X means no vote.
synth PPF opus PASS 3 'majority PASS' "[$p]" "[$p]" "[$q]" "[$c]"
synth PFF opus FAIL 3 'majority FAIL' "[$b,$c]" "[$p]" "[$b]" "[$c]" "" '{"1":1,"2":1}'
synth FPF opus FAIL 3 'majority FAIL' "[$a,$c]" "[$a,$p]" "[$q]" "[$c]"
synth FFP opus FAIL 3 'majority FAIL' "[$a,$b]" "[$a]" "[$b]" "[$r]"
synth FFF opus FAIL 3 'majority FAIL' "[$a,$b,$c]" "[$a]" "[$b]" "[$c]"
synth FPP opus PASS 3 'majority PASS' "[$a]" "[$a]" "[$q]" "[$r]"
synth PFP opus PASS 3 'majority PASS' "[$p]" "[$p]" "[$b]" "[$r]"
synth PPP opus PASS 3 'majority PASS' "[$p]" "[$p]" "[$q]" "[$r]"
synth XPP sonnet PASS 2 'majority PASS' "[$q]" - "[$q]" "[$r]"
synth PXP opus PASS 2 'majority PASS' "[$p]" "[$p]" - "[$r]"
synth PPX opus PASS 2 'majority PASS' "[$p]" "[$p]" "[$q]" -
synth XFF sonnet FAIL 2 'majority FAIL' "[$b,$c]" - "[$b]" "[$c]"
synth FXF opus FAIL 2 'majority FAIL' "[$a,$c]" "[$a]" - "[$c]"
synth FFX opus FAIL 2 'majority FAIL' "[$a,$b]" "[$a]" "[$b]" -
synth PFX opus FAIL 2 tie "[$b]" "[$p]" "[$b]" -
synth FPX opus FAIL 2 tie "[$a]" "[$a]" "[$q]" -
synth PXF opus FAIL 2 tie "[$c]" "[$p]" - "[$c]"
synth FXP opus FAIL 2 tie "[$a]" "[$a]" - "[$r]"
synth XPF sonnet FAIL 2 tie "[$c]" - "[$q]" "[$c]"
synth XFP sonnet FAIL 2 tie "[$b]" - "[$b]" "[$r]"
synth FXX opus FAIL 1 'no quorum' "[$a]" "[$a]" - - "" '{"3":1}'
synth XFX sonnet FAIL 1 'no quorum' "[$b]" - "[$b]" -
synth XXF codex FAIL 1 'no quorum' "[$c]" - - "[$c]"
synth PXX opus FAIL 1 'no quorum' '[]' "[$p]" - - "" decline
synth XPX sonnet FAIL 1 'no quorum' '[]' - "[$q]" -
synth XXP codex FAIL 1 'no quorum' '[]' - - "[$r]"
synth XXX 'see panellist artefacts.' FAIL 0 'no quorum' '[]' - - -
other='{"id":1,"name":"output","verdict":"FAIL","failure_class":"environment","evidence":"missing locale"}'
unknown='{"id":4,"name":"screen","verdict":"NOT JUDGED","evidence":"no display"}'
operator='{"id":5,"name":"review","verdict":"OPERATOR","evidence":"owner"}'
undeclared='{"id":6,"name":"approval","verdict":"OPERATOR","evidence":"unknown"}'
synth PFF opus FAIL 3 'majority FAIL' "[$b,$other]" "[$p]" "[$b]" "[$other]" class '{"1":1}'
synth FFP opus FAIL 3 'majority FAIL' "[$b,$b]" "[$b]" "[$b]" "[$r]" "" '{"1":1}'
synth PFF opus FAIL 3 'majority FAIL' "[$unknown,$b,$c]" "[$p,$unknown]" "[$b]" "[$c]" class '{"1":1,"2":1}'
synth FPF opus FAIL 3 'majority FAIL' "[$b,$undeclared,$c]" "[$b,$undeclared]" "[$p]" "[$c]" class '{"1":1,"2":1}'
synth FPF opus FAIL 3 'majority FAIL' "[$b,$operator,$c]" "[$b]" "[$p,$operator]" "[$c]" "" '{"1":1,"2":1}'
synth PFF opus FAIL 3 'majority FAIL' "[$b,$unknown,$c]" "[$p]" "[$b,$unknown]" "[$c]" class '{"1":1,"2":1}'
synth FPF opus FAIL 3 'majority FAIL' "[$b,$undeclared,$c]" "[$b]" "[$p,$undeclared]" "[$c]" class '{"1":1,"2":1}'
synth FPF opus FAIL 3 'majority FAIL' "[$b,$operator,$c]" "[$b,$operator]" "[$p]" "[$c]" "" '{"1":1,"2":1}'
# AUTOMETTA-CONTRACT-END
echo 'PASS: 291-panel-failure-criteria'
