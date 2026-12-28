#!/usr/bin/env bash
# reap-worktrees.sh: collect the run worktrees nobody came back for.
#
# Worktree-per-run dispatch cuts ../<repo>-run-<stage> for every stage and
# two paths remove one: the ff-merge teardown in tick.sh, and a re-queue.
# A stage that neither completed cleanly nor was re-queued left its worktree
# standing forever. On 2026-08-23 that was every stage that PASSed while the
# operator had committed to the base branch mid-session, which is the normal
# condition during an active session rather than an edge case.
#
# What this will not do, in order of how much it would cost to get wrong:
#
#   1. A stage that is in_progress owns its worktree. Never touched.
#   2. A worktree holding uncommitted work is reported, never removed. A
#      verifier FAIL is committed and pinned automatically before it becomes
#      collectable. The one exception is the known
#      state/ symlink artefact -- dispatch replaces the tracked state/ dir
#      with a symlink to the shared one, which shows up as two deletions and
#      one untracked path in every run worktree -- so the check excludes the
#      'state' pathspec exactly as the PASS commit path does.
#   3. A run branch holding commits outside the base branch and without a
#      matching WIP pin stays with its worktree. Only a completed stage gets
#      an awaiting integration record.
#   4. A worktree whose stage is not in state.yaml at all is reported, not
#      removed. Something else made it; it is not ours to collect.
#   5. An open fix loop or a live fixer or referee holds the worktree.
#      Preserve any newer, uncollected fixer envelope and pin the run tip
#      before removing an otherwise eligible worktree.
#
# What it does remove: a worktree whose stage is finished with it -- clean
# tree, run branch fully contained in base (or gone) -- via
# `requeue-stage.sh --worktree-only`, the one implementation of that removal.
# When the containment check shows a human has since merged an 'awaiting'
# stage, the record is closed out to 'merged' before the worktree goes.
# Terminal failures can also carry stale awaiting records after their
# worktrees are gone. Sweep those records independently of worktree removal.
#
# Usage: reap-worktrees.sh <repo-root> [--dry-run]
#
# Called after every tick by sweep_repo_retention as best-effort
# housekeeping. Run it by hand with --dry-run to see what it would do.
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# tick.sh is the home of state_apply_json (with its read/write guards),
# the run-branch and worktree path conventions, and the integration record
# helpers. Sourcing it is deliberate reuse: a second copy of any of those
# would drift, and the state writer is the last thing that should have two
# implementations. Sourcing does not fire the tick loop.
# shellcheck source=./tick.sh
source "$script_dir/tick.sh"

usage() { sed -n '2,40p' "$0"; exit 2; }

