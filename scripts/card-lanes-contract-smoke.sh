#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/313-card-lanes.md
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

tmp="$(cd "$tmp" && pwd -P)"
mkdir "$tmp/home" "$tmp/controller"
env -i PATH="$PATH" HOME="$tmp/home" TMPDIR="$tmp" AUTOMETTA_HOME="$tmp/controller" \
  PHAT_CONTROLLER_HOME="$tmp/controller" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
  python3 -B - "$root/scripts/card-lanes.sh" "${1:-plan}" <<'PY'
import hashlib, json, os, subprocess as sp, sys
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
            (repo/"card").read_text(), (repo/"loose").read_text(), git("--no-optional-locks", "status", "--porcelain"))
before = snapshot()
def inventory():
    entries = {}
    for path in tmp.rglob("*"):
        info = path.lstat()
        value = None
        if path.is_symlink():
            value = os.readlink(path)
        elif path.is_file():
            value = hashlib.sha256(path.read_bytes()).digest()
        entries[str(path.relative_to(tmp))] = (info.st_mode, info.st_mtime_ns, value)
    return entries

def invoke(names, apply=False, reason=None, parent=dest, source=repo, batch="fixture313"):
    old = inventory()
    result = sp.run(["bash", helper, *(["--create"] if apply else []), str(source),
                     str(parent), batch, *names], cwd=tmp, capture_output=True, text=True, timeout=20)
    if reason or not apply:
        current = inventory()
        changed = [p for p in old.keys() | current.keys() if old.get(p) != current.get(p)]
        check(not changed, f"unexpected writes for {reason or 'plan'}: {changed[:4]}")
    check(snapshot() == before, "source changed")
    if reason:
        check(result.returncode > 0 and reason in result.stderr.split() and not result.stdout.strip(),
              f"expected {reason} in {'create' if apply else 'plan'} for {names}: {result.stderr[:160]}")
        return
    check(result.returncode == 0, result.stderr[:200] or "unexpected failure")
    receipt = json.loads(result.stdout)
    check(receipt["base"] == base and receipt["mode"] == ("created" if apply else "plan"), "receipt header")
    check(receipt["lanes"] == [dict(name=n, branch="cards/fixture313-"+n, path=str(parent/("fixture313-"+n)))
                               for n in names], "lane mapping")

names = ["one", "two"]
def reject(reason, lanes=names, **kwargs):
    for apply in (False, True):
        invoke(lanes, apply, reason, **kwargs)

def collisions():
    git("branch", "cards/fixture313-three")
    check(not any(dest.iterdir()) and git("rev-parse", "refs/heads/cards/fixture313-three") == base,
          "branch fixture must have empty parent")
    if case != "control":
        reject("existing-branch", ["one", "three"])
    occupied = dest/"fixture313-two"
    occupied.mkdir()
    (occupied/"keep").write_text("dirty")
    if case != "control":
        reject("occupied-path")
    link = dest/"fixture313-link"
    link.symlink_to(tmp/"absent")
    check(link.is_symlink() and not link.exists(), "dangling link fixture")
    if case != "control":
        reject("occupied-path", ["one", "link"])
    missing = dest/"fixture313-missing"
    git("worktree", "add", "-q", "--detach", str(missing), base)
    missing.rename(tmp/"moved")
    check(not missing.exists() and "worktree "+str(missing)+"\n" in git("worktree", "list", "--porcelain"),
          "missing registration fixture")
    if case != "control":
        reject("registered-path", ["one", "missing"])

if case == "control":
    collisions()
    git("worktree", "add", "-qb", "cards/fixture313-one", str(dest/"fixture313-one"), base)
    check(snapshot() == before and (dest/"fixture313-one/card").read_text() == "base", "Git fixture")
    old = inventory()
    check(inventory() == old, "unstable inventory")
    for path in [repo/".git/config", repo/".git/index", tmp/"scratch", dest/"fixture313-two/keep"]:
        previous = inventory()
        path.write_text("mutation")
        check(previous != inventory(), "missed write to "+str(path))
else:
    check(Path(helper).is_file(), "missing scripts/card-lanes.sh")
    check(os.access(helper, os.X_OK), "helper must be executable")
    if case in ("plan", "create"):
        invoke(names)
        sentinel = dest/"unrelated"
        sentinel.write_text("keep")
        invoke(names, case == "create")
        check(sentinel.read_text() == "keep", "unrelated file changed")
        if case == "create":
            for n in names:
                lane = dest/("fixture313-"+n)
                check(git("branch", "--show-current", cwd=lane) == "cards/fixture313-"+n
                      and git("rev-parse", "HEAD", cwd=lane) == base and not git("status", "--porcelain", cwd=lane)
                      and (lane/"card").read_text() == "base"
                      and "worktree "+str(lane)+"\n" in git("worktree", "list", "--porcelain"), "wrong worktree")
            (dest/"fixture313-one/card").write_text("draft")
            reject("existing-branch")
            check((dest/"fixture313-one/card").read_text() == "draft", "repeat destroyed draft")
    elif case == "refuse":
        collisions()
    elif case == "safety":
        reject("invalid-lane", [])
        reject("duplicate-lane", ["one", "one"])
        for bad in ["../escape", "-x", "Two"]:
            reject("invalid-lane", ["one", bad])
        reject("invalid-batch", batch="../bad")
        reject("invalid-parent", parent=tmp/"absent")
        (tmp/"file").touch()
        reject("invalid-parent", parent=tmp/"file")
        unborn = tmp/"unborn"
        git("init", "-q", str(unborn))
        reject("invalid-source", source=unborn)
        (repo/"sub").mkdir()
        reject("invalid-source", source=repo/"sub")
        (tmp/"alias").symlink_to(repo)
        reject("unsafe-parent", parent=tmp/"alias")
        linked = tmp/"linked"
        git("worktree", "add", "-q", "--detach", str(linked), base)
        (linked/"sub").mkdir()
        reject("unsafe-parent", parent=linked/"sub")
        reject("unsafe-parent", source=linked, parent=repo/".git")
    else:
        sys.exit("unknown case")
check(not any((tmp/"controller").iterdir()), "controller write")
print("PASS: 313-card-lanes", case)
PY
# AUTOMETTA-CONTRACT-END
