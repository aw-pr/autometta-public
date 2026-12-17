#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/324-reconcile-costs.md
cd "$(dirname "$0")/.."
python3 -IB - <<'PY'
import json
from pathlib import Path
import subprocess
import sys
import tempfile

def check(ok, reason):
    if not ok:
        sys.exit("FAIL: 324-reconcile-costs: " + reason)

cli = Path("scripts/reconcile-costs.py")
check(cli.is_file(), "missing scripts/reconcile-costs.py")
start, end = "2026-11-01T00:00:00Z", "2026-12-01T00:00:00Z"
scope = dict(provider="openai", start=start, end=end)
fee = dict(scope, id="fee", kind="subscription_fee", amount_usd=20, coverage="complete")
over = dict(fee, id="extra", kind="overage", amount_usd=3)
charge = dict(fee, id="a", kind="api", amount_usd=5.25)
bill = [fee, over, charge, dict(charge, id="b", amount_usd=1),
        dict(charge, provider="anthropic", amount_usd=92),
        dict(charge, start="2026-10-01T00:00:00Z", end=start, amount_usd=93)]
api = dict(ts=start, identity="GPT-6.2 Sol <gpt-6-2-sol@local>", repo="sample",
           stage_id="10-sample", role="worker", dispatch_id="one", auth_route="api",
           service_tier="batch", pricing=dict(pricing_status="exact", equivalent_usd=8,
           service_usd=4), metered_api_usd_est=4, total_cost_usd_est=9, advisor_cost_usd_est=1)
second = dict(api, ts="2026-11-30T23:59:59Z", service_tier="standard",
              pricing=dict(pricing_status="exact", equivalent_usd=1, service_usd=1),
              metered_api_usd_est=1, total_cost_usd_est=1, advisor_cost_usd_est=0)
del second["dispatch_id"]
ledger = [api, second, dict(second, auth_route="subscription", metered_api_usd_est=None),
          dict(second, auth_route="local", metered_api_usd_est=None),
          dict(second, identity="Claude Opus 5.5 <claude-opus-5-5@local>"),
          dict(second, ts=end), dict(second, ts="2026-10-31T23:59:59Z")]

def run(label, bills, rows, reject=None, provider="openai"):
    with tempfile.TemporaryDirectory(dir=".") as tmp:
        base = Path(tmp)
        files = [base / name for name in ("bill", "ledger")]
        for path, data in zip(files, (bills, rows)):
            path.write_text("".join(json.dumps(row) + "\n" for row in data))
        before = [f.read_bytes() for f in files]
        p = subprocess.run([sys.executable, "-B", cli, "--billing", files[0], "--ledger",
                            files[1], "--provider", provider, "--start", start, "--end", end],
                           capture_output=True, text=True, timeout=10)
        check([f.read_bytes() for f in files] == before, label + " changed inputs")
        if reject:
            check(p.returncode == 2 and not p.stdout and reject in p.stderr.lower()
                  and "Traceback" not in p.stderr, label + " expected refusal: " + p.stderr[:160])
            return
        check(p.returncode == 0, label + " exit: " + p.stderr[:160])
        try:
            result = json.loads(p.stdout)
        except ValueError:
            check(False, label + " expected JSON")
        return result

def report(label, bills, rows, fees, overage, billed, estimated, delta, coverage,
           provider="openai"):
    result = run(label, bills, rows, provider=provider)
    expected = dict(scope, provider=provider, subscription_fee_usd=fees, overage_usd=overage,
                    billed_api_usd=billed, metered_api_usd_est=estimated,
                    api_delta_usd=delta, api_coverage=coverage)
    check(result == expected, label + " got " + repr(result)[:400])

report("scope and routes", bill, ledger, 20, 3, 6.25, 5, 1.25, "complete")
report("other provider", bill, ledger, None, None, 92, 1, 91, "complete", "anthropic")
report("no billing", [], ledger, None, None, None, 5, None, "missing")
report("no API dispatch", bill, ledger[2:], 20, 3, 6.25, None, None, "missing")
report("explicit zero", [dict(charge, amount_usd=0)], [second], None, None, 0, 1, -1, "complete")
report("partial export", [charge, dict(charge, id="c", coverage="partial")],
       ledger, None, None, 10.5, 5, None, "partial")
partial = dict(second, pricing=dict(second["pricing"], pricing_status="partial"))
legacy = {k:v for k,v in second.items() if k not in ("pricing", "metered_api_usd_est")}
unknown = dict(second, pricing=dict(pricing_status="unknown"), metered_api_usd_est=None)
report("partial price", bill, [partial], 20, 3, 6.25, 1, None, "partial")
report("legacy mixed", bill, [api, legacy], 20, 3, 6.25, 4, None, "partial")
report("unknown only", bill, [unknown], 20, 3, 6.25, None, None, "missing")
run("billing replay", bill + [charge], ledger, "duplicate")
run("billing conflict", bill + [dict(charge, amount_usd=8)], ledger, "duplicate")
run("dispatch conflict", bill, ledger + [dict(api, stage_id="20-other")], "duplicate")
run("idless replay", bill, ledger + [second], "duplicate")
run("invalid charge", [dict(charge, amount_usd=-1)], ledger, "amount_usd")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 324-reconcile-costs"
