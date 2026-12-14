#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/313-card-lanes.md
tmp="$(cd "$tmp" && pwd -P)"
mkdir "$tmp/home" "$tmp/controller"
env -i PATH="$PATH" HOME="$tmp/home" TMPDIR="$tmp" AUTOMETTA_HOME="$tmp/controller" \
  PHAT_CONTROLLER_HOME="$tmp/controller" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
  python3 -B - "$root/scripts/card-lanes.sh" "${1:-plan}" <<'PY'
import json, os, subprocess as sp, sys
from pathlib import Path

def check(ok, why):
    if not ok:
        sys.exit("FAIL: 313-card-lanes: " + why)

helper, case = sys.argv[1:]
tmp = Path(os.environ["TMPDIR"])
repo, dest = tmp/"source", tmp/"my lanes"
repo.mkdir()
dest.mkdir()
def git(*args, cwd=repo):
    return sp.check_output(["git", *args], cwd=cwd, text=True).strip()

git("init", "-q")
(repo/"card").write_text("base")
git("add", "card")
git("-c", "user.name=Fixture", "-c", "user.email=test@invalid", "commit", "-qm", "base")
base = git("rev-parse", "HEAD")
(repo/"card").write_text("staged")
git("add", "card")
(repo/"card").write_text("dirty")
(repo/"loose").write_text("keep")
def snapshot():
    return (git("rev-parse", "HEAD"), git("symbolic-ref", "HEAD"), git("show", ":card"),
            (repo/"card").read_text(), (repo/"loose").read_text(), git("status", "--porcelain"))
before = snapshot()
def inventory():
    return git("show-ref"), git("worktree", "list", "--porcelain"), sorted(dest.iterdir())

def invoke(names, apply=False, refuse=False, parent=dest):
    old = inventory()
    result = sp.run(["bash", helper, *(["--create"] if apply else []), str(repo),
                     str(parent), "dec14", *names], cwd=tmp, capture_output=True, text=True, timeout=20)
    check(snapshot() == before, "source changed")
    if refuse:
        check(result.returncode > 0 and result.stderr.strip() and inventory() == old, "unsafe refusal")
        return
    check(result.returncode == 0, result.stderr[:200] or "unexpected failure")
    receipt = json.loads(result.stdout)
    check(receipt["base"] == base and receipt["mode"] == ("created" if apply else "plan"), "receipt header")
    check(receipt["lanes"] == [dict(name=n, branch="cards/dec14-"+n, path=str(dest/("dec14-"+n)))
                               for n in names], "lane mapping")
    if not apply:
        check(inventory() == old, "plan mutated repository or destination")

names = ["one", "two"]
if case == "control":
    git("worktree", "add", "-qb", "cards/dec14-one", str(dest/"dec14-one"), base)
    check(snapshot() == before and (dest/"dec14-one/card").read_text() == "base", "Git fixture")
else:
    check(Path(helper).is_file(), "missing scripts/card-lanes.sh")
    if case == "plan":
        invoke(names)
    elif case == "create":
        invoke(names, True)
        for n in names:
            lane = dest/("dec14-"+n)
            check(git("branch", "--show-current", cwd=lane) == "cards/dec14-"+n
                  and git("rev-parse", "HEAD", cwd=lane) == base and not git("status", "--porcelain", cwd=lane)
                  and (lane/"card").read_text() == "base" and "worktree "+str(lane)+"\n" in inventory()[1], "wrong worktree")
        (dest/"dec14-one/card").write_text("draft")
        invoke(names, True, True)
        check((dest/"dec14-one/card").read_text() == "draft", "repeat destroyed draft")
    elif case == "refuse":
        for bad in ["one", "../escape", "-x", "Two"]:
            invoke(["one", bad], True, True)
        (tmp/"alias").symlink_to(repo)
        invoke(names, True, True, tmp/"alias")
        occupied = dest/"dec14-two"
        occupied.mkdir()
        (occupied/"keep").write_text("dirty")
        invoke(names, True, True)
        check((occupied/"keep").read_text() == "dirty", "occupied path overwritten")
        git("branch", "cards/dec14-three")
        invoke(["one", "three"], True, True)
    else:
        sys.exit("unknown case")
check(not any((tmp/"controller").iterdir()), "controller write")
print("PASS: 313-card-lanes", case)
PY
# AUTOMETTA-CONTRACT-END
