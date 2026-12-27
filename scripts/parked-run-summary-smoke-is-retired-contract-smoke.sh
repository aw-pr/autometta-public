#!/usr/bin/env bash
# Frozen contract for stage card 446. Card 183 was parked and its script never
# landed, so its frozen smoke is gone and card 183 says what took over.
#
# Usage: parked-run-summary-smoke-is-retired-contract-smoke.sh [case]
#   gone      the smoke is deleted and nothing that runs names it
#   record    card 183 ends with the retirement note
#   history   the rest of card 183 is as it was
#   replaced  what took over is there, and card 182's frozen test is intact
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/446-parked-run-summary-smoke-is-retired.md
smoke=commit-run-summary-contract-smoke.sh
card="$root/stage-cards/183-commit-run-summary.md"
heading='## Retired contract test, 23 December 2026'
die() { printf 'FAIL: 446-parked-run-summary-smoke-is-retired: %s: %s\n' "$name" "$1" >&2; exit 1; }

case_gone() {
  [[ ! -e "$root/scripts/$smoke" ]] || die "scripts/$smoke is still there"
  local named
  named="$(grep -rlF "$smoke" "$root/scripts" "$root/bin" "$root/skills" "$root/templates" "$root/tests" | grep -vF "${BASH_SOURCE[0]##*/}" || true)"
  [[ -z "$named" ]] || die "still named in ${named#"$root/"}"
}
case_record() {
  [[ "$(grep -cFx "$heading" "$card")" == 1 ]] || die "card 183 has no single heading \"$heading\""
  local note want
  note="$(awk -v h="$heading" 'on && /^## / {exit} $0 == h {on=1; next} on' "$card")"
  [[ "$(grep '^## ' "$card" | tail -n 1)" == "$heading" ]] || die "the note is not the last section of card 183"
  for want in "scripts/$smoke" 'card 446' 'never landed' 'Take your recondations on those two approved.' \
    P-20261122-7d2c e723bf87 refs/autometta/run-history scripts/run-history-smoke.sh 182-portable-run-summary \
    P-20261222-782d 14 63643f8b502d178bf421a5822d10620d8255c876; do
    [[ "$note" == *"$want"* ]] || die "the note does not say: $want"
  done
}
case_history() {
  # Byte for byte: the card as it was, then one blank line where the note begins.
  local want=9b52349a658049125609641fe784e75cb711fcaf3b7a721281b6ad502774066e above
  if grep -qFx "$heading" "$card"; then want=d26e8ef8246c330ac847d0c59d3908672e2813104918f99df09de63c33156997; fi
  above="$(awk -v h="$heading" '$0 == h {exit} {print}' "$card" | shasum -a 256)"
  [[ "${above%% *}" == "$want" ]] || die "card 183 changed above the note"
}
case_replaced() {
  local gate="$root/scripts/check-contract-test-gate.sh"
  [[ -f "$root/scripts/run-history-smoke.sh" && -f "$root/scripts/lib/run_history.py" ]] || die "the run history or its smoke is missing"
  [[ "$("$gate" --read-declaration "$root/stage-cards/182-portable-run-summary.md" | jq -r '.[1]')" == \
     "$("$gate" print "$root/scripts/portable-run-summary-contract-smoke.sh")" ]] || die "card 182 does not declare the digest of its test"
}

cases=(gone record history replaced)
bad=0 ran=0
for name in "${cases[@]}"; do
  [[ -z "$only" || "$only" == "$name" ]] || continue
  ran=1
  if ( "case_$name" ); then printf 'PASS %s\n' "$name"; else bad=1; fi
done
# AUTOMETTA-CONTRACT-END
(( ran == 1 )) || { printf 'unknown case: %s\n' "$only" >&2; exit 2; }
(( bad == 0 )) || exit 1
printf 'PASS: 446-parked-run-summary-smoke-is-retired\n'
