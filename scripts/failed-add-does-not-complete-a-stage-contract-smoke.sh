#!/usr/bin/env bash
# Frozen contract for stage card 349. A `git add` that fails while the tick
# lands a PASS never yields a completed stage: the base stays where it was,
# the run worktree keeps the verified work, and an escalation names the
# failed add. Ordinary landings are unchanged, including in a subscriber that
# ignores the literal path `state`, where git exits 1 after staging everything.
#
# Every case builds its own throwaway subscriber inside a temporary HOME and
# drives the real scripts: queue insertion (add-stage.sh), the tick's own fire
# (_process_repo_locked, then escalations_scan, in process_repo's order), the
# real worker launcher with a stub op-fetch on PATH in place of the agent, and
# the real preserve verb. Only the verifier process, the provider-window,
# spend and network gates and the state-branch snapshot are stood in for.
# The add fails for real: a planted index.lock, or a required clean filter
# that exits non-zero.
#
# Usage: failed-add-does-not-complete-a-stage-contract-smoke.sh [case|controls]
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
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 349-failed-add-does-not-complete-a-stage: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/349-failed-add-does-not-complete-a-stage.md
only="${1:-}"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_ALLOW_PROTOCOL=file PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 FIXTURE_PIDS="$scratch/pids"
mkdir -p "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$HOME/repos" "$scratch/bin"
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$FIXTURE_PIDS"
exec sleep 7193
STUB
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
# A required clean filter. It works while the tick lists the verifier's tree
# (which uses a temporary object directory) and fails on any add into the
# subscriber's own object store once the flag file exists.
cat >"$scratch/bin/fixture-clean" <<'STUB'
#!/bin/sh
if [ -z "${GIT_OBJECT_DIRECTORY:-}" ] && [ -e "$FIXTURE_FILTER_FAILS" ]; then
  printf 'fixture filter: no space left\n' >&2
  exit 1
fi
exec cat
STUB
export FIXTURE_FILTER_FAILS="$scratch/filter-fails"
chmod +x "$scratch/bin/op-fetch" "$scratch/bin/git-push-check" "$scratch/bin/fixture-clean"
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
id=01-landing
worker_id='GPT-6.2 Sol <gpt-6-2-sol@local>'
verifier_id='Claude Opus 5.6 <claude-opus-5-6@local>'

spawn_verifier_for_stage() {
  local repo_root="$2" pid
  sleep 7193 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).verifier_pid = $pid
     | (.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' \
    --arg id "$id" --argjson pid "$pid"
}

# new_repo NAME STATE-IGNORE-LINE
new_repo() {
  name="$1"
  repo="$HOME/repos/$name"
  yaml="$repo/state/state.yaml"
  log_file="$scratch/$name.tick.log"
  mkdir -p "$repo/stage-cards" "$repo/memory"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  git -C "$repo" config filter.fixture.clean fixture-clean
  git -C "$repo" config filter.fixture.required true
  printf '%s\n' "$2" >"$repo/.gitignore"
  printf '*.bin filter=fixture\n' >"$repo/.gitattributes"
  printf 'Fixture memory.\n' >"$repo/memory/README.md"
  printf 'base\n' >"$repo/work.txt"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker_id" "$verifier_id"
    printf -- '- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n- **Path claims:** work.txt, new.bin\n'
    printf '\n## Deliverables\n\n1. `work.txt`: the work.\n'
    printf '\n## Acceptance criteria\n\n1. Show the result.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":5,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >"$scratch/$name.admit.log" 2>&1 \
    || die "setup: the card was refused at admission: $(tail -n 1 "$scratch/$name.admit.log")"
  base="$(git -C "$repo" rev-parse dev)"
}

st() { state_json "$yaml" | jq -r --arg id "$id" "[.stages[] | select(.id == \$id)][0]$1 // empty"; }
tick() {
  _process_repo_locked "$repo" "" >>"$log_file" 2>&1 || true
  escalations_scan "$repo" >>"$log_file" 2>&1 || true
}
tick_until() {
  local i
  for i in 1 2 3 4 5; do
    tick
    state_json "$yaml" | jq -e --arg id "$id" "[.stages[] | select(.id == \$id)][0] | $2" >/dev/null 2>&1 && return 0
  done
  die "setup: $1 (tick log: $(tail -n 2 "$log_file" | tr '\n' ' '))"
}
stop_pid() {
  local i
  [[ -n "$1" ]] || die "setup: no recorded process to stop"
  builtin kill "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    builtin kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  die "setup: process $1 did not exit"
}

