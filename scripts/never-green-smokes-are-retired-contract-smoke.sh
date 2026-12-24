#!/usr/bin/env bash
# Frozen contract for stage card 461. Cards 185 and 191 were parked and never
# landed, so their frozen smokes are gone and the cards that named them say so.
#
# Usage: never-green-smokes-are-retired-contract-smoke.sh [case]
#   gone      both smokes are deleted and nothing that runs names them
#   record    cards 185, 191 and 225 each end with the retirement note
#   history   the rest of each card is as it was
#   replaced  the tests of what took over are intact
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/461-never-green-smokes-are-retired.md
shared=shared-preflight-contract-smoke.sh
check=card-check-contract-smoke.sh
c185="$root/stage-cards/185-shared-card-preflight.md"
c191="$root/stage-cards/191-one-card-check-at-lint-and-queue.md"
c225="$root/stage-cards/225-card-lint-gaps.md"
heading='## Retired contract test, 24 December 2026'
die() { printf 'FAIL: 461-never-green-smokes-are-retired: %s: %s\n' "$name" "$1" >&2; exit 1; }

case_gone() {
  local smoke named
  for smoke in "$shared" "$check"; do
    [[ ! -e "$root/scripts/$smoke" ]] || die "scripts/$smoke is still there"
    named="$(grep -rlF "$smoke" "$root/scripts" "$root/bin" "$root/skills" "$root/templates" "$root/tests" | grep -vF "${BASH_SOURCE[0]##*/}" || true)"
    [[ -z "$named" ]] || die "still named in ${named#"$root/"}"
  done
}
says() { # card phrase...
  local card="$1" note want
  shift
  [[ "$(grep -cFx "$heading" "$card")" == 1 ]] || die "${card##*/} has no single heading \"$heading\""
  [[ "$(grep '^## ' "$card" | tail -n 1)" == "$heading" ]] || die "the note is not the last section of ${card##*/}"
  note="$(awk -v h="$heading" 'on; $0 == h {on=1}' "$card")"
  for want in 'Card 461 deleted' 'never landed' "$@"; do
    [[ "$note" == *"$want"* ]] || die "the note on ${card##*/} does not say: $want"
  done
}
case_record() {
  says "$c185" "scripts/$shared" 628bbe9261eccca0c1c001ddfa1027c6275df3b2 P-20261125-f01a P-20261125-f756 '3 December' \
    191-one-card-check-at-lint-and-queue 222-card-test 225-card-lint-gaps
  says "$c191" "scripts/$check" 303c030071ca71553f986b448b452f5cfc911bbf P-20261125-f756 '3 December' \
    222-card-test 225-card-lint-gaps 'Evidence capture' scripts/add-stage.sh
  says "$c225" "scripts/$check" "scripts/$shared" 'Check 3' 'Criterion 2'
}
case_history() {
  # The card's first bytes are the whole card as it was. Then nothing, or one
  # blank line and the note.
  local row card size want had rest
  for row in "$c185 12491 d5ae4733fdb264728c0e2064c6876414c0cef0b85a987da20f95b71309a82c5b" \
             "$c191 15248 ef72f159f0ef3ea3966a86898808696c71bfcf42f6187f3822ad25e281c6fd26" \
             "$c225 25110 641fdf8977f4a978d1cc78da9ff00d45b2e4286acaa4f7e2b054875e865e5c12"; do
    IFS=' ' read -r card size want <<<"$row"
    had="$(head -c "$size" "$card" | shasum -a 256)"
    [[ "${had%% *}" == "$want" ]] || die "${card##*/} changed above the note"
    rest="$(tail -c "+$((size + 1))" "$card" | head -n 2; printf x)"
    [[ "$rest" == x || "$rest" == $'\n'"$heading"$'\nx' ]] || die "${card##*/} has more than one blank line and the note after its last line"
  done
}
case_replaced() {
  local gate="$root/scripts/check-contract-test-gate.sh" pair card
  for pair in 222-card-test:card-test-contract-smoke.sh 225-card-lint-gaps:card-lint-gaps-contract-smoke.sh; do
    card="$root/stage-cards/${pair%%:*}.md"
    [[ "$("$gate" --read-declaration "$card" | jq -r '.[1]')" == "$("$gate" print "$root/scripts/${pair#*:}")" ]] \
      || die "${card##*/} does not declare the digest of its test"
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
printf 'PASS: 461-never-green-smokes-are-retired\n'
