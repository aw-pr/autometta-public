#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 288-stale-awaiting-without-worktree: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/288-stale-awaiting-without-worktree.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
repo="$scratch/repo"
mkdir -p "$HOME" "$repo/state"
git -C "$repo" init -qb dev
git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -q --allow-empty -m seed
base="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" branch autometta/01-verifier-fail
git -C "$repo" worktree add -qb autometta/06-dirty "$scratch/repo-run-06-dirty" dev
printf 'uncommitted evidence\n' >"$scratch/repo-run-06-dirty/result"
path="$repo/state/state.yaml"
cat >"$path" <<'JSON'
{"version":1,"current_stage":"08-active","stages":[
 {"id":"01-verifier-fail","status":"verifier_failed","integration":{"state":"awaiting","head":"a"},"worker_attempts":2},
 {"id":"02-stalled","status":"stalled","integration":{"state":"awaiting","head":"b"}},
 {"id":"03-failed","status":"failed","integration":{"state":"awaiting","head":"c"}},
 {"id":"04-completed","status":"completed","integration":{"state":"awaiting","head":"d"}},
 {"id":"05-merged","status":"completed","integration":{"state":"merged","head":"e"}},
 {"id":"06-dirty","status":"verifier_failed","integration":{"state":"awaiting","head":"f"}},
 {"id":"07-clean-stalled","status":"stalled"},
 {"id":"08-active","status":"in_progress","integration":{"state":"awaiting","head":"g"}},
 {"id":"09-pending","status":"pending","integration":{"state":"awaiting","head":"h"}}
]}
JSON
cp "$path" "$scratch/before"
git -C "$repo" worktree list --porcelain >"$scratch/worktrees"
bash "$root/scripts/reap-worktrees.sh" "$repo" --dry-run >"$scratch/dry"
cmp -s "$scratch/before" "$path" || fail "dry run changed state"
bash "$root/scripts/reap-worktrees.sh" "$repo" >"$scratch/sweep"
for id in 01-verifier-fail 02-stalled 03-failed 06-dirty; do
  [[ "$(grep -Fc "$id: would remove stale awaiting integration record" "$scratch/dry")" == 1 ]] ||
    fail "dry run did not find $id without requiring a registered worktree"
  [[ "$(grep -Fc "$id: removed stale awaiting integration record" "$scratch/sweep")" == 1 ]] ||
    fail "sweep did not report removal for $id"
done
yq -o=json '.' "$path" | jq -e --slurpfile before "$scratch/before" '
  . == ($before[0] | del(.stages[0,1,2,5].integration))' >/dev/null ||
  fail "sweep changed state outside the four stale records"
[[ "$(git -C "$repo" rev-parse dev autometta/01-verifier-fail)" == "$(printf '%s\n%s' "$base" "$base")" ]] ||
  fail "sweep moved a retained ref"
git -C "$repo" worktree list --porcelain | cmp -s "$scratch/worktrees" - || fail "worktree registration changed"
[[ "$(cat "$scratch/repo-run-06-dirty/result")" == "uncommitted evidence" ]] || fail "dirty evidence disappeared"
cp "$path" "$scratch/after"
bash "$root/scripts/reap-worktrees.sh" "$repo" >"$scratch/again"
cmp -s "$path" "$scratch/after" || fail "repeat sweep rewrote state"
if grep -Fq 'removed stale awaiting' "$scratch/again"; then fail "repeat reported a duplicate removal"; fi
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 288 stale awaiting cleanup'
