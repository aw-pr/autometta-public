#!/usr/bin/env bash
# Frozen contract for stage card 382. The three cost reports do not miscount:
# a run summary gives no token total when a finished verifier left no cost row,
# the daily report counts a landed card on one UTC day only, and the
# reconciler refuses an hour of 24.
#
# Usage: cost-reports-do-not-miscount-contract-smoke.sh [controls | CASE...]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/382-cost-reports-do-not-miscount.md
python3 -IB - "$root" "$scratch" "$@" <<'PY'
import json
from pathlib import Path
import subprocess
import sys

root, scratch, chosen = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
RUN = "run-20261219-080000"
WORKED, STARTED, FINISHED = "2026-12-19T09:00:00Z", "2026-12-19T09:05:00Z", "2026-12-19T09:30:00Z"
COMMIT = "0123456789abcdef0123456789abcdef01234567"


class Wrong(Exception):
    pass


def check(ok, reason):
    if not ok:
        raise Wrong(reason)


def repo(name, stages, rows, reports=(), charges=None):
    path = scratch / name
    (path / "state" / "verifiers").mkdir(parents=True)
    (path / "state" / "state.yaml").write_text(json.dumps({"stages": stages}))
    (path / "state" / "cost-log.jsonl").write_text("".join(json.dumps(row) + "\n" for row in rows))
    if charges is not None:
        (path / "state" / "budget.json").write_text(json.dumps({"dispatch_charges": charges}))
    for report in reports:
        (path / "state" / "verifiers" / (report["stage_id"] + ".json")).write_text(json.dumps(report))
    return path


# --- run-summary.sh ---------------------------------------------------------

def stage(**extra):
    return dict(dict(id="01-card", run_id=RUN, status="completed", started_at="2026-12-19T08:10:00Z",
                     completed_at="2026-12-19T09:31:00Z", verifier_attempts=1, verifier_started_at=STARTED,
                     verifier_artefact="state/verifiers/01-card.json", commit=COMMIT), **extra)


def usage(role, ts, tokens, result="pass", **extra):
    return dict(ts=ts, stage_id="01-card", role=role, result=result, total_tokens=tokens, **extra)


PASSED = dict(stage_id="01-card", overall="PASS", ran_at="2026-12-19T09:20:00Z")


def summary(name, row, rows, reports=(), outcome="finished", charges=None):
    path = repo(name, [row], rows, reports, charges)
    done = subprocess.run(["bash", str(root / "scripts/run-summary.sh"), str(path), RUN, outcome],
                          capture_output=True, text=True)
    check(done.returncode == 0, f"run-summary.sh exited {done.returncode}: {done.stderr[:200]}")
    return json.loads(done.stdout)["stages"][0]


def no_total(name, row, rows, reports, verdict):
    got = summary(name, row, rows, reports)
    check(got["total_tokens"] is None,
          f"the total is {got['total_tokens']}, a partial sum: the finished verifier has no cost row")
    want = dict(id="01-card", status="completed", verdict=verdict, worker_attempts=1, retries=0,
                total_tokens=None, landed_commit=COMMIT)
    check(got == want, f"the missing row changed another field: {got}, not {want}")


def missing_verifier_row():
    no_total("missing", stage(verifier_completed_at=FINISHED), [usage("worker", WORKED, 13)], [PASSED], "PASS")


def missing_row_by_verdict():
    no_total("verdict", stage(), [usage("worker", WORKED, 13)], [PASSED], "PASS")


def missing_row_by_completion():
    no_total("completion", stage(verifier_completed_at=FINISHED), [usage("worker", WORKED, 13)], [], None)


def earlier_verifier_row():
    no_total("earlier", stage(verifier_completed_at=FINISHED),
             [usage("worker", WORKED, 13), usage("verifier", "2026-12-19T08:50:00Z", 5, "fail")], [PASSED], "PASS")


def row_from_another_run():
    no_total("foreign", stage(verifier_completed_at=FINISHED),
             [usage("worker", WORKED, 13), usage("verifier", FINISHED, 7, run_id="run-20261218-080000")], [PASSED], "PASS")


def row_without_a_time():
    for name, ts in (("absent", None), ("unreadable", "yesterday")):
        row = usage("verifier", ts, 7, run_id=RUN)
        if ts is None:
            del row["ts"]
        no_total("time-" + name, stage(verifier_completed_at=FINISHED), [usage("worker", WORKED, 13), row], [PASSED], "PASS")


