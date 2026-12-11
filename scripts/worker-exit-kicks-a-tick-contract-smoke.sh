#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
fail() { echo "FAIL: 263-worker-exit-kicks-a-tick: $*" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/263-worker-exit-kicks-a-tick.md
# A dispatched worker's exit requests one coalesced fleet scan through the
# same observer and request path a verifier, fixer or referee exit uses.
stage=01-work
inert=()
die() { echo "$*" >&2; exit 1; }
kill_inert() {
  local pid
  for pid in "${inert[@]+"${inert[@]}"}"; do kill "$pid" 2>/dev/null || true; done
}
trap 'rm -rf "$scratch"' EXIT

# One controller home, one subscribed repo and one request directory per case,
# so a late observer from one case can never satisfy or break another.
fixture() {
  local d="$scratch/$case_name"
  export HOME="$d/home" AUTOMETTA_HOME="$d/controller" PHAT_CONTROLLER_HOME="$d/controller" AUTOMETTA_ROOT="$root"
  export AUTOMETTA_NOTIFY=0 AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
  export AI_QUOTA_DIR="$d/quota" AUTOMETTA_CODEX_SESSIONS="$d/sessions"
  repo="$d/repo"
  queue="$AUTOMETTA_HOME/tick-requests"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  subscriber="$AUTOMETTA_HOME/subscribers/fixture.yaml"
  mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$repo/state/logs" "$repo/stage-cards"
  mkdir -m 0700 "$queue"
  printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$subscriber"
  # Fresh, nearly unused provider windows, so admission never decides a case.
  mkdir -p "$AI_QUOTA_DIR" "$AUTOMETTA_CODEX_SESSIONS"
  local now reset family
  now="$(date -u +%FT%TZ)"
  reset="$(date -u -v+3d +%FT%TZ 2>/dev/null || date -u -d '+3 days' +%FT%TZ)"
  for family in claude codex; do
    jq -n --arg n "$now" --arg r "$reset" '{fetched_at:$n, source:"fixture", windows:[
      {key:"5-hour", label:"5-hour", utilization:1, resets_at:$r},
      {key:"weekly", label:"Weekly", utilization:1, resets_at:$r}]}' >"$AI_QUOTA_DIR/$family.json"
  done
  {
    printf '# Stage card 01: worker exit fixture\n\n## Metadata\n\n'
    printf -- '- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n'
    printf -- '- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n'
    printf -- '- **Verifier panel:** false\n\n'
    printf '## Objective\n\nFixture.\n\n## Deliverables\n\n1. `notes.txt`\n\n'
    printf '## Budget\n\n- **Worker wall-clock:** 1 minutes\n- **Verifier wall-clock:** 1 minutes\n'
  } >"$card"
}

# The stage row the tick writes while a role runs: in progress, its PID recorded.
# A worker row is dated two minutes back unless a case asks for "now", so only
# the instant-exit case falls inside the 60-second usage-limit instant window.
stamp() {
  if [[ "${1:-past}" == now ]]; then date -u +%Y-%m-%dT%H:%M:%SZ
  else date -u -r "$(( $(date +%s) - 120 ))" +%Y-%m-%dT%H:%M:%SZ; fi
}
record_row() {
  local role="$1" pid="$2" started="${3:-past}"
  jq -n --arg stage "$stage" --arg field "${role}_pid" --argjson pid "$pid" \
    --arg started "$(stamp "$started")" '
    {current_stage:$stage, stages:[{id:$stage, status:"in_progress", started_at:$started, ($field):$pid}]}' >"$yaml"
  if [[ "$started" == none ]]; then yq -i 'del(.stages[0].started_at)' "$yaml"; fi
}

# Registration exactly as spawn-worker.sh makes it after recording the PID.
register() {
  local role="$1" pid="$2"
  "$root/scripts/register-agent.sh" "$repo" "$pid" "$role" codex "Fixture <fixture@local>" \
    "$card" "$repo/state/logs/$stage-$role.log" 60 "$repo" >/dev/null 2>&1 \
    || die "$case_name: register-agent refused $role $pid"
}

start_inert() {
  sleep 30 & inert_pid=$!
  inert+=("$inert_pid")
}

stop_inert() {
  kill "$inert_pid" 2>/dev/null || true
  wait "$inert_pid" 2>/dev/null || true
}

requested_within() {
  local tenths="$1" i
  for ((i = 0; i < tenths; i++)); do
    [[ -d "$queue/pending" ]] && return 0
    sleep 0.1
  done
  [[ -d "$queue/pending" ]]
}

queue_after_quiet() {
  sleep 3
  ls -A "$queue"
}

