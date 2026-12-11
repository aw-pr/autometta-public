#!/usr/bin/env bash
# Frozen contract for stage card 259. A provider-limit refusal that names no
# time the old parser knew is no longer paused for a blind hour when the
# provider's own words or the tick's quota reading say when the window opens:
# usage_limit_reset_epoch reads the Codex wordings ("try again at 3:49 PM",
# "try again at Sep 12th, 2026 2:18 AM") and honours a zone named on the
# Claude form; limit_refusal_pause_epoch picks parsed, then reading, then
# fallback; handle_limit_refusal uses it and names the source.
#
# Every case runs in temporary directories with fixture clocks and fixture
# quota readings; nothing dispatches and no live quota is read.
#
# Usage: limit-refusal-reset-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
card_id='259-limit-refusal-waits-for-the-reset'
current_case=""
fail() { printf 'FAIL: %s: %s: %s\n' "$card_id" "${current_case:-setup}" "$1" >&2; exit 1; }

export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/.config" XDG_STATE_HOME="$scratch/user/.local/state"
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AI_QUOTA_DIR="$scratch/quota" AUTOMETTA_CODEX_SESSIONS="$scratch/codex-sessions"
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_NOTIFY=0
export AUTOMETTA_ROOT="$root"
unset AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_CONTROLLER_MANDATE AI_QUOTA_NOW_EPOCH AI_QUOTA_STALE_SECONDS
mkdir -p "$HOME" "$AUTOMETTA_HOME/log" "$AI_QUOTA_DIR" "$AUTOMETTA_CODEX_SESSIONS"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/259-limit-refusal-waits-for-the-reset.md
case "$only" in
  ""|codex_time_only|codex_full_date|claude_zone_honoured|existing_forms_unchanged|reading_fallback|refusal_end_to_end|docs) ;;
  *) fail "unknown case: $only" ;;
esac

expect_eq() {
  local want="$1" got="$2" what="$3"
  [[ -n "$want" ]] || fail "empty expectation: $what"
  [[ "$got" == "$want" ]] || fail "$what: expected <$want>, got <${got:-nothing}>"
}
expect_nothing() {
  [[ -z "$1" ]] || fail "$2: expected nothing, got <$1>"
}
expect_contains() {
  [[ -n "$2" && "$1" == *"$2"* ]] || fail "$3: missing <$2>"
}
expect_lacks() {
  [[ -n "$2" && "$1" != *"$2"* ]] || fail "$3: unexpectedly contains <$2>"
}

epoch_of() {
  python3 -c 'import datetime as d, sys; print(int(d.datetime.fromisoformat(sys.argv[1]).timestamp()))' "$1"
}
iso_utc() {
  python3 -c 'import datetime as d, sys; print(d.datetime.fromtimestamp(int(sys.argv[1]), d.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"
}

# RESET_OUT <- what usage_limit_reset_epoch prints for <zone-of-host> <line> <now>.
RESET_OUT=""
reset_in() {
  local host_tz="$1" line="$2" now="$3" rc=0
  RESET_OUT="$(TZ="$host_tz" usage_limit_reset_epoch "$line" "$now" 2>/dev/null)" || rc=$?
  (( rc == 0 )) || fail "usage_limit_reset_epoch exited $rc for <$line>"
}

# PAUSE_OUT <- what limit_refusal_pause_epoch prints; a missing function is a
# clean failure, not a crash.
PAUSE_OUT=""
pause_for() {
  local line="$1" family="$2" now="$3" rc=0
  declare -F limit_refusal_pause_epoch >/dev/null || fail "limit_refusal_pause_epoch is not defined"
  PAUSE_OUT="$(limit_refusal_pause_epoch "$line" "$family" "$now" 2>/dev/null)" || rc=$?
  (( rc == 0 )) || fail "limit_refusal_pause_epoch exited $rc for <$line>"
}
tab() { printf '%s\t%s' "$1" "$2"; }

