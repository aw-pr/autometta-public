"""Durable advisory notices; runtime state remains the authority."""

from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import uuid


RETENTION_SECONDS = 7 * 86400
CATCHUP_SECONDS = 15 * 60
QUOTA_CLEARED = "quota_window_cleared"
CARD_CHANGED_SINCE_QUEUE = "card_changed_since_queue"
BLOCKED_STATUSES = ("stalled", "verifier_failed", "failed")
QUEUE_SUCCESSOR = "queue-successor"
EVIDENCE_WANTED = "evidence_wanted"


def fleet_broadcast(record):
    return record.get("repo") == "fleet" and record.get("kind") == QUOTA_CLEARED


def home():
    for name in ("AUTOMETTA_HOME", "PHAT_CONTROLLER_HOME"):
        if os.environ.get(name):
            return Path(os.environ[name]).expanduser()
    current = Path.home() / ".autometta"
    legacy = Path.home() / ".phat-controller"
    return current if current.exists() or not legacy.exists() else legacy


def event_id(repo, kind, episode, stage):
    return hashlib.sha256(json.dumps([repo, kind, episode, stage]).encode()).hexdigest()


def emit(repo, kind, episode, stage="", **details):
    try:
        repo = "fleet" if repo is None else str(Path(repo).resolve())
        key = event_id(repo, kind, episode, stage)
        directory = home() / "lifecycle-events"
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        path = directory / (key + ".json")
        if path.exists():
            return path
        record = dict(id=key, repo=repo, kind=kind, stage=stage,
                      created_at=datetime.now(timezone.utc).isoformat(), **details)
        fd, temporary = tempfile.mkstemp(dir=directory, prefix=".event-")
        try:
            with os.fdopen(fd, "w") as output:
                json.dump(record, output, ensure_ascii=True)
            # A hard link publishes complete bytes without replacing an episode
            # another producer has already published.
            try:
                os.link(temporary, path)
            except FileExistsError:
                pass
        finally:
            os.unlink(temporary)
        cutoff = time.time() - RETENTION_SECONDS
        for old in directory.glob("*.json"):
            if old.stat().st_mtime < cutoff:
                old.unlink(missing_ok=True)
        return path
    except Exception:
        pass


def records(repos):
    allowed = {str(Path(repo).resolve()) for repo in repos}
    notices = []
    cutoff = time.time() - RETENTION_SECONDS
    for path in (home() / "lifecycle-events").glob("*.json"):
        try:
            if path.stat().st_mtime < cutoff:
                continue
            record = json.loads(path.read_text())
            if ((record["repo"] in allowed or fleet_broadcast(record)) and isinstance(record.get("created_at"), str)
                    and isinstance(record.get("id"), str) and isinstance(record.get("kind"), str)):
                notices.append(dict(record, path=str(path), record_type="lifecycle"))
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return sorted(notices, key=lambda item: (item["created_at"], item["id"]))


def actionable(record):
    if record.get("kind") == CARD_CHANGED_SINCE_QUEUE:
        return False
    return (record.get("kind") in ("stage_blocked", "run_blocked", "stage_awaiting_integration", "stage_finished", EVIDENCE_WANTED)
            or str(record.get("result", "")).lower() in ("fail", "partial", "unknown", "failed", "verifier_failed", "stalled"))


