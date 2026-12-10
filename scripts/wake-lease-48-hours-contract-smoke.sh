#!/usr/bin/env bash
# Card 256: the standard wake-up lease is 48 hours. The behaviour is pinned by
# card 221's smoke; this file pins the constant and the three sentences.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
only="${1:-}"
fail() { printf 'FAIL: 256-wake-lease-48-hours: %s\n' "$*" >&2; exit 1; }
want() { [[ -z "$only" || "$only" == "$1" ]]; }
flat() { tr '\n' ' ' <"$root/$1" | tr -s ' '; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/256-wake-lease-48-hours.md
if want constant; then
  got="$(cd "$root/scripts/lib" && python3 -B -c 'import wakeups; print(wakeups.LEASE, wakeups.LEASE_MAX)')" \
    || fail "constant: scripts/lib/wakeups.py does not import"
  [[ "$got" == "172800 604800" ]] || fail "constant: LEASE and LEASE_MAX are [$got], want [172800 604800]"
fi

if want docs; then
  doc="$(flat docs/tick-loop.md)"
  [[ "$doc" == *"grants the standard 48 hours"* ]] || fail "docs: tick-loop.md does not say a prompt grants the standard 48 hours"
  [[ "$doc" == *"Standard lease of 48 hours"* ]] || fail "docs: the limits table does not give a standard lease of 48 hours"
  [[ "$doc" == *"at least 48 hours from now"* ]] || fail "docs: the renew paragraph does not say at least 48 hours from now"
  [[ "$doc" != *"12 hours"* ]] || fail "docs: tick-loop.md still says 12 hours"
  [[ "$(flat docs/proposals/fix-loop.md)" != *"twelve-hour wake-up lease"* ]] || fail "docs: fix-loop.md still names a twelve-hour wake-up lease"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 256-wake-lease-48-hours\n'
