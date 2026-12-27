#!/usr/bin/env bash
# lesson-receipts.sh - per-dispatch receipts for the lessons a role was shown.
#
# Appends IDs only (never advice text, prompts or notes) to
# REPO/state/lesson-receipts/events.jsonl, one JSON object per line:
#   started  a role dispatch began (worker attempt ordinal, or the worker
#            dispatch a verifier is checking)
#   shown    a lesson ID was in the prompt that role received
#   applied  that role reported `USED-LESSON: <id>` on a line of its own
#   outcome  the independent verdict the harness consumed for that exposure
#   bound    the worker dispatch the state was on when the tick saw it exit,
#            while its pid was still the one authoritative registration
# Each consumed verdict is first pinned in consumed/<run>__<stage>__<dispatch>.json
# (atomic, first write wins); events missing from the ledger after a crash are
# re-appended from those records on the next consume, reconcile or read.
# Handover and launched publish their halves in a private launch directory.
# The side that finds both and claims recording removes the directory. Neither
# waits for the other or the ledger lock. Under a held lock, resolved events
# are published atomically in pending/ and merged in recording order before
# the next locked write, reconcile or read. Replays are deduplicated.
# A reader row is one `shown` exposure; the other events only decorate it.
# Observation only: the writers fail open and never change dispatch, budget
# or verdict handling. Contract: docs/learning-log.md, Lesson outcomes.
#
# Usage:
#   lesson-receipts.sh outcomes REPO [--id ID] [--json]
#   lesson-receipts.sh dispatch REPO STAGE worker|verifier [--pid N] [--member N] < lessons-block
#   lesson-receipts.sh handover REPO STAGE worker|verifier -- PROVIDER-COMMAND...
#   lesson-receipts.sh launched LAUNCH-DIR PID
#   lesson-receipts.sh bind-worker REPO STAGE PID
#   lesson-receipts.sh worker-applied REPO STAGE ENVELOPE
#   lesson-receipts.sh consume REPO STAGE ARTEFACT
#   lesson-receipts.sh reconcile REPO

set -uo pipefail

# The program is read into a variable so stdin stays free for the lessons block.
IFS= read -r -d '' program <<'PY' || true
import argparse
import contextlib
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import uuid
from pathlib import Path

LESSON = re.compile(r"P-\d{8}-[0-9a-f]{4}")
SHOWN_ROW = re.compile(r"^- (P-\d{8}-[0-9a-f]{4}): ", re.M)
USED_LINE = re.compile(r"^[ \t]*USED-LESSON: (P-\d{8}-[0-9a-f]{4})[ \t]*$", re.M)
EVENTS = Path("state/lesson-receipts/events.jsonl")
KEY = ("run_id", "stage_id", "role", "dispatch_id", "lesson_id")


def parse_lines(path):
    try:
        raw = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return []
    events = []
    for line in raw.splitlines():
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if isinstance(event, dict) and all(isinstance(event.get(k), str) for k in ("run_id", "stage_id", "dispatch_id")):
            events.append(event)
    return events


def exposure_key(event):
    return tuple(event.get(k) for k in KEY)


def dedupe_key(event):
    return json.dumps([event.get("event"), *exposure_key(event), event.get("panellist")], sort_keys=True)


def take_lock(lock):
    try:
        lock.mkdir()
    except FileExistsError:
        # Preserve the stale-lock rule. A competing writer may acquire the
        # lock after removal; the caller then handles the refusal as usual.
        try:
            if time.time() - lock.stat().st_mtime <= 60:
                return False
            lock.rmdir()
            lock.mkdir()
        except OSError:
            return False
    return True


@contextlib.contextmanager
def locked(repo, *, wait=True):
    """Directory lock beside the ledger; yields False when it cannot be taken."""
    lock = Path(str(repo / EVENTS) + ".lock")
    held = False
    try:
        lock.parent.mkdir(parents=True, exist_ok=True)
        held = take_lock(lock)
        waited = 0.0
        while wait and not held and waited < 10:
            time.sleep(0.05)
            waited += 0.05
            held = take_lock(lock)
    except OSError:
        held = False
    try:
        yield held
    finally:
        if held:
            try:
                lock.rmdir()
            except OSError:
                pass


