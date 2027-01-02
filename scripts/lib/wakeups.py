"""Bounded lifecycle wake-ups through native Claude and Codex controls."""

import argparse
from collections import Counter
from contextlib import contextmanager
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import time
import uuid

from lifecycle_events import (CATCHUP_SECONDS, EVIDENCE_WANTED, QUOTA_CLEARED, QUEUE_SUCCESSOR, RETENTION_SECONDS,
                              event_id, fleet_broadcast, halt_episode, home, is_timestamp,
                              live_wake_episode, read_wake_state, records, stage_wake_episode)
from session_context import codex_socket, interactive


SCRIPTS = Path(__file__).resolve().parents[1]
PREFIX = "[AUTOMETTA_WAKE:"
CHECKIN_PREFIX = "[AUTOMETTA_CHECKIN]"
PEER_PROMPT_PREFIX = "Another Claude session sent a message:\n<"
LEASE = 48 * 3600
MAX_AGE = CATCHUP_SECONDS
ESCALATION_AGE = 30 * 60
HOUR = 3600
DAY = 24 * HOUR
LEASE_MAX = 7 * DAY
ACTION_MAX_AGE = DAY + MAX_AGE
DEBOUNCE = 10
COOLDOWN = 120
HOURLY_CAP = 15
DAILY_CAP = 72
ROUTINE_HOURLY_CAP = 6
ROUTINE_DAILY_CAP = 24
CHAT_ROUTINE_DAILY_CAP = 24
CARD_HOURLY_CAP = 4
PER_FLUSH = 1
MAX_ROWS = 8
MAX_MESSAGE = 3500
KINDS = {"referee_started", "referee_finished", "fixer_started", "fixer_finished", "worker_started", "worker_finished", "verifier_started", "verifier_finished",
         "fix_loop_opened", "fix_loop_closed", "stage_landed", "stage_awaiting_integration", "stage_finished",
         "stage_blocked", "run_finished", "run_blocked", "operator_hold_changed", "operator_hold_refused",
         QUOTA_CLEARED, EVIDENCE_WANTED}
ACTION_KINDS = {"stage_blocked", "run_blocked", "stage_awaiting_integration", "stage_landed", EVIDENCE_WANTED}


# The bounds an operator may set for a run, with the range each must stay in.
# The constants above remain the defaults and the values the tests reason about.
LIMITS = {"hourly_cap": ("HOURLY_CAP", 1, 600), "daily_cap": ("DAILY_CAP", 1, 10000),
          "routine_hourly_cap": ("ROUTINE_HOURLY_CAP", 0, 600),
          "routine_daily_cap": ("ROUTINE_DAILY_CAP", 0, 10000),
          "chat_routine_daily_cap": ("CHAT_ROUTINE_DAILY_CAP", 0, 10000),
          "card_hourly_cap": ("CARD_HOURLY_CAP", 1, 60), "cooldown_seconds": ("COOLDOWN", 10, 3600),
          "per_flush": ("PER_FLUSH", 1, 20)}


def directory():
    return home() / "wakeups"


def checked_limits(chosen):
    if not isinstance(chosen, dict) or set(chosen) - set(LIMITS):
        raise ValueError("unknown wake-up limit")
    for key, value in chosen.items():
        _, low, high = LIMITS[key]
        if type(value) is not int or not low <= value <= high:
            raise ValueError(f"{key} must be a whole number from {low} to {high}")
    return chosen


def limits():
    """The bounds in force: the defaults, unless the operator set others for a run.

    A file that is unreadable, malformed or out of range changes nothing, so a
    typing mistake can never widen a bound.
    """
    values = {key: globals()[name] for key, (name, _, _) in LIMITS.items()}
    try:
        values.update(checked_limits(json.loads((directory() / "limits.json").read_text())))
    except (OSError, ValueError):
        pass
    return values


def set_limits(pairs, clear):
    path = directory() / "limits.json"
    if clear:
        path.unlink(missing_ok=True)
        return
    try:
        chosen = json.loads(path.read_text())
    except (OSError, ValueError):
        chosen = {}
    for pair in pairs:
        key, _, value = pair.partition("=")
        chosen[key] = int(value) if value.lstrip("-").isdigit() else value
    checked_limits(chosen)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as handle:
        json.dump(chosen, handle, indent=2)
    os.replace(handle.name, path)


def initial():
    return dict(version=1, enabled=False, owners={}, attempts=[], seen_actions={}, decisions={})


def load():
    path = directory() / "state.json"
    if not path.exists():
        return initial()
    state = json.loads(path.read_text())
    if (state.get("version") != 1 or not isinstance(state.get("owners"), dict)
            or not isinstance(state.get("attempts"), list) or type(state.get("enabled")) is not bool
            or not isinstance(state.get("seen_actions", {}), dict)
            or not isinstance(state.get("fleet_actions", {}), dict)):
        raise ValueError("unreadable wake-up state; refusing to reset safety counters")
    state["decisions"] = clean_decisions(state.get("decisions"), time.time())
    return state


def save(state):
    fd, temporary = tempfile.mkstemp(dir=directory(), prefix=".state-")
    try:
        with os.fdopen(fd, "w") as output:
            json.dump(state, output, ensure_ascii=True)
        os.replace(temporary, directory() / "state.json")
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


