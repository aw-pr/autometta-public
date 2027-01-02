"""Build the dashboard's `throughput` object: where each card's time and money go.

Usage: throughput.py <repos.json> <controller-home> <now-epoch>

<repos.json> is the array aggregate-dashboard.sh has already built. The cost
logs are read again here because the payload keeps no wall clock per dispatch.
A figure nothing recorded is null. A role that was never dispatched is zero.
"""
import json
import math
import os
import re
import statistics
import sys
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from attempt_ledger import file_objects  # noqa: E402

ROLES = ("worker", "verifier", "fixer", "referee")
PHASES = ("prep", "queue_wait", "worker", "verifier", "fixer", "referee", "between")
WINDOW_DAYS = 30
WEEKS = 14
CARD_CAP = 600
UNRECORDED = "unrecorded"


def parse_time(value):
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def iso(moment):
    return moment.strftime("%Y-%m-%dT%H:%M:%SZ") if moment else None


def amount(value):
    if type(value) not in (int, float) or not math.isfinite(value) or value < 0:
        return None
    return value


def known_sum(values):
    values = list(values)
    return None if any(value is None for value in values) else sum(values)


def rounded(value, digits):
    return None if value is None else round(value, digits)


def median(values, scale=1, digits=1):
    values = [value for value in values if value is not None]
    return round(statistics.median(values) / scale, digits) if values else None


def percent(part, whole):
    return round(100 * part / whole, 1) if whole else None


def dispatch_start(row):
    # The dispatch id ends in the start time; older rows carry only the end.
    match = re.search(r":(\d{4}-\d\d-\d\dT.*)$", str(row.get("dispatch_id") or ""))
    started = parse_time(match.group(1)) if match else None
    ended = parse_time(row.get("ts"))
    if started or not ended:
        return started
    return ended - timedelta(seconds=amount(row.get("wall_clock_s")) or 0)


def model_name(row):
    name = row.get("model")
    if not isinstance(name, str) or not name:
        identity = str(row.get("identity") or "")
        slug = re.search(r"<([^@>]+)@", identity)
        name = slug.group(1) if slug else identity
    return re.sub(r"^gpt-(\d+)-(\d+)", r"gpt-\1.\2", name) or None


def dispatches_by_stage(repo_path):
    grouped, seen = defaultdict(list), set()
    for row in file_objects(Path(repo_path) / "state" / "cost-log.jsonl"):
        stage = row.get("stage_id")
        if row.get("role") not in ROLES or not isinstance(stage, str) or not stage:
            continue
        started = dispatch_start(row)
        if started is None:
            continue
        # A replayed row repeats its dispatch id and must not count twice.
        dispatch = row.get("dispatch_id")
        if isinstance(dispatch, str) and dispatch.strip():
            if dispatch in seen:
                continue
            seen.add(dispatch)
        grouped[stage].append((started, row))
    return grouped


def preparation_records(controller_home):
    """The latest closed interval per card, and per card within one repo."""
    by_repo, by_card = {}, {}
    try:
        for line in file_objects(Path(controller_home) / "prep-meter" / "history.jsonl"):
            card, until = line.get("card"), parse_time(line.get("until"))
            if not isinstance(card, str) or until is None or amount(line.get("seconds")) is None:
                continue
            repo = line.get("repo")
            keys = [(by_card, card)]
            if isinstance(repo, str):
                keys.append((by_repo, (os.path.realpath(repo), card)))
            for index, key in keys:
                if key not in index or until >= index[key][0]:
                    index[key] = (until, line)
    except (OSError, UnicodeError):
        pass
    return by_repo, by_card


def card_row(repo, stage_id, rows, stage, prep):
    rows = sorted(rows, key=lambda item: item[0])
    roles = {role: [row for _, row in rows if row["role"] == role] for role in ROLES}
    first = rows[0][0]
    worker_start = next((start for start, row in rows if row["role"] == "worker"), None)
    status = stage.get("status")
    landed = parse_time(stage.get("completed_at")) if status == "completed" else None
    queued = parse_time(stage.get("queued_at"))
    wait = int((worker_start - queued).total_seconds()) if queued and worker_start else None

    seconds = {role: known_sum(amount(row.get("wall_clock_s")) for row in roles[role]) for role in ROLES}
    dollars = {role: rounded(known_sum(
        amount(row.get("cost_usd_est") if row.get("total_cost_usd_est") is None
               else row.get("total_cost_usd_est")) for row in roles[role]), 4) for role in ROLES}
    run = known_sum(seconds.values())
    elapsed = (landed - first).total_seconds() if landed else None
    between = (max(0, int(elapsed - run))
               if elapsed is not None and elapsed >= 0 and run is not None else None)

    verdict = roles["verifier"][0] if roles["verifier"] else None
    route = prep.get("route") if prep else None
    row = {
        "repo": repo["name"], "stage": stage_id, "run_id": stage.get("run_id"), "status": status,
        "route": route if isinstance(route, str) and route.strip() else None,
        "first_dispatch": iso(first), "landed_at": iso(landed),
        "prep_s": int(prep["seconds"]) if prep else None,
        "card_test_s": None,
        # A requeue can restamp queued_at after the first worker started.
        "queue_wait_s": wait if wait is not None and wait >= 0 else None,
    }
    row.update({role + "_s": seconds[role] for role in ROLES})
    row["between_s"] = between
    row.update({role + "_usd": dollars[role] for role in ROLES})
    row.update({
        "worker_attempts": len(roles["worker"]), "fix_rounds": len(roles["fixer"]),
        "first_verdict": (verdict.get("result") or "unknown") if verdict else None,
        "first_verifier_model": model_name(verdict) if verdict else None,
        "checks": None,
    })
    return row


