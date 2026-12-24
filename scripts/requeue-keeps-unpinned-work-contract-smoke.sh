#!/usr/bin/env bash
# Frozen contract for stage card 364. A requeue refuses, before it changes
# anything, while the stage's run worktree or run branch holds work that no
# other ref carries.
#
# Usage: requeue-keeps-unpinned-work-contract-smoke.sh [controls | case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 364-requeue-keeps-unpinned-work: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/364-requeue-keeps-unpinned-work.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset AUTOMETTA_REPAIR_SESSION CODEX_THREAD_ID CLAUDE_CODE_SESSION_ID
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME/tick-requests" "$AUTOMETTA_ESCALATIONS"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
stage=71-held
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }

# A stalled stage whose run worktree stands on the dispatch base with the
# harness's own state and node_modules links in it. Nothing is preserved.
fixture() {
  local box="$scratch/$case_name"
  repo="$box/repo" work="$box/repo-run-$stage" yaml="$box/repo/state/state.yaml" out="$box/out"
  mkdir -p "$repo/stage-cards" "$repo/state/envelopes" "$repo/node_modules"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  printf 'node_modules/\nbuild/\n' >"$repo/.gitignore"
  printf 'first\n' >"$repo/tracked.txt"
  printf '# Stage card 71: fixture\n\n## Deliverables\n\n1. `tracked.txt`\n' >"$repo/stage-cards/$stage.md"
  git -C "$repo" add .gitignore tracked.txt stage-cards
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" worktree add -q -b "autometta/$stage" "$work" dev
  ln -s ../repo/state "$work/state"
  ln -s ../repo/node_modules "$work/node_modules"
  mkdir -p "$repo/.git/info"
  printf '/node_modules\n' >>"$repo/.git/info/exclude"
  # The tick stamps the start once the links are in place.
  jq -n --arg id "$stage" --arg base "$base" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '{version:1,current_stage:null,stages:[{id:$id,status:"stalled",
    worker:"GPT-6.2 Sol <gpt-6-2-sol@local>",verifier:"Claude Opus 5.6 <claude-opus-5-6@local>",base_branch:"dev",
    dispatch_base_tip:$base,started_at:$now,stall_marker:"worker_envelope_missing_after_exit"}]}' >"$yaml"
  printf '{"stage_id":"%s","status":"partial"}\n' "$stage" >"$repo/state/envelopes/$stage.json"
}
field() { yq -r ".stages[0].$1" "$yaml"; }
set_field() { yq -i ".stages[0] |= ($1)" "$yaml"; }
requeue() { rc=0; "$root/scripts/requeue-stage.sh" "$@" "$repo" "$stage" >"$out" 2>&1 || rc=$?; }
commit_run() { git -C "$work" add tracked.txt; git -C "$work" commit -qm "$1"; tip="$(git -C "$work" rev-parse HEAD)"; }
# What a refusal must leave alone: the state file, every envelope, the bytes of
# every file in the run worktree, refs, worktrees and the index.
picture() {
  shasum -a 256 "$yaml"
  find "$repo/state/envelopes" -type f -exec shasum -a 256 {} + | sort
  [[ ! -d "$work" ]] || find "$work" -type f -exec shasum -a 256 {} + | sort
  git -C "$repo" for-each-ref
  git -C "$repo" worktree list --porcelain
  git -C "$work" status --porcelain --ignored 2>&1 || true
}
# refused WANT ARGS...: exit 5 naming WANT and both ways on, nothing changed.
refused() {
  local want="$1" before
  shift
  before="$(picture)"
  requeue "$@"
  [[ "$rc" == 5 ]] || die "requeue exited $rc, not 5, over unpinned work: $(tail -n 1 "$out")"
  grep -qF -- "$want" "$out" || die "the refusal does not name $want"
  grep -qF 'phat-controller.sh preserve' "$out" && grep -qF -- '--discard' "$out" || die "the refusal does not name preserve and --discard"
  [[ "$(picture)" == "$before" ]] || die "the refused requeue changed the stage, its refs or its worktree"
}
requeued() {
  [[ "$rc" == 0 ]] || die "requeue exited $rc: $(tail -n 1 "$out")"
  [[ "$(field status)" == pending && ! -e "$work" ]] || die "the stage was not reset or its worktree still stands"
  ! git -C "$repo" show-ref --verify --quiet "refs/heads/autometta/$stage" || die "the run branch still stands"
}