@contextmanager
def locked(blocking=False):
    directory().mkdir(parents=True, exist_ok=True, mode=0o700)
    with (directory() / "state.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX if blocking else fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield load()


def repos(cwd="/"):
    result = subprocess.run([str(SCRIPTS / "hooks/session-start-escalations.sh"), "--repos"],
                            cwd=cwd, env=dict(os.environ, CLAUDE_PROJECT_DIR=str(cwd)),
                            capture_output=True, text=True, check=True, timeout=5)
    return result.stdout.splitlines()


def scope_for(cwd):
    physical = Path(cwd).resolve(strict=True)
    selected = repos(physical)
    if len(selected) == 1 and physical.is_relative_to(Path(selected[0])):
        return selected[0]
    return None


def live(owner, now):
    return not owner.get("closed") and owner["expires_at"] > now


def run_slots(owners, repo):
    prefix = repo + "#"
    return {scope[len(prefix):]: owner for scope, owner in owners.items() if scope.startswith(prefix)}


def lease_end(owner, now):
    agreed_end = owner.get("lease_until", 0)
    return agreed_end if agreed_end > now else now + LEASE


def parse_lease_until(value, now):
    if not value.endswith(("Z", "+00:00")) or not ("T" in value or " " in value):
        raise ValueError("lease end must be an ISO 8601 UTC time ending in Z or +00:00")
    stamp = datetime.fromisoformat(value[:-1] + "+00:00" if value.endswith("Z") else value)
    end = stamp.timestamp()
    if end <= now:
        raise ValueError("lease end is in the past")
    if end > now + LEASE_MAX:
        raise ValueError("lease end exceeds 7 days")
    return end


def register(state, scope, family, session, now, socket=None, pid=None, replace=False):
    if family not in ("claude", "codex") or not session:
        raise ValueError("a primary chat family and session id are required")
    if family == "codex":
        if not socket or not stat.S_ISSOCK(Path(socket).stat().st_mode):
            raise ValueError("Codex wake-ups require its existing local server socket")
        socket = str(Path(socket).resolve())
    previous = state["owners"].get(scope)
    if previous and live(previous, now):
        if (previous["family"], previous["session"]) == (family, session):
            previous["expires_at"] = lease_end(previous, now)
            previous["error"] = None
            return previous
        if not replace:
            return None
        if previous.get("pending"):
            raise ValueError("previous owner has an outstanding wake; close or acknowledge it before replacing")
    owner = dict(family=family, session=session, socket=socket, pid=pid,
                 registered_at=now, expires_at=now + LEASE, seen={}, pending=None,
                 error=None, last_sent=0, closed=False)
    if previous and chat_key(previous) == (family, session) and "lease_until" in previous:
        owner["lease_until"] = previous["lease_until"]
        owner["expires_at"] = lease_end(owner, now)
    state["owners"][scope] = owner
    return owner


def boundary(payload):
    fields = ("session_id", "hook_event_name", "turn_id", "last_assistant_message", "stop_hook_active")
    return hashlib.sha256(json.dumps([payload.get(key) for key in fields]).encode()).hexdigest()


def scheduled_checkin(payload):
    prompt = payload.get("prompt")
    return (payload.get("hook_event_name") == "UserPromptSubmit"
            and isinstance(prompt, str)
            and prompt.startswith((CHECKIN_PREFIX, "<task-notification>", PEER_PROMPT_PREFIX)))


def observe(payload, family, blocking=False):
    if not (directory() / "state.json").exists() or os.environ.get("AUTOMETTA_WAKEUPS") == "0":
        return
    if scheduled_checkin(payload) or not interactive(payload):
        return
    now = time.time()
    event = payload.get("hook_event_name")
    session = payload["session_id"]
    prompt = payload.get("prompt")
    synthetic = isinstance(prompt, str) and prompt.startswith(PREFIX)
    human_prompt = event == "UserPromptSubmit" and not synthetic
    transport = codex_socket() if family == "codex" and human_prompt else None
    with locked(blocking=blocking) as state:
        if not state["enabled"]:
            return
        owned = {scope: owner for scope, owner in state["owners"].items()
                 if (owner["family"], owner["session"]) == (family, session)}
        for owner in owned.values():
            pending = owner.get("pending")
            if event == "SessionEnd":
                owner["closed"] = True
            elif human_prompt and not owner.get("released"):
                if not live(owner, now):
                    owner["registered_at"] = now
                    owner["closed"] = False
                owner["expires_at"] = lease_end(owner, now)
                if transport:
                    owner["socket"], owner["pid"] = transport
            elif pending and event == "UserPromptSubmit" and synthetic and prompt.startswith(f'{PREFIX}{pending["id"]}]'):
                owner["last_received"] = dict(id=pending["id"], at=now)
                finish_delivery(state, pending["id"], "received", now)
                owner["pending"] = None
                owner["error"] = None
            elif (pending and event == "Stop" and pending["status"] == "delivered"
                  and pending.get("armed_boundary") != boundary(payload)):
                owner["pending"] = None
        human_start = event == "SessionStart" and payload.get("source") == "startup"
        if (human_start and not owned) or (human_prompt and all("#" in scope for scope in owned)):
            cwd = payload.get("cwd") or os.getcwd()
            try:
                scope = scope_for(cwd)
            except (OSError, subprocess.SubprocessError):
                if not owned:
                    raise
                scope = None
            if scope is None and not owned:
                return
            if scope is not None:
                previous = state["owners"].get(scope)
                if not owned or not previous or not live(previous, now):
                    socket, pid = (transport or codex_socket()) if family == "codex" else (None, None)
                    register(state, scope, family, session, now, socket, pid)
        save(state)


def epoch(value):
    stamp = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if stamp.tzinfo is None:
        raise ValueError("lifecycle event timestamp has no timezone")
    return stamp.timestamp()


def timestamp(record):
    return epoch(record["created_at"])


def action_candidate(record):
    kind = record.get("kind")
    return kind in ACTION_KINDS and (kind != "stage_landed" or record.get("landing_action") == QUEUE_SUCCESSOR)


def numeric_time(value):
    return type(value) is int or (type(value) is float and math.isfinite(value))


def valid_delivery(row):
    return (isinstance(row, dict) and numeric_time(row.get("at"))
            and row.get("outcome") in ("reserved", "received", "failed", "unclaimed", "hook")
            and row.get("family") in ("claude", "codex")
            and isinstance(row.get("scope"), str) and isinstance(row.get("session"), str)
            and "batch" in row and (row["batch"] is None if row["outcome"] == "hook"
                                    else isinstance(row["batch"], str)))


def valid_decision(row):
    return (isinstance(row, dict)
            and isinstance(row.get("kind"), str) and row["kind"] in ACTION_KINDS
            and isinstance(row.get("repo"), str)
            and is_timestamp(row.get("created_at"))
            and numeric_time(row.get("eligible_at")) and numeric_time(row.get("at"))
            and row.get("status") in ("open", "unreadable", "resolved", "expired")
            and row.get("family") in (None, "claude", "codex")
            and all(key in row and (row[key] is None or isinstance(row[key], str))
                    for key in ("stage", "scope", "session", "family", "reason"))
            and isinstance(row.get("deliveries"), list) and all(map(valid_delivery, row["deliveries"])))


def clean_decisions(value, now):
    if not isinstance(value, dict):
        return {}
    rows = [(timestamp(row), key, row) for key, row in value.items()
            if valid_decision(row) and now - timestamp(row) <= RETENTION_SECONDS]
    return {key: row for _, key, row in sorted(rows)[-200:]}


def delivery(outcome, at, scope, owner, batch=None):
    return dict(outcome=outcome, at=at, scope=scope, family=owner["family"],
                session=owner["session"], batch=batch)


def remember_delivery(deliveries, item):
    for previous in deliveries:
        if item["batch"] is not None and previous["batch"] == item["batch"]:
            return
        if (item["outcome"] == previous["outcome"] == "hook"
                and chat_key(item) == chat_key(previous)):
            return
    deliveries.append(dict(item))


def carried(row):
    return any(item["outcome"] in ("reserved", "received", "failed")
               or (item["outcome"] == "hook" and chat_key(row) == chat_key(item))
               for item in row["deliveries"])


def finish_delivery(state, batch, outcome, now):
    for row in state.get("decisions", {}).values():
        for item in row["deliveries"]:
            if item["batch"] == batch and item["outcome"] == "reserved":
                item.update(outcome=outcome, at=now)
                if row["status"] == "open":
                    row.update(at=now, reason=None if carried(row) else "next flush")
                break


def hook_receipts(state, now):
    pending = state.get("hook_receipts")
    if not isinstance(pending, dict):
        return {}
    return {key: [item for item in items if valid_delivery(item) and item["outcome"] == "hook"
                  and now - item["at"] <= RETENTION_SECONDS]
            for key, items in pending.items() if isinstance(items, list)}


def mark_hook_seen(family, session, notices):
    """Share full hook deliveries without holding up the conversation boundary."""
    try:
        path = directory() / "state.json"
        if not notices or not path.exists():
            return
        with locked() as state:
            if not path.exists():
                return
            now = time.time()
            owned = {scope: owner for scope, owner in state["owners"].items()
                     if chat_key(owner) == (family, session) and live(owner, now)}
            if not owned:
                return
            receipts = hook_receipts(state, now)
            for owner in owned.values():
                if not isinstance(owner.get("hook_seen"), dict):
                    owner["hook_seen"] = {}
                owner["hook_seen"].update({notice["id"]: now for notice in notices})
            authority = {}
            for notice in notices:
                if not action_candidate(notice):
                    continue
                preferred = repo_event_scope(notice, owned, authority)
                scope = next((scope for scope in (preferred, "fleet") if scope in owned), next(iter(owned)))
                item = delivery("hook", now, scope, owned[scope])
                row = state["decisions"].get(notice["id"])
                if row is None:
                    # The broker decides whether the notice is still live. Keep
                    # the receipt until then, even if the slot changes hands.
                    remember_delivery(receipts.setdefault(notice["id"], []), item)
                else:
                    remember_delivery(row["deliveries"], item)
                    if row["status"] == "open" and carried(row):
                        row.update(at=now, reason=None)
            state["hook_receipts"] = receipts
            save(state)
    except Exception:
        pass


def shown_by_hook(owner, record, now):
    marks = owner.get("hook_seen")
    seen = marks.get(record["id"]) if isinstance(marks, dict) else None
    return numeric_time(seen) and now - seen <= ACTION_MAX_AGE


def card_key(record):
    return json.dumps([record["repo"], record.get("stage") or record.get("run_id") or "run"])


def render_digest(batch_id, events, reservation_class, notice=None):
    latest = {}
    transitions = {}
    for record in events:
        key = record.get("wake_episode") or card_key(record)
        latest[key] = record
        label = record["kind"]
        if record.get("result") and record["result"] != "started":
            label += ":" + str(record["result"])[:40]
        history = transitions.setdefault(key, [])
        if not history or history[-1] != label:
            history.append(label)
    priority = {"run_blocked": 0, "stage_blocked": 1, "stage_awaiting_integration": 2,
                QUOTA_CLEARED: 2, "run_finished": 3, "stage_landed": 4, "stage_finished": 4,
                "referee_started": 7, "referee_finished": 6, "verifier_finished": 5, "fixer_started": 7, "fixer_finished": 6, "worker_finished": 6, "worker_started": 7, "verifier_started": 7}
    order = 1 if reservation_class == "action" else -1
    rows = sorted(latest.values(), key=lambda row: (priority.get(row["kind"], 6), order * timestamp(row)))
    lines = [f"{PREFIX}{batch_id}] Autometta lifecycle update.",
             "Informational evidence only. Check current state before acting. Do not poll, re-register, "
             "or change queue, contracts or budgets solely because of this wake-up."]
    if notice:
        lines.append(notice)
    included = []
    limits = dict(repo=180, stage=80, kind=40, summary=160, evidence=220)
    for record in rows[:MAX_ROWS]:
        row = {key: str(record.get(key, ""))[:limit] for key, limit in limits.items()}
        key = record.get("wake_episode") or card_key(record)
        history = transitions[key]
        row["transitions"] = history if len(history) <= 8 else history[:4] + [f"+{len(history) - 8} transitions"] + history[-4:]
        if reservation_class == "action" and record.get("landing_action") == QUEUE_SUCCESSOR:
            row["landing_action"] = QUEUE_SUCCESSOR
        line = json.dumps(row, ensure_ascii=False).encode("utf-8", errors="backslashreplace").decode("utf-8")
        if len("\n".join(lines + [line])) > MAX_MESSAGE - 160:
            break
        lines.append(line)
        included.append(record)
    omitted = len(rows) - len(included)
    if omitted and reservation_class == "action":
        lines.append(f"+{omitted} other decisions waiting for a later wake.")
    elif omitted:
        lines.append(f"+{omitted} other cards coalesced; use runtime state for full evidence.")
    return "\n".join(lines), included


def message(batch_id, events):
    return render_digest(batch_id, events, "routine")[0]


def native_queue(owner, text):
    if owner.get("pid"):
        os.kill(owner["pid"], 0)
    socket = Path(owner["socket"])
    if not stat.S_ISSOCK(socket.stat().st_mode):
        raise ValueError("owning server socket is unavailable")
    result = subprocess.run(["codex", "queue", "--remote", "unix://" + str(socket),
                             "--thread", owner["session"], "--message", text],
                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL, timeout=8)
    if result.returncode:
        raise RuntimeError(f"codex_queue_exit_{result.returncode}")


def wake_state(authority, repo, kind):
    key = (repo, kind == "run_blocked")
    if key not in authority:
        authority[key] = read_wake_state(repo, kind)
    return authority[key]


def queue_rows(state):
    rows = state.get("stages") if isinstance(state, dict) else None
    return rows if isinstance(rows, list) and all(isinstance(row, dict) for row in rows) else None


def repo_event_scope(record, owners, authority):
    """Select a live run slot before the repo slot, even if it cannot receive a wake."""
    repo = record["repo"]
    run_id = record.get("run_id")
    if record["kind"] == "run_blocked" and run_slots(owners, repo):
        rows = queue_rows(wake_state(authority, repo, "stage_blocked"))
        run_id = rows[-1].get("run_id") if rows else None
    scope = f"{repo}#{run_id}"
    return scope if run_id and scope in owners else repo


def decision_episode(record, authority):
    """Distinguish an ended decision from an unreadable authority."""
    repo, kind = record["repo"], record["kind"]
    state = wake_state(authority, repo, kind)
    if kind == "run_blocked":
        if not isinstance(state, dict) or type(state.get("halted")) is not bool:
            return "unreadable", None
        if state["halted"]:
            halted_at, reason = halt_episode(state)
            if not is_timestamp(halted_at) or not isinstance(reason, str) or not reason:
                return "unreadable", None
            if reason == "token-cap":
                rows = queue_rows(wake_state(authority, repo, "stage_blocked"))
                if rows is None:
                    return "unreadable", None
                if not any(row.get("status") in ("pending", "in_progress") for row in rows):
                    return "resolved", None
                # The ordinary episode check would read the queue again. Use
                # this snapshot to decide whether the token-cap halt still stands.
                stage = record.get("stage", "")
                key = event_id(repo, kind, halt_episode(state), stage)
                return ("open", key) if not stage and record["id"] == key else ("resolved", None)
    else:
        rows = queue_rows(state)
        if rows is None:
            return "unreadable", None
        matches = [row for row in rows if row.get("id") == record.get("stage", "")]
        if len(matches) > 1 or (matches and matches[0].get("integration") is not None
                                and not isinstance(matches[0]["integration"], dict)):
            return "unreadable", None
    episode = live_wake_episode(record, state)
    return ("open", episode) if episode else ("resolved", None)


def escalation_episode(repo, stage_id, escalation_kind, state):
    """Resolve a writer record to the same episode as its lifecycle wake."""
    if not isinstance(state, dict):
        return None
    if escalation_kind == "halted" and not stage_id:
        kind, run_id = "run_blocked", None
        episode = halt_episode(state)
        boundaries = episode[:1]
    else:
        kind = "stage_blocked"
        rows = state.get("stages")
        if not stage_id or not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
            return None
        matches = [row for row in rows if row.get("id") == stage_id]
        if len(matches) != 1 or matches[0].get("status") != escalation_kind:
            return None
        stage = matches[0]
        if isinstance(stage.get("fix_loop"), dict) and stage["fix_loop"].get("state") == "open":
            return None
        episode = stage_wake_episode(kind, stage)
        if episode is None:
            return None
        run_id = stage.get("run_id")
        boundaries = [stage.get(key) for key in ("blocked_at", "started_at", "verifier_started_at")]
    key = event_id(repo, kind, episode, stage_id)
    record = dict(id=key, repo=repo, kind=kind, stage=stage_id, run_id=run_id, wake_action=True)
    if not live_wake_episode(record, state):
        return None
    return record, max(epoch(value) for value in boundaries if is_timestamp(value))


def escalation_fields(path):
    fields = {}
    with path.open(encoding="utf-8") as stream:
        if stream.readline().strip() != "---":
            return {}
        for line in stream:
            if line.strip() == "---":
                return fields
            key, _, value = line.partition(":")
            if key not in ("repo", "stage", "kind", "created"):
                continue
            if key in fields:
                return {}
            fields[key] = json.loads(value)
            if not isinstance(fields[key], str):
                return {}
    return {}


def still_pending(record):
    path = Path(record["escalation"])
    try:
        return path.is_file() and not (path.parent.parent / "processed" / path.name).exists()
    except OSError:
        return False


def aged_escalations(repo_paths, fleet_actions, authority, now):
    subscribed = {str(Path(repo).resolve()) for repo in repo_paths}
    pending = Path(os.environ.get("AUTOMETTA_ESCALATIONS") or home() / "escalations") / "pending"
    matches = {}
    for path in pending.glob("*.md"):
        try:
            fields = escalation_fields(path)
            repo = str(Path(fields["repo"]).resolve(strict=True))
            stage, kind = fields["stage"], fields["kind"]
            if repo not in subscribed:
                continue
            created = epoch(fields["created"])
            if created > now:
                continue
            wake_kind = "run_blocked" if kind == "halted" else "stage_blocked"
            resolved = escalation_episode(repo, stage, kind, wake_state(authority, repo, wake_kind))
            if resolved is None:
                continue
            record, boundary = resolved
            episode = record["id"]
            if episode in fleet_actions or boundary > now:
                continue
            # Read older bindings in place until their escalation is acknowledged.
            for directory in (pending.parent, pending):
                binding = directory / ".episodes" / (path.name + ".json")
                try:
                    matches_episode = json.loads(binding.read_text(encoding="utf-8")) == episode
                    break
                except FileNotFoundError:
                    continue
            else:
                matches_episode = created >= boundary
            if not matches_episode:
                continue
            record.update(created_at=fields["created"], wake_episode=episode,
                          escalation=str(path), fleet_attention=True,
                          summary=f"Unanswered escalation ({kind})", evidence=str(path))
            if still_pending(record):
                matches.setdefault(episode, []).append(record)
        except (OSError, KeyError, TypeError, ValueError, RuntimeError):
            continue
    return {episode: rows[0] for episode, rows in matches.items()
            if len(rows) == 1 and now - timestamp(rows[0]) >= ESCALATION_AGE}


def eligible_events(events, owners, available, seen_actions, now, *, stuck=None,
                    fleet_actions=None, authority=None):
    grouped = {"action": {}, "routine": {}}
    authority = {} if authority is None else authority
    stuck = stuck or {}
    fleet_actions = fleet_actions or {}
    for record in events:
        try:
            created = timestamp(record)
            kind, repo = record["kind"], record["repo"]
            if kind not in KINDS or not 0 <= now - created <= ACTION_MAX_AGE:
                continue
            primary = repo_event_scope(record, owners, authority)
            scope = primary if primary in owners else "fleet"
            scopes = owners if fleet_broadcast(record) else (scope,)
            targets = [scope for scope in scopes if scope in available
                       and created > owners[scope]["registered_at"] and record["id"] not in owners[scope]["seen"]
                       and not shown_by_hook(owners[scope], record, now)]
            fallback = (primary in stuck and "fleet" in available
                        and created > owners[primary]["registered_at"]
                        and not shown_by_hook(owners["fleet"], record, now))
            already_seen = record["id"] in seen_actions
            if not fallback and (already_seen or not targets):
                continue
            marked = kind == "stage_landed" and record.get("landing_action") == QUEUE_SUCCESSOR
            episode = None
            if action_candidate(record):
                episode = live_wake_episode(record, wake_state(authority, repo, kind))
            seen = already_seen or episode in seen_actions
            if episode:
                if (fallback and episode not in fleet_actions
                        and (not seen or {episode, record["id"]} & stuck[primary])):
                    grouped["action"].setdefault("fleet", {}).setdefault(
                        episode, dict(record, wake_episode=episode, fleet_attention=True))
                elif targets and not seen:
                    grouped["action"].setdefault(scope, {}).setdefault(episode, dict(record, wake_episode=episode))
            elif not (seen or record.get("wake_action") or marked) and now - created <= MAX_AGE:
                for scope in targets:
                    grouped["routine"].setdefault(scope, []).append(record)
        except (KeyError, TypeError, ValueError):
            continue
    return grouped


def chat_key(owner):
    return owner["family"], owner["session"]


def chat_routine_attempts(attempts, family, session):
    return [a for a in attempts if a.get("class") != "action" and a.get("session") == session
            and a.get("family", family) == family]


def chat_routine_count(attempts, family, session):
    return len(chat_routine_attempts(attempts, family, session))


def routine_share(attempts, family, session, cap):
    matching = chat_routine_attempts(attempts, family, session)
    used = len(matching)
    next_free_at = None
    if 0 < cap <= used:
        # A lowered cap can require several attempts to age out.
        expires_at = sorted(a["at"] for a in matching)[used - cap] + DAY
        next_free_at = datetime.fromtimestamp(math.ceil(expires_at), timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return dict(family=family, session=session, used=used, cap=cap, next_free_at=next_free_at)


def routine_shares(state, now):
    day = [a for a in state["attempts"] if now - a["at"] < DAY]
    cap = limits()["chat_routine_daily_cap"]
    chats = dict.fromkeys(chat_key(owner) for owner in state["owners"].values() if live(owner, now))
    return [routine_share(day, family, session, cap) for family, session in chats]


def held_card_batches(batches, card_counts, cap, now):
    """Keep capped cards and batches whose oldest available event is still too young."""
    held = {}
    reason = "card hourly cap"
    for scope, batch in batches.items():
        available = [e for e in batch if card_counts[card_key(e)] < cap]
        if available and now - min(map(timestamp, available)) < DEBOUNCE:
            held[scope] = batch
            reason = "debounce"
        elif len(available) < len(batch):
            held[scope] = [e for e in batch if card_counts[card_key(e)] >= cap]
    return held, reason


def held_routine(state, events, now):
    if not state.get("enabled"):
        return []
    owners = {scope: owner for scope, owner in state["owners"].items() if live(owner, now)}
    seen_actions = {key for key, sent in state.get("seen_actions", {}).items() if now - sent <= ACTION_MAX_AGE}
    grouped = eligible_events(events, owners, owners, seen_actions, now)
    if not grouped["routine"]:
        return []

    limit = limits()
    day = [a for a in state["attempts"] if now - a["at"] < DAY]
    hour = [a for a in day if now - a["at"] < HOUR]
    routine_hour = [a for a in hour if a.get("class") != "action"]
    routine_day = sum(a.get("class") != "action" for a in day)
    card_counts = Counter(card for a in routine_hour for card in set(a.get("cards", ())))
    fleet_cooling = any(now - a["at"] < limit["cooldown_seconds"] for a in hour)
    fleet_cap = None
    for used, key, label in ((len(hour), "hourly_cap", "fleet hourly cap"),
                             (len(day), "daily_cap", "fleet daily cap"),
                             (len(routine_hour), "routine_hourly_cap", "fleet routine hourly cap"),
                             (routine_day, "routine_daily_cap", "fleet routine daily cap")):
        if used >= limit[key]:
            fleet_cap = label
            break

    chats = {}
    for scope, owner in owners.items():
        chats.setdefault(chat_key(owner), {})[scope] = owner
    rows = []
    for (family, session), members in chats.items():
        batches = {s: grouped["routine"][s] for s in members if s in grouped["routine"]}
        if not batches:
            continue
        if any(o.get("error") for o in members.values()):
            reason = "delivery error latched"
        elif any(o.get("pending") for o in members.values()):
            reason = "outstanding batch"
        elif fleet_cooling:
            reason = "fleet cooldown"
        elif any(now - o["last_sent"] < limit["cooldown_seconds"] for o in members.values()):
            reason = "chat cooldown"
        elif fleet_cap:
            reason = fleet_cap
        elif chat_routine_count(day, family, session) >= limit["chat_routine_daily_cap"]:
            reason = "chat routine daily cap"
        else:
            batches, reason = held_card_batches(batches, card_counts, limit["card_hourly_cap"], now)
            if not batches:
                continue
        # A broadcast may occur in several scope batches for the same chat.
        distinct = {e["id"]: e for batch in batches.values() for e in batch}
        waiting = any(s in grouped["action"] or (o.get("pending") or {}).get("class") == "action"
                      for s, o in members.items())
        rows.append(dict(scope=next(iter(batches)), scopes=list(batches), family=family, session=session,
                         events=len(distinct),
                         oldest_age_seconds=int(now - min(map(timestamp, distinct.values()))),
                         reason=reason, action_waiting=waiting))
    return rows


def read_held_routine(state, now, repo_paths=None):
    try:
        events = records(repos() if repo_paths is None else repo_paths)
        # The broker skips unreadable records. Distinguish those from readable
        # records for other repos before reporting that no wake is held.
        source = home() / "lifecycle-events"
        try:
            paths = list(source.iterdir())
        except FileNotFoundError:
            paths = []
        read = {Path(event["path"]) for event in events}
        cutoff = time.time() - RETENTION_SECONDS
        for path in paths:
            if path.suffix == ".json" and path not in read and path.stat().st_mtime >= cutoff:
                json.loads(path.read_text())
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    return held_routine(state, events, now)


def stuck_actions(owners, chats, attempts, now):
    batches = {attempt.get("batch"): attempt.get("event_ids", ()) for attempt in attempts}
    stuck = {}
    for chat, members in chats.items():
        for owner in members:
            pending = owner.get("pending") or {}
            created = pending.get("created_at")
            expired = type(created) in (int, float) and now - created > MAX_AGE
            if owner.get("error") or expired:
                keys = stuck.setdefault(chat, set())
                keys.update(pending.get("action_keys") or ())
                if pending:
                    keys.update(batches.get(pending.get("id")) or ())
    return {scope: stuck[chat_key(owner)] for scope, owner in owners.items()
            if scope != "fleet" and chat_key(owner) in stuck}


def decision_route(record, episode, state, owners, stuck, now, primary):
    seen = state.get("seen_actions", {})
    keys = {episode, record["id"]}
    if (episode and primary in stuck and "fleet" in owners
            and timestamp(record) > owners[primary]["registered_at"]
            and episode not in state.get("fleet_actions", {})
            and (not keys.intersection(seen) or keys.intersection(stuck[primary]))
            and not shown_by_hook(owners["fleet"], record, now)):
        return "fleet"
    return primary if primary in owners else "fleet" if "fleet" in owners else None


def action_hold(row, record, episode, state, owner, members, now, limit, ready, primary_owner):
    if carried(row) or any(key in state.get("seen_actions", {}) for key in (record["id"], episode)):
        return None
    if owner is None:
        return "no live owner"
    # Fleet fallback uses the primary owner's registration boundary.
    registered = primary_owner if row["scope"] == "fleet" and primary_owner else owner
    if timestamp(record) <= registered["registered_at"]:
        return "registered later"
    if any(member.get("error") for member in members):
        return "delivery error latched"
    if any(member.get("pending") for member in members):
        return "outstanding batch"
    if not ready(owner):
        return "chat not listening"
    day = [attempt for attempt in state["attempts"] if now - attempt["at"] < DAY]
    hour = [attempt for attempt in day if now - attempt["at"] < HOUR]
    if any(now - attempt["at"] < limit["cooldown_seconds"] for attempt in day):
        return "fleet cooldown"
    if any(now - member["last_sent"] < limit["cooldown_seconds"] for member in members):
        return "chat cooldown"
    if len(hour) >= limit["hourly_cap"]:
        return "fleet hourly cap"
    if len(day) >= limit["daily_cap"]:
        return "fleet daily cap"
    return "debounce" if now - timestamp(record) < DEBOUNCE else "next flush"


def record_decisions(state, events, now, limit, ready, reservations):
    rows = clean_decisions(state.get("decisions"), now)
    receipts = hook_receipts(state, now)
    reserved = {}
    for attempt in reservations:
        item = delivery("reserved", attempt["at"], attempt["scope"], attempt, attempt["batch"])
        for event_id in attempt.get("event_ids", []):
            reserved.setdefault(event_id, []).append(item)

    owners = {scope: owner for scope, owner in state["owners"].items() if live(owner, now)}
    chats = {}
    for owner in owners.values():
        chats.setdefault(chat_key(owner), []).append(owner)
    stuck = stuck_actions(owners, chats, state["attempts"], now)
    authority = {}
    for record in events:
        if not action_candidate(record):
            continue
        try:
            created = timestamp(record)
            if not 0 <= now - created <= RETENTION_SECONDS:
                continue
            key = record["id"]
            row = rows.get(key)
            if row is None or row["status"] not in ("resolved", "expired"):
                status, episode = decision_episode(record, authority)
                if row is None and status == "resolved" and key not in reserved:
                    receipts.pop(key, None)
                    continue
                if row is None:
                    row = rows[key] = dict(kind=record["kind"], repo=record["repo"], stage=record.get("stage", ""),
                                           created_at=record["created_at"], eligible_at=now, reason=None, deliveries=[])
                primary = repo_event_scope(record, owners, authority)
                scope = decision_route(record, episode, state, owners, stuck, now, primary)
                if key in reserved:
                    scope = reserved[key][-1]["scope"]
                owner = owners.get(scope)
                row.update(at=now, scope=scope, family=owner["family"] if owner else None,
                           session=owner["session"] if owner else None,
                           status="expired" if now - created > ACTION_MAX_AGE else status)
            else:
                owner, episode = None, None
            for item in receipts.pop(key, []) + reserved.get(key, []):
                remember_delivery(row["deliveries"], item)
            if row["status"] == "resolved":
                row["reason"] = None
            elif row["status"] == "unreadable":
                row["reason"] = "state unreadable"
            elif row["status"] == "open":
                members = chats.get(chat_key(owner), []) if owner else []
                row["reason"] = action_hold(row, record, episode, state, owner, members, now, limit, ready,
                                            owners.get(primary))
        except (KeyError, TypeError, ValueError, OSError):
            continue
    for row in rows.values():
        if row["status"] not in ("resolved", "expired") and now - timestamp(row) > ACTION_MAX_AGE:
            row.update(status="expired", at=now)
    state["decisions"] = clean_decisions(rows, now)
    state["hook_receipts"] = {key: items for key, items in receipts.items() if items}


def dispatch(state, events, now, ready=lambda owner: True, repo_paths=()):
    """Reserve up to per_flush wakes, each for a different chat."""
    limit, jobs = limits(), []
    previous_batches = {attempt.get("batch") for attempt in state["attempts"]
                        if isinstance(attempt.get("batch"), str)}
    for reserved in range(limit["per_flush"]):
        before = len(state["attempts"])
        found = reserve_next(state, events, now, limit, in_flush=reserved > 0,
                             ready=ready, repo_paths=repo_paths)
        jobs += found
        if len(state["attempts"]) <= before:
            break
    if state["enabled"]:
        # The advisory ledger never determines whether a reservation is made.
        try:
            reservations = [attempt for attempt in state["attempts"]
                            if attempt.get("class") == "action" and attempt.get("at") == now
                            and attempt["batch"] not in previous_batches]
            record_decisions(state, events, now, limit, ready, reservations)
        except Exception:
            pass
    return jobs


def reserve_next(state, events, now, limit, in_flush, ready, repo_paths=()):
    if not state["enabled"]:
        return []
    attempts = [a for a in state["attempts"] if now - a["at"] < DAY]
    state["attempts"] = attempts
    seen_actions = {key: sent for key, sent in state.get("seen_actions", {}).items()
                    if now - sent <= ACTION_MAX_AGE}
    state["seen_actions"] = seen_actions
    hour = [a for a in attempts if now - a["at"] < HOUR]
    if len(attempts) >= limit["daily_cap"] or len(hour) >= limit["hourly_cap"]:
        return []
    # The fleet cooldown separates one flush from the next, not the wakes within one.
    if not in_flush and attempts and now - max(a["at"] for a in attempts) < limit["cooldown_seconds"]:
        return []

    owners = {scope: owner for scope, owner in state["owners"].items() if live(owner, now)}
    chats = {}
    for owner in owners.values():
        owner["seen"] = {key: seen_at for key, seen_at in owner["seen"].items() if now - seen_at <= MAX_AGE}
        if isinstance(owner.get("hook_seen"), dict):
            owner["hook_seen"] = {key: seen_at for key, seen_at in owner["hook_seen"].items()
                                  if numeric_time(seen_at) and now - seen_at <= ACTION_MAX_AGE}
        chats.setdefault(chat_key(owner), []).append(owner)
    # Fixed registration order lets a busy owner consume every global slot.
    last_sent = {chat: max(o["last_sent"] for o in members) for chat, members in chats.items()}
    ordered = sorted(owners.items(), key=lambda item: last_sent[chat_key(item[1])])
    available = {scope: owner for scope, owner in ordered
                 if ready(owner) and now - last_sent[chat_key(owner)] >= limit["cooldown_seconds"]
                 and not any(o.get("pending") or o.get("error") for o in chats[chat_key(owner)])}
    if not available:
        return []

    fleet_actions = state.get("fleet_actions", {})
    authority = {}
    stuck = stuck_actions(owners, chats, attempts, now) if "fleet" in available else {}
    grouped = eligible_events(events, owners, available, seen_actions, now, stuck=stuck,
                              fleet_actions=fleet_actions, authority=authority)
    if "fleet" in available and repo_paths:
        aged = aged_escalations(repo_paths, fleet_actions, authority, now)
        if aged:
            actions = grouped["action"]
            for scope, batch in actions.items():
                if scope != "fleet":
                    for episode in aged.keys() & batch.keys():
                        del batch[episode]
            fleet = actions.setdefault("fleet", {})
            for episode, event in aged.items():
                # Keep an independently eligible lifecycle wake if the
                # escalation is acknowledged before reservation.
                fleet[episode] = dict(fleet.get(episode, event), fleet_attention=True)
    routine_hour = [a for a in hour if a.get("class") != "action"]
    routine_day = sum(a.get("class") != "action" for a in attempts)
    for reservation_class in ("action", "routine"):
        if reservation_class == "routine" and (len(routine_hour) >= limit["routine_hourly_cap"]
                                               or routine_day >= limit["routine_daily_cap"]):
            break
        for scope, owner in available.items():
            if reservation_class == "action":
                selected = [event for event in grouped["action"].get(scope, {}).values()
                            if "escalation" not in event or still_pending(event)]
            else:
                if chat_routine_count(attempts, *chat_key(owner)) >= limit["chat_routine_daily_cap"]:
                    continue
                selected = [event for event in grouped["routine"].get(scope, [])
                            if sum(card_key(event) in a.get("cards", ())
                                   for a in routine_hour) < limit["card_hourly_cap"]]
            if not selected or now - min(timestamp(event) for event in selected) < DEBOUNCE:
                continue
            jobs = reserve(state, owner, scope, reservation_class, selected, chats[chat_key(owner)], now,
                           limit["chat_routine_daily_cap"])
            if jobs is not None:
                return jobs
    return []


def reserve(state, owner, scope, reservation_class, selected, same_chat, now, chat_routine_cap):
    selected.sort(key=lambda event: (timestamp(event), event["id"]))
    batch_id = uuid.uuid4().hex
    attempt = {"at": now, "scope": scope, "session": owner["session"], "family": owner["family"], "batch": batch_id,
               "class": reservation_class}
    notice = None
    if reservation_class == "routine":
        share = routine_share(state["attempts"] + [attempt], *chat_key(owner), chat_routine_cap)
        if share["used"] == share["cap"]:
            notice = (f"You have used {share['used']} of {share['cap']} routine wakes. "
                      f"Your share next has room at {share['next_free_at']}. Until then routine events wait for your "
                      "backstop timer or, without one, your next check-in. Confirmed actions still wake you.")
    text, represented = render_digest(batch_id, selected, reservation_class, notice)
    if not represented and reservation_class == "action":
        return None
    owner["pending"] = {"id": batch_id, "status": "ready" if owner["family"] == "claude" else "queued",
                        "created_at": now, "message": text, "class": reservation_class}
    owner["last_sent"] = now
    attempt["cards"] = sorted({card_key(event) for event in represented})
    if reservation_class == "action":
        # Expiring a Claude batch can release ordinary reservations. A fleet
        # escalation or fallback is a one-off for the live episode.
        owner["pending"]["action_keys"] = list(dict.fromkeys(
            key for event in represented if not event.get("fleet_attention")
            for key in (event["wake_episode"], event["id"])))
        attempt["event_ids"] = [event["id"] for event in represented]
        for event in represented:
            state["seen_actions"][event["wake_episode"]] = now
            state["seen_actions"][event["id"]] = now
            if scope == "fleet":
                # A pending escalation can outlive the lifecycle replay window.
                state.setdefault("fleet_actions", {})[event["wake_episode"]] = now
    else:
        owner["seen"].update({event["id"]: now for event in selected})
        broadcasts = {event["id"]: now for event in selected if fleet_broadcast(event)}
        for other in same_chat:
            other["seen"].update(broadcasts)
    state["attempts"].append(attempt)
    # Reserve before either native side effect. An ambiguous failure must
    # never be retried into an accumulating queue.
    return [dict(owner, scope=scope, batch_id=batch_id, text=text)] if owner["family"] == "codex" else []


def waiter_lock(session):
    key = hashlib.sha256(session.encode()).hexdigest()
    return directory() / (key + ".waiter.lock")


def transport_ready(owner):
    if owner["family"] != "claude":
        return True
    try:
        with waiter_lock(owner["session"]).open("r") as lock:
            fcntl.flock(lock, fcntl.LOCK_SH | fcntl.LOCK_NB)
    except BlockingIOError:
        return True
    except FileNotFoundError:
        pass
    return False


def flush(ready=lambda owner: True):
    if not (directory() / "state.json").exists() or os.environ.get("AUTOMETTA_WAKEUPS") == "0":
        return
    snapshot = load()
    if not snapshot["enabled"]:
        return
    repo_paths = repos()
    eligible = records(repo_paths)
    with locked() as state:
        jobs = dispatch(state, eligible, time.time(), ready, repo_paths)
        save(state)
    for job in jobs:
        try:
            native_queue(job, job["text"])
        except Exception as exc:
            with locked() as state:
                owner = state["owners"].get(job["scope"], {})
                pending = owner.get("pending")
                if pending and pending["id"] == job["batch_id"] and pending["status"] == "queued":
                    owner["error"] = type(exc).__name__
                    pending["status"] = "failed"
                    finish_delivery(state, job["batch_id"], "failed", time.time())
                    save(state)


def take_claude(state, session, now, armed_boundary=None):
    if not state["enabled"]:
        return None
    for owner in state["owners"].values():
        if owner["family"] != "claude" or owner["session"] != session or not live(owner, now):
            continue
        pending = owner.get("pending")
        if pending and pending["status"] == "ready":
            if now - pending["created_at"] > MAX_AGE:
                # Ready is written before the native side effect. A returning
                # listener can release it and let the broker recheck live events.
                # Keep attempt history and never replay a delivered batch.
                if pending.get("class") == "action" and "action_keys" not in pending:
                    owner["error"] = "expired_undelivered_wake"
                    pending["status"] = "expired"
                    return None
                for key in pending.get("action_keys", []):
                    if state["seen_actions"].get(key) == pending["created_at"]:
                        del state["seen_actions"][key]
                finish_delivery(state, pending["id"], "unclaimed", now)
                owner["pending"] = None
                return None
            pending["status"] = "delivered"
            pending["armed_boundary"] = armed_boundary
            finish_delivery(state, pending["id"], "received", now)
            return pending["message"]
    return None


def waiter_seconds(state, session, now):
    ends = (owner["expires_at"] for owner in state["owners"].values()
            if chat_key(owner) == ("claude", session) and live(owner, now))
    return max(0, max(ends, default=now) - now - 30)


def wait(payload):
    if scheduled_checkin(payload) or not (directory() / "state.json").exists() or not interactive(payload):
        return 0
    observe(payload, "claude", blocking=True)
    session = payload["session_id"]
    with waiter_lock(session).open("a") as lock:
        # Serialise acquisition with the broker's brief shared-lock probe.
        with locked(blocking=True):
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        while True:
            if os.environ.get("AUTOMETTA_WAKEUPS") == "0":
                return 0
            try:
                with locked() as state:
                    now = time.time()
                    remaining = waiter_seconds(state, session, now)
                    if not state["enabled"] or not remaining:
                        return 0
                    ready = any(o["session"] == session and (o.get("pending") or {}).get("status") == "ready"
                                for o in state["owners"].values())
                    text = take_claude(state, session, now, boundary(payload))
                    if ready:
                        save(state)
                if text:
                    print(text, file=sys.stderr, flush=True)
                    return 2
            except BlockingIOError:
                state = load()
                remaining = waiter_seconds(state, session, time.time())
                if not state["enabled"] or not remaining:
                    return 0
            time.sleep(min(2, remaining))


def renew(state, now):
    lines = []
    for scope, owner in state["owners"].items():
        if owner.get("closed"):
            reason = "closed"
        elif owner["expires_at"] <= now:
            reason = "lapsed"
        elif owner.get("error"):
            reason = "delivery error latched"
        else:
            owner["expires_at"] = max(owner["expires_at"], now + LEASE)
            if owner.get("lease_until", 0) > now:
                owner["lease_until"] = owner["expires_at"]
            end = datetime.fromtimestamp(owner["expires_at"], timezone.utc)
            lines.append(f"renewed {scope} until {end:%Y-%m-%dT%H:%M:%SZ}")
            continue
        lines.append(f"not renewed {scope}: {reason}")
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("enable", "disable", "status", "acknowledge", "flush", "hook", "wait",
                                            "limits", "renew", "release"))
    parser.add_argument("family", nargs="?", choices=("claude", "codex"))
    parser.add_argument("--session")
    parser.add_argument("--lease-until", metavar="UTC")
    parser.add_argument("--repo", type=Path)
    parser.add_argument("--fleet", action="store_true")
    parser.add_argument("--run", metavar="RUN_ID", help="register for one run within the repo")
    parser.add_argument("--socket")
    parser.add_argument("--batch")
    parser.add_argument("--set", action="append", default=[], metavar="NAME=VALUE", dest="chosen")
    parser.add_argument("--clear", action="store_true")
    args = parser.parse_args()
    thread = os.environ.get("CODEX_THREAD_ID")
    family = args.family or ("codex" if thread else None)
    session = args.session or (thread if family == "codex" else None)
    if args.run is not None and (args.command != "enable" or args.fleet or not (family and session)):
        parser.error("--run requires enable with a chat family and session id for a repo")
    lease_until = None
    if args.lease_until is not None:
        if args.command != "enable" or not (family and session):
            parser.error("--lease-until requires enable with a chat family and session id")
        try:
            lease_until = parse_lease_until(args.lease_until, time.time())
        except ValueError as exc:
            parser.error(str(exc))
    if args.command == "renew":
        if "CLAUDECODE" in os.environ or "CODEX_THREAD_ID" in os.environ:
            parser.error("run renew from an operator terminal outside a chat")
        if os.environ.get("AUTOMETTA_WAKEUPS") == "0" or not (directory() / "state.json").exists():
            parser.error("wake-ups are disabled")
        with locked() as state:
            if not state["enabled"]:
                parser.error("wake-ups are disabled")
            lines = renew(state, time.time())
            save(state)
        for line in lines:
            print(line)
        return 0
    if args.command == "limits":
        if args.chosen or args.clear:
            try:
                set_limits(args.chosen, args.clear)
            except ValueError as exc:
                parser.error(f"{exc}; nothing was changed")
        defaults = {key: globals()[name] for key, (name, _, _) in LIMITS.items()}
        print(json.dumps({"in_force": limits(), "defaults": defaults,
                          "allowed": {key: [low, high] for key, (_, low, high) in LIMITS.items()}}, indent=2))
        return 0
    if args.command in ("hook", "wait"):
        try:
            payload = json.load(sys.stdin)
            if not isinstance(payload, dict) or not args.family:
                return 0
            if args.command == "wait":
                return wait(payload) if args.family == "claude" else 0
            observe(payload, args.family)
        except Exception:
            return 0
        return 0
    if args.command == "flush":
        try:
            flush(transport_ready)
        except Exception:
            pass
        return 0
    if args.command == "status":
        state = load()
        undelivered = [dict(row, id=key) for key, row in state["decisions"].items()
                       if row["status"] != "resolved" and not any(
                           item["outcome"] in ("received", "hook") for item in row["deliveries"])]
        now = time.time()
        print(json.dumps(dict(state, held_routine=read_held_routine(state, now),
                              routine_share=routine_shares(state, now),
                              undelivered_actions=undelivered), indent=2))
        return 0
    scope = None
    run_repo = None
    if args.command == "enable" and session and family:
        if args.fleet:
            scope = "fleet"
        elif args.repo:
            scope = str(args.repo.resolve())
        else:
            scope = scope_for(Path.cwd())
            if scope is None:
                parser.error("outside a subscriber repo, enable requires --repo or --fleet")
        if args.run is not None:
            run_repo = str(Path(scope).resolve())
            rows = queue_rows(read_wake_state(run_repo, "stage_blocked"))
            if not args.run or not rows or not any(row.get("run_id") == args.run for row in rows):
                parser.error("--run must name a run in the repo's queue")
            scope = f"{run_repo}#{args.run}"
    if args.command == "release" and not (args.family and args.session):
        parser.error("release requires a chat family and --session")
    with locked() as state:
        if args.command == "disable":
            state["enabled"] = False
        elif args.command == "acknowledge":
            if not args.session or not args.batch:
                parser.error("acknowledge requires the reviewed session and batch ids")
            matched = False
            for owner in state["owners"].values():
                pending = owner.get("pending")
                if owner["session"] == args.session and pending and pending["id"] == args.batch:
                    owner["pending"] = None
                    owner["error"] = None
                    matched = True
            if not matched:
                raise ValueError("no matching outstanding wake-up")
        elif args.command == "release":
            owned = [owner for owner in state["owners"].values() if chat_key(owner) == (family, session)]
            if not owned:
                raise ValueError("this chat has no owner slots to release or acknowledge")
            if any(owner.get("pending") is not None for owner in owned):
                raise ValueError("this chat has an outstanding wake; acknowledge it before releasing")
            for owner in owned:
                owner.update(closed=True, released=True)
        else:
            state["enabled"] = True
            if scope is not None:
                socket, pid = (args.socket, None) if args.socket else codex_socket() if family == "codex" else (None, None)
                now = time.time()
                owner = register(state, scope, family, session, now, socket, pid, replace=True)
                if lease_until is not None:
                    owner["lease_until"] = owner["expires_at"] = lease_until
                if run_repo is not None:
                    for run_id, previous in run_slots(state["owners"], run_repo).items():
                        other_scope = f"{run_repo}#{run_id}"
                        if other_scope != scope and not live(previous, now) and not previous.get("pending"):
                            del state["owners"][other_scope]
        save(state)
    if args.command == "release":
        print("Released wake-up owner slots for " + session)
    else:
        print("Autometta wake-ups " + ("enabled" if state["enabled"] else "disabled"))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"wake-ups: {type(exc).__name__}: {exc}", file=sys.stderr)
        sys.exit(1)
