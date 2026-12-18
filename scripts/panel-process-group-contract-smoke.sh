#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/316-panel-process-group.md
cd "$(dirname "$0")"
python3 -IB - "${1:-all}" <<'PY'
import os
from pathlib import Path
import subprocess
import sys
import tempfile

def require(ok, why):
    if not ok:
        sys.exit("FAIL: 316-panel-process-group: " + why)

source = Path("panel-run-tree-smoke.sh").read_text()
prefix, marker, block = source.partition("# AUTOMETTA-CONTRACT-" + "BEGIN")
start = prefix.find("panel_process_group()")
require(marker and start >= 0, "owner helper missing before freeze")
helper = prefix[start:]
line = '[[ "$(panel_process_group "$vpid")" == "$vpid" ]]'
require(block.count(line) == 1, "owner equality missing")

with tempfile.TemporaryDirectory() as tools:
    Path(tools, "tr").symlink_to("/usr/bin/tr")

    def probe(pid, group):
        result = subprocess.run(["/bin/bash", "-euo", "pipefail", "-c",
                                 helper + '\npanel_process_group "$1"', "probe", str(pid)],
                                env=dict(os.environ, PATH=tools), capture_output=True,
                                text=True, timeout=5)
        if group is None:
            require(result.returncode != 0 and not result.stdout.strip(),
                    f"failed lookup for {pid} returned success or a group")
        else:
            require(result.returncode == 0 and result.stdout.strip() == str(group),
                    f"PID {pid} wanted group {group} without ps, exit {result.returncode}, stdout {result.stdout!r}")
        verdict = subprocess.run(["/bin/bash", "-euo", "pipefail", "-c",
                                  helper + '\nvpid=$1\n' + line, "probe", str(pid)],
                                 env=dict(os.environ, PATH=tools), capture_output=True, timeout=5)
        require(verdict.returncode == (0 if group == pid else 1),
                f"wrong owner verdict for {pid}")

    probe(os.getpid(), None)  # No interpreter on PATH.
    Path(tools, "python3").symlink_to(sys.executable)
    probe("invalid", None)
    if sys.argv[1] == "errors":
        sys.exit(0)
    require(sys.argv[1] == "all", "unknown case")
    for leader in (True, False):
        with subprocess.Popen([sys.executable, "-I", "-c", "import sys; sys.stdin.read()"],
                              stdin=subprocess.PIPE, start_new_session=leader) as child:
            try:
                expected = child.pid if leader else os.getpgrp()
                require(child.poll() is None and (expected == child.pid) == leader, "child setup")
                probe(child.pid, expected)
                require(child.poll() is None, "child exited during probe")
            finally:
                child.stdin.close()
                child.wait(timeout=5)
    try:
        os.getpgid(child.pid)
    except ProcessLookupError:
        probe(child.pid, None)
    else:
        sys.exit("FAIL: 316-panel-process-group: PID reused, repeat fixture")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 316-panel-process-group"