def completed_history(notices, now, stage_rows):
    """Select old, closed notices and collect parked and superseded stage history."""
    landed = {}
    finished = {}
    dated = []
    by_stage = {}
    for record in notices:
        if record.get("record_type") != "lifecycle":
            continue
        created = None
        try:
            stamp = datetime.fromisoformat(record["created_at"].replace("Z", "+00:00"))
            if stamp.tzinfo is not None:
                created = stamp.timestamp()
        except (ValueError, TypeError):
            pass
        repo, stage = record["repo"], record.get("stage")
        if isinstance(stage, str) and stage and not fleet_broadcast(record):
            by_stage.setdefault((repo, stage), []).append((record, created))
        if created is None:
            continue
        dated.append((record, created))
        key = (repo, record.get("run_id"), stage)
        if record["kind"] == "stage_landed":
            landed[key] = max(landed.get(key, float("-inf")), created)
        if record["kind"] == "run_finished" and record.get("run_id"):
            run = key[:2]
            finished[run] = max(finished.get(run, float("-inf")), created)
    closed = set()
    for record, created in dated:
        if fleet_broadcast(record):
            continue
        if created > now - CATCHUP_SECONDS:
            continue
        key = (record["repo"], record.get("run_id"), record.get("stage"))
        stage_closed = bool(record.get("stage")) and landed.get(key, float("-inf")) >= created
        run_closed = bool(record.get("run_id")) and finished.get(key[:2], float("-inf")) >= created
        if (record["kind"] in ("stage_landed", "run_finished") or stage_closed
                or (run_closed and not actionable(record))):
            closed.add(record["path"])
    collapsed_stages = {}
    for key, history in by_stage.items():
        row = stage_rows.get(key, {})
        status = row.get("status")
        fix_loop = row.get("fix_loop")
        starts, finishes = set(), set()
        for record, _ in history:
            role, _, event = record["kind"].rpartition("_")
            agent = record.get("agent_id")
            if isinstance(agent, str) and agent:
                if event == "started":
                    starts.add((role, agent))
                elif event == "finished":
                    finishes.add((role, agent))
        live = bool(starts - finishes) or (isinstance(fix_loop, dict) and fix_loop.get("state") == "open")
        collapse = status == "superseded" or (status in BLOCKED_STATUSES and not live)
        ordered = sorted((entry for entry in history if entry[1] is not None),
                         key=lambda entry: (entry[1], entry[0]["id"]), reverse=True)
        latest_worker = next((created for record, created in ordered if record["kind"] == "worker_started"),
                             float("-inf"))
        keep = next((record["path"] for record, _ in ordered if actionable(record)), None)
        if collapse:
            collapsed_stages[key] = (status, history)
        for record, created in ordered:
            if created > now - CATCHUP_SECONDS:
                continue
            if created < latest_worker or (collapse and (status == "superseded" or record["path"] != keep)):
                closed.add(record["path"])
    return closed, collapsed_stages


def history_summary(notices, collapsed_stages):
    repos = {record["repo"] for record in notices}
    runs = {(record["repo"], record.get("run_id") or record["id"])
            for record in notices if record["kind"] == "run_finished"}
    stages = {(record["repo"], record.get("run_id"), record.get("stage"))
              for record in notices if record["kind"] == "stage_landed"}
    lines = [f"Catch-up: summarised {len(notices)} completed-history lifecycle notice(s) across "
             f"{len(repos)} project(s): {len(runs)} finished run(s), {len(stages)} landed stage(s). "
             f"Historical detail remains in {home() / 'lifecycle-events'}."]
    condensed_stages = {(record["repo"], record.get("stage")) for record in notices}
    for repo, stage in sorted(collapsed_stages.keys() & condensed_stages):
        status, history = collapsed_stages[repo, stage]
        attempts = sum(record["kind"] == "worker_started" for record, _ in history)
        verdict, _ = max(
            ((record, created) for record, created in history
             if created is not None and record["kind"] in ("verifier_finished", "worker_finished")),
            key=lambda entry: (entry[0]["kind"] == "verifier_finished", entry[1], entry[0]["id"]),
            default=({}, None),
        )
        evidence = verdict.get("evidence") or Path(repo) / "state/state.yaml"
        lines.append(f"Stage {stage} in {repo}: {status}; {attempts} attempt(s) on record; "
                     f"last verdict {verdict.get('result') or 'none'}; evidence {evidence}")
    return "\n".join(lines)


def agent_event(repo, doc, finished=False):
    try:
        _agent_event(repo, doc, finished)
    except Exception:
        pass


def agent_run_id(repo, doc, stage):
    if doc.get("run_id"):
        return doc["run_id"]
    try:
        import yaml
    except ImportError:
        return None
    try:
        state = yaml.safe_load((Path(repo) / "state/state.yaml").read_text())
        return next((item.get("run_id") for item in state.get("stages", [])
                     if item.get("id") == stage), None)
    except (OSError, ValueError, TypeError, AttributeError, yaml.YAMLError):
        return None


def agent_stage(doc):
    return doc.get("stage_id") or Path(doc.get("card_path") or "unknown").stem


