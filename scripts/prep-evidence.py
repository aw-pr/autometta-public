#!/usr/bin/env python3
"""Exchange advisory preparation observations between clean linked worktrees."""

import argparse
from contextlib import contextmanager
import errno
import hashlib
import json
import os
from pathlib import Path
import re
from secrets import token_hex
import stat
import subprocess
import sys


VERSION = 1
SHA256 = re.compile(r"[0-9a-f]{64}")
HELP = """\
Run from the Git root with a dedicated, existing private STORE outside the
checkout. Use before drafting or from another clean lane. The index and
worktree must be clean, including untracked files. Keep the lane stable during
rehearsal and reuse. Never hide draft changes to force a hit.

On stdin, record takes {"base": FULL_HEAD, "request": REQUEST, "result": RESULT}.
Capture the full HEAD before rehearsal. Lookup takes REQUEST directly.
REQUEST contains kind (baseline or regression), exact nonblank command and
seat strings, and lowercase SHA-256 digests environment and inputs. Command
text is stored as data. RESULT contains integer exit (0 to 255) and
output_sha256, a lowercase SHA-256 digest of the original captured output.

Freshly fingerprint tools, platform, sandbox profile and relevant
configuration in environment. Fingerprint all relevant test, fixture,
dependency and ignored input bytes in inputs. Omit secrets. Share only
path-independent observations, or account for path differences in the
fingerprints. Rerun if identity or completeness is uncertain.

Hits require the same resolved Git common directory, full HEAD, format
version and complete request. A provenance mismatch makes evidence stale.
There is no time limit. The digest checks integrity. The store is trusted
local author input and supplies no proof of authenticity.

A lookup hit prints JSON with base, request, result and advisory=true.
Reuse is advisory. Base red, cold read, card-test, candidate Checks and
independent verification are still required. Exit 0 means record succeeded
or lookup hit, 1 means lookup missed, and 2 means invalid input, unsafe
record or operational error.
"""


def object_from_pairs(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError("duplicate JSON field")
        obj[key] = value
    return obj


def reject_constant(_):
    raise ValueError("invalid JSON constant")


def read_json(stream):
    return json.load(stream, object_pairs_hook=object_from_pairs,
                     parse_constant=reject_constant)


def require_fields(value, fields, label):
    if not isinstance(value, dict) or value.keys() != set(fields.split()):
        raise ValueError(f"invalid {label} fields")


def require_digest(value, label):
    if not isinstance(value, str) or not SHA256.fullmatch(value):
        raise ValueError(f"{label} must be a lowercase SHA-256 digest")


def validate_request(request):
    require_fields(request, "kind command seat environment inputs", "request")
    if request["kind"] not in ("baseline", "regression"):
        raise ValueError("kind must be baseline or regression")
    for field in ("command", "seat"):
        value = request[field]
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"{field} must be a nonblank string")
    for field in ("environment", "inputs"):
        require_digest(request[field], field)


def validate_result(result):
    require_fields(result, "exit output_sha256", "result")
    if type(result["exit"]) is not int or not 0 <= result["exit"] <= 255:
        raise ValueError("exit must be an integer from 0 to 255")
    require_digest(result["output_sha256"], "output_sha256")


def git(*args):
    env = dict(os.environ, GIT_OPTIONAL_LOCKS="0", GIT_NO_REPLACE_OBJECTS="1")
    return subprocess.run(
        ["git", "-c", "core.fsmonitor=false", "-c", "core.untrackedCache=false", *args],
        env=env, stdin=subprocess.DEVNULL, capture_output=True, check=True,
    ).stdout


def git_path(root, flag):
    return (root / os.fsdecode(git("rev-parse", flag).removesuffix(b"\n"))).resolve(strict=True)


def head():
    return git("rev-parse", "--verify", "HEAD^{commit}").decode("ascii").strip()


def is_clean(base):
    if git("status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=none"):
        return False
    # These index flags can conceal worktree changes from status.
    flags = git("ls-files", "-v", "-z").split(b"\0")
    return not any(row.startswith(b"S ") or row[:1].islower() for row in flags) and head() == base


