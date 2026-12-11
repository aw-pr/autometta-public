#!/usr/bin/env bash
# Frozen oracle for stage card 269: an idle tick fire writes nothing to the
# subscriber's object store, and every snapshot that should commit still does.
# Offline; every repository is a throwaway under one temporary directory.
# Run one case by naming it: bash scripts/tick-stops-leaving-loose-objects-contract-smoke.sh idle_fires
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/autometta-269.XXXXXX")"
trap 'chmod -R u+w "$tmp_root" 2>/dev/null || true; rm -rf "$tmp_root"' EXIT
export AUTOMETTA_HOME="$tmp_root/home" PHAT_CONTROLLER_HOME="$tmp_root/home"
mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/269-tick-stops-leaving-loose-objects.md
fail() { printf 'FAIL: 269-tick-stops-leaving-loose-objects: %s: %s\n' "$1" "$2" >&2; exit 1; }

# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
IFS=$'\n\t'

state_ref=refs/heads/autometta/state

# Every file under .git/objects: loose objects and packs alike. A rewrite of an
# object that already exists adds no file, so this counts new objects only.
object_files() { find "$1/.git/objects" -type f | wc -l | tr -d ' '; }
snapshot_count() { git -C "$1" rev-list --count "$state_ref" 2>/dev/null || printf '0\n'; }

write_state() {
  local dir="$1" n="$2" stages="${3:-[]}"
  cat > "$dir/state/state.yaml" <<YAML
version: 1
current_stage: null
last_tick_at: "2026-12-11T00:$(printf '%02d' "$n"):00Z"
tick_count: $n
clock_tick_budget_remaining: 400
stages: $stages
YAML
  cat > "$dir/state/budget.json" <<JSON
{
  "version": 1,
  "token_cap_total": 1000000,
  "tokens_spent": 0,
  "clock_tick_cap": 400,
  "clock_ticks_used": 0,
  "idle_ticks_used": $n,
  "halted": false,
  "window_started_at": "2026-12-11"
}
JSON
}

# A subscriber-shaped repo: state/ ignored except the envelopes directory,
# which the snapshot captures with a plain add, as in a real subscriber.
make_repo() {
  local dir="$tmp_root/$1"
  mkdir -p "$dir/state/envelopes" "$dir/state/logs"
  (
    cd "$dir"
    git init -q -b dev .
    git config user.email smoke@local
    git config user.name smoke
    git config commit.gpgsign false
    printf 'state/*\n!state/envelopes/\n' > .gitignore
    printf '# envelopes\n' > state/envelopes/README.md
    printf 'seed\n' > README.md
    git add -A
    git commit -qm seed
  )
  write_state "$dir" 1
  printf '%s\n' "$dir"
}

# A one-repo fleet driven by the real tick.sh from a copy of this checkout.
make_fleet() {
  local name="$1" fleet="$tmp_root/$1"
  local harness="$fleet/harness" controller="$fleet/controller" repo="$fleet/repo"
  mkdir -p "$harness" "$controller/subscribers" "$controller/log" "$repo/state"
  cp -R "$root/scripts" "$root/templates" "$root/bin" "$harness/"
  cat > "$harness/scripts/check-installed-build.sh" <<'STUB'
#!/usr/bin/env bash
printf '{"status":"current","stale":false,"installed_sha":"fixture","checkout_sha":"fixture","checked_at":"2026-12-11T00:00:00Z"}\n'
STUB
  chmod +x "$harness/scripts/check-installed-build.sh"
  cat > "$repo/state/state.yaml" <<'YAML'
version: 1
current_stage: null
last_tick_at: "2000-01-01T00:00:00Z"
tick_count: 0
clock_tick_budget_remaining: 400
stages: []
YAML
  cat > "$repo/state/budget.json" <<'JSON'
{"version":1,"token_cap_total":1000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,"clock_tick_cap":400,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false,"window_started_at":"2026-12-11"}
JSON
  (
    cd "$repo"
    git init -q -b dev
    git config user.email smoke@local
    git config user.name smoke
    git config commit.gpgsign false
    printf 'state/**\n' > .gitignore
    printf 'fixture\n' > README.md
    git add .gitignore README.md
    git commit -qm seed
  )
  printf 'repo_path: "%s"\nweight: 100\nenabled: true\n' "$repo" > "$controller/subscribers/repo.yaml"
  printf '%s\n' "$fleet"
}

fire() {
  local fleet="$1" label="$2"
  shift 2
  env "$@" AUTOMETTA_ROOT="$fleet/harness" AUTOMETTA_HOME="$fleet/controller" \
    PHAT_CONTROLLER_HOME="$fleet/controller" \
    "$fleet/harness/scripts/tick.sh" >"$fleet/$label.log" 2>&1 </dev/null || true
}

