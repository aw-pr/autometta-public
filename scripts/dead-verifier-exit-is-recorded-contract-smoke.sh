#!/usr/bin/env bash
# Frozen contract for stage card 409. When a verifier's process ends and no
# report exists, the exit observer appends how it ended to the stage's attempt
# ledger, and the tick gives it in the log before it starts another.
#
# The verifier is a real process registered through register-agent.sh for an
# enabled subscriber, so the real observer watches it. The tick's own repo pass
# then finds it dead. The next spawn, the quota, network and budget gates and
# the state branch are stood in for.
#
# Usage: dead-verifier-exit-is-recorded-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/409-dead-verifier-exit-is-recorded.md
die() { printf '%s\n' "$1" >&2; exit 1; }
unset AUTOMETTA_PANEL_MEMBER AUTOMETTA_SILENCE_KILL_SECONDS AUTOMETTA_DRAIN_FILE PYTHONPATH
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
queue="$AUTOMETTA_HOME/tick-requests"
mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log" "$HOME" "$scratch/site"
mkdir -m 0700 "$queue"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { return 0; }
budget_gate_dispatch() { return 0; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }
stage=01-judged
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
# The spawn records that it happened, after whatever the tick has logged.
spawn_verifier_for_stage() { log 'fixture starts another verifier'; }

fixture() { # <name>: a stage whose worker has returned
  repo="$scratch/$1/repo" yaml="$scratch/$1/repo/state/state.yaml" card="$scratch/$1/repo/stage-cards/$stage.md"
  ledger="$repo/state/uat/$stage/attempts.jsonl" tick_log="$scratch/$1/tick.log"
  mkdir -p "$repo"/{stage-cards,state/{envelopes,verifiers,logs,active-agents,recent-agents}}
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  printf '/state\n' >"$repo/.gitignore"
  printf '# Stage card 01: fixture\n\n## Metadata\n\n- **Worker:** %s\n- **Verifier:** %s\n\n## Deliverables\n\n1. `output`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' "$sol" "$opus" >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  printf 'work\n' >"$(worktree_path_for_stage "$repo" "$stage")/output"
  printf '{"stage_id":"%s","status":"pass","deliverables":["output"],"notes":"fixture"}\n' "$stage" >"$repo/state/envelopes/$stage.json"
  local now; now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  jq -n --arg id "$stage" --arg w "$sol" --arg v "$opus" --arg base "$(git -C "$repo" rev-parse HEAD)" --arg now "$now" '
    {version:1,current_stage:$id,stages:[{id:$id,run_id:"run-fixture",worker:$w,verifier:$v,status:"in_progress",base_branch:"dev",
     dispatch_base_tip:$base,started_at:$now,worker_pid:null,verifier_started_at:$now,verifier_attempts:1}]}' >"$yaml"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:2000000000,tokens_spent:0,clock_tick_cap:1000,
    clock_ticks_used:0,wall_clock_cap_seconds:600000,wall_clock_elapsed_seconds:0,consecutive_failures:0,
    consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  printf 'reading the evidence index\n' >"$repo/state/logs/$stage-verifier.log"
  printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$AUTOMETTA_HOME/subscribers/fixture.yaml"
  rm -rf "$queue/pending"
}
# verifier <how it ends> <seconds before it does>: exit:N, kill:N or gone (it
# ends before it is registered).
verifier() {
  local how="$1" role="${3:-verifier}" release="$scratch/release.$RANDOM"
  bash -c 'for ((i = 0; i < 600; i++)); do [[ -e "$1" ]] && exit "$2"; sleep 0.1; done' _ "$release" "${how#exit:}" 2>/dev/null &
  pid=$!
  echo "$pid" >>"$scratch/pids"
  state_apply_json "$yaml" "(.stages[] | select(.id == \"$stage\")).${role}_pid = $pid"
  [[ "$how" != gone ]] || { kill "$pid"; wait "$pid" 2>/dev/null || true; }
  PATH="${observer_path:+$observer_path:}$PATH" "$root/scripts/register-agent.sh" "$repo" "$pid" "$role" claude "$opus" "$card" "$repo/state/logs/$stage-$role.log" 60 "$repo" >/dev/null 2>&1 ||
    die "setup: the $role was not registered"
  sleep "$2"
  case "$how" in
    exit:*) touch "$release" ;;
    kill:*) kill "-${how#kill:}" "$pid" ;;
  esac
  wait "$pid" 2>/dev/null || true
}
exits() { jq -cR 'fromjson? | select(.event == "verifier_exited")' "$ledger" 2>/dev/null || true; }
# The observer asks for a scan once it has seen the end.
observed() {
  local _
  for _ in $(seq 1 100); do [[ -d "$queue/pending" ]] && return 0; sleep 0.1; done
  die "setup: the observer asked for no scan"
}
fire() {
  local rc
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$tick_log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "the fire exited $rc: $(tail -n 1 "$tick_log")"
}
# The tick's account of the dead verifier, and that it stands before the spawn.
told() { # <text>
  local line
  line="$(sed -n '/fixture starts another verifier/q;p' "$tick_log" | grep -F "verifier $pid " | tail -n 1 || true)"
  grep -q 'fixture starts another verifier' "$tick_log" || die "the tick started no other verifier: $(tail -n 1 "$tick_log")"
  [[ "$line" == *"verifier $pid for $stage ended without a verdict: "*"$1"* ]] || die "before the next verifier the tick log does not say \"$1\" of verifier $pid: ${line:-nothing}"
  grep -Fq "state/logs/$stage-verifier.log" <<<"$line" || die "the line does not name the dead verifier's log"
}
# ended <how> <jq test> <text>: a loaded host can start the observer late, and
# it then sees no status. Give it longer before calling that a failure.
ended() {
  local settle
  for settle in 2 6 15; do
    fixture "ended-${1/:/-}-$settle"
    verifier "$1" "$settle"
    observed
    exits | jq -es "length == 1 and (.[0] | $2)" >/dev/null && break
    [[ "$settle" != 15 && -n "$(exits)" ]] || die "$1: the ledger records $(exits | grep . || echo nothing)"
  done
  exits | jq -es --argjson pid "$pid" --arg who "$opus" --slurpfile entry "$repo/state/active-agents/$pid.json" '
    .[0] | .pid == $pid and .identity == $who and .started_at == $entry[0].started_at' >/dev/null ||
    die "the event does not name the dispatch: $(exits)"
  fire
  told "$3"
}

