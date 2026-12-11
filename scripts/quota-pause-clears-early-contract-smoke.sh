#!/usr/bin/env bash
# Frozen contract for stage card 260. A quota-reserve pause ends as soon as a
# fresh reading shows the window it names outside the reserve, instead of
# waiting out the reset time recorded when the pause began. The real gate
# writes every reserve pause here; the tests swap the reading afterwards, so
# the reader of the reason is proved against whatever the writer produces.
#
# Every case runs in temporary directories with a fixture clock and fixture
# readings. Full tick turns use the real _process_repo_locked and the real
# quota gate; only the agent spawns, the network preflight, the tmux viewer,
# the dashboard state write and the state-branch commit are stood in.
#
# Usage: quota-pause-clears-early-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(cd "$script_dir/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap '[[ -n "${KEEP_SCRATCH:-}" ]] || rm -rf "$scratch"' EXIT
only="${1:-}"
CASE=setup
fail() { printf 'FAIL: 260-reserve-pause-ends-when-the-window-resets: %s: %s\n' "$CASE" "$1" >&2; exit 1; }

export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/.config" XDG_STATE_HOME="$scratch/user/.local/state"
export XDG_CACHE_HOME="$scratch/user/.cache" GIT_CEILING_DIRECTORIES="$scratch"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AI_QUOTA_DIR="$scratch/quota"
export AUTOMETTA_CODEX_SESSIONS="$scratch/codex-sessions"
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_NOTIFY=0
export AI_QUOTA_NOW_EPOCH=2000000000 AI_QUOTA_STALE_SECONDS=600
export AUTOMETTA_SCHEDULE_CLOCK=14:00
unset AUTOMETTA_CODEX_QUOTA_POLICY AUTOMETTA_IGNORE_RESERVE AUTOMETTA_RESERVE_GATED AUTOMETTA_IGNORE_PACE \
  AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_CLAUDE_MODE AUTOMETTA_CODEX_MODE \
  AUTOMETTA_HOST_TOKEN_CAP
mkdir -p "$HOME" "$AI_QUOTA_DIR" "$AUTOMETTA_CODEX_SESSIONS" "$AUTOMETTA_HOME/log" "$AUTOMETTA_HOME/subscribers"

# shellcheck source=./tick.sh
source "$script_dir/tick.sh"
set -euo pipefail
IFS=$'\n\t'

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/260-reserve-pause-ends-when-the-window-resets.md
case "$only" in
  ""|clears_on_reset|stands_inside_reserve|stands_on_unknown|window_matched|refusal_untouched|tick_proceeds|hold_survives|stale_halt_verb|elapsed_unchanged|docs) ;;
  *) fail "unknown case: $only" ;;
esac
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
want() { [[ -n "$2" && "$2" == "$3" ]] || fail "$1: got [${2:-<empty>}], want [$3]"; }
want_none() { [[ -z "$2" ]] || fail "$1: got [$2], want nothing"; }
has() { [[ -n "$3" && "$2" == *"$3"* ]] || fail "$1: missing [$3]"; }
lacks() { [[ -n "$3" && "$2" != *"$3"* ]] || fail "$1: should not contain [$3]"; }

# Now is 2033-05-18T03:33:20Z on the reader's fixture clock. A fresh reading is
# 60 s old, a stale one 700 s old (limit 600 s).
FRESH_AT=2033-05-18T03:32:20Z
STALE_AT=2033-05-18T03:21:40Z
FIVE_HOUR_RESET_EPOCH=2000008800
WEEKLY_RESET_EPOCH=2000419200
CLAUDE_OPUS=claude-opus-5-5
CLAUDE_FABLE=claude-fable-5-1
KNOWN_REASON_PREFIX="quota reserve: "

# The live exporter's shape: a 5-hour window, a family weekly window and one
# model-scoped weekly window. Arguments: fetched-at, then the three
# utilisation figures.
write_claude() {
  local fetched="$1" five_hour="$2" weekly="$3" fable="$4"
  cat > "$AI_QUOTA_DIR/claude.json" <<JSON
{
  "detail": "",
  "fetched_at": "${fetched}",
  "observed_at": "${fetched}",
  "source": "claude",
  "windows": [
    {"key": "5-hour", "label": "5-hour", "resets_at": "2033-05-18T06:00:00Z", "utilization": ${five_hour}},
    {"key": "weekly", "label": "Weekly", "resets_at": "2033-05-23T00:00:00Z", "utilization": ${weekly}},
    {"key": "weekly-fable", "label": "Weekly (Fable)", "resets_at": "2033-05-23T00:00:00Z", "utilization": ${fable}}
  ]
}
JSON
}

