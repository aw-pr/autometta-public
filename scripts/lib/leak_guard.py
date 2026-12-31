"""Offer added lines to the subscriber hook. Redirect both streams to its private log."""

import argparse
from collections import Counter
import os
from pathlib import Path
import subprocess
import tempfile


SCANNER = "scripts/publish-guard-strict-scan.sh"
PATTERNS = (".publish-guard.local", ".publish-guard-strict.local")


def git(repo, *args, data=None):
    return subprocess.run(["git", *args], cwd=repo, input=data, stdout=subprocess.PIPE,
                          check=True).stdout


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
    delta = b"".join(added)
    if b"\0" in new and b"\0" not in delta:
        delta = b"\0\n" + delta
    return delta, b"".join(kept)


def changes(repo, base, tree, judge):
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
            if b"\0" not in old or b"\0" in new:
                delta, kept = partition(old, new)
                # An exemption may have ended at the rename. Test only the
                # retained lines, in isolation from all other old findings.
                if renamed and kept:
                    retained = git(repo, "hash-object", "-w", "--stdin", data=kept).strip()
                    if judge([(old_mode, retained, source)]) == 0:
                        delta = new
                after = git(repo, "hash-object", "-w", "--stdin", data=delta).strip()
        yield mode, after, path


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

    def judge(entries):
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
            for name, data in configs.items():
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

    return judge(list(changes(repo, base, tree, judge)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["added-lines"])
    parser.add_argument("repo", type=Path)
    parser.add_argument("base")
    parser.add_argument("tree")
    parser.add_argument("hook", type=Path)
    args = parser.parse_args()
    try:
        with tempfile.TemporaryDirectory() as directory:
            return added_lines(args.repo.resolve(), args.base, args.tree, args.hook.absolute(),
                               Path(directory).resolve())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(error)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
