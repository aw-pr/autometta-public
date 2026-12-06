#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/237-repair-role-exit-wake.md
tmp="$(mktemp -d)"
pids=()
cleanup() {
  for pid in "${pids[@]+"${pids[@]}"}"; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$tmp"
}
trap cleanup EXIT
fail() { echo "FAIL: 237-repair-role-exit-wake: $*" >&2; exit 1; }
export HOME="$tmp/home" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller" AUTOMETTA_ROOT="$root"
export AUTOMETTA_NOTIFY=0 AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
repo="$tmp/repo"
queue="$AUTOMETTA_HOME/tick-requests"
stage=01-repair
yaml="$repo/state/state.yaml"
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$repo/state" "$repo/stage-cards"
mkdir -m 0700 "$queue"
subscriber="$AUTOMETTA_HOME/subscribers/fixture.yaml"
printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$subscriber"
card="$repo/stage-cards/$stage.md"
printf '# Repair fixture\n' >"$card"
# Like the verifier wake fixture, exercise real registration and real process exit.
role_exit() {
  local role="$1" control="$2" i pid
  sleep 30 & pid=$!
  pids=("$pid")
  jq -n --arg stage "$stage" --arg field "${role}_pid" --argjson pid "$pid" '
    {current_stage:null, stages:[{id:$stage,status:"verifier_failed",($field):$pid,
       fixer_round:1,referee_round:1,fix_loop:{state:"open"}}]}' >"$yaml"
  "$root/scripts/register-agent.sh" "$repo" "$pid" "$role" codex Fixture "$card" /dev/null 10 "$repo" >/dev/null
  sleep 0.3
  if [[ "$control" == stale ]]; then
    yq -i "del(.stages[0].${role}_pid)" "$yaml"
  fi
  cp "$yaml" "$tmp/before"
  if [[ "$control" != duplicate ]]; then
    [[ ! -e "$queue/pending" ]] || fail "$role: requested while process was alive"
  fi
  kill "$pid"
  wait "$pid" 2>/dev/null || true
  pids=()
  if [[ "$control" == current ]]; then
    for ((i=0;i<40;i++)); do [[ ! -d "$queue/pending" ]] || break; sleep 0.1; done
    [[ -d "$queue/pending" ]] || fail "$role: current registered process exited without requesting a tick"
  else
    sleep 0.5
  fi
  cmp -s "$yaml" "$tmp/before" || fail "$role: observer changed stage state"
  case "$control" in
    current|duplicate) [[ "$(ls -A "$queue")" == pending ]] || fail "$role: requests did not coalesce" ;;
    *) [[ -z "$(ls -A "$queue")" ]] || fail "$role: $control exit requested a tick" ;;
  esac
}
[[ "$(uname -s)" == Darwin ]] || fail 'setup: macOS process-exit observer required'
for role in fixer referee; do
  role_exit "$role" current
  role_exit "$role" duplicate
  rmdir "$queue/pending"
  role_exit "$role" stale
  sed -i.bak 's/enabled: true/enabled: false/' "$subscriber"
  role_exit "$role" disabled
  mv "$subscriber.bak" "$subscriber"
done
# AUTOMETTA-CONTRACT-END
echo 'PASS repair role exit wake'