write_mandate() {
  cat > "$AUTOMETTA_HOME/phat-controller-mandate.yaml" <<YAML
window_reserve:
  percent: $1
  action: hold
  codex_admit_percent: 100
YAML
}

refresh() {
  AUTOMETTA_QUOTA_TICK_JSON=""
  quota_refresh_tick 2>/dev/null || true
}

tick_logs() { cat "$AUTOMETTA_HOME"/log/tick-*.log 2>/dev/null || true; }
log_mark() { tick_logs | wc -l | tr -d ' '; }
log_since() { tick_logs | tail -n +"$(( $1 + 1 ))"; }

repo=""
new_repo() {
  repo="$scratch/$1/repo"
  mkdir -p "$repo/state"
  printf '{"paused_until":null,"paused_reason":null}\n' > "$repo/state/budget.json"
}
budget_text() { cat "$repo/state/budget.json"; }
pause_field() { jq -r ".$1 // \"null\"" "$repo/state/budget.json"; }

# Let the real gate write a Claude reserve pause from whatever reading is in
# force, and witness that it did before anything is judged.
real_gate_pause() {
  local model="$1" rc=0
  printf '{"paused_until":null,"paused_reason":null}\n' > "$repo/state/budget.json"
  refresh
  quota_gate_family_dispatch "$repo" claude "worker 01-card" "$model" 2>/dev/null || rc=$?
  want "setup: the real gate holds the dispatch" "$rc" 1
  [[ "$(pause_field paused_reason)" == "$KNOWN_REASON_PREFIX"* ]] || fail "setup: the real gate wrote no reserve reason"
  [[ "$(pause_field paused_until)" =~ ^[0-9]+$ ]] || fail "setup: the real gate wrote no pause time"
  (( "$(pause_field paused_until)" > "$(date -u +%s)" )) || fail "setup: the real gate's pause is not in the future"
}

require_function() {
  declare -F quota_pause_clear_if_reset >/dev/null || fail "quota_pause_clear_if_reset is not defined in scripts/tick.sh"
}
CLEAR_RC=""
CLEAR_LOG=""
clear_early() {
  require_function
  local mark
  mark="$(log_mark)"
  CLEAR_RC=0
  quota_pause_clear_if_reset "$repo" >/dev/null 2>&1 || CLEAR_RC=$?
  CLEAR_LOG="$(log_since "$mark")"
}
assert_stands() {
  local label="$1" before="$2"
  clear_early
  [[ "$CLEAR_RC" != 0 ]] || fail "$label: the pause was cleared"
  want "$label: the budget file is unchanged" "$(budget_text)" "$before"
  lacks "$label: no early-clear line" "$CLEAR_LOG" "quota pause cleared early"
}
assert_clears() {
  local label="$1"
  clear_early
  want "$label: the function returns 0" "$CLEAR_RC" 0
  want "$label: paused_until is null" "$(pause_field paused_until)" null
  want "$label: paused_reason is null" "$(pause_field paused_reason)" null
  has "$label: the early clear is logged" "$CLEAR_LOG" "quota pause cleared early"
}

# 1. A window that has reset ends its reserve pause.
if run_case clears_on_reset; then
  CASE=clears_on_reset
  write_mandate 10
  new_repo clears_on_reset
  write_claude "$FRESH_AT" 95 64 43
  real_gate_pause "$CLAUDE_OPUS"
  want "witness: the pause runs to the 5-hour reset" "$(pause_field paused_until)" "$FIVE_HOUR_RESET_EPOCH"
  has "witness: the reason names the window" "$(pause_field paused_reason)" "5-hour"
  write_claude "$FRESH_AT" 10 64 43
  refresh
  want "witness: the new reading is known" "$(jq -r '.families.claude.status' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" known
  assert_clears "reset 5-hour window"
  has "the log names the family" "$CLEAR_LOG" "claude"
  has "the log names the window" "$CLEAR_LOG" "5-hour"
  printf 'ok clears_on_reset\n'
fi

