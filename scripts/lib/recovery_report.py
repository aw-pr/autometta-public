"""Measure recovery episodes from verifier receipts and the existing role cost log."""
import argparse
from collections import defaultdict
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile

from reassessment import failure_details, split_verifier_criteria, stage_state
from lifecycle_events import home, RETENTION_SECONDS


def time_of(value):
    parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    return parsed.replace(tzinfo=timezone.utc) if parsed.tzinfo is None else parsed


def observe(repo, stage, report, card=None):
    data = report.read_bytes()
    verdict = json.loads(data)
    directory = repo / "state/uat" / stage / "verification-history"
    if verdict.get("overall") == "PASS" and not directory.is_dir():
        return
    _, row = stage_state(repo, stage)
    receipt = row.get("verifier_completed_receipt")
    if not receipt or not row.get("verifier_completed_at"):
        return
    if hashlib.sha256(data).hexdigest() != receipt["sha256"]:
        raise ValueError("verdict differs from completion receipt")
    dispatch = [row.get("run_id"), row.get("started_at"), receipt["dispatch"]]
    name = hashlib.sha256(json.dumps(dispatch).encode()).hexdigest()
    directory.mkdir(parents=True, exist_ok=True)
    recovery = row.get("reassessment") or {}
    route = None
    if recovery:
        decision = json.loads((repo / recovery["archive"] / "decision.json").read_bytes())
        route = decision["route"]
    failures, not_judged, _ = split_verifier_criteria(
        verdict.get("criteria") or [], card or repo / "stage-cards" / f"{stage}.md")
    item = dict(stage=stage, run=row.get("run_id"), worker_started=row.get("started_at"),
                checked=row["verifier_completed_at"], dispatch=receipt["dispatch"], report_sha256=receipt["sha256"],
                verdict=verdict["overall"], route=route, integrated=(row.get("integration") or {}).get("state"),
                failed_criteria=[c["id"] for c in failures],
                failed_classes=[dict(id=c["id"], **failure_details(c)) for c in failures])
    if not_judged:
        item["not_judged_criteria"] = not_judged
    cost_path = repo / "state/cost-log.jsonl"
    item["cost_rows"] = 0
    if cost_path.exists():
        with cost_path.open() as stream:
            item["cost_rows"] = sum(json.loads(line).get("stage_id") == stage for line in stream)
    with tempfile.NamedTemporaryFile("w", dir=directory, delete=False) as stream:
        json.dump(item, stream)
    try:
        os.link(stream.name, directory / (name + ".json"))
    except FileExistsError:
        pass
    finally:
        os.unlink(stream.name)


def report(repo, since, limit):
    groups = defaultdict(list)
    for path in (repo / "state/uat").glob("*/verification-history/*.json"):
        event = json.loads(path.read_bytes())
        groups[event["stage"], event["run"]].append(event)
    costs = defaultdict(list)
    cost_path = repo / "state/cost-log.jsonl"
    if cost_path.exists():
        for line in cost_path.read_text().splitlines():
            row = json.loads(line)
            costs[row["stage_id"]].append(row)
    launches = defaultdict(list)
    for path in (home() / "lifecycle-events").glob("*.json"):
        event = json.loads(path.read_bytes())
        if event.get("kind") == "worker_started" and event.get("repo") == str(repo.resolve()):
            launches[event["stage"], event.get("run_id")].append(time_of(event["created_at"]))
    retention_start = datetime.now(timezone.utc).timestamp() - RETENTION_SECONDS
    episodes = []
    for (stage, run), events in groups.items():
        events.sort(key=lambda e: (time_of(e["checked"]), e["dispatch"]))
        for pos, failed in enumerate(events):
            start = time_of(failed["checked"])
            if failed["verdict"] == "PASS" or start < since:
                continue
            next_event = events[pos + 1] if pos + 1 < len(events) else None
            accepted = next((e for e in events[pos + 1:] if e["verdict"] == "PASS"), None)
            failed_classes = failed.get("failed_classes")
            if failed_classes is None:
                failed_classes = [dict(id=criterion_id, **failure_details({}))
                                  for criterion_id in failed["failed_criteria"]]
            entry = dict(stage=stage, run=run, failed_at=failed["checked"], failed_criteria=failed["failed_criteria"],
                         failed_classes=failed_classes,
                         next_verdict=None, route=None, worker_dispatches=None, role_receipts=None, recorded_tokens=None,
                         unknown_usage=None, seconds_to_pass=None, acceptance_integration=None, newly_failing_criteria=None)
            if failed.get("not_judged_criteria"):
                entry["not_judged_criteria"] = failed["not_judged_criteria"]
            if next_event:
                end = time_of(next_event["checked"])
                # Reap writes can cross a second after the completion clock. Use
                # the cost-log checkpoint captured at each observation where present.
                rows = costs[stage]
                if "cost_rows" in failed and "cost_rows" in next_event:
                    rows = rows[failed["cost_rows"]:next_event["cost_rows"]]
                else:
                    rows = [r for r in rows if start < time_of(r["ts"]) <= end]
                if start.timestamp() >= retention_start:
                    entry["worker_dispatches"] = sum(start < stamp <= end for stamp in launches[stage, run])
                route = next_event["route"]
                if route is None:
                    route = "worker" if next_event["worker_started"] != failed["worker_started"] else "verifier"
                entry.update(next_verdict=next_event["verdict"], route=route,
                             role_receipts={role: sum(r["role"] == role for r in rows) for role in ("worker", "verifier", "fixer", "referee")},
                             recorded_tokens=sum(r.get("total_tokens") or 0 for r in rows) if rows else None,
                             unknown_usage=sum(r.get("total_tokens") is None for r in rows) if rows else None,
                             newly_failing_criteria=[c for c in next_event["failed_criteria"] if c not in failed["failed_criteria"]])
            if accepted:
                entry["acceptance_integration"] = accepted["integrated"]
                entry["seconds_to_pass"] = int((time_of(accepted["checked"]) - start).total_seconds())
            episodes.append(entry)
    return sorted(episodes, key=lambda e: (time_of(e["failed_at"]), e["stage"]))[:limit]


if __name__ == "__main__":
    if sys.argv[1] == "observe":
        observe(Path(sys.argv[2]), sys.argv[3], Path(sys.argv[4]), Path(sys.argv[5]) if len(sys.argv) > 5 else None)
    else:
        parser = argparse.ArgumentParser()
        parser.add_argument("repo", type=Path)
        parser.add_argument("--since", type=time_of, required=True)
        parser.add_argument("--limit", type=int, default=10)
        args = parser.parse_args()
        if args.limit < 1:
            parser.error("--limit must be positive")
        print(json.dumps(report(args.repo, args.since, args.limit), indent=2))
