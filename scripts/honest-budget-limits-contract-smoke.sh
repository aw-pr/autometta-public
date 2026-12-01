#!/usr/bin/env bash
# Frozen contract for stage card 219. The budget file says only what it
# enforces: the wall-clock cap that could never trip is gone, every repo's
# token and tick counters reset at the UTC day boundary, and a cap restored or
# lowered below the spend already recorded in the window is reported at once
# in the tick log, `autometta status` and the picture. The hard stops are
# unchanged: token, tick and failure caps still halt exactly as before.
#
# Every case runs against a temporary AUTOMETTA_HOME, fixture subscriber and
# fixture budget. Fixture budgets keep the two legacy wall-clock fields unless
# a case removes them, as live budget files still carry them. The real tick is
# run only against repos whose queue is empty, so it never dispatches.
#
# Usage: honest-budget-limits-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 219-honest-budget-limits: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/219-honest-budget-limits.md
case "$only" in
  ""|no-wall-clock-cap|wall-clock-gone|daily-window|hard-stops-kept|overrun-shown|overrun-tick-log|mandate-attempt-cap|window-documented) ;;
  *) fail "unknown case: $only" ;;
esac
export HOME="$scratch/user" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
export AUTOMETTA_ROOT="$root" GIT_CEILING_DIRECTORIES="$scratch"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export AUTOMETTA_NOTIFY=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
unset AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_TOKEN_CAP_FLOOR AUTOMETTA_CONTROLLER_MANDATE

repo=""
setup() {
  local base="$scratch/$1"
  export AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home" AI_QUOTA_DIR="$base/quota"
  repo="$base/repo"
  mkdir -p "$AUTOMETTA_HOME/subscribers" "$AI_QUOTA_DIR" "$repo/state"
  printf 'version: 1\ncurrent_stage: null\nlast_tick_at: "2000-01-01T00:00:00Z"\ntick_count: 0\nstages: []\n' \
    > "$repo/state/state.yaml"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" > "$AUTOMETTA_HOME/subscribers/fixture.yaml"
}
# budget [JQ-FILTER]: a legacy-shaped healthy budget for today, then FILTER.
budget() {
  jq -n --arg day "$(date -u +%F)" '{version:1, token_cap_total:100000000, tokens_spent:0,
      lifetime_tokens_spent:0, wall_clock_cap_seconds:3600, wall_clock_elapsed_seconds:0,
      clock_tick_cap:400, clock_ticks_used:0, idle_ticks_used:0, consecutive_failure_cap:3,
      consecutive_failures:0, halted:false, halt_reason:null, halted_at:null, breaches:[],
      window_started_at:$day}' | jq "${1:-.}" > "$repo/state/budget.json"
}
b() { jq -r "$1" "$repo/state/budget.json"; }
edit() { jq "$1" "$repo/state/budget.json" > "$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"; }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
# caps: "<rc> <every cap over>" from the real budget_check_caps.
caps() {
  bash -c 'source "$1/scripts/budget.sh"; rc=0; budget_check_caps "$2" 2>/dev/null || rc=$?
    printf "%s %s\n" "$rc" "$BUDGET_CHECK_ALL_HITS"' _ "$root" "$repo"
}
gate() {
  bash -c 'source "$1/scripts/budget.sh"; rc=0; budget_gate_dispatch "$2" fixture 2>/dev/null || rc=$?
    printf "%s\n" "$rc"' _ "$root" "$repo"
}
call() { bash -c 'source "$1/scripts/budget.sh"; shift; "$@"' _ "$root" "$@"; }
tick() {
  bash -c 'source "$1/scripts/tick.sh"; _process_repo_locked "$2" ""' _ "$root" "$repo" 2>&1
}
overrun_lines() { grep -c 'budget overrun:' <<<"$1" || true; }
has() { [[ "$2" == *"$3"* ]] || fail "$1: missing [$3]"; }
lacks() { [[ "$2" != *"$3"* ]] || fail "$1: should not contain [$3]"; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }

