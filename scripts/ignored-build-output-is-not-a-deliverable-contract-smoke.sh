#!/usr/bin/env bash
# Frozen contract for stage card 350. Preserving an attempt force-adds a
# git-ignored path only when that path opens a numbered item of the card's
# Deliverables, the reading card-lint.sh already uses. An ignored path that an
# item only mentions, such as the build output a test runs through, stays out
# of the preserved commit and is named once in the log.
#
# mentioned-build-output and declared-output-is-kept drive the real tick over a
# throwaway subscriber in a temporary HOME; only the verifier process, the
# provider-window, spend and network gates and the state-branch snapshot are
# stood in for. The grammar cases call the real preservation functions.
#
# Usage: ignored-build-output-is-not-a-deliverable-contract-smoke.sh [case|controls]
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
fail() { printf 'FAIL: 350-ignored-build-output-is-not-a-deliverable: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/350-ignored-build-output-is-not-a-deliverable.md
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

# new_repo NAME DELIVERABLE-LINE...
new_repo() {
  name="$1"
  shift
  repo="$HOME/repos/$name"
  yaml="$repo/state/state.yaml"
  log_file="$scratch/$name.log"
  card="$repo/stage-cards/$id.md"
  mkdir -p "$repo/stage-cards" "$repo/src/app"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' '.test-build/' 'out/' 'build/' '/report.png' >"$repo/.gitignore"
  printf 'base\n' >"$repo/src/app/existing.ts"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker_id" "$verifier_id"
    printf -- '- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n- **Dispatch:** serial\n'
    printf '\n## Deliverables\n\n'
    printf '%s\n' "$@"
    printf '\n## Acceptance criteria\n\n1. Show the result.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$card"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":5,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
}
put() { mkdir -p "$(dirname "$work/$1")"; printf '%s\n' "$1" >"$work/$1"; }

# failed_attempt FILE...: the tick dispatches the card, the test writes the
# files as the worker, and the tick consumes a verifier FAIL.
failed_attempt() {
  local file
  "$root/scripts/add-stage.sh" "$repo" "$card" >"$scratch/$name.admit.log" 2>&1 \
    || die "setup: the card was refused at admission: $(tail -n 1 "$scratch/$name.admit.log")"
  tick_until "the worker was not dispatched" '.status == "in_progress"'
  work="$(worktree_path_for_stage "$repo" "$id")"
  for file in "$@"; do put "$file"; done
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["src/app/hybridEdge.ts"],notes:"fixture worker"}' \
    >"$repo/state/envelopes/$id.json"
  stop_pid "$(st .worker_pid)"
  tick_until "the verifier was not dispatched" '.verifier_pid != null'
  jq -n --arg id "$id" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,name:"fixture",verdict:"FAIL",evidence:"the work is wrong"}]}' \
    >"$repo/state/verifiers/$id.json"
  stop_pid "$(st .verifier_pid)"
  tick_until "the FAIL was not consumed" '.status == "verifier_failed"'
}
committed() { git -C "$repo" diff --name-only "$(git -C "$repo" rev-parse dev)" "$1" | sort | tr '\n' ' '; }
log_lines_naming() { grep -F "$id" "$log_file" | grep -Fc -- "$1" || true; }

# The Deliverables wording of the card whose preserved attempt carried its
# test build into every later candidate.
case_mentioned_build_output() {
  local wip
  new_repo mentioned '1. `src/app/hybridEdge.ts` as a pure module, tested by `src/app/hybridEdge.test.cjs` through `.test-build/app/hybridEdge.js`, with `src/app/existing.ts` unchanged.'
  failed_attempt src/app/hybridEdge.ts src/app/hybridEdge.test.cjs .test-build/app/hybridEdge.js
  wip="$(st .wip_commit)"
  [[ -n "$wip" ]] || die "setup: the FAIL preserved nothing"
  [[ "$(committed "$wip")" == 'src/app/hybridEdge.test.cjs src/app/hybridEdge.ts ' ]] \
    || die "the preserved commit holds '$(committed "$wip")', not the two source files alone"
  [[ -f "$work/.test-build/app/hybridEdge.js" ]] || die "the build output was removed from the run worktree"
  [[ "$(log_lines_naming .test-build/app/hybridEdge.js)" == 1 ]] \
    || die "$(log_lines_naming .test-build/app/hybridEdge.js) log lines name the build output left out, not one"
}

# An attempt that produced nothing but the mentioned output has no work to pin.
case_mention_alone_is_no_work() {
  local base
  new_repo mention-alone '1. `src/app/existing.ts`, tested through `.test-build/app/hybridEdge.js`.'
  base="$(git -C "$repo" rev-parse dev)"
  failed_attempt .test-build/app/hybridEdge.js
  [[ -z "$(st .wip_commit)" ]] || die "an attempt with only build output was pinned as '$(committed "$(st .wip_commit)")'"
  [[ "$(git -C "$repo" for-each-ref --format='%(refname) %(objectname)' refs/heads)" == \
     "refs/heads/autometta/$id $base"$'\n'"refs/heads/dev $base" ]] \
    || die "an attempt with only build output made a commit or ref: $(git -C "$repo" for-each-ref --format='%(refname) %(subject)' refs/heads | tr '\n' ';')"
  git -C "$work" diff --cached --quiet || die "the build output was left staged"
  [[ -f "$work/.test-build/app/hybridEdge.js" ]] || die "the build output was removed from the run worktree"
  [[ "$(log_lines_naming .test-build/app/hybridEdge.js)" == 1 ]] \
    || die "$(log_lines_naming .test-build/app/hybridEdge.js) log lines name the build output left out, not one"
}