def total_kept(name, expected, row, rows, charges=None):
    got = summary(name, row, rows, [PASSED], charges=charges)
    check(got["total_tokens"] == expected, f"the total is {got['total_tokens']}, not {expected}")


def row_at_the_start():
    total_kept("at-start", 20, stage(verifier_completed_at=FINISHED), [usage("worker", WORKED, 13), usage("verifier", STARTED, 7)])


def verifier_start_unknown():
    total_kept("no-start", 18, stage(verifier_completed_at=FINISHED, verifier_started_at=None),
               [usage("worker", WORKED, 13), usage("verifier", "2026-12-19T08:50:00Z", 5, "fail")])


def receipt_in_the_budget():
    total_kept("budget", 20, stage(verifier_completed_at=FINISHED), [usage("worker", WORKED, 13)],
               {"v1": usage("verifier", FINISHED, 7, dispatch_id="v1", run_id=RUN)})


def complete_rows():
    got = summary("complete", stage(verifier_completed_at=FINISHED),
                  [usage("worker", WORKED, 13), usage("verifier", "2026-12-19T08:50:00Z", 5, "fail"),
                   usage("verifier", FINISHED, 7)], [PASSED])
    check(got["total_tokens"] == 25, f"complete rows total {got['total_tokens']}, not 25")


def verifier_in_flight():
    row = dict(stage(), status="in_progress", completed_at=None)
    got = summary("in-flight", row, [usage("worker", WORKED, 13)], outcome="halted")
    check(got["total_tokens"] == 13, f"a verifier still running changed the known total to {got['total_tokens']}")


# --- cost-headroom.py -------------------------------------------------------

def spend(card, role, day, result="pass", **extra):
    return dict(dict(ts=f"2026-12-{day}T12:00:00Z", stage_id=card, role=role, result=result, model="m",
                auth_route="subscription", total_tokens=10, cost_usd_est=1, total_cost_usd_est=1,
                pricing=dict(pricing_status="exact")), **extra)


def landed(name, rows, expected, status="completed"):
    path = repo(name, [dict(id=card, status=status) for card in sorted({row["stage_id"] for row in rows})], rows)
    got = {}
    for day in expected:
        done = subprocess.run([sys.executable, "-B", str(root / "scripts/cost-headroom.py"), str(path),
                               "--day", f"2026-12-{day}", "--api-cap", "50"], capture_output=True, text=True)
        check(done.returncode == 0, f"cost-headroom.py exited {done.returncode}: {done.stderr[:200]}")
        got[day] = json.loads(done.stdout)
    counts = {day: result["landed_cards"] for day, result in got.items()}
    check(counts == expected, f"landed cards by day are {counts}, not {expected}")
    return got


def card_over_two_days():
    got = landed("two-days", [spend("a", "worker", 19), spend("a", "verifier", 20), spend("b", "worker", 20),
                              spend("b", "verifier", 20)], {19: 0, 20: 2})
    check((got[19]["equivalent_usd"], got[20]["equivalent_usd"]) == (1, 3), "the day's spend moved with the landing")
    check((got[19]["per_landed_usd"], got[20]["per_landed_usd"]) == (None, 1.5),
          "per_landed_usd is not the day's spend over the cards that landed that day")


def last_passing_verifier():
    landed("two-passes", [spend("a", "verifier", 18), spend("a", "worker", 19), spend("a", "verifier", 20)],
           {18: 0, 19: 0, 20: 1})


def row_after_the_pass():
    landed("late-row", [spend("a", "worker", 19), spend("a", "verifier", 19), spend("a", "referee", 20),
                        spend("a", "verifier", 21, "fail")], {19: 1, 20: 0, 21: 0})


def no_passing_verifier():
    landed("accepted", [spend("a", "worker", 19), spend("a", "verifier", 20, "fail")], {19: 0, 20: 1})


def rows_out_of_order():
    landed("order", [spend("a", "verifier", 20), spend("a", "worker", 19), spend("a", "verifier", 18),
                     spend("b", "verifier", 19, "fail"), spend("b", "worker", 18)], {18: 0, 19: 1, 20: 1})


