#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixture="$(mktemp -d)"
live_pid=""
cleanup() {
  [[ -z "$live_pid" ]] || kill "$live_pid" 2>/dev/null || true
  rm -rf "$fixture"
}
trap cleanup EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/250-status-live-agents-when-off.md
fail() {
  printf 'FAIL: 250-status-live-agents-when-off: %s\n' "$1" >&2
  exit 1
}

controller="$fixture/controller"
bin_dir="$fixture/bin"
mkdir -p "$controller/subscribers" "$controller/log" "$bin_dir" "$fixture/home/Library/LaunchAgents"
printf '#!/usr/bin/env bash\nexit 0\n' > "$bin_dir/launchctl"
chmod +x "$bin_dir/launchctl"

make_repo() {
  local name="$1" enabled="$2"
  mkdir -p "$fixture/$name/state/active-agents"
  printf 'current_stage: null\nstages: []\n' > "$fixture/$name/state/state.yaml"
  printf '{"version":1,"halted":false,"consecutive_failures":0}\n' > "$fixture/$name/state/budget.json"
  printf 'enabled: %s\nrepo_path: %s\n' "$enabled" "$fixture/$name" > "$controller/subscribers/$name.yaml"
}

register() {
  local repo="$1" pid="$2" role="$3" family="$4" stage="$5"
  printf '{"agent_id":"%s-1","pid":%s,"role":"%s","family":"%s","identity":"Fixture <fixture@local>","card_path":"stage-cards/%s.md","log_path":"state/logs/%s-%s.log","budget_seconds":3600,"started_at":"2026-12-08T10:00:00Z","working_dir":"%s"}\n' \
    "$pid" "$pid" "$role" "$family" "$stage" "$stage" "$role" "$fixture/$repo" \
    > "$fixture/$repo/state/active-agents/$pid.json"
}

run_status() {
  env HOME="$fixture/home" AUTOMETTA_HOME="$controller" PATH="$bin_dir:$PATH" \
    AUTOMETTA_TICKER_COLUMNS="$1" "$script_dir/status.sh"
}

row_for() {
  printf '%s\n' "$1" | awk -v name="$2" '$1 == name { print; exit }'
}

sleep 300 &
live_pid=$!
disown "$live_pid"
bash -c 'exit 0' &
dead_pid=$!
wait "$dead_pid" 2>/dev/null || true
kill -0 "$dead_pid" 2>/dev/null && fail "fixture dead pid $dead_pid is alive"
kill -0 "$live_pid" 2>/dev/null || fail "fixture live pid $live_pid is not alive"

make_repo offlive false
register offlive "$live_pid" verifier codex 72-viewer-thing
register offlive "$dead_pid" worker claude 71-old-thing
make_repo offquiet false
make_repo offstale false
register offstale "$dead_pid" worker claude 70-gone

wide="$(run_status 120)"

live_row="$(row_for "$wide" offlive)"
[[ -n "$live_row" ]] || fail "wide: no table row for the off repo with a live agent"
[[ "$live_row" == *" off "* ]] || fail "wide: off repo row no longer says off: $live_row"
[[ "$live_row" == *"in-flight"* ]] || fail "wide: off repo with a live agent reads as idle: $live_row"

in_flight_lines="$(printf '%s\n' "$wide" | grep -F '  in flight:' || true)"
[[ -n "$in_flight_lines" ]] || fail "wide: no '  in flight:' line for the live agent"
live_line="$(printf '%s\n' "$in_flight_lines" | grep -w -F "$live_pid" || true)"
[[ -n "$live_line" ]] || fail "wide: live pid $live_pid not listed: $in_flight_lines"
for want in verifier codex 72-viewer-thing; do
  [[ "$live_line" == *"$want"* ]] || fail "wide: in-flight line lacks $want: $live_line"
done
after_row="$(printf '%s\n' "$wide" | awk -v name=offlive '$1 == name { found=1; next } found && /^[^ ]/ { exit } found { print }')"
[[ "$after_row" == *"in flight:"*"$live_pid"* ]] || fail "wide: in-flight line is not under the off repo's row"
printf '%s\n' "$in_flight_lines" | grep -q -w "$dead_pid" && fail "wide: dead pid $dead_pid listed as in flight"

quiet_row="$(row_for "$wide" offquiet)"
[[ "$quiet_row" =~ ^offquiet\ +off\ +-\ +-\ +-\ +-$ ]] || fail "wide: off repo without agents changed: $quiet_row"
stale_row="$(row_for "$wide" offstale)"
[[ "$stale_row" =~ ^offstale\ +off\ +-\ +-\ +-\ +-$ ]] || fail "wide: off repo with only a dead registration reads as in flight: $stale_row"
[[ "$(printf '%s\n' "$in_flight_lines" | wc -l | tr -d ' ')" == 1 ]] || fail "wide: expected exactly one in-flight line, got: $in_flight_lines"

narrow="$(run_status 60)"
narrow_flight="$(printf '%s\n' "$narrow" | grep -F '  in flight:' || true)"
[[ "$narrow_flight" == *"$live_pid"* ]] || fail "narrow: live pid not listed in compact layout"
narrow_row="$(printf '%s\n' "$narrow" | awk '$1 == "offlive" { getline; print; exit }')"
[[ "$narrow_row" == *"in-flight"* ]] || fail "narrow: compact status line for the off repo reads as idle: $narrow_row"
# AUTOMETTA-CONTRACT-END

printf 'PASS: 250-status-live-agents-when-off\n'