# 2. A window still inside the reserve keeps its pause.
if run_case stands_inside_reserve; then
  CASE=stands_inside_reserve
  write_mandate 10
  new_repo stands_inside_reserve
  write_claude "$FRESH_AT" 95 64 43
  real_gate_pause "$CLAUDE_OPUS"
  before="$(budget_text)"
  write_claude "$FRESH_AT" 92 64 43
  refresh
  want "witness: the reading is known" "$(jq -r '.families.claude.status' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" known
  assert_stands "5-hour still inside the reserve" "$before"
  write_claude "$FRESH_AT" 90 64 43
  refresh
  assert_stands "5-hour exactly at the reserve line" "$before"
  printf 'ok stands_inside_reserve\n'
fi

# 3. No trustworthy reading, no early clear.
if run_case stands_on_unknown; then
  CASE=stands_on_unknown
  write_mandate 10
  new_repo stands_on_unknown
  write_claude "$FRESH_AT" 95 64 43
  real_gate_pause "$CLAUDE_OPUS"
  before="$(budget_text)"
  write_claude "$STALE_AT" 10 10 10
  refresh
  has "witness: the stale reading is unknown" "$(jq -r '.families.claude.reason' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" "snapshot stale"
  assert_stands "stale snapshot" "$before"
  printf '{bad json\n' > "$AI_QUOTA_DIR/claude.json"
  refresh
  has "witness: the malformed reading is unknown" "$(jq -r '.families.claude.reason' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" "snapshot malformed"
  assert_stands "malformed snapshot" "$before"
  rm -f "$AI_QUOTA_DIR/claude.json"
  refresh
  want "witness: the absent reading is unknown" "$(jq -r '.families.claude.reason' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" "snapshot absent"
  assert_stands "absent snapshot" "$before"
  AUTOMETTA_QUOTA_TICK_JSON=""
  write_claude "$FRESH_AT" 10 10 10
  AI_QUOTA_NOW_EPOCH=not-a-clock quota_refresh_tick 2>/dev/null || true
  want "witness: a crashing reader is unknown" "$(jq -r '.families.claude.reason' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" "reader failed"
  assert_stands "reader failed" "$before"
  printf 'ok stands_on_unknown\n'
fi

# 4. The window the reason names is the window that is judged.
if run_case window_matched; then
  CASE=window_matched
  write_mandate 30
  new_repo window_matched
  write_claude "$FRESH_AT" 8 46 90
  real_gate_pause "$CLAUDE_FABLE"
  want "witness: the model window sets the reset" "$(pause_field paused_until)" "$WEEKLY_RESET_EPOCH"
  has "witness: the reason names the model window" "$(pause_field paused_reason)" "Weekly (Fable)"
  has "witness: the reason names the model" "$(pause_field paused_reason)" "$CLAUDE_FABLE"
  before="$(budget_text)"
  write_claude "$FRESH_AT" 8 20 75
  refresh
  assert_stands "Weekly (Fable) still inside while 5-hour and Weekly are outside" "$before"
  write_claude "$FRESH_AT" 8 20 40
  refresh
  assert_clears "Weekly (Fable) outside"

  write_claude "$FRESH_AT" 95 46 40
  real_gate_pause "$CLAUDE_FABLE"
  want "witness: the 5-hour window sets the reset" "$(pause_field paused_until)" "$FIVE_HOUR_RESET_EPOCH"
  has "witness: the reason names the 5-hour window" "$(pause_field paused_reason)" "5-hour"
  before="$(budget_text)"
  write_claude "$FRESH_AT" 95 20 40
  refresh
  assert_stands "5-hour pause while only the weekly windows are outside" "$before"
  write_claude "$FRESH_AT" 10 85 90
  refresh
  assert_clears "5-hour pause once 5-hour is outside, weekly windows being another pause's business"

  write_claude "$FRESH_AT" 8 85 40
  real_gate_pause "$CLAUDE_OPUS"
  has "witness: the Opus pause names the family weekly window" "$(pause_field paused_reason)" "Weekly"
  before="$(budget_text)"
  write_claude "$FRESH_AT" 8 20 95
  refresh
  assert_clears "Opus family Weekly pause is not held by another model's window"
  printf 'ok window_matched\n'
fi

