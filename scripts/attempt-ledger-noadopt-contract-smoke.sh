#!/usr/bin/env bash
# Frozen contract for stage card 386. Card 207's frozen test covers a landing
# in a subscriber that has no memory/ directory, and the cases it gains fail
# when the opt-in gate is taken away.
#
# Usage: attempt-ledger-noadopt-contract-smoke.sh [CASE...]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 386-attempt-ledger-noadopt-case: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/386-attempt-ledger-noadopt-case.md
owner=attempt-ledger-contract-smoke.sh
owner_card="$root/stage-cards/207-attempt-ledger.md"
before=sha256:eb6b2de014f3d9d39e0324ede4c1efa3f9063d7a5b9e8875d9e4c8138e9ea52c
after=sha256:03fc9a40d444e026062045657f78ca48f0f49d3e1e30b6de2cbd3c86c8fb25f8
die() { printf '%s\n' "$1" >&2; exit 1; }

run_owner() { # tree case: sets rc and said
  rc=0
  said="$(bash "$1/scripts/$owner" "$2" 2>&1)" || rc=$?
}

case_lands() {
  local name
  for name in noadopt-diff noadopt-committed; do
    run_owner "$root" "$name"
    [[ "$rc" == 0 && "$said" == "PASS: 207-attempt-ledger: cases $name" ]] || die "card 207's test has no passing case $name (exit $rc): $said"
  done
}

# With the opt-in gate always open, each landing writes a fact into a repo
# that never adopted the ledger. Card 207's test must say so.
case_bites() {
  local tree="$scratch/ungated" name
  mkdir "$tree"
  cp -Rp "$root/scripts" "$root/schemas" "$root/templates" "$tree/"
  grep -q '^facts_ledger_enabled()' "$tree/scripts/tick.sh" || die "setup: scripts/tick.sh no longer defines facts_ledger_enabled"
  printf '\nfacts_ledger_enabled() { return 0; }\n' >>"$tree/scripts/tick.sh"
  run_owner "$tree" noadopt-diff
  [[ "$rc" == 1 && "$said" == *"(noadopt-diff) the landing commit created memory/"* ]] || die "noadopt-diff does not catch a fact in the landing commit (exit $rc): $said"
  run_owner "$tree" noadopt-committed
  [[ "$rc" == 1 && "$said" == *"(noadopt-committed) the landing left a fact in state/facts-pending.jsonl"* ]] || die "noadopt-committed does not catch a spooled fact (exit $rc): $said"
}

case_owners() {
  local got note
  got="$("$root/scripts/check-contract-test-gate.sh" print "$root/scripts/$owner")" || die "card 207's test has no readable frozen block"
  [[ "$got" == "$after" ]] || die "card 207's frozen block is $got, not the amended $after"
  [[ "$(grep -c '^- \*\*Assertions digest:\*\*' "$owner_card")" == 1 ]] || die "card 207 does not have one Assertions digest line"
  grep -qxF -- "- **Assertions digest:** \`$after\`" "$owner_card" || die "card 207 does not record the amended digest"
  note="$(awk '/^## Amendment, [0-9]+ [A-Z][a-z]+ [0-9][0-9][0-9][0-9]$/ { inside = 1; next } /^## / { inside = 0 } inside' "$owner_card")"
  for want in "card 386" P-20261130-c2c3 noadopt-diff noadopt-committed "Digest before: \`$before\`" "Digest after: \`$after\`"; do
    grep -qiF -- "$want" <<<"$note" || die "card 207's amendment note does not say: $want"
  done
}

cases=(lands bites owners)
selected=("$@")
(( $# > 0 )) || selected=("${cases[@]}")
reasons=()
for name in "${selected[@]}"; do
  declare -F "case_$name" >/dev/null || fail "no such case: $name"
  set +e
  ( set -e; "case_$name" ) >"$scratch/$name.log" 2>&1
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$name: $(tail -n 1 "$scratch/$name.log")")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 386-attempt-ledger-noadopt-case (%s cases)\n' "${#selected[@]}"
