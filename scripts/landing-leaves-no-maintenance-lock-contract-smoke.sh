#!/usr/bin/env bash
# Frozen oracle for stage card 393: a landing leaves no stale maintenance lock.
# Offline; every repository is a throwaway under one temporary directory.
# Run one case by naming it, for example:
#   bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh landing_lock
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/autometta-393.XXXXXX")"
tmp_root="$(cd "$tmp_root" && pwd -P)"
trap 'rm -rf "$tmp_root" 2>/dev/null || { sleep 1; rm -rf "$tmp_root"; }' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/393-landing-leaves-no-maintenance-lock.md
fail() { printf 'FAIL: 393-landing-leaves-no-maintenance-lock: %s: %s\n' "$1" "$2" >&2; exit 1; }

# No locale, as in the fleet's launchd job. This is load-bearing: on macOS,
# with any locale set, git releases the lock when its maintenance fails, and
# landing_lock would pass on the base.
unset LANG LANGUAGE LC_ALL LC_COLLATE LC_CTYPE LC_MESSAGES LC_MONETARY LC_NUMERIC LC_TIME

# A caller's git settings must not switch maintenance on or off here.
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL="$tmp_root/gitconfig" GIT_CONFIG_NOSYSTEM=1
: > "$GIT_CONFIG_GLOBAL"

export HOME="$tmp_root/user" AUTOMETTA_HOME="$tmp_root/home" PHAT_CONTROLLER_HOME="$tmp_root/home"
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log" "$tmp_root/bin"
for cli in claude codex; do
  printf '#!/usr/bin/env bash\nexit 1\n' > "$tmp_root/bin/$cli"
  chmod +x "$tmp_root/bin/$cli"
done
export PATH="$tmp_root/bin:$PATH"

# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
IFS=$'\n\t'

worker='Codex Smoke <codex-smoke@local>'

# One subscriber with one stage whose worker has finished in its run worktree.
make_repo() {
  stage="$2"
  repo="$tmp_root/$1/repo"
  state="$repo/state/state.yaml"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  trace="$tmp_root/$1/trace.json"
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Smoke
  git -C "$repo" config user.email smoke@local
  git -C "$repo" config commit.gpgsign false
  printf 'state/**\n' > "$repo/.gitignore"
  printf 'base\n' > "$repo/README.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  base_tip="$(git -C "$repo" rev-parse dev)"
  jq -n --arg id "$stage" --arg worker "$worker" --arg tip "$base_tip" '{
    version: 1, current_stage: $id, last_tick_at: "2026-01-01T00:00:00Z", tick_count: 0,
    clock_tick_budget_remaining: 400,
    stages: [{id: $id, status: "in_progress", worker: $worker,
      verifier: "Claude Smoke <claude-smoke@local>", base_branch: "dev", dispatch_base_tip: $tip,
      verifier_artefact: ("state/verifiers/" + $id + ".json")}]}' > "$state"
  printf '%s\n' '{"version":1,"token_cap_total":1000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,"clock_tick_cap":400,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false}' > "$repo/state/budget.json"
  jq -n --arg id "$stage" '{stage_id: $id, status: "pass"}' > "$repo/state/envelopes/$stage.json"
  git -C "$repo" worktree add -q -b "$(run_branch_for_stage "$stage")" "$work" dev
  printf 'worker\n' > "$work/worker.txt"
}

pass_verdict() { printf '{"overall":"PASS","criteria":[]}\n' > "$repo/state/verifiers/$stage.json"; }

# One real fire of the fleet tick, traced, from a copy of this checkout.
fire() {
  local harness="$tmp_root/harness"
  if [[ ! -d "$harness" ]]; then
    mkdir -p "$harness"
    cp -R "$root/scripts" "$root/templates" "$root/bin" "$root/schemas" "$harness/"
    cat > "$harness/scripts/check-installed-build.sh" <<'STUB'
#!/usr/bin/env bash
printf '{"status":"current","stale":false,"installed_sha":"fixture","checkout_sha":"fixture","checked_at":"2026-01-01T00:00:00Z"}\n'
STUB
  fi
  printf 'repo_path: "%s"\nweight: 100\nenabled: true\n' "$repo" > "$AUTOMETTA_HOME/subscribers/repo.yaml"
  GIT_TRACE2_EVENT="$trace" AUTOMETTA_ROOT="$harness" \
    "$harness/scripts/tick.sh" > "$tmp_root/fire.log" 2>&1 </dev/null || true
}
landed() {
  state_json "$state" | jq -e --arg id "$stage" \
    '.stages[] | select(.id == $id) | .status == "completed" and .integration.state == "merged"' >/dev/null \
    || { tail -5 "$tmp_root/fire.log" >&2; fail "$1" "setup: the fire did not land the stage"; }
  [[ ! -e "$work" ]] || fail "$1" "setup: the run worktree was not removed"
}

