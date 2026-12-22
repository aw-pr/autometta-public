#!/usr/bin/env bash
# Frozen contract test for stage card 358: the parallel runner at the end of
# scripts/stacked-start-contract-smoke.sh reports what each case did, even
# when the shell has lost or replaced the status that `wait PID` returns.
# /bin/bash 3.2 does that when a later child is given a finished case's pid.
# The real runner is driven with stub cases and a `wait` that answers as that
# bash does after the reuse, so no pid has to wrap. Offline, no agent, no ps.
# Run one case with: $0 <case-name>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/358-stacked-start-runner-keeps-exit-status.md
fail() { echo "FAIL: 358-stacked-start-runner: $1: $2" >&2; exit 1; }

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/user" AUTOMETTA_HOME="$tmp/home" PHAT_CONTROLLER_HOME="$tmp/home" STUB="$tmp/stub"
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$tmp/tree"
cp -R "$root/scripts" "$root/schemas" "$root/templates" "$tmp/tree/"
source_smoke="$root/scripts/stacked-start-contract-smoke.sh"
driven="$tmp/tree/scripts/driven-smoke.sh"

# drive BODY CASE...: put BODY, which redefines cases and may redefine wait,
# just ahead of the case list of a copy of the smoke, and run the named cases.
# Sets rc; output is in $tmp/out and $tmp/err.
drive() {
  local body="$1"
  shift
  [[ "$(grep -c '^all_cases=(' "$source_smoke")" == 1 ]] || fail setup "the smoke does not declare its case list exactly once"
  rm -rf "$STUB"
  mkdir "$STUB"
  printf '%s\n' "$body" >"$tmp/body"
  awk -v body="$tmp/body" '/^all_cases=\(/ { while ((getline line < body) > 0) print line } { print }' \
    "$source_smoke" >"$driven"
  rc=0
  bash "$driven" "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
}
said() { printf 'exit %s, said: %s' "$rc" "$(cat "$tmp/out" "$tmp/err" | tail -n 2 | tr '\n' ' ' | cut -c1-240)"; }

# What `wait PID` answers once the pid has been reused. A bare `wait` still
# waits for every child and returns 0, as bash defines it.
lying_wait() {
  printf 'wait() { builtin wait "$@" 2>/dev/null || true; (( $# == 0 )) || return %s; }\n' "$1"
}
passing='case_adm_ok() { : >"$STUB/adm-ok"; }
case_adm_no_dep() { : >"$STUB/adm-no-dep"; }'
failing='case_adm_values() { : >"$STUB/adm-values"; printf "STUB-REASON\n" >&2; exit 7; }'

# Status lost: 127, "not a child of this shell". Green cases stay green.
case_lost_status_of_a_pass() {
  drive "$passing
$(lying_wait 127)" adm-ok adm-no-dep
  [[ -e "$STUB/adm-ok" && -e "$STUB/adm-no-dep" ]] || fail lost_status_of_a_pass "setup: the stubs did not run; $(said)"
  (( rc == 0 )) || fail lost_status_of_a_pass "two passing cases failed when wait lost their status; $(said)"
}

# Status replaced: 0, the reusing child's own. A red case stays red.
case_replaced_status_of_a_fail() {
  drive "$passing
$failing
$(lying_wait 0)" adm-ok adm-values adm-no-dep
  [[ -e "$STUB/adm-values" ]] || fail replaced_status_of_a_fail "setup: the failing stub did not run; $(said)"
  (( rc != 0 )) || fail replaced_status_of_a_fail "a case that exited 7 passed when wait answered 0; $(said)"
  grep -Fq 'adm-values: STUB-REASON' "$tmp/err" || fail replaced_status_of_a_fail "the failing case and its reason are not reported; $(said)"
}

# A case killed outright cannot report for itself, and is not a pass.
case_killed_case_is_not_a_pass() {
  drive "$passing
case_adm_values() { : >\"\$STUB/adm-values\"; kill -9 \"\$(exec sh -c 'echo \$PPID')\"; sleep 5; }
$(lying_wait 0)" adm-ok adm-values
  [[ -e "$STUB/adm-values" ]] || fail killed_case_is_not_a_pass "setup: the killed stub did not run; $(said)"
  (( rc != 0 )) || fail killed_case_is_not_a_pass "a case killed by a signal passed; $(said)"
  grep -Fq 'adm-values:' "$tmp/err" || fail killed_case_is_not_a_pass "the killed case is not named; $(said)"
}

# With an honest wait the runner behaves as it did.
case_honest_wait() {
  drive "$passing" adm-ok adm-no-dep
  (( rc == 0 )) || fail honest_wait "two passing cases failed; $(said)"
  grep -Eq '^PASS \(partial, 2 of [0-9]+ cases: adm-ok adm-no-dep\): 206-stacked-start$' "$tmp/out" \
    || fail honest_wait "the partial PASS line changed; $(said)"
  drive "$passing
$failing" adm-ok adm-values adm-no-dep
  (( rc == 1 )) || fail honest_wait "a failing case did not exit 1; $(said)"
  grep -Fxq 'FAIL: 206-stacked-start: adm-values: STUB-REASON' "$tmp/err" \
    || fail honest_wait "the FAIL line does not name just the failing case and its reason; $(said)"
}

# errexit stays live inside a case.
case_errexit_is_live() {
  drive 'case_adm_ok() { false; : >"$STUB/ran-on"; }' adm-ok
  (( rc != 0 )) || fail errexit_is_live "a case whose command failed passed; $(said)"
  [[ ! -e "$STUB/ran-on" ]] || fail errexit_is_live "a case ran on past a failed command"
}

# Cases still run side by side, eight at a time at most.
case_eight_at_a_time() {
  local names=(adm-ok adm-no-dep adm-values start start-quiet hold s4 s6 s7 awaiting) name body='' peak
  for name in "${names[@]}"; do body+="case_${name//-/_}() { stub_busy $name; }"$'\n'; done
  drive "stub_busy() { : >\"\$STUB/on-\$1\"; ls \"\$STUB\" | grep -c '^on-' >\"\$STUB/peak-\$1\"; sleep 1; rm \"\$STUB/on-\$1\"; }
$body" "${names[@]}"
  (( rc == 0 )) || fail eight_at_a_time "ten passing cases failed; $(said)"
  peak="$(cat "$STUB"/peak-* | sort -n | tail -n 1)"
  (( peak > 1 && peak <= 8 )) || fail eight_at_a_time "the most cases seen running at once was $peak, want 2 to 8"
}

cases=(lost_status_of_a_pass replaced_status_of_a_fail killed_case_is_not_a_pass honest_wait errexit_is_live
  eight_at_a_time)
if (( $# )); then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "$1" "unknown case"
  cases=("$1")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 358-stacked-start-runner"