def verifier_collected(repo, stage, row):
    pid = row.get("verifier_pid")
    if not str(pid).isascii() or not str(pid).isdigit():
        return
    path = Path(repo) / "state/active-agents" / f"{pid}.json"
    if not path.is_file():
        return
    doc = json.loads(path.read_text())
    if (doc.get("role") == "verifier" and str(doc.get("pid")) == str(pid)
            and agent_stage(doc) == stage):
        doc.setdefault("outcome", "exited")
        agent_event(repo, doc, finished=True)


def _agent_event(repo, doc, finished):
    role = doc.get("role")
    if role not in ("worker", "verifier", "fixer", "referee"):
        return
    stage = agent_stage(doc)
    episode = doc.get("agent_id") or f'{doc.get("pid")}:{doc.get("started_at")}'
    evidence = doc.get("log_path") or "state/active-agents"
    result = "started"
    if finished:
        result = "unknown"
        candidates, key, accepted = {
            "worker": ([f"state/envelopes/{stage}.json", f"state/handoffs/{stage}.json"], "status", ("pass", "partial", "fail")),
            "verifier": ([f"state/verifiers/{stage}.json"], "overall", ("PASS", "FAIL")),
            "referee": ([doc["ruling"]] if doc.get("ruling") else [], "kind",
                        ("reverify", "correct", "tighten", "rebrief", "amend", "park")),
            "fixer": ([f"state/fixers/{stage}.json"], "status", ("fixed", "dispute", "blocked")),
        }[role]
        for relative in candidates:
            path = Path(repo) / relative
            try:
                started = datetime.fromisoformat(doc["started_at"].replace("Z", "+00:00")).timestamp()
                if path.stat().st_mtime < started:
                    continue
                artifact = json.loads(path.read_text())
                if not isinstance(artifact, dict):
                    continue
                verdict = artifact.get(key)
                if verdict in accepted:
                    result, evidence = verdict, str(path)
                    break
            except (OSError, ValueError, KeyError, TypeError, AttributeError):
                continue
    summary = f'{role.capitalize()} {"finished" if finished else "started"}: {result}'
    if finished and result == "unknown":
        summary += "; process exited without a fresh verdict; success is unconfirmed"
    elif finished and role == "fixer":
        summary = f"Fixer finished: claimed {result}; collection pending"
    emit(repo, f'{role}_{"finished" if finished else "started"}', episode, stage,
         summary=summary, result=result, evidence=evidence,
         card=doc.get("card_path"), agent_id=episode, outcome=doc.get("outcome"),
         run_id=agent_run_id(repo, doc, stage))


def run_finished(items):
    return any(s.get("status") == "completed" for s in items) and all(
        s.get("status") in ("completed", "superseded") and
        (s.get("integration") or {}).get("state") != "awaiting" for s in items)


def is_timestamp(value):
    if not isinstance(value, str):
        return False
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).tzinfo is not None
    except ValueError:
        return False


def stage_notice_episode(kind, stage):
    if kind == "stage_blocked":
        return [stage.get("started_at"), stage.get("verifier_started_at"), stage.get("status")]
    integration = stage.get("integration") or {}
    commit = integration.get("rebased_tip") or integration.get("head") or stage.get("commit")
    return [stage.get("started_at"), stage.get("completed_at"), commit,
            integration.get("state", "unrecorded")]


def stage_wake_episode(kind, stage):
    if kind == EVIDENCE_WANTED:
        wait = stage.get("evidence_wait")
        if (stage.get("status") != "in_progress" or not isinstance(wait, dict)
                or wait.get("worker_started_at") != stage.get("started_at")
                or not is_timestamp(wait.get("since")) or not wait.get("escalation")):
            return None
        return [stage.get("run_id"), wait["worker_started_at"], wait["candidate_tree"], wait["escalation"]]
    notice = stage_notice_episode(kind, stage)
    if kind == "stage_blocked":
        if stage.get("status") not in BLOCKED_STATUSES or not any(
                is_timestamp(stage.get(key)) for key in ("blocked_at", "started_at", "verifier_started_at")):
            return None
        return [stage.get("run_id"), *notice, stage.get("blocked_at"),
                stage.get("verifier_attempts"), stage.get("repair_attempts")]
    _, completed, commit, outcome = notice
    expected = "merged" if kind == "stage_landed" else "awaiting"
    if (stage.get("status") != "completed" or outcome != expected or not is_timestamp(completed)
            or not isinstance(commit, str) or not re.fullmatch(r"[0-9a-f]{7,40}", commit)):
        return None
    return [stage.get("run_id"), *notice, stage.get("verifier_started_at"), stage.get("verifier_attempts")]


