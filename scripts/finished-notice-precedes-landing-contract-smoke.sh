#!/usr/bin/env bash
# Frozen contract for stage card 486. When the tick collects a verdict, the
# verifier's finished notice exists before the notice that verdict leads to,
# and it exists once. Runs the real per-repo fire (process_repo) with the real
# heartbeat, registry and landing in throwaway repositories, offline.
#
# Usage: finished-notice-precedes-landing-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local pid
  while IFS= read -r pid; do
    [[ -z "$pid" ]] || kill "$pid" 2>/dev/null || true
  done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 486-finished-notice-precedes-landing: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/486-finished-notice-precedes-landing.md
export HOME="$scratch/home" AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0 PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS"
source "$root/scripts/tick.sh"
set -euo pipefail

quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }
commit_state_branch() { return 0; }
ensure_tmux_viewer() { return 0; }
sweep_repo_retention() { return 0; }
heartbeat_build_check_json='{"status":"current","stale":false,"installed_sha":null,"checkout_sha":null,"checked_at":"2026-01-01T00:00:00Z"}'
# The fire calls this after its heartbeat and before it looks at the stage,
# so a verifier stopped here was alive when the heartbeat looked.
warn_if_vendor_stale() {
  [[ -z "$exits_after_heartbeat" ]] || stop "$exits_after_heartbeat"
  exits_after_heartbeat=""
}
exits_after_heartbeat=""

