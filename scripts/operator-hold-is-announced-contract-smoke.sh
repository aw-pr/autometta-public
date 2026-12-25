#!/usr/bin/env bash
# Frozen contract for stage card 449. A chat attending a repo is told when a
# person changes the operator hold, and once per hold when it refuses a start.
#
# The verbs run through `autometta`. Tick fires use the real
# _process_repo_locked with stand-in spawns; no agent starts.
#
# Usage: operator-hold-is-announced-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 449-operator-hold-is-announced: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/449-operator-hold-is-announced.md
export HOME="$scratch/user" AUTOMETTA_ROOT="$root" GIT_CEILING_DIRECTORIES="$scratch"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
export AUTOMETTA_WAKEUPS=0 AUTOMETTA_NOTIFY=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
unset AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP
mkdir -p "$HOME"
die() { printf '%s\n' "$1" >&2; exit 1; }
want() { [[ "$2" == "$3" ]] || die "$1: got [$2], want [$3]"; }

driver="$scratch/driver.sh"
cat >"$driver" <<'DRIVER'
#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# shellcheck source=/dev/null
source "$HOLD_ROOT/scripts/tick.sh"
set -euo pipefail
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
quota_write_repo_state() { return 0; }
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
  jq -n --arg id "$id" '{stage_id:$id,overall:"PASS",headline:("fixture " + $id),criteria:[]}' \
    >"$2/state/verifiers/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)) |= (.verifier_pid = ($pid | tonumber)
    | .verifier_artefact = ("state/verifiers/" + $id + ".json"))' --arg id "$id" --arg pid "$(dead_pid)"
}
case "$1" in
  fire) _process_repo_locked "$2" "" ;;
  fixer-gate)
    source "$HOLD_ROOT/scripts/phat-controller.sh" --tick-repair-library
    set -euo pipefail
    quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
    network_preflight_ok() { return 0; }
    pc_fixer_dispatch_gate "$2" "$2/state/state.yaml" "$3" ;;
  pause) budget_pause_until "$2" "$3" "quota reserve: fixture" ;;
esac
DRIVER