def halt_episode(budget):
    return [budget.get("halted_at"), budget.get("halt_reason")]


def publish_operator_hold_change(repo, before, released_detail):
    evidence = Path(repo).resolve() / "state/budget.json"
    after = json.loads(evidence.read_text()).get("operator_hold") or {}
    before = before or {}
    state, at = after.get("state"), after.get("at")
    if (state, at) == (before.get("state"), before.get("at")):
        return
    if state == "held":
        summary = f'Operator hold: held since {after["held_at"]}'
    elif state == "scheduled":
        summary = f"Operator hold: cutoff at {at}"
    elif state == "armed":
        summary = "Operator hold: armed for the next pause"
    else:
        state, at = "released", before.get("at")
        summary = f"Released operator hold: {released_detail}"
    details = {"at": at} if at else {}
    emit(repo, "operator_hold_changed", uuid.uuid4().hex, state=state, summary=summary,
         evidence=str(evidence), wake_action=False, **details)


def publish_operator_hold_refusal(repo, stage, held_at):
    evidence = Path(repo).resolve() / "state/budget.json"
    queue = read_queue_state(repo) or {}
    run_id = next((row.get("run_id") for row in queue.get("stages", []) if row.get("id") == stage), None)
    if emit(repo, "operator_hold_refused", uuid.uuid4().hex, stage, run_id=run_id,
            held_at=held_at, summary=f"Operator hold since {held_at} refused a start for {stage}",
            evidence=str(evidence), wake_action=False):
        print("true")


def publish_dispatch_pause(repo, pause):
    episode = pause["id"]
    until, window, reason = (pause[key] for key in ("until_epoch", "window", "reason"))
    evidence = str(Path(repo) / "state/budget.json")
    if not pause.get("notified"):
        if not emit(repo, "dispatch_paused", episode, until_epoch=until, window=window, reason=reason,
                    summary=f"Dispatch paused until epoch {until} ({window}): {reason}",
                    evidence=evidence, wake_action=False):
            return
    started = pause.get("started")
    if started:
        role, stage = started["role"], started["stage"]
        if emit(repo, "dispatch_resumed", episode, stage, role=role,
                summary=f"Dispatch resumed: {role} started for {stage}",
                evidence=evidence, wake_action=False):
            print(f"resumed\t{episode}")
            return
    if not pause.get("notified"):
        print(f"paused\t{episode}")


def read_queue_state(repo):
    try:
        path = Path(repo) / "state/state.yaml"
        if path.is_file():
            return json.loads(subprocess.check_output(["yq", "-o=json", ".", str(path)],
                                                      stderr=subprocess.DEVNULL, timeout=5))
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def read_wake_state(repo, kind):
    if kind != "run_blocked":
        return read_queue_state(repo)
    try:
        return json.loads((Path(repo) / "state/budget.json").read_text())
    except (OSError, ValueError):
        return None