def run_seconds(row):
    return known_sum(row[role + "_s"] for role in ROLES)


def run_dollars(row):
    return known_sum(row[role + "_usd"] for role in ROLES)


def first_pass(rows):
    judged = [row for row in rows if row["first_verdict"] is not None]
    return percent(sum(row["first_verdict"] == "pass" for row in judged), len(judged))


def summarise(rows):
    paired = [(row["prep_s"], run_seconds(row)) for row in rows
              if row["prep_s"] is not None and run_seconds(row) is not None]
    run_total = sum(run for _, run in paired)
    return {
        "cards": len(rows),
        "first_pass_pct": first_pass(rows),
        "worker_attempts_mean": round(statistics.mean(row["worker_attempts"] for row in rows), 2) if rows else None,
        "fix_loop_pct": percent(sum(row["fix_rounds"] > 0 for row in rows), len(rows)),
        "referee_pct": percent(sum(row["_referee"] for row in rows), len(rows)),
        "median_run_min": median(map(run_seconds, rows), 60),
        "median_run_usd": median(map(run_dollars, rows), 1, 2),
        "median_prep_min": median((row["prep_s"] for row in rows), 60),
        "prep_known": sum(row["prep_s"] is not None for row in rows),
        "prep_run_ratio": round(sum(prep for prep, _ in paired) / run_total, 2) if run_total else None,
    }


def by_route(rows):
    groups = defaultdict(list)
    for row in rows:
        groups[row["route"] or UNRECORDED].append(row)
    fields = ("cards", "median_prep_min", "median_run_min", "first_pass_pct", "fix_loop_pct")
    out = []
    for route in sorted(groups, key=lambda name: (name == UNRECORDED, -len(groups[name]), name)):
        summary = summarise(groups[route])
        out.append({"route": route, **{field: summary[field] for field in fields}})
    return out


def by_verifier(rows):
    groups = defaultdict(list)
    for row in rows:
        if row["first_verdict"] is not None:
            groups[row["first_verifier_model"] or "unknown"].append(row)
    return [{"model": model, "n": len(groups[model]), "first_pass_pct": first_pass(groups[model])}
            for model in sorted(groups, key=lambda name: (-len(groups[name]), name))]


def phase_totals(rows):
    hours, known = {}, {}
    for phase in PHASES:
        values = [row[phase + "_s"] for row in rows if row[phase + "_s"] is not None]
        hours[phase] = round(sum(values) / 3600, 2) if values else None
        known[phase] = len(values)
    return hours, known


def week_counts(rows):
    """Sums a page can add across repos and weeks, which the percentages and medians are not."""
    hours, known = phase_totals(rows)
    return {
        "cards": len(rows),
        "judged": sum(row["first_verdict"] is not None for row in rows),
        "first_pass": sum(row["first_verdict"] == "pass" for row in rows),
        "fix_loops": sum(row["fix_rounds"] > 0 for row in rows),
        "referees": sum(row["_referee"] for row in rows),
        "phase_hours": hours, "phase_known": known,
        "phase_usd": {role: round(sum(row[role + "_usd"] or 0 for row in rows), 2) for role in ROLES},
    }


def card_test_seconds(repo_path, stage_id):
    try:
        receipt = json.loads((Path(repo_path) / "state" / "card-tests" / "timing" / f"{stage_id}.json").read_bytes())
    except (OSError, ValueError):
        return None
    return amount(receipt.get("total_seconds")) if isinstance(receipt, dict) else None


def check_count(repo_path, card):
    try:
        text = (Path(repo_path) / card).read_text(encoding="utf-8")
    except (OSError, ValueError):
        return None
    section = re.search(r"^## Checks[ \t]*$(.*?)(?=^## |\Z)", text, re.MULTILINE | re.DOTALL)
    return sum(bool(line.strip()) for line in section.group(1).splitlines()) if section else None


