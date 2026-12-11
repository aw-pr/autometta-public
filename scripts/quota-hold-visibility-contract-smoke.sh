#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
case_name=setup
only="${1:-all}"
fail() { printf 'FAIL: 283-quota-hold-visibility: %s: %s\n' "$case_name" "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/283-quota-hold-visibility.md
export HOME="$scratch/user" AUTOMETTA_ROOT="$root" GIT_CEILING_DIRECTORIES="$scratch"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
export AUTOMETTA_WAKEUPS=0 AUTOMETTA_NOTIFY=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AI_QUOTA_NOW_EPOCH=2000000000 AI_QUOTA_STALE_SECONDS=600 AUTOMETTA_SCHEDULE_CLOCK=14:00
unset AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_CODEX_QUOTA_POLICY AUTOMETTA_IGNORE_RESERVE \
  AUTOMETTA_RESERVE_GATED AUTOMETTA_IGNORE_PACE AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_CLAUDE_MODE AUTOMETTA_CODEX_MODE
mkdir -p "$HOME"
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
quota_state_due=false quota_data_holds='[]'
commit_state_branch() { return 0; }
network_preflight_ok() { return 0; }
ensure_tmux_viewer() { return 0; }
dead_pid() { sleep 0 & local pid=$!; wait "$pid" 2>/dev/null || true; printf '%s' "$pid"; }
spawn_worker_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$HOLD_MARKS/workers"
  [[ "${FAIL_SPAWN:-0}" != 1 ]] || return 9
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
  fire) quota_refresh_tick; _process_repo_locked "$2" ""; quota_write_repo_state "$2" "$quota_data_holds" ;;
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
fire() { bash "$driver" fire "$repo" >>"$marks/tick.log" 2>&1 || fail "tick failed: $(tail -n 4 "$marks/tick.log")"; }
st() { yq -o=json '.' "$repo/state/state.yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
current() { yq -o=json '.' "$repo/state/state.yaml" | jq -r '.current_stage // "none"'; }
b() { jq -r "$1" "$repo/state/budget.json"; }
workers() { paste -sd' ' - <"$marks/workers"; }
visibility() {
  local status="$1" logline
  [[ "$(workers)" == 03-next && "$(st 01-held .status)" == pending ]] ||
    fail "substitution did not reach the alternate worker"
  logline="$(grep -F 'quota hold:' "$marks/tick.log" || true)"
  if [[ "$status" == failed && "$logline" == *"dispatched "* ]]; then
    fail "failed start reported as dispatched"
  fi
  [[ "$logline" == *01-held*03-next* && "$(printf '%s\n' "$logline" | wc -l | tr -d ' ')" == 1 ]] ||
    fail "$status substitute: expected one quota hold line naming 01-held and 03-next, saw [$logline]"
}
case "$only" in all|failed_spawn|unknown|skip_diagnostics|parser) ;; *) fail "unknown case: $only";; esac
if [[ "$only" == all || "$only" == failed_spawn ]]; then
  case_name=failed_spawn
  setup failed "01-held:$CLAUDE_SEAT:$CODEX_SEAT" "03-next:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  inside_reserve
  FAIL_SPAWN=1 fire
  [[ "$(b .halt_reason)" == dispatch-configuration-fault ]] || fail "alternate spawn failure not reached"
  visibility failed
  [[ "$(b .paused_until)" == null ]] || fail "probe applied a repo pause"
fi
if [[ "$only" == all || "$only" == unknown ]]; then
  case_name=unknown
  setup unknown "01-held:$CODEX_SEAT:$CODEX_SEAT" "03-next:$CLAUDE_SEAT:$CLAUDE_SEAT"
  rm "$AUTOMETTA_CODEX_SESSIONS/2033/05/18/rollout-fixture.jsonl"
fire
visibility successful
jq -e 'any(.data_holds[]?; .stage == "01-held" and .role == "worker" and .family == "codex"
  and (.reason | contains("unknown")))' "$repo/state/quota-window.json" >/dev/null ||
  fail "dashboard state lost the stepped-past Codex data hold"

fi
if [[ "$only" == all || "$only" == skip_diagnostics ]]; then
  case_name=skip_diagnostics
  setup skipped "01-held:$CLAUDE_SEAT:$CODEX_SEAT" \
    "02-dependency:$CODEX_SEAT:$CODEX_VERIFIER_SEAT:01-held" \
    "02b-gate:$CODEX_SEAT:$CODEX_VERIFIER_SEAT" "03-next:$CODEX_SEAT:$CODEX_VERIFIER_SEAT"
  yq -i '(.stages[] | select(.id == "02b-gate")).gate = {"type":"stage_completed","stage_id":"01-held"}' "$repo/state/state.yaml"
  inside_reserve
  fire
  visibility successful
  [[ "$(st 02-dependency .status) $(st 02b-gate .status)" == "pending pending" ]] ||
    fail "quota probe bypassed a dependency or legacy gate"
  if grep -Eq '02-dependency dependency unmet|02b-gate gate unmet' "$marks/tick.log"; then
    fail "fallback quota probe emitted ordinary skip diagnostics"
  fi
fi
if [[ "$only" == all || "$only" == parser ]]; then
  case_name=parser
  source "$root/scripts/usage-limit.sh"
  parsed() { TZ=UTC usage_limit_reset_epoch "$1" 1796947200; }
  [[ "$(parsed 'resets 1am')" == 1796950800 ]] || fail "host-zone control"
  [[ "$(parsed 'resets 1am (Europe/Paris)')" == 1796947200 ]] || fail "named-zone control"
  [[ -z "$(parsed 'resets 25:00 (in 3 hours)')" ]] || fail "accepted malformed clock"
  actual="$(parsed 'resets 1am (in 3 hours)')"
  [[ "$actual" == 1796950800 ]] || fail "non-zone parenthesis lost host-zone reset (got [$actual])"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 283 quota hold visibility and reset parser (%s)\n' "$only"