def live_wake_episode(record, state):
    """Return the canonical id only when the notice still matches its decision."""
    if not isinstance(state, dict):
        return None
    kind, stage_id = record["kind"], record.get("stage", "")
    if kind == "run_blocked":
        episode = halt_episode(state)
        halted_at, reason = episode
        if (state.get("halted") is not True or not is_timestamp(halted_at)
                or not isinstance(reason, str) or not reason or stage_id):
            return None
        if reason == "token-cap":
            queue = read_queue_state(record["repo"])
            stages = queue.get("stages") if isinstance(queue, dict) else None
            if (not isinstance(stages, list) or not all(isinstance(row, dict) for row in stages)
                    or not any(row.get("status") in ("pending", "in_progress") for row in stages)):
                return None
        old_episode = episode
    else:
        stages = state.get("stages")
        if not isinstance(stages, list) or not all(isinstance(row, dict) for row in stages):
            return None
        matches = [row for row in stages if row.get("id") == stage_id]
        if len(matches) != 1 or matches[0].get("run_id") != record.get("run_id"):
            return None
        stage = matches[0]
        if stage.get("integration") is not None and not isinstance(stage["integration"], dict):
            return None
        if kind == "stage_landed":
            if (stage.get("landing_action") != QUEUE_SUCCESSOR or stage is not stages[-1]
                    or not stage.get("run_id") or any(
                        row.get("run_id") == stage["run_id"] and row.get("status") in ("pending", "in_progress")
                        for row in stages[:-1])):
                return None
        episode = stage_wake_episode(kind, stage)
        if episode is None:
            return None
        old_episode = None if stage.get("blocked_at") and kind == "stage_blocked" else stage_notice_episode(kind, stage)
    key = event_id(record["repo"], kind, episode, stage_id)
    if record["id"] == key:
        return key
    if not record.get("wake_action") and old_episode is not None:
        if record["id"] == event_id(record["repo"], kind, old_episode, stage_id):
            return key
    return None


def fix_loop_changes(repo, previous, stage):
    loop = stage.get("fix_loop") or {}
    opened = loop.get("opened_at")
    if not opened:
        return
    prior = previous.get("fix_loop") or {}
    run_id = stage.get("run_id")
    episode = [run_id, opened]
    was_open = prior.get("state") == "open" and [previous.get("run_id"), prior.get("opened_at")] == episode
    evidence = str(Path(repo) / "state/state.yaml")
    if loop.get("state") == "open" and not was_open:
        emit(repo, "fix_loop_opened", episode, stage["id"], run_id=run_id,
             summary="Fix loop opened", evidence=evidence, wake_action=False)
    elif loop.get("state") == "closed" and was_open:
        reason = loop.get("reason")
        emit(repo, "fix_loop_closed", episode, stage["id"], run_id=run_id, reason=reason,
             summary=f"Fix loop closed ({reason})", evidence=evidence, wake_action=False)


def stage_changes(repo, before, after):
    old = {s["id"]: s for s in before.get("stages", [])}
    stages = after.get("stages", [])
    for stage in stages:
        previous = old.get(stage["id"], {})
        fix_loop_changes(repo, previous, stage)
        integration = stage.get("integration") or {}
        previous_integration = previous.get("integration") or {}
        status = stage.get("status")
        if status in BLOCKED_STATUSES and previous.get("status") != status:
            kind = "stage_blocked"
            episode = stage_wake_episode(kind, stage)
            emit(repo, kind, episode or stage_notice_episode(kind, stage), stage["id"],
                 summary=f"Stage needs attention: {status}", result=status, wake_action=bool(episode),
                 run_id=stage.get("run_id"),
                 evidence=str(Path(repo) / "state/state.yaml"))
        if status != "completed":
            continue
        if previous.get("status") == status and previous_integration.get("state") == integration.get("state"):
            continue
        outcome = integration.get("state", "unrecorded")
        commit = integration.get("rebased_tip") or integration.get("head") or stage.get("commit")
        if outcome == "merged":
            kind, summary = "stage_landed", f"Stage landed: {commit or 'commit unavailable'}"
        elif outcome == "awaiting":
            kind, summary = "stage_awaiting_integration", "Verifier PASS; awaiting integration, not landed"
        else:
            kind, summary = "stage_finished", "Stage completed; integration was not recorded"
        details = {}
        if kind in ("stage_landed", "stage_awaiting_integration") and stage.get("operator_criteria"):
            details["operator_criteria"] = stage["operator_criteria"]
            summary += ". The operator has criteria to check (" + ", ".join(stage["operator_criteria"]) + ")."
        landing_action = stage.get("landing_action") if kind == "stage_landed" else None
        episode = (stage_wake_episode(kind, stage)
                   if kind == "stage_awaiting_integration" or landing_action == QUEUE_SUCCESSOR else None)
        emit(repo, kind, episode or stage_notice_episode(kind, stage),
             stage["id"], summary=summary, commit=commit, integration=outcome, run_id=stage.get("run_id"),
             wake_action=bool(episode), landing_action=landing_action,
             evidence=str(Path(repo) / "state/state.yaml"), **details)
    for run_id in {s.get("run_id") for s in stages}:
        current = [s for s in stages if s.get("run_id") == run_id]
        previous = [s for s in before.get("stages", []) if s.get("run_id") == run_id]
        if previous and run_finished(current) and not run_finished(previous):
            emit(repo, "run_finished", [run_id, [[s["id"], s.get("completed_at"), s.get("commit")] for s in current]],
                 summary=f'Run {run_id or "(legacy)"} finished: all remaining stages completed; none awaiting integration',
                 run_id=run_id, evidence=str(Path(repo) / "state/state.yaml"))


