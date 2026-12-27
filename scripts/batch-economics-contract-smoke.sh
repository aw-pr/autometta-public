#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/322-batch-economics.md
cd "$(dirname "$0")/.."
python3 -IB - <<'PY'
import contextlib
import importlib.util
import io
import json
import math
import os
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace as Obj

def check(ok, why):
    if not ok:
        sys.exit("FAIL: 322-batch-economics: " + why)

scripts = Path("scripts").resolve()
sys.path.insert(0, str(scripts))
spec = importlib.util.spec_from_file_location("retro", scripts / "retro-grade-batch.py")
retro = sys.modules["retro"] = importlib.util.module_from_spec(spec)
spec.loader.exec_module(retro)
os.environ["ANTHROPIC_API_KEY"] = "offline-fixture"
model = "claude-sonnet-5-5"
heading = "## Batch estimates (USD)"
columns = "stage result model pricing_status equivalent_usd service_usd cache_savings_usd batch_savings_usd".split()

def run(items, code, dry=False, reject=False):
    with tempfile.TemporaryDirectory(dir=Path.cwd()) as directory:
        root = Path(directory).resolve()
        for folder in ("state", "stage-cards", "memory"):
            (root / folder).mkdir()
        state = root / "state/state.yaml"
        ids = list(items)
        state.write_text("stages:\n" + "".join(f"  - id: {k}\n    status: completed\n" for k in ids))
        before = state.read_bytes()
        for k in ids:
            (root / f"stage-cards/{k}.md").write_text("# Fixture\n")
        def create(*, requests):
            check(not dry and [r["custom_id"] for r in requests] == ids, "submission")
            return Obj(id="offline")
        def results(batch_id):
            check(batch_id == "offline", "batch id")
            for k in reversed(ids):
                if items[k] is not None:
                    yield Obj(custom_id=k, result=items[k])
        batches = Obj(create=create, retrieve=lambda _: Obj(processing_status="ended"), results=results)
        def load():
            check(not dry, "dry run loaded SDK")
            return lambda **kw: Obj(messages=Obj(batches=batches))
        retro.load_anthropic = load
        retro.DRY_RUN_PAYLOAD = root / "payload"
        sys.argv = ["retro", "--repo", str(root), "--last", str(len(ids)), "--model", "requested-only"]
        if dry:
            sys.argv.append("--dry-run")
        previous = Path.cwd()
        output = io.StringIO()
        try:
            os.chdir(root)
            with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
                rc = retro.main()
        finally:
            os.chdir(previous)
        check(rc == code, f"{ids} exit {rc}: {output.getvalue().strip()}")
        check(state.read_bytes() == before, "state changed")
        reports = list((root / "memory").glob("retro-grade-*.md"))
        if dry or reject:
            check(not reports, "unexpected report")
            if dry:
                check(json.loads(retro.DRY_RUN_PAYLOAD.read_text())["custom_id"] == ids[0], "dry payload")
            return
        check(len(reports) == 1, f"{ids} missing report: {output.getvalue().strip()}")
        return reports[0].read_text()

def success(usage, text='{"overall":"PASS"}', name=model):
    return dict(type="succeeded", message=dict(model=name, usage=usage, content=[dict(text=text)]))

usage = Obj(input_tokens=1000, output_tokens=200, cache_read_input_tokens=3000,
            cache_creation_input_tokens=700,
            cache_creation=Obj(ephemeral_5m_input_tokens=600, ephemeral_1h_input_tokens=100))
good = Obj(type="succeeded", message=Obj(model=model, usage=usage, content=[Obj(text='{"overall":"FAIL"}')]))
single = run({"a": good}, 0)
check("| `a` | PASS | FAIL |" in single, "missing control disagreement")
check(heading in single, "returned usage reached the drift report without batch estimates")

# Consult the shared contract only after the direct product assertion.
from lib.cost_estimate import price_usage
exact = price_usage(model, input_tokens=1700, cached_input_tokens=3000, output_tokens=200,
                    cache_creation_input_tokens=700, cache_write_short_tokens=600,
                    cache_write_long_tokens=100, service_tier="batch")
partial = price_usage(model, input_tokens=130, cached_input_tokens=0, output_tokens=10,
                      cache_creation_input_tokens=30, service_tier="batch")
check(exact["pricing_status"] == "exact" and partial["pricing_status"] == "partial", "price controls")
unknown = dict.fromkeys(columns[4:], None)
unknown["pricing_status"] = "unknown"

def verify(report, expected, subtotal, graded, tokens):
    front, body = report.split("---\n", 2)[1:]
    check("batch: true" in front.splitlines() and "<<" not in body, "batch template")
    check(f"Batch token log: batch=true input_tokens={tokens[0]} output_tokens={tokens[1]} total_tokens={tokens[2]}" in body, "legacy log")
    check(heading + "\n" in body, "missing pricing table")
    drift = int("a" in expected)
    for key, value in zip(("stage_count", "drift_count", "input_tokens", "output_tokens", "total_tokens"),
                          (len(expected), drift, *tokens)):
        check(f"{key}: {value}" in front.splitlines(), key)
    check(f"Stages graded: {graded}" in body.splitlines(), "graded count")
    check(("| `a` | PASS | FAIL |" in body) == bool(drift), "drift")
    table = body.split(heading + "\n", 1)[1].split("\n## ", 1)[0]
    rows = [[c.strip() for c in line[1:-1].split("|")] for line in table.splitlines()
            if line.startswith("|") and line.endswith("|")]
    check(len(rows) == len(expected)+3 and rows[0] == columns, "table shape")
    expected = {**expected, "subtotal": ("-", "-", subtotal)}
    check({r[0] for r in rows[2:]} == set(expected) and rows[-1][0] == "subtotal", "result ids")
    for row in rows[2:]:
        result, name, price = expected[row[0]]
        check(len(row) == 8 and row[1:4] == [result, name, price["pricing_status"]], str(row))
        for key, cell in zip(columns[4:], row[4:]):
            amount = price[key]
            check(cell == "null" if amount is None else math.isclose(float(cell), amount, rel_tol=0, abs_tol=1e-6),
                  f"{row[0]} {key} got {cell}, wanted {amount}")

a = ("FAIL", model, exact)
verify(single, {"a": a}, exact, 1, (1000, 200, 1200))
other = success(dict(input_tokens=3, output_tokens=4), name="unlisted-model")
b = ("PASS", "unlisted-model", unknown)
verify(run({"b": other}, 0), {"b": b}, unknown, 1, (3, 4, 7))
verify(run({"a": good, "b": other}, 0), {"a": a, "b": b}, dict(exact, pricing_status="partial"),
       2, (1003, 204, 1207))
failures = {k: dict(type=k) for k in ("errored", "expired", "canceled")}
failed = {k: (k, "unknown", unknown) for k in failures}
verify(run(failures, 1), failed, unknown, 0, (0, 0, 0))
bad = success(dict(input_tokens=100, output_tokens=10, cache_creation_input_tokens=30), "broken")
mixed = dict(a=good, b=other, c=bad, d=success(None), **failures)
totals = {key: exact[key] + partial[key] for key in columns[4:]}
totals["pricing_status"] = "partial"
verify(run(mixed, 1), dict(a=a, b=b, c=("invalid", model, partial), d=("PASS", model, unknown),
                           **failed), totals, 3, (1103, 214, 1317))
run({"missing": None}, 1, reject=True)
run({"a": good}, 0, dry=True)
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 322-batch-economics'
