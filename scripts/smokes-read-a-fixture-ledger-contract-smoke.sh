#!/usr/bin/env bash
# Frozen contract test for stage card 356: the hook and ledger smokes read a
# fixture ledger. Each case runs the real smokes from a private copy of this
# tree whose own memory/proposals.jsonl is planted here, so that file stands
# for the live ledger and the checkout's real one is never opened. Offline.
# Run one case with: $0 <case-name>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/356-smokes-read-a-fixture-ledger.md
fail() { echo "FAIL: 356-smokes-read-a-fixture-ledger: $1: $2" >&2; exit 1; }

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'chmod -R u+rw "$tmp" 2>/dev/null || true; rm -rf "$tmp"' EXIT
export HOME="$tmp/user" AUTOMETTA_HOME="$tmp/home" PHAT_CONTROLLER_HOME="$tmp/home"
export GIT_CONFIG_GLOBAL="$tmp/user/gitconfig" GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_AGENT='Fixture Recorder <fixture-recorder@local>' AUTOMETTA_NOTIFY=0
unset PROPOSALS_LEDGER_PATH AUTOMETTA_ROOT GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$tmp/shim"
printf 'version: 1\n' >"$AUTOMETTA_HOME/config.yaml"
git config --global user.name Fixture
git config --global user.email fixture@local

advice='PLANTED-LIVE-ADVICE'
recurrence='ledger-recurrence-event-contract-smoke.sh'
lookup='lesson-lookup-and-ledger-guard-contract-smoke.sh'

# new_tree NAME: a checkout of the tree under test. $tree is its root and
# $live its planted ledger, holding seven lessons every orchestration chat
# gets. The hook shows three a turn, so some are still owed on the second.
new_tree() {
  local part n
  tree="$tmp/$1"
  mkdir -p "$tree/memory"
  for part in bin docs schemas scripts skills templates CLAUDE.md MANUAL.md README.md; do
    cp -R "$root/$part" "$tree/"
  done
  live="$tree/memory/proposals.jsonl"
  for n in 1 2 3 4 5 6 7; do
    PROPOSALS_LEDGER_PATH="$live" "$tree/scripts/proposals.sh" add --title "Planted lesson $n" --kind skill \
      --target skills/autometta-escalations/SKILL.md --capability orchestration --share-advice --repo autometta \
      --change 'Fixture lesson standing in for live ledger advice.' --evidence 'fixture-note#1' \
      --advice "$advice-$n" >/dev/null || fail setup "the planted ledger was not written"
  done
  git init -q "$tree"
  git -C "$tree" add -A
  git -C "$tree" commit -qm fixture
}

# smoke ARGS...: run one of the tree's smokes. Sets rc and leaves its output in
# $out.
smoke() {
  local script="$1"
  shift
  out="$tmp/out"
  rc=0
  bash "$tree/scripts/$script" "$@" >"$out" 2>&1 || rc=$?
}
why() { grep -E '^(FAIL|AssertionError|cksum|cp|bash|fatal)|Permission denied' "$out" | tail -n 2 | tr '\n' ' ' | cut -c1-300; }

# The plant reaches a hook that names no ledger, so a green hook case below
# means the tests supplied their own.
case_plant_is_live() {
  new_tree plant
  mkdir "$tmp/plain-repo"
  "$tree/scripts/proposals.sh" match "$tmp/plain-repo" --role orchestrator --json >"$tmp/match" 2>&1 \
    || fail plant_is_live "match failed: $(head -n 1 "$tmp/match")"
  [[ "$(jq '[.[] | select(.advice | startswith("'"$advice"'"))] | length' "$tmp/match")" == 7 ]] \
    || fail plant_is_live "an orchestration chat does not get the seven planted lessons by default"
}

case_headless_delivery() {
  new_tree headless
  smoke hermetic-smokes-contract-smoke.sh headless-delivery
  (( rc == 0 )) || fail headless_delivery "exit $rc with advice in the live ledger: $(why)"
  grep -Fxq 'PASS: headless-delivery' "$out" || fail headless_delivery "the case did not report its own PASS"
}