def write_all(fd, data):
    view = memoryview(data)
    while view:
        written = os.write(fd, view)
        if written <= 0:
            raise OSError("short write")
        view = view[written:]


def append_locked(repo, new_events):
    path = repo / EVENTS
    existing = parse_lines(path)
    seen = {dedupe_key(e) for e in existing}
    fresh = []
    for event in new_events:
        if event.get("event") == "started" and event.get("role") == "worker" and event.get("attempt") is None:
            prior = [e for e in existing if e.get("event") == "started" and e.get("role") == "worker"
                     and e["run_id"] == event["run_id"] and e["stage_id"] == event["stage_id"]]
            same = next((e for e in prior if e["dispatch_id"] == event["dispatch_id"]), None)
            event["attempt"] = same["attempt"] if same else len(prior) + 1
            for other in new_events:
                if other.get("event") == "shown" and other["dispatch_id"] == event["dispatch_id"]:
                    other["attempt"] = event["attempt"]
        key = dedupe_key(event)
        if key not in seen:
            seen.add(key)
            fresh.append(event)
    if not fresh:
        return
    lead = ""
    try:
        with path.open("rb") as handle:
            handle.seek(0, os.SEEK_END)
            if handle.tell():
                handle.seek(-1, os.SEEK_END)
                if handle.read(1) != b"\n":
                    lead = "\n"
    except OSError:
        pass
    payload = lead + "".join(json.dumps(e, sort_keys=True) + "\n" for e in fresh)
    fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o644)
    try:
        write_all(fd, payload.encode("utf-8"))
        os.fsync(fd)
    finally:
        os.close(fd)


def write_temp(path, data):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        write_all(fd, data)
        os.fsync(fd)
    finally:
        os.close(fd)


def publish(path, data):
    tmp = path.with_name(f".{path.name}-{uuid.uuid4().hex}.tmp")
    write_temp(tmp, data)
    os.replace(tmp, path)


def pending_dir(repo):
    return repo / EVENTS.parent / "pending"


def pending_files(repo):
    return sorted(pending_dir(repo).glob("*.json"))


def set_aside(repo, events):
    directory = pending_dir(repo)
    directory.mkdir(parents=True, exist_ok=True)
    token = uuid.uuid4().hex
    tmp = directory / f".{token}.tmp"
    write_temp(tmp, json.dumps(events, sort_keys=True).encode("utf-8"))
    # Order receipts by recording time, independently of dispatch pid.
    os.replace(tmp, directory / f"{time.time_ns():020d}-{token}.json")


def merge_pending_locked(repo):
    for path in pending_files(repo):
        events = json.loads(path.read_text(encoding="utf-8"))
        append_locked(repo, events)
        # append_locked deduplicates a replay if a crash leaves this file.
        path.unlink()


def append_events(repo, new_events, *, wait=True):
    """Append events not already present, under a directory lock. Fails open."""
    if not new_events:
        return False
    try:
        with locked(repo, wait=wait) as held:
            if not held:
                if not wait:
                    set_aside(repo, new_events)
                    return True
                return False
            merge_pending_locked(repo)
            append_locked(repo, new_events)
            return True
    except OSError:
        return False


def record_dir(repo):
    return repo / EVENTS.parent / "consumed"


def safe(part):
    return re.sub(r"[^A-Za-z0-9._#-]", "_", part)


