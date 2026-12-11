#!/usr/bin/env bash
# Frozen contract for stage card 261. A provider-window reserve hold holds
# the card it refuses, not the repo: with nothing in flight and the first
# dispatchable pending card refused by the quota gate, the tick tries the
# later pending cards the selection rules already allow and starts the first
# one the gate admits. The held card stays pending and in front, the repo is
# not paused, and only when no allowed card is admissible does the gate pause
# the repo to the window's reset, as before.
#
# Every behavioural case is a real tick turn: the real _process_repo_locked,
# real selection, the real dependency graph, the real quota gate and the real
# run-worktree cut, against a throwaway git repo and fixture quota snapshots
# read through the real reader. Stood in: the two spawn functions (no agent
# starts), the network preflight, the tmux viewer and the state-branch commit.
#
# Usage: quota-hold-next-card-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap '[[ -n "${KEEP_SCRATCH:-}" ]] || rm -rf "$scratch"' EXIT
only="${1:-}"
case_name=setup
fail() { printf 'FAIL: 261-quota-hold-holds-the-card: %s: %s\n' "$case_name" "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/261-quota-hold-holds-the-card.md
case "$only" in
  ""|next_card_runs|all_held_pauses|no_probe_side_effects|dependency_respected|order_restored|verifier_hold_unchanged|armed_hold|selector_contract|docs) ;;
  *) fail "unknown case: $only" ;;
esac
export HOME="$scratch/user" AUTOMETTA_ROOT="$root" GIT_CEILING_DIRECTORIES="$scratch"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
export AUTOMETTA_NOTIFY=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AI_QUOTA_NOW_EPOCH=2000000000 AI_QUOTA_STALE_SECONDS=600 AUTOMETTA_SCHEDULE_CLOCK=14:00
unset AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_CODEX_QUOTA_POLICY AUTOMETTA_IGNORE_RESERVE \
  AUTOMETTA_RESERVE_GATED AUTOMETTA_IGNORE_PACE AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_CLAUDE_MODE AUTOMETTA_CODEX_MODE
mkdir -p "$HOME"
run_case() { [[ -z "$only" || "$only" == "$1" ]] && { case_name="$1"; return 0; } || return 1; }

CLAUDE_SEAT='Claude Opus 5.5 <claude-opus-5-5@local>'
CODEX_SEAT='GPT-6.1 Sol <gpt-6-1-sol@local>'
CODEX_VERIFIER_SEAT='GPT-6 Astra <gpt-6-astra@local>'
FIVE_HOUR_RESET_EPOCH=2000008800

driver="$scratch/driver.sh"
cat >"$driver" <<'DRIVER'
#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# shellcheck source=/dev/null
source "$HOLD_ROOT/scripts/tick.sh"
set -euo pipefail
commit_state_branch() { return 0; }
network_preflight_ok() { return 0; }
ensure_tmux_viewer() { return 0; }
dead_pid() { sleep 0 & local pid=$!; wait "$pid" 2>/dev/null || true; printf '%s' "$pid"; }
spawn_worker_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$HOLD_MARKS/workers"
  printf '%s\n' "$id" >"$3/$id.txt"
  printf 'Total tokens: 10\n' >"$2/state/logs/$id-worker.log"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:[($id + ".txt")],notes:"fixture worker"}' \
    >"$2/state/envelopes/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)).worker_pid = ($pid | tonumber)' \
    --arg id "$id" --arg pid "$(dead_pid)"
}
spawn_verifier_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$HOLD_MARKS/verifiers"
  jq -n --arg id "$id" '{stage_id:$id,overall:"PASS",headline:("fixture " + $id),criteria:[]}' \
    >"$2/state/verifiers/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)) |= (.verifier_pid = ($pid | tonumber)
    | .verifier_artefact = ("state/verifiers/" + $id + ".json"))' --arg id "$id" --arg pid "$(dead_pid)"
}
case "$1" in
  fire) quota_refresh_tick; _process_repo_locked "$2" "" ;;
  select) quota_refresh_tick; select_next_dispatchable_stage "$2/state/state.yaml" "$2" dev ;;
esac
DRIVER

