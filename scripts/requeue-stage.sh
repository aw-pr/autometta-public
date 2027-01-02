#!/usr/bin/env bash
# Re-queue a stage for a fresh worker dispatch after a verifier FAIL,
# a killed agent, or a card re-brief.
#
# The tick trusts per-stage state on disk. Two traps make a hand re-queue
# go wrong:
#   1. A stale worker envelope in state/envelopes/<stage>.json (or, for a
#      subscriber still vendoring a pre-card-104 worker prompt,
#      state/handoffs/<stage>.json) still says status=pass, so the next
#      tick skips the worker and dispatches the verifier straight at the
#      old code, driving the stage toward the terminal verifier_failed
#      state.
#   2. A run worktree (../<repo>-run-<stage>) and branch (autometta/<stage>)
#      left standing by a prior FAIL or stall would collide with the fresh
#      one the next dispatch tries to cut.
# This script removes both mechanically, after checking for unpinned work.
# (Before the 2026-08-14
# worktree-per-run backport, trap 2 was dirty worker WIP in repo_root's own
# tree, which this script refused to touch rather than discard; that no
# longer applies since dispatch never touches repo_root.)
#
# --worktree-only removes only the run worktree and run branch. It refuses
# removal during an open fix loop or while a fixer or referee is live.
# Requeue, teardown after an ff-merge, re-cutting a stale worktree and
# routine reaping share the same removal implementation.
#
# --force is required to re-queue a superseded stage. superseded records an
# operator's decision that the card should not run, so putting it back in the
# queue contradicts a decision already made and written down; without --force
# this script refuses non-zero and names the status. Nothing unattended passes
# --force: tick.sh --repair never considers a superseded stage.
#
# A full requeue refuses (exit 5, naming the paths and full commit SHAs)
# when the run worktree has uncommitted work outside state or the worktree
# HEAD or run branch has commits unreachable from any surviving ref. It
# also refuses when status, refs or history cannot be read. Only --discard
# overrides this check; otherwise preserve the work first.
#
# Without a recorded wip_commit, this script also refuses (exit 5, naming the
# files) when the run worktree holds ignored files newer than the stage's
# started_at -- unpreserved work from this attempt that removing the worktree
# would discard for good. Preserve it first (tick.sh's preserve_failed_work
# or `phat-controller.sh preserve`), or pass --discard to proceed anyway.
#
# --keep-budget leaves halt and consecutive-failure state untouched for an
# automatic retry; only an operator re-queue may clear those gates.
#
# Usage: requeue-stage.sh [--worktree-only] [--force] [--discard] [--keep-budget] <repo-root> <stage-id>
# Example: requeue-stage.sh ~/repos/aegis-guardrails 01-per-call-approval-broker
set -euo pipefail

# budget.sh owns budget_spend_caps_blown, the predicate that decides whether
# this script may unlatch a halt. tick.sh --repair asks the same question
# before it calls this script, so the two must not drift. budget.sh narrows
# IFS on the way in; restore this script's own so nothing below inherits it.
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./budget.sh
source "$script_dir/budget.sh"
IFS=$' \t\n'

usage() { sed -n '2,/^# Example:/p' "$0"; exit 2; }

original_args=("$@")
worktree_only=false
force=false
discard=false
keep_budget=false
while [ $# -gt 0 ]; do
  case "${1:-}" in
    --worktree-only) worktree_only=true; shift ;;
    --force) force=true; shift ;;
    --discard) discard=true; shift ;;
    --keep-budget) keep_budget=true; shift ;;
    --) shift; break ;;
    -*) usage ;;
    *) break ;;
  esac
