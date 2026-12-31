"""Read-only fleet picture: one row per subscriber and a list of signals.

Signals are observations, never actions: a chat decides what, if anything,
follows. The digest covers only the signals that wait for someone, so two
readings with the same digest need no second look. A signal that resolves
itself (a pause, a session window at its line, a dispatch between two ticks)
or reports past activity is listed and left out of the digest.
"""

import argparse
from bisect import bisect_right
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import time

from wakeups import read_held_routine, limits as wake_limits, run_slots
from repair_activity import activity_text, current_view

SCRIPTS = Path(__file__).resolve().parents[1]
# Allow for start-up and sequential reads: 45 seconds for Claude, 15 for Codex and 2 for its server to stop.
QUOTA_READER_TIMEOUT_SECONDS = 90
BLOCKED = {"verifier_failed", "failed", "stalled"}


def env_seconds(name, default):
    value = os.environ.get(name, "")
    return int(value) if value.isdigit() else default


LEASE_WARN = env_seconds("FLEET_WATCH_LEASE_WARN_SECONDS", 2 * 3600)
ESCALATION_WAIT = env_seconds("FLEET_WATCH_ESCALATION_WAIT_SECONDS", 30 * 60)
PENDING_WAKE_WAIT = env_seconds("FLEET_WATCH_PENDING_WAKE_SECONDS", 15 * 60)
TICK_STALE = env_seconds("FLEET_WATCH_TICK_STALE_SECONDS", 15 * 60)
QUOTA_STALE = env_seconds("FLEET_WATCH_QUOTA_STALE_SECONDS", 15 * 60)
DRAIN_WARN = env_seconds("FLEET_WATCH_DRAIN_WARN_SECONDS", 2 * 3600)
PARKED_WAIT = env_seconds("FLEET_WATCH_PARKED_SECONDS", 3600)
QUESTION_WAIT = env_seconds("FLEET_WATCH_QUESTION_SECONDS", 300)
FLEET_OWNER_SILENCE = 60 * 60
HELD_CALL_WAIT = 15 * 60
CAP_WARN_PERCENT = 85
SESSION_WINDOWS_SHOWN = 4
QUOTA_LINE = re.compile(r"^(\S+Z) quota claude: 5-hour ([0-9.]+)% used, resets (\S+?Z)")
HOLD_LINE = re.compile(r"^(\S+Z) .*held in \d+% reserve on 5-hour")
LIMIT_LINE = re.compile(r"^(\S+Z) .*was refused by the provider, not failed")


def controller_home():
    for name in ("AUTOMETTA_HOME", "PHAT_CONTROLLER_HOME"):
        if os.environ.get(name):
            return Path(os.environ[name])
    return Path.home() / ".autometta"


def read_json(path):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError, RecursionError):
        return None


def run(argv, *, timeout=60, **kwargs):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, check=False, **kwargs)
    except (OSError, subprocess.TimeoutExpired):
        return None


def flat_yaml(path):
    """The registry and escalation front matter are flat `key: value` files."""
    fields = {}
    try:
        lines = Path(path).read_text().splitlines()
    except OSError:
        return fields
    for line in lines:
        key, sep, value = line.partition(":")
        if sep and key and not key.startswith((" ", "#", "-")):
            fields.setdefault(key.strip(), value.strip().strip("\"'"))
    return fields


def epoch(stamp):
    try:
        if isinstance(stamp, bool) or not isinstance(stamp, (int, float, str)):
            return None
        if isinstance(stamp, str):
            stamp.encode("utf-8")
            seconds = datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp()
        else:
            seconds = float(stamp)
        datetime.fromtimestamp(seconds, timezone.utc)
        return seconds
    except (ValueError, OverflowError, OSError):
        return None


def blocked_since(stage):
    for field in ("blocked_at", "verifier_started_at", "started_at"):
        at = epoch(stage.get(field))
        if at is not None:
            return at
    return None


def iso_time(seconds):
    return datetime.fromtimestamp(seconds, timezone.utc).isoformat().replace("+00:00", "Z")


def span(seconds):
    seconds = max(0, int(seconds))
    if seconds >= 48 * 3600:
        return f"{seconds // 86400}d"
    if seconds >= 3600:
        return f"{seconds // 3600}h{seconds % 3600 // 60:02d}m"
    return f"{seconds // 60}m"


def count(number):
    for size, unit in ((10 ** 9, "B"), (10 ** 6, "M"), (10 ** 3, "k")):
        if number >= size:
            return f"{number / size:.3g}{unit}"
    return str(number)


