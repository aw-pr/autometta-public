#!/usr/bin/env bash
# Frozen contract for stage card 331. The tick records what a landing would
# commit, outside state/, before an ordinary verifier starts, and compares it
# after the verdict. On any difference it lands nothing: the stage stops as
# stalled with marker verifier_changed_tree, an escalation names the
# differing paths (names only), and the run worktree keeps every byte.
#
# Every case builds its own throwaway subscriber inside a temporary HOME and
# drives the real scripts: queue insertion (add-stage.sh), the tick's own fire
# (_process_repo_locked), the real worker launcher with a stub op-fetch in
# place of the agent, and the real recovery-plan and reassess verbs. Only the
# verifier process (spawn_verifier_for_stage), the provider-window, spend and
# network gates and the state-branch snapshot are stood in for. The test plays
# the worker and the verifier: it edits the run worktree, writes the envelope
# and the verdict, and stops the launched processes.
#
# Usage: verifier-leaves-the-tree-unchanged-contract-smoke.sh [case]
#   case: one case name, or a prefix (changed, controls, ...) to run every
#         case that starts with it.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local pid
  while IFS= read -r pid; do
    [[ -n "$pid" ]] && builtin kill "$pid" 2>/dev/null || true
  done <"$scratch/pids"
  chmod -R u+w "$scratch" 2>/dev/null || true
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 331-verifier-leaves-the-tree-unchanged: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/331-verifier-leaves-the-tree-unchanged.md
only="${1:-}"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_ALLOW_PROTOCOL=file PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 VTREE_PIDS="$scratch/pids"
mkdir -p "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$HOME/repos" "$scratch/bin"
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$VTREE_PIDS"
exec sleep 7193
STUB
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
chmod +x "$scratch/bin/op-fetch" "$scratch/bin/git-push-check"
export PATH="$scratch/bin:$PATH"
pc="$root/scripts/phat-controller.sh"
# shellcheck source=./phat-controller.sh
source "$pc"
set -euo pipefail
IFS=$'\n\t'

quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
worker_id='GPT-6.2 Sol <gpt-6-2-sol@local>'
verifier_id='Claude Opus 5.5 <claude-opus-5-5@local>'
orchestrator_id='Fixture Orchestrator <fixture-orchestrator@local>'
sentinel='VTREE-CONTENT-SENTINEL-6b1f'
head_at_dispatch=""

# The verifier process is a sleep the test stops; the tick's own dispatch
# site (everything up to this call) is the real one.
spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" id pid
  id="$(basename "$card_path" .md)"
  sleep 7193 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).verifier_pid = $pid
     | (.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' \
    --arg id "$id" --argjson pid "$pid"
}

new_repo() {
  local file n
  name="$1"
  repo="$HOME/repos/$name/repo"
  yaml="$repo/state/state.yaml"
  log_file="$scratch/$name.tick.log"
  mkdir -p "$repo/stage-cards" "$repo/memory"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  git -C "$repo" config core.fileMode true
  printf '%s\n' 'state/**' 'build/' '*.log' >"$repo/.gitignore"
  printf 'Fixture memory.\n' >"$repo/memory/README.md"
  for file in work alpha-kept bravo-gone charlie-mode; do
    : >"$repo/$file.txt"
    for n in 1 2 3 4 5; do printf '%s %s\n' "$file" "$n" >>"$repo/$file.txt"; done
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":9,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
}

card() {
  local id="$1"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** %s\n- **Worker:** %s\n- **Verifier:** %s\n' "$orchestrator_id" "$worker_id" "$verifier_id"
    printf -- '- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n- **Path claims:** work.txt\n'
    printf '\n## Deliverables\n\n1. `work.txt`: the work.\n'
    printf '\n## Acceptance criteria\n\n1. Show the result.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
  git -C "$repo" add "stage-cards/$id.md"
  git -C "$repo" commit -qm "card $id"
}

queue() {
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" >>"$scratch/$name.admit.log" 2>&1 \
    || die "setup: $1 was refused at admission: $(tail -n 1 "$scratch/$name.admit.log")"
}

