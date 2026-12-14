#!/usr/bin/env bash
# Usage: bash scripts/seat-probe.sh
# Compare the current shell's restrictions with the local Codex workspace sandbox.
# ok means witnessed success, failed means an operation returned an unsuccessful
# result, and unavailable means it could not run or did not report a result.
# The report is advisory. Complete reports exit zero, including negative results.
set -eu
exec python3 -I - "$@" <<'PY'
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

CAPABILITIES = ("write", "git", "ps", "getpgid")
STATUSES = ("ok", "failed", "unavailable")

PAYLOAD = r"""
import os
from pathlib import Path
import re
import subprocess
import sys
import time

marker, deadline = sys.argv[1], float(sys.argv[2])


def report(capability, status):
    print(marker, capability, status, flush=True)


def run(argv):
    # Leave time for the remaining operations and for reaping the session child.
    remaining = min(1.0, deadline - time.monotonic() - 0.5)
    if remaining <= 0:
        raise subprocess.TimeoutExpired(argv, 0)
    return subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, timeout=remaining)


def write_probe():
    path = Path("write-check")
    contents = b"seat probe\n"
    try:
        with path.open("xb") as handle:
            handle.write(contents)
        try:
            matches = path.read_bytes() == contents
        finally:
            path.unlink()
        return "ok" if matches else "failed"
    except OSError:
        return "failed"


def git_probe():
    # Workspace roots may protect .git even when scratch repositories are writable.
    repo = Path("scratch-repo")
    git = ["git", "-C", str(repo), "-c", "core.hooksPath=" + os.devnull]
    try:
        repo.mkdir()
        init = run([*git, "init", "--quiet", "--template="])
        if init.returncode or not (repo / ".git").is_dir():
            return "failed"
        verify = run([*git, "rev-parse", "--show-toplevel"])
        matches = verify.stdout.rstrip(b"\n") == os.fsencode(repo.resolve())
        return "ok" if verify.returncode == 0 and matches else "failed"
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return "unavailable"
    except OSError:
        return "failed"


def ps_probe(pid):
    try:
        result = run(["ps", "-o", "pgid=", "-p", str(pid)])
        pgid = result.stdout.strip()
        matches = re.fullmatch(rb"[0-9]+", pgid) and pgid.lstrip(b"0") == str(pid).encode()
        return "ok" if result.returncode == 0 and matches else "failed"
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return "unavailable"
    except OSError:
        return "failed"


def group_probes():
    try:
        # Popen establishes the session before returning. EOF ends this child
        # even if the payload is killed, and the child also caps its own wait.
        child = subprocess.Popen(
            [sys.executable, "-I", "-c", "import select; select.select([0], [], [], 2)"],
            start_new_session=True, stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
    except OSError:
        report("ps", "unavailable")
        report("getpgid", "unavailable")
        return

    try:
        if child.poll() is None:
            try:
                pgid = os.getpgid(child.pid)
                report("getpgid", "ok" if pgid == child.pid else "failed")
            except OSError:
                report("getpgid", "failed")
        else:
            report("getpgid", "unavailable")
        report("ps", ps_probe(child.pid) if child.poll() is None else "unavailable")
    finally:
        child.stdin.close()
        try:
            child.wait(timeout=0.2)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait(timeout=0.2)


report("write", write_probe())
report("git", git_probe())
group_probes()
"""


def read_evidence(output, marker, results):
    prefix = marker.encode() + b" "
    # An interrupted write without a terminating newline is not a record.
    seen = set()
    for line in output.split(b"\n")[:-1]:
        if line.startswith(prefix):
            key, status = line[len(prefix):].decode("ascii").split()
            if key not in results or status not in STATUSES or key in seen:
                raise ValueError("invalid operation completion record")
            results[key] = status
            seen.add(key)


def probe(root, name, launcher=None):
    results = dict.fromkeys(CAPABILITIES, "unavailable")
    directory = root / name
    home = directory / "home"
    cwd = directory / "work"
    scratch = directory / "tmp"
    try:
        (home / ".codex").mkdir(parents=True, mode=0o700)
        cwd.mkdir()
        scratch.mkdir()
    except OSError:
        return results

    env = {key: value for key, value in os.environ.items()
           if not key.startswith("GIT_")}
    env.update(HOME=str(home), CODEX_HOME=str(home / ".codex"),
               TMPDIR=str(scratch), PWD=str(cwd),
               XDG_CONFIG_HOME=str(home / ".config"), XDG_CACHE_HOME=str(home / ".cache"),
               XDG_DATA_HOME=str(home / ".local/share"), XDG_STATE_HOME=str(home / ".local/state"),
               GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_CEILING_DIRECTORIES=str(directory), GIT_TERMINAL_PROMPT="0")
    marker = os.urandom(16).hex()
    deadline = time.monotonic() + 4.75
    argv = [sys.executable, "-I", "-c", PAYLOAD, marker, str(deadline)]
    if launcher is not None:
        argv = [launcher, "sandbox", "-P", ":workspace", "-C", str(cwd), "--", *argv]
    try:
        proc = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return results

    try:
        output, _ = proc.communicate(timeout=max(0, deadline - time.monotonic()))
    except subprocess.TimeoutExpired as exc:
        output = exc.output or b""
    finally:
        try:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=0.25)
        finally:
            proc.stdout.close()
    read_evidence(output, marker, results)
    return results


def main():
    if sys.argv[1:] in (["-h"], ["--help"]):
        print("Usage: bash scripts/seat-probe.sh")
        print("Compare host and Codex workspace capabilities in disposable scratch.")
        print("ok: success, failed: unsuccessful operation, unavailable: no observation.")
        print("The report does not approve a seat or replace replay.")
        return 0
    if sys.argv[1:]:
        print("Usage: bash scripts/seat-probe.sh", file=sys.stderr)
        return 2

    launcher = os.environ.get("AUTOMETTA_CODEX_BIN", "codex")
    if os.sep in launcher:
        launcher = os.path.abspath(launcher)
    try:
        scratch = tempfile.TemporaryDirectory(prefix="seat-probe-", dir=os.environ.get("TMPDIR") or None)
    except OSError:
        report = {name: dict.fromkeys(CAPABILITIES, "unavailable") for name in ("host", "codex")}
    else:
        with scratch as path:
            root = Path(path).resolve()
            report = {"host": probe(root, "host"), "codex": probe(root, "codex", launcher)}
    print(json.dumps(report))
    return 0


def interrupted(signum, frame):
    raise KeyboardInterrupt


signal.signal(signal.SIGHUP, interrupted)
signal.signal(signal.SIGTERM, interrupted)
try:
    sys.exit(main())
except KeyboardInterrupt:
    sys.exit(1)
PY