def subscribers(home):
    enabled, disabled = [], set()
    for path in sorted((home / "subscribers").glob("*.yaml*")):
        if path.name.startswith("template.yaml"):
            continue
        fields = flat_yaml(path)
        repo = fields.get("repo_path", "")
        if not repo:
            continue
        if path.suffix == ".yaml" and fields.get("enabled") == "true":
            enabled.append((path.stem, repo, int(fields.get("weight") or 9999)))
        else:
            disabled.add(os.path.realpath(repo))
    enabled.sort(key=lambda entry: (entry[2], entry[0]))
    return [(name, repo) for name, repo, _ in enabled], disabled


def stages(repo):
    done = run(["yq", "-o=json", ".stages // []", str(Path(repo) / "state" / "state.yaml")])
    try:
        return json.loads(done.stdout) if done and done.returncode == 0 else None
    except ValueError:
        return None


def effective_token_cap(repo):
    done = run(["bash", "-c", 'source "$1/budget.sh" && budget_effective_token_cap "$2" --read-only',
                "_", str(SCRIPTS), repo])
    value = done.stdout.strip() if done else ""
    return int(value) if value.isdigit() else None


def escalations(home):
    pending = Path(os.environ.get("AUTOMETTA_ESCALATIONS") or home / "escalations") / "pending"
    found = []
    for path in sorted(pending.glob("*.md")):
        fields = flat_yaml(path)
        if fields.get("kind") in ("fleet-unwatched", "review-due"):
            continue
        found.append(dict(id=path.stem, repo=os.path.realpath(fields.get("repo", "")),
                          stage=fields.get("stage"), kind=fields.get("kind"),
                          created=epoch(fields.get("created", "")) or path.stat().st_mtime))
    return found


def quota(path):
    if path:
        return read_json(path)
    done = run([sys.executable, str(SCRIPTS / "quota-window.py"), "all"], timeout=QUOTA_READER_TIMEOUT_SECONDS)
    try:
        return json.loads(done.stdout) if done and done.returncode == 0 else None
    except ValueError:
        return None


def admit_percent(home):
    """The session line new cards stop at: 100 less the mandate's reserve."""
    mandate = os.environ.get("AUTOMETTA_CONTROLLER_MANDATE") or home / "phat-controller-mandate.yaml"
    done = run(["yq", "-r", ".window_reserve.percent // 10", str(mandate)])
    value = done.stdout.strip() if done and done.returncode == 0 else ""
    return 100 - int(value) if value.isdigit() and 0 <= int(value) < 100 else 90


def recent_tick_logs(home):
    logs = []
    try:
        paths = list((home / "log").glob("tick-*.log"))
    except OSError:
        return logs
    for path in paths:
        try:
            info = path.stat()
            if stat.S_ISREG(info.st_mode):
                logs.append((info.st_mtime, path))
        except OSError:
            continue
    return sorted(logs)[-3:]


def tick_gaps(timestamps, now):
    times = sorted(timestamps)
    return [dict(start=iso_time(start), end=iso_time(end), seconds=int(end - start))
            for start, end in zip(times, times[1:])
            if end - start >= TICK_STALE and now - 86400 <= end <= now]


def session_windows(logs, now, admit):
    """Recent Claude session windows and gaps in the tick's own log lines."""
    windows, readings, holds, exits = {}, [], [], []
    timestamps = set()
    for _, path in logs:
        try:
            lines = path.read_text(errors="replace").splitlines()
        except OSError:
            continue
        for line in lines:
            fields = line.split(maxsplit=1)
            at = epoch(fields[0]) if fields and "T" in fields[0] else None
            if at is not None:
                timestamps.add(at)
            found = QUOTA_LINE.match(line)
            if found:
                reset = epoch(found.group(3))
                if at is None or reset is None:
                    continue
                # Readings of one window can differ by a second or two in the reset they name.
                key = round(reset / 600) * 600
                try:
                    used = float(found.group(2))
                except ValueError:
                    continue
                if not math.isfinite(used):
                    continue
                window = windows.setdefault(key, dict(resets_at=reset, peak=used, over_since=None, last_at=at))
                window["peak"] = max(window["peak"], used)
                window["last_at"] = max(window["last_at"], at)
                readings.append((at, key))
                if used >= admit and window["over_since"] is None:
                    window["over_since"] = at
                continue
            for pattern, bucket in ((HOLD_LINE, holds), (LIMIT_LINE, exits)):
                found = pattern.match(line)
                if found and at is not None:
                    bucket.append(at)
    # An event belongs to the window the latest reading before it named: after an early reset the
    # nominal five hours of two windows overlap.
    readings.sort()
    times = [at for at, _ in readings]

    def tally(events, key):
        return sum(1 for at in events if bisect_right(times, at) and readings[bisect_right(times, at) - 1][1] == key)

    shown = []
    for key in sorted(windows)[-SESSION_WINDOWS_SHOWN:]:
        window = windows[key]
        end = window["resets_at"]
        # Measured to the last reading that named this window, so one reset early is not counted to its nominal end.
        over = None if window["over_since"] is None else int(window["last_at"] - window["over_since"])
        shown.append(dict(resets_at=datetime.fromtimestamp(end, timezone.utc).strftime("%Y-%m-%dT%H:%MZ"),
                          current=end > now, peak=window["peak"], seconds_at_or_over_line=over,
                          holds=tally(holds, key), limit_exits=tally(exits, key)))
    return shown, tick_gaps(timestamps, now)