if run_case no-wall-clock-cap; then
  setup no-wall-clock-cap
  budget 'del(.wall_clock_cap_seconds, .wall_clock_elapsed_seconds)'
  want "no-wall-clock-cap budget without the fields" "$(caps)" "0 "
  want "no-wall-clock-cap spend caps blown without the fields" "$(call budget_spend_caps_blown "$repo")" ""
  want "no-wall-clock-cap gate without the fields" "$(gate)" 0
  budget '.wall_clock_elapsed_seconds = 7200'
  want "no-wall-clock-cap legacy elapsed past its cap" "$(caps)" "0 "
  want "no-wall-clock-cap spend caps blown on a legacy file" "$(call budget_spend_caps_blown "$repo")" ""
  want "no-wall-clock-cap gate on a legacy file" "$(gate)" 0
  want "no-wall-clock-cap legacy file stays unhalted" "$(b .halted)" false
  printf 'PASS no-wall-clock-cap\n'
fi

if run_case wall-clock-gone; then
  setup wall-clock-gone
  budget 'del(.wall_clock_cap_seconds, .wall_clock_elapsed_seconds) | .tokens_spent = 100000000'
  want "wall-clock-gone token gate" "$(gate)" 1
  want "wall-clock-gone breach recorded" "$(b '.breaches | length')" 1
  want "wall-clock-gone breach record carries no wall-clock field" \
    "$(b '.breaches[-1] | has("wall_clock_cap_seconds") or has("wall_clock_elapsed_seconds")')" false
  call budget_reset_halt "$repo" true >/dev/null 2>&1
  want "wall-clock-gone reset-halt with tokens unlatches" "$(b .halted)" false
  want "wall-clock-gone reset-halt with tokens writes no wall-clock field" \
    "$(b 'has("wall_clock_cap_seconds") or has("wall_clock_elapsed_seconds")')" false
  # The budget subscribe-repo.sh seeds, read from its heredoc rather than by
  # running it: subscribing installs the host LaunchAgent.
  awk '/^[[:space:]]*cat > "\$budget_file" <<.JSON.$/{p=1; next} p && /^JSON$/{exit} p' "$root/scripts/subscribe-repo.sh" \
    > "$repo/state/budget.json"
  jq -e 'type == "object" and has("clock_tick_cap")' "$repo/state/budget.json" >/dev/null \
    || fail "wall-clock-gone: could not read the budget subscribe-repo.sh seeds"
  want "wall-clock-gone seeded budget carries no wall-clock field" \
    "$(b 'has("wall_clock_cap_seconds") or has("wall_clock_elapsed_seconds")')" false
  want "wall-clock-gone seeded budget does not halt" "$(caps)" "0 "
  for f in scripts/tick.sh scripts/requeue-stage.sh scripts/subscribe-repo.sh scripts/lib/run_history.py \
           schemas/budget.json docs/tick-loop.md docs/dispatch-contract.md MANUAL.md \
           skills/yolo/SKILL.md skills/watch-the-watchers/SKILL.md; do
    ! grep -nE 'wall-clock-cap|wall_clock_cap_seconds|wall_clock_elapsed_seconds' "$root/$f" >/dev/null \
      || fail "wall-clock-gone: $f still names the wall-clock cap: $(grep -nE 'wall-clock-cap|wall_clock_cap_seconds|wall_clock_elapsed_seconds' "$root/$f" | head -n 1)"
  done
  ! grep -n 'wall-clock-cap' "$root/scripts/budget.sh" >/dev/null \
    || fail "wall-clock-gone: scripts/budget.sh still names wall-clock-cap"
  printf 'PASS wall-clock-gone\n'
fi

