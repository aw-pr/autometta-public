#!/usr/bin/env python3
"""Append-only stage events and totals derived from dispatch spend."""

import argparse
from collections import defaultdict
from datetime import datetime, timezone
from decimal import Decimal
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import time

from reassessment import failure_details, field, fixer_round_limit, split_verifier_criteria


LEDGER_NAME = "attempts.jsonl"
LANDING_SUMMARY = ("commit", "total_tokens", "cost_usd_est", "unread_rows", "unpriced_rows")
VERDICTS = {"PASS": "P", "FAIL": "F"}


def utc_now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def ledger_path(repo, stage):
    if not stage or stage in (".", "..") or Path(stage).name != stage:
        raise ValueError("invalid stage id")
    return Path(repo) / "state" / "uat" / stage / LEDGER_NAME


def numbered_objects(lines):
    for number, line in enumerate(lines, 1):
        try:
            row = json.loads(line)
        except (ValueError, UnicodeError):
            continue
        if isinstance(row, dict):
            yield number, row


def json_objects(lines):
    for _, row in numbered_objects(lines):
        yield row


def file_objects(path, reader=json_objects):
    try:
        with path.open("rb") as stream:
            yield from reader(stream)
    except FileNotFoundError:
        return


def event_line(stage, payload, seq, previous_attempt, source, timestamp=None):
    return {
        **payload,
        "v": 1,
        "seq": seq,
        "ts": timestamp or utc_now(),
        "stage": stage,
        "attempt": previous_attempt + (payload["event"] == "worker_started"),
        "source": source,
    }


def encode_line(row):
    return (json.dumps(row, ensure_ascii=True, allow_nan=False) + "\n").encode()


def append_bytes(stream, data):
    if os.write(stream.fileno(), data) != len(data):
        raise OSError("short attempt ledger write")


def lock_for_append(stream):
    # Panel members can register together. Bound the wait so a stopped
    # writer cannot hold up a stage transition.
    deadline = time.monotonic() + 1
    while True:
        try:
            fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return
        except BlockingIOError:
            if time.monotonic() >= deadline:
                raise TimeoutError("attempt ledger is locked") from None
            time.sleep(0.01)


def append(repo, stage, payload, *, timestamp=None):
    if not isinstance(payload, dict):
        raise ValueError("append requires a JSON object")
    for field in ("event", "key"):
        if not isinstance(payload.get(field), str) or not payload[field]:
            raise ValueError(f"append requires a non-empty {field}")
    path = ledger_path(repo, stage)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a+b") as stream:
        # Hold the inode lock across the key check, sequence calculation and append.
        lock_for_append(stream)
        stream.seek(0)
        rows = list(json_objects(stream))
        if any(row.get("key") == payload["key"] for row in rows):
            return
        size = stream.seek(0, os.SEEK_END)
        if size:
            stream.seek(-1, os.SEEK_END)
        separator = b"\n" if size and stream.read(1) != b"\n" else b""
        attempts = sum(row.get("event") == "worker_started" for row in rows)
        row = event_line(stage, payload, len(rows) + 1, attempts, "live", timestamp)
        append_bytes(stream, separator + encode_line(row))


def read(repo, stage):
    return file_objects(ledger_path(repo, stage))


def cost_rows(repo):
    return file_objects(Path(repo) / "state" / "cost-log.jsonl")


def sum_cost_rows(rows):
    by_role = defaultdict(int)
    role_counts = defaultdict(int)
    priced = []
    unread_rows = unpriced_rows = 0
    for row in rows:
        tokens = row.get("total_tokens")
        cost = row.get("cost_usd_est")
        role = row.get("role") or "unknown"
        by_role[role] += tokens if tokens is not None else 0
        role_counts[role] += 1
        unread_rows += tokens is None
        unpriced_rows += cost is None
        if cost is not None:
            priced.append(cost)
    return {
        "tokens": sum(by_role.values()),
        "cost_usd_est": float(sum(Decimal(str(cost)) for cost in priced)) if priced else None,
        "attempts": role_counts["worker"],
        "fixer_rounds": role_counts["fixer"],
        "by_role": dict(by_role),
        "unread_rows": unread_rows,
        "unpriced_rows": unpriced_rows,
    }


def total(repo, stage):
    return sum_cost_rows(row for row in cost_rows(repo) if row.get("stage_id") == stage)


