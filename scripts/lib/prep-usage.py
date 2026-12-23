"""Attribute usage in explicitly named Claude and Codex transcript snapshots."""

import argparse
from collections import Counter
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from functools import lru_cache
import json
import os
from pathlib import Path
import stat
import subprocess
from typing import Optional

from cost_estimate import price_usage
from advisor_usage import AdvisorUsage, advisor_entries


ROLES = ("preparation", "cold-read", "attendance")
FAMILIES = ("claude", "codex")
TOKEN_FIELDS = ("input_tokens", "cached_input_tokens", "output_tokens")
CLAUDE_DURATION_FIELDS = ("ephemeral_5m_input_tokens", "ephemeral_1h_input_tokens")
PRICING_ORDER = {"exact": 0, "partial": 1, "unknown": 2}
ZERO = (0, 0, 0)


def instant(value):
    if isinstance(value, str):
        try:
            at = datetime.fromisoformat(value.replace("Z", "+00:00"))
            if at.utcoffset() is not None:
                return at
        except ValueError:
            pass
    return None


def utc_second(at):
    if at is None:
        return "unknown"
    return at.astimezone(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def utc_argument(value):
    at = instant(value)
    if at is None or at.utcoffset() != timedelta(0):
        raise argparse.ArgumentTypeError("expected an ISO timestamp in UTC (Z or +00:00)")
    return at


def mapping(value):
    return value if isinstance(value, dict) else {}


def token_fields(usage, required, optional):
    values = tuple(usage.get(key) for key in required)
    values += tuple(usage.get(key, 0) for key in optional)
    return values if all(type(n) is int and n >= 0 for n in values) else None


@dataclass
class Observation:
    model: object
    tokens: tuple
    cache_creation: int = 0
    write_durations: Optional[tuple] = (0, 0)
    advisor_iterations: object = None


@dataclass
class Source:
    role: str
    family: str
    path: str
    diagnostics: list = field(default_factory=list)
    observations: list = field(default_factory=list)
    session_id: str = ""
    started: datetime = None

    def problem(self, reason):
        self.diagnostics.append(f"{self.role} {self.family} {self.path}: {reason}")

    def records(self, stream, size):
        # Read up to the opening size so concurrent appends cannot extend this snapshot.
        line_number = 0
        while size > 0:
            line = stream.readline(size)
            if not line:
                self.problem("file shrank while taking the snapshot")
                break
            size -= len(line)
            line_number += 1
            if not line.strip():
                continue
            try:
                record = json.loads(line)
            except (ValueError, UnicodeError):
                if line.endswith(b"\n"):
                    self.problem(f"invalid JSON on line {line_number}")
                continue
            if not isinstance(record, dict):
                self.problem(f"expected a JSON object on line {line_number}")
                continue
            yield line_number, record

    def read_claude(self, records, until):
        for number, record in records:
            message = mapping(record.get("message"))
            usage = message.get("usage") or record.get("usage")
            if usage is None or message.get("model") == "<synthetic>":
                continue
            at = instant(record.get("timestamp"))
            if at is not None and at > until:
                continue
            key = record.get("requestId") or message.get("id")
            usage = mapping(usage)
            values = token_fields(usage, ("input_tokens", "output_tokens"),
                                  ("cache_creation_input_tokens", "cache_read_input_tokens"))
            if at is None or values is None or not isinstance(key, str) or not key:
                self.problem(f"unusable request usage on line {number}")
                continue
            fresh, output, writes, cached = values
            split = usage.get("cache_creation", {})
            durations = (
                token_fields(split, (), CLAUDE_DURATION_FIELDS) if isinstance(split, dict) else None
            )
            observation = Observation(message.get("model"), (fresh + writes, cached, output),
                                      writes, durations, usage.get("iterations"))
            self.observations.append((at, key, observation))
        if not self.observations:
            self.problem("no usable Claude usage at or before the end of the interval")

    def read_codex(self, records, until):
        model = None
        for number, record in records:
            kind = record.get("type")
            payload = mapping(record.get("payload"))
            if kind == "session_meta" and self.started is None:
                self.started = instant(payload.get("timestamp") or record.get("timestamp"))
                session_id = payload.get("id")
                if isinstance(session_id, str):
                    self.session_id = session_id
            elif kind == "turn_context":
                model = payload.get("model")
            usage = None
            if kind == "event_msg" and payload.get("type") == "token_count":
                usage = mapping(payload.get("info")).get("total_token_usage")
            elif kind == "token_usage_record" or payload.get("type") == "token_usage_record":
                usage = payload.get("thread_token_usage")
            if usage is None:
                continue
            at = instant(record.get("timestamp"))
            if at is not None and at > until:
                continue
            values = token_fields(mapping(usage), ("input_tokens", "output_tokens"),
                                  ("cached_input_tokens",))
            if at is None or values is None:
                self.problem(f"unusable cumulative sample on line {number}")
                continue
            total_input, output, cached = values
            total = usage.get("total_tokens", total_input + output)
            if cached > total_input or type(total) is not int or total != total_input + output:
                self.problem(f"inconsistent cumulative sample on line {number}")
                continue
            self.observations.append((at, model, (total_input - cached, cached, output)))


def read_sources(specs, until):
    seen = set()
    for role, family, path in specs:
        source = Source(role, family, path)
        try:
            # A FIFO or device cannot provide a bounded file snapshot.
            if not stat.S_ISREG(os.stat(path).st_mode):
                raise OSError("expected a regular transcript file")
            with open(path, "rb") as stream:
                info = os.fstat(stream.fileno())
                identity = (family, info.st_dev, info.st_ino)
                if identity in seen:
                    continue
                seen.add(identity)
                records = source.records(stream, info.st_size)
                if family == "claude":
                    source.read_claude(records, until)
                else:
                    source.read_codex(records, until)
        except OSError as error:
            source.problem(str(error))
        yield source


def claude_usage(source, seen):
    for _, key, observation in sorted(source.observations, key=lambda item: item[0]):
        if key not in seen:
            seen.add(key)
            yield observation


def codex_usage(source, since, until, covered):
    baseline = None
    previous_at = None
    if source.started is not None and since <= source.started <= until:
        baseline = ZERO
    samples = sorted(source.observations, key=lambda item: item[0])
    in_interval = []
    for at, model, balance in samples:
        if at < since:
            baseline = balance
            previous_at = at
        else:
            in_interval.append((at, model, balance))
    if not in_interval:
        source.problem("no usable Codex cumulative sample in the interval")
    if baseline is None:
        source.problem("starting balance unavailable for the Codex session")
    if not in_interval or baseline is None:
        return

    previous = baseline
    # Separate files can contain the same session prefix. Only attribute the
    # extension of a balance already attributed to an earlier source.
    prior_coverage = covered.get(source.session_id, ZERO)
    for at, model, balance in in_interval:
        if any(new < old for new, old in zip(balance, previous)):
            source.problem(f"Codex cumulative usage went backwards between {utc_second(previous_at)} and {utc_second(at)}")
            return
        if (any(end > seen for end, seen in zip(balance, prior_coverage))
                and any(end < seen for end, seen in zip(balance, prior_coverage))):
            source.problem("conflicting cumulative balances for the same Codex session")
            return
        delta = tuple(max(0, end - max(old, seen))
                      for end, old, seen in zip(balance, previous, prior_coverage))
        yield Observation(model, delta)
        previous = balance
        previous_at = at
        if source.session_id:
            covered[source.session_id] = tuple(max(end, seen)
                                               for end, seen in zip(balance, prior_coverage))


@lru_cache(maxsize=None)
def rates_for(model):
    if model is None:
        return None
    rates_path = Path(__file__).resolve().parents[1] / "rates.sh"
    result = subprocess.check_output(
        ["/bin/bash", "-c", '. "$1"; rate_for_model "$2"', "prep-usage", str(rates_path), model],
        text=True, env={"LC_ALL": "C"},
    )
    return tuple(map(float, result.split())) if result.strip() else None


@dataclass
class Usage:
    tokens: Counter = field(default_factory=Counter)
    cost: float = 0.0
    complete: bool = True
    pricing_status: str = "exact"
    advisor: AdvisorUsage = field(default_factory=AdvisorUsage)

    def merge_pricing(self, status):
        self.pricing_status = max(self.pricing_status, status, key=PRICING_ORDER.__getitem__)

    def record(self, source, entries, diagnostics):
        for observation in entries:
            self.tokens.update(dict(zip(TOKEN_FIELDS, observation.tokens)))
            for entry in advisor_entries(observation.advisor_iterations):
                try:
                    model, amount = self.advisor.record(entry)
                except ValueError as error:
                    source.problem(f"unusable advisor reply: {error}")
                    continue
                if amount is None:
                    diagnostics.append(f"{source.role} {source.family} {source.path}: no list price for advisor {model!r}")
            durations = observation.write_durations
            invalid_split = durations is None or sum(durations) > observation.cache_creation
            if not any(observation.tokens) and not invalid_split:
                continue
            model = observation.model
            model = model if isinstance(model, str) and model and "\0" not in model else None
            input_tokens, cached, output = observation.tokens
            short, long = durations if durations is not None else (None, None)
            price = price_usage(
                model, input_tokens=input_tokens, cached_input_tokens=cached, output_tokens=output,
                cache_creation_input_tokens=observation.cache_creation,
                cache_write_short_tokens=short, cache_write_long_tokens=long,
            )
            amount = price["equivalent_usd"]
            if amount is None:
                self.merge_pricing("unknown")
                if invalid_split:
                    reason = "invalid cache creation duration split"
                else:
                    reason = f"no list price for {model!r}" if model else "model unavailable for pricing"
                diagnostics.append(f"{source.role} {source.family} {source.path}: {reason}")
            else:
                self.merge_pricing(price["pricing_status"])
                self.cost += amount
        self.complete &= not source.diagnostics
        diagnostics.extend(source.diagnostics)

    def report(self, elapsed):
        subtotal = {field: self.tokens[field] for field in TOKEN_FIELDS}
        subtotal["total_tokens"] = sum(subtotal.values())
        subtotal["cost_usd_est"] = round(self.cost, 6)
        subtotal.update(self.advisor.report(self.cost, known=True))
        report = {key: value if self.complete else None for key, value in subtotal.items()}
        status = self.pricing_status if self.complete else "unknown"
        if status == "unknown":
            report["cost_usd_est"] = None
        if self.complete:
            report.update(self.advisor.report(self.cost if status != "unknown" else None))
        report.update(elapsed_seconds=elapsed, complete=self.complete, pricing_status=status,
                      pricing_complete=status == "exact")
        if status != "exact":
            report["known_subtotal"] = subtotal
        return report


def main():
    parser = argparse.ArgumentParser(
        prog="autometta prep-usage",
        description="Print a read-only JSON usage receipt for explicitly named transcript files.",
    )
    parser.add_argument("--since", required=True, type=utc_argument, help="start instant in UTC")
    parser.add_argument("--until", type=utc_argument, help="end instant in UTC (default: now)")
    parser.add_argument("--source", required=True, action="append", nargs=3,
                        metavar=("ROLE", "FAMILY", "FILE"),
                        help="repeat for each source; roles: preparation, cold-read, attendance; "
                             "families: claude, codex")
    args = parser.parse_args()
    until = args.until or datetime.now(timezone.utc)
    if until < args.since:
        parser.error("--until must be at or after --since")
    for role, family, _ in args.source:
        if role not in ROLES or family not in FAMILIES:
            parser.error(f"invalid source role or family: {role} {family}")

    sources = list(read_sources(args.source, until))
    # A fork can repeat a request on the other side of the start boundary.
    seen = {key for source in sources if source.family == "claude"
            for at, key, _ in source.observations if at < args.since}
    roles = {role: Usage() for role in ROLES}
    covered = {}
    diagnostics = []
    for source in sources:
        if source.family == "claude":
            entries = claude_usage(source, seen)
        else:
            entries = codex_usage(source, args.since, until, covered)
        roles[source.role].record(source, entries, diagnostics)

    totals = Usage()
    for usage in roles.values():
        totals.tokens.update(usage.tokens)
        totals.cost += usage.cost
        totals.advisor.merge(usage.advisor)
        totals.complete &= usage.complete
        totals.merge_pricing(usage.pricing_status)

    elapsed = (until - args.since).total_seconds()
    total_report = totals.report(elapsed)
    print(json.dumps({
        "since": args.since.isoformat(),
        "until": until.isoformat(),
        "elapsed_seconds": elapsed,
        "complete": totals.complete,
        "pricing_complete": total_report["pricing_complete"],
        "roles": {role: usage.report(elapsed) for role, usage in roles.items()},
        "totals": total_report,
        "diagnostics": list(dict.fromkeys(diagnostics)),
    }, indent=2))
    return 0 if totals.complete else 1


if __name__ == "__main__":
    raise SystemExit(main())