if run_case daily-window; then
  setup daily-window
  budget '.window_started_at = "2000-01-01" | .tokens_spent = 5000000 | .lifetime_tokens_spent = 9000000
          | .clock_ticks_used = 37 | .idle_ticks_used = 12 | .consecutive_failures = 1
          | .dispatch_charges = {"fixture-dispatch": {"total_tokens": 5}}'
  call budget_ensure_window "$repo" >/dev/null 2>&1 || fail "daily-window: budget_ensure_window failed on a healthy budget"
  want "daily-window healthy tokens_spent" "$(b .tokens_spent)" 0
  want "daily-window healthy clock_ticks_used" "$(b .clock_ticks_used)" 0
  want "daily-window healthy idle_ticks_used" "$(b .idle_ticks_used)" 0
  want "daily-window healthy window_started_at" "$(b .window_started_at)" "$(date -u +%F)"
  want "daily-window healthy keeps consecutive_failures" "$(b .consecutive_failures)" 1
  want "daily-window healthy keeps lifetime_tokens_spent" "$(b .lifetime_tokens_spent)" 9000000
  want "daily-window healthy keeps the dispatch receipts" "$(b '.dispatch_charges | keys | join(",")')" fixture-dispatch
  want "daily-window healthy keeps the cap" "$(b .token_cap_total)" 100000000
  want "daily-window healthy records no breach" "$(b '.breaches | length')" 0
  want "daily-window healthy stays unhalted" "$(b .halted)" false
  want "daily-window reset drops the legacy wall-clock fields" \
    "$(b 'has("wall_clock_cap_seconds") or has("wall_clock_elapsed_seconds")')" false
  budget '.window_started_at = "2000-01-01" | .tokens_spent = 150000000 | .clock_ticks_used = 9
          | .consecutive_failures = 2 | .halted = true | .halt_reason = "token-cap" | .halted_at = "2000-01-01T23:00:00Z"'
  call budget_ensure_window "$repo" >/dev/null 2>&1 || fail "daily-window: budget_ensure_window failed on a halted budget"
  want "daily-window halted is resumed" "$(b .halted)" false
  want "daily-window halted tokens_spent" "$(b .tokens_spent)" 0
  want "daily-window halted consecutive_failures" "$(b .consecutive_failures)" 0
  want "daily-window halted breach kept" "$(b '[.breaches[] | select(.cleared_by == "window-reset")] | length')" 1
  want "daily-window halted breach evidence" "$(b '.breaches[-1].tokens_spent')" 150000000
  budget 'del(.window_started_at) | .tokens_spent = 42'
  call budget_ensure_window "$repo"
  want "daily-window missing date starts today with zero spend" "$(b .window_started_at) $(b .tokens_spent)" "$(date -u +%F) 0"
  budget '.tokens_spent = 5000000 | .clock_ticks_used = 37'
  before="$(sha "$repo/state/budget.json")"
  call budget_ensure_window "$repo" >/dev/null 2>&1 || fail "daily-window: budget_ensure_window failed within the window"
  want "daily-window same-day call leaves the file unchanged" "$(sha "$repo/state/budget.json")" "$before"
  mkdir "$scratch/reset-fault-bin"
  export FIXTURE_JQ
  FIXTURE_JQ="$(command -v jq)"
  cat > "$scratch/reset-fault-bin/jq" <<'FAULT'
#!/bin/sh
previous=''
for argument do
  if [ "$previous" = --arg ] && [ "$argument" = today ]; then exit 5; fi
  previous=$argument
done
exec "$FIXTURE_JQ" "$@"
FAULT
  chmod +x "$scratch/reset-fault-bin/jq"
  for halted in true false; do
    budget ".window_started_at = \"2000-01-01\" | .tokens_spent = .token_cap_total | .halted = $halted"
    before="$(sha "$repo/state/budget.json")"
    if PATH="$scratch/reset-fault-bin:$PATH" call budget_ensure_window "$repo"; then fail "daily-window: failed reset returned success (halted=$halted)"; fi
    want "failed reset leaves the entire old record" "$(sha "$repo/state/budget.json")" "$before"
    if compgen -G "$repo/state/budget.json.tmp.*" >/dev/null; then fail "daily-window: failed reset left a temporary file"; fi
  done
  printf 'PASS daily-window\n'
fi