# maintenance_in <tree>: how many times git started automatic maintenance from
# that tree, whether or not there was anything to pack. The answer is the same
# at any object count, speed or locale.
maintenance_in() {
  python3 -I - "$trace" "$1" <<'PY'
import json, sys
auto, tree = set(), {}
for line in open(sys.argv[1]):
    event = json.loads(line)
    if event["event"] == "start" and "maintenance" in event["argv"] and "--auto" in event["argv"]:
        auto.add(event["sid"])
    elif event["event"] == "def_repo":
        tree.setdefault(event["sid"], event["worktree"])
print(sum(tree.get(sid) == sys.argv[2] for sid in auto))
PY
}
# ran <word>: the traced code ran a git command with that argument, so a zero
# count means maintenance was not started and not that nothing happened.
ran() {
  jq -se --arg word "$1" 'any(.[]; .event == "start" and (.argv | index($word)) != null)' "$trace" >/dev/null
}
none_in_worktree() {
  local n
  n="$(maintenance_in "$work")"
  [[ "$n" == 0 ]] || fail "$1" "git started automatic maintenance $n time(s) from the run worktree (want 0)"
}

loose() { git -C "$repo" count-objects | awk '{print $1}'; }

# Enough unreachable blobs to trip automatic maintenance (default threshold
# 6,700), and large enough on one packing thread that the repack is still
# running when the worktree goes.
fill_object_store() {
  git -C "$repo" config pack.threads 1
  git -C "$repo" config pack.window 60
  python3 -I - "$repo/.git/objects" <<'PY'
import hashlib, os, random, sys, zlib
words = ["w%04d" % n for n in range(3000)]
rng = random.Random(393)
for n in range(12000):
    body = (" ".join(rng.choices(words, k=500)) + " %d" % n).encode()
    data = b"blob %d\0" % len(body) + body
    name = hashlib.sha1(data).hexdigest()
    os.makedirs(os.path.join(sys.argv[1], name[:2]), exist_ok=True)
    with open(os.path.join(sys.argv[1], name[:2], name[2:]), "wb") as out:
        out.write(zlib.compress(data, 1))
PY
}

# A landing over a full object store leaves no lock, and the merge's own
# maintenance has packed the store.
case_landing_lock() {
  local before i lock
  make_repo landing-lock 01-lock
  fill_object_store
  pass_verdict
  before="$(loose)"
  (( before > 6700 )) || fail landing_lock "setup: only $before loose objects"
  fire
  landed landing_lock
  lock="$repo/.git/objects/maintenance.lock"
  # The repack is detached. Wait for it to end, then for git to tidy up.
  for i in $(seq 1 600); do
    jq -se '([.[] | select(.event == "cmd_name" and .name == "repack") | .sid]) as $r
      | any(.[]; .event == "atexit" and (.sid | IN($r[])))' "$trace" >/dev/null 2>&1 && break
    sleep 0.5
  done
  (( i < 600 )) || fail landing_lock "setup: no repack ran to an end"
  for i in $(seq 1 40); do
    [[ -e "$lock" ]] || break
    sleep 0.5
  done
  [[ ! -e "$lock" ]] || fail landing_lock "objects/maintenance.lock is still there after the landing"
  (( $(loose) < before / 2 )) || fail landing_lock "the landing packed nothing ($before loose objects before, $(loose) after)"
}

# Call site: the PASS commit in _process_verifier_artefact. The merge in
# finalize_run_worktree still starts maintenance, from the main checkout.
case_pass_commit() {
  make_repo pass-commit 02-pass
  pass_verdict
  fire
  landed pass_commit
  ran commit || fail pass_commit "setup: the fire ran no git commit"
  none_in_worktree pass_commit
  (( $(maintenance_in "$repo") > 0 )) || fail pass_commit "the merge in the main checkout started no maintenance"
}

# git 2.56.1 starts maintenance from a rebase that finds the branch already up
# to date and from an abort, but not from one that replays commits. So the two
# rebase cases below give the call site a branch that already holds the base.
# contain_dev: dev gains an empty commit and the run branch takes it.
contain_dev() {
  git -C "$repo" commit -q --allow-empty -m 'dev moves'
  git -C "$work" reset -q --keep dev
}