# Lifecycle of one registered role: no request while alive, then the request
# (or silence) after a real exit.
role_exits() {
  local role="$1" want="$2" label="$3" started="${4:-past}"
  start_inert
  record_row "$role" "$inert_pid" "$started"
  register "$role" "$inert_pid"
  sleep 0.5
  [[ ! -e "$queue/pending" ]] || die "$case_name: $label requested a scan while the process was alive"
  stop_inert
  if [[ "$want" == request ]]; then
    requested_within 100 || die "$case_name: $label exited without requesting a scan within 10 seconds"
  else
    [[ -z "$(queue_after_quiet)" ]] || die "$case_name: $label exit requested a scan"
  fi
}

case_worker_exit_requests() {
  fixture
  start_inert
  record_row worker "$inert_pid"
  jq -n --argjson until "$(( $(date +%s) + 3600 ))" \
    '{paused_until:$until, paused_reason:"fixture pause", halted:false}' >"$repo/state/budget.json"
  register worker "$inert_pid"
  cp "$yaml" "$scratch/$case_name/state.before"
  cp "$repo/state/budget.json" "$scratch/$case_name/budget.before"
  sleep 0.5
  [[ ! -e "$queue/pending" ]] || die "$case_name: requested a scan while the worker was alive"
  stop_inert
  requested_within 100 || die "$case_name: the recorded worker exited without requesting a scan within 10 seconds"
  [[ "$(ls -A "$queue")" == pending ]] || die "$case_name: the request directory holds more than one entry: $(ls -A "$queue" | tr '\n' ' ')"
  cmp -s "$yaml" "$scratch/$case_name/state.before" || die "$case_name: the observer changed stage state"
  cmp -s "$repo/state/budget.json" "$scratch/$case_name/budget.before" || die "$case_name: the observer changed the budget file"
}

case_already_exited() {
  fixture
  local pid
  sleep 0 & pid=$!
  wait "$pid" 2>/dev/null || true
  ! kill -0 "$pid" 2>/dev/null || die "$case_name: setup: the fixture process is still alive"
  record_row worker "$pid"
  register worker "$pid"
  requested_within 100 || die "$case_name: a worker that exited before registration did not request a scan"
}

