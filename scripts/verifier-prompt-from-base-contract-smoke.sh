#!/usr/bin/env bash
# Frozen contract for stage card 397. A single CLI verifier's prompt is
# rendered from the verifier template on the stage's dispatch base, so a
# candidate that edits templates/verifier-prompt.md is not judged by its own
# words.
#
# The real spawn-verifier.sh renders every prompt: in dry-run mode, and once
# into the argv of a stand-in for op-fetch. No agent, network or provider.
#
# Usage: verifier-prompt-from-base-contract-smoke.sh [case ...]
#   cases: edited committed unusable deleted added rebased missing_base unchanged no_base
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 397-verifier-prompt-from-base: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/397-verifier-prompt-from-base.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0 AUTOMETTA_ROOT="$root"
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_ESCALATIONS="$scratch/escalations"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
unset AUTOMETTA_DRY_RUN AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$scratch/bin"
export ARGV="$scratch/argv"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"$ARGV.tmp"\nmv "$ARGV.tmp" "$ARGV"\n' >"$scratch/bin/op-fetch"
printf '#!/bin/sh\nexit 0\n' >"$scratch/bin/claude"
chmod +x "$scratch"/bin/*
export PATH="$scratch/bin:$PATH"
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }
id=20-check
template=templates/verifier-prompt.md
base_rule='Fixture rule of the dispatch base.'
own_rule='Fixture rule of the candidate.'
note='verifier prompt rendered from the dispatch base'

# fixture [no-template]: a subscriber whose dev holds the template with
# $base_rule, and the stage's run worktree at that commit.
fixture() {
  repo="$scratch/$case_name/repo"
  work="$scratch/$case_name/work"
  mkdir -p "$repo/stage-cards" "$repo/templates" "$repo/state/verifiers" "$repo/state/logs"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\n' >"$repo/.gitignore"
  printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** None\n' "$id" >"$repo/stage-cards/$id.md"
  [[ "${1:-}" == no-template ]] || { cat "$root/$template"; printf '\n%s\n' "$base_rule"; } >"$repo/$template"
  git -C "$repo" add -A
  git -C "$repo" commit -qm base
  tip="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" worktree add -q -b "autometta/$id" "$work" dev
  # The base moves on while the stage runs. Its template is not the stage's either.
  printf '\nA rule that landed later.\n' >>"$repo/$template"
  git -C "$repo" add -A
  git -C "$repo" commit -qm later
  row ''
}
# row FIELDS: the stage row, with the recorded dispatch base unless $tip is empty.
row() {
  {
    printf 'version: 1\ncurrent_stage: %s\nstages:\n  - id: %s\n    status: in_progress\n    base_branch: dev\n' "$id" "$id"
    [[ -z "$tip" ]] || printf '    dispatch_base_tip: "%s"\n' "$tip"
    printf '%s' "$1"
  } >"$repo/state/state.yaml"
}
candidate() { mkdir -p "$work/templates"; { cat "$root/$template"; printf '\n%s\n' "$own_rule"; } >"$work/$template"; }
render() {
  rc=0
  AUTOMETTA_DRY_RUN=1 "$root/scripts/spawn-verifier.sh" "$work/stage-cards/$id.md" "$repo" "$work" >"$scratch/prompt" 2>"$scratch/err" </dev/null || rc=$?
}
from_base() {
  (( rc == 0 )) || die "$1: the dispatch was refused: $(tail -n 1 "$scratch/err")"
  ! grep -qF "$own_rule" "$scratch/prompt" || die "$1: the prompt carries the candidate's own rule"
  ! grep -qF 'A rule that landed later.' "$scratch/prompt" || die "$1: the prompt comes from the tip of dev, not from the dispatch base"
  grep -qF "$base_rule" "$scratch/prompt" || die "$1: the prompt does not carry the dispatch base's rule"
}
says_so() {
  grep -F "$note" "$scratch/err" | grep -F "${tip:0:8}" | grep -F "$template" | grep -qF "$id" ||
    die "$1: the log does not name the stage, the base and the template"
}

case_edited() {
  local i
  fixture; candidate
  render; from_base 'an uncommitted edit'; says_so 'an uncommitted edit'
  # The prompt that an agent receives, not only the one a dry run prints.
  "$root/scripts/spawn-verifier.sh" "$work/stage-cards/$id.md" "$repo" "$work" >/dev/null 2>"$scratch/err" </dev/null || die "setup: the dispatch failed: $(tail -n 1 "$scratch/err")"
  for i in $(seq 200); do [[ ! -e "$ARGV" ]] || break; sleep 0.1; done
  [[ -s "$ARGV" ]] || die "setup: no agent was started"
  mv "$ARGV" "$scratch/prompt"
  from_base 'a launched verifier'; says_so 'a launched verifier'
}
# A repair candidate is a commit, and its row carries a reassessment.
case_committed() {
  fixture; candidate
  git -C "$work" commit -qam candidate
  render; from_base 'a committed edit'; says_so 'a committed edit'
  row $'    reassessment:\n      candidate: fixture\n'
  render; from_base 'a reassessed commit'; says_so 'a reassessed commit'
}
# The field check reads the text that is rendered, so an edit that no renderer
# understands is for the verifier to judge, not a launch failure.
case_unusable() {
  fixture; candidate
  printf '\n<<unknown-field>>\n' >>"$work/$template"
  render; from_base 'a candidate with an unknown field'
}
case_deleted() {
  fixture; rm "$work/$template"
  render; from_base 'a deleted template'; says_so 'a deleted template'
}
# The base has no template, so the harness's own is the fallback it always was.
case_added() {
  fixture no-template; candidate
  render
  (( rc == 0 )) || die "the dispatch was refused: $(tail -n 1 "$scratch/err")"
  ! grep -qF "$own_rule" "$scratch/prompt" || die "the prompt carries the rule of a template that the candidate added"
  grep -qF '## Output contract' "$scratch/prompt" || die "the prompt does not come from the harness's template"
  says_so 'an added template'
}
# land RULE: another stage lands a rule in the template on dev.
land() {
  printf '\n%s\n' "$1" >>"$repo/$template"
  git -C "$repo" commit -qam "$1"
}
# The rebase of a pipeline tail moves its worktree onto the landed head and
# leaves dispatch_base_tip at the old commit. The tail is judged by the template
# it now sits on, and a rule that the head landed is not the tail's edit.
case_rebased() {
  local head
  fixture
  head="$(git -C "$repo" rev-parse HEAD)"
  land 'A rule that landed beside the head.'
  git -C "$work" rebase -q dev
  land 'A rule that landed after the rebase.'
  row "    pair_rebased_onto: \"$head\""$'\n'
  render
  (( rc == 0 )) || die "the dispatch was refused: $(tail -n 1 "$scratch/err")"
  grep -qF 'A rule that landed beside the head.' "$scratch/prompt" || die "a rebased tail is not judged by the template it sits on"
  ! grep -qF 'A rule that landed after the rebase.' "$scratch/prompt" || die "a rebased tail is judged by the tip of dev"
  ! grep -qF "$note" "$scratch/err" || die "the log blames a rebased tail for a rule that its head landed"
  tip="$(git -C "$work" rev-parse HEAD)"
  candidate; git -C "$work" commit -qam candidate
  render
  (( rc == 0 )) || die "the edited tail was refused: $(tail -n 1 "$scratch/err")"
  ! grep -qF "$own_rule" "$scratch/prompt" || die "a rebased tail: the prompt carries the candidate's own rule"
  grep -qF 'A rule that landed beside the head.' "$scratch/prompt" || die "an edited rebased tail is not judged by the template it sits on"
  says_so 'an edited rebased tail'
}
# A recorded base that git cannot read is not a reason to trust the candidate.
case_missing_base() {
  fixture; candidate
  tip="$(printf '%040d' 7)"
  row ''
  render
  (( rc == 1 )) || die "an unreadable dispatch base exits $rc, not 1"
  ! grep -q '[^[:space:]]' "$scratch/prompt" || die "an unreadable dispatch base still renders a prompt"
  grep -F "$tip" "$scratch/err" | grep -qF "$template" || die "the refusal does not name the base and the template"
}

# Controls. A candidate that leaves the template alone renders as before, with
# no note, and so does a dispatch with no recorded base.
case_unchanged() {
  fixture
  printf 'work\n' >"$work/out.txt"
  render; from_base 'an unchanged template'
  ! grep -qF "$note" "$scratch/err" || die "the log reports an edited template where there is none"
}
case_no_base() {
  fixture; candidate; tip=''; row ''
  render
  (( rc == 0 )) || die "the dispatch was refused: $(tail -n 1 "$scratch/err")"
  grep -qF "$own_rule" "$scratch/prompt" || die "a dispatch with no recorded base does not use the worktree's template"
  ! grep -qF "$note" "$scratch/err" || die "the log names a dispatch base where none is recorded"
}

selected=("$@"); (( $# )) || selected=(edited committed unusable deleted added rebased missing_base unchanged no_base)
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
printf 'PASS: 397-verifier-prompt-from-base (%s cases)\n' "${#selected[@]}"
