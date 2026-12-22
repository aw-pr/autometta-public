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

# plant <text in tick.sh, found once> <replacement>: a private tree whose tick
# carries the change. The smoke under test runs from it, so it times that tick.
plant() {
  rm -rf "$scratch/tree"
  mkdir "$scratch/tree"
  cp -R "$root/scripts" "$root/templates" "$root/bin" "$scratch/tree/"
  python3 -I - "$scratch/tree/scripts/tick.sh" "$1" "$2" <<'PY' || fail "setup: tick.sh no longer has the line to change: $1"
from pathlib import Path
import sys
path, old, new = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text()
if text.count(old) != 1:
    raise SystemExit(1)
path.write_text(text.replace(old, new))
PY
}

# time_it [name=value ...]: run the smoke in the private tree.
time_it() {
  rc=0
  env "$@" bash "$scratch/tree/scripts/tick-cost-smoke.sh" >"$scratch/out" 2>&1 </dev/null || rc=$?
  last="$(tail -1 "$scratch/out")"
}

heartbeat_line='    refresh_heartbeat_build_check
'
share_test='-s "$heartbeat_build_check_share" ]]; then
'

# Card 105's assertions stay byte for byte.
if want frozen-block; then
  digest="$(bash "$root/scripts/check-contract-test-gate.sh" print "$root/scripts/tick-cost-smoke.sh")" \
    || fail "frozen-block: no digest for scripts/tick-cost-smoke.sh"
  [[ "$digest" == sha256:957f60be8ea37be5b1f7ad96b588a01cd3dbee1a9d857efb84d52eba3454de23 ]] \
    || fail "frozen-block: card 105's assertions changed: $digest"
fi

# Four seconds more in every subscriber's visit, as a slow host or a tick that
# has grown would add. Sharing still saves five build checks, so it passes. The
# limit is 0.80 of the reference, and the delay is in the reference too.
if want grown-tick; then
  plant "$heartbeat_line" "    sleep 4
$heartbeat_line"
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

# The tick asks for the build check again in every subscriber.
if want sharing-lost; then
  plant "$share_test" "-s /nowhere ]]; then
"
  time_it
  [[ "$rc" != 0 ]] || fail "sharing-lost: passes with sharing removed: $last"
  [[ "$last" == 'FAIL: candidate tick did not share the build check across the fleet (got 6, expected 1)' ]] \
    || fail "sharing-lost: failed for another reason: $last"
fi

# One build check, but reading its result costs as much as another. A generous
# limit in the environment does not hide it.
if want sharing-saves-nothing; then
  plant "$share_test" "$share_test    sleep \"\$AUTOMETTA_TICK_COST_BUILD_CHECK_SLEEP\"
"
  time_it AUTOMETTA_TICK_COST_MAX_SECONDS=100000
  [[ "$rc" != 0 ]] || fail "sharing-saves-nothing: passes with nothing saved: $last"
  [[ "$last" =~ ^'FAIL: candidate tick exceeded the '[0-9.]+'s budget ('[0-9.]+'s)'$ ]] \
    || fail "sharing-saves-nothing: failed for another reason: $last"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 357 smoke timing is a same-run ratio (%s)\n' "${only:-all}"
