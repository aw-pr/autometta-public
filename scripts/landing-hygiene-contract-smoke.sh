#!/usr/bin/env bash
# Frozen contract for stage card 216. Landing hygiene, four ways:
#
#   - A reassessed candidate lands as one commit with the stage's landing
#     subject, author and Autometta-* role trailers, never as its wip(...)
#     preservation commit.
#   - Preserving a failed attempt force-adds an ignored file only when a
#     Deliverable names that file or an ignored directory holding it; an
#     ignored file beneath a directory the card merely names (a __pycache__
#     under scripts/) stays out.
#   - The tick writes no absolute home path into memory/facts.jsonl or into
#     a commit message it authors: the checkout and the run worktree become
#     repo-relative and any other home path starts with ~.
#   - The verifier dispatch does not depend on state/logs already existing.
#
# Every case builds its own throwaway subscriber inside a temporary HOME and
# drives the real scripts: queue insertion (add-stage.sh), the tick's own fire
# (_process_repo_locked), the real worker launcher (spawn-worker.sh through
# the tick's spawn_worker_for_stage, with a stub op-fetch on PATH in place of
# the agent) and the real recovery-plan and reassess verbs. Only the verifier
# process, the provider-window, spend and network gates and the state-branch
# snapshot are stood in for. The test plays the worker: it edits the run
# worktree, writes the envelope and stops the launched process.
#
# Usage: landing-hygiene-contract-smoke.sh [case]
#   case: one case name, or a prefix (reassessed, first, preserve, paths,
#         preflight) to run every case that starts with it.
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
fail() { printf 'FAIL: 216-landing-hygiene: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/216-landing-hygiene.md
only="${1:-}"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_ALLOW_PROTOCOL=file PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 LANDING_PIDS="$scratch/pids"
mkdir -p "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$HOME/repos" "$scratch/bin"
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$LANDING_PIDS"
exec sleep 7194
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
worker_id='GPT-6.2 Astra <gpt-6-2-astra@local>'
verifier_id='GPT-6.1 Sol <gpt-6-1-sol@local>'
orchestrator_id='Fixture Orchestrator <fixture-orchestrator@local>'

spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" id pid
  id="$(basename "$card_path" .md)"
  if [[ "$id" == 01-preflight ]]; then
    printf 'fixture preflight\n'
    grep -Fxq 'fixture preflight' "$repo_root/state/logs/$id-verifier-preflight.out" || return 1
  fi
  sleep 7194 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).verifier_pid = $pid
     | (.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' \
    --arg id "$id" --argjson pid "$pid"
}

# A subscriber inside the fixture HOME, so every absolute path the tick could
# copy starts with the home directory. The long directory name makes any
# text that names two or three such paths longer than the 200 characters a
# fact keeps, however short the temporary directory is. memory/ is present,
# so the fact ledger is on.
new_repo() {
  local file n
  name="$1"
  repo="$HOME/repos/a-directory-name-long-enough-to-push-a-path-past-any-limit/$name/repo"
  yaml="$repo/state/state.yaml"
  log_file="$scratch/$name.tick.log"
  mkdir -p "$repo/stage-cards" "$repo/memory" "$repo/scripts/lib"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' '__pycache__/' '*.pyc' 'build/' 'out/' >"$repo/.gitignore"
  printf 'Fixture memory.\n' >"$repo/memory/README.md"
  printf 'echo check\n' >"$repo/scripts/check.sh"
  printf 'echo lib\n' >"$repo/scripts/lib/helper.sh"
  for file in work other; do
    : >"$repo/$file.txt"
    for n in 1 2 3 4 5 6 7 8 9; do printf '%s %s\n' "$file" "$n" >>"$repo/$file.txt"; done
  done
}

seed() {
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":5,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
}