# A tick quota reading, in the shape quota-window.py publishes: a "families"
# object whose members carry status, windows and ISO-8601 resets_at.
window_json() {
  jq -nc --arg key "$1" --arg label "$2" --argjson used "$3" --arg reset "$(iso_utc "$4")" \
    '{key:$key, label:$label, utilization:$used, resets_at:$reset}'
}
family_json() {
  local family="$1" status="$2"
  shift 2
  jq -nc --arg family "$family" --arg status "$status" \
    '{family:$family, status:$status,
      reason:(if $status == "known" then null else "snapshot stale (700s old, limit 600s)" end),
      source:"fixture", fetched_at:"2033-05-18T03:32:20Z",
      windows:($ARGS.positional | map(fromjson))}' --args "$@"
}
tick_json() {
  jq -nc --argjson codex "$1" --argjson claude "$2" '{read_at:null, families:{codex:$codex, claude:$claude}}'
}

case_codex_time_only() {
  local line="You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/codex/settings/usage to purchase more credits or try again at 3:49 PM."
  local target now
  target="$(epoch_of '2026-08-24T15:49:00+01:00')"

  now="$(epoch_of '2026-08-24T13:00:00+01:00')"
  reset_in Europe/London "$line" "$now"
  expect_eq "$target" "$RESET_OUT" "time-only, 15:49 still ahead at 13:00"

  now="$(epoch_of '2026-08-24T15:55:00+01:00')"
  reset_in Europe/London "$line" "$now"
  expect_eq "$now" "$RESET_OUT" "time-only, six minutes past 15:49 means now"

  now="$(epoch_of '2026-08-24T23:00:00+01:00')"
  reset_in Europe/London "$line" "$now"
  expect_eq "$(( now + USAGE_LIMIT_MAX_PAUSE_SECONDS ))" "$RESET_OUT" "time-only, tomorrow's 15:49 is capped at the window"
}

case_codex_full_date() {
  local line="You've hit your usage limit. Visit settings to purchase more credits or try again at Sep 12th, 2026 2:18 AM."
  local target now
  target="$(epoch_of '2026-09-12T02:18:00+01:00')"

  now=$(( target - 7200 ))
  reset_in Europe/London "$line" "$now"
  expect_eq "$target" "$RESET_OUT" "full date with ordinal, two hours ahead"

  now=$(( target - 172800 ))
  reset_in Europe/London "$line" "$now"
  expect_eq "$(( now + USAGE_LIMIT_MAX_PAUSE_SECONDS ))" "$RESET_OUT" "full date two days ahead is capped"

  target="$(epoch_of '2026-09-12T02:18:00-04:00')"
  now=$(( target - 7200 ))
  reset_in America/New_York "You've hit your usage limit. Try again at Sep 12, 2026 2:18 AM." "$now"
  expect_eq "$target" "$RESET_OUT" "full date without ordinal, read in the host zone"

  target="$(epoch_of '2026-12-01T23:05:00+00:00')"
  now=$(( target - 3600 ))
  reset_in Europe/London "You've hit your usage limit. Try again at Dec 1st, 2026 11:05 PM." "$now"
  expect_eq "$target" "$RESET_OUT" "full date, 1st and a PM hour"
}

case_claude_zone_honoured() {
  local line="You've hit your session limit · resets 1:10pm (Europe/London)"
  local now target
  now="$(epoch_of '2026-08-24T12:00:00+01:00')"
  target="$(epoch_of '2026-08-24T13:10:00+01:00')"
  reset_in America/New_York "$line" "$now"
  expect_eq "$target" "$RESET_OUT" "named London zone on a New York host"
  expect_eq 4200 "$(( RESET_OUT - now ))" "seventy minutes ahead"

  now="$(epoch_of '2026-08-24T08:00:00+09:00')"
  target="$(epoch_of '2026-08-24T09:00:00+09:00')"
  reset_in Europe/London "You've hit your session limit · resets 9am (Asia/Tokyo)" "$now"
  expect_eq "$target" "$RESET_OUT" "named Tokyo zone on a London host"
}

