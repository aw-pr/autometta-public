#!/usr/bin/env python3
"""Report one UTC day's dispatch economics from local records.

Completed cards count on the UTC day of their latest passing verifier row,
or of their latest row of any role if no passing verifier row exists.
"""

import argparse
from collections import defaultdict
from datetime import date, datetime, timezone
from decimal import Decimal, InvalidOperation
import json
import math
from pathlib import Path
import re

import yaml


ZERO = Decimal(0)
ROUTES = ("api", "subscription", "local")
REAP_TIMESTAMP = re.compile(
    r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}"
    r"(?:\.[0-9]+)?(?:Z|[+-](?:[01][0-9]|2[0-3]):[0-5][0-9])"
)


def amount(value, field):
    if value is None:
        return None
    if (
        type(value) not in (int, Decimal)
        or not math.isfinite(Decimal(value))
        or value < 0
    ):
        raise ValueError(f"{field} must be a finite, non-negative number or null")
    return Decimal(value)


def invalid_constant(value):
    raise ValueError(f"invalid JSON constant {value}")


def json_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def read_json(text):
    value = json.loads(
        text,
        parse_float=Decimal,
        parse_constant=invalid_constant,
        object_pairs_hook=json_object,
    )
    if not isinstance(value, dict):
        raise ValueError("expected a JSON object")
    return value


def reap_instant(timestamp):
    if not isinstance(timestamp, str) or not REAP_TIMESTAMP.fullmatch(timestamp):
        raise ValueError("ts must be an ISO 8601 timestamp with a UTC offset or Z")
    return datetime.fromisoformat(timestamp.replace("Z", "+00:00")).astimezone(
        timezone.utc
    )


def validate_row(row):
    stamp = reap_instant(row.get("ts"))
    for field in ("dispatch_id", "stage_id", "role", "model", "auth_route", "result"):
        value = row.get(field)
        if value is not None and not isinstance(value, str):
            raise ValueError(f"{field} must be a string or null")
    tokens = row.get("total_tokens")
    if tokens is not None and (type(tokens) is not int or tokens < 0):
        raise ValueError("total_tokens must be a non-negative integer or null")
    for field, value in row.items():
        if field.endswith("_usd_est"):
            amount(value, field)
    for field in ("pricing", "subscription_usage"):
        value = row.get(field)
        if value is not None and not isinstance(value, dict):
            raise ValueError(f"{field} must be an object or null")
    for field, value in (row.get("pricing") or {}).items():
        if field.endswith("_usd"):
            amount(value, f"pricing.{field}")
    return stamp


def same_json(left, right):
    # JSON booleans and numbers differ even though Python compares True equal to 1.
    if isinstance(left, bool) or isinstance(right, bool):
        return left is right
    if isinstance(left, dict) and isinstance(right, dict):
        return left.keys() == right.keys() and all(
            same_json(value, right[key]) for key, value in left.items()
        )
    if isinstance(left, list) and isinstance(right, list):
        return len(left) == len(right) and all(
            same_json(a, b) for a, b in zip(left, right)
        )
    return left == right


def ledger_rows(path, day):
    seen = {}
    with path.open(encoding="utf-8") as ledger:
        for line_number, line in enumerate(ledger, 1):
            try:
                row = read_json(line)
                stamp = validate_row(row)
                dispatch_id = row.get("dispatch_id")
                if stamp.date() == day and dispatch_id:
                    if dispatch_id in seen:
                        if not same_json(row, seen[dispatch_id]):
                            raise ValueError(f"conflicting dispatch_id {dispatch_id!r}")
                        continue
                    seen[dispatch_id] = row
                yield row, stamp
            except (ValueError, InvalidOperation, OverflowError) as exc:
                raise ValueError(f"{path}:{line_number}: {exc}") from exc


def completed_stages(path):
    state = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(state, dict) or not isinstance(state.get("stages"), list):
        raise ValueError(f"{path}: expected a state object with a stages list")
    completed = set()
    for stage in state["stages"]:
        if not isinstance(stage, dict) or any(
            not isinstance(stage.get(field), str) or not stage[field]
            for field in ("id", "status")
        ):
            raise ValueError(f"{path}: each stage needs a string id and status")
        if stage["status"] == "completed":
            completed.add(stage["id"])
    return completed


