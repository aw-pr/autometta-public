"""Wait for a recorded verifier PID and publish a best-effort scan hint."""

from contextlib import closing
import json
from pathlib import Path
import select
import subprocess
import sys
import time


def main(repo, entry, registration_id, pid, stage, budget):
    if pid <= 0:
        return
    scripts = Path(__file__).resolve().parent.parent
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
        state = run(["yq", "-o=json", ".", str(Path(repo) / "state" / "state.yaml")], capture=True)
        recorded = any(
            row.get("id") == stage and row.get("status") == "in_progress"
            and row.get("verifier_pid") == pid
            for row in json.loads(state.stdout).get("stages", [])
        )
        if not recorded:
            return False
        registration = json.loads(Path(entry).read_text(encoding="utf-8"))
        return isinstance(registration, dict) and registration.get("registration_id") == registration_id

    subscriber('tick_request_dir_safe "$(tick_request_dir)" && enabled_subscriber_for_repo "$2"')
    if not current_registration():
        return

    with closing(select.kqueue()) as queue:
        watch = select.kevent(
            pid, filter=select.KQ_FILTER_PROC, flags=select.KQ_EV_ADD | select.KQ_EV_ONESHOT,
            fflags=select.KQ_NOTE_EXIT,
        )
        try:
            queue.control([watch], 0, 0)
        except ProcessLookupError:
            # The spawn may already have reaped a fast verifier.
            pass
        else:
            events = queue.control(None, 1, max(0, deadline - time.monotonic()))
            if not events or not events[0].fflags & select.KQ_NOTE_EXIT:
                return

    if current_registration():
        subscriber('request_fleet_tick "$2"')


if __name__ == "__main__" and sys.platform == "darwin":
    repo, entry, registration_id, pid, stage, budget = sys.argv[1:]
    try:
        main(repo, entry, registration_id, int(pid), stage, budget)
    except (OSError, ValueError, subprocess.SubprocessError):
        # Registration, observation and delivery are advisory. The timer
        # will reconcile an exit even if any of them fail.
        pass