def fix_loop_cost_rows(repo, stage, offset):
    try:
        stream = (repo / "state" / "cost-log.jsonl").open("rb")
    except FileNotFoundError:
        return
    with stream:
        stream.seek(offset)
        for row in json_objects(stream):
            if (row.get("stage_id") == stage and type(row.get("total_tokens")) is int
                    and row["total_tokens"] >= 0):
                yield row


def fix_loop_spend(repo, stage, offset):
    return sum(row["total_tokens"] for row in fix_loop_cost_rows(repo, stage, offset)
               if row.get("role") in ("fixer", "verifier", "referee"))


def fix_loop_forecast(repo, stage, offset, remaining):
    fixer_tokens = max((row["total_tokens"] for row in fix_loop_cost_rows(repo, stage, offset)
                        if row.get("role") == "fixer"), default=None)
    if fixer_tokens is None:
        return None
    verifier_tokens = max((row["total_tokens"] for row in fix_loop_cost_rows(repo, stage, 0)
                           if row.get("role") == "verifier"), default=0)
    return {
        "remaining_tokens": remaining,
        "projected_tokens": fixer_tokens + verifier_tokens,
        "fixer_tokens": fixer_tokens,
        "verifier_tokens": verifier_tokens,
    }


def landing_figures(totals):
    if not totals["by_role"]:
        return {}
    figures = {"total_tokens": str(totals["tokens"]) + ("+" if totals["unread_rows"] else "")}
    if totals["cost_usd_est"] is not None:
        cost = Decimal(str(totals["cost_usd_est"]))
        figures["cost_usd_est"] = f"{cost:.2f}" + ("+" if totals["unpriced_rows"] else "")
    return figures


def format_trailers(totals, figures):
    if not figures:
        return []
    attempts = totals["attempts"]
    rounds = totals["fixer_rounds"]
    unread = totals["unread_rows"]
    unpriced = totals["unpriced_rows"]
    counts = [f'{attempts} {"attempt" if attempts == 1 else "attempts"}']
    if rounds:
        counts.append(f'{rounds} fixer {"round" if rounds == 1 else "rounds"}')
    if unread:
        counts.append(f"{unread} unread")
    lines = [f'Autometta-Tokens: {figures["total_tokens"]} ({", ".join(counts)})']
    if "cost_usd_est" in figures:
        line = f'Autometta-Cost-Est: {figures["cost_usd_est"]} USD'
        if unpriced:
            line += f" ({unpriced} unpriced)"
        lines.append(line)
    return lines


def trailers(repo, stage):
    totals = total(repo, stage)
    return format_trailers(totals, landing_figures(totals))


def landed_payload(totals, commit, via):
    return {
        "event": "landed", "key": f"landed:{commit}" if commit else "landed:unknown",
        "commit": commit, "via": via,
        "total_tokens": totals["tokens"],
        **{field: value for field, value in totals.items() if field != "tokens"},
    }


def landing(repo, stage):
    totals = total(repo, stage)
    figures = landing_figures(totals)
    return {
        "trailers": format_trailers(totals, figures),
        "measurements": [f"{field}={value}" for field, value in figures.items()],
        "totals": totals,
    }


def state_rows(repo):
    path = Path(repo) / "state" / "state.yaml"
    if not path.exists():
        return []
    result = subprocess.run(["yq", "-o=json", ".", str(path)], check=True, capture_output=True)
    return (json.loads(result.stdout) or {}).get("stages") or []


def read_card(repo, stage, card):
    fallback = Path(repo) / "stage-cards" / f"{stage}.md"
    path = Path(repo) / card if card else fallback
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        if path == fallback:
            return None
        return read_card(repo, stage, None)
    except (OSError, ValueError):
        return None


def recovery_ceiling(card_text):
    try:
        value = field(card_text, "Recovery attempts")
        return int(value) if value.isascii() and value.isdecimal() else None
    except ValueError:
        return None


def fixer_ceiling(card_text):
    try:
        return fixer_round_limit(card_text)
    except ValueError:
        return None


def valid_cost_row(row):
    if not isinstance(row.get("stage_id"), str) or not isinstance(row.get("role"), (str, type(None))):
        return False
    for field in ("total_tokens", "cost_usd_est"):
        value = row.get(field)
        if value is None:
            continue
        if type(value) not in (int, float) or value < 0 or (type(value) is float and not math.isfinite(value)):
            return False
    return True