if run_case hard-stops-kept; then
  setup hard-stops-kept
  budget '.tokens_spent = 100000000'
  want "hard-stops-kept token gate" "$(gate)" 1
  want "hard-stops-kept token reason" "$(b .halt_reason)" token-cap
  budget '.clock_ticks_used = 400'
  want "hard-stops-kept tick gate" "$(gate)" 1
  want "hard-stops-kept tick reason" "$(b .halt_reason)" tick-cap
  budget '.idle_tick_cap = 5 | .idle_ticks_used = 5'
  want "hard-stops-kept idle gate" "$(gate)" 1
  want "hard-stops-kept idle reason" "$(b .halt_reason)" idle-tick-cap
  budget '.consecutive_failures = 3'
  want "hard-stops-kept failure gate" "$(gate)" 1
  want "hard-stops-kept failure reason" "$(b .halt_reason)" failure-cap
  budget '.tokens_spent = 100000000 | .halted = true | .halt_reason = "token-cap"'
  want "hard-stops-kept reset-halt reports the spend still over" "$(call budget_reset_halt "$repo" false 2>/dev/null)" token-cap
  want "hard-stops-kept reset-halt keeps the spend halt latched" "$(b .halted)" true
  budget '.token_cap_total = 650000 | .tokens_spent = 4103503'
  tick >/dev/null
  want "hard-stops-kept tick halts an unpaused overrun" "$(b .halted)" true
  want "hard-stops-kept tick halts it on token-cap" "$(b .halt_reason)" token-cap
  printf 'PASS hard-stops-kept\n'
fi

if run_case overrun-shown; then
  setup overrun-shown
  budget '.token_cap_total = 650000 | .tokens_spent = 4103503'
  before="$(sha "$repo/state/budget.json")"
  status="$("$root/bin/autometta" status 2>&1)" || fail "overrun-shown: autometta status exited non-zero"
  has overrun-shown "$status" 'budget overrun:'
  status="$(grep 'budget overrun:' <<<"$status")"
  has overrun-shown "$status" token-cap
  [[ "$status" =~ (^|[^[:alnum:]_-])repo([^[:alnum:]_-]|$) ]] || fail "overrun-shown: binding repo rule missing"
  has overrun-shown "$status" 4103503
  has overrun-shown "$status" 650000
  picture="$("$root/bin/autometta" phat-controller picture "$repo")" || fail "overrun-shown: picture exited non-zero"
  jq -e '.signals | any(.signal == "budget_overrun" and .stage_id == null and (.detail | contains("token-cap"))
           and (.detail | contains("4103503")) and (.detail | contains("650000")))' <<<"$picture" >/dev/null \
    || fail "overrun-shown: picture has no budget_overrun signal naming token-cap, 4103503 and 650000: $(jq -c .signals <<<"$picture")"
  want "overrun-shown status and picture write nothing" "$(sha "$repo/state/budget.json")" "$before"
  budget '.clock_tick_cap = 100 | .clock_ticks_used = 250'
  picture="$("$root/bin/autometta" phat-controller picture "$repo")"
  jq -e '.signals | any(.signal == "budget_overrun" and (.detail | contains("tick-cap")))' <<<"$picture" >/dev/null \
    || fail "overrun-shown: picture has no budget_overrun signal for a tick-cap overrun"
  has overrun-shown "$("$root/bin/autometta" status)" tick-cap
  budget '.tokens_spent = 4103503'
  lacks overrun-shown "$("$root/bin/autometta" status 2>&1)" 'budget overrun:'
  lacks overrun-shown "$("$root/bin/autometta" phat-controller picture "$repo")" budget_overrun
  budget '.token_cap_total = 650000 | .tokens_spent = 4103503 | .halted = true | .halt_reason = "token-cap"'
  lacks overrun-shown "$("$root/bin/autometta" status 2>&1)" 'budget overrun:'
  lacks overrun-shown "$("$root/bin/autometta" phat-controller picture "$repo")" budget_overrun
  budget '.token_cap_total = 650000 | .tokens_spent = 4103503'
  jq -n '{token_cap_total: 1000000000, expires_at: ((now + 3600) | floor), repos: []}' > "$AUTOMETTA_HOME/drain.json"
  lacks overrun-shown "$("$root/bin/autometta" status 2>&1)" 'budget overrun:'
  lacks overrun-shown "$("$root/bin/autometta" phat-controller picture "$repo")" budget_overrun
  jq -n '{token_cap_total: 1000000000, expires_at: ((now - 60) | floor), repos: []}' > "$AUTOMETTA_HOME/drain.json"
  has overrun-shown "$("$root/bin/autometta" status 2>&1)" 'budget overrun:'
  jq -e '.signals | any(.signal == "budget_overrun")' <<<"$("$root/bin/autometta" phat-controller picture "$repo")" >/dev/null \
    || fail "overrun-shown: an expired drain hides the overrun from the picture"
  [[ -f "$AUTOMETTA_HOME/drain.json" ]] || fail "overrun-shown: status or picture retired the expired drain"
  printf 'PASS overrun-shown\n'
