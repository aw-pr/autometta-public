#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=legacy recovery regression suite; no stage card freezes it
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/merge-awaiting.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
mkdir -p "$HOME"
source "$script_dir/tick.sh"

for scenario in legacy drift author date trailer missing retained old-only proof-write interrupt close-write; do
  repo="$tmp/$scenario"
  stage=11-recovery
  branch="autometta/$stage"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Smoke
  git -C "$repo" config user.email smoke@local
  echo state/ >"$repo/.gitignore"
  git -C "$repo" add .gitignore
  git -C "$repo" commit -qm initial
  dispatch="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" worktree add -qb "$branch" "$work"
  echo worker >"$work/worker"
  git -C "$work" add worker
  git -C "$work" commit -qm worker
  echo next >>"$work/worker"
  git -C "$work" commit -qam follow-up -m $'First body line.\nSecond body line.' -m 'Autometta-Worker: Smoke <smoke@local>'
  original="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" commit --allow-empty -qm base
  git -C "$work" rebase dev
  replay="$(git -C "$work" rev-parse HEAD)"
  rebased_tip=""
  case "$scenario" in
    drift)
      echo 'next ' >>"$work/worker"
      git -C "$work" commit -qa --no-edit --amend
      ;;
    author)
      # Rewrite the first commit only, then replay the intact second commit.
      git -C "$work" reset --quiet --hard HEAD^
      git -C "$work" commit -q --amend --no-edit --author='Other <other@local>'
      git -C "$work" cherry-pick "$replay"
      ;;
    date)
      git -C "$work" commit -q --amend --no-edit --date='2001-02-03T04:05:06+02:00'
      ;;
    trailer)
      git -C "$work" commit -q --amend -m follow-up -m $'First body line.\nSecond body line.' -m 'Autometta-Worker: Other <other@local>'
      ;;
    missing|retained|old-only)
      rebased_tip="$replay"
      if [[ "$scenario" != old-only ]]; then
        git -C "$repo" merge --ff-only "$replay"
      else
        git -C "$repo" merge --no-edit "$original"
      fi
      if [[ "$scenario" == retained ]]; then
        git -C "$repo" commit --allow-empty -qm subsequent
      else
        git -C "$repo" worktree remove "$work"
        git -C "$repo" branch -D "$branch"
      fi
      ;;
  esac
  before="$(git -C "$repo" rev-parse HEAD)"
  mkdir -p "$repo/state"
  state="$repo/state/state.yaml"
  jq -n --arg stage "$stage" --arg dispatch "$dispatch" --argjson record \
    "$(integration_record awaiting dev "$branch" "$original" "" "${rebased_tip:+true}" "$rebased_tip")" \
    '{stages:[{id:$stage,status:"completed",dispatch_base_tip:$dispatch,integration:$record}]}' >"$state"
  rc=0
  case "$scenario" in
    proof-write|interrupt|close-write)
      bash -c '
        source "$1/phat-controller.sh"
        case "$4" in
          proof-write) state_apply_json() { return 1; } ;;
          interrupt|close-write)
            teardown_run_worktree() {
              remove_run_worktree "$1" "$2" || exit 91
              if [[ "$fault" == interrupt ]]; then exit 77; fi
              state_apply_json() { return 1; }
            }
            ;;
        esac
        fault="$4"
        pc_merge_awaiting "$2" "$3"
      ' _ "$script_dir" "$repo" "$stage" "$scenario" || rc=$?
      if [[ "$scenario" == proof-write ]]; then
        [[ "$rc" == 1 && "$(git -C "$repo" rev-parse HEAD)" == "$before" ]] || { printf 'FAIL proof write failure should exit 1 and preserve the repo HEAD\n' >&2; exit 1; }
        [[ "$(git -C "$work" rev-parse HEAD)" == "$replay" ]] || { printf 'FAIL proof write failure should leave the worktree at the replay tip\n' >&2; exit 1; }
        state_json "$state" | jq -e '.stages[0].integration | .state == "awaiting" and .rebased_tip == null' >/dev/null
      else
        if [[ "$scenario" == interrupt ]]; then [[ "$rc" == 77 ]]; else [[ "$rc" == 1 ]]; fi
        [[ "$(git -C "$repo" rev-parse HEAD)" == "$replay" && ! -e "$work" ]] || { printf 'FAIL interrupted integration should have landed the replay tip and removed the worktree\n' >&2; exit 1; }
        if git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; then exit 1; fi
        state_json "$state" | jq -e --arg replay "$replay" \
          '.stages[0].integration | .state == "awaiting" and .rebased_tip == $replay' >/dev/null
      fi
      rc=0
      ;;
  esac
  "$script_dir/phat-controller.sh" merge-awaiting "$repo" "$stage" || rc=$?
  if [[ "$scenario" =~ ^(drift|author|date|trailer|old-only)$ ]]; then
    [[ "$rc" != 0 && "$(git -C "$repo" rev-parse HEAD)" == "$before" ]] || { printf 'FAIL %s recovery should be refused and preserve the repo HEAD\n' "$scenario" >&2; exit 1; }
    state_json "$state" | jq -e '.stages[0].integration.state == "awaiting"' >/dev/null
  else
    [[ "$rc" == 0 ]] || { printf 'FAIL %s recovery should exit 0\n' "$scenario" >&2; exit 1; }
    git -C "$repo" merge-base --is-ancestor "$replay" HEAD
    if [[ "$scenario" == retained ]]; then
      [[ "$(git -C "$repo" rev-parse HEAD)" == "$before" ]] || { printf 'FAIL retained replay recovery should preserve the subsequent repo HEAD\n' >&2; exit 1; }
    fi
    state_json "$state" | jq -e --arg original "$original" --arg replay "$replay" \
      '.stages[0].integration | .state == "merged" and .head == $original and .rebased_tip == $replay' >/dev/null
  fi
  echo "PASS $scenario"
done