st() { state_json "$yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
tick() { _process_repo_locked "$repo" "" >>"$log_file" 2>&1 || true; }
tick_until() {
  local i
  for i in 1 2 3 4 5; do
    tick
    state_json "$yaml" | jq -e "$2" >/dev/null 2>&1 && return 0
  done
  die "setup: $1 (tick log: $(tail -n 2 "$log_file" | tr '\n' ' '))"
}
status_is() { printf '[.stages[] | select(.id == "%s")][0].status == "%s"' "$1" "$2"; }
settled() { printf '[.stages[] | select(.id == "%s")][0].status | IN("completed","stalled","verifier_failed","failed")' "$1"; }
has_verifier() { printf '([.stages[] | select(.id == "%s")][0].verifier_pid // null) != null' "$1"; }
stop_pid() {
  local i
  [[ -n "$1" ]] || return 0
  builtin kill "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    builtin kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  die "setup: process $1 did not exit"
}
edit_line() {
  awk -v n="$2" -v t="$3" 'NR == n { $0 = t } { print }' "$1" >"$1.next"
  cat "$1.next" >"$1"
  rm -f "$1.next"
}
work_dir_of() { worktree_path_for_stage "$repo" "$1"; }
failures() { jq -r '.consecutive_failures' "$repo/state/budget.json"; }

finish_worker() {
  local id="$1" pid
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  pid="$(st "$id" .worker_pid)"
  [[ -n "$pid" ]] || die "setup: $id has no worker_pid; the launcher did not start it"
  stop_pid "$pid"
}
verdict() {
  local pid
  pid="$(st "$1" .verifier_pid)"
  [[ -n "$pid" ]] || die "setup: $1 has no live verifier"
  if [[ "$2" == PASS ]]; then
    jq -n --arg id "$1" '{stage_id:$id,overall:"PASS",headline:"fixture pass",criteria:[{id:1,name:"fixture",verdict:"PASS",evidence:"ok"}]}' \
      >"$repo/state/verifiers/$1.json"
  else
    jq -n --arg id "$1" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,name:"fixture",verdict:"FAIL",evidence:"the work is wrong"}]}' \
      >"$repo/state/verifiers/$1.json"
  fi
  stop_pid "$pid"
}
# Queue one stage, play its worker, and let the real tick dispatch its verifier.
to_verifier() {
  local id="$1"
  card "$id"
  queue "$id"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  edit_line "$(work_dir_of "$id")/work.txt" 1 "work of $id"
  finish_worker "$id"
  tick_until "the verifier of $id was not dispatched" "$(has_verifier "$id")"
}

# Everything a person would see of the run worktree: HEAD, status, the
# index entries with their flags, and the bytes and mode of every file outside
# .git and state. Raw index bytes (the stat cache) are not compared.
fingerprint() {
  local dir="$1" f
  git -C "$dir" rev-parse HEAD
  git -C "$dir" status --porcelain=v1 --untracked-files=all --ignored
  git -C "$dir" ls-files --stage -v
  ( cd "$dir" && find . -path ./.git -prune -o -path ./state -prune -o -type f -print | LC_ALL=C sort ) |
    while IFS= read -r f; do
      printf '%s %s %s\n' "$f" "$(stat -f %p "$dir/$f" 2>/dev/null || stat -c %a "$dir/$f")" "$(shasum -a 256 <"$dir/$f" | cut -d' ' -f1)"
    done
}

objects() { find "$1/.git/objects" -type f | wc -l | tr -d ' '; }
# The escalations written for this case's subscriber only; the folder is
# shared by every case in one run.
escalations_text() {
  local f
  while IFS= read -r f; do
    grep -Fxq "repo: \"$repo\"" "$f" && cat "$f"
  done < <(find "$AUTOMETTA_ESCALATIONS" -type f -name '*.md' 2>/dev/null)
  return 0
}