case_declared_output_is_kept() {
  local wip
  new_repo declared '1. `out/frame.png`: the rendered frame.' '2. `build/`: the generated report.'
  failed_attempt out/frame.png out/other.png build/sub/report.txt
  wip="$(st .wip_commit)"
  [[ -n "$wip" ]] || die "an attempt whose only work is a declared ignored output was not preserved"
  [[ "$(committed "$wip")" == 'build/sub/report.txt out/frame.png ' ]] \
    || die "the preserved commit holds '$(committed "$wip")', not the two declared outputs"
}

# collect LABEL: stage and commit the worktree as preservation (or a fixer
# round, which shares the function) does, and print what the commit adds.
collect() {
  : >"$log_file"
  commit_stage_work "$repo" "$id" "$work" "$card" "$worker_id" "fixture $1" "$1" >>"$log_file" 2>&1 \
    || die "setup: commit_stage_work failed: $(tail -n 1 "$log_file")"
  git -C "$work" diff --name-only HEAD^ HEAD | sort | tr '\n' ' '
}
# grammar NAME EXPECTED LINE...: every row leaves out/a.png, out/b.png and an
# ignored report.png in the worktree beside one ordinary new file. A path in
# $staged was force-staged by the worker.
staged=''
grammar() {
  local row="$1" want="$2" got
  shift 2
  new_repo "grammar-$row" "$@"
  work="$repo"
  put out/a.png
  put out/b.png
  put report.png
  put src/app/new.ts
  [[ -z "$staged" ]] || git -C "$work" add -f -- "$staged"
  got="$(collect fixer)"
  [[ "$got" == "$want" ]] || die "row $row: the commit holds '$got', not '$want'"
}
both='out/a.png src/app/new.ts '
none='src/app/new.ts '
case_grammar_opens_an_item() {
  grammar opens "$both" '1. `out/a.png`: the frame.'
  grammar indented "$both" '1. The frames:' '   2. `out/a.png`'
  grammar opens-and-mentioned "$both" '1. `src/app/new.ts` writes `out/a.png`.' '2. `out/a.png`: the frame.'
}
case_grammar_mention() {
  grammar later "$none" '1. `src/app/new.ts` writes `out/a.png`, then reads `out/a.png` back.'
  [[ "$(log_lines_naming out/a.png)" == 1 ]] || die "row later: $(log_lines_naming out/a.png) log lines name out/a.png, not one"
  [[ "$(log_lines_naming out/b.png)" == 0 ]] || die "row later: the log names out/b.png, which the card does not mention"
}
case_grammar_second_path() { grammar second "$both" '1. `out/a.png` and `out/b.png`: the frames.'; }
case_grammar_mentioned_directory() { grammar directory "$none" '1. `src/app/new.ts`: writes its frames under `out/`.'; }
case_grammar_continuation() { grammar continuation "$none" '1. `src/app/new.ts` writes' '   `out/a.png`.'; }
case_grammar_bullet() { grammar bullet "$none" '- `out/a.png`: the frame.'; }
case_grammar_prefixed() { grammar prefixed "$none" '1. Render `out/a.png`.'; }
case_grammar_fenced() { grammar fenced "$none" '1. `src/app/new.ts`, for example:' '```text' '1. `out/a.png`' '```'; }
# The tick decides what it force-adds. It does not undo the worker's own
# force-add, and does not report that file as left out.
case_grammar_worker_staged_mention() {
  staged=out/a.png
  grammar staged "$both" '1. `src/app/new.ts` writes `out/a.png` and `out/b.png`.'
  [[ "$(log_lines_naming out/a.png)" == 0 ]] || die "row staged: the log says out/a.png was left out, but the worker staged it"
  [[ "$(log_lines_naming out/b.png)" == 1 ]] || die "row staged: $(log_lines_naming out/b.png) log lines name out/b.png, not one"
}
# A name with no slash is not read as a path, in the tick or in card-lint.sh.
case_grammar_root_level_name() { grammar root "$none" '1. `report.png`: the frame.'; }

risks=(mentioned-build-output mention-alone-is-no-work grammar-mention grammar-second-path grammar-mentioned-directory grammar-continuation grammar-bullet grammar-prefixed grammar-fenced grammar-worker-staged-mention)
controls=(declared-output-is-kept grammar-opens-an-item grammar-root-level-name)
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

printf 'PASS: 350-ignored-build-output-is-not-a-deliverable: %s case(s)\n' "${#selected[@]}"