# card ID [deliverable lines...]
card() {
  local id="$1" line
  shift
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** %s\n- **Worker:** %s\n- **Verifier:** %s\n' "$orchestrator_id" "$worker_id" "$verifier_id"
    printf -- '- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n- **Path claims:** work.txt\n'
    printf '\n## Deliverables\n\n'
    if (( $# == 0 )); then printf '1. `work.txt`: the work.\n'; fi
    for line in "$@"; do printf '%s\n' "$line"; done
    printf '\n## Acceptance criteria\n\n1. Show the result.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
}

queue() {
  local id
  for id in "$@"; do
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >>"$scratch/$name.admit.log" 2>&1 \
      || die "setup: $id was refused at admission: $(tail -n 1 "$scratch/$name.admit.log")"
  done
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
  mv "$1.next" "$1"
}
work_dir_of() { worktree_path_for_stage "$repo" "$1"; }

# The test plays the worker the launcher started.
finish_worker() {
  local id="$1" pid
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  pid="$(st "$id" .worker_pid)"
  [[ -n "$pid" ]] || die "setup: $id has no worker_pid; the launcher did not start it"
  stop_pid "$pid"
}
# verdict ID PASS|FAIL [headline] [evidence]
verdict() {
  local pid
  pid="$(st "$1" .verifier_pid)"
  [[ -n "$pid" ]] || die "setup: $1 has no live verifier"
  if [[ "$2" == PASS ]]; then
    jq -n --arg id "$1" --arg h "${3:-fixture $1}" '{stage_id:$id,overall:"PASS",headline:$h,criteria:[{id:1,name:"fixture",verdict:"PASS",evidence:"ok"}]}' \
      >"$repo/state/verifiers/$1.json"
  else
    jq -n --arg id "$1" --arg e "${4:-the work is wrong}" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,name:"fixture",verdict:"FAIL",evidence:$e}]}' \
      >"$repo/state/verifiers/$1.json"
  fi
  stop_pid "$pid"
}
dispatch_and_work() {
  local id="$1"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  edit_line "$(work_dir_of "$id")/work.txt" 1 "work of $id"
  finish_worker "$id"
  tick_until "the verifier of $id was not dispatched" "$(has_verifier "$id")"
}
fail_once() {
  local id="$1"
  dispatch_and_work "$id"
  verdict "$id" FAIL "" "${2:-the work is wrong}"
  tick_until "the FAIL of $id was not consumed" "$(status_is "$id" verifier_failed)"
}
trailer() { git -C "$repo" log -1 --format="%(trailers:key=$2,valueonly)" "$1" | sed '/^$/d'; }