# The refusal every changed-tree case expects. $1 stage, $2 newline-separated
# path names the escalation must name, $3 the run tip expected after refusal.
expect_refused() {
  local id="$1" names="$2" tip="$3" dev_before="$4" failures_before="$5" print_before="$6"
  local objects_before="$7" attempts_before="${8:-}"
  local work n path esc
  work="$(work_dir_of "$id")"
  [[ -n "$attempts_before" ]] || attempts_before="$(st "$id" .verifier_attempts)"
  tick_until "the verdict of $id was not consumed" "$(settled "$id")"
  for n in 1 2 3; do tick; done
  [[ "$(st "$id" .status)" == stalled ]] || fail "$name: the stage is '$(st "$id" .status)', not stalled, after the verifier changed the tree"
  [[ "$(st "$id" .stall_marker)" == verifier_changed_tree ]] || fail "$name: stall marker is '$(st "$id" .stall_marker)', not verifier_changed_tree"
  [[ "$(git -C "$repo" rev-parse dev)" == "$dev_before" ]] || fail "$name: dev moved although the verifier changed the tree"
  [[ -z "$(st "$id" .commit)" && "$(st "$id" .integration.state)" != merged ]] || fail "$name: the stage recorded a landing"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$tip" ]] || fail "$name: the run branch moved after the verdict (a preservation or landing commit was made)"
  [[ -z "$(git -C "$repo" for-each-ref --format='%(refname)' "refs/heads/wip/$id-*")" ]] || fail "$name: a wip preservation branch was made"
  [[ "$(fingerprint "$work")" == "$print_before" ]] || fail "$name: the run worktree changed after the verdict (the tick restored, reverted or staged something)"
  [[ -L "$work/state" && "$(cd "$work/state" && pwd -P)" == "$(cd "$repo/state" && pwd -P)" ]] || fail "$name: the run worktree's state link was changed"
  [[ -z "$(git -C "$work" ls-files -- state)" ]] || fail "$name: state is in the run worktree's index"
  [[ "$(st "$id" .verifier_attempts)" == "$attempts_before" ]] || fail "$name: verifier_attempts went from $attempts_before to $(st "$id" .verifier_attempts); a verifier was dispatched again after the refusal"
  [[ "$(objects "$repo")" == "$objects_before" ]] || fail "$name: the refusal added $(( $(objects "$repo") - objects_before )) object files to the subscriber's object store (want 0)"
  [[ "$(failures)" == "$((failures_before + 1))" ]] || fail "$name: consecutive_failures went from $failures_before to $(failures), want exactly one more"
  esc="$(escalations_text)"
  [[ -n "$esc" ]] || fail "$name: no escalation was written"
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    grep -Fq -- "$path" <<<"$esc" || fail "$name: no escalation names the differing path $path"
  done <<<"$names"
  ! grep -Fq -- "$sentinel" <<<"$esc" || fail "$name: an escalation carries file content"
  for path in "$head_at_dispatch" "$tip"; do
    [[ -z "$path" ]] || ! grep -Fq -- "$path" <<<"$esc" || fail "$name: an escalation carries a commit id ($path)"
  done
}

# Shared shape of every changed-tree case: $2 is a function that plays the
# verifier's edit in the run worktree; $3 PASS or FAIL.
changed_case() {
  local id="$1" edit="$2" overall="$3" names="$4" work dev_before failures_before tip
  new_repo "$name"
  to_verifier "$id"
  work="$(work_dir_of "$id")"
  head_at_dispatch="$(git -C "$work" rev-parse HEAD)"
  "$edit" "$work"
  dev_before="$(git -C "$repo" rev-parse dev)"
  failures_before="$(failures)"
  tip="$(git -C "$work" rev-parse HEAD)"
  local print_before objects_before
  print_before="$(fingerprint "$work")"
  objects_before="$(objects "$repo")"
  verdict "$id" "$overall"
  expect_refused "$id" "$names" "$tip" "$dev_before" "$failures_before" "$print_before" "$objects_before"
}