def summarise(repo, stages, rows=None):
    if rows is None:
        rows = state_rows(repo)
    cards = {row["id"]: row.get("card") for row in rows}
    grouped = {stage: [] for stage in stages}
    malformed = legacy = 0
    for number, row in file_objects(Path(repo) / "state" / "cost-log.jsonl", numbered_objects):
        # Hand-written rows from before the tick logged spend use stage and
        # tokens_total; they were never part of any stage's attempt cost.
        if "stage_id" not in row and "stage" in row:
            legacy += 1
            continue
        if not valid_cost_row(row):
            if not malformed:
                first = number
            malformed += 1
            continue
        stage = row.get("stage_id")
        if stage in grouped:
            grouped[stage].append(row)
    if malformed:
        print(f"{Path(repo).name}: skipped {malformed} malformed cost rows, first on line {first}", file=sys.stderr)
    if legacy:
        print(f"{Path(repo).name}: ignored {legacy} pre-tick cost rows (stage, tokens_total)", file=sys.stderr)
    summary = {}
    for stage, costs in grouped.items():
        ledger = None
        if ledger_path(repo, stage).exists():
            lines = list(read(repo, stage))
            verdicts = (row.get("verdict") for row in lines if row.get("event") == "verdict")
            landed = next((row for row in reversed(lines) if row.get("event") == "landed"), None)
            card_text = read_card(repo, stage, cards.get(stage))
            ledger = {
                "source": "backfill" if any(row.get("source") == "backfill" for row in lines) else "live",
                "attempts": sum(row.get("event") == "worker_started" for row in lines),
                "ceiling": recovery_ceiling(card_text) if card_text is not None else None,
                "fixer_rounds": sum(row.get("event") == "fixer_round" for row in lines),
                "fixer_ceiling": fixer_ceiling(card_text) if card_text is not None else None,
                "sequence": [VERDICTS[verdict] for verdict in verdicts if verdict in VERDICTS],
                "landed": {field: landed.get(field) for field in LANDING_SUMMARY} if landed else None,
            }
        summary[stage] = {"attempts_ledger": ledger, "stage_totals": sum_cost_rows(costs) if costs else None}
    return summary


def historic_payloads(cost, position, round_number):
    role = cost.get("role")
    identity = cost.get("identity")
    family, pid, started_at = (cost.get(field) for field in ("family", "pid", "started_at"))
    dispatch = cost.get("dispatch_id")
    if isinstance(dispatch, str):
        prefix = f'{cost["stage_id"]}:{role}:'
        if dispatch.startswith(prefix):
            pid_text, _, start_text = dispatch[len(prefix):].partition(":")
            if pid_text.isascii() and pid_text.isdecimal() and start_text:
                pid = int(pid_text) if pid is None else pid
                started_at = started_at or start_text
    result = cost.get("result")
    if role in ("worker", "verifier"):
        event = f"{role}_started"
        yield dict(event=event, key=f"backfill:{position}:{event}", identity=identity,
                   family=family, pid=pid, started_at=started_at)
    if role == "verifier" and result in ("pass", "fail"):
        yield dict(event="verdict", key=f"backfill:{position}:verdict", verdict=result.upper(),
                   verifier=identity, failed=None, report_sha256=None)
    if role == "fixer":
        yield dict(event="fixer_round", key=f"backfill:{position}:fixer_round", round=round_number,
                   fixer=identity, started_at=started_at, result=result, outcome=None, candidate=None, accepted=None)


def append_new_ledger(path, lines):
    data = b"".join(encode_line(line) for line in lines)
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_EXCL, 0o666)
    except FileExistsError:
        return
    with os.fdopen(fd, "ab") as stream:
        lock_for_append(stream)
        # A live append may have won the lock just after exclusive creation.
        if os.fstat(fd).st_size == 0:
            append_bytes(stream, data)


def backfill(repo, stage=None, write=False):
    events = {}
    costs = defaultdict(list)
    attempts = defaultdict(int)
    rounds = defaultdict(int)
    skipped = set()
    ordered = []

    def record(stage_id, payload):
        lines = events[stage_id]
        line = event_line(stage_id, payload, len(lines) + 1, attempts[stage_id], "backfill")
        attempts[stage_id] = line["attempt"]
        lines.append(line)
        ordered.append(line)

    for position, cost in enumerate(cost_rows(repo), 1):
        stage_id = cost.get("stage_id")
        if not stage_id or (stage is not None and stage_id != stage) or stage_id in skipped:
            continue
        if stage_id not in events:
            if os.path.lexists(ledger_path(repo, stage_id)):
                skipped.add(stage_id)
                continue
            events[stage_id] = []
        costs[stage_id].append(cost)
        rounds[stage_id] += cost.get("role") == "fixer"
        for payload in historic_payloads(cost, position, rounds[stage_id]):
            record(stage_id, payload)

    if events:
        for row in state_rows(repo):
            stage_id = row["id"]
            if stage_id in events and row.get("status") == "completed":
                record(stage_id, landed_payload(sum_cost_rows(costs[stage_id]), row.get("commit"), "backfill"))
    if write:
        for stage_id, lines in events.items():
            append_new_ledger(ledger_path(repo, stage_id), lines)
        return []
    return ordered