RECEIPT_ROLES = {"preparation": "preparation", "cold-read": "cold_read", "attendance": "attendance"}


def preparation_receipts(repos, since):
    """What each orchestration chat recorded spending on carding and attending, per receipt.

    A receipt covers a batch, so its cost belongs to a span of time, not to one card.
    """
    found = []
    for repo in repos:
        for path in sorted((Path(repo["repo_path"]) / "state" / "prep-receipts").glob("*.json")):
            try:
                receipt = json.loads(path.read_bytes())
            except (OSError, ValueError):
                continue
            roles = receipt.get("roles") if isinstance(receipt, dict) else None
            until = parse_time(receipt.get("until")) if isinstance(roles, dict) else None
            if until is None or until < since:
                continue
            row = {"repo": repo["name"], "name": path.stem, "since": receipt.get("since"), "until": receipt.get("until"),
                   "priced": receipt.get("pricing_complete") is True and receipt.get("complete") is True}
            for role, key in RECEIPT_ROLES.items():
                figures = roles.get(role) if isinstance(roles.get(role), dict) else {}
                dollars = figures.get("total_cost_usd_est", figures.get("cost_usd_est"))
                row[key + "_usd"] = round(amount(dollars) or 0, 2)
                row[key + "_tokens"] = int(amount(figures.get("total_tokens")) or 0)
            found.append(row)
    return sorted(found, key=lambda row: (row["until"], row["repo"], row["name"]))


def build(repos, controller_home, now):
    prep_by_repo, prep_by_card = preparation_records(controller_home)
    monday = (now - timedelta(days=now.weekday())).replace(hour=0, minute=0, second=0, microsecond=0)
    first_week = monday - timedelta(weeks=WEEKS - 1)
    window_start = now - timedelta(days=WINDOW_DAYS)

    built, unavailable = [], []
    for repo in repos:
        path = repo["repo_path"]
        try:
            grouped = dispatches_by_stage(path)
        except (OSError, UnicodeError):
            unavailable.append(repo["name"])
            continue
        stages = {stage.get("id"): stage for stage in repo.get("stages") or []}
        resolved = os.path.realpath(path)
        for stage_id, rows in grouped.items():
            first = min(start for start, _ in rows)
            if first < min(first_week, window_start) or first > now:
                continue
            stage = stages.get(stage_id) or {}
            prep = prep_by_repo.get((resolved, stage_id)) or prep_by_card.get(stage_id)
            row = card_row(repo, stage_id, rows, stage, prep[1] if prep else None)
            row["_first"], row["_repo_path"] = first, path
            row["_card"] = stage.get("card") or f"stage-cards/{stage_id}.md"
            row["_referee"] = any(item["role"] == "referee" for _, item in rows)
            built.append(row)
    built.sort(key=lambda row: (row["_first"], row["repo"], row["stage"]), reverse=True)

    weekly = []
    for offset in range(WEEKS):
        start = first_week + timedelta(weeks=offset)
        year, week, _ = start.isocalendar()
        rows = [row for row in built if start <= row["_first"] < start + timedelta(weeks=1)]
        by_repo = defaultdict(list)
        for row in rows:
            by_repo[row["repo"]].append(row)
        weekly.append({"week": f"{year}-W{week:02d}", "starts": start.strftime("%Y-%m-%d"), **summarise(rows),
                       "by_repo": [{"repo": name, **week_counts(by_repo[name])} for name in sorted(by_repo)]})

    recent = [row for row in built if row["_first"] >= window_start]
    summary = summarise(recent)
    summary["judged"] = sum(row["first_verdict"] is not None for row in recent)
    hours, known = phase_totals(recent)
    routes, verifiers = by_route(recent), by_verifier(recent)
    shown = recent[:CARD_CAP]
    for row in shown:
        row["card_test_s"] = card_test_seconds(row["_repo_path"], row["stage"])
        row["checks"] = check_count(row["_repo_path"], row["_card"])
    return {
        "state_error": None, "window_days": WINDOW_DAYS, "unavailable_repos": unavailable,
        "summary": summary,
        "cards": [{key: value for key, value in row.items() if not key.startswith("_")} for row in shown],
        "weekly": weekly, "routes": routes, "verifiers": verifiers,
        "phase_hours": hours, "phase_known": known,
        "receipts": preparation_receipts(repos, min(first_week, window_start)),
    }


def main():
    repos_file, controller_home, now = sys.argv[1:]
    with open(repos_file, encoding="utf-8") as stream:
        repos = json.load(stream)
    moment = datetime.fromtimestamp(int(now), timezone.utc)
    json.dump(build(repos, controller_home, moment), sys.stdout, separators=(",", ":"))


if __name__ == "__main__":
    main()
