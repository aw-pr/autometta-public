#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/317-seat-probe.md
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
mkdir "$tmp/home" "$tmp/scratch" "$tmp/control"
isolated() {
  env -i PATH="$PATH" HOME="$tmp/home" TMPDIR="$tmp/scratch" \
    AUTOMETTA_HOME="$tmp/control" PHAT_CONTROLLER_HOME="$tmp/control" \
    AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1 \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "$@"
}
case "${1:-contract}" in
  regression) isolated bash "$root/scripts/card-test-unavailable-contract-smoke.sh" ;;
  contract|controls|observe)
    cd "$tmp"
    isolated python3 -I - "$root" "${1:-contract}" <<'PYTHON'
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

root = Path(sys.argv[1])
fixture = Path.cwd()
trace = fixture / "trace"
seat = fixture / "codex-double"
seat.write_text("""#!/bin/bash
set -eu
echo "launch-$MODE" >> "$EVENTS"
printf '%s\\n' "$@" >> "$TRACE"
[[ "$1 $2 $3 $4 $6" = 'sandbox -P :workspace -C --' && -d "$5" ]] || exit 64
cd "$5"
export SIDE=codex
shift 6
case "$MODE" in
  refuse) exit 1 ;;
  timeout) exec sleep 20 ;;
  empty) exit 0 ;;
  limited) export PATH="$DOUBLE:$PATH" ;;
esac
exec "$@"
""")
seat.chmod(0o700)
double = fixture / "bin"
double.mkdir()
git = double / "git"
git.write_text("#!/bin/sh\necho denied >> \"$TRACE\"\nexit 1\n")
git.chmod(0o700)
events = fixture / "events"
tools = fixture / "tools"
tools.mkdir()
ps = tools / "ps"
ps.write_text(r"""#!/bin/bash
set -eu
if [[ $# != 4 || $1 != -o || $2 != pgid= || $3 != -p || ! $4 =~ ^[1-9][0-9]*$ ]]; then
  echo invalid >> "$EVENTS"
  exit 64
fi
echo "$SIDE $4" >> "$EVENTS"
case "$SIDE:$MODE" in
  host:host-denied|codex:denied) exit 1 ;;
  codex:wrong) echo "$(( $4 + 1 ))" ;;
  *) printf '  %s\n' "$4" ;;
esac
""")
ps.chmod(0o700)
host_git = tools / "git"
host_git.write_text(r"""#!/bin/bash
if [[ "$SIDE:$MODE" = host:host-denied ]]; then
  echo host-git >> "$EVENTS"
  exit 1
fi
exec "$REAL_GIT" "$@"
""")
host_git.chmod(0o700)
for name in ("codex", "claude", "autometta", "op-fetch", "curl", "sudo", "pgrep"):
    guard = tools / name
    guard.write_text('#!/bin/sh\necho forbidden >> "$EVENTS"\nexit 64\n')
    guard.chmod(0o700)

tool = root / "scripts/seat-probe.sh"
action = sys.argv[2]
base = dict(os.environ, TRACE=str(trace), DOUBLE=str(double), EVENTS=str(events),
            SIDE="host", REAL_GIT=shutil.which("git"), PATH=f"{tools}:{os.environ['PATH']}")


def controls():
    with subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(10)"],
                          start_new_session=True) as child:
        try:
            for mode, rc, value in (("ok", 0, str(child.pid)), ("denied", 1, ""),
                                    ("wrong", 0, str(child.pid + 1))):
                p = subprocess.run(["ps", "-o", "pgid=", "-p", str(child.pid)],
                                   env=dict(base, SIDE="codex", MODE=mode),
                                   capture_output=True, text=True, timeout=2)
                assert (p.returncode, p.stdout.strip()) == (rc, value), p
                assert os.getpgid(child.pid) == child.pid
            assert events.read_text().splitlines() == [f"codex {child.pid}"] * 3
            denied = subprocess.run(["ps", "-o", "pgid=", "-p", str(child.pid)],
                                    env=dict(base, MODE="host-denied"), timeout=2)
            assert denied.returncode == 1 and os.getpgid(child.pid) == child.pid
        finally:
            child.terminate()
    denial = subprocess.run(["git", "--version"], env=dict(base, MODE="host-denied"))
    assert denial.returncode == 1 and events.read_text().endswith("host-git\n")
    print("PASS: ps success, denial and wrong group with independent getpgid")


def probe(mode):
    trace.unlink(missing_ok=True)
    events.write_text("")
    binary = fixture / "missing" if mode in ("missing", "observe") else seat
    env = dict(base, MODE=mode, AUTOMETTA_CODEX_BIN=str(binary))
    if mode == "observe":
        ps.unlink()
        ps.symlink_to("/bin/ps")
    before = set(fixture.iterdir())
    p = subprocess.run(["bash", tool], env=env, capture_output=True, text=True, timeout=15)
    assert p.returncode == 0, (mode, p)
    if binary == seat:
        args = trace.read_text().splitlines()
        assert args[:4] == ["sandbox", "-P", ":workspace", "-C"] and args[5] == "--", args
        assert Path(args[4]).resolve().is_relative_to(fixture / "scratch"), args
        if mode == "limited":
            assert "denied" in args, args
    report = json.loads(p.stdout)
    good = dict(write="ok", git="ok", ps="ok", getpgid="ok")
    expected = good.copy()
    if mode == "limited":
        expected["git"] = "failed"
    if mode in ("denied", "wrong"):
        expected["ps"] = "failed"
    unavailable = mode in ("missing", "refuse", "empty", "timeout", "observe")
    if unavailable:
        expected = dict.fromkeys(good, "unavailable")
    assert report["codex"] == expected, (mode, report)
    rows = events.read_text().splitlines()
    if mode == "observe":
        assert not rows
        assert set(report["host"]) == set(good)
        assert set(report["host"].values()) <= {"ok", "failed", "unavailable"}
        print("Host observation", report["host"])
    else:
        host = dict(good, ps="failed", git="failed") if mode == "host-denied" else good
        assert report["host"] == host, report
        labels = ["host"] + ([f"launch-{mode}"] if binary == seat else [])
        if mode == "host-denied":
            assert "host-git" in rows
            rows = [row for row in rows if row != "host-git"]
        if not unavailable:
            labels.append("codex")
        assert sorted(row.split()[0] for row in rows) == sorted(labels), rows
    for name in ("control", "home", "scratch"):
        assert not list((fixture / name).iterdir()), (mode, name)
    assert set(fixture.iterdir()) == before | ({trace} if binary == seat else set())


if action == "controls":
    controls()
else:
    assert tool.is_file(), "missing offline seat probe"
    if action == "observe":
        probe("observe")
    else:
        for mode in ("ok", "limited", "denied", "wrong", "host-denied", "missing", "refuse", "empty", "timeout"):
            probe(mode)
PYTHON
    ;;
  *) exit 2 ;;
esac
# AUTOMETTA-CONTRACT-END
