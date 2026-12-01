#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# register-agent.sh: write a per-agent liveness entry into
# state/active-agents/<pid>.json. Idempotent on the same pid.
#
# Args:
#   <repo_root> <pid> <role> <family> <identity> <card_path> <log_path> [<budget_seconds>] [<working_dir>]
#
# role:   worker | verifier
# family: codex | claude
#
# The ticker (scripts/agent-ticker.sh) and the heartbeat watchdog
# (scripts/heartbeat.sh) read these files.

if [[ $# -lt 7 || $# -gt 9 ]]; then
  printf 'usage: %s <repo_root> <pid> <role> <family> <identity> <card_path> <log_path> [<budget_seconds>] [<working_dir>]\n' \
    "$(basename "$0")" >&2
  exit 1
fi

repo_root="$1"
pid="$2"
role="$3"
family="$4"
identity="$5"
card_path="$6"
log_path="$7"
budget_seconds="${8:-0}"
working_dir="${9:-$repo_root}"
log_streams="${AUTOMETTA_LOG_STREAMS:-}"

if [[ ! "$pid" =~ ^[0-9]+$ ]]; then
  printf 'refusing to register non-numeric pid: %s\n' "$pid" >&2
  exit 1
fi

case "$role" in
  worker|verifier|fixer|referee|controller) ;;
  *) printf 'refusing unknown role: %s\n' "$role" >&2; exit 1 ;;
esac

active_dir="$repo_root/state/active-agents"
mkdir -p "$active_dir"

started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# A Codex plan without a session limit has nothing to stop one runaway
# dispatch but the weekly window. Stamp where that window stood at start and
# how far this run may move it (window_reserve.pace.run_cap_slots slot
# allowances); heartbeat.sh kills the run once it has. Empty when pace is off.
quota_start=""
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$family" == codex ]]; then
  quota_start="$(
    # shellcheck source=./quota-window.sh
    source "$script_dir/quota-window.sh" 2>/dev/null || exit 0
    AUTOMETTA_QUOTA_TICK_JSON=""
    verdict="$(quota_pace_reading codex 2>/dev/null)" || exit 0
    printf '%s' "$verdict" | jq -c --arg slots "$(quota_pace_mandate run_cap_slots 1)" '
      ($slots | tonumber? // 0) as $n
      | select(.used != null and .allowance != null and $n > 0)
      | {used, week_resets_at, run_cap_percent: ((.allowance * $n * 100 | round) / 100)}' 2>/dev/null
  )" || quota_start=""
fi
agent_id="${pid}-$(date +%s)"

tmp="$(mktemp "$active_dir/.register.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
python3 -B - "$tmp" "$pid" "$role" "$family" "$identity" "$card_path" "$log_path" \
  "$budget_seconds" "$started_at" "$agent_id" "$working_dir" "$log_streams" "$quota_start" "$script_dir" "$repo_root" "$active_dir/${pid}.json" <<'PY'
import json
import os
import subprocess
import sys
from uuid import uuid4

(out, pid, role, family, identity, card_path, log_path,
 budget_seconds, started_at, agent_id, working_dir, log_streams, quota_start,
 script_dir, repo_root, entry) = sys.argv[1:]

doc = {
    "agent_id": agent_id,
    "pid": int(pid),
    "role": role,
    "family": family,
    "identity": identity,
    "card_path": card_path,
    "log_path": log_path,
    "budget_seconds": int(budget_seconds),
    "started_at": started_at,
    "working_dir": working_dir,
}
if role == "referee":
    doc["ruling"] = os.environ.get("AUTOMETTA_REFEREE_RULING")
if log_streams == "1":
    doc["log_streams"] = True
if quota_start:
    doc["quota_start"] = json.loads(quota_start)
if role == "verifier":
    # Registry writers replace the file when adding usage or transcript data.
    doc["registration_id"] = uuid4().hex
try:
    import importlib.util
    spec = importlib.util.spec_from_file_location("subscription_usage", script_dir + "/lib/subscription-usage.py")
    usage = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(usage)
    usage.capture(doc, repo_root)
except Exception as exc:
    print(f"subscription observation unavailable: {exc}", file=sys.stderr)
with open(out, "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2, sort_keys=True)
    fh.write("\n")
os.replace(out, entry)
stage = os.path.splitext(os.path.basename(card_path))[0]
sys.path.insert(0, script_dir + "/lib")
if role in ("worker", "verifier"):
    try:
        from attempt_ledger import append
        event = role + "_started"
        append(repo_root, stage, dict(event=event, key=f"{event}:{doc['pid']}:{started_at}",
                                     identity=identity, family=family, pid=doc["pid"], started_at=started_at))
    except Exception as exc:
        print(f"attempt ledger: could not record {role} start for {stage}: {exc}", file=sys.stderr)
if role == "verifier" and sys.platform == "darwin" and os.environ.get("AUTOMETTA_PANEL_MEMBER") != "1":
    try:
        subprocess.Popen(
            [sys.executable, script_dir + "/lib/verifier_exit_wake.py", repo_root, entry, doc["registration_id"],
             pid, stage, budget_seconds],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            close_fds=True, start_new_session=True,
        )
    except OSError:
        pass
try:
    from lifecycle_events import agent_event
    agent_event(repo_root, doc)
except Exception:
    pass
PY
printf '%s\n' "$active_dir/${pid}.json"