case_existing_forms_unchanged() {
  local now
  now="$(epoch_of '2026-08-24T12:00:00+01:00')"
  reset_in Europe/London "You've hit your session limit · resets 1:10pm" "$now"
  expect_eq "$(epoch_of '2026-08-24T13:10:00+01:00')" "$RESET_OUT" "no zone named, London host"
  reset_in Europe/London "Limit reached, resets at 13:10" "$now"
  expect_eq "$(epoch_of '2026-08-24T13:10:00+01:00')" "$RESET_OUT" "24-hour form"
  reset_in Europe/London "You've hit your session limit · resets 1pm" "$now"
  expect_eq "$(epoch_of '2026-08-24T13:00:00+01:00')" "$RESET_OUT" "bare hour form"

  now="$(epoch_of '2026-08-24T12:00:00-04:00')"
  reset_in America/New_York "You've hit your session limit · resets 1:10pm" "$now"
  expect_eq "$(epoch_of '2026-08-24T13:10:00-04:00')" "$RESET_OUT" "no zone named, New York host"

  reset_in Europe/London "You've hit your session limit · resets 27:99pm (Europe/London)" "$now"
  expect_nothing "$RESET_OUT" "an impossible clock with a zone"
  reset_in Europe/London "You've hit your session limit · resets 27:99pm" "$now"
  expect_nothing "$RESET_OUT" "an impossible clock"
  reset_in Europe/London "You've hit your usage limit. Please try again later." "$now"
  expect_nothing "$RESET_OUT" "a line with no time"
}

case_reading_fallback() {
  local now=2000000000 notime="You've hit your usage limit. Upgrade to Pro or try again later."
  local cap="$USAGE_LIMIT_MAX_PAUSE_SECONDS"
  local calm_claude

  calm_claude="$(family_json claude known "$(window_json 5-hour 5-hour 30 $(( now + 1000 )))")"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now + 7200 )))" "$(window_json five_hour 5-hour 40 $(( now + 1800 )))")" \
    "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 7200 )) reading)" "$PAUSE_OUT" "one exhausted window"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now + 9000 )))" "$(window_json five_hour 5-hour 120 $(( now + 3000 )))")" \
    "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 3000 )) reading)" "$PAUSE_OUT" "two exhausted windows take the earlier reset"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now + 90000 )))")" "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + cap )) reading)" "$PAUSE_OUT" "a distant reset is capped at the window"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex unknown "$(window_json weekly Weekly 100 $(( now + 7200 )))")" "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 3600 )) fallback)" "$PAUSE_OUT" "an unknown reading is not used"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 99.9 $(( now + 7200 )))" "$(window_json five_hour 5-hour 40 $(( now + 1800 )))")" \
    "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 3600 )) fallback)" "$PAUSE_OUT" "no window at 100"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now - 100 )))" "$(window_json five_hour 5-hour 40 $(( now + 1800 )))")" \
    "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 3600 )) fallback)" "$PAUSE_OUT" "the only exhausted window reset in the past"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now - 100 )))" "$(window_json five_hour 5-hour 100 $(( now + 4000 )))")" \
    "$calm_claude")"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 4000 )) reading)" "$PAUSE_OUT" "a past reset is skipped for a future one"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now + 7200 )))")" "$calm_claude")"
  local parsed_epoch
  parsed_epoch="$(epoch_of '2033-05-18T05:10:00+01:00')"
  PAUSE_OUT=""
  declare -F limit_refusal_pause_epoch >/dev/null || fail "limit_refusal_pause_epoch is not defined"
  PAUSE_OUT="$(TZ=Europe/London limit_refusal_pause_epoch "You've hit your session limit · resets 5:10am (Europe/London)" codex "$now" 2>/dev/null)" \
    || fail "limit_refusal_pause_epoch exited non-zero on a parsable line"
  expect_eq "$(tab "$parsed_epoch" parsed)" "$PAUSE_OUT" "a parsable time wins over a reading"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now + 7200 )))")" \
    "$(family_json claude known "$(window_json 5-hour 5-hour 100 $(( now + 5000 )))")")"
  pause_for "$notime" claude "$now"
  expect_eq "$(tab $(( now + 5000 )) reading)" "$PAUSE_OUT" "claude reads the claude reading"
  pause_for "$notime" codex "$now"
  expect_eq "$(tab $(( now + 7200 )) reading)" "$PAUSE_OUT" "codex reads the codex reading"

  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 $(( now + 7200 )))")" "$calm_claude")"
  pause_for "$notime" claude "$now"
  expect_eq "$(tab $(( now + 3600 )) fallback)" "$PAUSE_OUT" "claude does not borrow the codex window"
}