done
[ $# -eq 2 ] || usage
repo_root="$(cd "$1" && pwd)"
stage_id="$2"
[ -n "$stage_id" ] || usage

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  operation=requeue
  [[ "$worktree_only" != true ]] || operation=housekeeping
  exec python3 "$script_dir/lib/repair_activity.py" "$operation" "$repo_root" "$stage_id" \
    "$script_dir/requeue-stage.sh" "${original_args[@]}"
fi

# The full reset also edits state and budget after the ownership check.
if [ "$worktree_only" = false ]; then
  for tool in yq jq; do
    command -v "$tool" >/dev/null 2>&1 || { echo "requeue: $tool is required" >&2; exit 1; }
  done
fi

# The removal itself, shared by both entry points.
remove_worktree_and_branch() {
  local run_branch work_dir
  run_branch="autometta/${stage_id}"
  work_dir="$(dirname "$repo_root")/$(basename "$repo_root")-run-${stage_id}"
  git -C "$repo_root" worktree remove --force "$work_dir" >/dev/null 2>&1 || true
  rm -rf "$work_dir"
  git -C "$repo_root" worktree prune >/dev/null 2>&1 || true
  git -C "$repo_root" branch -D "$run_branch" >/dev/null 2>&1 || true
  git -C "$repo_root" update-ref -d "refs/autometta/stacked/${stage_id}" || return 1
  echo "requeue: removed run worktree ${work_dir} and branch ${run_branch} (if present)"
}

if [ "$worktree_only" = true ]; then
  remove_worktree_and_branch
  exit 0
fi

state_yaml="$repo_root/state/state.yaml"
budget_json="$repo_root/state/budget.json"
[ -f "$state_yaml" ] || { echo "requeue: no state/state.yaml in $repo_root" >&2; exit 1; }

yq -o=json '.' "$state_yaml" | jq -e --arg id "$stage_id" \
  '.stages[] | select(.id == $id)' >/dev/null \
  || { echo "requeue: stage '$stage_id' not found in $state_yaml" >&2; exit 1; }

# Refuse to overturn a recorded human decision by accident. A superseded stage
# was retired on purpose; re-queueing it needs the operator to say so again.
stage_status="$(yq -o=json '.' "$state_yaml" | jq -r --arg id "$stage_id" \
  '.stages[] | select(.id == $id) | .status // ""')"
if [ "$stage_status" = "superseded" ] && [ "$force" = false ]; then
  echo "requeue: $stage_id is $stage_status, which records a decision that this card should not run." >&2
  echo "requeue: re-queueing it contradicts that decision. Pass --force if you mean it," >&2
  echo "requeue: and say on the card why the retirement no longer holds." >&2
  exit 4
fi

# List the files and commits that would be lost on removal, or any checks
# whose result cannot be established. Keep status from refreshing the index
# so a refusal leaves even its bytes untouched.
unpinned_run_work() {
  local work_dir run_ref stacked_ref status head refs ref target unpinned
  local tips="" pins=""
  work_dir="$(dirname "$repo_root")/$(basename "$repo_root")-run-${stage_id}"
  run_ref="refs/heads/autometta/${stage_id}"
  stacked_ref="refs/autometta/stacked/${stage_id}"

  if [ -d "$work_dir" ]; then
    if status="$(git --no-optional-locks -C "$work_dir" status --porcelain \
        --untracked-files=all --ignore-submodules=none -- . ':(exclude)state' 2>/dev/null)"; then
      [ -z "$status" ] || printf '%s\n' "$status"
    else
      printf 'cannot read git status in %s\n' "$work_dir"
    fi
    if head="$(git -C "$work_dir" rev-parse --verify HEAD 2>/dev/null)"; then
      tips+="$head"$'\n'
    else
      printf 'cannot read HEAD in %s for autometta/%s\n' "$work_dir" "$stage_id"
    fi
  fi

  # Enumerate refs explicitly: --all includes other worktrees' HEADs. A
  # symbolic ref only pins work through its target, which must also survive.
  if ! refs="$(git -C "$repo_root" for-each-ref --format='%(refname) %(symref)' 2>&1)"; then
    printf 'cannot list refs for autometta/%s\n' "$stage_id"
    return
  fi
  while IFS=' ' read -r ref target; do
    case "$ref" in
      "") ;;
      "$run_ref") tips+="$ref"$'\n' ;;
      "$stacked_ref") ;;
      refs/*) [ -n "$target" ] || pins+="^$ref"$'\n' ;;
      *) # for-each-ref can warn about broken refs while exiting successfully.
        printf 'cannot list refs for autometta/%s\n' "$stage_id"
        return ;;
    esac
  done <<< "$refs"

  if [ -n "$tips" ]; then
    if unpinned="$(printf '%s%s' "$tips" "$pins" | git --no-replace-objects -C "$repo_root" rev-list --no-abbrev-commit --stdin 2>/dev/null)"; then
      [ -z "$unpinned" ] || printf '%s\n' "$unpinned"
    else
      printf 'cannot walk history for autometta/%s\n' "$stage_id"
    fi
  fi
}

unpinned="$(unpinned_run_work)"
if [ -n "$unpinned" ]; then
  if [ "$discard" = true ]; then
    echo "requeue: --discard passed; proceeding despite unpinned work or unreadable Git data:" >&2
  else
    echo "requeue: refusing -- $stage_id holds unpinned work or unreadable Git data:" >&2
  fi
  printf '%s\n' "$unpinned" | sed 's/^/requeue:   /' >&2
  if [ "$discard" = false ]; then
    echo "requeue: preserve first (phat-controller.sh preserve), or pin commits by hand." >&2
    echo "requeue: Pass --discard to proceed anyway." >&2
    exit 5
  fi
fi

preserved_sha="$(yq -o=json '.' "$state_yaml" | jq -r --arg id "$stage_id" \
  '.stages[] | select(.id == $id) | .wip_commit // empty')"
preserved_branch="$(yq -o=json '.' "$state_yaml" | jq -r --arg id "$stage_id" \
  '.stages[] | select(.id == $id) | .wip_branch // empty')"

# Refuse to discard work nobody preserved. A run worktree can hold ignored
# files (deliverables outside .gitignore's reach) that were never committed
# because the stage stalled instead of FAILing through a verifier, or
# because preserve itself declined (see preserve_failed_work in tick.sh).
# started_at is the dispatch's own clock: an ignored file newer than it was
# written during this attempt, not left over from an earlier one, so it is
# this attempt's unpreserved work. Skipped when started_at is missing or
# unparsable -- there is no baseline to call anything "newer" than.
if [ -z "$preserved_sha" ]; then
  started_at="$(yq -o=json '.' "$state_yaml" | jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .started_at // empty')"
  started_epoch=""
  if [ -n "$started_at" ]; then
    started_epoch="$(python3 - "$started_at" <<'PY' 2>/dev/null
import datetime
import sys

value = sys.argv[1]
if not value or value == "null":
    raise SystemExit(1)
dt = datetime.datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc)
print(int(dt.timestamp()))
PY
)" || started_epoch=""
  fi
  work_dir_check="$(dirname "$repo_root")/$(basename "$repo_root")-run-${stage_id}"
  if [ -n "$started_epoch" ] && [ -d "$work_dir_check" ]; then
    if ! stale_ignored="$(
      git --no-optional-locks -C "$work_dir_check" status --porcelain --ignored -- . ':(exclude)state' 2>/dev/null \
        | awk '/^!! / { print substr($0, 4) }' \
        | while IFS= read -r f; do
            [ -e "$work_dir_check/$f" ] || continue
            mtime="$(stat -f%m "$work_dir_check/$f" 2>/dev/null || stat -c%Y "$work_dir_check/$f" 2>/dev/null || echo 0)"
            if [ "$mtime" -gt "$started_epoch" ]; then
              printf '%s\n' "$f"
            fi
          done
    )"; then
      echo "requeue: cannot read ignored-file status in ${work_dir_check}" >&2
      if [ "$discard" = false ]; then
        echo "requeue: preserve first (phat-controller.sh preserve), or pass --discard to proceed anyway." >&2
        exit 5
      fi
    fi
    if [ -n "$stale_ignored" ]; then
      if [ "$discard" = true ]; then
        echo "requeue: --discard passed; proceeding without preserving these ignored files:" >&2
        printf '%s\n' "$stale_ignored" | sed 's/^/requeue:   /' >&2
      else
        echo "requeue: refusing -- $stage_id's run worktree holds ignored files newer than its" >&2
        echo "requeue: started_at, and no wip_commit is recorded for this attempt:" >&2
        printf '%s\n' "$stale_ignored" | sed 's/^/requeue:   /' >&2
        echo "requeue: these files would be discarded with the worktree. If the card names" >&2
        echo "requeue: them as deliverables, preserve first (tick.sh's preserve_failed_work," >&2
        echo "requeue: or phat-controller.sh preserve). Pass --discard to proceed anyway." >&2
        exit 5
      fi
    fi
  fi
fi

remove_worktree_and_branch
if [ -n "$preserved_sha" ]; then
  echo "requeue: preserved ${stage_id} attempt at ${preserved_sha} (${preserved_branch:-wip ref})"
fi

# Keep the original registration in case heartbeat retires it during termination.
retired_registration=false
for agent_file in "$repo_root"/state/active-agents/*.json; do
  [ -f "$agent_file" ] || continue
  registration="$(jq -c '.' "$agent_file")"
  card_path="$(jq -r '.card_path // ""' <<<"$registration")"
  if [ -n "$card_path" ] && [ "$(basename "$card_path" .md)" = "$stage_id" ]; then
    pid="$(jq -r '.pid // 0' <<<"$registration")"
    if [ "$pid" -gt 0 ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      sleep 1
      kill -0 "$pid" 2>/dev/null && kill -9 "$pid" 2>/dev/null || true
      echo "requeue: killed live agent pid $pid for $stage_id"
    fi
    python3 -B -c '
import json
import sys

sys.path.insert(0, sys.argv[1])
from lifecycle_events import agent_event

agent_event(sys.argv[2], json.load(sys.stdin), finished=True)
' "$script_dir/lib" "$repo_root" <<<"$registration" || true
    rm -f "$agent_file"
    retired_registration=true
  fi
done

# Trap 1: purge every per-stage artefact the tick could misread as progress.
rm -f "$repo_root/state/envelopes/$stage_id.json" \
      "$repo_root/state/handoffs/$stage_id.json" \
      "$repo_root/state/verifiers/$stage_id.json" \
      "$repo_root/state/worker-sessions/$stage_id.json" \
      "$repo_root/state/logs/$stage_id-worker.log" \
      "$repo_root/state/logs/$stage_id-verifier.log"

# Reset the stage record to a clean pending; clear current_stage if it points
# here. Same yq->jq->yq round-trip the tick uses for atomic state edits.
tmp_json="$(mktemp)"; tmp_yaml="$(mktemp)"
yq -o=json '.' "$state_yaml" | jq --arg id "$stage_id" '
  .current_stage = (if .current_stage == $id then null else .current_stage end)
  | .stages = [ .stages[]
      | if .id == $id then
          .status = "pending"
          | .auto_retries = 0
          | del(.retry_commit, .connection_retries, .connection_retry_at)
          | if .stacked != null and .dispatch_base_tip == .stacked.cut_commit
            then del(.dispatch_base_tip) else . end
          | del(.stack_snapshot)
          | if .verifier_attempt_cap_reason == "bounded fix loop" and .fix_loop.prior_verifier_cap != null
            then .fix_loop.prior_verifier_cap as $prior
              | if $prior.cap == null then del(.verifier_attempt_cap, .verifier_attempt_cap_reason)
                else .verifier_attempt_cap = $prior.cap | .verifier_attempt_cap_reason = $prior.reason end
            else . end
          | del(.reassessment, .fixer_pid, .fixer_identity, .fixer_started_at, .fixer_tokens, .fix_loop,
                .referee_pid, .referee_started_at, .referee_trigger)
          | .verifier_attempts = 0
          | .completed_at = null
          | .verifier_started_at = null
          | .verifier_completed_at = null
          | .verifier_completed_receipt = null
          | .started_at = null
          | .worker_pid = null
          | .worker_dispatch_id = null
          | .verifier_pid = null
          | .worker_tokens = 0
          | .verifier_tokens = 0
          | .tokens = 0
          | .stall_marker = null
          | .worker_envelope = null
        else . end ]' > "$tmp_json"
if ! yq -P '.' "$tmp_json" > "$tmp_yaml" || [ ! -s "$tmp_yaml" ]; then
  rm -f "$tmp_json" "$tmp_yaml"
  echo "requeue: yq render of the reset state failed or was empty; $state_yaml left untouched" >&2
  exit 1
fi
mv "$tmp_yaml" "$state_yaml"
rm -f "$tmp_json"

bash -ec 'source "$1"; warn_if_fleet_tick_unloaded "$2" "$3"' requeue-warning \
  "$script_dir/subscribers.sh" "$repo_root" "$stage_id" || true

python3 -B "$script_dir/lib/attempt_ledger.py" requeued "$repo_root" "$stage_id" "$$" "${AUTOMETTA_ACTOR:-unknown}" ||
  printf 'requeue: could not record the reset of %s in the attempt ledger\n' "$stage_id" >&2

# Clear this repo's halt so the next tick considers it. Re-queueing a stage
# is exactly the operator saying "that failure is dealt with", so it clears
# consecutive_failures with the halt.
#
# It does NOT clear a halt whose spend cap is still blown. The old version
# cleared .halted unconditionally on the reasoning that "tick re-halts if a
# halt condition genuinely still exists"; that is true of the *tick* check
# but it makes a hand re-queue an unlatch of the only safety in the design,
# and on emergence-lab-gpu the loop was re-queued repeatedly across a window
# it had already overrun. Manufacturing token budget is not a re-queue, so
# say so and stop.
if [ "$keep_budget" = false ] && [ -f "$budget_json" ]; then
  blown="$(budget_spend_caps_blown "$repo_root")"
  if [ -n "$blown" ]; then
    echo "requeue: $stage_id reset to pending, but NOT clearing the halt." >&2
    echo "requeue: spend caps still exhausted: $blown" >&2
    jq -r --arg cap "$(budget_effective_token_cap "$repo_root")" '"requeue:   tokens \(.tokens_spent)/\($cap), ticks \(.clock_ticks_used)/\(.clock_tick_cap)"' "$budget_json" >&2
    echo "requeue: the next UTC window resets the counters; or clear them now with" >&2
    printf 'requeue: autometta tick --reset-halt %q\n' "$repo_root" >&2
    if [[ " $blown " == *" token-cap "* ]]; then
      echo "requeue: the scoped reset keeps the halt while the token cap is exhausted." >&2
      echo "requeue: autometta tick --reset-halt --reset-tokens # covers every enabled subscriber" >&2
    fi
    echo "requeue: or raise the cap" >&2
    echo "requeue: deliberately in $budget_json. Do not clear .halted by hand." >&2
    exit 3
  fi
  tmp_budget="$(mktemp)"
  jq '.halted = false | .halt_reason = null | .halt_reasons = null | .halted_at = null
      | .consecutive_failures = 0' "$budget_json" > "$tmp_budget"
  mv "$tmp_budget" "$budget_json"
fi

rm -f "$repo_root/state/repair-claims/$stage_id.json" || echo "requeue: obsolete repair claim file could not be removed" >&2
if [ "$retired_registration" = true ]; then
  bash -ec 'source "$1"; request_fleet_tick "$2"' requeue-scan \
    "$script_dir/subscribers.sh" "$repo_root" || true
fi
echo "requeue: $stage_id in $repo_root reset to pending; stale envelopes purged."
echo "requeue: next tick dispatches a fresh worker. If the card was re-briefed,"
echo "requeue: make sure the re-brief references committed work, not the tree."
