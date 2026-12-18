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
  contract|controls)
    cd "$tmp"
    isolated python3 -I - "$root" "${1:-contract}" <<'PYTHON'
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
lane = repo.parent / "lane"
clone = repo.parent / "clone"
git("worktree", "add", "-q", "--detach", str(lane), base)
git("clone", "--no-local", "-q", str(repo), str(clone))
for directory in (repo, lane, clone):
    def read(*args):
        return git("-C", str(directory), *args)
    assert read("rev-parse", "HEAD") == base and not read("status", "--porcelain")
    common = (directory / read("rev-parse", "--git-common-dir")).resolve()
    assert (common == repo / ".git") == (directory != clone)
if sys.argv[2] == "controls":
    print("PASS: clean same-commit linked lane and separate clone")
    sys.exit(0)
assert tool.is_file(), "missing preparation evidence helper"


def call(action, data, expected=0, cwd=repo, directory=store):
    p = subprocess.run([sys.executable, "-I", tool, action, directory], cwd=cwd,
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
call("lookup", request, cwd=lane)
call("lookup", request, 1, cwd=clone)
for field, value in dict(kind="regression", command="bash  smoke.sh",
                         seat="codex", environment="d"*64, inputs="e"*64).items():
    call("lookup", {**request, field: value}, 1)
call("lookup", {**request, "inputs": ""}, 2)
for invalid in (dict(request, extra=True), dict(request, environment="g"*64),
                {k:v for k,v in request.items() if k != "seat"}):
    call("lookup", invalid, 2)
for invalid in (True, 256):
    call("record", dict(base=base, request=request, result=dict(result, exit=invalid)), 2)
for invalid in (repo, repo.parent / "absent"):
    call("record", dict(base=base, request=request, result=result), 2, directory=invalid)
assert not (repo.parent / "absent").exists()
other = dict(request, kind="regression")
result = dict(exit=1, output_sha256="f"*64)
entry = dict(base=base, request=other, result=result)
call("record", entry, cwd=lane)
call("record", entry)
call("record", dict(entry, result=dict(result, exit=0)), 2)
call("lookup", other)
source.write_text("exit 1\n")
call("lookup", other, 1)
call("record", entry, 2)
git("add", "smoke.sh")
call("lookup", other, 1)
call("record", entry, 2)
git("restore", "--staged", "--worktree", "smoke.sh")
draft = repo / "draft.md"
draft.touch()
call("lookup", other, 1)
call("record", entry, 2)
call("lookup", other, cwd=lane)
draft.unlink()
call("lookup", other)
git("commit", "--allow-empty", "-qm", "same tree")
call("record", dict(base=base, request=other, result=result), 2)
call("lookup", other, 1)
git("checkout", "-q", "--detach", base)
call("lookup", other)
records = [(f, json.loads(f.read_text())) for f in store.rglob("*.json")]
target, = [(f, obj) for f, obj in records if obj["request"] == other]
file, obj = target
assert obj["result"] == result
obj["result"]["exit"] = 0
file.write_text(json.dumps(obj))
call("lookup", other, 1)
file.write_text("{")
call("lookup", other, 1)
for directory in (repo, lane, clone):
    assert not git("-C", str(directory), "status", "--porcelain")
    assert not (directory / "state").exists()
PYTHON
    ;;
  *) exit 2 ;;
esac
# AUTOMETTA-CONTRACT-END
