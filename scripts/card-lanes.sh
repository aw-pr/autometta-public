#!/usr/bin/env bash

# Bash 3.2 can create a temporary file for a here-document.
exec python3 -I -S -B -c '
import json
import os
from pathlib import Path
import re
import subprocess
import sys


USAGE = ("Usage: bash scripts/card-lanes.sh [--create] REPO PARENT BATCH LANE...\n"
         "       bash scripts/card-lanes.sh --shared CARD OTHER...")
NAME = re.compile(r"[a-z][a-z0-9-]*")


def refuse(reason, detail):
    sys.exit(f"card-lanes: {reason} {detail}")


def physical_directory(value):
    if value:
        try:
            path = Path(value).resolve(strict=True)
            if path.is_dir():
                return path
        except (OSError, RuntimeError):
            pass
    return None


def identity(path):
    try:
        entry = path.stat()
    except (FileNotFoundError, NotADirectoryError):
        return None
    return entry.st_dev, entry.st_ino


def normalise_path(path):
    return path.removeprefix("./").rstrip("/")


def read_card(path):
    try:
        if not path.is_file():
            refuse("invalid-card", str(path))
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        refuse("unreadable-card", f"{path}: {error}")

    text = re.sub(r"<!--.*?(?:-->|\Z)", "", text, flags=re.S)
    claims = set()
    for value in re.findall(r"^[ \t]*-[ \t]+\*\*(?:Path claims|Scope):\*\*[ \t]*(.*)$", text, re.M):
        for item in value.split(","):
            item = item.strip().strip("`")
            if re.fullmatch(r"[a-zA-Z0-9._/-]+", item):
                claims.add(normalise_path(item))

    sections = {"Path claims": claims, "Inputs": set(), "Checks": set()}
    for match in re.finditer(r"^##[ \t]+(Inputs|Checks)\b[^\n]*\n(.*?)(?=^##[ \t]|\Z)", text, re.M | re.S):
        paths = re.findall(r"([a-zA-Z0-9._/-]+)(?::[0-9]+(?:-[0-9]+)?)?", match[2])
        sections[match[1]].update(normalise_path(path) for path in paths)
    for paths in sections.values():
        paths.discard("")
    return sections


def meeting_paths(changes, uses):
    for changed in changes:
        for used in uses:
            if changed == used or changed.startswith(used + "/"):
                yield changed
            elif used.startswith(changed + "/"):
                yield used


def card_files(directory):
    if not directory.is_dir():
        refuse("invalid-card-directory", str(directory))
    return sorted(path for path in directory.iterdir() if path.name.endswith(".md"))


def shared(args):
    if len(args) < 2:
        print(USAGE, file=sys.stderr)
        return 2

    card = Path(args[0])
    mine = read_card(card)
    local_names = {path.name for path in card_files(card.parent)}
    groups = {}

    def record(changes, uses, where, changed_by_card, other_id):
        for file in meeting_paths(changes, uses):
            groups.setdefault((file, where, changed_by_card), set()).add(other_id)

    for clone in args[1:]:
        for other in card_files(Path(clone) / "stage-cards"):
            if other.name in local_names:
                continue
            theirs = read_card(other)
            record(mine["Path claims"], theirs["Path claims"], "Path claims", True, other.stem)
            for where in ("Inputs", "Checks"):
                record(mine["Path claims"], theirs[where], where, True, other.stem)
                record(theirs["Path claims"], mine[where], where, False, other.stem)

    rows = []
    for (file, where, changed_by_card), other_ids in sorted(groups.items()):
        changed_by, used_by = [card.stem], sorted(other_ids)
        if not changed_by_card:
            changed_by, used_by = used_by, changed_by
        rows.append({"file": file, "where": where, "changed_by": changed_by, "used_by": used_by})
    print(json.dumps({"mode": "shared", "card": card.stem, "rows": rows}))
    return 0


