#!/usr/bin/env bash
# Frozen contract for stage card 467. Card 193 was parked and never landed, so
# its frozen smoke is gone and card 193 says why and how it comes back.
#
# Usage: parked-panel-receipts-smoke-is-retired-contract-smoke.sh [case]
#   gone      the smoke is deleted and nothing that runs names it
#   record    card 193 ends with the retirement note
#   history   the rest of card 193 is as it was
#   replaced  the tests of what did land are intact
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/467-parked-panel-receipts-smoke-is-retired.md
smoke=panel-receipts-contract-smoke.sh
card="$root/stage-cards/193-panel-lesson-receipts.md"
heading='## Retired contract test, 25 December 2026'
die() { printf 'FAIL: 467-parked-panel-receipts-smoke-is-retired: %s: %s\n' "$name" "$1" >&2; exit 1; }

case_gone() {
  local named
  [[ ! -e "$root/scripts/$smoke" ]] || die "scripts/$smoke is still there"
  named="$(grep -rlF "$smoke" "$root/scripts" "$root/bin" "$root/skills" "$root/templates" "$root/tests" | grep -vF "${BASH_SOURCE[0]##*/}" || true)"
  [[ -z "$named" ]] || die "still named in ${named#"$root/"}"
}
case_record() {
  local note want
  [[ "$(grep -cFx "$heading" "$card")" == 1 ]] || die "card 193 has no single heading \"$heading\""
  [[ "$(grep '^## ' "$card" | tail -n 1)" == "$heading" ]] || die "the note is not the last section of card 193"
  note="$(awk -v h="$heading" 'on; $0 == h {on=1}' "$card")"
  for want in "Card 467 deleted \`scripts/$smoke\`" 'never landed' c97ee69b06f72c7c4302a12586cbf11273c2d3c4 \
    'add one small card that retires parked card 193'"'"'s smoke the same way card 461 retires the smokes of parked cards 185 and 191.' \
    192-lesson-receipts-core 385-receipt-handover-never-waits scripts/lesson-receipts-panel-smoke.sh \
    'Nothing took over' "git show f0ee1f6e:scripts/$smoke" \
    198-verdict-failure-class 205-tier-checks 234-verifier-prompt-wording 268-lesson-lookup-and-ledger-guard 270-verifier-launch-hygiene; do
    [[ "$note" == *"$want"* ]] || die "the note does not say: $want"
  done
}
case_history() {
  # The card's first bytes are the whole card as it was. Then nothing, or one
  # blank line and the note.
  local size=15376 want=b7efe6861ec1affbf1b4e466316e40687d3b96e4e43030338e83aead6f86c4f1 had rest
  had="$(head -c "$size" "$card" | shasum -a 256)"
  [[ "${had%% *}" == "$want" ]] || die "card 193 changed above the note"
  rest="$(tail -c "+$((size + 1))" "$card" | head -n 2; printf x)"
  [[ "$rest" == x || "$rest" == $'\n'"$heading"$'\nx' ]] || die "card 193 has more than one blank line and the note after its last line"
}
case_replaced() {
  local gate="$root/scripts/check-contract-test-gate.sh" pair owner
  for pair in 192-lesson-receipts-core:lesson-receipts-core-contract-smoke.sh \
              385-receipt-handover-never-waits:receipt-handover-never-waits-contract-smoke.sh; do
    owner="$root/stage-cards/${pair%%:*}.md"
    [[ "$("$gate" --read-declaration "$owner" | jq -r '.[1]')" == "$("$gate" print "$root/scripts/${pair#*:}")" ]] \
      || die "${owner##*/} does not declare the digest of its test"
  done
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
printf 'PASS: 467-parked-panel-receipts-smoke-is-retired\n'