# Criterion: an idle fire of the real tick adds no object file.
case_idle_fires() {
  local fleet repo n before after commits
  fleet="$(make_fleet idle-fleet)"
  repo="$fleet/repo"
  fire "$fleet" fire1
  [[ "$(snapshot_count "$repo")" == 1 ]] || fail idle_fires "the first fire wrote no state snapshot"
  commits="$(snapshot_count "$repo")"
  for n in 2 3 4; do
    before="$(object_files "$repo")"
    fire "$fleet" "fire$n"
    after="$(object_files "$repo")"
    [[ "$(yq -r '.tick_count' "$repo/state/state.yaml")" == "$n" ]] \
      || fail idle_fires "fire $n did not run a tick (tick_count is $(yq -r '.tick_count' "$repo/state/state.yaml"))"
    [[ "$after" -eq "$before" ]] \
      || fail idle_fires "idle fire $n added $((after - before)) object files to the repo's object store (want 0)"
  done
  [[ "$(snapshot_count "$repo")" == "$commits" ]] || fail idle_fires "an idle fire added a state snapshot commit"
}

# Constraint: the tick runs no gc, repack, prune or maintenance, on an idle
# fire or a real one.
case_no_housekeeping() {
  local fleet repo trace dir
  fleet="$(make_fleet housekeeping-fleet)"
  repo="$fleet/repo"
  trace="$fleet/git-trace.log"
  : > "$trace"
  fire "$fleet" fire1 GIT_TRACE="$trace"
  fire "$fleet" fire2 GIT_TRACE="$trace"
  [[ -s "$trace" ]] || fail no_housekeeping "GIT_TRACE recorded nothing (fixture did not run git)"
  dir="$(make_repo housekeeping-repo)"
  commit_state_branch "$dir"
  write_state "$dir" 2
  GIT_TRACE="$trace" commit_state_branch "$dir"
  write_state "$dir" 3 '[{id: 01-real, status: pending}]'
  GIT_TRACE="$trace" commit_state_branch "$dir"
  if grep -Eq 'built-in: git (gc|repack|prune|prune-packed|maintenance|pack-objects)( |$)' "$trace"; then
    fail no_housekeeping "the tick ran $(grep -Eo 'built-in: git (gc|repack|prune|prune-packed|maintenance|pack-objects)' "$trace" | head -1)"
  fi
}

# Regression: a real state change still adds exactly one commit, holding the
# raw files with the odometer fields as they are on disk.
case_real_change() {
  local dir before body
  dir="$(make_repo real-change)"
  commit_state_branch "$dir"
  before="$(snapshot_count "$dir")"
  write_state "$dir" 2 '[{id: 01-real, status: pending}]'
  commit_state_branch "$dir"
  [[ "$(snapshot_count "$dir")" == "$((before + 1))" ]] \
    || fail real_change "a changed stage list added $(( $(snapshot_count "$dir") - before )) commits (want 1)"
  [[ "$(git -C "$dir" show "$state_ref:state/state.yaml")" == "$(cat "$dir/state/state.yaml")" ]] \
    || fail real_change "the snapshot's state.yaml is not the file on disk"
  [[ "$(git -C "$dir" show "$state_ref:state/budget.json")" == "$(cat "$dir/state/budget.json")" ]] \
    || fail real_change "the snapshot's budget.json is not the file on disk"
  git -C "$dir" show "$state_ref:state/state.yaml" | grep -q '^tick_count: 2$' \
    || fail real_change "the snapshot dropped the odometer field tick_count"
  body="$(git -C "$dir" log -1 --format=%b "$state_ref")"
  [[ "$body" == *"captured: state/state.yaml state/budget.json"* ]] \
    || fail real_change "the commit body does not name what was captured: [$body]"
}

# Regression: a change only under state/envelopes, or only in
# state/facts-pending.jsonl, still commits on an otherwise idle fire.
case_other_paths() {
  local dir before
  dir="$(make_repo other-paths)"
  commit_state_branch "$dir"
  before="$(snapshot_count "$dir")"
  write_state "$dir" 2
  printf '{"stage":"01-real","status":"pass"}\n' > "$dir/state/envelopes/01-real.json"
  commit_state_branch "$dir"
  [[ "$(snapshot_count "$dir")" == "$((before + 1))" ]] || fail other_paths "a new envelope did not commit"
  git -C "$dir" cat-file -e "$state_ref:state/envelopes/01-real.json" 2>/dev/null \
    || fail other_paths "the snapshot does not hold the new envelope"
  before="$(snapshot_count "$dir")"
  write_state "$dir" 3
  printf '{"fact":"one"}\n' > "$dir/state/facts-pending.jsonl"
  commit_state_branch "$dir"
  [[ "$(snapshot_count "$dir")" == "$((before + 1))" ]] || fail other_paths "a spooled fact did not commit"
  [[ "$(git -C "$dir" show "$state_ref:state/facts-pending.jsonl" 2>/dev/null)" == '{"fact":"one"}' ]] \
    || fail other_paths "the snapshot does not hold state/facts-pending.jsonl"
}

