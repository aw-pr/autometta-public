#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { echo "FAIL: 292-smoke-isolation: $*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/292-smoke-isolation.md
mode="${1:-isolation}"
case "$mode" in quota) mode=isolation;; isolation|regression) ;; *) fail "unknown case $mode";; esac
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
unset AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_IGNORE_RESERVE AUTOMETTA_IGNORE_PACE
export HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/config" AUTOMETTA_ROOT="$PWD"
export AUTOMETTA_CODEX_SESSIONS="$scratch/sessions"
mkdir -p "$HOME" "$AUTOMETTA_CODEX_SESSIONS"
# Observe the actual spawn boundary before the smoke's EXIT trap removes its fixtures.
cat >"$scratch/observe" <<'PROBE'
case "${0##*/}" in
  spawn-worker.sh|spawn-verifier.sh|spawn-verifier-panel.sh)
    set -o pipefail
    echo "${0##*/}" >>"$witness/roles"
    if [[ "$AUTOMETTA_HOME" != "${2%/repo}/"* || "$PHAT_CONTROLLER_HOME" != "$AUTOMETTA_HOME" ]]; then
      echo 'inherited or split controller home' >>"$witness/errors"
    fi
    if [[ "$target" == claude-chrome && "${0##*/}" == spawn-worker.sh ]]; then
      if [[ "$AI_QUOTA_DIR" != "${2%/repo}/"* || ! -s "$AI_QUOTA_DIR/claude.json" ]] ||
         ! python3 "$AUTOMETTA_ROOT/scripts/quota-window.py" claude | jq -e '.status == "known" and (.windows | length > 0)' >/dev/null; then
        echo 'missing private fresh Claude snapshot' >>"$witness/errors"
      fi
    fi
    ;;
esac
PROBE
cp -R scripts templates schemas op-refs.sh "$scratch/"
for spawn in spawn-worker spawn-verifier spawn-verifier-panel; do
  { head -1 "scripts/$spawn.sh"; cat "$scratch/observe"; tail -n +2 "scripts/$spawn.sh"; } >"$scratch/scripts/$spawn.sh"
done
targets=(effort-flags mcp-isolation state-writable claude-chrome)
if [[ ${1:-} == quota ]]; then targets=(claude-chrome); fi
for target in "${targets[@]}"; do
  export target witness="$scratch/$target"
  export TMPDIR="$witness/tmp" AI_QUOTA_DIR="$witness/quota"
  export AUTOMETTA_HOME="$witness/current" PHAT_CONTROLLER_HOME="$witness/legacy"
  mkdir -p "$TMPDIR" "$AI_QUOTA_DIR" "$AUTOMETTA_HOME" "$PHAT_CONTROLLER_HOME"
  for family in claude codex; do
    stamp="$(date -u +%FT%TZ)"
    if [[ "$mode/$target/$family" == isolation/claude-chrome/claude ]]; then stamp=2001-01-01T00:00:00Z; fi
    jq -nc --arg family "$family" --arg at "$stamp" '{source:"fixture",fetched_at:$at,windows:[
      {key:"five_hour",label:"5-hour",utilization:1,resets_at:((now+86400)|todate)},{key:"seven_day",label:"Weekly",utilization:1,resets_at:((now+86400)|todate)}]} | if $family == "codex" then .windows[0].key="primary" | .windows[1].key="secondary" else . end' >"$AI_QUOTA_DIR/$family.json"
  done
  rc=0
  bash "$scratch/scripts/$target-smoke.sh" >"$witness/log" 2>&1 || rc=$?
  for role in worker verifier; do
    grep -Fxq "spawn-$role.sh" "$witness/roles" || fail "$target: no $role witness"
  done
  if [[ "$mode" == isolation ]]; then
    [[ ! -s "$witness/errors" ]] || fail "$target: $(sort -u "$witness/errors" | paste -sd, -)"
    [[ -z "$(ls -A "$AUTOMETTA_HOME")$(ls -A "$PHAT_CONTROLLER_HOME")" ]] || fail "$target: caller home changed"
  fi
  [[ $rc == 0 ]] && grep -Eq "^$target-smoke: (PASS|all assertions passed)$" "$witness/log" ||
    fail "$target: exit $rc, $(grep -m1 'FAIL' "$witness/log" || tail -1 "$witness/log")"
done
# AUTOMETTA-CONTRACT-END
echo "PASS: 292-smoke-isolation $mode"
