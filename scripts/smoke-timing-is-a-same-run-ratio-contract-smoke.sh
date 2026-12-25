#!/usr/bin/env bash
# smoke-timing-is-a-same-run-ratio-contract-smoke.sh [case]: the tick cost
# smoke judges the shared tick against the same tick, timed in the same run,
# with build-check sharing off. With no argument every case runs, one at a
# time, in about four minutes. Offline.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$scratch/config" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$XDG_CONFIG_HOME"
fail() { printf 'FAIL: 357: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/357-smoke-timing-is-a-same-run-ratio.md
only="${1:-}"
case "$only" in ''|frozen-block|grown-tick|sharing-lost|sharing-saves-nothing) ;; *) fail "unknown case $only" ;; esac
want() { [[ -z "$only" || "$only" == "$1" ]]; }

# anchor <file> <text>: the planted trees meet the tick only at these names. A
# change to scripts/tick.sh that renames one stops here, not in a case.
anchor() {
  grep -Fq -- "$2" "$root/scripts/$1" \
    || fail "setup: anchor moved, not a candidate fault: scripts/$1 no longer has $2"
}

# plant: a private tree. The smoke under test runs from it, so it times this
# tree's tick. Standard input goes in front of heartbeat.sh, which the tick
# runs once per subscriber, and once per build check with --build-check-json.
plant() {
  anchor tick.sh 'heartbeat.sh" --build-check-json'
  anchor tick.sh 'AUTOMETTA_BUILD_CHECK_JSON='
  rm -rf "$scratch/tree"
  mkdir "$scratch/tree"
  cp -R "$root/scripts" "$root/templates" "$root/bin" "$scratch/tree/"
  mv "$scratch/tree/scripts/heartbeat.sh" "$scratch/tree/scripts/heartbeat-real.sh"
  { cat; printf '%s\n' 'exec "$(dirname "$0")/heartbeat-real.sh" "$@"'; } >"$scratch/tree/scripts/heartbeat.sh"
  chmod +x "$scratch/tree/scripts/heartbeat.sh"
}

# time_it [name=value ...]: run the smoke in the private tree.
time_it() {
  rc=0
  env "$@" bash "$scratch/tree/scripts/tick-cost-smoke.sh" >"$scratch/out" 2>&1 </dev/null || rc=$?
  last="$(tail -1 "$scratch/out")"
}

# Card 105's assertions stay byte for byte.
if want frozen-block; then
  digest="$(bash "$root/scripts/check-contract-test-gate.sh" print "$root/scripts/tick-cost-smoke.sh")" \
    || fail "frozen-block: no digest for scripts/tick-cost-smoke.sh"
  [[ "$digest" == sha256:957f60be8ea37be5b1f7ad96b588a01cd3dbee1a9d857efb84d52eba3454de23 ]] \
    || fail "frozen-block: card 105's assertions changed: $digest"
fi

# Four seconds more in every subscriber's visit, as a slow host or a tick that
# has grown would add. Only the real tick hands its heartbeats a build check, so
# a model of a tick used as the reference does not get the delay. Sharing still
# saves five build checks, so it passes. The
# limit is 0.80 of the reference, and the delay is in the reference too.
if want grown-tick; then
  plant <<'SH'
#!/usr/bin/env bash
[[ -z "${AUTOMETTA_BUILD_CHECK_JSON:-}" ]] || sleep 4
SH
  time_it
  [[ "$rc" == 0 ]] || fail "grown-tick: exit $rc: $last"
  python3 -I - "$last" <<'PY' || fail "grown-tick: the result line is not the reference, the tick and 0.80 of the reference: $last"
import re
import sys
number = r"(\d+\.\d+)s"
found = re.fullmatch(rf"PASS tick cost: sharing off {number} \(6 build checks\), "
                     rf"sharing on {number} \(1 build check\), limit {number}", sys.argv[1])
if not found:
    raise SystemExit(1)
off, on, limit = map(float, found.groups())
# 24 seconds of delay and one or six build checks of a second or more.
raise SystemExit(not (off >= 30 and 25 <= on <= limit and abs(limit - 0.80 * off) <= 0.02))
PY
fi

# The tick gets no build check to share, so every subscriber computes its own.
# The reference already does that, so only the tick that shares is planted on.
if want sharing-lost; then
  anchor tick-cost-smoke.sh '"$candidate_controller" candidate'
  plant <<'SH'
#!/usr/bin/env bash
if [[ "$AUTOMETTA_TICK_COST_BUILD_CHECK_COUNT" == */candidate.count ]]; then
  [[ "${1:-}" != --build-check-json ]] || exit 1
  unset AUTOMETTA_BUILD_CHECK_JSON
fi
SH
  time_it
  [[ "$rc" != 0 ]] || fail "sharing-lost: passes with sharing removed: $last"
  [[ "$last" == 'FAIL: candidate tick did not share the build check across the fleet (got 6, expected 1)' ]] \
    || fail "sharing-lost: failed for another reason: $last"
fi

# One build check, but every subscriber that reuses its result waits as long as
# a check takes. A generous limit in the environment does not hide it.
if want sharing-saves-nothing; then
  plant <<'SH'
#!/usr/bin/env bash
fresh="$AUTOMETTA_TICK_COST_BUILD_CHECK_COUNT.fresh"
if [[ "$1" == --build-check-json ]]; then : >"$fresh"
elif [[ -e "$fresh" ]]; then rm "$fresh"
else sleep "$AUTOMETTA_TICK_COST_BUILD_CHECK_SLEEP"
fi
SH
  time_it AUTOMETTA_TICK_COST_MAX_SECONDS=100000
  [[ "$rc" != 0 ]] || fail "sharing-saves-nothing: passes with nothing saved: $last"
  [[ "$last" =~ ^'FAIL: candidate tick exceeded the '[0-9.]+'s budget ('[0-9.]+'s)'$ ]] \
    || fail "sharing-saves-nothing: failed for another reason: $last"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 357 smoke timing is a same-run ratio (%s)\n' "${only:-all}"