repo=""
marks=""
write_claude() {
  cat >"$AI_QUOTA_DIR/claude.json" <<JSON
{"detail":"","fetched_at":"2033-05-18T03:32:20Z","observed_at":"2033-05-18T03:32:20Z","source":"claude","windows":[
 {"key":"5-hour","label":"5-hour","resets_at":"2033-05-18T06:00:00Z","utilization":$1},
 {"key":"weekly","label":"Weekly","resets_at":"2033-05-23T00:00:00Z","utilization":40}]}
JSON
}
inside_reserve() { write_claude 95; }
outside_reserve() { write_claude 18; }
write_card() {
  local id="$1" worker="$2" verifier="$3" depends="${4:-}"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker" "$verifier"
    printf '%s\n' '- **Dispatch:** serial'
    if [[ -n "$depends" ]]; then printf -- '- **Depends on:** %s\n' "$depends"; fi
    printf '\n## Deliverables\n\n1. `%s.txt`: the fixture line.\n' "$id"
    printf '\n## Acceptance criteria\n\n1. `%s.txt` exists.\n' "$id"
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
}
# setup <name> <id:worker:verifier[:depends]>... ; the queue order is the argument order.
setup() {
  local name="$1" spec id worker verifier depends
  shift
  local base="$scratch/$name"
  export AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home" AI_QUOTA_DIR="$base/quota"
  export AUTOMETTA_CODEX_SESSIONS="$base/codex" HOLD_MARKS="$base/marks" HOLD_ROOT="$root" TMPDIR="$base/tmp"
  repo="$base/repo"
  marks="$HOLD_MARKS"
  mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log" "$AI_QUOTA_DIR" "$marks" "$TMPDIR" \
    "$AUTOMETTA_CODEX_SESSIONS/2033/05/18" "$repo/stage-cards"
  : >"$marks/workers"; : >"$marks/verifiers"; : >"$marks/tick.log"
  cat >"$AUTOMETTA_CODEX_SESSIONS/2033/05/18/rollout-fixture.jsonl" <<'JSONL'
{"timestamp":"2033-05-18T03:33:00Z","type":"event_msg","payload":{"rate_limits":{"primary":{"used_percent":20,"window_minutes":300,"resets_at":2000009000},"secondary":{"used_percent":30,"window_minutes":10080,"resets_at":2000600000}}}}
JSONL
  cat >"$AUTOMETTA_HOME/phat-controller-mandate.yaml" <<'YAML'
window_reserve:
  percent: 10
  action: hold
  claude_window: 5-hour
  codex_admit_percent: 100
  pace:
    action: observe
    slot_hours: 48
    families:
      - codex
YAML
  outside_reserve
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  for spec in "$@"; do
    IFS=: read -r id worker verifier depends <<<"$spec"
    write_card "$id" "$worker" "$verifier" "$depends"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":1000}' \
    >"$repo/state/state.yaml"
  jq -n --arg day "$(date -u +%F)" '{version:1, token_cap_total:100000000, tokens_spent:0, lifetime_tokens_spent:0,
      wall_clock_cap_seconds:100000, wall_clock_elapsed_seconds:0, clock_tick_cap:1000, clock_ticks_used:0,
      idle_ticks_used:0, consecutive_failure_cap:3, consecutive_failures:0, halted:false, window_started_at:$day}' \
    >"$repo/state/budget.json"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/fixture.yaml"
  for spec in "$@"; do
    IFS=: read -r id _ <<<"$spec"
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >/dev/null 2>&1 || fail "$name setup: $id refused by add-stage"
  done
}
fire() { bash "$driver" fire "$repo" >>"$marks/tick.log" 2>&1 || true; }
st() { yq -o=json '.' "$repo/state/state.yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
current() { yq -o=json '.' "$repo/state/state.yaml" | jq -r '.current_stage // "none"'; }
b() { jq -r "$1" "$repo/state/budget.json"; }
workers() { paste -sd' ' - <"$marks/workers"; }
verifiers() { paste -sd' ' - <"$marks/verifiers"; }
tick_log() { cat "$marks/tick.log"; }
want() { [[ -n "$2" && "$2" == "$3" ]] || fail "$1: got [${2:-<empty>}], want [$3]"; }
want_empty() { [[ -z "$2" ]] || fail "$1: got [$2], want nothing"; }
has() { [[ -n "$3" && "$2" == *"$3"* ]] || fail "$1: missing [$3]"; }
seed_hold() {
  jq --arg stamp "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg state "$1" '
    .operator_hold = {state:$state, set_at:$stamp, at:null, held_at:null, cause:null, pause_reason:null}' \
    "$repo/state/budget.json" >"$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"
}
assert_repo_paused_to_reset() {
  want "$1 paused until the 5-hour reset" "$(b '.paused_until // empty')" "$FIVE_HOUR_RESET_EPOCH"
  [[ "$(b '.paused_reason // ""')" == "quota reserve:"* ]] || fail "$1: pause reason is [$(b '.paused_reason // ""')], want it to begin 'quota reserve:'"
  has "$1 pause reason names the window" "$(b '.paused_reason')" "5-hour"
}
assert_no_pause() {
  want_empty "$1 no pause epoch" "$(b '.paused_until // empty')"
  want_empty "$1 no pause reason" "$(b '.paused_reason // empty')"
}
CLAUDE_A="01-claude-held"
CLAUDE_C="02-claude-also-held"
CODEX_B="03-codex-admissible"

if run_case next_card_runs; then
  setup next_card_runs "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  inside_reserve
  fire
  want "the admissible later card's worker was spawned" "$(workers)" "$CODEX_B"
  want "the admissible later card is in progress" "$(st "$CODEX_B" .status)" in_progress
  want "the admissible later card is the current stage" "$(current)" "$CODEX_B"
  want "the held card stays pending" "$(st "$CLAUDE_A" .status)" pending
  assert_no_pause "next_card_runs"
  line="$(tick_log | grep -F 'quota hold' || true)"
  has "the tick log names the held stage on a quota hold line" "$line" "$CLAUDE_A"
  has "the tick log names the stage dispatched instead on the same line" "$line" "$CODEX_B"
  want "exactly one quota hold line" "$(printf '%s\n' "$line" | wc -l | tr -d ' ')" 1
  printf 'PASS next_card_runs\n'
fi

if run_case all_held_pauses; then
  setup all_held_pauses "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CLAUDE_C:$CLAUDE_SEAT:$CODEX_SEAT"
  inside_reserve
  fire
  want_empty "nothing was spawned" "$(workers)"
  assert_repo_paused_to_reset "all_held_pauses"
  want "the first held card is still pending" "$(st "$CLAUDE_A" .status)" pending
  want "the second held card is still pending" "$(st "$CLAUDE_C" .status)" pending
  want "no stage is current" "$(current)" none
  printf 'PASS all_held_pauses\n'
fi

if run_case no_probe_side_effects; then
  setup no_probe_side_effects "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CLAUDE_C:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  inside_reserve
  row_a="$(yq -o=json '.' "$repo/state/state.yaml" | jq -cS --arg id "$CLAUDE_A" '.stages[] | select(.id == $id)')"
  row_c="$(yq -o=json '.' "$repo/state/state.yaml" | jq -cS --arg id "$CLAUDE_C" '.stages[] | select(.id == $id)')"
  hold_before="$(b '.operator_hold // "none" | tojson')"
  fire
  want "the admissible third card was dispatched" "$(workers)" "$CODEX_B"
  want "the third card is current" "$(current)" "$CODEX_B"
  want "the first held card's row is untouched" "$(yq -o=json '.' "$repo/state/state.yaml" | jq -cS --arg id "$CLAUDE_A" '.stages[] | select(.id == $id)')" "$row_a"
  want "the second held card's row is untouched" "$(yq -o=json '.' "$repo/state/state.yaml" | jq -cS --arg id "$CLAUDE_C" '.stages[] | select(.id == $id)')" "$row_c"
  assert_no_pause "no_probe_side_effects"
  want "the operator hold record is untouched" "$(b '.operator_hold // "none" | tojson')" "$hold_before"
  worktrees="$(git -C "$repo" worktree list; git -C "$repo" branch --list)"
  [[ "$worktrees" != *"$CLAUDE_A"* && "$worktrees" != *"$CLAUDE_C"* ]] || fail "a run worktree or branch was cut for a probed card"
  has "the dispatched card did get a run worktree (witness)" "$worktrees" "$CODEX_B"
  residue="$(find "$repo/state" -type f \( -name "*$CLAUDE_A*" -o -name "*$CLAUDE_C*" \) | paste -sd' ' -)"
  want_empty "no log, envelope or verdict file exists for a probed card" "$residue"
  printf 'PASS no_probe_side_effects\n'
fi

if run_case dependency_respected; then
  setup dependency_respected "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT:$CLAUDE_A"
  inside_reserve
  fire
  want_empty "the dependent card is not dispatched past its unlanded prerequisite" "$(workers)"
  assert_repo_paused_to_reset "dependency_respected"
  want "the prerequisite stays pending" "$(st "$CLAUDE_A" .status)" pending
  want "the dependent card stays pending" "$(st "$CODEX_B" .status)" pending
  setup dependency_respected_control "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT:$CLAUDE_A"
  outside_reserve
  fire
  want "control: outside the reserve the prerequisite is the card that starts" "$(workers)" "$CLAUDE_A"
  printf 'PASS dependency_respected\n'
fi

if run_case order_restored; then
  setup order_restored "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT" "04-codex-later:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  inside_reserve
  fire
  # The window has moved on: the pause an unchanged tick wrote is the reset
  # having passed, and the reading is outside the reserve for every turn after.
  jq '.paused_until = null | .paused_reason = null' "$repo/state/budget.json" >"$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"
  outside_reserve
  for _ in 1 2 3 4 5 6; do
    fire
    [[ "$(st "$CLAUDE_A" .status)" == pending ]] || break
  done
  first_of_a_or_later="$(grep -x -e "$CLAUDE_A" -e '04-codex-later' "$marks/workers" | head -n1 || true)"
  want "the held earlier card starts before the later card once the reading is outside the reserve" "$first_of_a_or_later" "$CLAUDE_A"
  want "the earlier card is in flight" "$(st "$CLAUDE_A" .status)" in_progress
  printf 'PASS order_restored\n'
fi

if run_case verifier_hold_unchanged; then
  setup verifier_hold_unchanged "$CODEX_B:$CODEX_SEAT:$CLAUDE_SEAT" "04-codex-later:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  outside_reserve
  fire
  want "the in-flight card's worker ran under an open reading" "$(workers)" "$CODEX_B"
  want "the in-flight card is current" "$(current)" "$CODEX_B"
  inside_reserve
  fire
  want_empty "a held Claude verifier is not started" "$(verifiers)"
  assert_repo_paused_to_reset "verifier_hold_unchanged"
  want "the in-flight card is still in progress" "$(st "$CODEX_B" .status)" in_progress
  want "no pending card was started beside the held verifier" "$(workers)" "$CODEX_B"
  want "the pending card stays pending" "$(st 04-codex-later .status)" pending
  printf 'PASS verifier_hold_unchanged\n'
fi

if run_case armed_hold; then
  setup armed_hold_admit "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  seed_hold armed
  inside_reserve
  fire
  want "an armed hold does not stop the admissible card" "$(workers)" "$CODEX_B"
  want "an armed hold survives a dispatch that wrote no pause" "$(b '.operator_hold.state')" armed
  want_empty "no hold cause is recorded without a pause" "$(b '.operator_hold.cause // empty')"
  assert_no_pause "armed_hold admit"
  setup armed_hold_pause "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CLAUDE_C:$CLAUDE_SEAT:$CODEX_SEAT"
  seed_hold armed
  inside_reserve
  fire
  want_empty "nothing spawned when every card is held" "$(workers)"
  want "the written pause turns the armed hold into a held one" "$(b '.operator_hold.state') $(b '.operator_hold.cause')" "held pause"
  [[ "$(b '.operator_hold.pause_reason // ""')" == "quota reserve:"* ]] || fail "the held hold's pause reason is [$(b '.operator_hold.pause_reason // ""')], want it to begin 'quota reserve:'"
  assert_repo_paused_to_reset "armed_hold pause"
  printf 'PASS armed_hold\n'
fi

if run_case selector_contract; then
  setup selector_contract "$CLAUDE_A:$CLAUDE_SEAT:$CODEX_SEAT" "$CODEX_B:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  inside_reserve
  want "the selector prints the first dispatchable card while it is held" \
    "$(bash "$driver" select "$repo" 2>/dev/null)" "$CLAUDE_A"
  fire
  want "the selector still prints the held card after the tick started another" \
    "$(bash "$driver" select "$repo" 2>/dev/null)" "$CLAUDE_A"
  printf 'PASS selector_contract\n'
fi

if run_case docs; then
  squash() { tr '\n' ' ' <"$root/$1" | tr -s ' \t'; }
  tick_loop="$(squash docs/tick-loop.md)"
  [[ "$tick_loop" == *"Claude retains the provider-window reserve."* && "$tick_loop" == *"The reserve can carry a schedule"* ]] \
    || fail "docs/tick-loop.md no longer has its reserve section markers"
  reserve_text="${tick_loop#*Claude retains the provider-window reserve.}"
  reserve_text="${reserve_text%%The reserve can carry a schedule*}"
  has "docs/tick-loop.md reserve text" "$reserve_text" "holds the card"
  has "skills/yolo/SKILL.md" "$(squash skills/yolo/SKILL.md)" "holds the card"
  sentence="$(python3 -I - "$root/skills/autometta-run-design/SKILL.md" <<'PY'
import re, sys
text = " ".join(open(sys.argv[1], encoding="utf-8").read().split())
for part in re.split(r"(?<=[.!?])\s+", text):
    if "queue order" in part.lower() and "Depends on" in part:
        print(part)
        break
PY
)"
  has "skills/autometta-run-design/SKILL.md names queue order and Depends on in one sentence" "$sentence" "Depends on"
  printf 'PASS docs\n'
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 261-quota-hold-holds-the-card\n'