def record_verdict(repo, stage, report, verifier, card=None):
    data = report.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    artefact = json.loads(data)
    verdict = "PASS" if artefact.get("overall") == "PASS" else "FAIL"
    failures, not_judged, _ = split_verifier_criteria(
        artefact.get("criteria") or [], card or repo / "stage-cards" / f"{stage}.md")
    failed = [{"id": criterion.get("id"), **failure_details(criterion)} for criterion in failures]
    append(repo, stage, dict(event="verdict", key=f"verdict:{digest}", verdict=verdict,
                             verifier=verifier or None, failed=failed, report_sha256=digest,
                             **({"not_judged_criteria": not_judged} if not_judged else {})))


def record_reassessment(repo, stage, decision, by):
    data = decision.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    fields = json.loads(data)
    append(repo, stage, dict(event="reassessed", key=f"reassessed:{digest}", by=by,
                             route=fields["route"], candidate=fields["candidate"], fixer_round=fields.get("fixer_round")))


def record_requeue(repo, stage, pid, by):
    timestamp = utc_now()
    append(repo, stage, dict(event="requeued", key=f"requeued:{timestamp}:{pid}", by=by), timestamp=timestamp)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subcommands = parser.add_subparsers(dest="command", required=True)
    for name in ("append", "read", "total", "trailers", "backfill", "summarise",
                 "verdict", "requeued", "reassessed", "landing", "landed", "fix-loop-spend",
                 "fix-loop-forecast"):
        command = subcommands.add_parser(name)
        command.add_argument("repo", type=Path)
        if name == "summarise":
            command.add_argument("stages", nargs="*")
            command.add_argument("--stage-rows", action="store_true", help="read stage rows from stdin")
        else:
            command.add_argument("stage", **({"nargs": "?"} if name == "backfill" else {}))
        if name == "append":
            command.add_argument("event_json", type=json.loads)
        if name in ("fix-loop-spend", "fix-loop-forecast"):
            command.add_argument("offset", type=int)
        if name == "fix-loop-forecast":
            command.add_argument("remaining", type=int)
        if name == "backfill":
            command.add_argument("--write", action="store_true")
        if name == "verdict":
            command.add_argument("report", type=Path)
            command.add_argument("verifier")
            command.add_argument("--card", type=Path)
        if name == "requeued":
            command.add_argument("pid", type=int)
        if name == "reassessed":
            command.add_argument("decision", type=Path)
        if name in ("requeued", "reassessed"):
            command.add_argument("by")
        if name == "landed":
            command.add_argument("commit")
            command.add_argument("totals", type=json.loads)

    args = parser.parse_args()
    repo = args.repo
    if not repo.is_dir():
        parser.error("repo must be a directory")
    if args.command == "summarise":
        rows = json.load(sys.stdin) if args.stage_rows else None
        stages = [row["id"] for row in rows] if rows is not None else args.stages
        print(json.dumps(summarise(repo, stages, rows)))
        return

    stage = args.stage
    if args.command == "append":
        append(repo, stage, args.event_json)
    elif args.command == "fix-loop-spend":
        print(fix_loop_spend(repo, stage, args.offset))
    elif args.command == "fix-loop-forecast":
        print(json.dumps(fix_loop_forecast(repo, stage, args.offset, args.remaining)))
    elif args.command == "read":
        for line in read(repo, stage):
            print(json.dumps(line))
    elif args.command == "total":
        print(json.dumps(total(repo, stage)))
    elif args.command == "trailers":
        for line in trailers(repo, stage):
            print(line)
    elif args.command == "backfill":
        for line in backfill(repo, stage, args.write):
            print(json.dumps(line))
    elif args.command == "verdict":
        record_verdict(repo, stage, args.report, args.verifier, args.card)
    elif args.command == "requeued":
        record_requeue(repo, stage, args.pid, args.by)
    elif args.command == "reassessed":
        record_reassessment(repo, stage, args.decision, args.by)
    elif args.command == "landing":
        print(json.dumps(landing(repo, stage)))
    elif args.command == "landed":
        append(repo, stage, landed_payload(args.totals, args.commit, "tick"))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        sys.exit(f"attempt ledger: {error}")
