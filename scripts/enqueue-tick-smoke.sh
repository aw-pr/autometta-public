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

printf 'repo_path: "%s"\nenabled: true\n' "$repo" > "$AUTOMETTA_HOME/subscribers/subscriber.yaml"
for stage in 06-concurrent 07-concurrent 08-controller 09-signal-failed 10-unsafe-dir 11-other-controller 12-timer-only; do
  cp "$repo/stage-cards/01-first.md" "$repo/stage-cards/$stage.md"
done

mkdir "$repo/state/.tick.lock"
printf '2147483647\n' > "$repo/state/.tick.lock/pid"
enqueue 06-concurrent &
first_pid=$!
enqueue 07-concurrent &
second_pid=$!
first_rc=0
second_rc=0
wait "$first_pid" || first_rc=$?
wait "$second_pid" || second_rc=$?
(( first_rc == 0 || second_rc == 0 )) || fail 'both simultaneous admissions failed'
if (( first_rc != 0 )); then enqueue 06-concurrent; fi
if (( second_rc != 0 )); then enqueue 07-concurrent; fi
[[ "$(yq -r '.stages | length' "$repo/state/state.yaml")" == 6 ]] || fail 'simultaneous admission lost a row'
[[ "$(count_requests)" == 1 ]] || fail 'simultaneous admissions left extra requests'
fire

printf 'missing dispatch metadata\n' > "$repo/stage-cards/13-invalid.md"
if enqueue 13-invalid; then fail 'invalid metadata admitted'; fi
[[ ! -e "$repo/state/.tick.lock" && "$(count_requests)" == 0 ]] ||
  fail 'invalid metadata left a repository lock or request'

queue_card() { "$root/scripts/phat-controller.sh" queue-card "$repo" "$repo/stage-cards/$1.md"; }
mkdir "$repo/state/.tick.lock"
printf '%s\n' "$$" > "$repo/state/.tick.lock/pid"
if queue_card 08-controller; then fail 'queue-card bypassed the live lock'; fi
[[ "$(count_requests)" == 0 ]] || fail 'held admission requested a tick'
rm "$repo/state/.tick.lock/pid"
rmdir "$repo/state/.tick.lock"
queue_card 08-controller
[[ ! -e "$repo/state/.tick.lock" && "$(count_requests)" == 1 ]] || fail 'queue-card did not release and request a tick'
fire
queue_card 08-controller
[[ "$(count_requests)" == 0 ]] || fail 'duplicate queue-card admission requested a tick'

same_name="$fixture/elsewhere/${repo##*/}"
mkdir -p "$same_name/state"
printf 'stages: []\n' > "$same_name/state/state.yaml"
"$root/bin/autometta" add-stage "$same_name" "$repo/stage-cards/01-first.md"
[[ "$(count_requests)" == 0 ]] || fail 'same-basename unregistered repo requested a tick'

mkdir -p "$fixture/other-control"
mkdir -m 0700 "$fixture/other-control/tick-requests"
AUTOMETTA_HOME="$fixture/other-control" enqueue 11-other-controller
[[ "$(count_requests)" == 0 && ! -e "$fixture/other-control/tick-requests/pending" ]] ||
  fail 'another controller requested a tick'

touch "$queue/.stray"
fire
[[ "$(count_requests)" == 0 ]] || fail 'stray entry remained in the watched directory'
mkdir "$queue/unremovable"
touch "$queue/unremovable/entry"
rm -f "$fixture/visited"
fire
fire
[[ ! -e "$fixture/visited" ]] || fail 'failed consumption allowed repeated work scans'
rm -r "$queue/unremovable"

touch "$queue/pending"
diagnostic="$(enqueue 09-signal-failed 2>&1)" || fail 'failed signal rejected the admission'
[[ "$diagnostic" == *"could not request a fleet tick"* ]] || fail 'failed signal went unreported'
fire
[[ "$(count_requests)" == 0 ]] || fail 'failed signal left a persistent request'

rmdir "$queue"
ln -s "$fixture/other-control/tick-requests" "$queue"
diagnostic="$(enqueue 10-unsafe-dir 2>&1)" || fail 'unsafe directory rejected the admission'
[[ "$diagnostic" == *"could not request a fleet tick"* && ! -e "$fixture/other-control/tick-requests/pending" ]] ||
  fail 'unsafe request directory was used'
rm "$queue"
enqueue 12-timer-only
[[ ! -e "$queue" ]] || fail 'timer-only admission created a watch directory'

# The real gate runs inside the normal scanner with host operations stubbed.
# A missing budget file must still refuse dispatch from a timer-only scan.
gate_log="$fixture/gate.log"
(
  source "$root/scripts/tick.sh"
  quota_refresh_tick() { export AUTOMETTA_QUOTA_TICK_JSON='{"families":{"claude":{"status":"unknown"}}}'; }
  quota_log_tick_readings() { :; }
  reap_idle_dash_sessions() { :; }
  process_repo() { _process_repo_locked "$@"; }
  dispatch_pending_stage_if_available() { fail 'timer-only scan bypassed the budget gate'; }
  main
) > "$gate_log" 2>&1
grep -q 'budget-integrity: .*dispatch refused' "$gate_log" || fail 'timer-only scan did not reach the budget gate'
if grep -q 'FAIL:' "$gate_log"; then cat "$gate_log" >&2; exit 1; fi
[[ "$(yq -r '.stages | map(select(.status == "pending")) | length' "$repo/state/state.yaml")" == 11 ]] ||
  fail 'queue lost or dispatched a stage during the supplemental checks'

printf 'PASS enqueue-tick-smoke\n'
