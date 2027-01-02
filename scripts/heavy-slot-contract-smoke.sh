#!/usr/bin/env bash
# heavy-slot-contract-smoke.sh: heavy test runs from every chat on the host
# queue in one place. No auth, no network, no token spend.
#
# The defect this pins: five card authors proved at once on 31 December 2026,
# the one-minute load passed 400 on twelve cores, smokes that pass alone went
# red, and a sound candidate failed verification. Three batches in a row had
# written their own slot script, each used by that batch alone.
#
# AUTOMETTA-CONTRACT-NONE reason=made in chat on the operator's word of 31 December 2026, with no stage card
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
slot="$script_dir/heavy-slot.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/heavy-slot-smoke.XXXXXX")"
pids=()
cleanup() {
  local pid
  for pid in ${pids[@]+"${pids[@]}"}; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$work"
}
trap cleanup EXIT

failed=0
check() {
  if [[ "$2" == ok ]]; then printf '  PASS: %s\n' "$1" >&2
  else printf '  FAIL: %s (%s)\n' "$1" "${3:-}" >&2; failed=1; fi
}

unset AUTOMETTA_HEAVY_SLOT_HELD AUTOMETTA_HEAVY_SLOT PHAT_CONTROLLER_HOME
export AUTOMETTA_HOME="$work/home"
export AUTOMETTA_HEAVY_SLOT_POLL_SECONDS=0.1
mkdir -p "$AUTOMETTA_HOME"

# uninitialised: a home init-host has not set up is not the shared queue.
out="$("$slot" -- bash -c 'printf "%s" "${AUTOMETTA_HEAVY_SLOT_HELD:-unset}"')"
[[ -z "$(ls -A "$AUTOMETTA_HOME")" && "$out" == none ]] && r=ok || r=no
check "uninitialised: a controller home with no config.yaml is left untouched, and the command is told not to queue" "$r" "$out $(ls -A "$AUTOMETTA_HOME")"
out="$(bash "$script_dir/card-test.sh" 2>&1)" && code=0 || code=$?
[[ "$code" == 2 && "$out" == *usage:* ]] && r=ok || r=no
check "uninitialised: a runner that takes a slot itself still starts" "$r" "code=$code"
printf 'version: 1\n' >"$AUTOMETTA_HOME/config.yaml"

# A command that records when it holds the floor and keeps it until told to
# let go, so no case depends on how fast the host is.
cat >"$work/hold" <<'HOLD'
#!/usr/bin/env bash
printf 'start %s\n' "$1" >>"$2"
while [[ -n "${3:-}" && ! -e "$3" ]]; do sleep 0.05; done
printf 'end %s\n' "$1" >>"$2"
HOLD
chmod +x "$work/hold"
tickets="$AUTOMETTA_HOME/heavy-slots/tickets"
# until COMMAND...: wait, for at most a minute, until COMMAND succeeds.
until_true() {
  local tries=0
  until "$@" >/dev/null 2>&1; do
    tries=$((tries + 1)); (( tries < 1200 )) || return 1; sleep 0.05
  done
}
queued() { [[ "$(find "$tickets" -type f 2>/dev/null | wc -l | tr -d ' ')" == "$1" ]]; }

# passes_through: exit status, output and the held marker reach the command.
# shellcheck disable=SC2016  # the inner shell expands it
out="$("$slot" -- bash -c 'printf "%s" "$AUTOMETTA_HEAVY_SLOT_HELD"; exit 7' 2>"$work/err")" && code=0 || code=$?
[[ "$code" == 7 && "$out" == single ]] && r=ok || r=no
check "passes_through: the command's status and output come back, and it is told it holds a slot" "$r" "code=$code out=$out"
[[ ! -s "$work/err" ]] && r=ok || r=no
check "quiet: an immediate run prints nothing of its own" "$r" "$(cat "$work/err")"