# The verifier changes the tree and dies without a verdict. A later verifier
# dispatch must not take the changed tree as its starting point: either the
# re-dispatch is refused, or the later verdict is. Nothing lands either way.
case_changed_redispatch() {
  local id=01-redispatch work dev_before failures_before tip print_before objects_before pid attempts i
  new_repo "$name"
  to_verifier "$id"
  work="$(work_dir_of "$id")"
  edit_modified "$work"
  dev_before="$(git -C "$repo" rev-parse dev)"
  failures_before="$(failures)"
  tip="$(git -C "$work" rev-parse HEAD)"
  print_before="$(fingerprint "$work")"
  pid="$(st "$id" .verifier_pid)"
  attempts="$(st "$id" .verifier_attempts)"
  stop_pid "$pid"
  for i in 1 2 3 4 5; do
    tick
    [[ "$(st "$id" .status)" == in_progress && "$(st "$id" .verifier_attempts)" == "$attempts" ]] || break
  done
  if [[ "$(st "$id" .status)" == in_progress ]]; then
    [[ -n "$(st "$id" .verifier_pid)" ]] || die "setup: the dead verifier of $id was neither refused nor re-dispatched"
    attempts="$(st "$id" .verifier_attempts)"
    objects_before="$(objects "$repo")"
    verdict "$id" PASS
  else
    objects_before="$(objects "$repo")"
  fi
  expect_refused "$id" 'alpha-kept.txt' "$tip" "$dev_before" "$failures_before" "$print_before" "$objects_before" "$attempts"
}

# Compatibility: a verifier started without the tick's record (as for a stage
# dispatched before this change) is not stopped; an unchanged tree lands.
case_compat_no_record() {
  local id=01-norecord pid
  new_repo "$name"
  card "$id"
  queue "$id"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  edit_line "$(work_dir_of "$id")/work.txt" 1 "work of $id"
  finish_worker "$id"
  sleep 7193 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$yaml" \
    '(.stages[] | select(.id == $id)) |= (.verifier_pid = $pid | .verifier_attempts = 1
       | .verifier_started_at = $now | .verifier_artefact = ("state/verifiers/" + $id + ".json"))' \
    --arg id "$id" --argjson pid "$pid" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  tick
  [[ "$(st "$id" .verifier_pid)" == "$pid" ]] || die "setup: the tick replaced the seeded verifier"
  verdict "$id" PASS
  tick_until "the PASS of $id was not consumed" "$(settled "$id")"
  [[ "$(st "$id" .status)" == completed && "$(st "$id" .integration.state)" == merged ]] \
    || fail "$name: a stage whose verifier has no tree record did not land on an unchanged tree (status $(st "$id" .status), marker $(st "$id" .stall_marker))"
}

edit_modified() { printf '%s\n' "$sentinel" >>"$1/alpha-kept.txt"; }
edit_deleted() { rm "$1/bravo-gone.txt"; }
edit_untracked() { printf '%s\n' "$sentinel" >"$1/delta-new.txt"; }
edit_mode() { chmod +x "$1/charlie-mode.txt"; }
edit_committed() {
  printf '%s\n' "$sentinel" >>"$1/alpha-kept.txt"
  git -C "$1" add alpha-kept.txt && git -C "$1" commit -qm 'verifier commit'
}
edit_two() { printf '%s\n' "$sentinel" >>"$1/alpha-kept.txt"; printf '%s\n' "$sentinel" >"$1/delta-new.txt"; }

case_changed_modified() { changed_case 01-modified edit_modified PASS 'alpha-kept.txt'; }
case_changed_deleted() { changed_case 01-deleted edit_deleted PASS 'bravo-gone.txt'; }
case_changed_untracked() { changed_case 01-untracked edit_untracked PASS 'delta-new.txt'; }
case_changed_mode() { changed_case 01-mode edit_mode PASS 'charlie-mode.txt'; }
case_changed_committed() { changed_case 01-committed edit_committed PASS 'alpha-kept.txt'; }
edit_empty_commit() { git -C "$1" commit -q --allow-empty -m 'verifier empty commit'; }
# Only HEAD moved: the escalation names the single entry HEAD and no path.
case_changed_head_only() {
  local esc f
  changed_case 01-headonly edit_empty_commit PASS 'HEAD'
  esc="$(escalations_text)"
  grep -Fxq 'HEAD' <<<"$esc" || fail "$name: no escalation carries the entry HEAD on a line of its own"
  for f in work.txt alpha-kept.txt bravo-gone.txt charlie-mode.txt .gitignore memory/README.md stage-cards/01-headonly.md; do
    ! grep -Fxq -- "$f" <<<"$esc" || fail "$name: an escalation names the path $f although only HEAD moved"
  done
}

