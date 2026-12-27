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

# Card 206 had two Amendment sections before this one. The third is the note.
card206="$root/stage-cards/206-stacked-start.md"
history_sha=64ce07925ffb1b509f200378f1a14aeb9524b875d9962470bc81bb21a4fd1b33
history() {
  local text
  text="$(awk '/^## Amendment, / {n++} n > 2 {exit} {sub(/^- \*\*Assertions digest:\*\* `sha256:[0-9a-f]+`/, "- **Assertions digest:** `-`"); print}' "$card206")"
  printf '%s\n' "$text" | shasum -a 256 | cut -d' ' -f1
}
note_text() {
  cat <<'NOTE'
Card 404 (P-20261223-42a8, approved on 23 December 2026 under the operator's words of 22 December 2026, "Approve non-policy, report after (Recommended)"). It corrects what card 364 (P-20261222-b0ee) left behind: that card amended card 194's frozen test, and this test still pinned the old digest. In `frozen-others` the digest pinned for `scripts/ready-siblings-landing-contract-smoke.sh` moves from `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b` to `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`. Nothing else in the block changes. The case still proves that card 194's and card 195's frozen tests are the recorded ones.

Digest before: `sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a`. Digest after: `sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962`.
NOTE
}

# The digest covers the whole block, so one value proves that only the pin
# moved. The note is compared word for word; its date is the worker's.
case_owners() {
  local printed declared note
  printed="$("$gate" print "$root/scripts/stacked-start-contract-smoke.sh")" || die "cannot digest card 206's smoke"
  [[ "$printed" != "$before" ]] || die "card 206's smoke is not amended"
  [[ "$printed" == "$after" ]] || die "card 206's smoke changed beyond the one pin: $printed"
  declared="$("$gate" --read-declaration "$card206" | jq -r '.[1]')" || die "cannot read card 206's digest"
  [[ "$declared" == "$after" ]] || die "card 206 declares $declared and its smoke is $printed"
  note="$(awk '/^## Amendment, / {n++} n > 2' "$card206")"
  [[ "${note%%$'\n'*}" =~ ^##\ Amendment,\ [0-9]+\ [A-Z][a-z]+\ [0-9]{4}$ ]] || die "card 206 has no third dated Amendment section"
  [[ "${note#*$'\n'}" == $'\n'"$(note_text)" ]] || die "card 206's note is not the text on card 404"
}

# Control: all that card 206 said before, its digest line apart, is left as
# written, and card 195 still records the digest it landed with.
case_records() {
  local now; now="$(history)"
  [[ "$now" == "$history_sha" ]] || die "card 206's earlier text changed: $now"
  grep -qF "scripts/$pinned\`, unchanged at \`$old_pin\`" "$root/stage-cards/195-tail-verifier-waits-for-its-rebase.md" ||
    die "card 195 no longer records the digest it landed with"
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