def hold_view(hold, now):
    if not isinstance(hold, dict):
        return None
    state = hold.get("state")
    if state == "armed":
        return dict(state=state, text="armed for the next pause")
    if state == "scheduled":
        cutoff = hold.get("at")
        at = epoch(cutoff) if isinstance(cutoff, str) else None
        if at is None:
            return None
        if at <= now:
            return dict(state="held", text=f"held since {cutoff}")
        return dict(state=state, text=f"cutoff at {cutoff}")
    if state == "held":
        since = hold.get("held_at")
        if isinstance(since, str) and epoch(since) is not None:
            return dict(state=state, text=f"held since {since}")
    return None


def transcript_tail(session):
    if not isinstance(session, str) or not session or Path(session).name != session:
        return b""
    config = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    projects = Path(os.environ.get("AUTOMETTA_CLAUDE_PROJECTS_DIR") or config / "projects")
    try:
        for project in sorted(projects.iterdir()):
            path = project / (session + ".jsonl")
            if path.is_file():
                with path.open("rb") as stream:
                    size = stream.seek(0, os.SEEK_END)
                    stream.seek(max(0, size - 1024 ** 2))
                    return stream.read(1024 ** 2)
    except (OSError, ValueError):
        pass
    return b""


def transcript_rows(session):
    for line in transcript_tail(session).splitlines():
        try:
            entry = json.loads(line)
        except (ValueError, RecursionError):
            continue
        if isinstance(entry, dict) and not entry.get("isSidechain"):
            yield entry


def last_turn(rows):
    dated_turns = (epoch(entry.get("timestamp")) for entry in rows
                   if entry.get("type") in ("user", "assistant") and isinstance(entry.get("message"), dict))
    return max((at for at in dated_turns if at is not None), default=None)


def held_call(rows, now):
    latest = next((entry["message"] for entry in reversed(rows)
                   if entry.get("type") == "assistant" and isinstance(entry.get("message"), dict)), None)
    if latest is None:
        return None
    message_id = latest.get("id")
    calls, started, answered = {}, set(), set()
    for entry in rows:
        if entry.get("type") == "call-started":
            tool_id = entry.get("toolUseId")
            if isinstance(tool_id, str):
                started.add(tool_id)
        message = entry.get("message")
        if not isinstance(message, dict) or not isinstance(message.get("content"), list):
            continue
        latest_assistant = entry.get("type") == "assistant" and (
            message is latest or (isinstance(message_id, str) and message.get("id") == message_id))
        for block in message["content"]:
            if not isinstance(block, dict):
                continue
            kind = block.get("type")
            if entry.get("type") == "user" and kind == "tool_result":
                tool_id = block.get("tool_use_id")
                if isinstance(tool_id, str):
                    answered.add(tool_id)
            elif latest_assistant and kind == "tool_use":
                tool_id = block.get("id")
                if isinstance(tool_id, str):
                    calls[tool_id] = (epoch(entry.get("timestamp")), block.get("name"))

    outstanding = calls.keys() - answered
    if outstanding & started:
        return None
    candidates = (call for tool_id, call in calls.items()
                  if tool_id in outstanding and call[0] is not None and now - call[0] >= HELD_CALL_WAIT
                  and isinstance(call[1], str) and call[1] and call[1] != "AskUserQuestion")
    return min(candidates, key=lambda call: call[0], default=None)