# one_at_a_time: two single runs never overlap, and they run in order of arrival.
log="$work/order"
"$slot" -- "$work/hold" a "$log" "$work/go-a" 2>/dev/null & pids+=($!)
until_true grep -q '^start a' "$log"
"$slot" -- "$work/hold" b "$log" 2>/dev/null & pids+=($!)
until_true queued 1
"$slot" -- "$work/hold" c "$log" 2>/dev/null & pids+=($!)
until_true queued 2
[[ "$(tr '\n' ' ' <"$log")" == "start a " ]] && r=ok || r=no
check "one_at_a_time: a second and a third single run wait while the first holds the slot" "$r" "$(tr '\n' ' ' <"$log")"
touch "$work/go-a"
wait "${pids[@]}"; pids=()
[[ "$(tr '\n' ' ' <"$log")" == "start a end a start b end b start c end c " ]] && r=ok || r=no
check "one_at_a_time: waiting runs go in their order of arrival, one at a time" "$r" "$(tr '\n' ' ' <"$log")"

# kinds: a sweep and a single run have separate slots.
log="$work/kinds"
"$slot" --kind sweep -- "$work/hold" sweep "$log" "$work/go-sweep" & pids+=($!)
until_true grep -q '^start sweep' "$log"
"$slot" --kind single -- "$work/hold" single "$log"
[[ "$(tr '\n' ' ' <"$log")" == "start sweep start single end single " ]] && r=ok || r=no
check "kinds: a single run does not wait for a sweep" "$r" "$(tr '\n' ' ' <"$log")"
touch "$work/go-sweep"
wait "${pids[@]}"; pids=()

# nested: a run inside a slot never waits for its own slot, with or without the marker.
start=$SECONDS
AUTOMETTA_HEAVY_SLOT_WAIT_SECONDS=60 "$slot" -- "$slot" -- env -u AUTOMETTA_HEAVY_SLOT_HELD "$slot" -- true
(( SECONDS - start < 30 )) && r=ok || r=no
check "nested: a command inside a slot does not queue behind itself" "$r" "$((SECONDS - start)) s"

# off: one call can skip the queue; zero slots removes the limit.
log="$work/off"
"$slot" -- "$work/hold" held "$log" "$work/go-held" & pids+=($!)
until_true grep -q '^start held' "$log"
AUTOMETTA_HEAVY_SLOT=off "$slot" -- "$work/hold" off "$log"
AUTOMETTA_HEAVY_SLOTS_SINGLE=0 "$slot" -- "$work/hold" zero "$log"
[[ "$(tr '\n' ' ' <"$log")" == "start held start off end off start zero end zero " ]] && r=ok || r=no
check "off: AUTOMETTA_HEAVY_SLOT=off and a limit of zero run while the slot is held" "$r" "$(tr '\n' ' ' <"$log")"

# wait_limit: after the limit the run goes ahead and says it has no slot.
AUTOMETTA_HEAVY_SLOT_WAIT_SECONDS=1 "$slot" -- "$work/hold" late "$log" 2>"$work/err"
grep -q 'running without one' "$work/err" && grep -q '^end late' "$log" && ! grep -q '^end held' "$log" && r=ok || r=no
check "wait_limit: a run that waited the limit goes ahead and says so" "$r" "$(cat "$work/err")"

# dispatched: a command started by a registered agent is let straight through.
repo="$work/sub"
mkdir -p "$repo/state/active-agents" "$AUTOMETTA_HOME/subscribers"
printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/sub.yaml"
cat >"$work/agent" <<AGENT
#!/usr/bin/env bash
printf '{"pid": %s, "role": "worker"}\n' "\$\$" >"$repo/state/active-agents/agent.json"
AUTOMETTA_HEAVY_SLOT_WAIT_SECONDS=60 "$slot" -- "$work/hold" dispatched "$log"
AGENT
chmod +x "$work/agent"
"$work/agent" 2>"$work/err"
grep -q '^end dispatched' "$log" && ! grep -q '^end held' "$log" && [[ ! -s "$work/err" ]] && r=ok || r=no
check "dispatched: a worker's own command does not queue behind preparation" "$r" "$(cat "$work/err")"
rm -f "$repo/state/active-agents/agent.json"
touch "$work/go-held"
wait "${pids[@]}"; pids=()