# The fresh listing cannot be computed at consume time: the verifier leaves a
# file git cannot read, so staging the run tree fails. The stage is refused
# and the escalation says the comparison was unavailable.
case_changed_unlistable() {
  local id=01-unlistable work dev_before failures_before tip esc
  new_repo "$name"
  to_verifier "$id"
  work="$(work_dir_of "$id")"
  printf '%s\n' "$sentinel" >"$work/echo-unreadable.txt"
  chmod 000 "$work/echo-unreadable.txt"
  dev_before="$(git -C "$repo" rev-parse dev)"
  failures_before="$(failures)"
  tip="$(git -C "$work" rev-parse HEAD)"
  verdict "$id" PASS
  tick_until "the verdict of $id was not consumed" "$(settled "$id")"
  tick
  [[ "$(st "$id" .status)" == stalled && "$(st "$id" .stall_marker)" == verifier_changed_tree ]] \
    || fail "$name: a tree that could not be listed is '$(st "$id" .status)/$(st "$id" .stall_marker)', not stalled/verifier_changed_tree"
  [[ "$(git -C "$repo" rev-parse dev)" == "$dev_before" ]] || fail "$name: dev moved although the comparison was unavailable"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$tip" ]] || fail "$name: the run branch moved"
  [[ -f "$work/echo-unreadable.txt" && ! -r "$work/echo-unreadable.txt" ]] || fail "$name: the unreadable file was removed or its mode changed"
  [[ "$(failures)" == "$((failures_before + 1))" ]] || fail "$name: consecutive_failures went from $failures_before to $(failures), want exactly one more"
  esc="$(escalations_text)"
  grep -Fq 'comparison unavailable' <<<"$esc" || fail "$name: no escalation says 'comparison unavailable'"
  ! grep -Fq -- "$sentinel" <<<"$esc" || fail "$name: an escalation carries file content"
}
case_changed_fail_verdict() {
  changed_case 01-failverdict edit_two FAIL "alpha-kept.txt
delta-new.txt"
  [[ "$(st 01-failverdict '.fix_loop.state')" != open ]] || fail "$name: a fix loop opened on a changed tree"
  [[ -z "$(st 01-failverdict .fixer_pid)" ]] || fail "$name: a fixer was started on a changed tree"
}

# Controls: writes under state/ and to gitignored output are not part of what
# a landing commits, so the stage lands as it does today, and the ignored
# output stays out of the landing.
case_controls_land() {
  local id=01-controls work landed
  new_repo "$name"
  to_verifier "$id"
  work="$(work_dir_of "$id")"
  mkdir -p "$repo/state/uat/$id/verifier" "$work/build"
  printf 'evidence\n' >"$repo/state/uat/$id/verifier/run.txt"
  printf 'output\n' >"$work/build/out.bin"
  printf 'log\n' >"$work/verifier.log"
  verdict "$id" PASS
  tick_until "the PASS of $id was not consumed" "$(settled "$id")"
  [[ "$(st "$id" .status)" == completed ]] || fail "$name: a tree changed only under state/ and in ignored output did not land (status $(st "$id" .status), marker $(st "$id" .stall_marker))"
  [[ "$(st "$id" .integration.state)" == merged ]] || fail "$name: the control did not merge ($(st "$id" .integration.state))"
  landed="$(git -C "$repo" rev-parse dev)"
  [[ "$(git -C "$repo" show "$landed:work.txt" | head -n 1)" == "work of $id" ]] || fail "$name: the worker's change is not in the landing"
  ! git -C "$repo" cat-file -e "$landed:build/out.bin" 2>/dev/null || fail "$name: ignored output reached the landing"
  ! git -C "$repo" cat-file -e "$landed:verifier.log" 2>/dev/null || fail "$name: ignored log reached the landing"
}

