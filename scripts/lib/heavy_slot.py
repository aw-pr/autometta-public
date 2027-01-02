"""Host-wide slots for heavy test runs: one queue for every chat on the machine."""

import argparse
from datetime import datetime, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time

from lifecycle_events import home

HELD = "AUTOMETTA_HEAVY_SLOT_HELD"
DEFAULTS = {
    "heavy_slots_sweep": 1,
    "heavy_slots_single": 1,
    "heavy_slot_wait_seconds": 3600,
    "heavy_slot_verifier_wait_seconds": 900,
    "heavy_slot_busy_load": os.cpu_count() or 8,
}


def setting(name):
    text = os.environ.get("AUTOMETTA_" + name.upper())
    if text is None:
        try:
            config = (home() / "config.yaml").read_text()
        except OSError:
            config = ""
        found = re.search(rf"^{name}:[ \t]*([0-9]+)[ \t]*(?:#.*)?$", config, flags=re.M)
        text = found.group(1) if found else ""
    return int(text) if re.fullmatch(r"[0-9]+", text) else DEFAULTS[name]


def poll_seconds():
    try:
        return max(0.05, float(os.environ.get("AUTOMETTA_HEAVY_SLOT_POLL_SECONDS", "5")))
    except ValueError:
        return 5.0


def alive(pid):
    try:
        os.kill(int(pid), 0)
    except ProcessLookupError:
        return False
    except (PermissionError, OverflowError):
        return True
    except (TypeError, ValueError):
        return False
    return True


def live_agents():
    """Roles and process ids of agents that subscribed repos have running."""
    found = []
    for manifest in sorted((home() / "subscribers").glob("*.yaml")):
        try:
            text = manifest.read_text()
        except OSError:
            continue
        repo = re.search(r'^repo_path:[ \t]*"?([^"\n]+?)"?[ \t]*$', text, flags=re.M)
        if not repo or re.search(r"^enabled:[ \t]*false", text, flags=re.M):
            continue
        for record in Path(repo.group(1)).glob("state/active-agents/*.json"):
            try:
                agent = json.loads(record.read_text())
            except (OSError, ValueError):
                continue
            if isinstance(agent, dict) and str(agent.get("pid", "")).isdigit() and alive(agent["pid"]):
                found.append((str(agent.get("role")), int(agent["pid"]), Path(repo.group(1)).name))
    return found


def live_judge():
    """Name a running verifier or referee, but only while the host is busy."""
    try:
        if os.getloadavg()[0] <= setting("heavy_slot_busy_load"):
            return None
    except OSError:
        return None
    for role, _, repo in live_agents():
        if role in ("verifier", "referee"):
            return f"{role} in {repo}"
    return None


def ancestors():
    seen, pid = set(), os.getppid()
    while pid > 1 and pid not in seen and len(seen) < 40:
        seen.add(pid)
        try:
            parent = subprocess.run(["ps", "-o", "ppid=", "-p", str(pid)], capture_output=True, text=True,
                                    stdin=subprocess.DEVNULL, timeout=2).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            break
        if not parent.isdigit():
            break
        pid = int(parent)
    return seen


def holders(slots):
    found = []
    for path in sorted(slots.glob("*-[0-9]*")):
        try:
            holder = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if isinstance(holder, dict) and alive(holder.get("pid")):
            found.append((path.name, holder))
    return found


def take(slots, kind, count, label):
    for number in range(1, count + 1):
        try:
            handle = open(slots / f"{kind}-{number}", "a+")
        except OSError:
            return None
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            handle.close()
            continue
        handle.seek(0)
        handle.truncate()
        json.dump(dict(pid=os.getpid(), label=label, since=time.time()), handle)
        handle.flush()
        return handle
    return None


def waiting_note(slots, kind, ahead, judge, waited):
    held = [f"{name} by pid {holder.get('pid')} ({holder.get('label') or 'no label'}, "
            f"{int(time.time() - float(holder.get('since') or time.time())) // 60} min)"
            for name, holder in holders(slots) if name.startswith(kind + "-")]
    parts = [f"heavy-slot: waited {int(waited)} s for a {kind} slot"]
    if judge:
        parts.append(f"a {judge} is running on a busy host")
    if held:
        parts.append("held: " + "; ".join(held))
    if ahead:
        parts.append(f"{ahead} ahead in the queue")
    return ", ".join(parts)