def report_held_call(view, call, now, signal):
    if call is not None:
        at, tool = call
        tool = tool.encode("utf-8", errors="replace").decode("utf-8")
        view["held_call"] = dict(tool=tool, seconds=int(now - at))
        signal("chat-held-at-prompt", f"{tool} since {iso_time(math.floor(at))}, probably a permission prompt")


def open_question(rows, now):
    questions_open = {}
    answered = set()
    message_id = None
    for entry in rows:
        message = entry.get("message")
        if not isinstance(message, dict):
            continue
        assistant = entry.get("type") == "assistant"
        current_id = message.get("id")
        if assistant and isinstance(current_id, str) and current_id != message_id:
            questions_open.clear()
            message_id = current_id
        content = message.get("content")
        if not isinstance(content, list):
            continue
        for block in content:
            if not isinstance(block, dict):
                continue
            if block.get("type") == "tool_result":
                answered_id = block.get("tool_use_id")
                if isinstance(answered_id, str):
                    answered.add(answered_id)
                    questions_open.pop(answered_id, None)
            if (not assistant or block.get("type") != "tool_use"
                    or block.get("name") != "AskUserQuestion"):
                continue
            tool_id = block.get("id")
            if not isinstance(current_id, str) or not isinstance(tool_id, str) or tool_id in answered:
                continue
            questions_open.pop(tool_id, None)
            details = block.get("input")
            questions = details.get("questions") if isinstance(details, dict) else None
            at = epoch(entry.get("timestamp"))
            if at is None:
                continue
            if not isinstance(questions, list) or not questions or not isinstance(questions[0], dict):
                continue
            first = questions[0].get("question")
            if not isinstance(first, str):
                continue
            text = " ".join(first.split())[:200]
            text = text.encode("utf-8", errors="replace").decode("utf-8")
            if len(questions) > 1:
                text += f" (+{len(questions) - 1} more)"
            questions_open[tool_id] = dict(text=text, seconds=int(now - at))
    if questions_open:
        question = next(reversed(questions_open.values()))
        if question["seconds"] >= QUESTION_WAIT:
            return question
    return None


def owner_view(owner, now):
    if not owner:
        return dict(state="none")
    left = (owner.get("expires_at") or 0) - now
    if owner.get("closed") or left <= 0:
        return dict(state="lapsed", family=owner.get("family"))
    pending = owner.get("pending") or {}
    since = pending.get("created_at")
    return dict(state="live", family=owner.get("family"), lease_seconds=int(left),
                error=bool(owner.get("error")),
                pending_seconds=int(now - since) if isinstance(since, (int, float)) else None,
                pending=bool(pending))


def repair_view(repo, stage, now):
    try:
        activity = current_view(repo, stage, now)
        if activity and "owner" in activity:
            if not isinstance(activity["owner"], str) or any(
                    epoch(activity[field]) is None for field in ("started_at", "updated_at", "expires_at")):
                raise ValueError("unreadable repair claim")
            activity["owner"].encode("utf-8")
        return activity
    except (ValueError, OverflowError, RecursionError, AttributeError):
        return dict(phase="unknown", label="Repair ownership unreadable")


def settled_escalation(item, stage):
    integration = stage.get("integration")
    if stage.get("status") != "completed" or (isinstance(integration, dict) and integration.get("state") == "awaiting"):
        return False
    completed = epoch(stage.get("completed_at"))
    return completed is not None and completed >= item["created"]


def pause_subject(budget):
    reason = budget.get("paused_reason")
    if not isinstance(reason, str) or not reason.strip():
        return "reason not recorded"
    if reason.startswith("quota reserve: "):
        return "quota reserve"
    if reason == "scheduled start" or reason.startswith("scheduled start: "):
        return "scheduled start"
    windows = budget.get("pause_windows")
    if isinstance(windows, list) and any(isinstance(window, dict) and window.get("reason") == reason
                                         for window in windows):
        return "provider limit"
    return "unrecognised reason"


