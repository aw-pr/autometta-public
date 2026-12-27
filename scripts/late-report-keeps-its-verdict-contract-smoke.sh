#!/usr/bin/env bash
# Frozen contract for stage card 481. A run summary shows the verdict of the
# report the harness observed, even when the report's own `ran_at` is later
# than the stage's completion. Offline.
#
# Usage: late-report-keeps-its-verdict-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/481-late-report-keeps-its-verdict.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
RUN, OTHER = "run-20261219-080000", "run-20261219-090000"
CARD = "01-card"
REPORT = f"state/verifiers/{CARD}.json"
STARTED, OBSERVED, COMPLETED = "2026-12-19T09:05:00Z", "2026-12-19T09:30:00Z", "2026-12-19T09:31:00Z"
IN_TIME, LATE, NEXT_DAY = "2026-12-19T09:20:00Z", "2026-12-19T09:41:00Z", "2026-12-20T09:20:00Z"
COMMIT = "0123456789abcdef0123456789abcdef01234567"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def summary(work, ran_at, overall="PASS", receipt=(), stage=(), others=(), halted_at=None, no_receipt=False, run_id=None):
    """The stage's entry. `receipt` and `stage` change fields of a record the tick would write."""
    (work / "state/verifiers").mkdir(parents=True)
    report = dict(stage_id=CARD, overall=overall, ran_at=ran_at, run_id=run_id)
    body = json.dumps({key: value for key, value in report.items() if value is not None})
    (work / REPORT).write_text(body)
    bound = dict(dispatch=f"1:{STARTED}", artefact=REPORT, reported_at=ran_at,
                 sha256=hashlib.sha256(body.encode()).hexdigest())
    row = dict(id=CARD, run_id=RUN, status="completed", started_at="2026-12-19T08:10:00Z", completed_at=COMPLETED,
               verifier_attempts=1, verifier_started_at=STARTED, verifier_completed_at=OBSERVED,
               verifier_completed_receipt=dict(bound, **dict(receipt)), verifier_artefact=REPORT, commit=COMMIT)
    if no_receipt:
        del row["verifier_completed_receipt"]
    row.update(dict(stage))
    (work / "state/state.yaml").write_text(json.dumps({"stages": [*others, row]}))
    (work / "state/cost-log.jsonl").write_text("".join(json.dumps(entry) + "\n" for entry in (
        dict(ts="2026-12-19T09:00:00Z", stage_id=CARD, role="worker", result="pass", total_tokens=13, run_id=RUN),
        dict(ts=OBSERVED, stage_id=CARD, role="verifier", result="pass", total_tokens=7, run_id=RUN))))
    if halted_at:
        (work / "state/budget.json").write_text(json.dumps(
            dict(halted=True, halted_at=halted_at, halt_reason="token-cap", run_id=RUN)))
    done = subprocess.run(["bash", str(root / "scripts/run-summary.sh"), str(work), RUN,
                           "halted" if halted_at else "finished"], capture_output=True, text=True, timeout=60)
    require(done.returncode == 0, f"run-summary.sh exited {done.returncode}: {done.stderr[-200:]}")
    return json.loads(done.stdout)["stages"][0]


def shows(label, got, verdict):
    require(got["verdict"] == verdict, f"{label}: the verdict is {got['verdict']}, not {verdict}")


def case_late(work):
    """The harness hashed this very report while the stage was open."""
    for index, (ran_at, overall) in enumerate(((LATE, "PASS"), (NEXT_DAY, "PASS"), (LATE, "FAIL"))):
        got = summary(work / str(index), ran_at, overall)
        want = dict(id=CARD, status="completed", verdict=overall, worker_attempts=1, retries=0,
                    total_tokens=20, landed_commit=COMMIT)
        require(got == want, f"{overall} reported at {ran_at}: {got}, not {want}")
    shows("the receipt's own reported_at does not bind", summary(work / "reported", LATE, receipt=dict(reported_at=None)), "PASS")


def case_late_before_a_halt(work):
    shows("observed before the halt", summary(work, LATE, halted_at="2026-12-19T09:35:00Z"), "PASS")


def case_unbound(work):
    """A late report the harness did not observe for this dispatch stays unknown."""
    for label, options in (
        ("no receipt", dict(no_receipt=True)),
        ("null receipt", dict(stage=dict(verifier_completed_receipt=None))),
        ("receipt is not an object", dict(stage=dict(verifier_completed_receipt="seen"))),
        ("the report changed after it was observed", dict(receipt=dict(sha256="0" * 64))),
        ("another dispatch: attempt", dict(receipt=dict(dispatch=f"2:{STARTED}"))),
        ("another dispatch: start", dict(receipt=dict(dispatch="1:2026-12-19T08:30:00Z"))),
        ("another file", dict(receipt=dict(artefact="state/verifiers/02-card.json"))),
        ("no observed time", dict(stage=dict(verifier_completed_at=None))),
        ("unreadable observed time", dict(stage=dict(verifier_completed_at="yesterday"))),
    ):
        shows(label, summary(work / label.replace(" ", "-").replace(":", ""), LATE, **options), None)


def case_observed_time_decides(work):
    """The observed time must itself belong to this run."""
    shows("observed after the halt", summary(work / "halt", LATE, halted_at="2026-12-19T09:25:00Z"), None)
    shows("observed after completion", summary(work / "after", LATE, stage=dict(verifier_completed_at="2026-12-19T09:35:00Z")), None)
    shows("observed before the verifier started", summary(work / "before", LATE, stage=dict(verifier_completed_at="2026-12-19T09:04:00Z")), None)
    other = dict(id=CARD, run_id=OTHER, status="pending")
    shows("another run holds the same card", summary(work / "shared", LATE, others=[other]), None)


def case_controls(work):
    shows("in time", summary(work / "in-time", IN_TIME), "PASS")
    shows("in time, no receipt", summary(work / "plain", IN_TIME, no_receipt=True), "PASS")
    shows("in time, malformed receipt", summary(work / "malformed", IN_TIME, stage=dict(verifier_completed_receipt="seen")), "PASS")
    shows("exactly at completion, no receipt", summary(work / "equal", COMPLETED, no_receipt=True), "PASS")
    shows("no ran_at, no receipt", summary(work / "undated", None, no_receipt=True), "PASS")
    shows("late, but the report names this run", summary(work / "named", LATE, no_receipt=True, run_id=RUN), "PASS")
    shows("before the verifier started", summary(work / "early", "2026-12-19T09:04:00Z"), None)


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = []
for name in chosen:
    try:
        with tempfile.TemporaryDirectory() as temp:
            cases[name](Path(temp).resolve())
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 481-late-report-keeps-its-verdict: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 481-late-report-keeps-its-verdict\n'
