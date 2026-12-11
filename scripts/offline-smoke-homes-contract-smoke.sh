#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { echo "FAIL: 240a-offline-smoke-homes: $*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/240a-offline-smoke-homes.md

mkdir -p "$scratch/outer"
export AUTOMETTA_HOME="$scratch/outer" PHAT_CONTROLLER_HOME="$scratch/outer"
export AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
case "${1:-all}" in all|homes|tickers) ;; *) fail "unknown case $1";; esac
if [[ "${1:-all}" != tickers ]]; then
  cases=(home-pipeline-pair home-envelope-migration home-budget-cap home-idle-tick home-landing-dispatch home-state-branch)
  bash "$root/scripts/hermetic-smokes-contract-smoke.sh" "${cases[@]}" >"$scratch/probe" 2>&1 ||
    fail "$(tail -1 "$scratch/probe")"
  for case_name in "${cases[@]}"; do
    grep -Fxq "PASS: $case_name" "$scratch/probe" || fail "$case_name did not run"
  done
fi
if [[ "${1:-all}" != homes ]]; then
  for script in repo-ticker ticker-fit; do
    bash "$root/scripts/$script-smoke.sh" >"$scratch/$script" 2>&1 ||
      fail "$script: $(grep -im1 -E 'FAIL|not ok' "$scratch/$script" || tail -1 "$scratch/$script")"
  done
fi
[[ -z "$(ls -A "$scratch/outer")" ]] || fail 'smokes wrote into the caller controller home'

# AUTOMETTA-CONTRACT-END
echo "PASS: 240a-offline-smoke-homes"
