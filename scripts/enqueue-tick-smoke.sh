#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
fail() { printf 'FAIL: 196-wake-tick-on-enqueue: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/196-wake-tick-on-enqueue.md
export HOME="$fixture/home" AUTOMETTA_HOME="$fixture/control" AUTOMETTA_ROOT="$root"
export AUTOMETTA_LAUNCHAGENT_BIN="$root/bin/autometta"
repo="$fixture/subscriber"
mkdir -p "$fixture/bin" "$AUTOMETTA_HOME/subscribers" "$repo/state" "$repo/stage-cards" "$HOME"
for tool in launchctl crontab; do
  printf '#!/bin/sh\nexit 0\n' > "$fixture/bin/$tool"
  chmod +x "$fixture/bin/$tool"
done
export PATH="$fixture/bin:$PATH"
printf 'repo_path: "%s"\nenabled: true\n' "$repo" > "$AUTOMETTA_HOME/subscribers/subscriber.yaml"
printf 'stages: []\n' > "$repo/state/state.yaml"
for stage in 01-first 02-burst 03-mid-pass 04-disabled; do
  printf '%s\n' '- **Dispatch:** serial' '- **Worker:** fixture worker' '- **Verifier:** fixture verifier' > "$repo/stage-cards/$stage.md"
done
enqueue() { "$root/bin/autometta" add-stage "$repo" "$repo/stage-cards/$1.md"; }
"$root/bin/autometta" install-launchagent >/dev/null
plist="$HOME/Library/LaunchAgents/com.autometta.tick.fleet.plist"
queue="$(/usr/libexec/PlistBuddy -c 'Print :QueueDirectories:0' "$plist")" || fail 'fleet job needs a request directory'
[[ "$queue" == "$AUTOMETTA_HOME/"* && -d "$queue" ]] || fail 'controller request directory missing'
[[ "$(/usr/libexec/PlistBuddy -c 'Print :StartInterval' "$plist")" == 300 ]] || fail 'heartbeat interval changed'
count_requests() { find "$queue" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' '; }
[[ "$(count_requests)" == 0 ]] || fail 'fresh host requested a tick'
enqueue 01-first
enqueue 02-burst
[[ "$(count_requests)" == 1 ]] || fail 'two admissions must leave one outstanding request'
# Run the real tick entry point with host operations isolated. Insert another
# real admission after consumption to simulate a card arriving during a scan.
fire() (
  source "$root/scripts/tick.sh"
  quota_refresh_tick() { AUTOMETTA_QUOTA_TICK_JSON='{"families":{"claude":{"status":"unknown"}}}'; }
  quota_log_tick_readings() { :; }
  reap_idle_dash_sessions() { :; }
  process_repo() {
    [[ "$(count_requests)" == 0 ]] || fail 'request still pending during scan'
    touch "$fixture/visited"
    if [[ -f "$fixture/inject" ]]; then enqueue 03-mid-pass; fi
  }
  main
)
touch "$fixture/inject"
fire
[[ -f "$fixture/visited" && "$(count_requests)" == 1 ]] || fail 'mid-pass admission must survive'
rm "$fixture/inject" "$fixture/visited"
fire
[[ -f "$fixture/visited" && "$(count_requests)" == 0 ]] || fail 'follow-up did not drain'
enqueue 03-mid-pass
if enqueue 05-missing; then fail 'invalid card admitted'; fi
[[ "$(count_requests)" == 0 ]] || fail 'duplicate or rejected admission woke fleet'
printf 'repo_path: "%s"\nenabled: false\n' "$repo" > "$AUTOMETTA_HOME/subscribers/subscriber.yaml"
enqueue 04-disabled
[[ "$(count_requests)" == 0 ]] || fail 'disabled subscriber woke fleet'
[[ "$(yq -r '.stages | length' "$repo/state/state.yaml")" == 4 ]] || fail 'queue lost or duplicated stages'
# AUTOMETTA-CONTRACT-END
printf 'PASS enqueue-tick-smoke\n'