def main():
    parser = argparse.ArgumentParser(
        prog="heavy-slot.sh", allow_abbrev=False,
        description="Run COMMAND while holding one of this machine's slots for heavy test runs.")
    parser.add_argument("--kind", choices=("sweep", "single"), default="single",
                        help="sweep: runs many tests at once. single: runs one test at a time (default)")
    parser.add_argument("--label", default="", help="shown to others who wait")
    parser.add_argument("command", nargs=argparse.REMAINDER, metavar="-- COMMAND ...")
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("a command is required after --")
    kind, label = args.kind, args.label or Path(command[0]).name

    def run_free(held="none"):
        # Always marked, or a runner that takes a slot itself would call back here for ever.
        os.environ.setdefault(HELD, held)
        os.execvp(command[0], command)

    count = setting(f"heavy_slots_{kind}")
    if os.environ.get(HELD) or os.environ.get("AUTOMETTA_HEAVY_SLOT", "on") == "off" or count == 0:
        run_free()
    # A home init-host has not set up is a fixture or a sandbox, not this
    # machine's shared queue, and gets no files written into it.
    if not (home() / "config.yaml").is_file():
        run_free()
    slots = home() / "heavy-slots"
    tickets = slots / "tickets"
    started = time.time()
    mine = tickets / f"{kind}-{time.time_ns():020d}-{os.getpid()}"
    try:
        tickets.mkdir(mode=0o700, parents=True, exist_ok=True)
        mine.write_text(label)
    except OSError:
        # A seat that cannot write the controller home cannot queue.
        run_free()
    above = ancestors()
    if above & {int(holder["pid"]) for _, holder in holders(slots) if str(holder.get("pid", "")).isdigit()}:
        mine.unlink(missing_ok=True)
        run_free(kind)
    # A dispatched worker, verifier, fixer or referee never queues behind preparation.
    if above & {pid for _, pid, _ in live_agents()}:
        mine.unlink(missing_ok=True)
        run_free("dispatch")

    child = None
    stopped = []

    def on_signal(number, _frame):
        stopped.append(number)
        if child is not None and child.poll() is None:
            child.send_signal(number)

    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, on_signal)

    poll = poll_seconds()
    ticket_life = max(30.0, poll * 6)
    limit = setting("heavy_slot_wait_seconds")
    judge_limit = setting("heavy_slot_verifier_wait_seconds")
    handle, note_at, gave_up = None, started + min(15, poll * 3), False
    try:
        while handle is None and not stopped:
            now = time.time()
            waited = now - started
            if waited >= limit:
                gave_up = True
                break
            os.utime(mine)
            queue = []
            for ticket in tickets.glob(kind + "-*"):
                try:
                    if now - ticket.stat().st_mtime <= ticket_life:
                        queue.append(ticket.name)
                    elif not alive(ticket.name.rsplit("-", 1)[-1]):
                        ticket.unlink(missing_ok=True)
                except OSError:
                    continue
            ahead = sorted(queue).index(mine.name) if mine.name in queue else 0
            judge = live_judge() if kind == "sweep" and waited < judge_limit else None
            if not ahead and not judge:
                handle = take(slots, kind, count, label)
            if handle is None:
                if now >= note_at:
                    print(waiting_note(slots, kind, ahead, judge, waited), file=sys.stderr, flush=True)
                    note_at = now + 60
                time.sleep(poll)
    finally:
        mine.unlink(missing_ok=True)
    if stopped and child is None:
        return 128 + stopped[0]
    waited = time.time() - started
    if gave_up:
        print(f"heavy-slot: no {kind} slot after {int(waited)} s; running without one", file=sys.stderr, flush=True)
    try:
        load = round(os.getloadavg()[0], 2)
    except OSError:
        load = None
    began = time.time()
    try:
        child = subprocess.Popen(command, env=dict(os.environ, **{HELD: kind}))
    except OSError as error:
        print(f"heavy-slot: cannot run {command[0]}: {error}", file=sys.stderr)
        return 127
    code = child.wait()
    ran = time.time() - began
    if handle is not None:
        handle.seek(0)
        handle.truncate()
        handle.close()
    if waited >= 5:
        print(f"heavy-slot: waited {int(waited)} s, ran {int(ran)} s ({label})", file=sys.stderr, flush=True)
    line = json.dumps(dict(
        at=datetime.fromtimestamp(began, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), kind=kind, label=label,
        waited_s=round(waited, 1), ran_s=round(ran, 1), exit=code if code >= 0 else 128 - code,
        load_1m_at_start=load, without_slot=gave_up)) + "\n"
    try:
        descriptor = os.open(slots / "history.jsonl", os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        try:
            os.write(descriptor, line.encode())
        finally:
            os.close(descriptor)
    except OSError:
        pass
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    sys.exit(main())