@contextmanager
def open_store(path, root, common):
    try:
        resolved = path.resolve(strict=True)
    except RuntimeError as exc:
        raise ValueError("cannot resolve STORE") from exc
    protected = [directory.stat() for directory in (root, common)]
    lexical = Path(os.path.abspath(path))
    # Compare directory identities because resolved paths can retain alternate casing.
    for directory in dict.fromkeys((resolved, *resolved.parents, *lexical.parents)):
        try:
            info = directory.stat()
        except FileNotFoundError:
            continue
        if any(os.path.samestat(info, forbidden) for forbidden in protected):
            raise ValueError("STORE must be outside the checkout and Git common directory")
    fd = os.open(resolved, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.stat(".", dir_fd=fd)
        yield fd
    finally:
        os.close(fd)


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode("ascii")


def digest(value):
    return hashlib.sha256(canonical(value)).hexdigest()


def seal(provenance, result):
    body = dict(provenance, result=result)
    return dict(body, integrity_sha256=digest(body))


class DamagedEntry(ValueError):
    pass


def read_entry(store, name, provenance):
    try:
        if not stat.S_ISREG(os.stat(name, dir_fd=store, follow_symlinks=False).st_mode):
            raise DamagedEntry("store entry is not a regular file")
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=store)
    except FileNotFoundError:
        return None
    except OSError as exc:
        if exc.errno == errno.ELOOP:
            raise DamagedEntry("store entry is a symlink") from exc
        raise
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise DamagedEntry("store entry is not a regular file")
        try:
            entry = read_json(stream)
            if not isinstance(entry, dict):
                raise ValueError("entry must be an object")
            result = entry.get("result")
            validate_result(result)
            if canonical(entry) != canonical(seal(provenance, result)):
                raise ValueError("provenance or integrity mismatch")
        except (ValueError, RecursionError) as exc:
            raise DamagedEntry("store entry is damaged or mismatched") from exc
    return result


def publish(store, name, provenance, result):
    existing = read_entry(store, name, provenance)
    if existing is None:
        temporary = f".prep-evidence-{token_hex(16)}"
        fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=store)
        try:
            with os.fdopen(fd, "wb") as stream:
                stream.write(canonical(seal(provenance, result)) + b"\n")
                stream.flush()
                os.fsync(stream.fileno())
            # Linking a complete file publishes it only if the name is still free.
            try:
                os.link(temporary, name, src_dir_fd=store, dst_dir_fd=store, follow_symlinks=False)
                return
            except FileExistsError:
                existing = read_entry(store, name, provenance)
        finally:
            os.unlink(temporary, dir_fd=store)
    if existing != result:
        raise ValueError("conflicting store entry")


def run(action, path):
    data = read_json(sys.stdin.buffer)
    if action == "record":
        require_fields(data, "base request result", "record")
        validate_result(data["result"])
        request = data["request"]
    else:
        request = data
    validate_request(request)

    if any(name in os.environ for name in ("GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE",
                                           "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
                                           "GIT_ALTERNATE_OBJECT_DIRECTORIES")):
        raise ValueError("use the checkout's Git directory, worktree, index and object store")
    root = Path.cwd()
    if git_path(root, "--show-toplevel") != root:
        raise ValueError("run from the Git worktree root")
    common = git_path(root, "--git-common-dir")
    base = head()
    if action == "record" and data["base"] != base:
        raise ValueError("record base must match the full current HEAD")
    provenance = dict(version=VERSION, git_common_dir=str(common), base=base, request=request)
    name = digest(provenance) + ".json"

    with open_store(path, root, common) as store:
        if not is_clean(base):
            if action == "lookup":
                return 1
            raise ValueError("record requires a clean worktree and index at the supplied base")
        if action == "record":
            publish(store, name, provenance, data["result"])
            return 0
        try:
            result = read_entry(store, name, provenance)
        except DamagedEntry:
            return 1
        if result is None:
            return 1
    print(canonical(dict(base=base, request=request, result=result, advisory=True)).decode("ascii"))
    return 0


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, epilog=HELP, formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("action", choices=("record", "lookup"))
    parser.add_argument("store", metavar="STORE", type=Path)
    args = parser.parse_args()
    try:
        return run(args.action, args.store)
    except (OSError, ValueError, RecursionError, subprocess.CalledProcessError) as exc:
        print(f"prep-evidence: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