case_rewrite_survives() {
  fixture
  start_inert
  record_row worker "$inert_pid"
  register worker "$inert_pid"
  sleep 0.5
  python3 - "$repo/state/active-agents/$inert_pid.json" <<'PY' || die "$case_name: setup: could not rewrite the registry entry"
import json, os, sys
path = sys.argv[1]
doc = json.load(open(path, encoding="utf-8"))
doc["transcript_path"] = "fixture-transcript.jsonl"
with open(path + ".tmp", "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2, sort_keys=True)
os.replace(path + ".tmp", path)
PY
  stop_inert
  requested_within 100 || die "$case_name: a registry metadata rewrite stopped the worker's exit request"
}

case_instant_exit_silent() {
  fixture
  role_exits worker silent "a worker exiting within 60 seconds of its start" now
}

# A fast worker that finished its stage is not a refusal: it still kicks.
case_instant_exit_with_envelope_requests() {
  fixture
  start_inert
  record_row worker "$inert_pid" now
  register worker "$inert_pid"
  mkdir -p "$repo/state/envelopes"
  printf '{"stage_id":"%s","status":"pass","deliverables":[],"notes":"fixture"}\n' "$stage" \
    >"$repo/state/envelopes/$stage.json"
  sleep 0.5
  stop_inert
  requested_within 100 || die "$case_name: a worker that wrote its envelope within 60 seconds of its start did not request a scan"
}

# Without a readable start time the exit is not known to be instant: it kicks.
case_no_started_at_requests() {
  fixture
  role_exits worker request "a worker whose stage row has no started_at" none
}

case_duplicate_coalesces() {
  fixture
  mkdir -m 0700 "$queue/pending"
  start_inert
  record_row worker "$inert_pid"
  register worker "$inert_pid"
  stop_inert
  [[ "$(queue_after_quiet)" == pending ]] || die "$case_name: requests did not coalesce: $(ls -A "$queue" | tr '\n' ' ')"
}

case_stale_silent() {
  fixture
  start_inert
  record_row worker "$inert_pid"
  register worker "$inert_pid"
  sleep 0.5
  yq -i 'del(.stages[0].worker_pid)' "$yaml"
  stop_inert
  [[ -z "$(queue_after_quiet)" ]] || die "$case_name: a worker no longer recorded in stage state requested a scan"
}

case_disabled_silent() {
  fixture
  printf 'enabled: false\nrepo_path: "%s"\n' "$repo" >"$subscriber"
  role_exits worker silent "a worker of a disabled subscriber"
}

case_no_request_dir() {
  fixture
  rmdir "$queue"
  start_inert
  record_row worker "$inert_pid"
  register worker "$inert_pid"
  stop_inert
  sleep 3
  [[ ! -e "$queue" ]] || die "$case_name: a timer-only controller gained a request directory"
}

case_spawn_path() {
  fixture
  local bin="$scratch/$case_name/bin" out="$scratch/$case_name/spawn.out" err="$scratch/$case_name/spawn.err"
  local spawned pipeline i
  mkdir -p "$bin"
  printf '#!/usr/bin/env bash\nsleep 25\n' >"$bin/op-fetch"
  chmod +x "$bin/op-fetch"
  jq -n --arg stage "$stage" --arg now "$(stamp past)" \
    '{current_stage:$stage, stages:[{id:$stage, status:"in_progress", started_at:$now}]}' >"$yaml"
  # A pipe, not a file: an observer that inherits the spawn's stdout would hold
  # the pipeline open, which is how a tick would be kept waiting.
  (
    export PATH="$bin:$PATH" AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_MODE=subscription
    export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 AUTOMETTA_CLAUDE_TRANSPORT=cli
    "$root/scripts/spawn-worker.sh" "$card" "$repo" "$repo" 2>"$err" | cat >"$out"
  ) </dev/null &
  pipeline=$!
  for ((i = 0; i < 180; i++)); do
    kill -0 "$pipeline" 2>/dev/null || break
    sleep 0.1
  done
  ! kill -0 "$pipeline" 2>/dev/null || die "$case_name: spawn-worker.sh did not return within 18 seconds of starting the worker"
  wait "$pipeline" || die "$case_name: spawn-worker.sh failed: $(tail -n 1 "$err")"
  spawned="$(tail -n 1 "$out")"
  [[ "$spawned" =~ ^[0-9]+$ ]] || die "$case_name: spawn-worker.sh printed no worker PID: $(tail -n 1 "$err")"
  inert+=("$spawned")
  [[ "$(yq -r '.stages[0].worker_pid' "$yaml")" == "$spawned" ]] || die "$case_name: setup: worker_pid was not recorded"
  kill -0 "$spawned" 2>/dev/null || die "$case_name: setup: the stub worker exited before the spawn returned"
  [[ ! -e "$queue/pending" ]] || die "$case_name: requested a scan while the spawned worker was alive"
  for ((i = 0; i < 300; i++)); do
    kill -0 "$spawned" 2>/dev/null || break
    sleep 0.1
  done
  ! kill -0 "$spawned" 2>/dev/null || die "$case_name: setup: the stub worker did not exit"
  requested_within 100 || die "$case_name: a worker started by spawn-worker.sh exited without requesting a scan within 10 seconds"
}

case_other_roles() {
  fixture
  local role
  for role in verifier fixer referee; do
    role_exits "$role" request "a $role" now
    rmdir "$queue/pending"
  done
  AUTOMETTA_PANEL_MEMBER=1 role_exits verifier silent "a panel member verifier"
  AUTOMETTA_DEFER_REPAIR_EXIT_WAKE=1 role_exits fixer silent "a deferred fixer registration"
}

case_docs() {
  python3 - "$root/docs/setup.md" <<'PY' || die "$case_name: docs/setup.md has no paragraph naming both the exit observer and the worker"
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
paragraphs = re.split(r"\n\s*\n", text)
sys.exit(0 if any("observer" in p and re.search(r"\bworker\b", p) for p in paragraphs) else 1)
PY
}

all_cases=(worker_exit_requests already_exited rewrite_survives instant_exit_silent
  instant_exit_with_envelope_requests no_started_at_requests duplicate_coalesces stale_silent
  disabled_silent no_request_dir spawn_path other_roles docs)
[[ "$(uname -s)" == Darwin ]] || fail 'setup: the macOS process-exit observer is required'
reasons=()
ran=0
for case_name in "${all_cases[@]}"; do
  [[ -z "$only" || "$only" == "$case_name" ]] || continue
  mkdir -p "$scratch/$case_name"
  set +e
  ( set -e; trap kill_inert EXIT; "case_$case_name" ) 2>"$scratch/$case_name.err"
  status=$?
  set -e
  ran=$((ran + 1))
  (( status == 0 )) || reasons+=("$(tail -n 1 "$scratch/$case_name.err")")
done
(( ran > 0 )) || fail "no such case: $only"
(( ${#reasons[@]} == 0 )) || fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
# AUTOMETTA-CONTRACT-END
echo 'PASS worker exit kicks a tick'
