#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/323-session-write-pricing.md
python3 -B - <<'PY'
import json
import os
from pathlib import Path
import subprocess
import tempfile

def require(ok, reason):
    if not ok:
        raise SystemExit(f"FAIL: 323-session-write-pricing: {reason}")

start, end = "2026-12-17T00:00:00Z", "2026-12-17T00:01:00Z"
opus = "claude-opus-5-5"

def request(key, model, writes, **extra):
    usage = dict(input_tokens=1000000, cache_read_input_tokens=1000000,
                 output_tokens=1000000, cache_creation_input_tokens=writes, **extra)
    return dict(type="assistant", timestamp=end, requestId=key,
                message=dict(model=model, usage=usage))

with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    def source(name, *rows):
        (root / name).write_text("".join(json.dumps(row) + "\n" for row in rows))

    def receipt(*names, code=0):
        argv = ["bin/autometta", "prep-usage", "--since", start, "--until", end]
        for name in names:
            role = "cold-read" if name == "fork" else "preparation"
            argv.extend(["--source", role, "codex" if name == "sol" else "claude", str(root / name)])
        p = subprocess.run(argv, capture_output=True, text=True, env=dict(os.environ,
            AUTOMETTA_ROOT=str(Path.cwd()), AUTOMETTA_HOME=directory, PHAT_CONTROLLER_HOME=directory))
        require(p.returncode == code, f"{names} exit {p.returncode}: {p.stderr[:200]}")
        return json.loads(p.stdout)

    mixed = request("a", opus, 3000000, cache_creation={
        "ephemeral_5m_input_tokens": 2000000, "ephemeral_1h_input_tokens": 1000000})
    source("writes", mixed)
    source("fork", mixed, request("b", opus, 1000000))
    source("unknown", request("c", "unlisted-model", 0))
    source("sol", dict(type="session_meta", timestamp=start, payload=dict(id="s")),
           dict(type="turn_context", payload=dict(model="gpt-6.2-sol")),
           dict(type="event_msg", timestamp=end, payload=dict(type="token_count",
                info=dict(total_token_usage=dict(input_tokens=2000000,
                    cached_input_tokens=1000000, output_tokens=1000000)))))
    exact = receipt("writes", "sol")
    partial = receipt("writes", "fork")
    unknown = receipt("writes", "unknown")
    missing = receipt("writes", "missing", code=1)

    def rows(report):
        return report["roles"]["preparation"], report["totals"]

    def tokens(row):
        return [row[k] for k in ("input_tokens", "cached_input_tokens", "output_tokens", "total_tokens")]

    for report, count in ((exact, 9000000), (partial, 10000000), (unknown, 9000000)):
        require(report["complete"] is True and report["totals"]["total_tokens"] == count,
                f"primary usage expected {count}")
    require(unknown["totals"]["cost_usd_est"] is None and missing["totals"]["total_tokens"] is None,
            "unknown price or missing usage became a number")
    amount = exact["totals"]["cost_usd_est"]
    require(type(amount) in (float, int) and amount > 48.3,
            f"mixed write premium absent, got USD {amount} for 9000000 tokens")

    # The receipt must demonstrate a premium before consulting the prerequisite.
    import sys
    sys.path.insert(0, "scripts/lib")
    from cost_estimate import price_usage
    price = price_usage(opus, input_tokens=4000000, cached_input_tokens=1000000,
        output_tokens=1000000, cache_creation_input_tokens=3000000,
        cache_write_short_tokens=2000000, cache_write_long_tokens=1000000)
    require(price["pricing_status"] == "exact", "mixed write reference unavailable")
    usd = round(price["equivalent_usd"], 6)

    def check(row, status, expected, counts):
        require(tokens(row) == counts and row.get("pricing_status") == status
                and row["cost_usd_est"] == expected and row["pricing_complete"] is (status == "exact"),
                f"expected {status} USD {expected} and {counts}, got {row}")

    require(exact["pricing_complete"] is True, "exact receipt lost pricing")
    for row in rows(exact):
        check(row, "exact", round(usd + 12.1, 6), [5000000, 2000000, 2000000, 9000000])
    require(partial["pricing_complete"] is False, "unsplit writes marked exact")
    check(partial["roles"]["preparation"], "exact", usd, [4000000, 1000000, 1000000, 6000000])
    check(partial["roles"]["cold-read"], "partial", 28.2, [2000000, 1000000, 1000000, 4000000])
    check(partial["totals"], "partial", round(usd + 28.2, 6), [6000000, 2000000, 2000000, 10000000])
    for report, complete, counts in ((unknown, True, [5000000, 2000000, 2000000, 9000000]),
                                     (missing, False, [None] * 4)):
        require(report["complete"] is complete and report["pricing_complete"] is False
                and report["diagnostics"], "lost incomplete receipt flags or diagnostics")
        for row in rows(report):
            check(row, "unknown", None, counts)
            subtotal = row["known_subtotal"]
            require(row["complete"] is complete and subtotal["cost_usd_est"] == usd
                    and tokens(subtotal) == (counts if complete else [4000000, 1000000, 1000000, 6000000]),
                    "lost known subtotal")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: session write pricing'
