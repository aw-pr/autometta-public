#!/usr/bin/env bash
# Frozen contract for stage card 485. The tick rebased a verified stage but
# could not move the base, a person merged the run branch, and the reaper closes
# the record. The head from before the rebase and the rebased tip both stay.
# Runs the real landing and the real reaper in throwaway repositories, offline.
#
# Usage: reaper-keeps-the-pre-rebase-head-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 485-reaper-keeps-the-pre-rebase-head: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/485-reaper-keeps-the-pre-rebase-head.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_NOTIFY=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$AUTOMETTA_HOME"
case "$only" in ''|fast-forward|merge-commit|not-rebased|branch-moved) ;; *) fail "no case named $only" ;; esac
script_dir="$root/scripts"
source "$root/scripts/tick.sh"

field() { state_json "$repo/state/state.yaml" | jq -r ".stages[0]$1 // empty"; }
tip() { git -C "$repo" rev-parse "$1"; }
want() { [[ -n "$3" && "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
# parked NAME BASE-CHANGE: a verified change to work.txt meets a base that has
# gained a commit to BASE-CHANGE, and the real landing parks it as awaiting.
# With other.txt it is rebased first, and an operator's edit in the checkout
# stops the fast-forward. With work.txt the two overlap and nothing is rebased.
parked() {
  name="$1" repo="$scratch/$1" stage="11-$1"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  mkdir -p "$repo/state/verifiers"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Smoke
  git -C "$repo" config user.email smoke@local
  printf 'state/\n' >"$repo/.gitignore"
  printf 'one\ntwo\nthree\n' | tee "$repo/work.txt" >"$repo/other.txt"
  git -C "$repo" add .
  git -C "$repo" commit -qm fixture
  dispatched="$(tip dev)"
  printf '{"current_stage":"%s","stages":[{"id":"%s","status":"in_progress","worker":"Codex Smoke <codex-smoke@local>","verifier":"Claude Smoke <claude-smoke@local>","base_branch":"dev","dispatch_base_tip":"%s"}]}\n' \
    "$stage" "$stage" "$dispatched" >"$repo/state/state.yaml"
  printf '{"consecutive_failures":0}\n' >"$repo/state/budget.json"
  git -C "$repo" worktree add -q -b "autometta/$stage" "$work" dev
  printf 'verified\n' >>"$work/work.txt"
  printf 'base moved\n' >>"$repo/$2"
  git -C "$repo" commit -qam base-moves
  jq -n '{overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$stage.json"
  [[ "$2" == work.txt ]] || printf 'operator edit\n' >"$repo/work.txt"
  _process_verifier_artefact "$repo" "$repo/state/state.yaml" "$stage" "state/verifiers/$stage.json" "" >"$scratch/log" 2>&1 \
    || fail "$name: setup: the landing failed: $(tail -n 1 "$scratch/log")"
  git -C "$repo" checkout -q -- work.txt
  want "$name: setup: integration" "$(field .integration.state)" awaiting
  head="$(field .integration.head)" rebased="$(field .integration.rebased_tip)" commit="$(field .commit)"
}
# The rebase is recorded as the tick records it, so the case starts from a
# record that holds two different commits.
was_rebased() {
  want "$name: setup: the recorded rebased tip" "$rebased" "$(tip "autometta/$stage")"
  want "$name: setup: the parent of the recorded head" "$(git -C "$repo" rev-parse "$head^")" "$dispatched"
  [[ "$head" != "$rebased" ]] || fail "$name: setup: the landing was not rebased"
}
closed_by_the_reaper() {
  git -C "$repo" merge-base --is-ancestor "autometta/$stage" dev || fail "$name: setup: the run branch is not on dev"
  local before
  before="$(shasum -a 256 <"$repo/state/state.yaml")"
  bash "$root/scripts/reap-worktrees.sh" "$repo" --dry-run >"$scratch/log" 2>&1 || fail "$name: the dry run failed: $(tail -n 1 "$scratch/log")"
  want "$name: state.yaml after a dry run" "$(shasum -a 256 <"$repo/state/state.yaml")" "$before"
  bash "$root/scripts/reap-worktrees.sh" "$repo" >"$scratch/log" 2>&1 || fail "$name: the reaper failed: $(tail -n 1 "$scratch/log")"
  want "$name: integration.state" "$(field .integration.state)" merged
  want "$name: integration.base_branch" "$(field .integration.base_branch)" dev
  want "$name: integration.run_branch" "$(field .integration.run_branch)" "autometta/$stage"
  want "$name: commit" "$(field .commit)" "$commit"
  [[ ! -e "$work" ]] || fail "$name: the run worktree was not collected"
}
both_kept() {
  want "$name: integration.head" "$(field .integration.head)" "$head"
  want "$name: integration.rebased_tip" "$(field .integration.rebased_tip)" "$rebased"
  want "$name: integration.rebased" "$(field .integration.rebased)" true
}
# As before this card: the run tip is the head, and no rebase is claimed.
head_is() {
  want "$name: integration.head" "$(field .integration.head)" "$1"
  state_json "$repo/state/state.yaml" | jq -e '.stages[0].integration
    | has("rebased") and .rebased == null and has("rebased_tip") and .rebased_tip == null' >/dev/null \
    || fail "$name: rebased and rebased_tip are not both null: $(state_json "$repo/state/state.yaml" | jq -c '.stages[0].integration')"
}

if [[ -z "$only" || "$only" == fast-forward ]]; then
  parked fast-forward other.txt
  was_rebased
  git -C "$repo" merge -q --ff-only "autometta/$stage"
  closed_by_the_reaper
  both_kept
  printf 'PASS fast-forward\n'
fi

# The base moved once more before the person merged, so dev's tip is neither
# commit of the record.
if [[ -z "$only" || "$only" == merge-commit ]]; then
  parked merge-commit other.txt
  was_rebased
  printf 'again\n' >>"$repo/other.txt"
  git -C "$repo" commit -qam base-moves-again
  git -C "$repo" merge -q --no-edit "autometta/$stage"
  closed_by_the_reaper
  both_kept
  printf 'PASS merge-commit\n'
fi

if [[ -z "$only" || "$only" == not-rebased ]]; then
  parked not-rebased work.txt
  want "not-rebased: setup: the recorded head" "$head" "$(tip "autometta/$stage")"
  want "not-rebased: setup: no rebased tip" "[$rebased]" "[]"
  git -C "$repo" merge -q -s ours --no-edit "autometta/$stage"
  closed_by_the_reaper
  head_is "$head"
  printf 'PASS not-rebased\n'
fi

# A person committed to the run branch after the record was written, so its
# rebased tip is not the tip that was merged.
if [[ -z "$only" || "$only" == branch-moved ]]; then
  parked branch-moved other.txt
  was_rebased
  printf 'by hand\n' >>"$work/work.txt"
  git -C "$work" commit -qam by-hand
  moved="$(tip "autometta/$stage")"
  git -C "$repo" merge -q --ff-only "autometta/$stage"
  closed_by_the_reaper
  head_is "$moved"
  printf 'PASS branch-moved\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: reaper-keeps-the-pre-rebase-head\n'
