#!/usr/bin/env bash
# Frozen contract for stage card 404. Card 206's frozen test pins the digest of
# card 194's. Card 364 amended card 194's test, so the pin moves with it and
# nothing else in card 206's block changes.
#
# Usage: stacked-start-pin-contract-smoke.sh [pin | owners | records ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 404-stacked-start-pin: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/404-stacked-start-pin-follows-card-194.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_NOTIFY=0
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME"
gate="$root/scripts/check-contract-test-gate.sh"
pinned=ready-siblings-landing-contract-smoke.sh
old_pin=sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b
new_pin=sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e
before=sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a
after=sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }
frozen_others() { rc=0; bash "$1/scripts/stacked-start-contract-smoke.sh" frozen-others >"$scratch/out" 2>&1 </dev/null || rc=$?; }

# The real case passes on card 194's test as it stands, and still refuses one
# that changes without this pin.
case_pin() {
  frozen_others "$root"
  [[ "$rc" == 0 ]] || die "card 206's frozen-others exits $rc: $(tail -n 1 "$scratch/out")"
  mkdir "$scratch/tree"
  cp -R "$root/scripts" "$root/schemas" "$root/templates" "$scratch/tree/"
  awk '{print} /CONTRACT-BEGI[N]/ {print ": changed"}' "$root/scripts/$pinned" >"$scratch/tree/scripts/$pinned"
  frozen_others "$scratch/tree"
  [[ "$rc" != 0 ]] && grep -qF "card 194's frozen test changed" "$scratch/out" || die "frozen-others accepts a changed card 194 test (exit $rc)"
}

# The digest covers the whole block, so one value proves that only the pin moved.
case_owners() {
  local card="$root/stage-cards/206-stacked-start.md" printed declared note want
  printed="$("$gate" print "$root/scripts/stacked-start-contract-smoke.sh")" || die "cannot digest card 206's smoke"
  [[ "$printed" != "$before" ]] || die "card 206's smoke is not amended"
  [[ "$printed" == "$after" ]] || die "card 206's smoke changed beyond the one pin: $printed"
  declared="$("$gate" --read-declaration "$card" | jq -r '.[1]')" || die "cannot read card 206's digest"
  [[ "$declared" == "$after" ]] || die "card 206 declares $declared and its smoke is $printed"
  note="$(awk '/^## / {on=0} /^## Amendment, [0-9]+ [A-Z][a-z]+ [0-9]+$/ {on=1; text=""} on {text=text $0 "\n"} END {printf "%s", text}' "$card")"
  for want in 'ard 404' 'ard 364' P-20261222-b0ee frozen-others "$old_pin" "$new_pin" "$before" "$after"; do
    [[ "$note" == *"$want"* ]] || die "card 206's last Amendment section does not name $want"
  done
}

# Control: what cards 195 and 206 recorded when they landed is left as written.
case_records() {
  local card
  for card in 195-tail-verifier-waits-for-its-rebase 206-stacked-start; do
    grep -F "\`scripts/$pinned\` \`$old_pin\`" "$root/stage-cards/$card.md" >/dev/null ||
      grep -F "scripts/$pinned\`, unchanged at \`$old_pin\`" "$root/stage-cards/$card.md" >/dev/null ||
      die "card ${card%%-*} no longer records the digest it landed with"
  done
}

selected=("$@"); (( $# )) || selected=(pin owners records)
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.log" 2>&1
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$(tail -n 1 "$scratch/$case_name.log")")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 404-stacked-start-pin (%s cases)\n' "${#selected[@]}"