assert_landing_metadata() {
  local id="$1" landed="$2" base="$3" ledger coauthors
  [[ "$(st "$id" .integration.head)" == "$landed" ]] || die "integration.head differs from the landed commit"
  [[ "$(trailer "$landed" Autometta-Tokens)" =~ ^125[+]?\ \( && "$(trailer "$landed" Autometta-Cost-Est)" =~ ^1\.25[+]?\ USD ]] || die "landing lost its fixture spend trailers"
  coauthors="$(trailer "$landed" Co-Authored-By)"
  grep -Fxq "$orchestrator_id" <<<"$coauthors" && grep -Fxq "$verifier_id" <<<"$coauthors" || die "landing lost a co-author"
  ledger="$(git -C "$repo" show "$landed:memory/facts.jsonl")" || die "landing has no fact ledger"
  [[ "$(head -n 1 <<<"$ledger")" == "$(git -C "$repo" show "$base:memory/facts.jsonl")" ]] || die "landing changed an existing fact"
  jq -se --arg id "$id" --arg verifier "$verifier_id" \
    'any(.[]; .subject == $id and .predicate == "verified-by" and .object == $verifier)' <<<"$ledger" >/dev/null || die "landing lost the verifier fact"
}

# A failed stage is repaired and reassessed through the real verbs, then the
# tick dispatches its verifier and consumes a PASS.
case_reassessed_landing() {
  local id=01-reassessed base wip work candidate decision out landed subject range
  new_repo reassessed-landing
  card "$id"
  printf '%s\n' '{"subject":"fixture","predicate":"verified-by","object":"earlier verifier","source":"fixture","agent":"Fixture <fixture@local>","recorded_at":"2026-01-01T00:00:00Z"}' >"$repo/memory/facts.jsonl"
  seed
  base="$(git -C "$repo" rev-parse dev)"
  jq -nc --arg id "$id" '{stage_id:$id,role:"worker",total_tokens:125,cost_usd_est:1.25}' >>"$repo/state/cost-log.jsonl"
  queue "$id"
  fail_once "$id"
  wip="$(st "$id" .wip_commit)"
  [[ -n "$wip" && "$(git -C "$repo" rev-parse -q --verify "refs/heads/wip/$id-attempt-1")" == "$wip" ]] \
    || die "setup: the FAIL left no preserved commit on wip/$id-attempt-1"
  git -C "$repo" log -1 --format=%s "$wip" | grep -q '^wip(' || die "setup: the preserved commit has no wip(...) subject"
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
  [[ "$(st "$id" .reassessment.candidate)" == "$candidate" ]] || die "setup: the reassessment is not at the candidate"
  tick_until "the reassessed verifier was not dispatched" "$(has_verifier "$id")"
  verdict "$id" PASS "the repair holds"
  tick_until "the reassessed PASS was not consumed" "$(status_is "$id" completed)"
  [[ "$(st "$id" .integration.state)" == merged ]] || die "setup: the reassessed stage did not land ($(st "$id" .integration.state))"

  landed="$(git -C "$repo" rev-parse dev)"
  range="$(git -C "$repo" rev-list "$base..dev")"
  [[ "$(printf '%s\n' "$range" | sed '/^$/d' | wc -l | tr -d ' ')" == 1 ]] \
    || die "the reassessed landing added $(printf '%s\n' "$range" | sed '/^$/d' | wc -l | tr -d ' ') commits to dev, not one: $(git -C "$repo" log --format=%s "$base..dev" | tr '\n' '|')"
  ! git -C "$repo" log --format=%s "$base..dev" | grep -q '^wip(' || die "a wip(...) subject reached dev"
  subject="$(git -C "$repo" log -1 --format=%s "$landed")"
  [[ "$subject" == "$id: the repair holds" ]] || die "the reassessed landing subject is '$subject', not '$id: the repair holds'"
  [[ "$(git -C "$repo" log -1 --format='%an <%ae>' "$landed")" == "$worker_id" ]] || die "the reassessed landing is not authored by the stage's worker"
  [[ "$(trailer "$landed" Autometta-Worker)" == "$worker_id" ]] || die "the reassessed landing has no Autometta-Worker trailer"
  [[ "$(trailer "$landed" Autometta-Verifier)" == "$verifier_id" ]] || die "the reassessed landing has no Autometta-Verifier trailer"
  [[ "$(trailer "$landed" Autometta-Orchestrator)" == "$orchestrator_id" ]] || die "the reassessed landing has no Autometta-Orchestrator trailer"
  [[ -z "$(git -C "$repo" diff --name-only "$candidate" "$landed" -- . ':(exclude)memory/facts.jsonl')" ]] \
    || die "the landed tree differs from the verified candidate's outside memory/facts.jsonl: $(git -C "$repo" diff --name-only "$candidate" "$landed" | tr '\n' ' ')"
  assert_landing_metadata "$id" "$landed" "$base"
  [[ "$(st "$id" .commit)" == "$landed" ]] || die "the stage's commit does not name the landed commit"
  [[ "$(git -C "$repo" rev-parse -q --verify "refs/heads/wip/$id-attempt-1")" == "$wip" ]] || die "the wip pin moved"
}

# A failed attempt whose card names scripts/ in passing, an ignored output
# directory and an ignored file; the worker leaves bytecode beneath scripts/
# and an ignored file the card does not name. Prints the preserved tree.
preserved_tree() {
  local id=01-preserve work wip
  new_repo "$1"
  card "$id" '1. `scripts/tool.sh`: a new tool, which no script in `scripts/` calls today.' \
    '2. `build/`: an ignored output directory the card asks for.' \
    '3. `out/frame.png`: an ignored file the card names.'
  seed
  queue "$id"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  work="$(work_dir_of "$id")"
  printf 'echo tool\n' >"$work/scripts/tool.sh"
  mkdir -p "$work/scripts/__pycache__" "$work/scripts/lib/__pycache__" "$work/build/sub" "$work/out"
  printf 'bytecode\n' >"$work/scripts/__pycache__/tool.cpython-312.pyc"
  printf 'bytecode\n' >"$work/scripts/lib/__pycache__/helper.cpython-312.pyc"
  printf 'bytecode\n' >"$work/scripts/stray.pyc"
  printf 'report\n' >"$work/build/sub/report.txt"
  printf 'frame\n' >"$work/out/frame.png"
  printf 'not named\n' >"$work/out/other.png"
  finish_worker "$id"
  tick_until "the verifier of $id was not dispatched" "$(has_verifier "$id")"
  verdict "$id" FAIL
  tick_until "the FAIL of $id was not consumed" "$(status_is "$id" verifier_failed)"
  wip="$(st "$id" .wip_commit)"
  [[ -n "$wip" ]] || die "setup: the FAIL preserved nothing"
  git -C "$repo" ls-tree -r --name-only "$wip"
}

# What the card names is still preserved, ignored or not, as today.
case_preserve_named_kept() {
  local tree
  tree="$(preserved_tree preserve-named-kept)"
  grep -Fxq scripts/tool.sh <<<"$tree" || die "the preserved commit lost the new tool"
  grep -Fxq build/sub/report.txt <<<"$tree" || die "the preserved commit lost a file in the ignored directory the card asks for"
  grep -Fxq out/frame.png <<<"$tree" || die "the preserved commit lost the ignored file the card names"
  ! grep -Fxq out/other.png <<<"$tree" || die "the preserved commit carries an ignored file the card does not name"
}

# An ignored file beneath a directory the card merely names stays out.
case_preserve_pycache_skipped() {
  local tree
  tree="$(preserved_tree preserve-pycache-skipped)"
  grep -Fxq scripts/tool.sh <<<"$tree" || die "setup: the preserved commit lost the new tool"
  ! grep -Eq '(__pycache__|\.pyc$)' <<<"$tree" \
    || die "the preserved commit carries ignored files from beneath scripts/: $(grep -E '(__pycache__|\.pyc$)' <<<"$tree" | tr '\n' ' ')"
}

# A first-attempt PASS lands as today: one commit with the landing subject,
# the worker as author, the role trailers and a verified-by fact.
case_first_attempt_landing() {
  local id=01-first base landed
  new_repo first-attempt-landing
  card "$id"
  printf '%s\n' '{"subject":"fixture","predicate":"verified-by","object":"earlier verifier","source":"fixture","agent":"Fixture <fixture@local>","recorded_at":"2026-01-01T00:00:00Z"}' >"$repo/memory/facts.jsonl"
  seed
  base="$(git -C "$repo" rev-parse dev)"
  jq -nc --arg id "$id" '{stage_id:$id,role:"worker",total_tokens:125,cost_usd_est:1.25}' >>"$repo/state/cost-log.jsonl"
  queue "$id"
  dispatch_and_work "$id"
  verdict "$id" PASS "the work holds"
  tick_until "the PASS of $id was not consumed" "$(status_is "$id" completed)"
  [[ "$(st "$id" .integration.state)" == merged ]] || die "a first-attempt PASS did not land ($(st "$id" .integration.state))"
  landed="$(git -C "$repo" rev-parse dev)"
  [[ "$(git -C "$repo" rev-list --count "$base..dev")" == 1 ]] || die "a first-attempt PASS added more than one commit"
  [[ "$(git -C "$repo" log -1 --format=%s dev)" == "$id: the work holds" ]] || die "a first-attempt PASS lost its landing subject"
  [[ "$(git -C "$repo" log -1 --format='%an <%ae>' dev)" == "$worker_id" ]] || die "a first-attempt PASS is not authored by the worker"
  [[ "$(trailer "$landed" Autometta-Worker)" == "$worker_id" && "$(trailer "$landed" Autometta-Verifier)" == "$verifier_id" \
     && "$(trailer "$landed" Autometta-Orchestrator)" == "$orchestrator_id" ]] || die "a first-attempt PASS lost a role trailer"
  assert_landing_metadata "$id" "$landed" "$base"
  [[ "$(st "$id" .commit)" == "$landed" ]] || die "a first-attempt PASS does not record the landed commit"
}

# A FAIL whose evidence names the checkout, the run worktree and another
# home path, an older spooled fact that does the same, then another stage's
# PASS whose headline names the checkout.
case_paths_redacted() { check_paths wip; }
case_paths_ledger() { check_paths ledger; }
case_paths_subject() { check_paths subject; }
check_paths() {
  local first=01-failing second=02-landing work evidence wip_msg ledger subject legacy
  new_repo "paths-$1"
  card "$first"
  card "$second"
  seed
  queue "$first" "$second"
  work="$(work_dir_of "$first")"
  evidence="Checked $repo/scripts/check.sh against $work/work.txt; notes in $HOME/notes/run.log."
  fail_once "$first" "$evidence"
  wip_msg="$(git -C "$repo" log -1 --format=%B "refs/heads/wip/$first-attempt-1")"
  if [[ "$1" == wip ]]; then
    [[ "$wip_msg" != *"$HOME"* ]] || die "the wip commit message carries the absolute home path: $wip_msg"
    [[ "$wip_msg" == *"Checked scripts/check.sh against work.txt; notes in ~/notes/run.log."* ]] \
      || die "the wip commit message does not carry the evidence with repo-relative and ~ paths: $wip_msg"
    return
  fi
  legacy="$(jq -nc --arg o "older note at $HOME/repos/elsewhere/notes.md" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{subject:"01-failing",predicate:"failed-criterion",object:$o,source:"state/verifiers/01-failing.json",
      agent:"phat-controller <phat-controller@local>",recorded_at:$now,stage_id:"01-failing"}')"
  printf '%s\n' "$legacy" >>"$repo/state/facts-pending.jsonl"
  state_apply_json "$yaml" '.current_stage = null'
  dispatch_and_work "$second"
  verdict "$second" PASS "checked $repo/scripts/check.sh"
  tick_until "the PASS of $second was not consumed" "$(status_is "$second" completed)"
  [[ "$(st "$second" .integration.state)" == merged ]] || die "setup: $second did not land"
  if [[ "$1" == ledger ]]; then
    ledger="$(git -C "$repo" show dev:memory/facts.jsonl 2>/dev/null || true)"
    [[ -n "$ledger" ]] || die "setup: the landing wrote no memory/facts.jsonl"
    [[ "$ledger" != *"$HOME"* ]] || die "memory/facts.jsonl carries the absolute home path: $(grep -F "$HOME" <<<"$ledger" | head -n 1)"
    jq -se --arg id "$first" 'any(.[]; .subject == $id and .predicate == "failed-criterion" and .object == "acceptance-1: Checked scripts/check.sh against work.txt; notes in ~/notes/run.log.")' <<<"$ledger" >/dev/null \
      || die "the failed-criterion fact lost its evidence or was not made repo-relative"
    grep -Fq 'older note at ~/repos/elsewhere/notes.md' <<<"$ledger" || die "an older spooled fact reached the ledger without its home path redacted"
    return
  fi
  subject="$(git -C "$repo" log -1 --format=%s dev)"
  [[ "$subject" == "$second: checked scripts/check.sh" ]] || die "the landing subject is '$subject', not '$second: checked scripts/check.sh'"
  [[ "$(trailer dev Autometta-Worker)" == "$worker_id" ]] || die "the first-attempt landing lost its Autometta-Worker trailer"
  ! git -C "$repo" log --all --format=%B | grep -Fq "$HOME" || die "a commit message in the repository carries the absolute home path"
}

