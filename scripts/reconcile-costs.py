#!/usr/bin/env python3
"""Reconcile two supplied JSONL files for one provider and UTC period."""

import argparse
from datetime import datetime
from decimal import Decimal, DecimalException, MAX_EMAX, MIN_EMIN, localcontext
import json
import re
import sys


PROVIDERS = ("openai", "anthropic")
CHARGE_KINDS = ("subscription_fee", "overage", "api")
UTC_SECOND = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T(?:[01][0-9]|2[0-3]):[0-9]{2}:[0-9]{2}Z")


def timestamp(value, field):
    if isinstance(value, str) and UTC_SECOND.fullmatch(value):
        try:
            datetime.fromisoformat(value[:-1])
        except ValueError:
            pass
        else:
            return value
    raise ValueError(f"{field}: expected a valid UTC timestamp (YYYY-MM-DDTHH:MM:SSZ)")


def period(start, end, where):
    start = timestamp(start, f"{where} start")
    end = timestamp(end, f"{where} end")
    if start >= end:
        raise ValueError(f"{where} start must precede end")
    return start, end


def invalid_json_constant(value):
    raise ValueError(f"invalid JSON number {value}")


def read_rows(path, label):
    try:
        with open(path, encoding="utf-8") as source:
            for line_number, line in enumerate(source, 1):
                where = f"{label} line {line_number}"
                try:
                    row = json.loads(
                        line, parse_float=Decimal, parse_int=Decimal,
                        parse_constant=invalid_json_constant,
                    )
                except (ValueError, DecimalException, RecursionError) as exc:
                    raise ValueError(f"{where}: invalid JSON ({exc})") from None
                if not isinstance(row, dict):
                    raise ValueError(f"{where}: expected a JSON object")
                yield row, where
    except (OSError, UnicodeError) as exc:
        raise ValueError(f"{label} {path!r}: {exc}") from None


def amount_usd(value, field):
    if not isinstance(value, Decimal) or not value.is_finite() or value < 0:
        raise ValueError(f"{field}: expected a finite non-negative JSON number")
    return value if value else Decimal(0)


def add_usd(left, right):
    if left is None:
        return right
    if not right:
        return left
    if not left:
        return right
    with localcontext() as context:
        # Retain every source digit, plus room for carry, when scales differ.
        lowest_place = min(left.as_tuple().exponent, right.as_tuple().exponent)
        highest_place = max(left.adjusted(), right.adjusted())
        context.prec = highest_place - lowest_place + 2
        context.Emax = MAX_EMAX
        context.Emin = MIN_EMIN
        return left + right


def billing_totals(path, provider, start, end):
    totals = dict.fromkeys(CHARGE_KINDS)
    partial = False
    seen = set()
    for row, where in read_rows(path, "billing"):
        row_period = period(row.get("start"), row.get("end"), where)
        row_provider = row.get("provider")
        charge_id = row.get("id")
        kind = row.get("kind")
        coverage = row.get("coverage")
        if row_provider not in PROVIDERS:
            raise ValueError(f"{where} provider: expected openai or anthropic")
        if not isinstance(charge_id, str) or not charge_id.strip():
            raise ValueError(f"{where} id: expected a nonblank string")
        if kind not in CHARGE_KINDS:
            raise ValueError(f"{where} kind: expected subscription_fee, overage or api")
        if coverage not in ("complete", "partial"):
            raise ValueError(f"{where} coverage: expected complete or partial")
        if "amount_usd" not in row:
            raise ValueError(f"{where} amount_usd: required field")
        if row_provider != provider or row_period != (start, end):
            continue

        if charge_id in seen:
            raise ValueError(f"{where}: duplicate billing id {charge_id!r}")
        seen.add(charge_id)
        amount = amount_usd(row["amount_usd"], f"{where} amount_usd")
        totals[kind] = add_usd(totals[kind], amount)
        if kind == "api" and coverage == "partial":
            partial = True
    return totals, partial


def identity_provider(identity, where):
    # Match agent_family_for_identity in models.sh, including its precedence.
    if isinstance(identity, str):
        if "Codex" in identity or "GPT" in identity:
            return "openai"
        if "Claude" in identity:
            return "anthropic"
    raise ValueError(f"{where} identity: cannot attribute API dispatch to a provider")


def object_key(value):
    """Hash parsed JSON independent of object field order and number spelling."""
    if isinstance(value, dict):
        return (dict, frozenset((key, object_key(item)) for key, item in value.items()))
    if isinstance(value, list):
        return (list, tuple(object_key(item) for item in value))
    return (type(value), value)


def ledger_totals(path, provider, start, end):
    total = None
    partial = False
    seen_dispatches = set()
    seen_idless = set()
    for row, where in read_rows(path, "ledger"):
        ts = timestamp(row.get("ts"), f"{where} ts")
        if not start <= ts < end:
            continue
        route = row.get("auth_route")
        if route in ("local", "subscription"):
            continue
        if route != "api":
            partial = True
            continue
        if identity_provider(row.get("identity"), where) != provider:
            continue

        dispatch_id = row.get("dispatch_id")
        if dispatch_id is not None and not isinstance(dispatch_id, str):
            raise ValueError(f"{where} dispatch_id: expected a string or null")
        if dispatch_id and dispatch_id.strip():
            key = (object_key(row.get("repo")), dispatch_id)
            if key in seen_dispatches:
                raise ValueError(f"{where}: duplicate (repo, dispatch_id) {dispatch_id!r}")
            seen_dispatches.add(key)
        else:
            key = object_key(row)
            if key in seen_idless:
                raise ValueError(f"{where}: duplicate ID-less ledger row")
            seen_idless.add(key)

        amount = row.get("metered_api_usd_est")
        if amount is not None:
            amount = amount_usd(amount, f"{where} metered_api_usd_est")
        pricing = row.get("pricing")
        status = pricing.get("pricing_status") if isinstance(pricing, dict) else None
        if amount is not None and status in ("exact", "partial"):
            total = add_usd(total, amount)
        if amount is None or status != "exact":
            partial = True
    return total, partial


def reconcile(args):
    start, end = period(args.start, args.end, "scope")
    totals, billing_partial = billing_totals(args.billing, args.provider, start, end)
    estimated, ledger_partial = ledger_totals(args.ledger, args.provider, start, end)
    billed = totals["api"]
    delta = None
    if billed is None or estimated is None:
        coverage = "missing"
    elif billing_partial or ledger_partial:
        coverage = "partial"
    else:
        coverage = "complete"
        delta = add_usd(billed, estimated.copy_negate())
    return {
        "provider": args.provider,
        "start": start,
        "end": end,
        "subscription_fee_usd": totals["subscription_fee"],
        "overage_usd": totals["overage"],
        "billed_api_usd": billed,
        "metered_api_usd_est": estimated,
        "api_coverage": coverage,
        "api_delta_usd": delta,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--billing", required=True)
    parser.add_argument("--ledger", required=True)
    parser.add_argument("--provider", choices=PROVIDERS, required=True)
    parser.add_argument("--start", required=True)
    parser.add_argument("--end", required=True)
    args = parser.parse_args()
    try:
        report = reconcile(args)
    except (ValueError, DecimalException, RecursionError) as exc:
        parser.exit(2, f"{parser.prog}: {exc}\n")
    # Decimal strings are JSON number literals here, with no float conversion.
    fields = []
    for key, value in report.items():
        encoded = str(value) if isinstance(value, Decimal) else json.dumps(value)
        fields.append(f"{json.dumps(key)}: {encoded}")
    print("{" + ", ".join(fields) + "}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