setup() {
  local base="$scratch/$1" id
  export AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home" AI_QUOTA_DIR="$base/quota"
  export AUTOMETTA_ESCALATIONS="$base/escalations" HOLD_MARKS="$base/marks" HOLD_ROOT="$root" TMPDIR="$base/tmp"
  repo="$base/repo"
  mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log" "$AI_QUOTA_DIR" "$HOLD_MARKS" "$TMPDIR" \
    "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  : >"$HOLD_MARKS/workers"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  for id in 01-first 02-second; do
    {
      printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
      printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>' \
        '- **Worker:** Claude Fixture <claude-fixture@local>' '- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>' '- **Dispatch:** serial'
      printf '\n## Deliverables\n\n1. `%s.txt`: the fixture line.\n\n## Acceptance criteria\n\n1. `%s.txt` exists.\n' "$id" "$id"
      printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
    } >"$repo/stage-cards/$id.md"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":1000}' \
    >"$repo/state/state.yaml"
  jq -n --arg day "$(date -u +%F)" '{version:1, token_cap_total:100000000, tokens_spent:0, lifetime_tokens_spent:0,
      clock_tick_cap:1000, clock_ticks_used:0,
      idle_ticks_used:0, consecutive_failure_cap:3, consecutive_failures:0, halted:false, window_started_at:$day}' \
    >"$repo/state/budget.json"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/fixture.yaml"
  if [[ "${2:-}" != no-stages ]]; then
    for id in 01-first 02-second; do
      "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >/dev/null 2>&1 || die "setup: $1: $id refused"
    done
  fi
}
fire() { bash "$driver" fire "$repo" >>"$HOLD_MARKS/tick.log" 2>&1 || die "setup: the tick failed: $(tail -n 3 "$HOLD_MARKS/tick.log")"; }
hold() { "$root/bin/autometta" hold "$repo" "$@" >/dev/null || die "setup: hold $* failed"; }
release() { "$root/bin/autometta" release "$repo" >/dev/null || die "setup: release failed"; }
b() { jq -r "$1" "$repo/state/budget.json"; }
edit() { jq "$1" "$repo/state/budget.json" >"$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"; }
st() { yq -o=json '.' "$repo/state/state.yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
workers() { paste -sd' ' - <"$HOLD_MARKS/workers"; }
iso_in() { date -u -r "$(( $(date -u +%s) + $1 ))" +%Y-%m-%dT%H:%M:%SZ; }
# notices <kind> <jq filter over the array of them, oldest first>
notices() {
  python3 -B -c 'import json, sys
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
from lifecycle_events import records
print(json.dumps([r for r in records([sys.argv[2]]) if r["kind"] == sys.argv[3]]))' "$root" "$repo" "$1" | jq -r "$2"
}
changed() { notices operator_hold_changed "${1:-length}"; }
refused() { notices operator_hold_refused "${1:-length}"; }

# released_says <label> <text>: some release notice says what was released.
released_says() {
  changed 'map(select(.state == "released") | .summary)[]' | grep -Fq "$2" || die "$1: the notice does not say what was released"
}

# Each step below names the state it leaves and how many notices there are by then.
case_by_hand() {
  local soon later held
  setup by-hand no-stages
  hold
  want "a hold placed by hand" "$(changed '[length, .[-1].state] | join(" ")')" "1 held"
  held="$(b .operator_hold.held_at)"
  changed '.[-1].summary' | grep -Fq "$held" || die "the notice does not say when the hold took effect"
  want "where the notice points" "$(changed '.[-1] | [.repo, .evidence, .stage, (.wake_action | tostring)] | join(" ")')" "$repo $repo/state/budget.json  false"
  hold
  hold --at "$(iso_in 3600)"
  hold --on-next-pause
  want "a hold on a held repo changes nothing" "$(changed)" 1
  release
  want "a release" "$(changed '[length, (map(.state) | sort | join(","))] | join(" ")')" "2 held,released"
  released_says "a release of a hold in force" "$held"
  release
  want "a release with no hold" "$(changed)" 2
  soon="$(iso_in 3600)" later="$(iso_in 7200)"
  hold --at "$soon"
  want "a cutoff" "$(changed 'map(select(.state == "scheduled") | .at) | join(" ")')" "$soon"
  changed 'map(select(.state == "scheduled"))[0].summary' | grep -Fq "$soon" || die "the notice does not give the cutoff"
  hold --at "$soon"
  want "the same cutoff again" "$(changed)" 3
  hold --at "$later"
  want "a later cutoff" "$(changed 'map(select(.state == "scheduled") | .at) | sort | join(" ")')" "$soon $later"
  hold --on-next-pause
  want "an armed hold" "$(changed '[length, (map(select(.state == "armed")) | length)] | join(" ")')" "5 1"
  hold --on-next-pause
  want "an armed hold armed again" "$(changed)" 5
  changed 'map(select(.state == "armed"))[0].summary' | grep -Fq 'next pause' || die "the notice does not say that an armed hold waits for the next pause"
  release
  want "a release of an armed hold" "$(changed 'map(select(.state == "released")) | length')" 2
  released_says "a release of an armed hold" 'next pause'
  hold --at "$soon"
  release
  released_says "a release of a cutoff" "$soon"
  # Changes within one second are separate changes.
  for _ in 1 2 3; do hold; release; done
  want "holds and releases in quick succession" "$(changed)" 14
  "$root/bin/autometta" caps "$repo" --ticks 900 >/dev/null
  "$root/bin/autometta" schedule "$repo" --at "$later" >/dev/null
  "$root/bin/autometta" hold "$repo" --at yesterday >/dev/null 2>&1 || true
  want "verbs that leave the hold alone" "$(changed)" 14
  want "no start was refused" "$(refused)" 0
}
# The tick puts an armed hold or a cutoff into force. No person changed it then.
case_by_tick() {
  setup by-tick no-stages
  hold --on-next-pause
  bash "$driver" pause "$repo" "$(( $(date -u +%s) + 3600 ))" >/dev/null 2>&1
  want "setup: the pause applied the hold" "$(b '.operator_hold | .state + " " + .cause')" "held pause"
  want "an armed hold applied at a pause" "$(changed)" 1
  setup by-tick-cutoff no-stages
  hold --at "$(iso_in 3600)"
  edit ".operator_hold.at = \"$(iso_in -60)\""
  fire
  want "setup: the tick applied the cutoff" "$(b '.operator_hold | .state + " " + .cause')" "held cutoff"
  want "a cutoff applied by the tick" "$(changed)" 1
}
case_refused() {
  local held idle
  setup refused
  hold
  held="$(b .operator_hold.held_at)"
  idle="$(b '.idle_ticks_used // 0')"
  fire
  want "the first refused start" "$(refused 'map([.stage, .held_at, .run_id] | join(" ")) | join("|")')" "01-first $held $(st 01-first .run_id)"
  refused '.[0].summary' | grep -F 01-first | grep -Fq "$held" || die "the notice does not name the stage and the time of the hold"
  want "where the notice points" "$(refused '.[0] | [.evidence, (.wake_action | tostring)] | join(" ")')" "$repo/state/budget.json false"
  fire; fire
  want "later refusals under the same hold" "$(refused)" 1
  # Event files are collected after seven days and a hold can outlast them.
  rm "$AUTOMETTA_HOME"/lifecycle-events/*.json
  fire
  want "a refusal after the event files were collected" "$(refused)" 0
  want "held fires count as idle and start nothing" "$(b '.idle_ticks_used // 0') $(workers)" "$(( idle + 4 )) "
  release
  hold
  fire; fire
  want "a new hold" "$(refused)" 1
  release
  hold
  fire
  want "another hold beside the last one's event file" "$(refused)" 2
  release
  fire
  want "the release lets the start through" "$(workers) $(refused)" "01-first 2"
}
# The other starts a hold refuses share the notice.
case_other_starts() {
  local cutoff
  setup successor
  fire
  hold
  fire; fire; fire
  want "setup: the held stage landed" "$(st 01-first .status) $(workers)" "completed 01-first"
  want "a successor refused as its head lands" "$(refused 'map(.stage) | join(" ")')" 02-second
  setup fixer
  hold
  if bash "$driver" fixer-gate "$repo" 02-second >/dev/null 2>&1; then die "setup: the hold admitted a fixer"; fi
  want "a refused fixer" "$(refused 'map(.stage) | join(" ")')" 02-second
  fire
  want "a worker refused after the fixer" "$(refused)" 1
  setup cutoff
  hold --at "$(iso_in 3600)"
  cutoff="$(iso_in -60)"
  edit ".operator_hold.at = \"$cutoff\""
  fire; fire
  want "a start refused after a cutoff" "$(refused 'map([.stage, .held_at] | join(" ")) | join("|")')" "01-first $cutoff"
}
# Notices are advisory: a store that cannot be written changes nothing else. A
# change that could not be announced is lost; a refusal is announced later.
break_store() { rm -rf "$AUTOMETTA_HOME/lifecycle-events"; : >"$AUTOMETTA_HOME/lifecycle-events"; }
# silent <label> <printed> <state left> <verb arguments...>
silent() {
  local label="$1" expected="$2" left="$3" verb="$4" printed
  shift 4
  printed="$("$root/bin/autometta" "$verb" "$repo" "$@" 2>&1)" || die "$label failed because its notice could not be written"
  want "what $label prints" "$printed" "$expected"
  want "the state $label leaves" "$(b '.operator_hold.state // "released"')" "$left"
}
case_store_unavailable() {
  local printed soon
  setup store
  break_store
  printed="$("$root/bin/autometta" hold "$repo" 2>&1)" || die "hold failed because its notice could not be written"
  want "what hold prints" "$printed" "operator hold: held since $(b .operator_hold.held_at)"
  fire
  want "the refusal stands" "$(workers) $(st 01-first .status)" " pending"
  rm "$AUTOMETTA_HOME/lifecycle-events"
  fire; fire
  want "the refusal is announced once the store is back" "$(refused 'map(.stage) | join(" ")')" 01-first
  want "a change that could not be announced" "$(changed)" 0
  break_store
  silent "a release" "released operator hold: held since $(b .operator_hold.held_at)" released release
  soon="$(iso_in 3600)"
  silent "a cutoff" "operator hold: cutoff at $soon" scheduled hold --at "$soon"
  silent "a release of a cutoff" "released operator hold: cutoff at $soon" released release
  silent "an armed hold" "operator hold: armed for the next pause" armed hold --on-next-pause
  rm "$AUTOMETTA_HOME/lifecycle-events"
  hold --on-next-pause
  want "a command that changes nothing does not make up for a lost notice" "$(changed)" 0
  break_store
  silent "a release of an armed hold" "released operator hold: armed for the next pause" released release
  rm "$AUTOMETTA_HOME/lifecycle-events"
  release
  fire
  want "changes that could not be announced" "$(changed) $(workers)" "0 01-first"
  hold
  want "the next change once the store is back" "$(changed 'map(.state) | join(" ")')" held
}
case_wake() {
  setup wake
  hold
  fire
  python3 -IB - "$root" "$repo" <<'PY' || die "a hold notice does not reach an idle chat through the routine share"
import sys, time
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import lifecycle_events as lifecycle
import wakeups
repo = sys.argv[2]
for kind in ("operator_hold_changed", "operator_hold_refused"):
    event, = [r for r in lifecycle.records([repo]) if r["kind"] == kind]
    assert not lifecycle.actionable(event), kind
    for family in ("claude", "codex"):
        now = time.time() + 20
        state = wakeups.initial()
        owner = dict(family=family, session="fixture", registered_at=now - 300, expires_at=now + 600, last_sent=0, seen={})
        state.update(enabled=True, owners={repo: owner})
        def reserve(**overrides):
            return wakeups.reserve_next(state, [event], now, dict(wakeups.limits(), **overrides), False, lambda _: True)
        assert not reserve(routine_hourly_cap=0) and not owner.get("pending"), kind + " bypassed the routine cap"
        reserve()
        pending = owner.get("pending") or {}
        assert pending.get("class") == "routine" and kind in pending.get("message", ""), kind + " was not reserved"
PY
}
# valid_hold <label>: the hold as recorded satisfies the schema's own rules for it.
# Written out here because not every seat's python3 has the jsonschema module.
valid_hold() {
  python3 -IB - "$root/schemas/budget.json" "$repo/state/budget.json" >"$scratch/schema.out" 2>&1 <<'PY' || die "$1: $(tail -n 1 "$scratch/schema.out")"
import json, re, sys
schema, budget = (json.load(open(p)) for p in sys.argv[1:])
types = dict(object=dict, array=list, string=str, boolean=bool, null=type(None))
notes = {"description", "title", "$comment", "format", "default", "examples"}
def is_type(value, name):
    if name in ("integer", "number"):
        return isinstance(value, (int, float) if name == "number" else int) and not isinstance(value, bool)
    return isinstance(value, types[name])
def problem(value, rule, at):
    for key, want in rule.items():
        bad = None
        if key in notes: continue
        if key == "$ref":
            target = schema
            for part in want.removeprefix("#/").split("/"): target = target[part]
            bad = problem(value, target, at)
        elif key == "type": bad = not any(is_type(value, n) for n in ([want] if isinstance(want, str) else want))
        elif key == "enum": bad = value not in want
        elif key == "const": bad = value != want
        elif key == "pattern": bad = isinstance(value, str) and not re.search(want, value)
        elif key == "minLength": bad = isinstance(value, str) and len(value) < want
        elif key == "minimum": bad = is_type(value, "number") and value < want
        elif key in ("anyOf", "oneOf"):
            fits = sum(problem(value, r, at) is None for r in want)
            bad = fits != 1 if key == "oneOf" else fits == 0
        elif key == "allOf": bad = next((p for r in want if (p := problem(value, r, at))), None)
        elif key == "required": bad = isinstance(value, dict) and [k for k in want if k not in value]
        elif key == "properties":
            bad = isinstance(value, dict) and next((p for k, r in want.items() if k in value and (p := problem(value[k], r, at + "." + k))), None)
        elif key == "additionalProperties":
            assert want is False, "additionalProperties"
            bad = isinstance(value, dict) and [k for k in value if k not in rule.get("properties", {})]
        else: sys.exit(f"{at}: this check does not know the schema keyword {key}")
        if bad: return bad if isinstance(bad, str) else f"{at} breaks {key}: {value!r}"
rule = schema["properties"]["operator_hold"]
for name, field in rule["properties"].items():
    if not set(field) & {"type", "enum", "const", "$ref", "anyOf", "oneOf", "allOf"}: sys.exit(f"operator_hold.{name} has no declared type")
assert rule["additionalProperties"] is False, "operator_hold admits undeclared fields"
unknown = [k for k in budget if k not in schema["properties"]]
if unknown: sys.exit(f"the budget file has fields the schema does not know: {unknown}")
found = problem(budget["operator_hold"], rule, "operator_hold")
if found: sys.exit(found)
PY
}
case_schema() {
  setup schema
  hold --at "$(iso_in 3600)"
  valid_hold "a cutoff"
  hold --on-next-pause
  valid_hold "an armed hold"
  release
  hold
  valid_hold "a hold that has refused nothing"
  fire
  want "setup: the start was refused and announced" "$(refused)" 1
  valid_hold "a hold whose refusal was announced"
}
# told <label> <text> <word...>: one sentence has every word and names both notices.
told() {
  python3 -IB - "$@" <<'PY' || die "tick-loop.md does not name the two notices $1"
import re, sys
_, _, text, *words = sys.argv
words += ["operator_hold_changed", "operator_hold_refused"]
sys.exit(not any(all(w in s for w in words) for s in re.split(r"(?<=[.:])\s+", text)))
PY
}
case_docs() {
  local notices wakeups
  notices="$(sed -n '/^### Lifecycle notices/,/^### Bounded native idle wake-ups/p' "$root/docs/tick-loop.md")"
  [[ "$notices" == *operator_hold_changed* && "$notices" == *operator_hold_refused* ]] || die "tick-loop.md does not list the two notices under Lifecycle notices"
  wakeups="$(sed -n '/^### Bounded native idle wake-ups/,/^## /p' "$root/docs/tick-loop.md")"
  told "among the events that qualify for a wake-up" "$wakeups" qualify
  told "among those that use routine capacity" "$wakeups" routine capacity
}
all_cases=(by_hand by_tick refused other_starts store_unavailable wake schema docs)
selected=("$@")
(( $# )) || selected=("${all_cases[@]}")
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.stdout" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 449-operator-hold-is-announced: %s case(s)\n' "${#selected[@]}"