def main():
    try:
        mode, repo, *args = sys.argv[1:]
        if mode == "state":
            stage_changes(repo, json.loads(Path(args[0]).read_text()), json.loads(Path(args[1]).read_text()))
        elif mode == "evidence-wanted":
            stage, path = args
            row = next(s for s in read_queue_state(repo)["stages"] if s["id"] == stage)
            episode = stage_wake_episode(EVIDENCE_WANTED, row)
            if episode and row["evidence_wait"]["escalation"] == Path(path).stem:
                emit(repo, EVIDENCE_WANTED, episode, stage, run_id=row.get("run_id"),
                     summary="Verifier waiting for chat evidence", evidence=path, wake_action=True)
        elif mode == "leak-guard-masked":
            stage, tree = args
            row = json.load(sys.stdin)
            episode = [row.get("run_id"), row.get("started_at"), row.get("fixer_round"), tree]
            emit(repo, "leak_guard_masked", episode, stage, run_id=row.get("run_id"),
                 summary="Leak guard masked: the dispatch base already holds findings; this candidate adds none",
                 evidence=str(Path(repo) / "state/logs" / f"{stage}-leak-guard.log"),
                 wake_action=False)
        elif mode == "card-changed":
            revision, stage, run_id, summary, card = args
            emit(repo, CARD_CHANGED_SINCE_QUEUE, revision, stage, run_id=run_id or None,
                 summary=summary, evidence=card, wake_action=False)
        elif mode == "halt":
            budget = json.loads((Path(repo) / "state/budget.json").read_text())
            if budget.get("halted") is not True:
                return
            emit(repo, "run_blocked", halt_episode(budget), wake_action=True,
                 summary=f'Run blocked: {budget.get("halt_reason", "unknown")}',
                 evidence=str(Path(repo) / "state/budget.json"))
        elif mode == "dispatch-pause":
            publish_dispatch_pause(repo, json.load(sys.stdin))
        elif mode == "operator-hold-changed":
            publish_operator_hold_change(repo, json.load(sys.stdin), args[0])
        elif mode == "operator-hold-refused":
            publish_operator_hold_refusal(repo, *args)
        elif mode == "fleet-tick-unloaded":
            stamp, = args
            waiting = json.load(sys.stdin)
            pending, in_progress = waiting["pending"], waiting["in_progress"]
            parts = [f"Fleet tick was unloaded at {stamp}."]
            if pending:
                parts.append(f"Pending: {', '.join(pending)}.")
            if in_progress:
                parts.append(f"In progress: {', '.join(in_progress)}.")
            parts.append("Run autometta status to see whether the tick is loaded now.")
            emit(repo, "fleet_tick_unloaded", uuid.uuid4().hex,
                 pending=pending, in_progress=in_progress, wake_action=False,
                 summary=" ".join(parts))
        elif mode == "verifier-collected":
            verifier_collected(repo, args[0], json.load(sys.stdin))
        elif mode == "fixer-collected":
            stage, round_number, started, claimed, collected, reason, evidence = args
            round_number = int(round_number)
            claimed = claimed if claimed in ("fixed", "dispute", "blocked") else None
            summary = f"Fixer round {round_number} collected: {collected}; the fixer claimed {claimed or 'nothing'}"
            if reason:
                summary += f"; reason: {reason}"
            emit(repo, "fixer_collected", [round_number, started], stage,
                 round=round_number, claimed=claimed, collected=collected, reason=reason or None,
                 evidence=evidence, summary=summary, wake_action=False,
                 run_id=agent_run_id(repo, {}, stage))
    except Exception:
        pass


if __name__ == "__main__":
    main()
