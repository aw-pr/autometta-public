#!/usr/bin/env bash
# Frozen contract for stage card 406. The landing smoke's git stand-in finds
# the subcommand wherever git's global options sit, and a fault that never
# fires fails the smoke by name.
#
# Usage: landing-smoke-finds-the-rebase-contract-smoke.sh [landing | fires | quiet | forwards | missed ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 406-landing-smoke-finds-the-rebase: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/406-landing-smoke-finds-the-rebase.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_NOTIFY=0
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME"
smoke=reassessment-landing-smoke.sh
faults='for fault in reject ref-refusal interrupt charge checkout published chmod conflict unrelated rebase completion; do'
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }

# The smoke as it ships, against the tick as it ships. Every case is named, so
# a dropped fault is not a pass.
case_landing() {
  local line rc=0
  bash "$root/scripts/$smoke" >"$scratch/landing.out" 2>&1 </dev/null || rc=$?
  [[ "$rc" == 0 ]] || die "$smoke exits $rc: $(tail -n 1 "$scratch/landing.out")"
  while IFS= read -r line; do
    grep -qxF "$line" "$scratch/landing.out" || die "$smoke does not print '$line'"
  done <<'LINES'
PASS reject and authorised requeue
PASS ref-refusal and authorised requeue
PASS interrupt and authorised requeue
PASS charge and retry
PASS checkout and retry
PASS published and retry
PASS preserved chmod
PASS preserved conflict
PASS preserved unrelated
PASS rebase and retry
PASS completion and retry
LINES
}

# A copy of the harness whose smoke runs only its rebase case, and whose tick
# ends with the lines on stdin. They replace the landing the smoke calls, so
# they run with the smoke's own stand-in in force.
make_tree() {
  tree="$scratch/$1"
  mkdir "$tree"
  cp -R "$root/scripts" "$root/schemas" "$root/templates" "$tree/"
  grep -qxF "$faults" "$tree/scripts/$smoke" || die "the fault list in $smoke changed"
  awk -v list="$faults" '$0 == list {print "for fault in rebase; do"; next} {print}' \
    "$root/scripts/$smoke" >"$tree/scripts/$smoke"
  cat >>"$tree/scripts/tick.sh"
}

# Hand the stand-in literal git commands and record, for each, the outcome
# wanted, the outcome seen and git's own exit status.
probe() {
  [[ ! -s "$scratch/probes" ]] || return 0
  export PROBES="$scratch/probes"
  make_tree probe <<'DRIVER'
consume_verifier_artefact() {
  local at; at="$(worktree_path_for_stage "$1" "$3")"
  mkdir "$at/rebase"; cd "$at"
  crash_tick() { fired=fires; }
  try() {
    local want="$1" rc=0 IFS=' '; LANDING_FAULT="$2"; shift 2; fired=quiet
    git "$@" >/dev/null 2>&1 || rc=$?
    printf '%s|%s|%s|%s: git %s\n' "$want" "$fired" "$rc" "$LANDING_FAULT" "$*" >>"$PROBES"
  }
  try fires rebase -c maintenance.auto=false -C . rebase HEAD
  try fires rebase -C . rebase HEAD
  try fires rebase rebase HEAD
  try fires rebase -C . -c maintenance.auto=false rebase HEAD
  try fires rebase --no-pager -c maintenance.auto=false -c gc.auto=0 -C . rebase HEAD
  try fires published update-ref HEAD HEAD
  try fires published -c maintenance.auto=false -C . update-ref HEAD HEAD
  try fires checkout update-ref HEAD HEAD
  try fires checkout -c maintenance.auto=false -C . update-ref HEAD HEAD
  try quiet rebase log --grep rebase -1
  try quiet rebase -c maintenance.auto=false -C . log --grep rebase -1
  try quiet rebase -C rebase status
  try quiet rebase -C . update-ref HEAD HEAD
  try quiet none -c maintenance.auto=false -C . rebase HEAD
  try quiet published -c maintenance.auto=false -C . rebase HEAD
  try quiet published -C . update-ref refs/heads/probe HEAD
  # Every option, value, space and empty word reaches git as it was given.
  LANDING_FAULT=rebase
  { git -c 'probe.words=two  words' -C . config probe.words
    git -C rebase rev-parse --show-prefix
    git -c maintenance.auto=false -C . rev-parse --sq-quote 'two  words' '' last
  } >"$PROBES.forwarded" 2>&1 || true
  echo done >>"$PROBES"
  kill -KILL "$$"
}
DRIVER
  bash "$tree/scripts/$smoke" >"$scratch/probe.out" 2>&1 </dev/null || true
  [[ "$(tail -n 1 "$PROBES" 2>/dev/null)" == done ]] || die "setup: the probes did not finish: $(tail -n 1 "$scratch/probe.out")"
}
judge() {
  local want seen rc what n=0
  while IFS='|' read -r want seen rc what; do
    [[ "$want" == "$1" ]] || continue
    n=$((n + 1))
    [[ "$rc" == 0 ]] || die "setup: git failed ($rc) under $what"
    [[ "$seen" == "$want" ]] || die "the stand-in is $seen, want $want, under $what"
  done <"$scratch/probes"
  [[ "$n" == "$2" ]] || die "setup: $n probes judged, want $2"
}
case_fires() { probe; judge fires 9; }
case_quiet() { probe; judge quiet 7; }
case_forwards() {
  local want seen
  probe
  want="$(printf '%s\n' 'two  words' rebase/ " 'two  words' '' 'last'")"
  seen="$(cat "$scratch/probes.forwarded")"
  [[ "$seen" == "$want" ]] || die "git did not get its arguments unchanged: $(tr '\n' '|' <<<"$seen")"
}

# With the stand-in switched off the landing completes in one go. The smoke
# must say so, and not stumble on a later read.
case_missed() {
  local rc=0
  make_tree missed <<'DRIVER'
eval "$(declare -f consume_verifier_artefact | sed '1s/consume_verifier_artefact/unfaulted_landing/')"
consume_verifier_artefact() {
  git() { command git "$@"; }
  unfaulted_landing "$@"
}
DRIVER
  bash "$tree/scripts/$smoke" >"$scratch/missed.out" 2>&1 </dev/null || rc=$?
  grep -qF 'stage 01-test PASS: rebased disjoint' "$scratch/missed.out" || die "setup: the unfaulted landing did not rebase"
  [[ "$rc" == 1 ]] || die "$smoke exits $rc when the rebase fault never fires, want 1"
  [[ "$(tail -n 1 "$scratch/missed.out")" == 'FAIL rebase: the fault did not fire' ]] ||
    die "$smoke does not name the fault that never fired: $(tail -n 1 "$scratch/missed.out")"
}

selected=("$@"); (( $# )) || selected=(fires quiet forwards missed landing)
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
printf 'PASS: 406-landing-smoke-finds-the-rebase (%s cases)\n' "${#selected[@]}"
