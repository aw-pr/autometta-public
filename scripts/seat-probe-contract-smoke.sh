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
  contract)
    cd "$tmp"
    isolated python3 -I - "$root" <<'PYTHON'
import json
import os
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1])
fixture = Path.cwd()
trace = fixture / "trace"
seat = fixture / "codex-double"
seat.write_text("""#!/bin/bash
set -eu
printf '%s\\n' "$@" > "$TRACE"
[[ "$1 $2 $3 $4 $6" = 'sandbox -P :workspace -C --' && -d "$5" ]] || exit 64
cd "$5"
shift 6
case "$MODE" in
  refuse) exit 1 ;;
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
tool = root / "scripts/seat-probe.sh"
assert tool.is_file(), "missing offline seat probe"


def probe(mode):
    trace.unlink(missing_ok=True)
    binary = fixture / "missing" if mode == "missing" else seat
    env = dict(os.environ, TRACE=str(trace), DOUBLE=str(double), MODE=mode,
               AUTOMETTA_CODEX_BIN=str(binary))
    p = subprocess.run(["bash", tool], env=env, capture_output=True, text=True, timeout=30)
    assert p.returncode == 0, (mode, p)
    if mode != "missing":
        args = trace.read_text().splitlines()
        assert args[:4] == ["sandbox", "-P", ":workspace", "-C"] and args[5] == "--", args
        assert Path(args[4]).resolve().is_relative_to(fixture), args
        if mode == "limited":
            assert "denied" in args, args
    report = json.loads(p.stdout)
    good = dict(write="ok", git="ok")
    assert report["host"] == good, report
    expected = good if mode == "ok" else dict(write="ok", git="failed")
    if mode in ("missing", "refuse", "empty"):
        expected = dict(write="unavailable", git="unavailable")
    assert report["codex"] == expected, (mode, report)


for mode in ("ok", "limited", "missing", "refuse", "empty"):
    probe(mode)
PYTHON
    ;;
  *) exit 2 ;;
esac
# AUTOMETTA-CONTRACT-END