case_refusal_end_to_end() {
  local repo="$scratch/e2e/repo" stage=07-limited
  local worker='GPT-6.1 Sol <gpt-6-1-sol@local>' verifier='Claude Sonnet 5.5 <claude-sonnet-5-5@local>'
  local log_path="$repo/state/logs/$stage-worker.log" log_dir t0 t1 reset claude_reset mark rc lines

  mkdir -p "$repo/state/logs"
  jq -n --arg id "$stage" --arg worker "$worker" --arg verifier "$verifier" \
    '{version:1, current_stage:$id, stages:[{id:$id, status:"in_progress", worker:$worker, verifier:$verifier,
      worker_pid:999999, verifier_attempts:0}], tick_count:0, clock_tick_budget_remaining:10}' \
    >"$repo/state/state.yaml"
  reset_budget() {
    printf '{"token_cap_total":1000,"tokens_spent":0,"lifetime_tokens_spent":0,"wall_clock_cap_seconds":1000,"wall_clock_elapsed_seconds":0,"clock_tick_cap":100,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false,"halt_reason":null,"halted_at":null,"breaches":[]}\n' \
      >"$repo/state/budget.json"
  }
  printf "You've hit your usage limit. Upgrade to Pro or try again later.\n" >"$log_path"
  log_dir="${controller_log_dir:-$AUTOMETTA_HOME/log}"
  mkdir -p "$log_dir"
  tick_log_text() { cat "$log_dir"/tick-*.log 2>/dev/null || true; }

  # Codex worker, exhausted codex window two hours out; the claude window is
  # exhausted too, sooner, so a family-blind pick is caught.
  reset_budget
  reset=$(( $(date -u +%s) + 7200 ))
  claude_reset=$(( $(date -u +%s) + 3000 ))
  AUTOMETTA_QUOTA_TICK_JSON="$(tick_json \
    "$(family_json codex known "$(window_json weekly Weekly 100 "$reset")" "$(window_json five_hour 5-hour 40 $(( reset - 600 )))")" \
    "$(family_json claude known "$(window_json 5-hour 5-hour 100 "$claude_reset")")")"
  mark="$(tick_log_text | wc -l | tr -d ' ')"
  rc=0
  handle_limit_refusal "$repo" "$stage" worker "$log_path" >/dev/null 2>&1 || rc=$?
  (( rc == 0 )) || fail "handle_limit_refusal returned $rc for a refusal log"
  expect_eq "$reset" "$(jq -r '.paused_until // empty' "$repo/state/budget.json")" "paused_until is the exhausted codex window's reset"
  expect_eq 1 "$(jq -r '(.pause_windows // []) | length' "$repo/state/budget.json")" "one pause window recorded"
  expect_eq "$reset" "$(jq -r '.pause_windows[-1].until // empty' "$repo/state/budget.json")" "the pause window ends at the same reset"
  lines="$(tick_log_text | tail -n +"$(( mark + 1 ))")"
  expect_contains "$lines" "refused by the provider" "tick log reports the refusal"
  expect_contains "$lines" "reading" "tick log names the source reading"
  expect_lacks "$lines" "fallback" "tick log for a reading-sourced pause"

  # A Claude verifier takes the claude reading by role.
  reset_budget
  printf "You've hit your usage limit. Upgrade to Pro or try again later.\n" >"$repo/state/logs/$stage-verifier.log"
  rc=0
  handle_limit_refusal "$repo" "$stage" verifier "$repo/state/logs/$stage-verifier.log" >/dev/null 2>&1 || rc=$?
  (( rc == 0 )) || fail "handle_limit_refusal returned $rc for a verifier refusal log"
  expect_eq "$claude_reset" "$(jq -r '.paused_until // empty' "$repo/state/budget.json")" "a claude verifier takes the claude window's reset"

  # No reading at all: the blind hour, named as the fallback.
  reset_budget
  # shellcheck disable=SC2034 # read by the sourced quota functions
  AUTOMETTA_QUOTA_TICK_JSON=""
  mark="$(tick_log_text | wc -l | tr -d ' ')"
  t0="$(date -u +%s)"
  rc=0
  handle_limit_refusal "$repo" "$stage" worker "$log_path" >/dev/null 2>&1 || rc=$?
  t1="$(date -u +%s)"
  (( rc == 0 )) || fail "handle_limit_refusal returned $rc with no reading"
  reset="$(jq -r '.paused_until // empty' "$repo/state/budget.json")"
  [[ "$reset" =~ ^[0-9]+$ ]] || fail "no paused_until recorded with no reading"
  (( reset >= t0 + 3600 - 2 && reset <= t1 + 3600 + 2 )) || fail "with no reading the pause is not one hour (delta $(( reset - t0 )))"
  lines="$(tick_log_text | tail -n +"$(( mark + 1 ))")"
  expect_contains "$lines" "fallback" "tick log names the source fallback"
}