[[ $# -ge 1 && $# -le 2 ]] || usage
repo_root="$(cd "$1" 2>/dev/null && pwd)" || { printf 'reap: no such repo root: %s\n' "$1" >&2; exit 2; }
dry_run=false
if [[ "${2:-}" == "--dry-run" ]]; then
  dry_run=true
elif [[ -n "${2:-}" ]]; then
  usage
fi

state_yaml="$repo_root/state/state.yaml"
[[ -f "$state_yaml" ]] || { printf 'reap: no state/state.yaml in %s\n' "$repo_root" >&2; exit 2; }
for tool in yq jq; do
  command -v "$tool" >/dev/null 2>&1 || { printf 'reap: %s is required\n' "$tool" >&2; exit 2; }
done

say() { printf 'reap: %s\n' "$1"; }

repo_name="$(basename "$repo_root")"
repo_root_phys="$(cd "$repo_root" && pwd -P)"
state_snapshot="$(mktemp)"
trap 'rm -f "$state_snapshot"' EXIT
state_json "$state_yaml" > "$state_snapshot" 2>/dev/null || : > "$state_snapshot"
if [[ ! -s "$state_snapshot" ]]; then
  printf 'reap: %s unreadable; leaving every worktree alone\n' "$state_yaml" >&2
  exit 2
fi

stage_field() {
  jq -r --arg id "$1" --arg f "$2" '.stages[] | select(.id == $id) | .[$f] // "" | tostring' \
    "$state_snapshot" 2>/dev/null || printf ''
}

current_stage="$(jq -r '.current_stage // ""' "$state_snapshot" 2>/dev/null || printf '')"

clear_stale_awaiting() {
  local stage_id status removed_status
  while IFS=$'\t' read -r stage_id status; do
    validate_stage_id "$stage_id" || continue
    repair_worktree_available "$repo_root" "$stage_id" check-housekeeping >/dev/null 2>&1 || continue
    if $dry_run; then
      say "${stage_id}: would remove stale awaiting integration record (status=${status})"
      continue
    fi

    # Report only the deletion selected by the writer's fresh state read.
    removed_status="$(state_apply_json "$state_yaml" '
      .current_stage as $current
      | (.stages[] | select(
          .id == $id and .id != $current and .status == $status
          and .fix_loop.state != "open" and .integration.state == "awaiting"
        )) |= (($status | stderr) as $removed | del(.integration))' \
      --arg id "$stage_id" --arg status "$status" 2>&1)" || {
        printf '%s\n' "$removed_status" >&2
        return 1
      }
    if [[ "$removed_status" == "$status" ]]; then
      say "${stage_id}: removed stale awaiting integration record (status=${status})"
    fi
  done < <(jq -r '
    .current_stage as $current
    | .stages[]
    | select(.id != $current and .integration.state == "awaiting")
    | select(.status | IN("failed", "verifier_failed", "stalled"))
    | [.id, .status] | @tsv' "$state_snapshot")
}

preserve_fixer_envelope() {
  local stage="$1" wip="$2" tip="$3" envelope="$repo_root/state/fixers/$1.json"
  [[ -n "$wip" && -f "$envelope" ]] || return 0
  python3 -B - "$repo_root" "$stage" "$wip" "$tip" "$envelope" "$dry_run" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

repo, stage, wip, tip, source, dry = sys.argv[1:]

def git(*args):
    return subprocess.check_output(["git", "-C", repo, *args], text=True).strip()

def preserve():
    stamp = int(git("show", "-s", "--format=%ct", wip))
    with open(source, "rb") as envelope:
        if os.fstat(envelope.fileno()).st_mtime_ns <= stamp * 10**9:
            return
        data = envelope.read()
    archive = (Path(repo) / "state").resolve() / "uat" / stage / "fix"
    for path in archive.rglob("*"):
        if path.is_symlink() or not path.is_file():
            continue
        if path.stat().st_size == len(data) and path.read_bytes() == data:
            return
    number = json.loads(data)["round"]
    if type(number) is not int or number < 1:
        raise ValueError("invalid fixer round")
    dest = archive / str(number) / "envelope-before-reap.json"
    if dest.resolve() != dest or dest.exists():
        raise ValueError(f"archive path already occupied or redirected: {dest}")
    if not tip:
        raise ValueError("run branch has no tip to pin")
    ref = f"refs/autometta/fixes/{stage}/reaped-{number}"
    if dry == "true":
        print(f"reap: {stage}: would preserve fixer envelope and pin {ref}")
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    # Publish the copy only after the pin succeeds. A retry can reuse that
    # same pin if the archive write failed, without replacing other evidence.
    with tempfile.NamedTemporaryFile(dir=archive.parent) as tmp:
        tmp.write(data)
        tmp.flush()
        existing = git("for-each-ref", "--format=%(objectname)", ref)
        git("update-ref", ref, tip, tip if existing else "")
        os.link(tmp.name, dest)
    print(f"reap: {stage}: fixer envelope preserved for round {number}")

try:
    preserve()
except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as exc:
    sys.exit(f"cannot preserve fixer envelope: {exc}")
PY
}

clear_stale_awaiting

# Registered-but-gone worktrees are administrative litter with no directory
# behind them; git's own prune is the right tool and removes nothing on disk.
git -C "$repo_root" worktree prune >/dev/null 2>&1 || true

consider() {
  local work_dir="$1"
  local stage_id="${work_dir##*/}"
  stage_id="${stage_id#${repo_name}-run-}"
  validate_stage_id "$stage_id" || { say "${work_dir}: not a stage-shaped run worktree, left standing"; return 0; }

  local status integration_state base_branch run_branch wip_branch wip_commit preserved=false
  status="$(stage_field "$stage_id" status)"
  if [[ -z "$status" ]]; then
    say "${stage_id}: no such stage in state.yaml, left standing (${work_dir})"
    return 0
  fi
  local reason held=false
  if ! reason="$(repair_worktree_available "$repo_root" "$stage_id" check-housekeeping 2>&1)"; then
    if [[ "$reason" == "repair activity: $stage_id: worktree held for "* ]]; then
      say "${reason#repair activity: }"
      return 0
    fi
    held=true
  fi
  if [[ "$status" == "in_progress" || "$stage_id" == "$current_stage" ]]; then
    return 0
  fi
  integration_state="$(jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .integration.state // ""' "$state_snapshot" 2>/dev/null || printf '')"
  if $held; then
    [[ -z "$reason" ]] || printf '%s\n' "$reason" >&2
    say "$stage_id: worktree held for failure recovery"
    return 0
  fi
  wip_branch="$(stage_field "$stage_id" wip_branch)"
  wip_commit="$(stage_field "$stage_id" wip_commit)"
  if [[ -n "$wip_branch" && -n "$wip_commit" ]] \
     && [[ "$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${wip_branch}" 2>/dev/null || true)" == "$wip_commit" ]]; then
    preserved=true
  fi

  # A status that cannot be read is not a clean status. Report rather than
  # guess: an unreadable worktree is exactly the case where removing it
  # could throw away something nobody can see.
  # Exclude state only when it is the known artefact: a symlink into
  # repo_root, as card 29's dispatch makes it, whose shadowed tracked files
  # git reports as deleted. A real state directory is ordinary content, and
  # excluding it wholesale hid modified tracked files from this check and let
  # the worktree be reaped with them in it. docs/tick-loop.md promises
  # only the symlink is forgiven, so forgive only the symlink.
  local -a dirt_pathspec=( . )
  if [[ -L "$work_dir/state" ]]; then
    dirt_pathspec+=( ':(exclude)state' )
  else
    # ensure_run_worktree marks any tracked state/ paths skip-worktree so
    # nothing recreates them under the symlink it installs (tick.sh, same
    # rationale). status --porcelain treats a skip-worktree path as assumed
    # unchanged and never stats it, so a state/ that has since become a real
    # directory again -- the bit outliving the symlink it was set to guard --
    # would have its modified tracked content invisible here too. Clear the
    # bit before checking so a real directory is judged like any other path.
    local tracked_state
    tracked_state="$(git -C "$work_dir" ls-files -z -- state 2>/dev/null | tr -d '\0' | tr '\n' ' ')"
    if [[ -n "${tracked_state// /}" ]]; then
      git -C "$work_dir" ls-files -z -- state 2>/dev/null \
        | xargs -0 git -C "$work_dir" update-index --no-skip-worktree 2>/dev/null || true
    fi
  fi
  local dirt dirt_rc=0
  dirt="$(git -C "$work_dir" status --porcelain -- "${dirt_pathspec[@]}" 2>/dev/null)" || dirt_rc=$?
  if (( dirt_rc != 0 )); then
    say "${stage_id}: cannot read the worktree at ${work_dir} (git status exit ${dirt_rc}), left standing"
    return 0
  fi
  if [[ -n "$dirt" ]]; then
    say "${stage_id}: uncommitted work in ${work_dir}, left standing (status=${status})"
    return 0
  fi

  run_branch="$(run_branch_for_stage "$stage_id")"
  base_branch="$(stage_field "$stage_id" base_branch)"
  local run_tip base_tip reassessed_candidate
  run_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${run_branch}" 2>/dev/null || true)"
  if [[ -n "$run_tip" ]]; then
    if [[ -z "$base_branch" ]]; then
      say "${stage_id}: ${run_branch} exists but no base branch is recorded, left standing"
      return 0
    fi
    base_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
    if [[ -z "$base_tip" ]]; then
      say "${stage_id}: base branch ${base_branch} is gone, left standing"
      return 0
    fi
    if ! git -C "$repo_root" merge-base --is-ancestor "$run_tip" "$base_tip" 2>/dev/null; then
      if $preserved && [[ "$run_tip" == "$wip_commit" ]]; then
        # Further reassessment uses the existing candidate checkout even
        # when failure preservation has pinned its tip.
        if [[ "$status" == "verifier_failed" || "$status" == "stalled" ]]; then
          reassessed_candidate="$(jq -r --arg id "$stage_id" \
            '.stages[] | select(.id == $id) | .reassessment.candidate // ""' "$state_snapshot")"
          if [[ "$run_tip" == "$reassessed_candidate" ]]; then
            say "${stage_id}: ${run_branch} and its worktree left standing for reassessment (status=${status})"
            return 0
          fi
        fi
        say "${stage_id}: ${run_branch} is pinned at ${wip_commit} on ${wip_branch}; safe to reap"
      else
        if [[ "$status" != "completed" ]]; then
          say "${stage_id}: ${run_branch} is outside ${base_branch} without a matching WIP pin; worktree and branch left standing (status=${status})"
        elif [[ "$integration_state" != "awaiting" ]]; then
          $dry_run || record_stage_integration "$state_yaml" "$stage_id" \
            "$(integration_record awaiting "$base_branch" "$run_branch" "$run_tip" "")"
          say "${stage_id}: ${run_branch} is not on ${base_branch}; recorded as awaiting integration"
        else
          say "${stage_id}: still awaiting integration into ${base_branch} (${run_branch})"
        fi
        return 0
      fi
    fi
    if [[ "$status" == "completed" && "$integration_state" == "awaiting" ]]; then
      if ! $dry_run; then
        local merged
        merged="$(integration_record merged "$base_branch" "$run_branch" "$run_tip" "")"
        merged="$(jq -c --arg id "$stage_id" --argjson merged "$merged" '
          .stages[] | select(.id == $id) | .integration
          | if .rebased_tip == $merged.head then $merged + {head, rebased, rebased_tip}
            else $merged end' "$state_snapshot")"
        record_stage_integration "$state_yaml" "$stage_id" "$merged"
      fi
      say "${stage_id}: ${run_branch} is now contained in ${base_branch}; integration closed out"
    fi
  fi

  local evidence
  if ! evidence="$(preserve_fixer_envelope "$stage_id" "$wip_commit" "$run_tip" 2>&1)"; then
    say "$stage_id: $evidence; worktree left standing"
    return 0
  fi
  [[ -z "$evidence" ]] || printf '%s\n' "$evidence"
  if $dry_run; then
    say "${stage_id}: would reap ${work_dir} (status=${status})"
    return 0
  fi
  remove_run_worktree "$repo_root" "$stage_id"
  if [[ -d "$work_dir" ]]; then
    say "${stage_id}: retained ${work_dir} (status=${status})"
  else
    say "${stage_id}: reaped ${work_dir} (status=${status})"
  fi
}

while IFS= read -r line; do
  case "$line" in
    "worktree "*) ;;
    *) continue ;;
  esac
  wt="${line#worktree }"
  [[ "$wt" != "$repo_root" && "$wt" != "$repo_root_phys" ]] || continue
  case "${wt##*/}" in
    "${repo_name}-run-"*) consider "$wt" ;;
  esac
done < <(git -C "$repo_root" worktree list --porcelain 2>/dev/null || true)

# Directories that look like run worktrees but are not registered as one:
# an interrupted `git worktree add`, or a copy someone made. Reported, never
# removed -- git does not know what is in them and neither do we.
#
# Compared on physical paths. git prints worktree paths with symlinks
# resolved, and on macOS a temp or home path routinely is one, so a textual
# comparison reports every live worktree as an orphan on every tick.
registered_paths="$(git -C "$repo_root" worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p' || true)"
for orphan in "$(dirname "$repo_root")/${repo_name}"-run-*; do
  [[ -d "$orphan" ]] || continue
  orphan_phys="$(cd "$orphan" 2>/dev/null && pwd -P)" || continue
  if ! printf '%s\n' "$registered_paths" | grep -qxF "$orphan_phys"; then
    say "${orphan##*/}: directory is not a registered worktree, left standing"
  fi
done

exit 0
