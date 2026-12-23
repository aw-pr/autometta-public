"""Read and price advisor replies independently of primary-model usage."""

from dataclasses import dataclass
from datetime import datetime
from functools import lru_cache
import json
import os
from pathlib import Path
import subprocess
import sys

from cost_estimate import estimate_usd, price_usage


def advisor_entries(iterations):
    if isinstance(iterations, list):
        for entry in iterations:
            if isinstance(entry, dict) and entry.get("type") == "advisor_message":
                yield entry


@dataclass
class AdvisorUsage:
    input_tokens: int = 0
    cached_input_tokens: int = 0
    output_tokens: int = 0
    cost: float = 0.0
    priced: bool = True

    def record(self, entry, fallback_rates=None):
        model = entry.get("model")
        if not isinstance(model, str) or not model.strip() or "\0" in model:
            raise ValueError("advisor model unavailable")
        split = entry.get("cache_creation", {})
        if not isinstance(split, dict):
            raise ValueError("invalid advisor cache creation duration split")
        fresh, output, writes, cached, short, long = counts = (
            entry.get("input_tokens"), entry.get("output_tokens"),
            entry.get("cache_creation_input_tokens", 0), entry.get("cache_read_input_tokens", 0),
            split.get("ephemeral_5m_input_tokens", 0), split.get("ephemeral_1h_input_tokens", 0),
        )
        if any(type(count) is not int or count < 0 for count in counts):
            raise ValueError("invalid advisor token count")
        if short + long > writes:
            raise ValueError("invalid advisor cache creation duration split")

        tokens = (fresh + writes, cached, output)
        amount = price_usage(
            model, input_tokens=tokens[0], cached_input_tokens=cached, output_tokens=output,
            cache_creation_input_tokens=writes, cache_write_short_tokens=short,
            cache_write_long_tokens=long,
        )["equivalent_usd"]
        if amount is None and fallback_rates is not None:
            amount = estimate_usd(tokens, fallback_rates(model))

        self.input_tokens += tokens[0]
        self.cached_input_tokens += cached
        self.output_tokens += output
        if amount is None:
            self.priced = False
        else:
            self.cost += amount
        return model, amount

    def merge(self, other):
        self.input_tokens += other.input_tokens
        self.cached_input_tokens += other.cached_input_tokens
        self.output_tokens += other.output_tokens
        self.cost += other.cost
        self.priced &= other.priced

    def report(self, primary_cost, known=False):
        amount = self.cost if self.priced or known else None
        return {
            "advisor_input_tokens": self.input_tokens,
            "advisor_cached_input_tokens": self.cached_input_tokens,
            "advisor_output_tokens": self.output_tokens,
            "advisor_cost_usd_est": round(amount, 6) if amount is not None else None,
            "total_cost_usd_est": round(primary_cost + amount, 6)
            if primary_cost is not None and amount is not None else None,
        }


def dispatch_requests(root, since_raw):
    """Match budget_parse_tokens_from_transcript's request selection."""
    try:
        since = int(since_raw)
    except ValueError:
        since = 0
    seen = set()
    for base, _, files in os.walk(root):
        for name in files:
            if not name.endswith(".jsonl"):
                continue
            try:
                stream = open(os.path.join(base, name), encoding="utf-8", errors="replace")
            except OSError:
                continue
            with stream:
                for line in stream:
                    if '"usage"' not in line:
                        continue
                    try:
                        record = json.loads(line)
                    except ValueError:
                        continue
                    message = record.get("message") or {}
                    usage = message.get("usage") or {}
                    if not usage:
                        continue
                    at = float("-inf")
                    try:
                        at = datetime.fromisoformat(record["timestamp"].replace("Z", "+00:00")).timestamp()
                    except (KeyError, AttributeError, ValueError):
                        pass
                    if since and at != float("-inf") and at < since:
                        continue
                    key = record.get("requestId") or message.get("id")
                    if key is not None:
                        if key in seen:
                            continue
                        seen.add(key)
                    yield at, usage


@lru_cache(maxsize=None)
def tier_and_rates(model):
    scripts = Path(__file__).resolve().parents[1]
    tier, rates = subprocess.check_output(
        ["bash", "-p", "-c",
         'source "$1/rates.sh"; source "$1/models.sh"; '
         'tier="$(tier_for_identity "$2")"; printf "%s\\n" "$tier" "$(rate_for_tier "$tier")"',
         "advisor_usage", str(scripts), model],
        text=True,
    ).splitlines()
    return tier, tuple(map(float, rates.split()))


def dispatch_advisor(transcript_dir, since, log_advisor, label):
    usage = AdvisorUsage()
    latest_model = None
    latest_at = float("-inf")
    has_iterations = False

    def record(entry):
        try:
            model, _ = usage.record(entry, fallback_rates=lambda model: tier_and_rates(model)[1])
        except ValueError as error:
            print(f"WARNING: unusable advisor entry for {label}: {error}", file=sys.stderr)
            return None
        return model

    if transcript_dir:
        for at, request in dispatch_requests(transcript_dir, since):
            iterations = request.get("iterations")
            if isinstance(iterations, list):
                has_iterations = True
            for entry in advisor_entries(iterations):
                model = record(entry)
                if model is not None and at >= latest_at:
                    latest_model, latest_at = model, at

    if not has_iterations and log_advisor:
        model, fresh, output = log_advisor.split()
        latest_model = record({"model": model, "input_tokens": int(fresh), "output_tokens": int(output)})

    tier = tier_and_rates(latest_model)[0] if latest_model is not None else None
    return usage, latest_model, tier