case_hook_history() {
  new_tree history
  smoke bounded-hook-history-smoke.sh
  (( rc == 0 )) || fail hook_history "exit $rc with advice in the live ledger: $(why)"
  grep -Fq 'Ran 3 tests' "$out" || fail hook_history "the smoke did not run its three tests"
}

# A neighbour appends to the live ledger after every checksum the smoke takes.
neighbour() {
  local where="$1" script="$2" arg="$3" real
  new_tree "$where"
  real="$(command -v cksum)"
  printf '#!/bin/bash\n"%s" "$@"\nrc=$?\nprintf "\\n" >>"%s"\nexit "$rc"\n' "$real" "$live" >"$tmp/shim/cksum"
  chmod +x "$tmp/shim/cksum"
  PATH="$tmp/shim:$PATH" smoke "$script" "$arg"
  rm "$tmp/shim/cksum"
  (( rc == 0 )) || fail "$where" "exit $rc when a neighbour appends to the live ledger: $(why)"
}
case_recurrence_neighbour() { neighbour recurrence_neighbour "$recurrence" records_on_open; }
case_lookup_neighbour() { neighbour lookup_neighbour "$lookup" plain_heading_control; }

# None of the four opens the live ledger at all.
case_live_unread() {
  new_tree unread
  chmod 000 "$live"
  if cat "$live" >/dev/null 2>&1; then fail live_unread "setup: this user can read a mode 000 file"; fi
  smoke hermetic-smokes-contract-smoke.sh headless-delivery
  (( rc == 0 )) || fail live_unread "headless-delivery: exit $rc with an unreadable live ledger: $(why)"
  smoke bounded-hook-history-smoke.sh
  (( rc == 0 )) || fail live_unread "bounded-hook-history: exit $rc with an unreadable live ledger: $(why)"
  smoke "$recurrence" records_on_open
  (( rc == 0 )) || fail live_unread "$recurrence: exit $rc with an unreadable live ledger: $(why)"
  smoke "$lookup" plain_heading_control
  (( rc == 0 )) || fail live_unread "$lookup: exit $rc with an unreadable live ledger: $(why)"
}

# The frozen claim keeps its teeth: a writer that also appends to its own
# tree's ledger still fails both smokes there, and never reaches the live one.
teeth() {
  local where="$1" script="$2" arg="$3" before
  new_tree "$where"
  awk '{ print }
       index($0, "printf") && index($0, ">> \"$ledger_path\"") {
         print "  leak=\"$repo_root/memory/proposals.jsonl\"; mkdir -p \"$repo_root/memory\""
         print "  [[ \"$ledger_path\" -ef \"$leak\" ]] || printf \"%s\\n\" \"$line\" >> \"$leak\""; n++ }
       END { exit n != 1 }' "$tree/scripts/proposals.sh" >"$tmp/leaky" \
    || fail "$where" "setup: the append line in proposals.sh was not found exactly once"
  cat "$tmp/leaky" >"$tree/scripts/proposals.sh"
  before="$(cat "$live")"
  smoke "$script" "$arg"
  (( rc != 0 )) || fail "$where" "a writer that leaks into its own tree's ledger passed"
  grep -Fq 'live_ledger_untouched' "$out" || fail "$where" "the leak failed elsewhere: $(why)"
  [[ "$(cat "$live")" == "$before" ]] || fail "$where" "the leak reached the live ledger, not a fixture"
}
case_recurrence_teeth() { teeth recurrence_teeth "$recurrence" records_on_open; }
case_lookup_teeth() { teeth lookup_teeth "$lookup" plain_heading_control; }

cases=(plant_is_live headless_delivery hook_history recurrence_neighbour lookup_neighbour
  live_unread recurrence_teeth lookup_teeth)
if (( $# )); then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "$1" "unknown case"
  cases=("$1")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 356-smokes-read-a-fixture-ledger"
