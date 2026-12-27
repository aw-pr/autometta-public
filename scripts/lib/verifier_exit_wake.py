"""Wait for a recorded dispatch PID and publish a scan hint."""

from contextlib import closing
from datetime import datetime
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import time

USAGE_LIMIT_INSTANT_SECONDS = 60
NOTE_EXITSTATUS = 0x04000000  # Darwin sys/event.h; not exported by select.


def within_instant_window(row, exited_at):
    started_at = row.get("started_at")
    if not isinstance(started_at, str):
        return False
    try:
        started = datetime.fromisoformat(started_at.replace("Z", "+00:00"))
        return (started.tzinfo is not None
                and exited_at - started.timestamp() <= USAGE_LIMIT_INSTANT_SECONDS)
    except (ValueError, OverflowError, OSError):
        return False


def start_observer(repo, entry, registration, stage):
    subprocess.Popen(
        [sys.executable, __file__, repo, str(entry), registration["registration_id"],
         str(registration["pid"]), stage, str(registration["budget_seconds"]), registration["role"]],
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        close_fds=True, start_new_session=True,
    )


def registration_matches(registration, pid, stage, role):
    return (
        isinstance(registration, dict)
        and registration.get("role") == role
        and registration.get("pid") == pid
        and isinstance(registration.get("card_path"), str)
        and Path(registration["card_path"]).stem == stage
    )


def start_registered_repair(repo, pid, stage, role):
    if pid <= 0 or role not in ("fixer", "referee"):
        return
    entry = Path(repo) / "state" / "active-agents" / f"{pid}.json"
    registration = json.loads(entry.read_text(encoding="utf-8"))
    if registration_matches(registration, pid, stage, role) and registration.get("registration_id"):
        start_observer(repo, entry, registration, stage)


def record_verifier_exit(repo, stage, registration, entry, exit_status, signal):
    try:
        from attempt_ledger import append

        try:
            current = json.loads(Path(entry).read_text(encoding="utf-8"))
        except FileNotFoundError:
            # The tick may already have retired the registration.
            current = registration
        if current.get("registration_id") != registration["registration_id"]:
            return
        pid = registration["pid"]
        started_at = registration["started_at"]
        append(repo, stage, dict(
            event="verifier_exited", key=f"verifier_exited:{pid}:{started_at}",
            pid=pid, identity=registration["identity"], started_at=started_at,
            exit_status=exit_status, signal=signal,
        ))
    except Exception:
        # The attempt ledger is advisory; a failed append must not cost the wake.
        pass


def main(repo, entry, registration_id, pid, stage, budget, role="verifier"):
    if pid <= 0 or not registration_id or role not in ("worker", "verifier", "fixer", "referee"):
        return
    scripts = Path(__file__).resolve().parent.parent
    state_dir = Path(repo) / "state"
    budget = int(budget) or 600
    deadline = time.monotonic() + budget + budget // 2

    def run(argv, *, capture=False):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError
        return subprocess.run(argv, check=True, timeout=remaining, capture_output=capture)

    def subscriber(command):
        run(["bash", "-c", 'source "$1" && ' + command, "verifier-exit",
             str(scripts / "subscribers.sh"), repo])

    def current_registration():
        state = run(["yq", "-o=json", ".", str(state_dir / "state.yaml")], capture=True)
        recorded = next((
            row for row in json.loads(state.stdout).get("stages", [])
            if row.get("id") == stage and row.get(f"{role}_pid") == pid
            and (role != "verifier" or row.get("status") == "in_progress")
        ), None)
        if recorded is None:
            return None
        registration = json.loads(Path(entry).read_text(encoding="utf-8"))
        if (registration_matches(registration, pid, stage, role)
                and registration.get("registration_id") == registration_id):
            return recorded, registration
        return None

    subscriber('tick_request_dir_safe "$(tick_request_dir)" && enabled_subscriber_for_repo "$2"')
    initial = current_registration()
    if initial is None:
        return
    _, registration = initial

    exit_status = signal = None
    with closing(select.kqueue()) as queue:
        def watch_exit(fflags):
            watch = select.kevent(
                pid, filter=select.KQ_FILTER_PROC, flags=select.KQ_EV_ADD | select.KQ_EV_ONESHOT,
                fflags=fflags,
            )
            queue.control([watch], 0, 0)

        try:
            if role == "verifier":
                try:
                    watch_exit(select.KQ_NOTE_EXIT | NOTE_EXITSTATUS)
                except ProcessLookupError:
                    raise
                except OSError:
                    watch_exit(select.KQ_NOTE_EXIT)
            else:
                watch_exit(select.KQ_NOTE_EXIT)
        except ProcessLookupError:
            # The dispatch process may exit before its PID is published.
            pass
        else:
            events = queue.control(None, 1, max(0, deadline - time.monotonic()))
            if not events or not events[0].fflags & select.KQ_NOTE_EXIT:
                return
            if role == "verifier" and events[0].fflags & NOTE_EXITSTATUS:
                status = events[0].data
                if os.WIFEXITED(status):
                    exit_status = os.WEXITSTATUS(status)
                elif os.WIFSIGNALED(status):
                    signal = os.WTERMSIG(status)
    exited_at = time.time()
    worker_without_envelope = role == "worker" and not any(
        (state_dir / directory / f"{stage}.json").exists()
        for directory in ("envelopes", "handoffs")
    )

    verifier_without_report = role == "verifier" and not (
        state_dir / "verifiers" / f"{stage}.json"
    ).exists()
    try:
        current = current_registration()
    finally:
        if verifier_without_report:
            # The exit belongs to the dispatch we watched even if the timer
            # has since cleared its PID from stage state.
            record_verifier_exit(repo, stage, registration, entry, exit_status, signal)
    if current is None or (worker_without_envelope and within_instant_window(current[0], exited_at)):
        return
    subscriber('request_fleet_tick "$2"')


if __name__ == "__main__" and sys.platform == "darwin":
    try:
        if sys.argv[1] == "--registered-repair":
            repo, pid, stage, role = sys.argv[2:]
            start_registered_repair(repo, int(pid), stage, role)
        else:
            repo, entry, registration_id, pid, stage, budget, *role = sys.argv[1:]
            main(repo, entry, registration_id, int(pid), stage, budget, *role)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        # Registration, observation and delivery are advisory. The timer
        # will reconcile an exit even if any of them fail.
        pass