def repo_row(name, repo, wake_owners, pending_escalations, now, signals, chat_status=None):
    def signal(kind, subject="", watch=True):
        signals.append(dict(scope=name, signal=kind, subject=str(subject), watch=watch))

    row = dict(name=name, repo=repo)
    listed = stages(repo)
    readable = listed is not None
    if not readable:
        signal("state-unreadable")
        listed = []
    by_status = {}
    by_id = {}
    for stage in listed:
        by_status.setdefault(stage.get("status"), []).append(stage.get("id"))
        by_id[stage.get("id")] = stage
    repairs = {}
    for stage in listed:
        activity = repair_view(Path(repo), stage, now)
        if activity:
            repairs[stage["id"]] = dict(status=stage["status"], **activity)
            if activity["phase"] == "unattended":
                signal("repair-unattended", stage["id"])
            elif activity["phase"] == "unknown":
                signal("repair-ownership-unreadable", stage["id"])
    row["repair_activity"] = repairs
    row["in_flight"] = by_status.get("in_progress", [])
    row["pending"] = len(by_status.get("pending", []))
    row["blocked"] = sum(len(by_status.get(status, [])) for status in BLOCKED)
    active = Path(repo) / "state" / "active-agents"
    row["agents"] = len(list(active.glob("*.json"))) if active.is_dir() else 0
    if row["in_flight"] and not row["agents"]:
        signal("in-flight-without-agent", row["in_flight"][0], watch=False)

    budget = read_json(Path(repo) / "state" / "budget.json")
    if not isinstance(budget, dict):
        budget = {}
    row["halted"] = (budget.get("halt_reason") or "unknown") if budget.get("halted") else None
    if budget.get("halted"):
        signal("halted", budget.get("halt_reason") or "unknown")
    paused_until = budget.get("paused_until")
    row["paused_seconds"] = None
    if isinstance(paused_until, (int, float)) and paused_until > now:
        row["paused_seconds"] = int(paused_until - now)
        row["paused_reason"] = budget.get("paused_reason")
        signal("paused", pause_subject(budget), watch=False)
    hold = hold_view(budget.get("operator_hold"), now)
    row["hold"] = hold
    if hold:
        signal("operator-hold", hold["text"], watch=hold["state"] == "held")
    fails, fail_cap = budget.get("consecutive_failures") or 0, budget.get("consecutive_failure_cap") or 0
    row["failures"] = f"{fails}/{fail_cap}"
    if fail_cap and not budget.get("halted") and fails == fail_cap - 1:
        signal("one-failure-from-halt")
    spent, cap = budget.get("tokens_spent") or 0, effective_token_cap(repo)
    row["tokens_spent"], row["token_cap"] = spent, cap
    if cap and not budget.get("halted") and spent * 100 >= cap * CAP_WARN_PERCENT:
        signal("token-cap-near")
    ticks, tick_cap = budget.get("clock_ticks_used") or 0, budget.get("clock_tick_cap") or 0
    row["ticks"] = f"{ticks}/{tick_cap}"
    if tick_cap and not budget.get("halted") and ticks * 100 >= tick_cap * CAP_WARN_PERCENT:
        signal("tick-cap-near")

    heartbeat = read_json(Path(repo) / "state" / "heartbeat.json") or {}
    for entry in heartbeat.get("entries") or []:
        for flag in entry.get("flags") or []:
            signal("agent-flagged", flag, watch=False)

    waiting = []
    row["settled_escalations"] = []
    for item in pending_escalations:
        if item["repo"] != os.path.realpath(repo):
            continue
        stage = by_id.get(item.get("stage"), {}) if item.get("stage") else {}
        if settled_escalation(item, stage):
            row["settled_escalations"].append(item["id"])
        else:
            waiting.append(item)
    row["escalations"] = len(waiting)
    row["oldest_escalation_seconds"] = int(now - min(item["created"] for item in waiting)) if waiting else None
    for item in waiting:
        stage = by_id.get(item.get("stage"), {})
        repair = repairs.get(item.get("stage"), {})
        since = blocked_since(stage)
        claimed = (repair.get("phase") in ("investigating", "fixing") and stage.get("status") == item.get("kind")
                   and since is not None and item["created"] >= int(since))
        if not claimed and now - item["created"] >= ESCALATION_WAIT:
            signal("escalation-waiting", item["id"])

    waiting_stages = {item.get("stage") for item in waiting}
    row["parked"] = []
    for stage in listed:
        stage_id = stage.get("id")
        if stage.get("status") not in BLOCKED or stage_id in repairs or stage_id in waiting_stages:
            continue
        fix_loop = stage.get("fix_loop")
        if isinstance(fix_loop, dict) and fix_loop.get("state") == "open":
            continue
        since = blocked_since(stage)
        seconds = None if since is None else int(now - since)
        if seconds is None or seconds >= PARKED_WAIT:
            row["parked"].append(dict(stage=stage_id, seconds=seconds))
            signal("stage-parked", stage_id)

    registered_owner = wake_owners.get(repo) or wake_owners.get(os.path.realpath(repo))
    owner = owner_view(registered_owner, now)
    row["owner"] = owner
    registered_runs = run_slots(wake_owners, os.path.realpath(repo))
    run_owners = {}
    for run_id, registered in registered_runs.items():
        view = owner_view(registered, now)
        if view["state"] == "live":
            run_owners[run_id] = view
    row["run_owners"] = run_owners
    has_work = bool(row["in_flight"] or row["pending"] or row["blocked"] or waiting)
    if readable and not has_work:
        signal("queue-empty")
    uncovered = has_work
    if registered_runs:
        work_runs = {stage.get("run_id") for stage in listed if stage.get("status") in ("in_progress", "pending")}
        latest_run = listed[-1].get("run_id") if listed else None
        work_runs.update(by_id.get(item["stage"], {}).get("run_id") if item.get("stage") else latest_run
                         for item in waiting)
        uncovered = any(run_id not in run_owners for run_id in work_runs)
    if owner["state"] != "live" and uncovered:
        signal("no-live-owner")
    if chat_status is None:
        chat_status = {}
    views = [("", registered_owner, owner)] + [
        (run_id, registered_runs[run_id], view) for run_id, view in run_owners.items()]
    for subject, registered, view in views:
        if view["state"] != "live":
            continue
        if view["lease_seconds"] < LEASE_WARN:
            signal("lease-ending", subject)
        if view["error"]:
            signal("delivery-latched", subject)
        elif (view["pending_seconds"] or 0) >= PENDING_WAKE_WAIT:
            signal("wake-unclaimed", subject)
        if view["family"] == "claude" and has_work:
            session = registered.get("session")
            if not isinstance(session, str):
                continue
            if session not in chat_status:
                rows = list(transcript_rows(session))
                question = open_question(rows, now)
                chat_status[session] = (question, held_call(rows, now))
                if question:
                    signal("chat-waiting-on-operator", question["text"])
            question, call = chat_status[session]
            if question:
                view["question"] = question
            report_held_call(view, call, now, signal)
    return row


