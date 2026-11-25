#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/189-lesson-outcome-receipts.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
repo="$tmp/sample"
d="$repo/state/lesson-receipts"
mkdir -p "$d" "$tmp/controller"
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
out="$tmp/out"
"$root/bin/autometta" lessons outcomes "$repo" --id P-20261125-1234 --json >"$out"
jq -e 'sort_by(.attempt) | length==3 and
  (.[0] | .attempt==1 and .application=="applied" and .verdict=="FAIL") and
  (.[1] | .attempt==2 and .application=="unreported" and .verdict=="PASS") and
  (.[2] | .attempt==3 and .application=="unreported" and .verdict==null)' "$out" >/dev/null
"$root/bin/autometta" lessons outcomes "$repo" --id P-20261125-abcd --json | jq -e '.==[]' >/dev/null
# AUTOMETTA-CONTRACT-END
echo 'PASS: replay-safe application and outcome reporting'
