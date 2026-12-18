"""Report role overlap from one exported UTF-8 cost-log JSONL slice.

Example: python3 -IB scripts/overlap-report.py exported-cost-log.jsonl

Supply one repository and observation period. Each usable object supplies a
non-empty repo and stage_id, a worker, verifier, fixer or referee role, a UTC
ts (YYYY-MM-DDTHH:MM:SSZ), and a positive integer wall_clock_s. Each row is
a separate attempt. Optional result values of aborted and refused mark
interruptions, whose elapsed time still counts. Blank lines and retired
phat-controller rows are ignored. Otherwise valid zero-second rows are
also ignored because the producer can use zero when timing is unavailable.
Malformed JSON and other unusable rows are rejected. File and UTF-8 errors
or multiple repo names anywhere in the parsed objects stop the report.

The reap_estimate basis uses half-open intervals ending at ts and starting
wall_clock_s seconds earlier. Workers and verifiers can include reap latency.
For fixers and referees the elapsed sample precedes token accounting and
cost-log collection, so the row timestamp can also shift the inferred start.
Even a clean slice cannot establish coverage, useful work, or exact process
times. Elapsed time can include a refusal or an unsuccessful attempt.

The JSON report counts valid, ignored, rejected and interrupted rows. The
span_s covers the earliest start to latest end, busy_s is the union across
all four roles, and idle_s is span_s minus busy_s. Only intersections between
different-stage verifiers and workers appear in measured triples
[verifier stage, worker stage, seconds]. Their union is overlap_s. Rejections
or a lack of valid rows mark the report incomplete. Without valid rows the
four durations are null and both triple lists are empty.

On complete input, each uninterrupted verifier with no measured overlap may
have a hypothetical triple for its earliest uninterrupted different-stage
worker starting at or after its end. Ties use worker stage then duration. The
shorter duration gives a timing-only ceiling. Both lists are sorted by
triple and retain repeated entries from separate attempts. Gaps and ceilings
cannot establish dispatch mode, eligibility, cause or guaranteed savings.
"""

import json
import re
import sys
from datetime import datetime, timedelta
from typing import NamedTuple


ROLES = ("worker", "verifier", "fixer", "referee")
UTC_SECONDS = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")
EPOCH = datetime(1970, 1, 1)
SECOND = timedelta(seconds=1)


class Attempt(NamedTuple):
    stage: str
    role: str
    end: int
    duration: int
    interrupted: bool

    @property
    def start(self):
        return self.end - self.duration


def reject_constant(value):
    raise ValueError(f"invalid JSON constant: {value}")


def parse_attempt(row):
    stage, role = row.get("stage_id"), row.get("role")
    stamp, duration = row.get("ts"), row.get("wall_clock_s")
    if not isinstance(stage, str) or not stage or role not in ROLES:
        return None
    if type(duration) is not int or duration < 0:
        return None
    if not isinstance(stamp, str) or not UTC_SECONDS.fullmatch(stamp):
        return None
    try:
        end = (datetime.fromisoformat(stamp[:-1]) - EPOCH) // SECOND
    except ValueError:
        return None
    return Attempt(stage, role, end, duration, row.get("result") in ("aborted", "refused"))


def read_attempts(path):
    attempts = []
    ignored = rejected = 0
    repo = None
    with open(path, encoding="utf-8", newline="\n") as source:
        for line in source:
            if not line.strip():
                continue
            try:
                row = json.loads(line, parse_constant=reject_constant)
            except (ValueError, RecursionError):
                rejected += 1
                continue
            if not isinstance(row, dict):
                rejected += 1
                continue

            name = row.get("repo")
            has_repo = isinstance(name, str) and bool(name)
            if has_repo:
                if repo is not None and name != repo:
                    raise ValueError("multiple repository names in input")
                repo = name
            if row.get("role") == "phat-controller":
                ignored += 1
                continue

            attempt = parse_attempt(row) if has_repo else None
            if attempt is None:
                rejected += 1
            elif attempt.duration == 0:
                ignored += 1
            else:
                attempts.append(attempt)
    return attempts, ignored, rejected


def union_seconds(intervals):
    seconds = 0
    previous_end = None
    for start, end in sorted(intervals):
        if previous_end is not None:
            start = max(start, previous_end)
        if start < end:
            seconds += end - start
            previous_end = end
    return seconds


def worker_verifier_overlap(attempts, incomplete):
    workers = sorted(
        (attempt for attempt in attempts if attempt.role == "worker"),
        key=lambda worker: (worker.start, worker.stage, worker.duration),
    )
    measured, hypothetical, intersections = [], [], []
    for verifier in (attempt for attempt in attempts if attempt.role == "verifier"):
        verifier_start = verifier.start
        can_project = not incomplete and not verifier.interrupted
        for worker in workers:
            if worker.stage == verifier.stage:
                continue
            if worker.start >= verifier.end:
                if not can_project:
                    break
                if not worker.interrupted:
                    ceiling = min(verifier.duration, worker.duration)
                    hypothetical.append((verifier.stage, worker.stage, ceiling))
                    break
                continue

            start = max(verifier_start, worker.start)
            end = min(verifier.end, worker.end)
            if start < end:
                intersections.append((start, end))
                measured.append((verifier.stage, worker.stage, end - start))
                can_project = False
    return union_seconds(intersections), sorted(measured), sorted(hypothetical)


def report(path):
    attempts, ignored, rejected = read_attempts(path)
    incomplete = rejected > 0 or not attempts
    span = busy = idle = overlap = None
    measured, hypothetical = [], []
    if attempts:
        intervals = [(attempt.start, attempt.end) for attempt in attempts]
        span = max(end for _, end in intervals) - min(start for start, _ in intervals)
        busy = union_seconds(intervals)
        idle = span - busy
        overlap, measured, hypothetical = worker_verifier_overlap(attempts, incomplete)
    return {
        "basis": "reap_estimate",
        "valid": len(attempts),
        "ignored": ignored,
        "rejected": rejected,
        "interrupted": sum(attempt.interrupted for attempt in attempts),
        "incomplete": incomplete,
        "span_s": span,
        "busy_s": busy,
        "idle_s": idle,
        "overlap_s": overlap,
        "measured": measured,
        "hypothetical": hypothetical,
    }


def main():
    if len(sys.argv) != 2:
        print("usage: python3 -IB scripts/overlap-report.py FILE", file=sys.stderr)
        return 2
    try:
        result = report(sys.argv[1])
    except (OSError, ValueError) as error:
        print(f"overlap-report: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
