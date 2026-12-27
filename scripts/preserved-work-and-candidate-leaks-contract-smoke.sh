#!/usr/bin/env bash
# Frozen contract for stage card 363. A failed candidate is pinned on its
# wip/ ref even when the operator's git hook refuses the preservation commit,
# while a landing and a fixer round still obey it. Before a verifier starts, the tick
# runs the subscriber's leak guard over the candidate with the subscriber's
# own patterns, and a leak fails the attempt without quoting what leaked.
#
# Every case builds a throwaway subscriber inside a temporary HOME and drives
# the real scripts: add-stage.sh, the tick's own fire (_process_repo_locked,
# then escalations_scan) and requeue-stage.sh. The guard is this repo's own
# pre-commit hook and strict scanner, armed with synthetic patterns. The
# verifier process, the provider-window, network and route gates and the
# state-branch snapshot are stood in for; op-fetch is a stub on PATH.
#
# Usage: preserved-work-and-candidate-leaks-contract-smoke.sh [case|controls]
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
fail() { printf 'FAIL: 363-preserved-work-and-candidate-leaks: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/363-preserved-work-and-candidate-leaks.md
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
chmod +x "$scratch/bin/op-fetch" "$scratch/bin/git-push-check"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'

quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
id=01-guarded
worker_id='GPT-6.2 Sol <gpt-6-2-sol@local>'
verifier_id='Claude Opus 5.6 <claude-opus-5-6@local>'
# Synthetic, and assembled so that no guard reading this file can match it.
leak="zq-planted""-canary-7193"
pattern="zq-planted""-[a-z]+-[0-9]{4}"

spawn_verifier_for_stage() {
  local repo_root="$2" pid
  sleep 7193 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  printf 'started\n' >>"$scratch/$name.verifiers"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).verifier_pid = $pid
     | (.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' \
    --arg id "$id" --argjson pid "$pid"
}

# new_repo NAME [SETUP-FUNCTION]: the function runs before the seed commit.
new_repo() {
  name="$1"
  repo="$HOME/repos/$name"
  yaml="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  log_file="$scratch/$name.tick.log"
  marks="$scratch/$name.marks"
  : >"$marks"
  : >"$scratch/$name.verifiers"
  mkdir -p "$repo/stage-cards" "$repo/scripts" "$repo/memory"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf 'state/**\n*.local\n' >"$repo/.gitignore"
  printf 'base\n' >"$repo/work.txt"
  printf 'frozen\n' >"$repo/frozen.txt"
  : >"$repo/memory/facts.jsonl"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker_id" "$verifier_id"
    printf -- '- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n- **Path claims:** work.txt, new.txt, frozen.txt\n'
    printf '\n## Deliverables\n\n1. `work.txt`: the work.\n'
    printf '\n## Acceptance criteria\n\n1. Show the result.\n2. Show it again.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n- **Spend basis:** 1M tokens\n'
  } >"$repo/stage-cards/$id.md"
  [[ -z "${2:-}" ]] || "$2"
  git -C "$repo" add -A
  git -C "$repo" commit -q --no-verify -m seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":5,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$budget"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >"$scratch/$name.admit.log" 2>&1 \
    || die "setup: the card was refused at admission: $(tail -n 1 "$scratch/$name.admit.log")"
  base="$(git -C "$repo" rev-parse dev)"
}
hook() { cat >"$repo/.git/hooks/$1"; chmod +x "$repo/.git/hooks/$1"; }
st() { state_json "$yaml" | jq -r --arg id "$id" "[.stages[] | select(.id == \$id)][0]$1 // empty"; }
bd() { jq -r "$1" "$budget"; }
last_log() { tail -n 2 "$log_file" | tr '\n' ' '; }
tick() {
  ( set -e; _process_repo_locked "$repo" "" ) >>"$log_file" 2>&1 || true
  escalations_scan "$repo" >>"$log_file" 2>&1 || true
}
stop_pid() {
  local i
  [[ -n "$1" ]] || die "setup: no recorded process to stop (tick log: $(last_log))"
  builtin kill "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    builtin kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  die "setup: process $1 did not exit"
}
# worked [EDIT-FUNCTION]: dispatch the worker and finish it. The next tick
# reaches verifier dispatch.
worked() {
  tick
  [[ "$(st .status)" == in_progress && -n "$(st .worker_pid)" ]] || die "setup: the worker was not dispatched (tick log: $(last_log))"
  work="$(worktree_path_for_stage "$repo" "$id")"
  printf 'finished work\n' >"$work/work.txt"
  printf 'new file\n' >"$work/new.txt"
  [[ -z "${1:-}" ]] || "$1"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture worker"}' >"$repo/state/envelopes/$id.json"
  stop_pid "$(st .worker_pid)"
}
verifiers() { wc -l <"$scratch/$name.verifiers" | tr -d ' '; }
verifying() {
  tick
  [[ "$(verifiers)" == 1 && -n "$(st .verifier_pid)" && "$(st .status)" == in_progress ]] \
    || die "$1 (verifiers started: $(verifiers), status '$(st .status)', tick log: $(last_log))"
}
verdict() {
  jq -n --arg id "$id" --arg v "$1" '{stage_id:$id,overall:$v,headline:"fixture verdict",criteria:[{id:1,name:"fixture",verdict:$v,evidence:"seen"}]}' \
    >"$repo/state/verifiers/$id.json"
  stop_pid "$(st .verifier_pid)"
}
# The candidate's files outside state/ as the worker left them, and no
# worktree but the operator's and the run's.
undisturbed() {
  [[ "$(cat "$work/work.txt")" == 'finished work' && "$(git -C "$work" status --porcelain -- . ':(exclude)state')" == "$before" ]] \
    || die "$1: the candidate changed: $(git -C "$work" status --porcelain -- . ':(exclude)state' | tr '\n' ',')"
  [[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" == 2 ]] || die "$1: a scratch worktree is left: $(git -C "$repo" worktree list | tr '\n' ',')"
}
candidate_state() { before="$(git -C "$work" status --porcelain -- . ':(exclude)state')"; }

# What leaked, and the pattern that found it, stay in one local log.
confined() {
  local hits
  hits="$(grep -rlF -e "$leak" -e "$pattern" "$repo/state" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$log_file" 2>/dev/null | grep -v "/state/logs/$id-leak-guard\.log$" || true)"
  [[ -z "$hits" ]] || die "$1: the leaked text or its pattern is quoted in $(tr '\n' ' ' <<<"$hits")"
  ! git -C "$repo" log --format=%B --all | grep -qF -e "$leak" -e "$pattern" || die "$1: a commit message quotes the leak"
}
# A finding a refusing hook printed is kept, and kept only there.
finding_logged() {
  grep -qF "stdout $leak" "$repo/state/logs/$id-leak-guard.log" 2>/dev/null && grep -qF "stderr $leak" "$repo/state/logs/$id-leak-guard.log" \
    || die "$1: the refusing hook's output is not in state/logs/$id-leak-guard.log"
  confined "$1"
}

# ---- preservation -------------------------------------------------------
edits_frozen() { printf 'broken\n' >"$work/frozen.txt"; }
refusing_hook() {
  printf '#!/bin/sh\necho pre-commit >>"%s"\nif git diff --cached --name-only | grep -qx frozen.txt; then echo "stdout %s"; echo "stderr %s" >&2; exit 1; fi\n' "$marks" "$leak" "$leak" | hook pre-commit
}
case_refused_preserve_is_pinned() {
  local pin ref
  new_repo refused
  refusing_hook
  worked edits_frozen
  verifying "setup: the verifier was not dispatched"
  verdict FAIL
  tick
  [[ "$(st .status)" == verifier_failed ]] || die "setup: the FAIL was not consumed (status '$(st .status)')"
  grep -qx pre-commit "$marks" || die "the operator's pre-commit hook was not consulted"
  pin="$(st .wip_commit)"
  ref="$(git -C "$repo" rev-parse -q --verify "refs/heads/wip/$id-attempt-1" || true)"
  [[ -n "$ref" && "$pin" == "$ref" && "$(st .wip_branch)" == "wip/$id-attempt-1" ]] \
    || die "the hook refused the preservation commit and the work is unpinned (wip ref '${ref:-none}', wip_commit '${pin:-none}')"
  [[ "$(git -C "$repo" show "$pin:frozen.txt")" == broken && "$(git -C "$repo" show "$pin:work.txt")" == 'finished work' && "$(git -C "$repo" show "$pin:new.txt")" == 'new file' ]] \
    || die "the pin does not hold the whole candidate"
  [[ -z "$(git -C "$repo" ls-tree -r --name-only "$pin" -- state)" ]] || die "the state link reached the pin"
  [[ "$(git -C "$repo" show -s --format='%P|%an <%ae>' "$pin")" == "$base|$worker_id" ]] || die "the pin's parent or author is wrong: $(git -C "$repo" show -s --format='%P|%an <%ae>' "$pin")"
  [[ "$(git -C "$repo" show -s --format=%s "$pin")" == "wip($id): attempt 1, verifier FAIL: "* ]] || die "the pin's subject is '$(git -C "$repo" show -s --format=%s "$pin")'"
  [[ "$(git -C "$repo" rev-parse "refs/heads/autometta/$id")" == "$pin" && -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" ]] \
    || die "the run branch and worktree do not stand on the pin, as they do after an accepted preserve"
  grep -F "$id" "$log_file" | grep -qi 'hook' || die "no tick-log line says a hook refused the preservation of $id"
  finding_logged "a refused preserve"
  "$root/scripts/requeue-stage.sh" "$repo" "$id" >>"$log_file" 2>&1 || die "requeue failed: $(last_log)"
  [[ ! -e "$work" && "$(git -C "$repo" rev-parse -q --verify "refs/heads/wip/$id-attempt-1")" == "$pin" ]] || die "the pin did not outlive a requeue"
}
# A fixer round is a commit on the run branch. The pin goes on top of it.
commits_a_round() {
  git -C "$work" add -- work.txt new.txt
  git -C "$work" commit -qm 'fixer round 1'
  round="$(git -C "$work" rev-parse HEAD)"
  edits_frozen
}
case_refused_preserve_keeps_a_committed_round() {
  local pin round
  new_repo round
  refusing_hook
  worked commits_a_round
  verifying "setup: the verifier was not dispatched"
  verdict FAIL
  tick
  pin="$(st .wip_commit)"
  [[ -n "$pin" && "$pin" == "$(git -C "$repo" rev-parse -q --verify "refs/heads/wip/$id-attempt-1")" ]] || die "work on top of a committed round is unpinned after a refusal"
  [[ "$(git -C "$repo" show -s --format=%P "$pin")" == "$round" ]] || die "the pin's parent is not the committed round: $(git -C "$repo" show -s --format=%P "$pin")"
  [[ "$(git -C "$repo" show "$pin:frozen.txt")" == broken && "$(git -C "$repo" show "$pin:work.txt")" == 'finished work' ]] || die "the pin does not hold the whole candidate"
}
case_accepted_preserve_keeps_the_hooks() {
  new_repo accepted
  refusing_hook
  printf '#!/bin/sh\nprintf "\\nHook-Receipt: seen\\n" >>"$1"\n' | hook commit-msg
  worked
  verifying "setup: the verifier was not dispatched"
  verdict FAIL
  tick
  [[ -n "$(st .wip_commit)" ]] || die "an accepted preserve pinned nothing"
  git -C "$repo" show -s --format=%B "$(st .wip_commit)" | grep -qx 'Hook-Receipt: seen' || die "an accepted preserve no longer runs the operator's commit-msg hook"
}
case_refused_landing_does_not_land() {
  new_repo landing
  refusing_hook
  worked edits_frozen
  verifying "setup: the verifier was not dispatched"
  verdict PASS
  tick
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" && "$(st .status)" == verifier_failed ]] || die "a PASS landed past the hook that refused it (status '$(st .status)')"
  [[ "$(cat "$work/frozen.txt")" == broken ]] || die "the refused landing lost the candidate"
  finding_logged "a refused landing"
}
# The call fix-collect makes. A repaired candidate is on its way to landing, so
# the hook's refusal stands and the edit stays uncommitted in the worktree.
case_refused_fixer_commit_stays_refused() {
  local rc=0 tip
  new_repo fixer
  refusing_hook
  worked edits_frozen
  tip="$(git -C "$work" rev-parse HEAD)"
  ( commit_stage_work "$repo" "$id" "$work" "$repo/stage-cards/$id.md" "$worker_id" "$id: fixer round 1" fixer ) >>"$log_file" 2>&1 || rc=$?
  grep -qx pre-commit "$marks" || die "the operator's hook was not consulted for a fixer round"
  # 3 means there was nothing to commit.
  [[ "$rc" != 0 && "$rc" != 3 && "$(git -C "$work" rev-parse HEAD)" == "$tip" ]] || die "a fixer round was committed past the hook that refused it (exit $rc)"
  [[ "$(cat "$work/frozen.txt")" == broken ]] || die "the refused fixer round lost the edit"
  finding_logged "a refused fixer round"
}

# ---- leak guard ---------------------------------------------------------
arm() {
  cp "$root/scripts/git-hooks/pre-commit" "$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  printf '%s\n' "$pattern" >"$repo/.publish-guard${1:-}.local"
}
tracks_scanner() { cp "$root/scripts/publish-guard-strict-scan.sh" "$repo/scripts/"; chmod +x "$repo/scripts/publish-guard-strict-scan.sh"; }
leaks() { printf 'a line with %s in it\n' "$leak" >>"$work/new.txt"; }
# refused_attempt LABEL [FILE]: the refusal is an ordinary implementation FAIL
# that no verifier wrote. FILE holds the leak.
refused_attempt() {
  local v="$repo/state/verifiers/$id.json" file="${2:-new.txt}" pin
  [[ "$(verifiers)" == 0 && "$(st .verifier_attempts)" =~ ^0?$ ]] || die "$1: a verifier started on a candidate the leak guard refuses"
  [[ "$(bd .halted)" == false && "$(st .status)" == verifier_failed ]] || die "$1: the stage is '$(st .status)', halted $(bd .halted) (tick log: $(last_log))"
  jq -e --arg id "$id" --arg log "state/logs/$id-leak-guard.log" '.stage_id == $id and .overall == "FAIL" and (.criteria | length) == 1
    and (.criteria[0] | .id == 3 and .verdict == "FAIL" and .failure_class == "implementation" and (.evidence | contains($log)))' "$v" >/dev/null 2>&1 \
    || die "$1: the verdict is not one implementation FAIL numbered 3 that names state/logs/$id-leak-guard.log: $(jq -c '.criteria' "$v" 2>/dev/null)"
  [[ "$(st .fix_loop.state)" == open ]] || die "$1: the implementation FAIL did not open the ordinary fix loop"
  pin="$(st .wip_commit)"
  [[ -n "$pin" ]] && git -C "$repo" show "$pin:$file" | grep -qF "$leak" || die "$1: the refused candidate is not pinned"
  grep -qF "$file" "$repo/state/logs/$id-leak-guard.log" || die "$1: the guard's own output does not name the file"
  confined "$1"
}
case_leak_fails_the_attempt() {
  new_repo leak
  arm
  worked leaks
  tick
  refused_attempt "personal pattern"
}
# A worker cannot answer for the guard, and its script never runs here. The
# only leak is inside that script, so leaving it out of the scan shows.
rewrites_scanner() {
  # Only a run before the verdict exists is the guard's. The preservation
  # commit that follows runs the hook in the run worktree, as it does today.
  printf '#!/bin/sh\n[ -e "%s" ] || echo worker-scanner >>"%s"\nexit 0\n' "$repo/state/verifiers/$id.json" "$marks" >"$work/scripts/publish-guard-strict-scan.sh"
  printf '#!/bin/sh\n[ -e "%s" ] || echo worker-chain >>"%s"\nexit 0\n' "$repo/state/verifiers/$id.json" "$marks" >"$work/scripts/check-secrets.sh"
  printf '# %s\n' "$leak" >>"$work/scripts/publish-guard-strict-scan.sh"
  chmod +x "$work/scripts/publish-guard-strict-scan.sh" "$work/scripts/check-secrets.sh"
  printf 'nothing-to-see\n' >"$work/.publish-guard-strict.local"
}
case_strict_scan_uses_the_base_scripts() {
  new_repo strict tracks_scanner
  arm -strict
  worked rewrites_scanner
  tick
  [[ "$(verifiers)" == 0 ]] || die "the strict scanner did not see the candidate, or the worker's own scanner answered for it"
  [[ ! -s "$marks" ]] || die "the guard ran the worker's script: $(sort -u "$marks" | tr '\n' ' ')"
  refused_attempt "strict pattern" scripts/publish-guard-strict-scan.sh
}
case_reassessed_leak_stops_the_loop() {
  local offset=0
  new_repo reassessed
  arm
  worked
  # The integrity of a reassessment is another card's contract.
  guard_reassessment() { return 0; }
  verifying "setup: the verifier was not dispatched"
  stop_pid "$(st .verifier_pid)"
  # A repaired candidate is already committed on the run branch, so a guard
  # that compares it with its own tip finds nothing to judge.
  leaks
  git -C "$work" add -- work.txt new.txt
  git -C "$work" commit -q --no-verify -m 'fixer round'
  [[ ! -f "$repo/state/cost-log.jsonl" ]] || offset="$(wc -c <"$repo/state/cost-log.jsonl" | tr -d ' ')"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_pid = null | .verifier_artefact = null | .verifier_started_at = null
    | .verifier_attempts = 1 | .fixer_round = 1 | .reassessment = {candidate:$c, verifier_floor:1}
    | .fix_loop = {state:"open", opened_at:"2026-01-01T00:00:00Z", rounds_limit:3, allowance_tokens:9000000, spend_tokens:0, reason:null, cost_offset:$offset, failure_streaks:{}})' \
    --arg id "$id" --arg c "$base" --argjson offset "$offset"
  tick
  [[ "$(verifiers)" == 1 ]] || die "a second verifier started on a repaired candidate the leak guard refuses"
  [[ "$(st .fix_loop.state)" == closed && "$(st .fix_loop.reason)" == fix-refused && "$(st .status)" == verifier_failed ]] \
    || die "the loop is '$(st .fix_loop.state)' for '$(st .fix_loop.reason)', stage '$(st .status)', not closed as fix-refused"
  [[ "$(bd .halted)" == false && "$(st .verifier_attempts)" == 1 ]] || die "the refusal halted the repo or spent a verifier attempt"
}
case_clean_candidate_is_verified() {
  new_repo clean tracks_scanner
  arm
  arm -strict
  worked
  candidate_state
  verifying "a clean candidate was not sent to its verifier"
  [[ "$(st .verifier_attempts)" == 1 ]] || die "a clean candidate's verifier is attempt $(st .verifier_attempts), not 1"
  undisturbed "a clean candidate"
  # The candidate is judged against its own base, not the operator's
  # checkout, whose branch has moved on, is protected and holds a match.
  new_repo moved
  arm
  worked
  candidate_state
  printf 'operator text %s\n' "$leak" >"$repo/work.txt"
  git -C "$repo" commit -q --no-verify -am 'operator work'
  git -C "$repo" config releasetrain.protectedbranch dev
  verifying "a clean candidate was refused for the operator's own checkout"
  undisturbed "a moved base"
}
baseline_hit() { tracks_scanner; printf 'an old encoded fixture: %s\n' "$leak" >"$repo/old.txt"; }
case_baseline_finding_is_not_the_candidates() {
  new_repo baseline baseline_hit
  arm -strict
  worked
  candidate_state
  verifying "a finding that is already in the base failed the candidate"
  undisturbed "a baseline finding"
  grep -F "$id" "$log_file" | grep -i 'guard' | grep -qi 'base' || die "no tick-log line says the guard refuses the base of $id too"
}
# The hook judges a personal pattern in staged paths only, so the base is
# staged as its own version of the paths the candidate changes.
old_finding() { printf 'an old encoded fixture: %s\n' "$leak" >"$repo/old.txt"; }
extends_old() { printf 'one more line\n' >>"$work/old.txt"; }
case_personal_baseline_is_judged_on_changed_paths() {
  new_repo personal-touched old_finding
  arm
  worked extends_old
  candidate_state
  verifying "a finding the base already has in a file the candidate edits failed the candidate"
  undisturbed "a personal baseline finding"
  grep -F "$id" "$log_file" | grep -i 'guard' | grep -qi 'base' || die "no tick-log line says the guard refuses the base of $id too"
  confined "a personal baseline finding"
  # An old finding in a file the candidate leaves alone excuses nothing.
  new_repo personal-untouched old_finding
  arm
  worked leaks
  tick
  refused_attempt "an untouched baseline finding"
}
# A guard that cannot judge holds the stage. It neither passes nor fails it.
case_guard_that_cannot_run_holds_the_stage() {
  local row real n=0
  real="$(command -v git)"
  mkdir -p "$scratch/shim"
  cat >"$scratch/shim/git" <<STUB
#!/bin/bash
for arg in "\$@"; do
  case "\$last:\$arg" in worktree:add|*:clone|*:checkout|*:checkout-index|*:archive) echo "fixture: no checkout" >&2; exit 1 ;; esac
  last="\$arg"
done
exec "$real" "\$@"
STUB
  chmod +x "$scratch/shim/git"
  for row in bad-pattern unreadable-patterns unknown-base no-checkout; do
    new_repo "$row"
    arm
    worked leaks
    candidate_state
    case "$row" in
      bad-pattern) printf '%s[\n' "$pattern" >>"$repo/.publish-guard.local" ;;
      unreadable-patterns) chmod 000 "$repo/.publish-guard.local" ;;
      unknown-base) state_apply_json "$yaml" '(.stages[] | select(.id == $id)).dispatch_base_tip = "dddddddddddddddddddddddddddddddddddddddd"' --arg id "$id" ;;
    esac
    if [[ "$row" == no-checkout ]]; then ( PATH="$scratch/shim:$PATH"; tick ); else tick; fi
    [[ "$(verifiers)" == 0 && "$(st .verifier_attempts)" =~ ^0?$ ]] || die "$row: a verifier started although the guard could not judge the candidate"
    [[ "$(st .status)" == stalled && "$(st .stall_marker)" == dispatch_configuration_fault:verifier ]] || die "$row: the stage is '$(st .status)' with marker '$(st .stall_marker)' (tick log: $(last_log))"
    [[ "$(bd .halted)" == true && "$(bd '.halt_reasons | join(",")')" == dispatch-configuration-fault && "$(bd .halt_reason)" == *'leak guard'* ]] || die "$row: the halt does not name the leak guard: '$(bd .halt_reason)'"
    [[ ! -e "$repo/state/verifiers/$id.json" ]] || die "$row: a guard that could not judge wrote a verdict"
    undisturbed "$row"
    confined "$row"
    n=$((n + 1))
  done
  (( n == 4 )) || die "$n fault rows ran, not 4"
}
case_unconfigured_repo_runs_no_guard() {
  new_repo plain
  printf '#!/bin/sh\necho pre-commit >>"%s"\nexit 1\n' "$marks" | hook pre-commit
  worked leaks
  verifying "a repo with no guard patterns was held by its commit hook"
  [[ ! -s "$marks" ]] || die "the tick ran the commit hook of a repo with no guard patterns before verification"
}

risks=(refused-preserve-is-pinned refused-preserve-keeps-a-committed-round
  refused-landing-does-not-land refused-fixer-commit-stays-refused leak-fails-the-attempt strict-scan-uses-the-base-scripts reassessed-leak-stops-the-loop
  baseline-finding-is-not-the-candidates personal-baseline-is-judged-on-changed-paths guard-that-cannot-run-holds-the-stage)
controls=(accepted-preserve-keeps-the-hooks clean-candidate-is-verified unconfigured-repo-runs-no-guard)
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

printf 'PASS: 363-preserved-work-and-candidate-leaks: %s case(s)\n' "${#selected[@]}"