case_controls_unchanged() {
  local id=01-unchanged
  new_repo "$name"
  to_verifier "$id"
  verdict "$id" PASS
  tick_until "the PASS of $id was not consumed" "$(settled "$id")"
  [[ "$(st "$id" .status)" == completed && "$(st "$id" .integration.state)" == merged ]] \
    || fail "$name: an unchanged tree did not land (status $(st "$id" .status), marker $(st "$id" .stall_marker))"
  [[ "$(failures)" == 0 ]] || fail "$name: an unchanged landing counted a failure"
}

# Cost: once the verifier is running, further fires add no object file to the
# subscriber's object store, and the record never enters the run worktree's
# index or tree.
case_cost_no_objects() {
  local id=01-cost before after n work idx_before
  new_repo "$name"
  card "$id"
  queue "$id"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  work="$(work_dir_of "$id")"
  edit_line "$work/work.txt" 1 "work of $id"
  finish_worker "$id"
  idx_before="$(git -C "$work" ls-files -s)"
  before="$(objects "$repo")"
  tick_until "the verifier of $id was not dispatched" "$(has_verifier "$id")"
  after="$(objects "$repo")"
  (( after == before )) || fail "$name: the fire that dispatched the verifier added $((after - before)) object files (want 0)"
  for n in 1 2 3; do tick; done
  [[ -n "$(st "$id" .verifier_pid)" ]] || die "setup: the verifier of $id is no longer running"
  after="$(objects "$repo")"
  (( after == before )) || fail "$name: fires while the verifier ran added $((after - before)) object files (want 0)"
  [[ "$(git -C "$work" ls-files -s)" == "$idx_before" ]] || fail "$name: the run worktree's index changed while the verifier ran"
  [[ -z "$(git -C "$work" status --porcelain=v1 --untracked-files=all -- . ':(exclude)state' | grep -v ' work.txt$' || true)" ]] \
    || fail "$name: the tick left a file in the run worktree: $(git -C "$work" status --porcelain=v1 --untracked-files=all | tr '\n' ' ')"
}

# Regression: a reassessed verifier keeps its existing guard. A change in the
# reassessed candidate's tree still stops it as reassessment-held-before-consume
# and nothing lands.
case_reassessed_guard_kept() {
  local id=01-reassessed work candidate decision out dev_before
  new_repo "$name"
  card "$id"
  queue "$id"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  edit_line "$(work_dir_of "$id")/work.txt" 1 "work of $id"
  finish_worker "$id"
  tick_until "the verifier of $id was not dispatched" "$(has_verifier "$id")"
  verdict "$id" FAIL
  tick_until "the FAIL of $id was not consumed" "$(status_is "$id" verifier_failed)"
  work="$(work_dir_of "$id")"
  edit_line "$work/work.txt" 2 'repair'
  git -C "$work" commit -qam "$id: repair by the orchestrator"
  candidate="$(git -C "$work" rev-parse HEAD)"
  sed -i.bak 's/^- \*\*Recovery attempt:\*\* 1$/- **Recovery attempt:** 2/' "$repo/stage-cards/$id.md"
  rm -f "$repo/stage-cards/$id.md.bak"
  mkdir -p "$repo/state/uat/$id"
  printf 'Fixture evidence for %s. The repair holds.\n' "$id" >"$repo/state/uat/$id/index.md"
  decision="$scratch/$name.decision.json"
  "$pc" recovery-plan "$repo" "$id" 2>/dev/null \
    | jq --arg e "state/uat/$id/index.md" --arg c "$candidate" \
        '.route="repair" | .diagnosis="Fixture diagnosis" | .evidence=$e | .candidate=$c' >"$decision" \
    || die "setup: recovery-plan failed"
  out="$scratch/$name.reassess.out"
  "$pc" reassess "$repo" "$id" "$decision" >"$out" 2>&1 \
    || die "setup: reassess refused the repair: $(grep -v '^[[:space:]]*$' "$out" | tail -n 1)"
  tick_until "the reassessed verifier was not dispatched" "$(has_verifier "$id")"
  printf '%s\n' "$sentinel" >>"$work/alpha-kept.txt"
  dev_before="$(git -C "$repo" rev-parse dev)"
  verdict "$id" PASS
  tick_until "the reassessed verdict was not consumed" "$(settled "$id")"
  [[ "$(st "$id" .status)" == stalled && "$(st "$id" .stall_marker)" == reassessment-held-before-consume ]] \
    || fail "$name: a reassessed verifier that changed the tree is '$(st "$id" .status)/$(st "$id" .stall_marker)', not stalled/reassessment-held-before-consume"
  [[ "$(git -C "$repo" rev-parse dev)" == "$dev_before" ]] || fail "$name: dev moved on a changed reassessed tree"
  grep -Fq "$sentinel" "$work/alpha-kept.txt" || fail "$name: the verifier's edit was reverted"
}