case_tracked() {
  fixture; printf 'edited\n' >"$work/tracked.txt"
  refused tracked.txt
  refused tracked.txt --keep-budget
  set_field '.status = "superseded"'
  refused tracked.txt --force
}
case_staged() { fixture; printf 'edited\n' >"$work/tracked.txt"; git -C "$work" add tracked.txt; refused tracked.txt; }
case_untracked() { fixture; printf 'new\n' >"$work/fresh.txt"; set_field '.started_at = null'; refused fresh.txt; }
# A pin covers what was in the tree when it was made, not what came later.
case_after_pin() {
  fixture; printf 'edited\n' >"$work/tracked.txt"; commit_run attempt
  git -C "$repo" branch "wip/$stage-attempt-1" "$tip"
  set_field ".wip_commit = \"$tip\" | .wip_branch = \"wip/$stage-attempt-1\""
  printf 'later\n' >"$work/tracked.txt"
  refused tracked.txt
}
# Two commits, so that one named tip does not pass for all of them.
two_commits() {
  fixture; printf 'edited\n' >"$work/tracked.txt"; commit_run one; first="$tip"
  printf 'again\n' >"$work/tracked.txt"; commit_run two
}
both_refused() { refused "$first"; refused "$tip"; }
case_commits() {
  two_commits; both_refused
  # The same commits on a detached worktree head, with the branch left behind.
  git -C "$work" checkout -q --detach
  git -C "$repo" update-ref "refs/heads/autometta/$stage" "$base"
  both_refused
  # The branch alone, once somebody has removed the worktree.
  git -C "$repo" worktree remove --force "$work"
  git -C "$repo" update-ref "refs/heads/autometta/$stage" "$tip"
  both_refused
}
# The requeue deletes the stage's own stacked snapshot ref, so it pins nothing.
# Another stage's snapshot ref stays and does.
case_stacked_ref() {
  two_commits
  git -C "$repo" update-ref "refs/autometta/stacked/$stage" "$tip"
  both_refused
  git -C "$repo" update-ref "refs/autometta/stacked/70-other" "$tip"
  requeue; requeued
}
# A HEAD is not a ref: the next checkout there drops the commits.
case_other_head() {
  two_commits
  git -C "$repo" worktree add -q --detach "$scratch/$case_name/elsewhere" "$tip"
  both_refused
  git -C "$repo" worktree remove --force "$scratch/$case_name/elsewhere"
  git -C "$repo" checkout -q --detach "$tip"
  both_refused
}
# Status still reads, but the history below the tip does not.
case_unwalkable() {
  two_commits
  rm -f "$repo/.git/objects/${first:0:2}/${first:2}"
  git -C "$work" status --porcelain >/dev/null || die "fixture: status no longer reads"
  refused "autometta/$stage"
}
case_unreadable() { fixture; printf 'gitdir: %s/nowhere\n' "$scratch" >"$work/.git"; refused "$work"; }
case_discard() {
  fixture; printf 'edited\n' >"$work/tracked.txt"; commit_run attempt; printf 'new\n' >"$work/fresh.txt"
  requeue --discard
  requeued
  grep -qF fresh.txt "$out" && grep -qF "$tip" "$out" || die "--discard does not list what it dropped"
}
case_guidance() {
  python3 - "$root/skills/autometta-requeue/SKILL.md" <<'PY' || die "the requeue skill does not describe the refusal"
import re, sys
text = open(sys.argv[1]).read()
flat = " ".join(text.split())
procedure = " ".join(re.search(r"^## Procedure\n(.*?)^## ", text, re.M | re.S)[1].split())
refusal = re.search(r"\*\*It refuses \(exit 5.*?(?=```sh)", procedure)
if not refusal:
    sys.exit("no exit 5 passage in Procedure")
for want in ("uncommitted", "untracked", "commit", "preserve", "--discard"):
    if want not in refusal[0]:
        sys.exit("exit 5 passage omits " + want)
if "the WIP inside is discarded" in flat:
    sys.exit("the skill still says a requeue discards the work")
PY
}
# Cards 161, 194 and 228 froze the old behaviour in one call each. Each digest pinned
# here is the owner's block with `--discard` added there and nothing else changed.
# Card 436 later let four of card 228's assertions fail, which moved its second digest.
owner() {
  local smoke="$root/scripts/$1" card="$root/stage-cards/$2" where="$3" before="$4" after="$5" printed declared note want
  local gate="$root/scripts/check-contract-test-gate.sh"
  printed="$("$gate" print "$smoke")" || die "cannot digest $1"
  [[ "$printed" != "$before" ]] || die "$where of $1 is not amended"
  [[ "$printed" == "$after" ]] || die "$1 changed beyond --discard in $where: $printed"
  declared="$("$gate" --read-declaration "$card" | jq -r '.[1]')" || die "cannot read the digest on $2"
  [[ "$declared" == "$printed" ]] || die "$2 declares $declared and its smoke is $printed"
  note="$(awk '/^##+ / {on=0} /^##+ Amendment, [0-9]+ [A-Z][a-z]+ [0-9]+$/ {on=1} on' "$card")"
  for want in 'ard 364' P-20261222-b0ee "$before" "$after" "$where"; do
    [[ "$note" == *"$want"* ]] || die "$2 has no dated Amendment section naming $want"
  done
}
case_owners() {
  owner auto-retry-smoke.sh 161-the-tick-retries-a-dead-worker-once.md '(m)' \
    sha256:adde7059e0ea9d98c9b53cf207b6c02536778e87b88b38445d9b58ff50a96371 \
    sha256:5985c8500831869b9da97ecb977fba195f13c13d0a9f48a7b408108351de599b
  owner ready-siblings-landing-contract-smoke.sh 194-ready-siblings-land-in-order.md L14 \
    sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b \
    sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e
  owner fix-round-ceiling-contract-smoke.sh 228-fix-round-ceiling.md requeue_and_rounds \
    sha256:d3d4be60a1c6bcaf8bd6ca89e0d03c15bd4a35c07afc793c89a1b7c22e6687c5 \
    sha256:5fa1de6c6ba5879f9b6feff227b4cc5fc59b78c0b636715487d253047c3d4985
}