# state/logs is absent when the tick dispatches the verifier.
case_preflight_logs() {
  local id=01-preflight
  new_repo preflight-logs
  card "$id"
  seed
  queue "$id"
  tick_until "$id was not dispatched" "$(status_is "$id" in_progress)"
  edit_line "$(work_dir_of "$id")/work.txt" 1 "work of $id"
  finish_worker "$id"
  rm -rf "$repo/state/logs"
  tick
  tick
  [[ "$(jq -r '.halted' "$repo/state/budget.json")" == false ]] \
    || die "the tick halted when state/logs was absent at verifier dispatch: $(jq -r '.halt_reason // empty' "$repo/state/budget.json")"
  [[ "$(st "$id" .status)" == in_progress && -z "$(st "$id" .stall_marker)" ]] \
    || die "the stage left in_progress when state/logs was absent ($(st "$id" .status) $(st "$id" .stall_marker))"
  [[ -d "$repo/state/logs" ]] || die "verifier dispatch left state/logs absent"
  state_json "$yaml" | jq -e "$(has_verifier "$id")" >/dev/null || die "the verifier was not dispatched when state/logs was absent"
}

all_cases=(reassessed-landing first-attempt-landing preserve-named-kept preserve-pycache-skipped paths-redacted paths-ledger paths-subject preflight-logs)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for case_name in "${selected[@]}"; do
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
  printf 'PASS: 216-landing-hygiene: a reassessed candidate lands with its landing commit, preservation adds only named ignored files, no home path reaches facts or commit messages, and the verifier dispatch makes its own log directory (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 216-landing-hygiene\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
