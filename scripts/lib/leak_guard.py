"""Offer added lines to the subscriber hook. Redirect both streams to its private log."""

import argparse
from collections import Counter
from contextlib import contextmanager
import os
from pathlib import Path
import subprocess
import sys
import tempfile


SCANNER = "scripts/publish-guard-strict-scan.sh"
PATTERNS = (".publish-guard.local", ".publish-guard-strict.local")


def git(repo, *args, data=None, env=None, log=None):
    return subprocess.run(["git", *args], cwd=repo, input=data, env=env,
                          stdout=subprocess.PIPE, stderr=log, check=True).stdout


def patterns(repo):
    result = {}
    for name in PATTERNS:
        path = repo / name
        if not path.exists() and not path.is_symlink():
            continue
        result[name] = path.read_bytes()
        for line in result[name].split(b"\n"):
            if line.strip() and not line.lstrip().startswith(b"#"):
                if subprocess.run(["grep", "-E", "--", line], input=b"").returncode not in (0, 1):
                    raise ValueError("invalid guard pattern")
    return result


def partition(old, new):
    # Count occurrences independently of order and of a final newline.
    counts = Counter(old.split(b"\n"))
    if old.endswith(b"\n") or not old:
        counts[b""] -= 1
    added, kept = [], []
    lines = new.split(b"\n")
    for i, line in enumerate(lines):
        last = i == len(lines) - 1
        if last and not line:
            break
        target = added
        if counts[line]:
            counts[line] -= 1
            target = kept
        target.append(line if last else line + b"\n")
    return b"".join(added), b"".join(kept)