# Regression: the first snapshot, with no state ref yet, commits; a fire
# identical to its parent adds nothing and leaves the snapshot readable.
case_first_and_unchanged() {
  local dir before
  dir="$(make_repo first)"
  commit_state_branch "$dir"
  [[ "$(snapshot_count "$dir")" == 1 ]] || fail first_and_unchanged "the first snapshot did not commit"
  before="$(object_files "$dir")"
  commit_state_branch "$dir"
  [[ "$(snapshot_count "$dir")" == 1 ]] || fail first_and_unchanged "an unchanged state added a commit"
  [[ "$(object_files "$dir")" -eq "$before" ]] || fail first_and_unchanged "an unchanged state added object files"
  [[ "$(git -C "$dir" show "$state_ref:state/state.yaml")" == "$(cat "$dir/state/state.yaml")" ]] \
    || fail first_and_unchanged "the snapshot's state.yaml is no longer readable"
}

# Constraint: nothing a wip ref, a stash, the state branch or an unreachable
# object still holds is removed by any fire.
case_history_kept() {
  local dir dangling wip_tip stash_tip state_tip n
  dir="$(make_repo history)"
  commit_state_branch "$dir"
  dangling="$(printf 'dangling work %s\n' "$$" | git -C "$dir" hash-object -w --stdin)"
  (
    cd "$dir"
    git checkout -q -b wip/01-real-attempt-1
    printf 'attempt\n' > attempt.txt
    git add attempt.txt
    git commit -qm 'attempt 1'
    git checkout -q dev
    printf 'stashed\n' >> README.md
    git stash -q
  )
  wip_tip="$(git -C "$dir" rev-parse wip/01-real-attempt-1)"
  stash_tip="$(git -C "$dir" rev-parse refs/stash)"
  for n in 2 3 4; do
    write_state "$dir" "$n"
    commit_state_branch "$dir"
  done
  write_state "$dir" 5 '[{id: 01-real, status: failed}]'
  commit_state_branch "$dir"
  state_tip="$(git -C "$dir" rev-parse "$state_ref")"
  git -C "$dir" cat-file -e "$dangling" 2>/dev/null || fail history_kept "an unreachable object was removed"
  [[ "$(git -C "$dir" rev-parse -q --verify wip/01-real-attempt-1)" == "$wip_tip" ]] \
    || fail history_kept "the wip ref moved or vanished"
  git -C "$dir" cat-file -e "$wip_tip:attempt.txt" 2>/dev/null || fail history_kept "the wip attempt's tree is gone"
  [[ "$(git -C "$dir" rev-parse -q --verify refs/stash)" == "$stash_tip" ]] || fail history_kept "the stash moved or vanished"
  git -C "$dir" cat-file -e "$stash_tip^{tree}" 2>/dev/null || fail history_kept "the stash's tree is gone"
  git -C "$dir" cat-file -e "$state_tip^{tree}" 2>/dev/null || fail history_kept "the state snapshot's tree is gone"
  [[ "$(snapshot_count "$dir")" == 2 ]] || fail history_kept "want 2 state snapshots (first and the failed stage), got $(snapshot_count "$dir")"
}

# Constraint: a snapshot that cannot be written never fails the tick and
# never moves the state ref.
case_nonfatal() {
  local dir tip rc=0
  dir="$(make_repo nonfatal)"
  commit_state_branch "$dir"
  tip="$(git -C "$dir" rev-parse "$state_ref")"
  write_state "$dir" 2 '[{id: 01-real, status: pending}]'
  chmod -R a-w "$dir/.git/objects"
  commit_state_branch "$dir" || rc=$?
  chmod -R u+w "$dir/.git/objects"
  [[ $rc -eq 0 ]] || fail nonfatal "commit_state_branch returned $rc with an unwritable object store (want 0)"
  [[ "$(git -C "$dir" rev-parse "$state_ref")" == "$tip" ]] || fail nonfatal "the state ref moved although nothing could be written"
  rc=0
  mkdir -p "$tmp_root/not-a-repo/state"
  write_state "$tmp_root/not-a-repo" 1
  commit_state_branch "$tmp_root/not-a-repo" || rc=$?
  [[ $rc -eq 0 ]] || fail nonfatal "commit_state_branch returned $rc outside a git repository (want 0)"
}

# Deliverable: the setup doc tells the operator where scratch trees come from
# and what a stale maintenance lock does.
case_docs() {
  local doc="$root/docs/setup.md"
  grep -Fq 'git worktree add' "$doc" || fail docs "docs/setup.md: missing [git worktree add]"
  grep -Fq 'objects/maintenance.lock' "$doc" || fail docs "docs/setup.md: missing [objects/maintenance.lock]"
}

cases=(idle_fires no_housekeeping real_change other_paths first_and_unchanged history_kept nonfatal docs)
if [[ $# -gt 0 ]]; then
  known=""
  for c in "${cases[@]}"; do [[ "$c" == "$1" ]] && known=1; done
  [[ -n "$known" ]] || fail "$1" "unknown case"
  cases=("$1")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
printf 'PASS: 269-tick-stops-leaving-loose-objects\n'