# Controls: a requeue with nothing to lose still goes through.
case_clean() { fixture; requeue; requeued; }
case_absent() { fixture; git -C "$repo" worktree remove --force "$work"; git -C "$repo" branch -qD "autometta/$stage"; requeue; requeued; }
case_preserved() {
  fixture; printf 'edited\n' >"$work/tracked.txt"; printf 'new\n' >"$work/fresh.txt"
  "$root/scripts/phat-controller.sh" preserve "$repo" "$stage" >"$out" 2>&1 || die "preserve failed: $(tail -n 1 "$out")"
  requeue; requeued
  [[ "$(git -C "$repo" show "wip/$stage-attempt-1:tracked.txt")" == edited && "$(git -C "$repo" show "wip/$stage-attempt-1:fresh.txt")" == new ]] ||
    die "the preserved work is not on the wip branch"
}
# A reassessed candidate is pinned outside refs/heads and has no wip ref.
case_other_ref() {
  fixture; printf 'edited\n' >"$work/tracked.txt"; commit_run repair
  git -C "$repo" update-ref "refs/autometta/reassessments/$stage/one" "$tip"
  requeue; requeued
}
case_landed() { fixture; printf 'edited\n' >"$work/tracked.txt"; commit_run attempt; git -C "$repo" merge -q --ff-only "$tip"; requeue; requeued; }
# Removal alone belongs to callers that have already settled the work.
case_removal_only() {
  fixture; printf 'edited\n' >"$work/tracked.txt"
  requeue --worktree-only
  [[ "$rc" == 0 && ! -e "$work" && "$(field status)" == stalled ]] || die "--worktree-only changed (exit $rc)"
}
case_ignored() {
  fixture; mkdir "$work/build"; printf 'artefact\n' >"$work/build/out.bin"
  set_field '.started_at = "2026-01-01T00:00:00Z"'
  refused build
  set_field ".wip_commit = \"$base\""
  requeue; requeued
}

changed=(tracked staged untracked after_pin commits stacked_ref other_head unwalkable unreadable discard guidance owners)
controls=(clean absent preserved other_ref landed removal_only ignored)
case "${1:-}" in
  "") selected=("${changed[@]}" "${controls[@]}") ;;
  controls) selected=("${controls[@]}") ;;
  *) selected=("$@") ;;
esac
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  mkdir -p "$scratch/$case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.log" 2>&1
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$(tail -n 1 "$scratch/$case_name.log")")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 364-requeue-keeps-unpinned-work (%s cases)\n' "${#selected[@]}"
