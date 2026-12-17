"""List-price estimate shared by the dispatch ledger and session receipts."""

from pathlib import Path
import subprocess


_RATES_PATH = Path(__file__).resolve().parents[1] / "rates.sh"
_AMOUNT_FIELDS = (
    "fresh_usd",
    "cache_read_usd",
    "cache_write_usd",
    "output_usd",
    "equivalent_usd",
    "service_usd",
    "cache_savings_usd",
    "batch_savings_usd",
)


def estimate_usd(tokens, rates):
    fresh, cached, output = tokens
    input_rate, cached_rate, output_rate = rates
    return (fresh * input_rate + cached * cached_rate + output * output_rate) / 1_000_000.0


def _unknown_pricing():
    return {**dict.fromkeys(_AMOUNT_FIELDS), "pricing_status": "unknown"}


def price_usage(
    model,
    *,
    input_tokens,
    cached_input_tokens,
    output_tokens,
    cache_creation_input_tokens=0,
    cache_write_short_tokens=0,
    cache_write_long_tokens=0,
    service_tier="standard",
):
    """Price measured usage with writes included in input and reads separate."""
    counts = (
        input_tokens,
        cached_input_tokens,
        output_tokens,
        cache_creation_input_tokens,
        cache_write_short_tokens,
        cache_write_long_tokens,
    )
    if any(
        not isinstance(count, int) or isinstance(count, bool) or count < 0
        for count in counts
    ):
        return _unknown_pricing()

    duration_writes = cache_write_short_tokens + cache_write_long_tokens
    if (
        duration_writes > cache_creation_input_tokens
        or cache_creation_input_tokens > input_tokens
        or service_tier not in ("standard", "batch")
        or not isinstance(model, str)
        or "\0" in model
    ):
        return _unknown_pricing()

    base_rates, write_rates = subprocess.check_output(
        [
            "bash", "-p", "-c",
            r'''source "$1" && printf '%s\n' "$(rate_for_model "$2")" "$(write_rates_for_model "$2")"''',
            "price_usage", str(_RATES_PATH), model,
        ],
        text=True,
    ).splitlines()
    if not base_rates:
        return _unknown_pricing()

    input_rate, read_rate, output_rate = map(float, base_rates.split())
    unmatched_writes = cache_creation_input_tokens
    matched_write_cost = 0.0
    if write_rates:
        short_rate, long_rate = map(float, write_rates.split())
        unmatched_writes -= duration_writes
        matched_write_cost = (
            cache_write_short_tokens * short_rate + cache_write_long_tokens * long_rate
        ) / 1_000_000

    fresh_usd = (input_tokens - cache_creation_input_tokens) * input_rate / 1_000_000
    cache_read_usd = cached_input_tokens * read_rate / 1_000_000
    cache_write_usd = matched_write_cost + unmatched_writes * input_rate / 1_000_000
    output_usd = output_tokens * output_rate / 1_000_000
    equivalent_usd = fresh_usd + cache_read_usd + cache_write_usd + output_usd
    service_usd = equivalent_usd / 2 if service_tier == "batch" else equivalent_usd
    return {
        "fresh_usd": fresh_usd,
        "cache_read_usd": cache_read_usd,
        "cache_write_usd": cache_write_usd,
        "output_usd": output_usd,
        "equivalent_usd": equivalent_usd,
        "service_usd": service_usd,
        "cache_savings_usd": cached_input_tokens * (input_rate - read_rate) / 1_000_000,
        "batch_savings_usd": equivalent_usd - service_usd,
        "pricing_status": "partial" if unmatched_writes else "exact",
    }
