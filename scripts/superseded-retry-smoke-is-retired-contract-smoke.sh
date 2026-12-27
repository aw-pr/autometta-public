#!/usr/bin/env bash
# Frozen contract for stage card 435. Card 163 was never built and card 408
# replaced it, so its frozen smoke is gone and card 163 says what took over.
#
# Usage: superseded-retry-smoke-is-retired-contract-smoke.sh [case]
#   gone      the smoke is deleted and nothing that runs names it
#   record    card 163 ends with the retirement note
#   history   the rest of card 163 is as it was
#   replaced  the tests that took over exist and match their cards' digests
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/435-superseded-retry-smoke-is-retired.md
smoke=retry-after-reap-smoke.sh
card="$root/stage-cards/163-a-retry-survives-the-reaper.md"
heading='## Retired contract test, 23 December 2026'
die() { printf 'FAIL: 435-superseded-retry-smoke-is-retired: %s: %s\n' "$name" "$1" >&2; exit 1; }

case_gone() {
  [[ ! -e "$root/scripts/$smoke" ]] || die "scripts/$smoke is still there"
  local named
  named="$(grep -rlF "$smoke" "$root/scripts" "$root/bin" "$root/skills" "$root/templates" "$root/tests" | grep -vF "${BASH_SOURCE[0]##*/}" || true)"
  [[ -z "$named" ]] || die "still named in ${named#"$root/"}"
}
case_record() {
  [[ "$(grep -cFx "$heading" "$card")" == 1 ]] || die "card 163 has no single heading \"$heading\""
  local note want
  note="$(awk -v h="$heading" 'on && /^## / {exit} $0 == h {on=1; next} on' "$card")"
  [[ "$(grep '^## ' "$card" | tail -n 1)" == "$heading" ]] || die "the note is not the last section of card 163"
  for want in "scripts/$smoke" 'never built' 408-automatic-retry-after-reap scripts/automatic-retry-after-reap-contract-smoke.sh \
    360-killed-and-refused-roles-are-accounted scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh \
    'yes to 428 and take your reconmednations' 'spend kill' escalation requeue; do
    [[ "$note" == *"$want"* ]] || die "the note does not say: $want"
  done
}
case_history() {
  # Byte for byte: the card as it was, then one blank line where the note begins.
  local want=dd2152ae94ab3622484793d42d5b7cdbf12bdbb9003f04c53e88a957323a84b5 above
  if grep -qFx "$heading" "$card"; then want=1913c10fcc8fa9bf23affd45484ec1fe61a11fa48cc5c05c747037fbcb3731bd; fi
  above="$(awk -v h="$heading" '$0 == h {exit} {print}' "$card" | shasum -a 256)"
  [[ "${above%% *}" == "$want" ]] || die "card 163 changed above the note"
}
case_replaced() {
  local owner test
  while read -r owner test; do
    [[ -f "$root/scripts/$test" ]] || die "scripts/$test is missing"
    [[ "$("$root/scripts/check-contract-test-gate.sh" --read-declaration "$root/stage-cards/$owner" | jq -r '.[1]')" == \
       "$("$root/scripts/check-contract-test-gate.sh" print "$root/scripts/$test")" ]] || die "$owner does not declare the digest of $test"
  done < <(tr ' ' '\t' <<'ROWS'
408-automatic-retry-after-reap.md automatic-retry-after-reap-contract-smoke.sh
360-killed-and-refused-roles-are-accounted.md killed-and-refused-roles-are-accounted-contract-smoke.sh
ROWS
)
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
printf 'PASS: 435-superseded-retry-smoke-is-retired\n'