# released_on_death: a killed holder does not block the next run.
"$slot" -- "$work/hold" doomed "$log" "$work/never" 2>/dev/null & holder=$!
until_true grep -q '^start doomed' "$log"
{ kill -9 "$holder"; wait "$holder"; } 2>/dev/null || true
touch "$work/never"
AUTOMETTA_HEAVY_SLOT_WAIT_SECONDS=60 "$slot" -- "$work/hold" after "$log" 2>"$work/err"
grep -q '^end after' "$log" && ! grep -q 'running without one' "$work/err" && r=ok || r=no
check "released_on_death: a holder killed outright frees its slot" "$r" "$(cat "$work/err")"

# gives_way: a sweep waits for a running verifier; a single run does not.
"$work/hold" judge "$work/judge-log" "$work/go-judge" & judge=$!; pids+=("$judge")
printf '{"pid": %s, "role": "verifier"}\n' "$judge" >"$repo/state/active-agents/$judge.json"
log="$work/judge"
AUTOMETTA_HEAVY_SLOT_BUSY_LOAD=0 "$slot" --kind single -- "$work/hold" single "$log"
grep -q '^end single' "$log" && r=ok || r=no
check "gives_way: a single run starts while a verifier is running" "$r"
AUTOMETTA_HEAVY_SLOT_BUSY_LOAD=100000 "$slot" --kind sweep -- "$work/hold" quiet "$log" 2>"$work/err"
grep -q '^end quiet' "$log" && [[ ! -s "$work/err" ]] && r=ok || r=no
check "gives_way: on a quiet host a sweep starts beside a verifier" "$r" "$(cat "$work/err")"
AUTOMETTA_HEAVY_SLOT_BUSY_LOAD=0 "$slot" --kind sweep -- "$work/hold" sweep "$log" 2>"$work/err" & pids+=($!)
until_true grep -q 'a verifier in sub is running on a busy host' "$work/err" && ! grep -q '^start sweep' "$log" && r=ok || r=no
check "gives_way: on a busy host a sweep waits, and names the verifier it waits for" "$r" "$(cat "$work/err")"
touch "$work/go-judge"
wait "${pids[@]}"; pids=()
grep -q '^end sweep' "$log" && r=ok || r=no
check "gives_way: the sweep runs once the verifier has gone" "$r"

# no_home: a seat that cannot write the controller home still runs.
mkdir -p "$work/locked"; printf 'version: 1\n' >"$work/locked/config.yaml"; chmod 500 "$work/locked"
out="$(AUTOMETTA_HOME="$work/locked" "$slot" -- printf ran)" || true
chmod 700 "$work/locked"
[[ "$out" == ran ]] && r=ok || r=no
check "no_home: without a writable controller home the command runs" "$r" "$out"

# history: each queued run leaves its wait and run time apart.
history="$AUTOMETTA_HOME/heavy-slots/history.jsonl"
python3 - "$history" <<'PY' && r=ok || r=no
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1])]
assert rows, "no history"
assert all({"at", "kind", "label", "waited_s", "ran_s", "exit", "without_slot"} <= row.keys() for row in rows)
assert any(row["label"] == "hold" and row["waited_s"] >= 0.1 for row in rows), "no waited run recorded"
assert any(row["without_slot"] for row in rows), "the run past its limit is not marked"
PY
check "history: wait and run seconds are recorded apart for each run" "$r"

# wired: the heavy runners take a slot themselves, so a chat needs no wrapper.
for pair in card-test.sh:single batch-baseline.sh:sweep merged-checks.sh:sweep; do
  runner="${pair%%:*}"
  grep -q "heavy-slot.sh\" --kind ${pair##*:} " "$script_dir/$runner" && r=ok || r=no
  check "wired: $runner takes a ${pair##*:} slot" "$r"
done
"$slot" --kind sweep -- "$work/hold" busy "$log" "$work/go-busy" & pids+=($!)
until_true grep -q '^start busy' "$log"
out="$(AUTOMETTA_HEAVY_SLOT_WAIT_SECONDS=60 bash "$script_dir/merged-checks.sh" --help 2>&1)" && ! grep -q '^end busy' "$log" && r=ok || r=no
check "wired: asking a runner for help does not wait for a slot" "$r" "$out"
touch "$work/go-busy"
wait "${pids[@]}"; pids=()

if [[ "$failed" != 0 ]]; then echo "FAIL: heavy-slot contract" >&2; exit 1; fi
echo "PASS: heavy-slot contract" >&2
