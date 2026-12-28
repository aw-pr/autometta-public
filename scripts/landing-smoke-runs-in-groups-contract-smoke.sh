#!/usr/bin/env bash
# Frozen contract for stage card 488. Card 194's landing smoke runs whole, or
# one named group of its rows at a time, and its frozen block does not move.
#
# Usage: landing-smoke-runs-in-groups-contract-smoke.sh [case]
#        landing-smoke-runs-in-groups-contract-smoke.sh run GROUP
# The cases run a copy whose rows only write their names. `run GROUP` checks
# that group in the copy first, then runs its real rows.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 488-landing-smoke-runs-in-groups: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/488-landing-smoke-runs-in-groups.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_NOTIFY=0
mkdir -p "$HOME" "$AUTOMETTA_HOME"
smoke=ready-siblings-landing-contract-smoke.sh
formation='A1 A2 A3 A4 A5 A6 A7 A8 A9 A10 A11 A12 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10'
landing_1='L1 L2 L3 L4 L8 L9 L10'
landing_2='L11 L12 L13 L14 L15 L16 L17 L18'
only="${1:-}"
case "$only" in
  ''|groups|whole|refused|row-fails|unlisted-row|frozen) (( $# <= 1 )) || fail "one case at a time" ;;
  run) case "${2:-}" in formation|landing-1|landing-2) ;; *) fail "run needs formation, landing-1 or landing-2" ;; esac ;;
  *) fail "no case named $only" ;;
esac

# copy NAME [EXTRA-ROW]: a tree whose rows write their names to a list instead
# of running. The row named in FAILS fails. Nothing else in the smoke changes.
copy() {
  tree="$scratch/$1"
  mkdir "$tree"
  cp -R "$root/scripts" "$root/schemas" "$root/templates" "$tree/"
  python3 -I - "$tree/scripts/$smoke" "${2:-}" <<'PY' || fail "$1: setup: the smoke has no single list of rows"
import re, sys
path, extra = sys.argv[1:]
text = open(path, encoding="utf-8").read()
stub = '''for stub in $(declare -F | awk '$3 ~ /^row_/ {print $3}') row_X1; do
  eval "$stub() { printf '%s\\\\n' '${stub#row_}' >>\\"\\$ROWS_RUN\\"; [[ '${stub#row_}' != \\"\\${FAILS:-}\\" ]] || fail 'told to fail'; }"
done
'''
text, found = re.subn(r"^rows=\((.*)\)$", lambda m: stub + "rows=(" + m[1] + (" " + extra if extra else "") + ")", text, flags=re.M)
if found != 1:
    sys.exit(1)
open(path, "w", encoding="utf-8").write(text)
PY
}
# try ARG...: run the copy and keep its status, its output and the rows it ran.
try() {
  : >"$scratch/rows"
  rc=0
  ROWS_RUN="$scratch/rows" bash "$tree/scripts/$smoke" "$@" >"$scratch/out" 2>&1 </dev/null || rc=$?
  ran="$(paste -s -d ' ' "$scratch/rows")"
}
group_runs() {
  try "$1"
  [[ "$ran" == "$2" ]] || fail "groups: $1 ran [$ran], want [$2]"
  [[ "$rc" == 0 ]] || fail "groups: $1 exits $rc: $(tail -n 1 "$scratch/out")"
}

if [[ -z "$only" || "$only" == groups ]]; then
  copy groups
  group_runs formation "$formation"
  group_runs landing-1 "$landing_1"
  group_runs landing-2 "$landing_2"
  printf 'PASS groups\n'
fi

if [[ -z "$only" || "$only" == whole ]]; then
  copy whole
  try
  [[ "$rc" == 0 && "$ran" == "$formation $landing_1 $landing_2" ]] || fail "whole: a run with no group exits $rc and ran [$ran]"
  printf 'PASS whole\n'
fi

if [[ -z "$only" || "$only" == refused ]]; then
  copy refused
  try landing
  [[ "$rc" != 0 && -z "$ran" ]] || fail "refused: an unknown group exits $rc and ran [$ran]"
  try ''
  [[ "$rc" != 0 && -z "$ran" ]] || fail "refused: an empty name exits $rc and ran [$ran]"
  try formation landing-1
  [[ "$rc" != 0 && -z "$ran" ]] || fail "refused: two names exit $rc and ran [$ran]"
  printf 'PASS refused\n'
fi

# A failing row fails its own group and is named there.
if [[ -z "$only" || "$only" == row-fails ]]; then
  copy row-fails
  export FAILS=L14
  try landing-2
  [[ "$ran" == "$landing_2" ]] || fail "row-fails: landing-2 ran [$ran], want every row of it"
  [[ "$rc" != 0 ]] || fail "row-fails: landing-2 exits 0 although L14 failed"
  grep -q '^FAIL: .*L14: told to fail$' "$scratch/out" || fail "row-fails: the output does not name L14"
  try landing-1
  [[ "$rc" == 0 && "$ran" == "$landing_1" ]] || fail "row-fails: landing-1 exits $rc and ran [$ran]"
  unset FAILS
  printf 'PASS row-fails\n'
fi

# A row added to the smoke later but to no group cannot go unrun in silence.
if [[ -z "$only" || "$only" == unlisted-row ]]; then
  copy unlisted-row X1
  try
  [[ "$rc" == 0 && "$ran" == *' X1' ]] || fail "unlisted-row: setup: the whole run exits $rc and ran [$ran]"
  for group in formation landing-1 landing-2; do
    try "$group"
    [[ "$rc" != 0 ]] || fail "unlisted-row: $group exits 0 although no group holds X1"
    grep -Fq X1 "$scratch/out" || fail "unlisted-row: $group does not name X1"
  done
  printf 'PASS unlisted-row\n'
fi

if [[ -z "$only" || "$only" == frozen ]]; then
  got="$(bash "$root/scripts/check-contract-test-gate.sh" print "$root/scripts/$smoke")" || fail "frozen: cannot digest card 194's test"
  [[ "$got" == sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e ]] || fail "frozen: card 194's block moved: $got"
  printf 'PASS frozen\n'
fi

if [[ "$only" == run ]]; then
  copy run
  case "$2" in formation) want="$formation" ;; landing-1) want="$landing_1" ;; landing-2) want="$landing_2" ;; esac
  group_runs "$2" "$want"
  bash "$root/scripts/$smoke" "$2" || fail "run: $2 exits non-zero"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: landing-smoke-runs-in-groups\n'