def prep_equivalent(path):
    if path is None:
        return ZERO
    try:
        receipt = read_json(path.read_text(encoding="utf-8"))
        totals = receipt.get("totals")
        if not isinstance(totals, dict):
            raise ValueError("expected a receipt with a totals object")
        key = "total_cost_usd_est" if "total_cost_usd_est" in totals else "cost_usd_est"
        cost = amount(totals.get(key), f"totals.{key}")
        if any(
            record.get("pricing_complete") is False
            or record.get("pricing_status") in ("partial", "unknown")
            for record in (receipt, totals)
        ):
            return None
        return cost
    except (ValueError, InvalidOperation, OverflowError) as exc:
        raise ValueError(f"{path}: {exc}") from exc


def report(repo, day, cap, prep_path):
    state = repo / "state"
    completed = completed_stages(state / "state.yaml")
    prep = prep_equivalent(prep_path)
    landing_rows = {}
    breakdowns = {
        field: defaultdict(Decimal) for field in ("model", "role", "stage_id")
    }
    total_tokens = observed = unavailable = partial_rows = 0
    equivalent = metered = failed = ZERO
    cap_complete = equivalent_complete = True

    for row, stamp in ledger_rows(state / "cost-log.jsonl", day):
        stage_id = row.get("stage_id")
        if stage_id in completed:
            passing_verifier = row.get("role") == "verifier" and row.get("result") == "pass"
            candidate = (passing_verifier, stamp)
            if stage_id not in landing_rows or candidate > landing_rows[stage_id]:
                landing_rows[stage_id] = candidate
        if stamp.date() != day:
            continue
        total_tokens += row.get("total_tokens") or 0

        cost = row.get("total_cost_usd_est")
        if cost is None:
            cost = row.get("cost_usd_est")
        route = row.get("auth_route")
        pricing = row.get("pricing")
        exact_pricing = pricing is not None and pricing.get("pricing_status") == "exact"
        row_equivalent_complete = cost is not None and (
            exact_pricing or (route == "local" and cost == 0)
        )
        known_cost = ZERO if cost is None else Decimal(cost)
        equivalent += known_cost
        for field, breakdown in breakdowns.items():
            breakdown[row.get(field) or "unknown"] += known_cost
        if row.get("result") == "fail":
            failed += known_cost

        row_cap_complete = route in ROUTES
        if route == "api":
            api_cost = row.get("metered_api_usd_est")
            if api_cost is not None:
                metered += Decimal(api_cost)
            row_cap_complete = exact_pricing and api_cost is not None
        elif route == "subscription":
            if (row.get("subscription_usage") or {}).get("status") == "observed":
                observed += 1
            else:
                unavailable += 1

        if not row_equivalent_complete or not row_cap_complete:
            partial_rows += 1
        cap_complete &= row_cap_complete
        equivalent_complete &= row_equivalent_complete

    landed = sum(stamp.date() == day for _, stamp in landing_rows.values())
    headroom = cap - metered if cap_complete else None
    status = "unknown" if headroom is None else ("within" if headroom > 0 else "reached")
    per_landed = None
    if landed and equivalent_complete and prep is not None:
        per_landed = (equivalent + prep) / landed
    return {
        "total_tokens": total_tokens,
        "equivalent_usd": equivalent,
        "metered_api_usd_est": metered,
        "headroom_usd": headroom,
        "status": status,
        "landed_cards": landed,
        "per_landed_usd": per_landed,
        "failed_usd": failed,
        "by_model": breakdowns["model"],
        "by_role": breakdowns["role"],
        "by_stage": breakdowns["stage_id"],
        "observed": observed,
        "unavailable": unavailable,
        "partial_rows": partial_rows,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path)
    parser.add_argument("--day", required=True, help="UTC reap date (YYYY-MM-DD)")
    parser.add_argument("--api-cap", required=True, metavar="USD")
    parser.add_argument("--prep", type=Path, metavar="RECEIPT")
    args = parser.parse_args()
    try:
        day = date.fromisoformat(args.day)
        if day.isoformat() != args.day:
            raise ValueError("--day must be YYYY-MM-DD")
        cap = amount(Decimal(args.api_cap), "--api-cap")
        result = report(args.repo, day, cap, args.prep)
        print(json.dumps(result, default=float, allow_nan=False))
    except (OSError, ValueError, InvalidOperation, OverflowError, yaml.YAMLError) as exc:
        parser.exit(1, f"{parser.prog}: {exc}\n")


if __name__ == "__main__":
    main()