def utc_offsets():
    # 01:30 UTC on the 21st, then 22:30 UTC on the 20th.
    landed("west", [spend("a", "worker", 20), spend("a", "verifier", 20, ts="2026-12-20T23:30:00-02:00")], {20: 0, 21: 1})
    landed("east", [spend("a", "worker", 19), spend("a", "verifier", 20, ts="2026-12-21T00:30:00+02:00")],
           {19: 0, 20: 1, 21: 0})


def same_id_on_two_days():
    landed("ids", [spend("a", "verifier", 19, dispatch_id="x"), spend("b", "verifier", 20, dispatch_id="x")], {19: 1, 20: 1})


def card_not_landed():
    landed("open", [spend("a", "worker", 19), spend("a", "verifier", 19)], {19: 0}, status="verifier_failed")


# --- reconcile-costs.py -----------------------------------------------------

START, END, HOUR_24 = "2026-11-01T00:00:00Z", "2026-12-01T00:00:00Z", "2026-11-30T24:00:00Z"
CHARGE = dict(provider="openai", start=START, end=END, id="a", kind="api", amount_usd=5, coverage="complete")
CALL = dict(ts="2026-11-30T23:59:59Z", identity="GPT-6.2 Sol <gpt-6-2-sol@local>", stage_id="10-card",
            role="worker", dispatch_id="one", auth_route="api", pricing=dict(pricing_status="exact"),
            metered_api_usd_est=4)


def reconcile(name, charge=CHARGE, call=CALL, start=START, end=END):
    files = [scratch / f"{name}-{kind}.jsonl" for kind in ("billing", "ledger")]
    for path, row in zip(files, (charge, call)):
        path.write_text(json.dumps(row) + "\n")
    return subprocess.run([sys.executable, "-B", str(root / "scripts/reconcile-costs.py"), "--billing", str(files[0]),
                           "--ledger", str(files[1]), "--provider", "openai", "--start", start, "--end", end],
                          capture_output=True, text=True)


def hour_24():
    for name, field, change in (("billing start", "billing line 1 start", dict(charge=dict(CHARGE, start=HOUR_24))),
                                ("argument start", "start", dict(start=HOUR_24)),
                                ("ledger", "ledger line 1 ts", dict(call=dict(CALL, ts=HOUR_24))),
                                ("billing end", "billing line 1 end", dict(charge=dict(CHARGE, end=HOUR_24))),
                                ("argument end", "end", dict(end=HOUR_24))):
        done = reconcile("hour24-" + name.replace(" ", "-"), **change)
        check(done.returncode == 2 and not done.stdout and f"{field}: expected a valid UTC timestamp" in done.stderr,
              f"{HOUR_24} as the {name} value was not refused by name "
              f"(exit {done.returncode}): {(done.stderr or done.stdout).strip()[-200:]}")


def last_second():
    done = reconcile("last-second")
    check(done.returncode == 0, f"reconcile-costs.py exited {done.returncode}: {done.stderr[:200]}")
    check(json.loads(done.stdout)["metered_api_usd_est"] == 4, "the last second of the period is not counted in it")


changed = [missing_verifier_row, missing_row_by_verdict, missing_row_by_completion, earlier_verifier_row,
           row_from_another_run, row_without_a_time,
           card_over_two_days, last_passing_verifier, row_after_the_pass, no_passing_verifier,
           rows_out_of_order, utc_offsets, hour_24]
controls = [complete_rows, row_at_the_start, verifier_start_unknown, receipt_in_the_budget, verifier_in_flight,
            same_id_on_two_days, card_not_landed, last_second]
cases = {case.__name__: case for case in changed + controls}
if chosen == ["controls"]:
    chosen = [case.__name__ for case in controls]
unknown = [name for name in chosen if name not in cases]
if unknown:
    sys.exit("no such case: " + ", ".join(unknown))
chosen = chosen or list(cases)
failures = []
for name in chosen:
    try:
        cases[name]()
    except Wrong as wrong:
        failures.append(f"{name}: {wrong}")
if failures:
    sys.exit("FAIL: 382-cost-reports-do-not-miscount: " + "; ".join(failures))
print(f"PASS: 382-cost-reports-do-not-miscount ({len(chosen)} cases)")
PY
# AUTOMETTA-CONTRACT-END
