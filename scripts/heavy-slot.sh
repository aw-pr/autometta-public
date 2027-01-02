#!/usr/bin/env bash
# heavy-slot.sh [--kind sweep|single] [--label TEXT] -- COMMAND ...
#
# Runs COMMAND while holding one of this machine's slots for heavy test runs.
# The slots live in the controller home, so every chat on the host queues in
# the same place, in order of arrival. card-test.sh, batch-baseline.sh and
# merged-checks.sh take a slot themselves; wrap a hand-run rehearsal in it.
# run-checks.sh keeps its own rule, one run per checkout, and takes no slot.
#
# Dispatched workers and verifiers never queue here. On a busy host a sweep
# waits while a verifier or referee is running in a subscribed repo. A controller home with
# no config.yaml is a fixture, not the shared queue: the command just runs.
#
# Controller config.yaml keys, each with an AUTOMETTA_<KEY> override:
#   heavy_slots_sweep (1), heavy_slots_single (1): 0 removes the limit
#   heavy_slot_wait_seconds (3600): then run without a slot, and say so
#   heavy_slot_verifier_wait_seconds (900): how long a sweep gives way
#   heavy_slot_busy_load (the number of cores): one-minute load above which it does
# AUTOMETTA_HEAVY_SLOT=off skips the queue for one call.
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -B "$script_dir/lib/heavy_slot.py" "$@"
