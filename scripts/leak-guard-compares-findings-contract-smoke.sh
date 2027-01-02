#!/usr/bin/env bash
# Frozen contract for stage card 501. When the subscriber's leak guard refuses
# the candidate and the dispatch base alike, the tick judges the lines the
# candidate adds: a new finding fails the attempt, an old one lets the
# candidate through with a notice, and a refusal no pattern explains holds it.
#
# Every row builds a throwaway subscriber inside a temporary HOME and drives
# add-stage.sh and the tick's own fire. The guard is this repo's pre-commit
# hook and strict scanner with synthetic patterns. The verifier process, the
# provider-window, network and route gates and the state-branch snapshot are
# stood in for; op-fetch is a stub on PATH.
#
# Usage: leak-guard-compares-findings-contract-smoke.sh [case|controls]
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
fail() { printf 'FAIL: 501-leak-guard-compares-findings: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/501-leak-guard-compares-findings.md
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
old_strict="zq-planted""-canary-7193" new_strict="zq-planted""-heron-4410"
old_personal="qv-private""-otter" new_personal="qv-private""-lynx"
strict_pattern="zq-planted""-[a-z]+-[0-9]{4}" personal_pattern="qv-private""-[a-z]+"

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

# ---- fixtures -----------------------------------------------------------
# guarded NAME SETUP EDIT: a repo whose base SETUP seeds, both pattern files
# armed, and a worker whose candidate EDIT makes.
guarded() {
  new_repo "$1" "$2"
  cp "$root/scripts/git-hooks/pre-commit" "$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  printf '%s\n' "$strict_pattern" >"$repo/.publish-guard-strict.local"
  printf '%s\n' "$personal_pattern" >"$repo/.publish-guard.local"
  git -C "$repo" config --add publishguard.exemptpath 'private/*'
  worked "$3"
  before="$(git -C "$work" status --porcelain -- . ':(exclude)state')"
}
scanner() { cp "$root/scripts/publish-guard-strict-scan.sh" "$repo/scripts/"; chmod +x "$repo/scripts/publish-guard-strict-scan.sh"; }
old_lines() { printf 'first line\nan old fixture: %s\nlast line\n' "$1" >"$repo/old.txt"; }
base_strict() { scanner; old_lines "$old_strict"; }
base_personal() { old_lines "$old_personal"; }
base_bare() { scanner; printf '%s\n' "$old_strict" >"$repo/old.txt"; }
filler() { python3 -c 'print("QUJDREVG" * 25000, end="")'; }
base_long() { scanner; { printf '{"data":"'; filler; printf ' %s ' "$old_strict"; filler; printf '"}\n'; } >"$repo/old.txt"; }
base_exempt() { base_strict; printf 'a private note\nabout %s\nand more\n' "$old_strict" >"$repo/HANDOFF.md"; }
base_binary() { base_strict; printf 'x\0y\ninside %s here\n' "$old_strict" >"$repo/blob.dat"; }
base_open_end() { scanner; printf 'first line\nan old fixture: %s' "$old_strict" >"$repo/old.txt"; }
base_chained() { base_strict; printf '#!/bin/sh\necho "chained check refuses" >&2\nexit 1\n' >"$repo/scripts/check-secrets.sh"; chmod +x "$repo/scripts/check-secrets.sh"; }

events() { cat "$AUTOMETTA_HOME"/lifecycle-events/*.json 2>/dev/null | jq -s --arg repo "$repo" --arg id "$id" '[.[] | select(.kind == "leak_guard_masked" and .repo == $repo and .stage == $id)]'; }
# Neither text nor pattern leaves the guard's own log.
confined() {
  local hits
  hits="$(grep -rlF -e "$old_strict" -e "$new_strict" -e "$old_personal" -e "$new_personal" -e "$strict_pattern" -e "$personal_pattern" \
    "$repo/state" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$log_file" 2>/dev/null | grep -v "/state/logs/$id-leak-guard\.log$" || true)"
  [[ -z "$hits" ]] || die "$name: a phrase or a pattern is quoted in $(tr '\n' ' ' <<<"$hits")"
  ! git -C "$repo" log --all --format=%B | grep -qF -e "$old_strict" -e "$new_strict" -e "$old_personal" -e "$new_personal" -e "$strict_pattern" -e "$personal_pattern" ||
    die "$name: a commit message quotes a phrase or a pattern"
}
settled() {
  confined
  [[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" == 2 ]] || die "$name: a scratch worktree is left"
}
# refused FILE: no verifier, one implementation FAIL, the fix loop open.
refused() {
  local v="$repo/state/verifiers/$id.json"
  tick
  [[ "$(verifiers)" == 0 ]] || die "$name: a verifier started on a candidate that adds a finding"
  [[ "$(bd .halted)" == false && "$(st .status)" == verifier_failed && "$(st .fix_loop.state)" == open ]] \
    || die "$name: the stage is '$(st .status)', halted $(bd .halted) (tick log: $(last_log))"
  jq -e --arg log "state/logs/$id-leak-guard.log" '.overall == "FAIL" and (.criteria | length) == 1 and (.criteria[0]
    | .failure_class == "implementation" and (.evidence | contains($log)))' "$v" >/dev/null || die "$name: the verdict is not one implementation FAIL that names the guard's log"
  jq -e '.criteria[0].evidence | contains("passed the dispatch base") | not' "$v" >/dev/null || die "$name: the verdict says the base passed, and it did not"
  grep -qF "$1" "$repo/state/logs/$id-leak-guard.log" || die "$name: the guard's log does not name $1"
  [[ "$(events | jq length)" == 0 ]] || die "$name: a refused candidate was announced as masked"
  settled
}
# Every notice carries the same words, whatever the finding.
worded() {
  events | jq -e 'all(.[]; .summary == "Leak guard masked: the dispatch base already holds findings; this candidate adds none")' >/dev/null ||
    die "$name: the summary is not the fixed one: $(events | jq -c 'map(.summary)')"
}
# masked: the verifier starts, and the log and one notice say why.
masked() {
  tick
  [[ "$(verifiers)" == 1 && "$(st .status)" == in_progress && "$(st .verifier_attempts)" == 1 ]] \
    || die "$name: a candidate that adds no finding did not reach its verifier (status '$(st .status)', halted $(bd .halted), tick log: $(last_log))"
  grep -F "$id" "$log_file" | grep -i guard | grep -qi base || die "$name: no tick-log line says the guard refuses the base too"
  [[ "$(events | jq length)" == 1 ]] || die "$name: $(events | jq length) leak_guard_masked notices, not 1"
  events | jq -e --arg log "/state/logs/$id-leak-guard.log" '.[0] | (.evidence | endswith($log)) and .wake_action == false' >/dev/null \
    || die "$name: the notice does not say what was masked and where to look: $(events | jq -c .)"
  worded
  [[ "$(git -C "$work" status --porcelain -- . ':(exclude)state')" == "$before" ]] || die "$name: the candidate changed"
  settled
}
# held [TEXT]: no verifier, and the halt names the guard, or TEXT exactly.
held() {
  [[ "$(bd .halted)" == true ]] || tick
  [[ "$(verifiers)" == 0 && "$(st .verifier_attempts)" =~ ^0?$ ]] || die "$name: a verifier started although the refusal was not explained"
  [[ "$(st .status)" == stalled && "$(st .stall_marker)" == dispatch_configuration_fault:verifier && "$(bd .halted)" == true && "$(bd .halt_reason)" == *"${1:-leak guard}"* ]] \
    || die "$name: not held as a guard fault: '$(st .status)', '$(bd .halt_reason)'"
  [[ ! -e "$repo/state/verifiers/$id.json" ]] || die "$name: a verdict was written"
  [[ "$(events | jq length)" == 0 ]] || die "$name: a held candidate was announced as masked"
  settled
}

# ---- a finding only the candidate has ------------------------------------
adds_new_strict() { printf 'more: %s\n' "$new_strict" >>"$work/old.txt"; }
adds_new_personal() { printf 'more: %s\n' "$new_personal" >>"$work/old.txt"; }
case_new_phrase_in_a_file_the_base_trips() {
  guarded new-strict base_strict adds_new_strict; refused old.txt
  guarded new-personal base_personal adds_new_personal; refused old.txt
}
adds_same_again() { printf '%s\n' "$old_strict" >>"$work/old.txt"; }
# The personal scan reads staged paths only, and here the one line added is
# the whole of the base's file.
base_bare_personal() { printf '%s\n' "$old_personal" >"$repo/old.txt"; }
adds_same_personal_again() { printf '%s\n' "$old_personal" >>"$work/old.txt"; }
case_same_phrase_a_second_time() {
  guarded again base_bare adds_same_again; refused old.txt
  guarded again-personal base_bare_personal adds_same_personal_again; refused old.txt
}
grows_the_line() { sed "s/\"}\$/ $new_strict \"}/" "$repo/old.txt" >"$work/old.txt"; }
case_new_phrase_on_a_long_line() {
  guarded long base_long grows_the_line
  [[ "$(wc -l <"$work/old.txt" | tr -d ' ')" == 1 ]] && grep -qF "$new_strict" "$work/old.txt" || die "setup: the long line did not grow"
  refused old.txt
}
adds_other_kind() { printf 'about %s\n' "$new_personal" >"$work/new.txt"; }
case_pattern_in_the_other_file() { guarded other-kind base_strict adds_other_kind; refused new.txt; }
leaves_exempt_path() { git -C "$work" mv HANDOFF.md notes.md; }
renames_both() { git -C "$work" mv old.txt a-renamed.txt; leaves_exempt_path; }
renames_and_adds() { git -C "$work" mv old.txt renamed.txt; printf 'more: %s\n' "$new_strict" >>"$work/renamed.txt"; }
case_old_phrase_leaves_an_exempt_path() {
  guarded leaves-exempt base_exempt leaves_exempt_path; refused notes.md
  # An honest rename beside it does not excuse it.
  guarded two-renames base_exempt renames_both; refused notes.md
}
case_renamed_file_gains_a_phrase() { guarded rename-adds base_strict renames_and_adds; refused renamed.txt; }
links_out() { ln -s /nowhere/at/all "$work/link"; }
case_absolute_symlink_is_refused() { guarded symlink base_strict links_out; refused link; }
becomes_text() { printf 'xy\ninside %s here\n' "$old_strict" >"$work/blob.dat"; }
case_binary_becomes_text() { guarded becomes-text base_binary becomes_text; refused blob.dat; }
edits_scanner() { printf '#!/bin/sh\n# %s\nexit 0\n' "$new_strict" >"$work/scripts/publish-guard-strict-scan.sh"; }
case_worker_scanner_is_content() { guarded scanner base_strict edits_scanner; refused publish-guard-strict-scan.sh; }
adds_refused_name() { printf 'plain\n' >"$work/debug.log"; }
case_path_the_hook_refuses_by_name() { guarded by-name base_strict adds_refused_name; refused debug.log; }
adds_chained() { printf '#!/bin/sh\nexit 0\n' >"$work/scripts/marker.sh"; }
base_chained_marker() { base_strict; printf '#!/bin/sh\n[ ! -e scripts/marker.sh ] || { echo "marker.sh is refused" >&2; exit 1; }\n' >"$repo/scripts/check-secrets.sh"; chmod +x "$repo/scripts/check-secrets.sh"; }
case_chained_check_refuses_the_candidate_alone() { guarded chained-new base_chained_marker adds_chained; refused marker.sh; }

# Both trees fail the chained check, and the new phrase still decides.
case_new_phrase_beside_an_unexplained_refusal() { guarded both-kinds base_chained adds_new_strict; refused old.txt; }
# fixer_round EDIT: the verifier has gone, and a fixer round has changed the
# candidate with EDIT and committed it on the run branch.
fixer_round() {
  local offset=0
  guard_reassessment() { return 0; }
  stop_pid "$(st .verifier_pid)"
  "$1"
  git -C "$work" add -- work.txt old.txt
  git -C "$work" -c core.hooksPath=/dev/null commit -qm 'fixer round'
  [[ ! -f "$repo/state/cost-log.jsonl" ]] || offset="$(wc -c <"$repo/state/cost-log.jsonl" | tr -d ' ')"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_pid = null | .verifier_artefact = null | .verifier_started_at = null
    | .verifier_attempts = 1 | .fixer_round = 1 | .reassessment = {candidate:$c, verifier_floor:1}
    | .fix_loop = {state:"open", opened_at:"2026-01-01T00:00:00Z", rounds_limit:3, allowance_tokens:9000000, spend_tokens:0, reason:null, cost_offset:$offset, failure_streaks:{}})' \
    --arg id "$id" --arg c "$base" --argjson offset "$offset"
}
# A repaired candidate already committed on the run branch closes its loop.
case_reassessed_finding_closes_the_loop() {
  guarded reassessed base_strict appends_plain
  verifying "setup: the verifier was not dispatched"
  fixer_round adds_new_strict
  tick
  [[ "$(verifiers)" == 1 && "$(st .fix_loop.state)" == closed && "$(st .fix_loop.reason)" == fix-refused && "$(st .status)" == verifier_failed && "$(bd .halted)" == false ]] \
    || die "a repaired candidate that adds a phrase: $(verifiers) verifiers, loop '$(st .fix_loop.state)' for '$(st .fix_loop.reason)', stage '$(st .status)'"
  confined
}

# ---- findings the base already has ---------------------------------------
appends_plain() { printf 'plain\n' >>"$work/old.txt"; }
moves_line() { printf 'an old fixture: %s\nfirst line\nlast line\nplain\n' "$old_strict" >"$work/old.txt"; }
moves_personal_line() { printf 'an old fixture: %s\nfirst line\nlast line\nplain\n' "$old_personal" >"$work/old.txt"; }
renames_file() { git -C "$work" mv old.txt renamed.txt; printf 'plain\n' >>"$work/renamed.txt"; }
writes_exempt() { mkdir -p "$work/runs"; printf 'about %s and %s\n' "$new_strict" "$new_personal" >"$work/runs/note.md"; }
writes_config_exempt() { mkdir -p "$work/private"; printf 'about %s\n' "$new_personal" >"$work/private/note.md"; }
extends_open_end() { printf '\nplain\n' >>"$work/old.txt"; }
case_old_finding_passes_with_a_notice() {
  guarded untouched base_strict ''; masked
  guarded appended base_strict appends_plain; masked
  guarded open-end base_open_end extends_open_end; masked
}
case_moved_line_is_old() {
  guarded moved base_strict moves_line; masked
  guarded moved-personal base_personal moves_personal_line; masked
}
deletes_file() { git -C "$work" rm -q old.txt; printf 'plain\n' >"$work/new.txt"; }
base_strict_twice() { base_strict; printf 'an old fixture: %s\n' "$old_strict" >"$repo/kept.txt"; }
case_deleted_file_is_no_finding() { guarded deleted base_strict_twice deletes_file; masked; }
grows_binary() { printf 'more: %s\n' "$new_strict" >>"$work/blob.dat"; }
case_binary_stays_binary() { guarded binary base_binary grows_binary; masked; }
links_in() { ln -s old.txt "$work/link"; }
case_relative_symlink_is_no_finding() { guarded symlink-in base_strict links_in; masked; }
base_scanner_names_it() { base_strict; printf '# %s\n' "$old_strict" >>"$repo/scripts/publish-guard-strict-scan.sh"; }
case_installed_scanner_is_not_the_candidates() { guarded own-scanner base_scanner_names_it appends_plain; masked; }
case_unwritable_notice_does_not_stop_the_verifier() {
  mkdir -p "$AUTOMETTA_HOME/lifecycle-events"
  mv "$AUTOMETTA_HOME/lifecycle-events" "$scratch/kept-events"
  : >"$AUTOMETTA_HOME/lifecycle-events"
  guarded no-notice base_strict ''
  tick
  rm "$AUTOMETTA_HOME/lifecycle-events"
  mv "$scratch/kept-events" "$AUTOMETTA_HOME/lifecycle-events"
  [[ "$(verifiers)" == 1 && "$(st .status)" == in_progress && "$(bd .halted)" == false ]] || die "a notice that could not be written stopped the verifier (tick log: $(last_log))"
  settled
}
case_renamed_file_is_old() { guarded renamed base_strict renames_file; masked; }
case_exempt_path_stays_exempt() {
  guarded exempt base_strict writes_exempt; masked
  guarded exempt-config base_strict writes_config_exempt; masked
}
# A dead verifier is started again on the same candidate. That is not news.
case_one_notice_for_a_candidate() {
  guarded once base_strict ''; masked
  stop_pid "$(st .verifier_pid)"
  tick; [[ "$(verifiers)" == 2 ]] || tick
  [[ "$(verifiers)" == 2 ]] || die "setup: the verifier was not started again (tick log: $(last_log))"
  [[ "$(events | jq length)" == 1 ]] || die "a second start on the same candidate made $(events | jq length) notices"
}
# The same stage with a changed candidate is news again.
case_changed_candidate_is_announced_again() {
  guarded changed base_strict appends_plain; masked
  fixer_round appends_plain
  tick; [[ "$(verifiers)" == 2 ]] || tick
  [[ "$(verifiers)" == 2 ]] || die "setup: the repaired candidate did not reach its verifier (tick log: $(last_log))"
  [[ "$(events | jq length)" == 2 ]] || die "a changed candidate of the same stage left $(events | jq length) notices, not 2"
  worded; confined
}

# ---- refusals that no pattern explains -----------------------------------
case_chained_check_refuses_both() { guarded chained base_chained appends_plain; held 'leak guard: cannot attribute the refusal to a pattern'; }
# The hook refuses both trees, then exits 7: on the added lines, on the
# candidate without pattern files, or on the base without them.
case_unexpected_exit_is_not_a_pass() {
  local when
  for when in added candidate base; do
    guarded "odd-exit-$when" base_strict appends_plain
    mv "$repo/.git/hooks/pre-commit" "$repo/.git/hooks/real"
    cat <<HOOK | hook pre-commit
#!/bin/sh
if [ -e .publish-guard-strict.local ]; then kind=armed; else kind=bare; fi
echo "\$kind" >>"$marks"
n=\$(grep -c "\$kind" "$marks")
case "$when:\$kind:\$n" in
  added:armed:3|candidate:bare:1|base:bare:2) echo odd >>"$marks"; exit 7 ;;
  base:bare:1) exit 1 ;;
esac
exec "$repo/.git/hooks/real"
HOOK
    held
    grep -qx odd "$marks" || die "odd-exit-$when: the hook was not asked: $(tr '\n' ' ' <"$marks")"
  done
}

# Once both trees are refused, no further tree can be built. In the first row
# that takes effect before the added lines are judged, in the second after. An
# implementation that built its trees sooner still gets its run, and may pass.
case_tree_that_cannot_be_built_is_not_a_pass() {
  local when real
  real="$(command -v git)"
  mkdir -p "$scratch/shim"
  cat >"$scratch/shim/git" <<STUB
#!/usr/bin/env bash
if [[ -e "$scratch/unbuildable" ]]; then
  args=("\$@")
  while [[ "\${args[0]:-}" == -[cC] ]]; do args=("\${args[@]:2}"); done
  case "\${args[0]:-} \${args[1]:-}" in
    'worktree remove') [[ ! -d "\${args[\${#args[@]}-1]}" ]] || chmod u+w "\${args[\${#args[@]}-1]}" ;;
    'worktree add'|'read-tree '*|'write-tree '*|'commit-tree '*|'checkout-index '*|'update-index '*|'hash-object '*)
      echo 'fatal: fixture: no tree can be built' >&2; exit 128 ;;
  esac
fi
exec "$real" "\$@"
STUB
  chmod +x "$scratch/shim/git"
  for when in added bare; do
    guarded "no-tree-$when" base_strict appends_plain
    rm -f "$scratch/unbuildable"; : >"$scratch/dirs"
    mv "$repo/.git/hooks/pre-commit" "$repo/.git/hooks/real"
    cat <<HOOK | hook pre-commit
#!/bin/sh
if [ -e .publish-guard-strict.local ]; then kind=armed; else kind=bare; fi
echo "\$kind" >>"$marks"
n=\$(grep -c "\$kind" "$marks")
[ "\$n" -gt 2 ] || pwd >>"$scratch/dirs"
"$repo/.git/hooks/real"
rc=\$?
case "$when:\$kind:\$n" in
  added:armed:2) : >"$scratch/unbuildable" ;;
  bare:armed:3) : >"$scratch/unbuildable"; while IFS= read -r dir; do chmod u-w "\$dir"; done <"$scratch/dirs" ;;
esac
exit \$rc
HOOK
    ( PATH="$scratch/shim:$PATH"; tick )
    [[ -e "$scratch/unbuildable" ]] || die "setup: no-tree-$when: the fault was never armed: $(tr '\n' ' ' <"$marks")"
    rm "$scratch/unbuildable"
    while IFS= read -r dir; do [[ ! -d "$dir" ]] || chmod u+w "$dir"; done <"$scratch/dirs"
    if grep -qx bare "$marks"; then
      [[ "$(verifiers)" == 1 ]] || die "no-tree-$when: every tree was judged, and the verifier did not start"
      settled
    else
      held
    fi
  done
}

# ---- controls ------------------------------------------------------------
clean_base() { scanner; }
case_clean_candidate_makes_no_notice() {
  guarded clean clean_base ''
  tick
  [[ "$(verifiers)" == 1 && "$(events | jq length)" == 0 ]] || die "a clean candidate made a notice or missed its verifier"
  settled
}

# The command a second caller uses: REPO BASE TREE HOOK.
case_command_judges_a_commit() {
  local base tree candidate hook rc row want text
  new_repo command base_strict
  printf '%s\n' "$strict_pattern" >"$repo/.publish-guard-strict.local"
  hook="$repo/.git/hooks/pre-commit"
  cp "$root/scripts/git-hooks/pre-commit" "$hook"; chmod +x "$hook"
  base="$(git -C "$repo" rev-parse HEAD)"
  for row in accepted:0 refused:1 bad-pattern:2 odd-exit:2; do
    want="${row#*:}" text=plain
    printf '%s\n' "$strict_pattern" >"$repo/.publish-guard-strict.local"
    case "$row" in
      refused:*) text="$new_strict" ;;
      bad-pattern:*) printf '%s[\n' "$strict_pattern" >>"$repo/.publish-guard-strict.local" ;;
      odd-exit:*) printf '#!/bin/sh\nexit 7\n' >"$hook" ;;
    esac
    git -C "$repo" show "$base:old.txt" >"$scratch/next"
    printf '%s\n' "$text" >>"$scratch/next"
    tree="$( export GIT_INDEX_FILE="$scratch/index.${row%:*}"
      git -C "$repo" read-tree "$base"
      git -C "$repo" update-index --cacheinfo "100644,$(git -C "$repo" hash-object -w "$scratch/next"),old.txt"
      git -C "$repo" write-tree )"
    # The candidate as a tree, then as a commit.
    for candidate in "$tree" "$(git -C "$repo" commit-tree "$tree" -p "$base" -m candidate)"; do
      rc=0
      python3 -B "$root/scripts/lib/leak_guard.py" added-lines "$repo" "$base" "$candidate" "$hook" >"$scratch/command.out" 2>&1 || rc=$?
      [[ "$rc" == "$want" ]] || die "leak_guard.py added-lines exits $rc, not $want ($row, a $(git -C "$repo" cat-file -t "$candidate")): $(grep -vF zq- "$scratch/command.out" | tail -n 1)"
    done
  done
  [[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" == 1 && "$(git -C "$repo" rev-parse HEAD)" == "$base" && -z "$(git -C "$repo" status --porcelain)" ]] \
    || die "the command left the repo changed"
  confined
}

risks=(new-phrase-in-a-file-the-base-trips same-phrase-a-second-time new-phrase-on-a-long-line pattern-in-the-other-file
  old-phrase-leaves-an-exempt-path binary-becomes-text worker-scanner-is-content path-the-hook-refuses-by-name absolute-symlink-is-refused renamed-file-gains-a-phrase
  new-phrase-beside-an-unexplained-refusal reassessed-finding-closes-the-loop chained-check-refuses-the-candidate-alone
  old-finding-passes-with-a-notice moved-line-is-old renamed-file-is-old exempt-path-stays-exempt one-notice-for-a-candidate changed-candidate-is-announced-again
  deleted-file-is-no-finding binary-stays-binary relative-symlink-is-no-finding installed-scanner-is-not-the-candidates
  chained-check-refuses-both unexpected-exit-is-not-a-pass tree-that-cannot-be-built-is-not-a-pass command-judges-a-commit)
controls=(clean-candidate-makes-no-notice unwritable-notice-does-not-stop-the-verifier)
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

printf 'PASS: 501-leak-guard-compares-findings: %s case(s)\n' "${#selected[@]}"