# 5. Only a reserve pause with a readable reason is ever cleared early.
if run_case refusal_untouched; then
  CASE=refusal_untouched
  write_mandate 10
  new_repo refusal_untouched
  write_claude "$FRESH_AT" 10 10 10
  refresh
  want "witness: the reading is known and well outside the reserve" "$(jq -r '.families.claude.status' <<<"$AUTOMETTA_QUOTA_TICK_JSON")" known
  until_epoch="$(( $(date -u +%s) + 3600 ))"
  for reason in \
    "You've hit your session limit · resets 1:10pm" \
    "fixture" \
    "provider limit" \
    "quota reserve: " \
    "quota reserve: claude" \
    "quota reserve: ; resets at 2033-05-18T06:00:00Z" \
    "quota reserve: gemini 5-hour; resets at 2033-05-18T06:00:00Z" \
    "Quota reserve: claude 5-hour; resets at 2033-05-18T06:00:00Z" \
    "paused after quota reserve: claude 5-hour; resets at 2033-05-18T06:00:00Z"; do
    bash -c 'source "$1/scripts/budget.sh"; budget_pause_until "$2" "$3" "$4"' _ "$root" "$repo" "$until_epoch" "$reason" >/dev/null 2>&1
    want "witness: the pause is recorded as written" "$(pause_field paused_reason)" "$reason"
    before="$(budget_text)"
    assert_stands "reason [$reason]" "$before"
    (( "$(pause_field paused_until)" == until_epoch )) || fail "reason [$reason]: the pause time moved"
  done
  printf 'ok refusal_untouched\n'
fi

# Full tick turns. The spawns, the network preflight, the tmux viewer, the
# dashboard write and the state-branch commit are stood in; the quota gate,
# the pause gate and the hold logic are the real ones, and the driver refreshes
# the reading once per fire as the tick's main loop does.
driver="$scratch/driver.sh"
cat >"$driver" <<'DRIVER'
#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# shellcheck source=/dev/null
source "$PAUSE_ROOT/scripts/tick.sh"
set -euo pipefail
quota_write_repo_state() { return 0; }
commit_state_branch() { return 0; }
network_preflight_ok() { return 0; }
ensure_tmux_viewer() { return 0; }
dead_pid() { sleep 0 & local pid=$!; wait "$pid" 2>/dev/null || true; printf '%s' "$pid"; }
spawn_worker_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$PAUSE_MARKS/workers"
  printf '%s\n' "$id" >"$3/$id.txt"
  printf 'Total tokens: 10\n' >"$2/state/logs/$id-worker.log"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:[($id + ".txt")],notes:"fixture worker"}' \
    >"$2/state/envelopes/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)).worker_pid = ($pid | tonumber)' \
    --arg id "$id" --arg pid "$(dead_pid)"
}
spawn_verifier_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$PAUSE_MARKS/verifiers"
  jq -n --arg id "$id" '{stage_id:$id,overall:"PASS",headline:("fixture " + $id),criteria:[]}' \
    >"$2/state/verifiers/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)) |= (.verifier_pid = ($pid | tonumber)
    | .verifier_artefact = ("state/verifiers/" + $id + ".json"))' --arg id "$id" --arg pid "$(dead_pid)"
}
quota_refresh_tick || true
_process_repo_locked "$1" ""
DRIVER

write_card() {
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$1"
    printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>'
    printf '%s\n' '- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>'
    printf '%s\n' '- **Verifier:** Claude Fable 5.1 <claude-fable-5-1@local>'
    printf '%s\n' '- **Dispatch:** serial'
    printf '\n## Deliverables\n\n1. `%s.txt`: the fixture line.\n' "$1"
    printf '\n## Acceptance criteria\n\n1. `%s.txt` exists.\n' "$1"
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$1.md"
}
tick_repo() {
  repo="$scratch/$1/repo"
  export PAUSE_MARKS="$scratch/$1/marks" PAUSE_ROOT="$root" TMPDIR="$scratch/$1/tmp"
  mkdir -p "$repo/stage-cards" "$PAUSE_MARKS" "$TMPDIR" "$AUTOMETTA_HOME/subscribers"
  : >"$PAUSE_MARKS/workers"; : >"$PAUSE_MARKS/verifiers"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  write_card 01-first
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":1000}' \
    >"$repo/state/state.yaml"
  jq -n --arg day "$(date -u +%F)" '{version:1, token_cap_total:100000000, tokens_spent:0, lifetime_tokens_spent:0,
      wall_clock_cap_seconds:100000, wall_clock_elapsed_seconds:0, clock_tick_cap:1000, clock_ticks_used:0,
      idle_ticks_used:0, consecutive_failure_cap:3, consecutive_failures:0, halted:false, window_started_at:$day}' \
    >"$repo/state/budget.json"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/$1.yaml"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/01-first.md" >/dev/null 2>&1 || fail "setup: add-stage refused 01-first"
}
fire() { bash "$driver" "$repo" >>"$PAUSE_MARKS/tick.log" 2>&1 || true; }
workers() { paste -sd' ' - <"$PAUSE_MARKS/workers"; }