# verified_work NAME STATE-IGNORE-LINE [WORK-FUNCTION]: queue, dispatch, do
# the worker's edits, dispatch the verifier and write its PASS. The next tick
# lands it.
verified_work() {
  new_repo "$1" "$2"
  tick_until "the worker was not dispatched" '.status == "in_progress"'
  work="$(worktree_path_for_stage "$repo" "$id")"
  "${3:-plain_work}"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  stop_pid "$(st .worker_pid)"
  tick_until "the verifier was not dispatched" '.verifier_pid != null'
  jq -n --arg id "$id" '{stage_id:$id,overall:"PASS",headline:"the work holds",criteria:[{id:1,name:"fixture",verdict:"PASS",evidence:"ok"}]}' \
    >"$repo/state/verifiers/$id.json"
  stop_pid "$(st .verifier_pid)"
}
plain_work() { printf 'verified work\n' >"$work/work.txt"; printf 'new file\n' >"$work/new.txt"; }
partly_staged_work() {
  printf 'verified work\n' >"$work/work.txt"
  git -C "$work" add -- work.txt
  printf 'verified binary\n' >"$work/new.bin"
}
committed_work() {
  plain_work
  git -C "$work" add -- work.txt new.txt
  git -C "$work" commit -qm 'worker committed its own work'
}
plant_lock() {
  lock="$(git -C "$work" rev-parse --path-format=absolute --git-path index.lock)"
  : >"$lock"
}

