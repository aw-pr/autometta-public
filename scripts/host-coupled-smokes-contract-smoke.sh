#!/usr/bin/env bash
# Frozen contract test for stage card 415: four regression smokes pass whatever
# quota reading and credential references the caller has. Offline, no dispatch.
# Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/415-host-coupled-smokes.md
fail() { echo "FAIL: 415-host-coupled-smokes: $*" >&2; exit 1; }
targets=(effort-flags state-writable local-route verifier-route-matrix)

# What each smoke asserts at the base: the count and the SHA-256 of its PASS
# lines. The agent-whoami line depends on a tool outside the repo.
expected() {
  case "$1" in
    effort-flags) echo "26 0b2fe64d2d0094965af7b5c289313d818f06c0985cb2ed6af000f65ebb576234" ;;
    state-writable) echo "9 de595ac5c01a65afae26bbabdeb2a63a5a8d31256b29aeaa16a5e0f91c4c48d8" ;;
    local-route) echo "38 63c2d171b1c7c14243b18e067aff97dc562d373e1634b000aeb637208aa612c9" ;;
    verifier-route-matrix) echo "14 6c1149445da1bb26b1cb5b49327e605d986f35e3d18fc03509e9403148576791" ;;
  esac
}

# A copy of the tree whose spawn scripts first report the environment the
# smoke gave them. A smoke that would read live has it switched off here.
prepare() {
  tree="$scratch/tree"
  [[ ! -d "$tree" ]] || return 0
  mkdir "$tree"
  cp -R "$root/scripts" "$root/templates" "$root/schemas" "$root/op-refs.sh" "$tree/"
  cat >"$scratch/observe" <<'PROBE'
if [[ "${1:-}" != --* ]]; then
  echo "${0##*/}" >>"$WITNESS/spawns"
  [[ "${AI_QUOTA_DIR:-}" != "$CALLER_QUOTA" ]] || echo "the caller's quota directory reaches ${0##*/}" >>"$WITNESS/errors"
  [[ "${AUTOMETTA_CODEX_LIVE_READ:-}/${AUTOMETTA_CLAUDE_LIVE_READ:-}" == 0/0 ]] || echo "live quota reads are on in ${0##*/}" >>"$WITNESS/errors"
  [[ -z "${AUTOMETTA_CODEX_ADMIT_PERCENT:-}${AUTOMETTA_CODEX_QUOTA_POLICY:-}${AUTOMETTA_IGNORE_PACE:-}${AUTOMETTA_RESERVE_GATED:-}${AI_QUOTA_NOW_EPOCH:-}${AI_QUOTA_STALE_SECONDS:-}" ]] ||
    echo "a quota gate override reaches ${0##*/}" >>"$WITNESS/errors"
  [[ -z "${AUTOMETTA_IGNORE_RESERVE:-}" || "$TARGET" == effort-flags ]] || echo "a reserve override reaches ${0##*/}" >>"$WITNESS/errors"
fi
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
PROBE
  local spawn
  for spawn in spawn-worker spawn-verifier; do
    { head -1 "$root/scripts/$spawn.sh"; cat "$scratch/observe"; tail -n +2 "$root/scripts/$spawn.sh"; } >"$tree/scripts/$spawn.sh"
  done
}

# snapshot DIR PERCENT: a current reading for both families.
snapshot() {
  local family
  for family in claude codex; do
    jq -nc --argjson used "$2" 'now as $at | {source: "caller", fetched_at: ($at | todate), windows: [
      {key: "five_hour", label: "5-hour", utilization: $used, resets_at: (($at + 9000) | todate)},
      {key: "seven_day", label: "Weekly", utilization: $used, resets_at: (($at + 300000) | todate)}]}' >"$1/$family.json"
  done
}

run_smoke() {
  local target="$1" caller="$2" dir="$scratch/$1-$2" rc=0 passes
  prepare
  mkdir -p "$dir/home" "$dir/quota" "$dir/config/autometta" "$dir/controller" "$dir/tmp"
  case "$caller" in
    fresh) ;;
    exhausted) snapshot "$dir/quota" 100 ;;
    refs) snapshot "$dir/quota" 1
      printf 'OP_REF_CLAUDE_CODE_OAUTH_TOKEN=op://YOUR_VAULT/claude-code-oauth-token/credential\n' >"$dir/config/autometta/op-refs.local.sh" ;;
  esac
  ( cd "$dir/quota" && find . -type f -exec cksum {} + | sort ) >"$dir/before"
  # The environment card-test gives a Check, plus the observer's own names.
  env -i PATH="$PATH" HOME="$dir/home" XDG_CONFIG_HOME="$dir/config" TMPDIR="$dir/tmp" \
    GIT_CONFIG_GLOBAL="$dir/home/.gitconfig" AUTOMETTA_HOME="$dir/controller" PHAT_CONTROLLER_HOME="$dir/controller" \
    AI_QUOTA_DIR="$dir/quota" AUTOMETTA_CODEX_LIVE_READ=caller AUTOMETTA_CLAUDE_LIVE_READ=caller \
    WITNESS="$dir" CALLER_QUOTA="$dir/quota" TARGET="$target" \
    bash "$tree/scripts/$target-smoke.sh" >"$dir/log" 2>&1 </dev/null || rc=$?
  (( rc == 0 )) || fail "$caller: $target-smoke.sh exits $rc: $(grep -m1 'FAIL: ' "$dir/log" | sed 's/^ *//' || true)"
  passes="$(grep 'PASS: ' "$dir/log" | grep -v agent-whoami | sed 's/^ *//')"
  [[ "$(wc -l <<<"$passes" | tr -d ' ') $(shasum -a 256 <<<"$passes" | cut -d' ' -f1)" == "$(expected "$target")" ]] ||
    fail "$caller: $target-smoke.sh no longer makes the assertions it made at the base"
  if [[ "$target" != verifier-route-matrix ]]; then
    grep -Fxq spawn-worker.sh "$dir/spawns" || fail "$caller: $target-smoke.sh started no worker"
    [[ ! -s "$dir/errors" ]] || fail "$caller: $target-smoke.sh: $(sort -u "$dir/errors" | head -1)"
  fi
  [[ "$(cd "$dir/quota" && find . -type f -exec cksum {} + | sort)" == "$(cat "$dir/before")" ]] || fail "$caller: $target-smoke.sh wrote the caller's quota directory"
}

case_fresh() { local t; for t in "${targets[@]}"; do run_smoke "$t" fresh; done; }
case_exhausted() { local t; for t in effort-flags state-writable local-route; do run_smoke "$t" exhausted; done; }
case_refs() { run_smoke verifier-route-matrix refs; }

# The one reserve override at the base stays in capture_dispatch, and no other joins it.
case_override() {
  local t found
  for t in "${targets[@]}"; do
    found="$(awk '/^[a-z_]+\(\) *\{/ { fn = $1 } /AUTOMETTA_IGNORE_RESERVE/ { print fn } /^\}/ { fn = "top level" }' "$root/scripts/$t-smoke.sh" | paste -sd, -)"
    if [[ "$t" == effort-flags ]]; then
      [[ "$found" == 'capture_dispatch()' ]] || fail "override: effort-flags-smoke.sh sets the reserve override in: ${found:-no place}"
    else
      [[ -z "$found" ]] || fail "override: $t-smoke.sh sets the reserve override in: $found"
    fi
  done
}

cases=(override fresh exhausted refs)
if (( $# > 0 )); then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "no such case: $1"
  cases=("$1")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 415-host-coupled-smokes (${cases[*]})"