def record_events(repo):
    out = []
    try:
        files = sorted(record_dir(repo).glob("*.json"))
    except OSError:
        return out
    for file in files:
        try:
            record = json.loads(file.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if isinstance(record, dict) and isinstance(record.get("events"), list):
            out += [e for e in record["events"] if isinstance(e, dict)
                    and all(isinstance(e.get(k), str) for k in ("run_id", "stage_id", "dispatch_id"))]
    return out


def reconcile(repo):
    """Merge deferred receipts and replay pinned consumption records."""
    pending = record_events(repo)
    if pending or pending_files(repo):
        try:
            with locked(repo) as held:
                if held:
                    merge_pending_locked(repo)
                    append_locked(repo, pending)
        except OSError:
            pass


def read_ledger(repo):
    return parse_lines(repo / EVENTS) + record_events(repo)


def read_events(repo):
    if pending_files(repo):
        reconcile(repo)
    return read_ledger(repo)


def load_state_stage(repo, stage_id):
    state = repo / "state" / "state.yaml"
    try:
        out = subprocess.run(["yq", "-o=json", ".", str(state)], capture_output=True, text=True, timeout=20, check=True).stdout
        for stage in json.loads(out).get("stages", []):
            if stage.get("id") == stage_id:
                return stage
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return None


def now():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def lessons_in(block):
    return list(dict.fromkeys(SHOWN_ROW.findall(block)))


def run_of(stage):
    run_id = stage.get("run_id")
    return run_id if isinstance(run_id, str) and run_id else "no-run"


def current_worker_start(events, stage, stage_id):
    """The started event of the worker dispatch the stage record names.

    The identity is the stage's worker_dispatch_id, and only a `bound` event
    for exactly that identity confirms it. A missing binding leaves the
    identity unknown; nothing falls back to a timestamp, a pid or an earlier
    attempt."""
    dispatch = stage.get("worker_dispatch_id")
    if not isinstance(dispatch, str) or not dispatch:
        return None
    run_id = run_of(stage)
    if not any(e.get("event") == "bound" and e.get("role") == "worker" and e["run_id"] == run_id
               and e["stage_id"] == stage_id and e["dispatch_id"] == dispatch for e in events):
        return None
    starts = [e for e in events if e.get("event") == "started" and e.get("role") == "worker"
              and e["run_id"] == run_id and e["stage_id"] == stage_id and e["dispatch_id"] == dispatch]
    return starts[0] if starts else None


def verifier_dispatch_id(stage):
    attempts = stage.get("verifier_attempts") or 0
    started = stage.get("verifier_started_at") or ""
    return f"{attempts}:{started}" if started else None


def dispatch_events(args, block, events):
    stage = load_state_stage(args.repo, args.stage)
    if not stage:
        return []
    run_id = run_of(stage)
    if args.role == "worker":
        if not args.pid or not stage.get("started_at"):
            return []
        dispatch = f"worker:{stage['started_at']}:{args.pid}"
        started = [dict(event="started", run_id=run_id, stage_id=args.stage, role="worker",
                        dispatch_id=dispatch, attempt=None, recorded_at=now())]
        dispatches = [dispatch]
        attempt = None
    else:
        parent = verifier_dispatch_id(stage)
        if not parent:
            return []
        worker = current_worker_start(events, stage, args.stage)
        attempt = worker["attempt"] if worker else 0
        dispatch = f"{parent}#{args.member}" if args.member is not None else parent
        started = [dict(event="started", run_id=run_id, stage_id=args.stage, role="verifier",
                        dispatch_id=dispatch, attempt=attempt, recorded_at=now(),
                        verifies=worker["dispatch_id"] if worker else None, verifier_dispatch_id=parent)]
        dispatches = [dispatch]
    shown = [dict(event="shown", run_id=run_id, stage_id=args.stage, role=args.role, dispatch_id=d,
                  attempt=attempt, lesson_id=lesson, recorded_at=now())
             for d in dispatches for lesson in lessons_in(block)]
    return started + shown


def verb_dispatch(args):
    if os.environ.get("AUTOMETTA_DRY_RUN") == "1":
        return
    events = dispatch_events(args, sys.stdin.read(), read_events(args.repo))
    append_events(args.repo, events)


def record_launch(directory):
    handover = directory / "handover.json"
    pid_file = directory / "pid"
    if not handover.is_file() or not pid_file.is_file():
        return
    claimed = directory / "claimed.json"
    try:
        # Consuming the hand-over file is the exclusive claim. Its original
        # name cannot reappear, even while the claimant removes the directory.
        handover.rename(claimed)
    except OSError:
        # The other side claimed recording, possibly already removing the dir.
        return
    try:
        half = json.loads(claimed.read_text(encoding="utf-8"))
        args = argparse.Namespace(repo=Path(half["repo"]), stage=half["stage"],
                                  role=half["role"], member=None,
                                  pid=pid_file.read_text(encoding="utf-8").strip())
        events = dispatch_events(args, half["block"], read_ledger(args.repo))
        append_events(args.repo, events, wait=False)
    finally:
        shutil.rmtree(directory, ignore_errors=True)


def verb_handover(args):
    launch = os.environ.get("AUTOMETTA_RECEIPT_LAUNCH_DIR")
    if not launch or os.environ.get("AUTOMETTA_DRY_RUN") == "1":
        return
    directory = Path(launch)
    half = dict(repo=str(args.repo), stage=args.stage, role=args.role,
                block=os.environ.get("AUTOMETTA_DISPATCH_LESSONS", ""))
    publish(directory / "handover.json", json.dumps(half).encode("utf-8"))
    record_launch(directory)


def verb_launched(args):
    if not args.launch or not args.pid or os.environ.get("AUTOMETTA_DRY_RUN") == "1":
        return
    directory = Path(args.launch)
    publish(directory / "pid", (args.pid + "\n").encode("utf-8"))
    record_launch(directory)


def verb_bind_worker(args):
    repo = args.repo
    stage = load_state_stage(repo, args.stage)
    if not stage or not args.pid or not stage.get("started_at") or str(stage.get("worker_pid")) != str(args.pid):
        return
    dispatch = f"worker:{stage['started_at']}:{args.pid}"
    run_id = run_of(stage)
    events = read_events(repo)
    start = next((e for e in events if e.get("event") == "started" and e.get("role") == "worker"
                  and e["run_id"] == run_id and e["stage_id"] == args.stage and e["dispatch_id"] == dispatch), None)
    append_events(repo, [dict(event="bound", run_id=run_id, stage_id=args.stage, role="worker", dispatch_id=dispatch,
                              started_at=stage["started_at"], attempt=start["attempt"] if start else None,
                              recorded_at=now())])


def exposures(events):
    shown = {}
    for event in events:
        if event.get("event") == "shown" and isinstance(event.get("lesson_id"), str) and LESSON.fullmatch(event["lesson_id"]):
            shown.setdefault(exposure_key(event), event)
    return shown


def applied_events(repo, run_id, stage_id, role, dispatch, text, panellist=None):
    shown = exposures(read_events(repo))
    out = []
    for lesson in dict.fromkeys(USED_LINE.findall(text or "")):
        key = (run_id, stage_id, role, dispatch, lesson)
        if key in shown:
            event = dict(event="applied", run_id=run_id, stage_id=stage_id, role=role, dispatch_id=dispatch,
                         attempt=shown[key]["attempt"], lesson_id=lesson, recorded_at=now())
            if panellist is not None:
                event["panellist"] = panellist
            out.append(event)
    return out


def verb_worker_applied(args):
    repo = args.repo
    stage = load_state_stage(repo, args.stage)
    if not stage:
        return
    start = current_worker_start(read_events(repo), stage, args.stage)
    if not start:
        return
    try:
        notes = json.loads(Path(args.file).read_text(encoding="utf-8")).get("notes")
    except (OSError, ValueError, AttributeError):
        return
    if isinstance(notes, str):
        append_events(repo, applied_events(repo, run_of(stage), args.stage, "worker", start["dispatch_id"], notes))


def verb_consume(args):
    repo = args.repo
    stage = load_state_stage(repo, args.stage)
    if stage:
        run_id, parent = run_of(stage), verifier_dispatch_id(stage)
        if parent:
            pin_consumption(repo, args, stage, run_id, parent)
    reconcile(repo)


def pin_consumption(repo, args, stage, run_id, parent):
    path = record_dir(repo) / f"{safe(run_id)}__{safe(args.stage)}__{safe(parent)}.json"
    if path.exists():
        return
    artefact_path = Path(args.file)
    if not artefact_path.is_absolute():
        artefact_path = repo / artefact_path
    try:
        raw = artefact_path.read_bytes()
        artefact = json.loads(raw.decode("utf-8"))
    except (OSError, ValueError):
        raw, artefact = b"", {}
    if not isinstance(artefact, dict):
        artefact = {}
    verdict = "PASS" if artefact.get("overall") == "PASS" else "FAIL"
    events = read_events(repo)
    family = [e for e in events if e.get("event") == "started" and e["role"] == "verifier"
              and e["run_id"] == run_id and e["stage_id"] == args.stage
              and (e["dispatch_id"] == parent or e["dispatch_id"].startswith(parent + "#"))]
    if not family:
        return
    new = []
    if isinstance(artefact.get("panellists"), list):
        return
    if isinstance(artefact.get("additional_findings"), str):
        new += applied_events(repo, run_id, args.stage, "verifier", parent, artefact["additional_findings"])
    targets = {e["dispatch_id"] for e in family} | {e["verifies"] for e in family if e.get("verifies")}
    taken = {exposure_key(e) for e in events if e.get("event") == "outcome"}
    for key, shown in exposures(events).items():
        if key[0] == run_id and key[1] == args.stage and key[3] in targets and key not in taken:
            new.append(dict(event="outcome", run_id=run_id, stage_id=args.stage, role=key[2], dispatch_id=key[3],
                            attempt=shown["attempt"], lesson_id=key[4], verdict=verdict,
                            verifier_dispatch_id=parent, recorded_at=now()))
    record = dict(run_id=run_id, stage_id=args.stage, verifier_dispatch_id=parent, verdict=verdict,
                  artefact_sha256=hashlib.sha256(raw).hexdigest() if raw else None, events=new)
    with locked(repo) as held:
        if not held or path.exists():
            return
        try:
            merge_pending_locked(repo)
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_name(path.name + f".tmp{os.getpid()}")
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
            try:
                write_all(fd, json.dumps(record, sort_keys=True).encode("utf-8"))
                os.fsync(fd)
            finally:
                os.close(fd)
            os.replace(tmp, path)
        except OSError:
            return


def outcome_rows(repo, lesson=None):
    reconcile(repo)
    events = read_events(repo)
    rows = {}
    for key, shown in exposures(events).items():
        if lesson and key[4] != lesson:
            continue
        rows[key] = dict(lesson_id=key[4], run_id=key[0], stage_id=key[1], attempt=shown.get("attempt"), role=key[2],
                         dispatch_id=key[3], application="unreported", verdict=None, verifier_dispatch_id=None,
                         reported_by=[], references=dict(
                             events=str(EVENTS), verifier=f"state/verifiers/{key[1]}.json"))
    for event in events:
        row = rows.get(exposure_key(event)) if event.get("event") in ("applied", "outcome") else None
        if row is None:
            continue
        if event["event"] == "applied":
            row["application"] = "applied"
            if event.get("panellist") is not None and event["panellist"] not in row["reported_by"]:
                row["reported_by"].append(event["panellist"])
        elif row["verdict"] is None and event.get("verdict") in ("PASS", "FAIL"):
            row["verdict"] = event["verdict"]
            row["verifier_dispatch_id"] = event.get("verifier_dispatch_id")
    for row in rows.values():
        if not row["reported_by"]:
            del row["reported_by"]
    return sorted(rows.values(), key=lambda r: (r["lesson_id"], r["run_id"], r["stage_id"], r["attempt"] or 0, r["role"], r["dispatch_id"]))


def verb_outcomes(args):
    if args.id and not LESSON.fullmatch(args.id):
        sys.stderr.write("lesson-receipts: --id must look like P-YYYYMMDD-xxxx\n")
        raise SystemExit(2)
    rows = outcome_rows(args.repo, args.id)
    if args.json:
        sys.stdout.write(json.dumps(rows, ensure_ascii=False) + "\n")
        return
    if not rows:
        print("No recorded lesson exposures.")
        return
    by_lesson = {}
    for row in rows:
        by_lesson.setdefault(row["lesson_id"], []).append(row)
    for lesson, group in by_lesson.items():
        applied = sum(r["application"] == "applied" for r in group)
        counts = {v: sum(r["verdict"] == v for r in group) for v in ("PASS", "FAIL")}
        unknown = sum(r["verdict"] is None for r in group)
        runs = len({r["run_id"] for r in group})
        print(f"{lesson}: {len(group)} exposures across {runs} runs; applied {applied}, unreported {len(group) - applied}; "
              f"PASS {counts['PASS']}, FAIL {counts['FAIL']}, no verdict yet {unknown}")
        for r in group:
            print(f"  {r['run_id']} {r['stage_id']} attempt {r['attempt']} {r['role']} {r['dispatch_id']}: "
                  f"{r['application']}, {r['verdict'] or 'no verdict'}")
    print("Reference: state/lesson-receipts/events.jsonl, state/verifiers/<stage>.json")
    print("A PASS after an applied lesson is an observation, not evidence that the lesson caused it.")


parser = argparse.ArgumentParser(prog="lesson-receipts.sh", allow_abbrev=False)
sub = parser.add_subparsers(dest="verb", required=True)
p = sub.add_parser("outcomes")
p.add_argument("repo", type=Path)
p.add_argument("--id")
p.add_argument("--json", action="store_true")
p = sub.add_parser("dispatch")
p.add_argument("repo", type=Path)
p.add_argument("stage")
p.add_argument("role", choices=("worker", "verifier"))
p.add_argument("--pid")
p.add_argument("--member", type=int)
p = sub.add_parser("handover")
p.add_argument("repo", type=Path)
p.add_argument("stage")
p.add_argument("role", choices=("worker", "verifier"))
p = sub.add_parser("launched")
p.add_argument("launch")
p.add_argument("pid")
p = sub.add_parser("bind-worker")
p.add_argument("repo", type=Path)
p.add_argument("stage")
p.add_argument("pid")
p = sub.add_parser("reconcile")
p.add_argument("repo", type=Path)
for name in ("worker-applied", "consume"):
    p = sub.add_parser(name)
    p.add_argument("repo", type=Path)
    p.add_argument("stage")
    p.add_argument("file")
args = parser.parse_args(sys.argv[1:])
if args.verb in ("handover", "launched"):
    try:
        if args.verb == "handover":
            if args.repo.is_dir():
                args.repo = args.repo.resolve()
                verb_handover(args)
        else:
            verb_launched(args)
    except (OSError, ValueError):
        pass
else:
    if not args.repo.is_dir():
        sys.stderr.write("lesson-receipts: REPO must be a directory\n")
        raise SystemExit(2)
    args.repo = args.repo.resolve()
    {"outcomes": verb_outcomes, "dispatch": verb_dispatch, "worker-applied": verb_worker_applied,
     "consume": verb_consume, "bind-worker": verb_bind_worker,
     "reconcile": lambda a: reconcile(a.repo)}[args.verb](args)
PY

# Receipt recording must preserve the provider's arguments, stdin and exit
# status, even when Python or any receipt file is unavailable.
if [[ "${1:-}" == "handover" ]]; then
  h_args=("$1" "${2:-}" "${3:-}" "${4:-}")
  shift 4 2>/dev/null || exit 2
  [[ "${1:-}" == "--" ]] && shift
  [[ $# -gt 0 ]] || exit 2
  python3 -I -c "$program" "${h_args[@]}" >/dev/null 2>&1 || true
  unset AUTOMETTA_RECEIPT_LAUNCH_DIR
  exec "$@"
fi

if [[ "${1:-}" == "launched" ]]; then
  python3 -I -c "$program" "$@" >/dev/null 2>&1 || true
  exit 0
fi

if ! command -v python3 >/dev/null 2>&1; then
  printf 'lesson-receipts: python3 not found on PATH\n' >&2
  exit 2
fi
exec python3 -I -c "$program" "$@"