def changes(repo, base, tree, configs, judge):
    strict = PATTERNS[1]
    probe = b"scan.txt"

    def blob(data):
        return git(repo, "hash-object", "-w", "--stdin", data=data).strip()

    def binary(data, oid):
        # Use a neutral name so a path refusal or exemption cannot decide this.
        return (strict in configs and b"\0" in data and
                judge([(b"100644", oid, probe)], {strict: b"^\n"}) == 0)

    def strict_content(path, data, whole, skipped):
        # Selecting lines can move a late NUL into grep's binary sample.
        # Change only the strict scanner's copy. The index stays byte-exact.
        if strict not in configs or not data:
            return {}
        if skipped:
            return {path: b"\0\n" + data}
        if b"\0" in data and data != whole:
            size = whole.index(b"\0")
            for line in (b"\n", b"x\n", b"0\n"):
                if not judge([(b"100644", blob(line), probe)], {strict: configs[strict]}):
                    return {path: line * (size // len(line) + 1) + data}
            raise ValueError("cannot pad text without a strict finding")
        return {}

    entries, copies = [], {}
    diff = git(repo, "diff", "--raw", "--no-abbrev", "-z", "-M", "--diff-filter=d",
               base, tree, "--", ".", ":(exclude)state")
    fields = iter(diff.split(b"\0"))
    for header in fields:
        if not header:
            break
        old_mode, mode, before, after, status = header[1:].split()
        source = next(fields)
        renamed = status.startswith(b"R")
        path = next(fields) if renamed else source
        if mode.startswith(b"100") and old_mode.startswith(b"100"):
            old = git(repo, "cat-file", "blob", before)
            new = git(repo, "cat-file", "blob", after)
            skipped = binary(new, after)
            if skipped or not binary(old, before):
                delta, kept = partition(old, new)
                if renamed and kept:
                    retained = blob(kept)
                    previous = [(old_mode, retained, source)]
                    current = [(mode, retained, path)]
                    name_refused = judge(previous, {})
                    for name, patterns_for_scan in configs.items():
                        scan = {name: patterns_for_scan}
                        content = strict_content(source, kept, new, skipped) if name == strict else {}
                        if not name_refused and judge(previous, scan, content):
                            continue
                        if judge(current, scan, {path: content[source]} if content else {}):
                            return 1
                copies.update(strict_content(path, delta, new, skipped))
                after = blob(delta)
        entries.append((mode, after, path))
    return judge(entries, configs, copies)


def added_lines(repo, base, tree, hook, scratch):
    configs = patterns(repo)
    objects = git(repo, "rev-parse", "--path-format=absolute", "--git-path", "objects").rstrip(b"\n")
    alternates = [os.fsdecode(objects)]
    if os.environ.get("GIT_ALTERNATE_OBJECT_DIRECTORIES"):
        alternates.append(os.environ["GIT_ALTERNATE_OBJECT_DIRECTORIES"])
    (scratch / "objects").mkdir()
    os.environ.update(GIT_OBJECT_DIRECTORY=str(scratch / "objects"),
                      GIT_ALTERNATE_OBJECT_DIRECTORIES=os.pathsep.join(alternates))
    fmt = git(repo, "rev-parse", "--show-object-format").decode().strip()
    exempt = subprocess.run(["git", "config", "--null", "--get-all", "publishguard.exemptpath"],
                            cwd=repo, stdout=subprocess.PIPE)
    if exempt.returncode not in (0, 1):
        raise ValueError("cannot read guard exemptions")
    scanner = git(repo, "ls-tree", base, "--", SCANNER)
    if scanner.startswith(b"120000"):
        raise ValueError("unsafe scanner")
    if scanner.startswith(b"100755"):
        script = scratch / "scanner"
        script.write_bytes(git(repo, "cat-file", "blob", f"{base}:{SCANNER}"))
        script.chmod(0o700)

    def judge(entries, active, copies=None):
        # An unborn HEAD makes every entry newly staged. Keep executables
        # separate from content so only the base scanner can run, and the
        # strict scan sees precisely the same paths as the staged scan.
        with tempfile.TemporaryDirectory(dir=scratch) as directory:
            root = Path(directory)
            content = root / "content"
            content.mkdir()
            git(root, "init", "-q", "--template=", "-b", "guard", f"--object-format={fmt}")
            for glob in exempt.stdout.split(b"\0"):
                if glob:
                    git(root, "config", "--add", "publishguard.exemptpath", glob)
            index = b"".join(mode + b" " + oid + b"\t" + name + b"\0"
                             for mode, oid, name in entries)
            git(root, "update-index", "-z", "--index-info", data=index)
            git(root, "checkout-index", "--all", "--prefix=content/")
            for name, data in (copies or {}).items():
                (content / os.fsdecode(name)).write_bytes(data)
            for name, data in active.items():
                (root / name).write_bytes(data)
                path = content / name
                path.unlink(missing_ok=True)
                path.write_bytes(data)
            if scanner.startswith(b"100755"):
                launcher = root / SCANNER
                launcher.parent.mkdir()
                launcher.write_text('#!/bin/sh\nexport GIT_DIR="$PWD/.git" GIT_WORK_TREE="$PWD/content"\n'
                                    'cd "$GIT_WORK_TREE" || exit 2\nexec ../../scanner\n')
                launcher.chmod(0o700)
            rc = subprocess.run([hook], cwd=root).returncode
            if rc not in (0, 1):
                raise ValueError("unexpected hook status")
            return rc

    return changes(repo, base, tree, configs, judge)


class CardRefusal(ValueError):
    """A fixed description safe to report outside the hook log."""


@contextmanager
def commit_log(repo, stage):
    name = Path("state/logs") / f"{stage}-leak-guard.log"
    try:
        (repo / name).parent.mkdir(parents=True, exist_ok=True)
        with (repo / name).open("ab") as log:
            yield log
    except CardRefusal as error:
        raise ValueError(f"{error}. See {name}") from error
    except (OSError, subprocess.CalledProcessError) as error:
        raise ValueError(f"Git or an operator hook refused the commit. See {name}") from error


@contextmanager
def card_checkout(repo, scratch, base, branch, tree, hook, log):
    if not (os.access(hook, os.X_OK) and any(os.path.lexists(repo / p) for p in PATTERNS)):
        yield repo
        return

    # Run separately so the comparison's scratch object store cannot affect the commit.
    result = subprocess.run([sys.executable, "-B", __file__, "added-lines", repo, base, tree, hook],
                            stdout=log, stderr=log)
    if result.returncode:
        cause = "refused the added lines" if result.returncode == 1 else "could not judge the added lines"
        raise CardRefusal(f"The publish guard {cause}")

    work = scratch / "checkout"
    git(repo, "worktree", "add", "--quiet", "--detach", "--no-checkout", work, base, log=log)
    try:
        git(work, "read-tree", "--reset", "-u", tree, log=log)
        # Branch protection and Git's expected-old check must cover the commit itself.
        git(work, "symbolic-ref", "HEAD", branch, log=log)
        yield work
    finally:
        git(repo, "worktree", "remove", "--force", work, log=log)


def commit_card(repo, card, head, author, message, trailers):
    repo = repo.resolve()
    rel = card.resolve().relative_to(repo)
    base, branch = head.splitlines()
    with commit_log(repo, card.stem) as log, tempfile.TemporaryDirectory() as directory:
        scratch = Path(directory).resolve()
        path = git(repo, "rev-parse", "--path-format=absolute", "--git-path", "hooks", log=log)
        hooks = Path(os.fsdecode(path.rstrip(b"\n")))
        # A private index includes earlier edits to the card, never other staged work.
        index = dict(os.environ, GIT_INDEX_FILE=str(scratch / "index"))
        git(repo, "read-tree", base, env=index, log=log)
        git(repo, "--literal-pathspecs", "add", "--", rel, env=index, log=log)
        tree = git(repo, "write-tree", env=index, log=log).decode().strip()
        after = None
        try:
            with card_checkout(repo, scratch, base, branch, tree, hooks / "pre-commit", log) as work:
                current = git(repo, "rev-parse", "HEAD", "--symbolic-full-name", "HEAD", log=log)
                if current.decode().strip() != head:
                    raise CardRefusal("The branch moved before the commit")
                subprocess.run(["git", "-c", f"core.hooksPath={hooks}", "commit", "--author=" + author,
                                "-m", message, "-m", trailers], cwd=work, check=True,
                               env=index if work == repo else None, stdout=log, stderr=log)
                commit, parent, committed = git(work, "rev-parse", "HEAD", "HEAD^", "HEAD^{tree}",
                                                 log=log).decode().splitlines()
                if parent != base:
                    if committed == tree:
                        git(repo, "update-ref", branch, parent, commit, log=log)
                    raise CardRefusal("The branch moved during the commit")
                after = commit
                if committed != tree:
                    raise CardRefusal("An operator hook changed the staged card commit")
            git(repo, "--literal-pathspecs", "restore", "--staged", "--source=" + after, "--", rel, log=log)
        except Exception:
            if after:
                git(repo, "update-ref", branch, base, after, log=log)
            raise
        return after


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    added = commands.add_parser("added-lines")
    added.add_argument("repo", type=Path)
    added.add_argument("base")
    added.add_argument("tree")
    added.add_argument("hook", type=Path)
    commit = commands.add_parser("commit-card")
    commit.add_argument("repo", type=Path)
    commit.add_argument("card", type=Path)
    commit.add_argument("head")
    commit.add_argument("author")
    commit.add_argument("message")
    commit.add_argument("trailers")
    args = parser.parse_args()
    try:
        if args.command == "commit-card":
            commit_card(args.repo, args.card, args.head, args.author, args.message, args.trailers)
            return 0
        with tempfile.TemporaryDirectory() as directory:
            return added_lines(args.repo.resolve(), args.base, args.tree, args.hook.absolute(),
                               Path(directory).resolve())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(error)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