# Control for fingerprint(): it must see a one-byte change, a mode change
# and a new file, or the "worktree left alone" assertions prove nothing.
case_fingerprint_control() {
  local dir="$scratch/fp" a b c d
  mkdir -p "$dir/state"
  git -C "$dir" init -q -b dev
  printf 'one\n' >"$dir/f.txt"
  git -C "$dir" -c user.name=F -c user.email=f@local add f.txt
  git -C "$dir" -c user.name=F -c user.email=f@local -c commit.gpgsign=false commit -qm seed
  a="$(fingerprint "$dir")"
  printf 'onf\n' >"$dir/f.txt"
  b="$(fingerprint "$dir")"
  [[ "$a" != "$b" ]] || fail "$name: fingerprint missed a byte change"
  printf 'one\n' >"$dir/f.txt"
  [[ "$(fingerprint "$dir")" == "$a" ]] || fail "$name: fingerprint is not stable"
  chmod +x "$dir/f.txt"
  c="$(fingerprint "$dir")"
  [[ "$a" != "$c" ]] || fail "$name: fingerprint missed a mode change"
  chmod -x "$dir/f.txt"
  printf 'x\n' >"$dir/g.txt"
  d="$(fingerprint "$dir")"
  [[ "$a" != "$d" ]] || fail "$name: fingerprint missed a new file"
  rm "$dir/g.txt"
  git -C "$dir" update-index --assume-unchanged f.txt
  [[ "$(fingerprint "$dir")" != "$a" ]] || fail "$name: fingerprint missed an index flag change"
}

# The retry paragraph names every terminal marker, so a stage stopped this
# way is never retried blindly by a reader of the docs.
case_docs_retry_paragraph() {
  local paragraph
  paragraph="$(awk '/^\*\*Automatic retry\.\*\*/ { p = 1 } p && /^$/ { exit } p' "$root/docs/tick-loop.md")"
  [[ -n "$paragraph" ]] || fail "$name: docs/tick-loop.md has no paragraph that begins **Automatic retry.**"
  grep -Fq '`verifier_changed_tree`' <<<"$paragraph" \
    || fail "$name: the Automatic retry paragraph of docs/tick-loop.md does not name verifier_changed_tree in backticks"
}

all_cases=(changed-modified changed-deleted changed-untracked changed-mode changed-committed changed-head-only changed-unlistable changed-fail-verdict
  changed-redispatch compat-no-record controls-land controls-unchanged cost-no-objects reassessed-guard-kept fingerprint-control
  docs-retry-paragraph)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for case_name in "${selected[@]}"; do
  name="$case_name"
  set +e
  ( set -e; "case_${case_name//-/_}" ) >"$scratch/$case_name.out" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 331-verifier-leaves-the-tree-unchanged: a verifier that changes what a landing would commit stops the stage with its paths named, and nothing lands (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 331-verifier-leaves-the-tree-unchanged\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