def scope_name(scope, repos):
    names = {}
    for row in repos:
        names.setdefault(os.path.realpath(row["repo"]), row["name"])
    return names.get(scope, names.get(scope.rpartition("#")[0], Path(scope).name))


def fleet_picture(args):
    home = controller_home()
    now = float(args.now) if args.now else time.time()
    signals = []

    def signal(kind, subject="", watch=True):
        signals.append(dict(scope="fleet", signal=kind, subject=str(subject), watch=watch))

    enabled, disabled = subscribers(home)
    pending_escalations = escalations(home)
    wakes = read_json(home / "wakeups" / "state.json") or {}
    wake_owners = wakes.get("owners") or {}
    # Preserve per-repo question signals on fleets without run slots.
    chat_status = {} if any(run_slots(wake_owners, os.path.realpath(repo)) for _, repo in enabled) else None
    rows = [repo_row(name, repo, wake_owners, pending_escalations, now, signals, chat_status)
            for name, repo in enabled]

    known = {os.path.realpath(repo) for _, repo in enabled}
    for item in pending_escalations:
        if item["repo"] not in known:
            signal("escalation-outside-enabled-repos" if item["repo"] not in disabled
                   else "escalation-on-disabled-repo", item["id"])

    registered_fleet_owner = wake_owners.get("fleet")
    fleet_owner = owner_view(registered_fleet_owner, now)
    if fleet_owner["state"] != "live":
        signal("fleet-owner-missing")
    else:
        if fleet_owner["lease_seconds"] < LEASE_WARN:
            signal("fleet-lease-ending")
        fleet_owner["last_turn_seconds"] = None
        if fleet_owner["family"] == "claude":
            transcript = list(transcript_rows(registered_fleet_owner.get("session")))
            at = last_turn(transcript)
            if at is not None:
                age = now - at
                fleet_owner["last_turn_seconds"] = int(age)
                if age > FLEET_OWNER_SILENCE:
                    signal("fleet-owner-silent", f"last turn {iso_time(math.floor(at))}")
            report_held_call(fleet_owner, held_call(transcript, now), now, signal)
    if wakes and not wakes.get("enabled"):
        signal("wakeups-disabled")
    attempts = [a for a in wakes.get("attempts") or [] if now - (a.get("at") or 0) < 86400]
    hour = [a for a in attempts if now - a["at"] < 3600]
    wake_use = dict(hour=len(hour), day=len(attempts),
                    routine_hour=sum(a.get("class") != "action" for a in hour),
                    routine_day=sum(a.get("class") != "action" for a in attempts))
    wake_use["limits"] = wake_limits()
    wake_use["held_routine"] = read_held_routine(wakes, now, [repo for _, repo in enabled])
    for held in wake_use["held_routine"] or []:
        if held["action_waiting"]:
            signals.append(dict(scope=scope_name(held["scope"], rows), signal="routine-wake-held",
                                subject=held["session"], watch=True))
    if (wake_use["day"] * 6 >= wake_use["limits"]["daily_cap"] * 5
            or wake_use["hour"] * 5 >= wake_use["limits"]["hourly_cap"] * 4):
        signal("wake-allowance-low", watch=False)

    logs = recent_tick_logs(home)
    tick_age = int(now - logs[-1][0]) if logs else None
    if tick_age is None or tick_age >= TICK_STALE:
        signal("tick-stale")

    drain = read_json(home / "drain.json")
    drain_left = int(drain["expires_at"] - now) if drain and isinstance(drain.get("expires_at"), (int, float)) else None
    if drain_left is not None and 0 < drain_left < DRAIN_WARN:
        signal("drain-ending")

    admit = admit_percent(home)
    sessions, gaps = session_windows(logs, now, admit)
    if gaps:
        total = sum(gap["seconds"] for gap in gaps)
        signal("tick-gap", f"{span(total)} across {len(gaps)} gaps, last ended {gaps[-1]['end']}", watch=False)
    reading = quota(args.quota_json)
    windows = []
    if not reading:
        signal("quota-unreadable")
    for family, entry in sorted(((reading or {}).get("families") or {}).items()):
        fetched = epoch(entry.get("fetched_at") or "")
        age = int(now - fetched) if fetched else None
        if entry.get("status") != "known" or age is None or age >= QUOTA_STALE:
            signal("quota-reading-stale", family)
        for window in entry.get("windows") or []:
            used = window.get("utilization")
            windows.append(dict(family=family, key=window.get("key"), used=used,
                                resets_at=window.get("resets_at"), age_seconds=age))
            if isinstance(used, (int, float)) and used >= admit:
                # A session window comes back within hours; a weekly or model window does not.
                signal("quota-exhausted" if used >= 100 else "quota-above-admit-line",
                       f"{family}:{window.get('key')}", watch=window.get("key") != "5-hour")

    lines = sorted({f"{s['scope']}|{s['signal']}|{s['subject']}" for s in signals if s["watch"]})
    digest = hashlib.sha256("\n".join(lines).encode()).hexdigest()[:12]
    return dict(generated_at=datetime.fromtimestamp(now, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                digest=digest, repos=rows, signals=signals, quota=windows, wakeups=wake_use,
                fleet_owner=fleet_owner, tick_age_seconds=tick_age, drain_seconds_left=drain_left,
                disabled_subscribers=len(disabled), admit_percent=admit,
                session_windows=sessions, tick_gaps=gaps)


def owner_text(owner):
    if owner["state"] != "live":
        return owner["state"]
    note = " LATCHED" if owner["error"] else " pending" if owner["pending"] else ""
    return f"{owner.get('family') or '?'} {span(owner['lease_seconds'])}{note}"


def render(picture):
    out = [f"fleet {picture['generated_at']}  digest {picture['digest']}"]
    tick = "never" if picture["tick_age_seconds"] is None else span(picture["tick_age_seconds"]) + " ago"
    drain = "none" if picture["drain_seconds_left"] is None else span(picture["drain_seconds_left"]) + " left"
    wakes = picture["wakeups"]
    fleet_owner = picture["fleet_owner"]
    fleet_owner_text = owner_text(fleet_owner)
    if fleet_owner["state"] == "live":
        age = fleet_owner["last_turn_seconds"]
        fleet_owner_text += ", last turn " + ("unknown" if age is None else f"{span(age)} ago")
    out.append(f"tick {tick} | drain {drain} | fleet owner {fleet_owner_text} | "
               f"wakes {wakes['hour']}/{wakes['limits']['hourly_cap']} hour "
               f"{wakes['day']}/{wakes['limits']['daily_cap']} day "
               f"(routine {wakes['routine_hour']}/{wakes['limits']['routine_hourly_cap']}, "
               f"{wakes['routine_day']}/{wakes['limits']['routine_daily_cap']})")
    if wakes["held_routine"] is None:
        out.append("held routine wakes unavailable")
    for held in wakes["held_routine"] or []:
        name = scope_name(held["scope"], picture["repos"])
        waiting = " (action waiting)" if held["action_waiting"] else ""
        out.append(f"held routine wake: {name} {held['family']} {held['reason']}, "
                   f"{held['events']} events, oldest {span(held['oldest_age_seconds'])}{waiting}")
    quota_text = []
    for window in picture["quota"]:
        used = "?" if window["used"] is None else f"{window['used']:.0f}%"
        age = "" if window["age_seconds"] is None else f", read {span(window['age_seconds'])} ago"
        quota_text.append(f"{window['family']} {window['key']} {used} (resets {window['resets_at']}{age})")
    out.append("quota " + ("; ".join(quota_text) or "unreadable"))
    if picture["session_windows"]:
        out.append(f"claude session windows, newest last (new cards stop at {picture['admit_percent']}%)")
        for window in picture["session_windows"]:
            over = window["seconds_at_or_over_line"]
            reached = "below the line throughout" if over is None else f"{span(over)} at or over the line"
            left = "" if window["current"] else f", {100 - window['peak']:.0f}% unused at reset"
            out.append(f"  {'resets' if window['current'] else 'reset '} {window['resets_at']}  "
                       f"{'now up to' if window['current'] else 'peak'} {window['peak']:.0f}%{left}, {reached}, "
                       f"{window['holds']} holds, {window['limit_exits']} limit exits")
    out.append("")
    header = ("repo", "in flight", "queue", "blkd", "fails", "tokens", "ticks", "state", "owner", "esc")
    table = [header]
    for row in picture["repos"]:
        flight = (row["in_flight"][0][:28] + (f" +{len(row['in_flight']) - 1}" if len(row["in_flight"]) > 1 else "")
                  if row["in_flight"] else "-")
        cap = "?" if row["token_cap"] is None else count(row["token_cap"])
        state = ("HALT " + str(row["halted"]) if row["halted"]
                 else "paused " + span(row["paused_seconds"]) if row["paused_seconds"] is not None
                 else "held" if (row["hold"] or {}).get("state") == "held" else "ok")
        waiting = (f"{row['escalations']} ({span(row['oldest_escalation_seconds'])})" if row["escalations"] else "0")
        blocked = str(row["blocked"])
        ages = [entry["seconds"] for entry in row["parked"] if entry["seconds"] is not None]
        if ages:
            blocked += f" ({span(max(ages))})"
        owner = owner_text(row["owner"])
        if row["run_owners"]:
            owner += f" +{len(row['run_owners'])} run"
        table.append((row["name"], flight, str(row["pending"]), blocked, row["failures"],
                      f"{count(row['tokens_spent'])}/{cap}", row["ticks"], state, owner, waiting))
    widths = [max(len(line[i]) for line in table) for i in range(len(header))]
    out += ["  ".join(cell.ljust(width) for cell, width in zip(line, widths)).rstrip() for line in table]
    out.append("")
    for row in picture["repos"]:
        for stage, activity in row.get("repair_activity", {}).items():
            out.append(f"  {row['name']} / {stage} · {activity['status']} · "
                       + activity_text(activity, epoch(picture["generated_at"])))
    watched = sum(s["watch"] for s in picture["signals"])
    out.append(f"signals ({watched} in the digest, {len(picture['signals']) - watched} outside the digest, marked ~)")
    out += [("- " if s["watch"] else "~ ") + f"{s['scope']}: {s['signal']}" + (f" {s['subject']}" if s["subject"] else "")
            for s in sorted(picture["signals"], key=lambda s: (s["scope"] != "fleet", s["scope"], s["signal"]))
            if s["signal"] != "queue-empty"]
    idle = sorted(s["scope"] for s in picture["signals"] if s["signal"] == "queue-empty")
    if idle:
        out.append("- queue-empty: " + ", ".join(idle))
    return "\n".join(out)


def main():
    parser = argparse.ArgumentParser(prog="fleet-watch.sh", description=__doc__)
    parser.add_argument("--json", action="store_true", help="print the whole picture as JSON")
    parser.add_argument("--since-digest", metavar="DIGEST",
                        help="print one line and nothing else when the signal set still has this digest")
    parser.add_argument("--quota-json", metavar="FILE", help="read quota windows from a saved quota-window.py reading")
    parser.add_argument("--now", metavar="EPOCH", help="clock override for offline fixtures")
    args = parser.parse_args()
    picture = fleet_picture(args)
    if args.since_digest and args.since_digest == picture["digest"]:
        print(f"unchanged {picture['digest']} at {picture['generated_at']}")
    elif args.json:
        print(json.dumps(picture, indent=2))
    else:
        print(render(picture))


if __name__ == "__main__":
    main()
