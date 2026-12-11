#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 274-verifier-clock-completion: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/274-verifier-clock-completion.md
smoke="$root/scripts/verifier-clock-smoke.sh"
pass='PASS: verifier-clock-smoke'
unset VERIFIER_ARTEFACTS_CONSUMED

# Freeze only the wall clock, so the real stamping path sees the same time on
# both dispatches. All reports, state writes and assertions remain production.
cat > "$tmp/frozen-clock" <<'SH'
unset BASH_ENV
date() {
  if [[ "$#" == 2 && "$1" == -u && "$2" == +%Y-%m-%dT%H:%M:%SZ ]]; then
    printf '%s\n' '2026-01-02T12:00:00Z'
  else
    command date "$@"
  fi
}
SH

# Simulate an unexpected nounset abort in a fixture command. Bash 3.2 can
# report one with status zero, so an ordinary failed assertion is insufficient.
cat > "$tmp/broken-sleep" <<'SH'
unset BASH_ENV
unset CLOCK_FIXTURE_UNSET
sleep() { : "${CLOCK_FIXTURE_UNSET?injected verifier clock fixture abort}"; }
SH

run_smoke() {
  rc=0
  BASH_ENV="$1" /bin/bash "$smoke" > "$tmp/output" 2>&1 || rc=$?
}

case "${1:-all}" in all|frozen-clock|fixture-abort|clean) ;; *) fail "unknown case: $1";; esac

if [[ "${1:-all}" == all || "$1" == frozen-clock ]]; then
  run_smoke "$tmp/frozen-clock"
  [[ "$rc" != 0 ]] || fail "frozen clock returned zero: $(cat "$tmp/output")"
  grep -Fq 'same artefact path reused the older stamp' "$tmp/output" ||
    fail "frozen clock did not reach the second-dispatch assertion: $(cat "$tmp/output")"
  if grep -Fxq "$pass" "$tmp/output"; then fail 'frozen clock printed PASS'; fi
fi

if [[ "${1:-all}" == all || "$1" == fixture-abort ]]; then
  run_smoke "$tmp/broken-sleep"
  [[ "$rc" != 0 ]] || fail "fixture abort returned zero: $(cat "$tmp/output")"
  grep -Fq 'injected verifier clock fixture abort' "$tmp/output" ||
    fail "fixture abort never fired: $(cat "$tmp/output")"
  if grep -Fxq "$pass" "$tmp/output"; then fail 'fixture abort printed PASS'; fi
fi

if [[ "${1:-all}" == all || "$1" == clean ]]; then
  run_smoke ""
  [[ "$rc" == 0 ]] || fail "clean fixture exited $rc: $(cat "$tmp/output")"
  [[ "$(tail -n 1 "$tmp/output")" == "$pass" ]] ||
    fail "clean fixture did not finish with PASS: $(cat "$tmp/output")"
  [[ "$(grep -Fxc "$pass" "$tmp/output")" == 1 ]] || fail 'clean fixture printed duplicate PASS'
  if grep -Eq 'unbound variable|^FAIL:' "$tmp/output"; then
    fail "clean fixture printed an assertion or nounset diagnostic: $(cat "$tmp/output")"
  fi
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: verifier-clock-completion-contract-smoke\n'