# The PASS was consumed without completing the stage or losing anything.
# Extra arguments are the verified files as NAME CONTENT pairs.
assert_held() {
  local status
  status="$(st .status)"
  [[ "$status" != completed ]] || die "the failed add completed the stage (dev moved: $([[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] && printf no || printf yes); run worktree: $([[ -d "$work" ]] && printf standing || printf removed))"
  [[ "$status" == verifier_failed ]] || die "the stage is '$status' after a failed add, not verifier_failed"
  [[ -z "$(st .completed_at)" && "$(st .integration.state)" != merged ]] || die "the stage carries landing facts after a failed add"
  [[ "$(state_json "$yaml" | jq -r '.current_stage')" == null ]] || die "a stage whose add failed is still current"
  [[ "$(jq -r .consecutive_failures "$repo/state/budget.json")" == 1 ]] || die "the failed add was counted $(jq -r .consecutive_failures "$repo/state/budget.json") times, not once"
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] || die "dev moved although the add failed: $(git -C "$repo" show --stat --format=%s dev | tr '\n' ' ')"
  [[ -d "$work" ]] || die "the run worktree was removed with the verified work in it"
  git -C "$repo" show-ref --verify --quiet "refs/heads/autometta/$id" || die "the run branch was removed"
  while (( $# )); do
    [[ -f "$work/$1" && "$(cat "$work/$1")" == "$2" ]] || die "the run worktree lost the verified $1"
    shift 2
  done
}
failure_lines() { grep -F "$id" "$log_file" | grep -F 'git add failed' | grep -Fc 'nothing landed' || true; }
pending() { find "$AUTOMETTA_ESCALATIONS/pending" -name "*-$name-$id-*.md" 2>/dev/null | sort; }

case_lock_holds_the_stage() {
  verified_work lock-holds 'state/**'
  plant_lock
  tick
  assert_held work.txt 'verified work' new.txt 'new file'
  # A later fire neither completes it nor clears it away.
  tick
  assert_held work.txt 'verified work' new.txt 'new file'
  [[ "$(failure_lines)" == 1 ]] || die "$(failure_lines) tick-log lines say the git add of $id failed and nothing landed, not one"
}

# The operator reads the cause in the escalation, once.
case_lock_is_escalated() {
  local file told=0 before cause='' line git_error
  verified_work lock-told 'state/**'
  plant_lock
  git_error="$(git -C "$work" add -- . 2>&1 >/dev/null || true)"
  [[ "$git_error" == *"$lock"* ]] || die "setup: git did not report the planted lock"
  tick
  [[ "$(st .status)" == verifier_failed ]] || die "a failed add left the stage '$(st .status)', so no stage escalation is due"
  while IFS= read -r file; do
    [[ -n "$file" ]] || continue
    if grep -Fq 'git add' "$file" && grep -Fq "$lock" "$file" && grep -Fq "$work" "$file"; then told=$((told + 1)); cause="$file"; fi
  done < <(pending)
  (( told == 1 )) || die "$told pending escalations name the failed git add, git's own error and the run worktree, not one"
  while IFS= read -r line; do
    [[ -z "$line" ]] || grep -Fq -- "$line" "$cause" || die "the escalation leaves out git's error text: $line"
  done <<<"$git_error"
  grep -Fq 'Run phat-controller.sh preserve before any requeue' "$cause" \
    || die "the escalation does not say 'Run phat-controller.sh preserve before any requeue'"
  before="$(pending)"
  tick
  [[ "$(pending)" == "$before" ]] || die "a later fire escalated the same failed add again"
}

# Part of the work was already staged, so the index is not empty when the add
# fails. Landing that part would lose the rest.
case_partial_index_is_not_landed() {
  verified_work partial 'state/**' partly_staged_work
  : >"$FIXTURE_FILTER_FAILS"
  tick
  rm -f "$FIXTURE_FILTER_FAILS"
  assert_held work.txt 'verified work' new.bin 'verified binary'
}

# Once the lock is gone the existing preserve verb pins every verified file.
case_held_work_can_be_preserved() {
  local wip
  verified_work held-preserved 'state/**'
  plant_lock
  tick
  [[ -d "$work" ]] || die "the run worktree was removed, so there is nothing to preserve"
  rm -f "$lock"
  "$pc" preserve "$repo" "$id" >>"$log_file" 2>&1 || die "preserve refused the held work: $(tail -n 1 "$log_file")"
  wip="$(st .wip_commit)"
  [[ -n "$wip" ]] || die "preserve recorded no commit"
  [[ "$(git -C "$repo" show "$wip:work.txt")" == 'verified work' && "$(git -C "$repo" show "$wip:new.txt")" == 'new file' ]] \
    || die "the preserved commit lost verified work"
}

assert_landed() {
  [[ "$(st .status)" == completed && "$(st .integration.state)" == merged ]] \
    || die "an ordinary PASS is '$(st .status)', integration '$(st .integration.state)' (tick log: $(tail -n 2 "$log_file" | tr '\n' ' '))"
  [[ "$(git -C "$repo" rev-list --count "$base..dev")" == 1 ]] || die "an ordinary PASS did not land as one commit"
  [[ "$(git -C "$repo" show dev:work.txt)" == 'verified work' && "$(git -C "$repo" show dev:new.txt)" == 'new file' ]] \
    || die "an ordinary PASS lost verified work"
  [[ -z "$(git -C "$repo" ls-tree -r --name-only dev -- state)" ]] || die "the state link reached dev"
  [[ ! -d "$work" ]] || die "an ordinary PASS left its run worktree standing"
  [[ -z "$(pending)" ]] || die "an ordinary PASS raised an escalation"
  [[ "$(failure_lines)" == 0 ]] || die "an ordinary PASS logged a failed add"
}
case_ordinary_pass_lands() {
  verified_work ordinary 'state/**'
  tick
  assert_landed
  [[ "$(git -C "$repo" log -1 --format='%s|%an <%ae>' dev)" == "$id: the work holds|$worker_id" ]] || die "an ordinary PASS lost its subject or author"
}
# `git add -- . ':(exclude)state'` exits 1 here although it staged everything.
case_literal_state_ignore_lands() {
  local rc=0
  verified_work literal-ignore '/state'
  GIT_INDEX_FILE="$scratch/probe-index" git -C "$work" add -- . ':(exclude)state' >/dev/null 2>&1 || rc=$?
  (( rc == 1 )) || die "setup: this git exits $rc, not 1, on an ignored exclude, so the case proves nothing"
  tick
  assert_landed
}
case_self_committed_pass_lands() {
  verified_work self-committed 'state/**' committed_work
  tick
  assert_landed
}

risks=(lock-holds-the-stage lock-is-escalated partial-index-is-not-landed held-work-can-be-preserved)
controls=(ordinary-pass-lands literal-state-ignore-lands self-committed-pass-lands)
selected=()
for case_id in "${risks[@]}" "${controls[@]}"; do
  if [[ -z "$only" || "$case_id" == "$only" ]]; then selected+=("$case_id"); fi
done
if [[ "$only" == controls ]]; then selected=("${controls[@]}"); fi
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for case_id in "${selected[@]}"; do
  set +e
  ( set -e; "case_${case_id//-/_}" ) >"$scratch/$case_id.out" 2>"$scratch/$case_id.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_id: $(grep -v '^[[:space:]]*$' "$scratch/$case_id.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_id"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 349-failed-add-does-not-complete-a-stage: %s case(s)\n' "${#selected[@]}"