# Call site: the rebase in rebase_disjoint_run_branch.
case_landing_rebase() {
  local result
  make_repo landing-rebase 03-rebase
  contain_dev
  git -C "$work" add worker.txt
  git -C "$work" commit -qm worker
  result="$(GIT_TRACE2_EVENT="$trace" rebase_disjoint_run_branch "$repo" "$work" "$base_tip" dev "$(run_branch_for_stage "$stage")")"
  [[ "$result" == "rebased:$(git -C "$work" rev-parse HEAD)" ]] || fail landing_rebase "setup: want a rebase, got $result"
  ran rebase || fail landing_rebase "setup: no rebase ran"
  none_in_worktree landing_rebase
}

# Call site: the rebase --abort in rebase_disjoint_run_branch.
case_landing_rebase_abort() {
  local result
  make_repo landing-abort 04-abort
  mkdir "$work/collision"
  printf 'child\n' > "$work/collision/child.txt"
  git -C "$work" add collision/child.txt
  git -C "$work" commit -qm worker
  printf 'file\n' > "$repo/collision"
  git -C "$repo" add collision
  git -C "$repo" commit -qm 'dev moves'
  result="$(GIT_TRACE2_EVENT="$trace" rebase_disjoint_run_branch "$repo" "$work" "$base_tip" dev "$(run_branch_for_stage "$stage")")"
  [[ "$result" == conflict ]] || fail landing_rebase_abort "setup: want a conflict, got $result"
  ran --abort || fail landing_rebase_abort "setup: no rebase was aborted"
  none_in_worktree landing_rebase_abort
}

# Call site: the commit in commit_stage_work, reached by preserving a failed
# attempt.
case_preserve_commit() {
  make_repo preserve 05-preserve
  printf '{"overall":"FAIL","criteria":[]}\n' > "$repo/state/verifiers/$stage.json"
  GIT_TRACE2_EVENT="$trace" preserve_failed_work "$repo" "$state" "$stage" "$repo/state/verifiers/$stage.json" 2>/dev/null \
    || fail preserve_commit "setup: the attempt was not preserved"
  git -C "$repo" cat-file -e "wip/$stage-attempt-1:worker.txt" 2>/dev/null \
    || fail preserve_commit "setup: the wip branch does not hold the work"
  none_in_worktree preserve_commit
}

# pair_landed: the stage is a pipeline tail and its head is dev's tip.
pair_landed() {
  state_apply_json "$state" '
    .stages = [{id: "06-head", status: "completed", base_branch: "dev", commit: $head,
                integration: {state: "merged"}}] + .stages
    | del(.stages[1].verifier_artefact)
    | .pipeline_pair = {head: "06-head", tail: "07-tail", base_tip: $base, phase: "head-landed", rebase_required: true}' \
    --arg head "$(git -C "$repo" rev-parse dev)" --arg base "$base_tip"
}

# Call site: the rebase in pipeline_prepare_tail_rebase.
case_tail_rebase() {
  make_repo tail-rebase 07-tail
  contain_dev
  pair_landed
  GIT_TRACE2_EVENT="$trace" pipeline_prepare_tail_rebase "$repo" "$state" "$stage" 2>/dev/null \
    || fail tail_rebase "setup: the tail was not rebased"
  [[ -f "$work/worker.txt" ]] || fail tail_rebase "setup: the tail lost its own file"
  ran rebase || fail tail_rebase "setup: no rebase ran"
  none_in_worktree tail_rebase
}

# Call site: the rebase --abort in pipeline_prepare_tail_rebase. The tail's net
# diff is disjoint from the head's, so the pair passes the overlap check, but
# replaying the tail's own commit conflicts.
case_tail_rebase_abort() {
  make_repo tail-abort 07-tail
  printf 'moved\n' > "$repo/moved.txt"
  git -C "$repo" add moved.txt
  git -C "$repo" commit -qm 'dev moves'
  pair_landed
  printf 'other\n' > "$work/moved.txt"
  git -C "$work" add moved.txt
  git -C "$work" commit -qm 'tail collides'
  git -C "$work" rm -q moved.txt
  if GIT_TRACE2_EVENT="$trace" pipeline_prepare_tail_rebase "$repo" "$state" "$stage" 2>/dev/null; then
    fail tail_rebase_abort "setup: the colliding tail was rebased"
  fi
  ran --abort || fail tail_rebase_abort "setup: no rebase was aborted"
  none_in_worktree tail_rebase_abort
}

cases=(landing_lock pass_commit landing_rebase landing_rebase_abort preserve_commit tail_rebase tail_rebase_abort)
if [[ $# -gt 0 ]]; then
  known=""
  for c in "${cases[@]}"; do [[ "$c" == "$1" ]] && known=1; done
  [[ -n "$known" ]] || fail "$1" "unknown case"
  cases=("$1")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
printf 'PASS: 393-landing-leaves-no-maintenance-lock\n'