# 6. The tick turn after a reset proceeds in the same turn.
if run_case tick_proceeds; then
  CASE=tick_proceeds
  write_mandate 10
  tick_repo tick_proceeds_clears
  write_claude "$FRESH_AT" 95 64 43
  fire
  want "witness: the real tick gate paused the repo" "$(pause_field paused_until)" "$FIVE_HOUR_RESET_EPOCH"
  has "witness: the reason is a reserve reason" "$(pause_field paused_reason)" "$KNOWN_REASON_PREFIX"
  want_none "witness: nothing was dispatched while inside the reserve" "$(workers)"
  write_claude "$FRESH_AT" 10 64 43
  fire
  want "the same turn dispatches the card's worker" "$(workers)" "01-first"
  want "the pause fields are cleared" "$(pause_field paused_until) $(pause_field paused_reason)" "null null"

  tick_repo tick_proceeds_stands
  write_claude "$FRESH_AT" 95 64 43
  fire
  before="$(budget_text)"
  want "witness: the repo is paused" "$(pause_field paused_until)" "$FIVE_HOUR_RESET_EPOCH"
  write_claude "$FRESH_AT" 93 64 43
  fire
  want_none "inside the reserve the tick dispatches nothing" "$(workers)"
  want "inside the reserve the pause stands" "$(pause_field paused_until)" "$FIVE_HOUR_RESET_EPOCH"
  want "inside the reserve the reason stands" "$(pause_field paused_reason)" "$(jq -r '.paused_reason' <<<"$before")"
  printf 'ok tick_proceeds\n'
fi

# 7. An operator hold taken at the pause outlives the early clear.
if run_case hold_survives; then
  CASE=hold_survives
  write_mandate 10
  tick_repo hold_survives
  jq '.operator_hold = {state:"armed", set_at:"2026-12-10T00:00:00Z", at:null, held_at:null, cause:null, pause_reason:null}' \
    "$repo/state/budget.json" >"$repo/state/b.tmp"
  mv "$repo/state/b.tmp" "$repo/state/budget.json"
  write_claude "$FRESH_AT" 95 64 43
  fire
  want "witness: the real pause turned the armed hold into a held one" \
    "$(jq -r '[.operator_hold.state, .operator_hold.cause] | join(" ")' "$repo/state/budget.json")" "held pause"
  want "witness: the pause is recorded" "$(pause_field paused_until)" "$FIVE_HOUR_RESET_EPOCH"
  write_claude "$FRESH_AT" 10 64 43
  refresh
  assert_clears "reset window under a hold"
  want "the hold is still held after the early clear" \
    "$(jq -r '[.operator_hold.state, .operator_hold.cause] | join(" ")' "$repo/state/budget.json")" "held pause"
  fire
  want_none "the tick starts no new worker while held" "$(workers)"
  want "the hold is still held after the tick turn" "$(jq -r '.operator_hold.state' "$repo/state/budget.json")" held
  "$root/bin/autometta" release "$repo" >/dev/null 2>&1 || fail "setup: autometta release failed"
  want "release removes the hold" "$(jq -r '.operator_hold // "none"' "$repo/state/budget.json")" none
  fire
  want "once released the next turn dispatches" "$(workers)" "01-first"
  printf 'ok hold_survives\n'
fi

