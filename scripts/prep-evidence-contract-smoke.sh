#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/314-prep-evidence.md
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
  regression) isolated bash "$root/scripts/preparation-receipt-contract-smoke.sh" ;;
  contract)
    cd "$tmp"
    isolated python3 -I - "$root" <<'PYTHON'
import json
import os
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1])
repo = Path.cwd() / "fixture"
repo.mkdir()
store = Path.cwd() / "shared"
store.mkdir()


def git(*args):
    return subprocess.check_output(["git", "-c", "user.name=Fixture", "-c",
        "user.email=fixture@local", *args], text=True, cwd=repo).strip()


git("init", "-q")
source = repo / "smoke.sh"
source.write_text("exit 0\n")
git("add", ".")
git("commit", "-qm", "base")
base = git("rev-parse", "HEAD")
request = dict(kind="baseline", command="bash smoke.sh", seat="host",
               environment="a"*64, inputs="b"*64)
result = dict(exit=0, output_sha256="c"*64)
tool = root / "scripts/prep-evidence.py"
assert tool.is_file(), "missing preparation evidence helper"


def call(action, data, expected=0):
    p = subprocess.run([sys.executable, "-I", tool, action, store], cwd=repo,
                       text=True, input=json.dumps(data), capture_output=True, timeout=10)
    assert p.returncode == expected, (action, data, p)
    if expected:
        assert not p.stdout.strip(), p
    elif action == "lookup":
        assert json.loads(p.stdout) == dict(base=base, request=data, result=result,
                                           advisory=True), p


call("lookup", request, 1)
call("record", dict(base=base, request=request, result=result))
call("lookup", request)
for field, value in dict(kind="regression", command="bash  smoke.sh",
                         seat="codex", environment="d"*64, inputs="e"*64).items():
    call("lookup", {**request, field: value}, 1)
call("lookup", {**request, "inputs": ""}, 2)
other = dict(request, kind="regression")
result = dict(exit=1, output_sha256="f"*64)
call("record", dict(base=base, request=other, result=result))
call("lookup", other)
source.write_text("exit 1\n")
call("lookup", other, 1)
git("restore", "smoke.sh")
call("lookup", other)
git("commit", "--allow-empty", "-qm", "same tree")
call("record", dict(base=base, request=other, result=result), 2)
call("lookup", other, 1)
git("checkout", "-q", "--detach", base)
call("lookup", other)
files = [f for f in store.rglob("*") if f.is_file()]
assert files
for file in files:
    file.write_text("{")
call("lookup", other, 1)
assert not git("status", "--porcelain") and not (repo / "state").exists()
PYTHON
    ;;
  *) exit 2 ;;
esac
# AUTOMETTA-CONTRACT-END
