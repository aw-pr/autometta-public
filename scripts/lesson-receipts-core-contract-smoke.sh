#!/usr/bin/env bash
# Frozen contract test for stage card 192: lesson receipts for ordinary
# worker and verifier dispatches, with a verdict joined only to the exact
# worker dispatch the stage record names.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 192: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/192-lesson-receipts-core.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
mkdir -p "$tmp/controller"
receipts="$root/scripts/lesson-receipts.sh"
[ -x "$receipts" ] || fail "scripts/lesson-receipts.sh is missing or not executable"

# 1. The outcomes reader: one row per exposure, attempt order, no rewrite of
#    an earlier FAIL by a later PASS, unknown verdict stays null.
repo="$tmp/sample"
d="$repo/state/lesson-receipts"
mkdir -p "$d"
python3 - "$d" <<'PY'
import json,sys
from pathlib import Path
root=Path(sys.argv[1])
lesson='P-20261125-1234'
other='P-20261125-abcd'
base=dict(run_id='run-20261125-213000',stage_id='04-chart',role='worker',lesson_id=lesson)
def record(attempt,dispatch,event,**extra):
    return dict(base,attempt=attempt,dispatch_id=dispatch,event=event,**extra)
events=[
    record(1,'worker-a','shown'),record(1,'worker-a','shown'),
    record(1,'worker-a','applied'),record(1,'worker-a','applied'),
    record(1,'worker-a','outcome',verdict='FAIL',verifier_dispatch_id='verifier-a'),
    record(2,'worker-b','shown'),record(2,'worker-b','outcome',verdict='PASS',verifier_dispatch_id='verifier-b'),
    record(2,'worker-b','applied',lesson_id=other),
    record(3,'worker-c','shown')]
(root/'events.jsonl').write_text(''.join(json.dumps(e)+'\n' for e in events))
PY
"$root/bin/autometta" lessons outcomes "$repo" --id P-20261125-1234 --json >"$tmp/out" \
  || fail "autometta lessons outcomes exited non-zero"
jq -e 'sort_by(.attempt) | length==3 and
  (.[0] | .attempt==1 and .application=="applied" and .verdict=="FAIL") and
  (.[1] | .attempt==2 and .application=="unreported" and .verdict=="PASS") and
  (.[2] | .attempt==3 and .application=="unreported" and .verdict==null)' "$tmp/out" >/dev/null \
  || fail "outcomes rows for P-20261125-1234 are wrong"
"$root/bin/autometta" lessons outcomes "$repo" --id P-20261125-abcd --json | jq -e '.==[]' >/dev/null \
  || fail "an applied event for an unshown lesson created a row"

# 2. Binding. Worker pid 111 is dispatched and bound. A replacement, pid 222,
#    starts in the same second, and its stage record names it, but its
#    receipt and binding are never written. A verifier PASS consumed for the
#    replacement must not reach the earlier attempt's exposure.
lesson=P-20261126-b1d0
started=2026-11-26T10:00:00Z
write_state() { # repo worker_pid worker_dispatch_id verifier_started_at
  mkdir -p "$1/state"
  {
    printf 'current_stage: 05-bind\nstages:\n'
    printf '  - id: 05-bind\n    run_id: run-20261126-100000\n    status: in_progress\n'
    printf '    started_at: "%s"\n' "$started"
    printf '    worker_pid: %s\n' "$2"
    printf '    worker_dispatch_id: "%s"\n' "$3"
    if [ -n "$4" ]; then
      printf '    verifier_attempts: 1\n    verifier_started_at: "%s"\n' "$4"
    else
      printf '    verifier_attempts: 0\n'
    fi
  } >"$1/state/state.yaml"
}
run_binding_case() { # repo replacement(yes|no)
  local r="$1" current="worker:$started:111"
  write_state "$r" 111 "$current" ""
  printf -- '- %s: keep the fixture small.\n' "$lesson" | "$receipts" dispatch "$r" 05-bind worker --pid 111 \
    || fail "dispatch worker exited non-zero"
  "$receipts" bind-worker "$r" 05-bind 111 || fail "bind-worker exited non-zero"
  if [ "$2" = yes ]; then
    current="worker:$started:222"
  fi
  write_state "$r" null "$current" 2026-11-26T10:05:00Z
  printf -- '- %s: keep the fixture small.\n' "$lesson" | "$receipts" dispatch "$r" 05-bind verifier \
    || fail "dispatch verifier exited non-zero"
  printf '{"overall":"PASS","additional_findings":""}\n' >"$r/verdict.json"
  "$receipts" consume "$r" 05-bind "$r/verdict.json" || fail "consume exited non-zero"
  "$root/bin/autometta" lessons outcomes "$r" --id "$lesson" --json >"$r/rows.json" \
    || fail "outcomes after consume exited non-zero"
}

run_binding_case "$tmp/bound" no
jq -e --arg w "worker:$started:111" '
  length==2 and
  (map(select(.role=="worker" and .dispatch_id==$w and .verdict=="PASS")) | length)==1 and
  (map(select(.role=="verifier" and .verdict=="PASS")) | length)==1' "$tmp/bound/rows.json" >/dev/null \
  || fail "a recorded binding did not join the consumed PASS to its worker exposure"

run_binding_case "$tmp/replaced" yes
jq -e --arg w "worker:$started:111" '
  (map(select(.role=="worker" and .dispatch_id==$w)) | length)==1 and
  (map(select(.role=="worker" and .dispatch_id==$w and .verdict==null)) | length)==1 and
  (map(select(.role=="worker" and .verdict!=null)) | length)==0 and
  (map(select(.role=="verifier" and .verdict=="PASS")) | length)==1' "$tmp/replaced/rows.json" >/dev/null \
  || fail "a verdict for an unbound replacement reached the earlier same-second attempt"

# 3. Dry run writes nothing.
dry="$tmp/dry"
write_state "$dry" 333 "worker:$started:333" ""
printf -- '- %s: keep the fixture small.\n' "$lesson" | AUTOMETTA_DRY_RUN=1 "$receipts" dispatch "$dry" 05-bind worker --pid 333 \
  || fail "dry-run dispatch exited non-zero"
[ ! -s "$dry/state/lesson-receipts/events.jsonl" ] || fail "a dry-run dispatch wrote receipts"
# AUTOMETTA-CONTRACT-END
echo 'PASS: 192 lesson receipts core'