fi

if run_case overrun-tick-log; then
  setup overrun-tick-log
  budget '.token_cap_total = 650000 | .tokens_spent = 4103503 | .paused_until = ((now + 3600) | floor)
          | .paused_reason = "quota reserve: claude 5-hour; fixture"'
  paused="$(b .paused_until)"
  first="$(tick)"
  want "overrun-tick-log first tick reports once" "$(overrun_lines "$first")" 1
  line="$(grep 'budget overrun:' <<<"$first")"
  has overrun-tick-log "$line" "$repo"
  has overrun-tick-log "$line" token-cap
  has overrun-tick-log "$line" 4103503
  has overrun-tick-log "$line" 650000
  want "overrun-tick-log second tick is quiet" "$(overrun_lines "$(tick)")" 0
  want "overrun-tick-log a paused repo is not halted by the report" "$(b .halted)" false
  want "overrun-tick-log the pause is untouched" "$(b .paused_until)" "$paused"
  edit '.token_cap_total = 500000'
  third="$(tick)"
  want "overrun-tick-log a lowered cap reports again" "$(overrun_lines "$third")" 1
  has overrun-tick-log "$(grep 'budget overrun:' <<<"$third")" 500000
  edit '.token_cap_total = 100000000'
  want "overrun-tick-log a lifted cap clears the overrun" "$(overrun_lines "$(tick)")" 0
  edit '.token_cap_total = 500000'
  want "overrun-tick-log restoring the same lower cap reports a new overrun" "$(overrun_lines "$(tick)")" 1
  edit '.window_started_at = "2000-01-01"'
  want "overrun-tick-log the new window clears the overrun" "$(overrun_lines "$(tick)")" 0
  want "overrun-tick-log the new window zeroed the spend" "$(b .tokens_spent)" 0
  edit '.tokens_spent = 4103503'
  want "overrun-tick-log an overrun in the new window reports again" "$(overrun_lines "$(tick)")" 1
  printf 'PASS overrun-tick-log\n'
fi

if run_case mandate-attempt-cap; then
  tpl="$root/templates/phat-controller-mandate.yaml.tpl"
  ! grep -nE '^[[:space:]]+attempt_cap:' "$tpl" >/dev/null || fail "mandate-attempt-cap: the mandate template still sets escalation.attempt_cap"
  grep -qE '^[[:space:]]+same_remediation_without_progress_cap:[[:space:]]*2' "$tpl" \
    || fail "mandate-attempt-cap: the repeat-without-progress cap must stay in the template"
  ! grep -qF 'the verbs read the attempt cap' "$root/docs/tick-loop.md" \
    || fail "mandate-attempt-cap: docs/tick-loop.md still says the verbs read the attempt cap"
  printf 'PASS mandate-attempt-cap\n'
fi

if run_case window-documented; then
  doc="$root/docs/tick-loop.md"
  grep -qF '**The budget window.**' "$doc" || fail "window-documented: docs/tick-loop.md has no '**The budget window.**' paragraph"
  para="$(awk '/\*\*The budget window\.\*\*/{p=1} p && /^$/{exit} p' "$doc")"
  for term in UTC tokens_spent clock_ticks_used consecutive_failures; do
    has window-documented "$para" "$term"
  done
  ! grep -qF 'only re-stamped, not zeroed' "$root/docs/dispatch-contract.md" \
    || fail "window-documented: docs/dispatch-contract.md still says a healthy budget is only re-stamped"
  printf 'PASS window-documented\n'
fi
# AUTOMETTA-CONTRACT-END