# 8. The controller's stale-halt verb clears the same pause, and refuses
# (exit 3) when it cannot prove the pause stale.
if run_case stale_halt_verb; then
  CASE=stale_halt_verb
  write_mandate 10
  new_repo stale_halt_verb
  mkdir -p "$repo/state/logs"
  jq '. + {version:1, halted:false, window_started_at:"'"$(date -u +%F)"'"}' "$repo/state/budget.json" >"$repo/state/b.tmp"
  mv "$repo/state/b.tmp" "$repo/state/budget.json"
  stale_halt() {
    local rc=0
    env -u AUTOMETTA_QUOTA_TICK_JSON bash "$root/scripts/phat-controller.sh" stale-halt "$repo" >/dev/null 2>&1 || rc=$?
    printf '%s' "$rc"
  }
  write_claude "$FRESH_AT" 95 64 43
  real_gate_pause "$CLAUDE_OPUS"
  before="$(budget_text)"
  write_claude "$FRESH_AT" 94 64 43
  want "inside the reserve stale-halt refuses" "$(stale_halt)" 3
  want "inside the reserve the pause stands" "$(budget_text)" "$before"
  write_claude "$STALE_AT" 10 10 10
  want "an unknown reading stale-halt refuses" "$(stale_halt)" 3
  want "an unknown reading the pause stands" "$(budget_text)" "$before"
  printf '{bad json\n' > "$AI_QUOTA_DIR/claude.json"
  want "a malformed reading stale-halt refuses" "$(stale_halt)" 3
  want "a malformed reading the pause stands" "$(budget_text)" "$before"
  write_claude "$FRESH_AT" 10 10 10
  until_epoch="$(( $(date -u +%s) + 3600 ))"
  bash -c 'source "$1/scripts/budget.sh"; budget_pause_until "$2" "$3" "$4"' _ "$root" "$repo" "$until_epoch" \
    "You've hit your session limit · resets 1:10pm" >/dev/null 2>&1
  before_refusal="$(budget_text)"
  want "a provider refusal pause stale-halt refuses" "$(stale_halt)" 3
  want "a provider refusal pause stands" "$(budget_text)" "$before_refusal"
  write_claude "$FRESH_AT" 95 64 43
  real_gate_pause "$CLAUDE_OPUS"
  write_claude "$FRESH_AT" 10 64 43
  want "outside the reserve stale-halt clears and exits 0" "$(stale_halt)" 0
  want "outside the reserve paused_until is null" "$(pause_field paused_until)" null
  want "outside the reserve paused_reason is null" "$(pause_field paused_reason)" null
  printf 'ok stale_halt_verb\n'
fi

# 9. Regression guard: a pause whose time has passed clears as it always did,
# whatever its reason, and a standing pause is still reported as standing.
if run_case elapsed_unchanged; then
  CASE=elapsed_unchanged
  new_repo elapsed_unchanged
  for reason in "quota reserve: claude 5-hour; resets at 2033-05-18T06:00:00Z" "You've hit your session limit · resets 1:10pm" "fixture"; do
    jq --argjson until "$(( $(date -u +%s) - 100 ))" --arg reason "$reason" \
      '.paused_until = $until | .paused_reason = $reason' "$repo/state/budget.json" >"$repo/state/b.tmp"
    mv "$repo/state/b.tmp" "$repo/state/budget.json"
    rc=0
    bash -c 'source "$1/scripts/budget.sh"; budget_pause_active "$2"' _ "$root" "$repo" >/dev/null 2>&1 || rc=$?
    want "elapsed pause [$reason] reports no active pause" "$rc" 1
    want "elapsed pause [$reason] clears paused_until" "$(pause_field paused_until)" null
    want "elapsed pause [$reason] clears paused_reason" "$(pause_field paused_reason)" null
    jq --argjson until "$(( $(date -u +%s) + 3600 ))" --arg reason "$reason" \
      '.paused_until = $until | .paused_reason = $reason' "$repo/state/budget.json" >"$repo/state/b.tmp"
    mv "$repo/state/b.tmp" "$repo/state/budget.json"
    before="$(budget_text)"
    rc=0
    bash -c 'source "$1/scripts/budget.sh"; budget_pause_active "$2"' _ "$root" "$repo" >/dev/null 2>&1 || rc=$?
    want "future pause [$reason] is active" "$rc" 0
    want "future pause [$reason] is untouched by the check" "$(budget_text)" "$before"
  done
  printf 'ok elapsed_unchanged\n'
fi

# 10. The operator documentation says a reserve pause ends early.
if run_case docs; then
  CASE=docs
  for doc in docs/tick-loop.md skills/yolo/SKILL.md; do
    text="$(tr '\n' ' ' < "$root/$doc" | tr -s ' ' | tr '[:upper:]' '[:lower:]')"
    found="$(printf '%s' "$text" | LC_ALL=C grep -oE '.{0,240}(cleared early|ends early).{0,240}' | grep -F 'reserve' || true)"
    [[ -n "$found" ]] || fail "$doc does not say a reserve pause is cleared early or ends early"
  done
  printf 'ok docs\n'
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 260-reserve-pause-ends-when-the-window-resets\n'