case_docs() {
  local tick_doc="$root/docs/tick-loop.md" yolo_doc="$root/skills/yolo/SKILL.md"
  local tick_flat yolo_flat tick_para yolo_para
  [[ -f "$tick_doc" && -f "$yolo_doc" ]] || fail "docs/tick-loop.md or skills/yolo/SKILL.md is missing"

  tick_flat="$(tr -s '[:space:]' ' ' <"$tick_doc")"
  yolo_flat="$(tr -s '[:space:]' ' ' <"$yolo_doc")"
  expect_lacks "$tick_flat" "blind pause of exactly one hour" "docs/tick-loop.md"
  expect_lacks "$yolo_flat" "blind pause of exactly one hour" "skills/yolo/SKILL.md"

  tick_para="$(awk '/^\*\*Provider-limit refusal\.\*\*/ {on=1; print; next} on && /^(\*\*|#)/ {exit} on {print}' "$tick_doc" | tr -s '[:space:]' ' ')"
  [[ -n "$tick_para" ]] || fail "docs/tick-loop.md has no Provider-limit refusal paragraph"
  if [[ "$tick_para" != *resets_at* && "$tick_para" != *"quota reading"* ]]; then
    fail "docs/tick-loop.md refusal paragraph names neither resets_at nor the quota reading"
  fi

  yolo_para="$(awk '/^A session that runs out altogether/ {on=1} on && /^With carry-over agreed:/ {exit} on {print}' "$yolo_doc" | tr -s '[:space:]' ' ')"
  [[ -n "$yolo_para" ]] || fail "skills/yolo/SKILL.md has no 'A session that runs out altogether' passage"
  expect_contains "$yolo_para" "reading" "skills/yolo/SKILL.md refusal passage"
}

for case_name in codex_time_only codex_full_date claude_zone_honoured existing_forms_unchanged reading_fallback refusal_end_to_end docs; do
  if [[ -z "$only" || "$only" == "$case_name" ]]; then
    current_case="$case_name"
    "case_$case_name"
  fi
done
# AUTOMETTA-CONTRACT-END

printf 'PASS: %s\n' "$card_id"