stop() {
  local i
  kill "$1" 2>/dev/null || true
  wait "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  fail "$name: setup: process $1 did not exit"
}
live() {
  sleep 7196 </dev/null >/dev/null 2>&1 &
  started=$!
  printf '%s\n' "$started" >>"$scratch/pids"
}
# The panel marker only keeps the registry from starting its exit observer.
register() {
  AUTOMETTA_PANEL_MEMBER=1 bash "$root/scripts/register-agent.sh" "$repo" "$1" "$2" claude 'Claude Smoke <claude-smoke@local>' \
    "$repo/stage-cards/$3.md" "$repo/state/logs/$3-$2.log" 1800 "$repo" >>"$scratch/log" 2>&1 || fail "$name: setup: could not register a $2"
}
# verifying NAME [BASE-CHANGE]: a stage whose verifier is running and
# registered, over a run worktree that changed work.txt.
verifying() {
  name="$1" repo="$scratch/$1/repo" stage="11-$1"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/logs"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Smoke
  git -C "$repo" config user.email smoke@local
  printf 'state/\n' >"$repo/.gitignore"
  printf 'one\ntwo\n' >"$repo/work.txt"
  printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <fixture@local>\n\n## Acceptance criteria\n\n1. It works.\n' "$stage" >"$repo/stage-cards/$stage.md"
  git -C "$repo" add .
  git -C "$repo" commit -qm fixture
  local base; base="$(git -C "$repo" rev-parse dev)"
  git -C "$repo" worktree add -q -b "autometta/$stage" "$work" dev
  printf 'verified\n' >>"$work/work.txt"
  if [[ -n "${2:-}" ]]; then
    printf 'base moved\n' >>"$repo/$2"
    git -C "$repo" commit -qam base-moves
  fi
  live
  verifier="$started"
  jq -n --arg id "$stage" --arg base "$base" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson pid "$verifier" \
    '{version:1,tick_count:0,current_stage:$id,stages:[{id:$id,status:"in_progress",run_id:"run-1",
      worker:"Codex Smoke <codex-smoke@local>",verifier:"Claude Smoke <claude-smoke@local>",base_branch:"dev",dispatch_base_tip:$base,
      started_at:$now,verifier_started_at:$now,verifier_attempts:1,verifier_pid:$pid,verifier_artefact:("state/verifiers/" + $id + ".json")}]}' \
    >"$repo/state/state.yaml"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":9,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' \
    >"$repo/state/budget.json"
}
# verdict OVERALL CRITERION-VERDICT, written while the verifier still runs.
verdict() {
  jq -n --arg id "$stage" --arg o "$1" --arg v "$2" \
    '{stage_id:$id,overall:$o,headline:"fixture",criteria:[{id:1,name:"it works",verdict:$v,evidence:"fixture"}]}' \
    >"$repo/state/verifiers/$stage.json"
}
fire() { process_repo "$repo" "" >>"$scratch/log" 2>&1 || true; }
field() { state_json "$repo/state/state.yaml" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | $1 // empty"; }
want() { [[ -n "$3" && "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
# What a chat reads, in the order it reads it.
notices() {
  python3 -I -B - "$root/scripts/lib" "$repo" "$stage" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
from lifecycle_events import records
print(json.dumps([r for r in records([sys.argv[2]]) if r.get("stage") == sys.argv[3]]))
PY
}
kinds() { notices | jq -r '[.[].kind | select(. != "verifier_started")] | join(" ")'; }
finished() { notices | jq -c '[.[] | select(.kind == "verifier_finished") | {id,created_at,result,agent_id,evidence}]'; }
# collected KIND RESULT STATUS: one fire collects the verdict. The finished
# notice comes first, names this verifier and its result, and later fires,
# whose heartbeat retires the registry entry, neither add nor change one.
collected() {
  local agent first
  agent="$(jq -r .agent_id "$repo/state/active-agents/$verifier.json")"
  exits_after_heartbeat="$verifier"
  fire
  want "$name: setup: the stage" "$(field .status)" "$3"
  [[ " $(kinds) " == *" $1 "* ]] || fail "$name: setup: no $1 notice: [$(kinds)]"
  want "$name: the notices after the fire that collected the verdict" "$(kinds)" "verifier_finished $1"
  first="$(finished)"
  want "$name: the finished notice's result" "$(jq -r '.[0].result' <<<"$first")" "$2"
  want "$name: the finished notice's agent" "$(jq -r '.[0].agent_id' <<<"$first")" "$agent"
  want "$name: the finished notice's evidence" "$(jq -r '.[0].evidence' <<<"$first")" "$repo/state/verifiers/$stage.json"
  fire
  fire
  [[ ! -e "$repo/state/active-agents/$verifier.json" ]] || fail "$name: the heartbeat no longer retires the verifier's entry"
  [[ -n "$(find "$repo/state/recent-agents" -name "$verifier-*.json")" ]] || fail "$name: the verifier's entry was not kept in recent-agents"
  want "$name: the notices after two more fires" "$(kinds)" "verifier_finished $1"
  want "$name: the finished notice after two more fires" "$(finished)" "$first"
}

case_landed() {
  verifying landed
  register "$verifier" verifier "$stage"
  verdict PASS PASS
  collected stage_landed PASS completed
}
case_awaiting() {
  verifying awaiting work.txt
  register "$verifier" verifier "$stage"
  verdict PASS PASS
  collected stage_awaiting_integration PASS completed
}
case_failed() {
  verifying failed
  register "$verifier" verifier "$stage"
  verdict FAIL FAIL
  collected stage_blocked FAIL verifier_failed
}
# The tick turns a PASS with an unjudged criterion into a FAIL when it
# collects the report, and the notice gives the verdict the tick acted on.
case_not_judged() {
  verifying not-judged
  register "$verifier" verifier "$stage"
  verdict PASS 'NOT JUDGED'
  collected stage_blocked FAIL verifier_failed
}
# Another stage's worker is running, so the verdict is collected by the scan of
# every stage in progress. That worker is not reported finished.
case_neighbour() {
  verifying neighbour
  live
  register "$verifier" verifier "$stage"
  register "$started" worker 12-other
  state_apply_json "$repo/state/state.yaml" '.stages += [{id:"12-other",status:"in_progress",run_id:"run-1",worker:"Codex Smoke <codex-smoke@local>",
    base_branch:"dev",dispatch_base_tip:.stages[0].dispatch_base_tip,started_at:.stages[0].started_at,worker_pid:$pid}]' --argjson pid "$started"
  verdict PASS PASS
  collected stage_landed PASS completed
  grep -Fq 'found by in-progress verdict scan' "$scratch/log" || fail "neighbour: setup: the scan did not collect the verdict"
  [[ -e "$repo/state/active-agents/$started.json" ]] || fail "neighbour: the running worker left the registry"
  stage=12-other
  want "neighbour: the running worker's notices" "$(kinds)" worker_started
}

# Controls. The heartbeat already saw the verifier gone.
case_exited_before() {
  verifying exited-before
  register "$verifier" verifier "$stage"
  verdict PASS PASS
  stop "$verifier"
  fire
  want "exited-before: setup: the stage" "$(field .status)" completed
  fire
  want "exited-before: the notices" "$(kinds)" "verifier_finished stage_landed"
  want "exited-before: the result" "$(finished | jq -r '.[0].result')" PASS
}
# The heartbeat published the PASS as written, and the tick then turned it into
# a FAIL. A published notice is never replaced and gets no second one.
case_published_before() {
  local first
  verifying published-before
  register "$verifier" verifier "$stage"
  verdict PASS 'NOT JUDGED'
  stop "$verifier"
  fire
  want "published-before: setup: the stage" "$(field .status)" verifier_failed
  want "published-before: setup: the report as settled" "$(jq -r .overall "$repo/state/verifiers/$stage.json")" FAIL
  first="$(finished)"
  want "published-before: the result" "$(jq -r '.[0].result' <<<"$first")" PASS
  want "published-before: the notices" "$(kinds)" "verifier_finished stage_blocked"
  fire
  want "published-before: the notices after another fire" "$(kinds)" "verifier_finished stage_blocked"
  want "published-before: the finished notice after another fire" "$(finished)" "$first"
}
# Nothing is invented for a verifier the registry does not hold.
case_no_entry() {
  verifying no-entry
  verdict PASS PASS
  exits_after_heartbeat="$verifier"
  fire
  want "no-entry: the stage" "$(field .status)" completed
  want "no-entry: integration" "$(field .integration.state)" merged
  want "no-entry: the notices" "$(kinds)" stage_landed
}
# A landing never waits on a notice: the entry is not JSON, then the notices
# cannot be written at all.
case_notice_fails() {
  verifying broken-entry
  register "$verifier" verifier "$stage"
  printf 'not json\n' >"$repo/state/active-agents/$verifier.json"
  verdict PASS PASS
  exits_after_heartbeat="$verifier"
  fire
  want "broken-entry: integration" "$(field .integration.state)" merged
  want "broken-entry: the notices" "$(kinds)" stage_landed
  verifying unwritable
  register "$verifier" verifier "$stage"
  verdict PASS PASS
  mv "$AUTOMETTA_HOME/lifecycle-events" "$scratch/kept-events"
  : >"$AUTOMETTA_HOME/lifecycle-events"
  exits_after_heartbeat="$verifier"
  fire
  rm "$AUTOMETTA_HOME/lifecycle-events"
  mv "$scratch/kept-events" "$AUTOMETTA_HOME/lifecycle-events"
  want "unwritable: the stage" "$(field .status)" completed
  want "unwritable: integration" "$(field .integration.state)" merged
}

changed=(landed awaiting failed not_judged neighbour)
controls=(exited_before published_before no_entry notice_fails)
case "${1:-}" in
  "") selected=("${changed[@]}" "${controls[@]}") ;;
  controls) selected=("${controls[@]}") ;;
  *) selected=("$@") ;;
esac
failed=0
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" )
  status=$?
  set -e
  if (( status == 0 )); then printf 'PASS %s\n' "$case_name"; else failed=1; fi
done
(( failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: finished-notice-precedes-landing (%s cases)\n' "${#selected[@]}"