def main(args):
    if not args or args in (["-h"], ["--help"]):
        print(USAGE, file=sys.stdout if args else sys.stderr)
        return 0 if args else 2

    if args[0] == "--shared":
        return shared(args[1:])

    create = args[0] == "--create"
    if create:
        args = args[1:]
    source, target, batch = (args + [""] * 3)[:3]
    names = args[3:]
    repo = physical_directory(source)
    if repo is None:
        refuse("invalid-source", repr(source))

    env = os.environ.copy()
    # The explicit source selects the repository, even when invoked by a Git hook.
    for key in ("GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE", "GIT_IMPLICIT_WORK_TREE",
                "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES"):
        env.pop(key, None)
    env["GIT_NO_LAZY_FETCH"] = "1"
    # Git trace destinations can be files, even for read-only commands.
    env.update({key: "0" for key in env if key.startswith("GIT_TRACE")})
    env.update(GIT_TRACE2="0", GIT_TRACE2_EVENT="0", GIT_TRACE2_PERF="0")

    def git(*arguments):
        return subprocess.run(
            ["git", "--no-optional-locks", "-C", str(repo), *arguments],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        )

    def read_git(*arguments):
        result = git(*arguments)
        if result.returncode:
            raise subprocess.CalledProcessError(result.returncode, result.args, stderr=result.stderr)
        return result.stdout

    def git_path(*arguments):
        return Path(os.fsdecode(read_git(*arguments).removesuffix(b"\n")))

    try:
        top = git_path("rev-parse", "--show-toplevel")
        if not repo.samefile(top):
            refuse("invalid-source", f"{repo} is not the worktree root")
        base = read_git("rev-parse", "--verify", "HEAD^{commit}").decode("ascii").strip()
    except (OSError, subprocess.CalledProcessError):
        refuse("invalid-source", f"{repo} must be a worktree root with committed HEAD")

    parent = physical_directory(target)
    if parent is None:
        refuse("invalid-parent", repr(target))

    common = git_path("rev-parse", "--path-format=absolute", "--git-common-dir").resolve()
    registered = [
        Path(os.fsdecode(field[len(b"worktree "):])).resolve()
        for field in read_git("worktree", "list", "--porcelain", "-z").split(b"\0")
        if field.startswith(b"worktree ")
    ]
    # Directory identities also recognise aliases on case-insensitive volumes.
    ancestry = {identity(path) for path in (parent, *parent.parents)} - {None}
    for root in (repo, common, *registered):
        if identity(root) in ancestry:
            refuse("unsafe-parent", f"{parent} is within {root}")

    if not NAME.fullmatch(batch):
        refuse("invalid-batch", repr(batch))
    if not names:
        refuse("invalid-lane", "at least one lane is required")

    lanes = []
    seen = set()
    for name in names:
        if not NAME.fullmatch(name):
            refuse("invalid-lane", repr(name))
        if name in seen:
            refuse("duplicate-lane", repr(name))
        seen.add(name)
        suffix = f"{batch}-{name}"
        lanes.append({"name": name, "branch": f"cards/{suffix}", "path": str(parent / suffix)})

    for lane in lanes:
        branch = lane["branch"]
        result = git("show-ref", "--exists", f"refs/heads/{branch}")
        if result.returncode == 0:
            refuse("existing-branch", branch)
        if result.returncode != 2:
            refuse("git-error", f"cannot check {branch}: {os.fsdecode(result.stderr).strip()}")

    parent_id = identity(parent)
    registered_names = {root.name for root in registered if identity(root.parent) == parent_id}
    for lane in lanes:
        path = Path(lane["path"])
        try:
            path.lstat()
        except FileNotFoundError:
            pass
        else:
            refuse("occupied-path", str(path))
        if path.name in registered_names:
            refuse("registered-path", str(path))

    if create:
        completed = []
        for lane in lanes:
            path = lane["path"]
            try:
                # Git also accepts an empty existing directory. Claim a new one first.
                os.mkdir(path)
                read_git("worktree", "add", "--quiet", "-b", lane["branch"], "--", path, base)
            except (OSError, subprocess.CalledProcessError) as error:
                detail = str(error)
                if isinstance(error, subprocess.CalledProcessError) and error.stderr:
                    detail = os.fsdecode(error.stderr).strip()
                successes = ", ".join(completed) or "none"
                refuse("create-failed", f"{path}; completed lanes: {successes}\n{detail}")
            completed.append(lane["name"])

    print(json.dumps({"mode": "created" if create else "plan", "base": base, "lanes": lanes}))
    return 0


try:
    sys.exit(main(sys.argv[1:]))
except subprocess.CalledProcessError as error:
    refuse("git-error", os.fsdecode(error.stderr).strip())
except (OSError, RuntimeError) as error:
    refuse("filesystem-error", str(error))
' "$@"
