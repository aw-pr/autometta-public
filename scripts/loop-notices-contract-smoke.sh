#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/341-loop-notices.md
export HOME="$tmp/user" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_ESCALATIONS="$tmp/controller/escalations"
export AUTOMETTA_NOTIFY=0 AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
mkdir -p "$HOME" "$AUTOMETTA_ESCALATIONS/pending"
python3 -IB - "$root" "$tmp" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import time

root, tmp = (Path(arg).resolve() for arg in sys.argv[1:])
sys.path.insert(0, str(root / "scripts/lib"))
import lifecycle_events as lifecycle
import wakeups

repo = tmp / "subscriber"
yaml = repo / "state/state.yaml"
yaml.parent.mkdir(parents=True)
stage = "203-loop-policy-docs"
run = "run-20261201-173905"
initial = dict(id=stage, run_id=run, status="in_progress", started_at="2026-12-01T08:35:00Z")
opened = "fix_loop_opened"
closed = "fix_loop_closed"
blocked = "stage_blocked"
errors = []
previous = {}

def check(condition, message):
    if not condition:
        errors.append(message)

def reset():
    yaml.write_text(json.dumps(dict(stages=[initial])))

def write(label, row, expected):
    global previous
    result = subprocess.run(["bash", "-c", '''
        source "$1/scripts/tick.sh"
        state_apply_json "$2" '.stages[0] = $row' --argjson row "$3"
        state_json "$2"
    ''', "driver", root, yaml, json.dumps(row)], check=True, stdout=subprocess.PIPE, text=True)
    actual = json.loads(result.stdout)["stages"][0]
    if any(actual.get(k) != v for k, v in row.items()):
        sys.exit(f"FAIL: 341-loop-notices: {label} state write missed target")
    rows = lifecycle.records([repo])
    current = {r["id"]: r for r in rows}
    new = [r for r in rows if r["id"] not in previous]
    kinds = sorted(r["kind"] for r in new)
    loop = actual.get("fix_loop", {})
    print(label, actual["status"], loop.get("state"), loop.get("reason"), kinds, flush=True)
    check(len(rows) == len(current) and previous.items() <= current.items(),
          f"{label} replaced or duplicated an earlier notice")
    check(kinds == sorted(expected), f"{label} expected {expected}, got {kinds}")
    check(not any(Path(os.environ["AUTOMETTA_ESCALATIONS"]).glob("pending/*")),
          f"{label} wrote an escalation")
    previous = current
    return new

def routine(events, kind, reason=""):
    matches = [r for r in events if r["kind"] == kind]
    if len(matches) != 1:
        return
    event = matches[0]
    check(event.get("stage") == stage and event.get("run_id") == run
          and event.get("repo") == str(repo) and event.get("evidence") == str(yaml)
          and bool(event.get("summary")) and not lifecycle.actionable(event)
          and not event.get("wake_action"), f"{kind} identity, evidence or classification")
    if reason:
        check(event.get("reason") == reason and reason in event.get("summary", ""),
              f"missing close reason {reason}")
    for family in ("claude", "codex"):
        now = time.time() + 20
        state = wakeups.initial()
        owner = dict(family=family, session="fixture", registered_at=now-300,
                     expires_at=now+600, last_sent=0, seen={})
        state.update(enabled=True, owners={str(repo): owner})
        def reserve(**overrides):
            return wakeups.reserve_next(state, [event], now, dict(wakeups.limits(), **overrides),
                                        False, lambda _: True)
        check(not reserve(routine_hourly_cap=0) and not state["attempts"] and not owner.get("pending"),
              f"{family} {kind} bypassed routine cap")
        jobs = reserve()
        pending = owner.get("pending") or {}
        message = pending.get("message", "")
        check(pending.get("class") == "routine" and kind in message and reason in message
              and stage in message and event["id"] in owner["seen"]
              and len(jobs) == int(family == "codex"), f"{family} {kind} routine reservation")
        owner.pop("pending", None)
        now += 150
        check(not reserve() and len(state["attempts"]) == 1 and not owner.get("pending"),
              f"{family} {kind} replayed after cooldown")

reset()
first = dict(state="open", opened_at="2026-12-01T08:37:47Z", rounds_limit=3,
             allowance_tokens=10000, spend_tokens=0, reason=None)
start = dict(initial, status="verifier_failed", fix_loop=first)
routine(write("open", start, [opened]), opened)
for status in ("stalled", "failed", "verifier_failed"):
    write("masked", dict(start, status=status, fixer_round=1), [])
verify = dict(initial, fixer_round=1, fix_loop=dict(first, spend_tokens=100))
write("reverify", verify, [])
passed = dict(verify, fix_loop=dict(verify["fix_loop"], state="closed", reason="passed"))
routine(write("pass", passed, [closed]), closed, "passed")
write("closed edit", dict(passed, verifier_attempts=2), [])
reset()
write("replay open", start, [])
write("replay verify", verify, [])
write("replay pass", passed, [])
second = dict(first, opened_at="2026-12-01T08:48:01Z")
routine(write("reopen", dict(start, fix_loop=second), [opened]), opened)
park = dict(start, fix_loop=dict(second, state="closed", spend_tokens=10000, reason="allowance"))
events = write("park", park, [closed, blocked])
routine(events, closed, "allowance")
check(any(r["kind"] == blocked and lifecycle.actionable(r) and r.get("wake_action")
          and r.get("stage") == stage for r in events), "park lost the blocked action")
# A neighbouring dispatch must not announce a loop already present at startup.
historic = dict(passed, id="101-historic")
yaml.write_text(json.dumps(dict(stages=[dict(initial, status="pending"), historic])))
write("neighbour", initial, [])
if errors:
    sys.exit("FAIL: 341-loop-notices: " + " | ".join(errors))
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 341-loop-notices'