case_status() { ended exit:7 '.exit_status == 7 and .signal == null' 'exit status 7'; }
case_signal() { ended kill:9 '.exit_status == null and .signal == 9' 'signal 9'; }
case_gone() {
  fixture gone
  verifier gone 0
  observed
  exits | jq -es 'length == 1 and .[0].exit_status == null and .[0].signal == null' >/dev/null ||
    die "an end nobody saw is recorded as $(exits | grep . || echo nothing)"
  fire
  told 'exit not observed'
}
# The timer's tick can reach the dead verifier first and clear its PID. The
# observer's second look at the state is held back until that has happened.
case_late() {
  fixture late
  local slow="$scratch/late" real _
  real="$(command -v yq)"
  mkdir "$slow/bin"
  printf '#!/usr/bin/env bash\nprintf x >>"%s/looks"\nif [[ "$(cat "%s/looks")" == xx* ]]; then\n  for ((i = 0; i < 300; i++)); do [[ -e "%s/release" ]] && break; sleep 0.1; done\nfi\nexec "%s" "$@"\n' \
    "$slow" "$slow" "$slow" "$real" >"$slow/bin/yq"
  chmod +x "$slow/bin/yq"
  observer_path="$slow/bin" verifier exit:7 6
  for _ in $(seq 1 100); do [[ "$(cat "$slow/looks" 2>/dev/null)" == xx* ]] && break; sleep 0.1; done
  fire
  told ''
  touch "$slow/release"
  for _ in $(seq 1 100); do [[ -n "$(exits)" ]] && break; sleep 0.1; done
  exits | jq -es 'length == 1 and .[0].exit_status == 7' >/dev/null || die "an end seen after the tick had moved on is recorded as $(exits | grep . || echo nothing)"
}
# No observer at all, as off macOS or in a repo that is not enabled.
case_unwatched() {
  fixture unwatched
  rm "$AUTOMETTA_HOME/subscribers/fixture.yaml"
  verifier exit:7 1
  fire
  told 'exit not observed'
}
# A kernel that will not give the status still gives the end.
case_status_refused() {
  cat >"$scratch/site/sitecustomize.py" <<'PY'
import select
if hasattr(select, "kqueue"):
    real = select.kqueue
    class Refusing:
        def __init__(self):
            self.queue = real()
        def control(self, changes, *rest):
            if any(change.fflags & 0x04000000 for change in changes or ()):
                raise PermissionError(1, "Operation not permitted")
            return self.queue.control(changes, *rest)
        def close(self):
            self.queue.close()
    select.kqueue = Refusing
PY
  export PYTHONPATH="$scratch/site"
  fixture status_refused
  verifier exit:7 2
  observed
  exits | jq -es 'length == 1 and .[0].exit_status == null and .[0].signal == null' >/dev/null ||
    die "without a status the ledger records $(exits | grep . || echo nothing)"
}
case_schema() {
  local python="" candidate
  for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
    if "$candidate" -c 'import jsonschema' >/dev/null 2>&1; then python="$candidate"; break; fi
  done
  [[ -n "$python" ]] || die "no python with jsonschema"
  fixture schema
  verifier exit:7 2
  observed
  [[ -n "$(exits)" ]] || die "nothing recorded"
  "$python" - "$root/schemas/attempt-ledger.json" "$ledger" <<'PY' || die "schemas/attempt-ledger.json does not fit the event"
import json, sys, jsonschema
check = jsonschema.Draft202012Validator(json.load(open(sys.argv[1])))
rows = [json.loads(line) for line in open(sys.argv[2])]
bad = [e.message for row in rows for e in check.iter_errors(row)]
row = next(r for r in rows if r["event"] == "verifier_exited")
for name in ("pid", "identity", "started_at", "exit_status", "signal"):
    if check.is_valid({k: v for k, v in row.items() if k != name}):
        bad.append(name + " is not required")
print("\n".join(bad), file=sys.stderr)
sys.exit(bool(bad))
PY
}
case_docs() {
  grep -Eq '^\| `verifier_exited` \|.*exit_status.*signal' "$root/docs/observability.md" ||
    die "docs/observability.md, Stage attempt ledger, has no row for verifier_exited"
}
# Controls: green on the base as well.
case_quiet() {
  # A verifier that left its report ended as it should.
  fixture reported
  printf '{"stage_id":"%s","overall":"PASS"}\n' "$stage" >"$repo/state/verifiers/$stage.json"
  verifier exit:0 2
  observed
  [[ -z "$(exits)" ]] || die "a verifier with a report is recorded as dead: $(exits)"
  # A ledger that cannot be written does not cost the scan request.
  fixture unwritable
  mkdir -p "$repo/state/uat"
  : >"$repo/state/uat/$stage"
  verifier exit:7 2
  observed
  # A worker's end is not a verifier's.
  fixture worker
  verifier exit:7 2 worker
  sleep 2
  [[ -z "$(exits)" ]] || die "a worker's end is recorded as a verifier's"
}

cases=(status signal gone late unwatched status_refused schema docs quiet)
failed=0 ran=0
for name in "${cases[@]}"; do
  [[ -z "$only" || "$only" == "$name" ]] || continue
  ran=1
  set +e
  ( set -e; "case_$name" ) >"$scratch/case.log" 2>&1
  code=$?
  set -e
  if (( code == 0 )); then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL: 409-dead-verifier-exit-is-recorded: %s: %s\n' "$name" "$(tail -n 1 "$scratch/case.log")" >&2
    failed=1
  fi
done
(( ran == 1 && failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: 409-dead-verifier-exit-is-recorded\n'
