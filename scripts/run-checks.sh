#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I - "$script_dir/card-lint.sh" "$@" <<'PY'
import argparse
import errno
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import sys
import tempfile
import time


class Refusal(Exception):
    pass


class Interrupted(Exception):
    pass


interrupted = None
format_name = "autometta-run-checks-v1"


def interrupt(number, _frame):
    global interrupted
    if interrupted is None:
        interrupted = number


def check_running():
    if interrupted is not None:
        raise Interrupted


def positive_integer(value):
    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return int(value)


def git_read(directory, env, *args, allowed=(0,)):
    check_running()
    result = subprocess.run(["git", *args], cwd=directory, env=env,
                            stdin=subprocess.DEVNULL, capture_output=True)
    check_running()
    if result.returncode not in allowed:
        reason = os.fsdecode(result.stderr).strip() or f"Git exited {result.returncode}"
        raise Refusal(reason)
    return result.stdout


def card_checkout(arguments, env):
    cards = []
    root = None
    for argument in arguments:
        card = Path(argument).resolve()
        if not card.is_file():
            raise Refusal(f"no such card: {argument}")
        checkout = Path(os.fsdecode(git_read(card.parent, env, "rev-parse", "--show-toplevel")).removesuffix("\n")).resolve()
        if root is not None and checkout != root:
            raise Refusal("cards must belong to one checkout")
        root = checkout
        cards.append(card)
    return root, cards


def read_checks(linter, root, cards, env):
    check_running()
    result = subprocess.run(["bash", linter, "--json", *map(str, cards)], cwd=root,
                            env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True)
    check_running()
    if result.returncode:
        raise Refusal(f"card-lint failed: {result.stderr.strip() or result.returncode}")
    try:
        plans = [json.loads(line) for line in result.stdout.splitlines()]
        if len(plans) != len(cards):
            raise ValueError("wrong number of cards")
        declared = []
        for card, plan in zip(cards, plans):
            if not plan["checks"] or any(kind == "checks" for kind, _ in plan["findings"]):
                raise Refusal(f"{card}: missing or malformed Checks")
            commands = [row[1] for row in plan["checks"]]
            if any(not isinstance(command, str) or not command.strip() or "\0" in command for command in commands):
                raise Refusal(f"{card}: malformed Check command")
            declared.append(dict(path=str(card.relative_to(root)), commands=commands))
        return declared
    except (KeyError, TypeError, ValueError, IndexError) as error:
        raise Refusal(f"invalid card-lint output: {error}") from None


def check_plan(cards):
    seen = set()
    checks = []
    for card in cards:
        for number, command in enumerate(card["commands"], 1):
            if len(cards) == 1 or command not in seen:
                checks.append(dict(card=Path(card["path"]).stem, check=number, command=command))
            seen.add(command)
    return checks


def file_digest(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def fingerprint(root, out, env):
    head = git_read(root, env, "rev-parse", "--verify", "--quiet", "HEAD", allowed=(0, 1))
    digest = hashlib.sha256(head)
    names = git_read(root, env, "ls-files", "-z", "--cached", "--others", "--exclude-standard")
    for name in sorted(set(names.split(b"\0")) - {b""}):
        check_running()
        relative = os.fsdecode(name)
        path = root / relative
        if path == out:
            continue
        # A tracked directory may have been replaced with a link. Do not
        # follow it into a directory outside the working tree.
        if any((root / parent).is_symlink() for parent in reversed(Path(relative).parents)):
            entry = [relative, "missing"]
        else:
            try:
                mode = path.lstat().st_mode
                if stat.S_ISLNK(mode):
                    entry = [relative, "link", os.readlink(path)]
                elif stat.S_ISREG(mode):
                    entry = [relative, "file", mode & 0o111, file_digest(path)]
                else:
                    entry = [relative, "other", mode]
            except (FileNotFoundError, NotADirectoryError):
                entry = [relative, "missing"]
        digest.update(json.dumps(entry).encode("ascii"))
        digest.update(b"\n")
    return digest.hexdigest()


def is_digest(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value) is not None


def valid_header(header):
    if not isinstance(header, dict) or set(header) != {"format", "checkout", "cards", "tree"}:
        return False
    if (header["format"] != format_name or not isinstance(header["checkout"], str)
            or not os.path.isabs(header["checkout"]) or not is_digest(header["tree"])
            or not isinstance(header["cards"], list) or not header["cards"]):
        return False
    return all(isinstance(card, dict) and set(card) == {"path", "commands"}
               and isinstance(card["path"], str) and card["path"] and not os.path.isabs(card["path"])
               and isinstance(card["commands"], list) and card["commands"]
               and all(isinstance(command, str) and command.strip() for command in card["commands"])
               for card in header["cards"])


def nonnegative_number(value):
    return type(value) in (int, float) and math.isfinite(value) and value >= 0


def valid_row(row, check, tree):
    measurements = {"exit", "seconds", "load_before", "load_after", "output", "changed_tree", "tree"}
    return (isinstance(row, dict) and set(row) == set(check) | measurements
            and all(row[key] == value for key, value in check.items()) and type(row["check"]) is int
            and type(row["exit"]) is int and 0 <= row["exit"] <= 255
            and all(nonnegative_number(row[key]) for key in ("seconds", "load_before", "load_after"))
            and isinstance(row["output"], str) and is_digest(row["tree"])
            and type(row["changed_tree"]) is bool and row["changed_tree"] == (row["tree"] != tree))


def read_results(out):
    if not out.exists():
        return None, [], None
    if not out.is_file():
        raise Refusal(f"not a result file: {out}")
    data = out.read_bytes()
    # Only the final unterminated line can be discarded, and only after
    # recognising and validating the complete records that precede it.
    end = data.rfind(b"\n") + 1
    try:
        if not end:
            raise ValueError("missing header")
        lines = data[:end - 1].split(b"\n")
        header = json.loads(lines[0])
        if not valid_header(header):
            raise ValueError("unrecognised header")
        checks = check_plan(header["cards"])
        rows = [json.loads(line) for line in lines[1:]]
        if len(rows) > len(checks):
            raise ValueError("too many results")
        tree = header["tree"]
        for row, check in zip(rows, checks):
            if not valid_row(row, check, tree):
                raise ValueError("unrecognised result row")
            tree = row["tree"]
    except (ValueError, OverflowError) as error:
        raise Refusal(f"not a run-checks result file: {out}: {error}") from None
    return header, rows, end if end < len(data) else None


def write_record(stream, record):
    stream.write(json.dumps(record).encode("ascii") + b"\n")
    stream.flush()


def reset_results(stream, root, cards, tree):
    stream.seek(0)
    stream.truncate()
    write_record(stream, dict(format=format_name, checkout=str(root), cards=cards, tree=tree))


def kill_group(process):
    # Even after the leader exits, its children may still be running.
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    except PermissionError as error:
        # Darwin returns EPERM for a process group containing only zombies.
        if sys.platform != "darwin" or error.errno != errno.EPERM:
            raise
    process.wait()


def run_check(root, check, limit):
    check_running()
    before = os.getloadavg()[0]
    started = time.monotonic()
    # Keep arbitrarily long output off both the pipe and the working tree.
    with tempfile.TemporaryFile(dir="/tmp") as output:
        process = subprocess.Popen(["bash", "-c", check["command"]], cwd=root,
                                   stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.STDOUT,
                                   start_new_session=True)
        try:
            while True:
                check_running()
                left = limit - (time.monotonic() - started)
                if left <= 0:
                    code = 124
                    break
                try:
                    code = process.wait(timeout=min(0.1, left))
                    if code < 0:
                        code = 128 - code
                    break
                except subprocess.TimeoutExpired:
                    continue
        finally:
            kill_group(process)
        check_running()
        elapsed = time.monotonic() - started
        after = os.getloadavg()[0]
        size = output.seek(0, os.SEEK_END)
        output.seek(max(0, size - 8192))
        tail = output.read().decode("utf-8", errors="replace")
    return dict(check, exit=code, seconds=elapsed, load_before=before, load_after=after, output=tail)


def report(rows, total):
    for row in rows:
        print(f"{row['card']} check {row['check']}: exit {row['exit']} ({row['seconds']:.2f}s) - {row['command']}")
        if row["exit"]:
            print("\n".join(row["output"].splitlines()[-10:]))
    print(f"{len(rows)} of {total}")
    if len(rows) < total:
        return 3
    return int(any(row["exit"] != 0 for row in rows))


def run(args, linter, root, cards, out, env):
    declared = read_checks(linter, root, cards, env)
    checks = check_plan(declared)
    header, rows, unfinished = read_results(out)
    tree = fingerprint(root, out, env)
    reset = (header is None or header["checkout"] != str(root) or header["cards"] != declared
             or (rows[-1]["tree"] if rows else header["tree"]) != tree)
    check_running()
    if not reset and unfinished is None and len(rows) == len(checks):
        return report(rows, len(checks))

    stream = out.open("x+b" if header is None else "r+b")
    try:
        with stream:
            if reset:
                rows = []
                reset_results(stream, root, declared, tree)
            else:
                if unfinished is not None:
                    stream.truncate(unfinished)
                stream.seek(0, os.SEEK_END)
            deadline = time.monotonic() + args.stop_after
            while len(rows) < len(checks) and time.monotonic() < deadline:
                check_running()
                before = fingerprint(root, out, env)
                if before != tree:
                    rows = []
                    reset_results(stream, root, declared, before)
                if time.monotonic() >= deadline:
                    break
                row = run_check(root, checks[len(rows)], args.timeout)
                tree = fingerprint(root, out, env)
                row.update(changed_tree=tree != before, tree=tree)
                check_running()
                write_record(stream, row)
                rows.append(row)
        return report(rows, len(checks))
    except (OSError, Refusal, ValueError, RuntimeError) as error:
        # FILE may already contain results. Leave them available for a retry.
        print(f"run-checks: unable to continue: {error}", file=sys.stderr)
        return 3


def main():
    parser = argparse.ArgumentParser(prog="run-checks.sh", allow_abbrev=False)
    parser.add_argument("--out", required=True, metavar="FILE")
    parser.add_argument("--timeout", type=positive_integer, default=600)
    parser.add_argument("--stop-after", type=positive_integer, default=300)
    parser.add_argument("cards", nargs="+", metavar="CARD")
    args = parser.parse_args(sys.argv[2:])
    for number in (signal.SIGINT, signal.SIGTERM):
        signal.signal(number, interrupt)
    try:
        env = os.environ.copy()
        for name in git_read(None, env, "rev-parse", "--local-env-vars").decode().splitlines():
            env.pop(name, None)
        root, cards = card_checkout(args.cards, env)
        out = Path(args.out).resolve()
        # The directory descriptor provides a checkout-wide lock without
        # writing a lock file or leaving a stale lock after an interruption.
        descriptor = os.open(root, os.O_RDONLY | os.O_DIRECTORY)
        try:
            try:
                fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise Refusal(f"another run is live in {root}") from None
            return run(args, sys.argv[1], root, cards, out, env)
        finally:
            os.close(descriptor)
    except Interrupted:
        return 128 + interrupted
    except (OSError, Refusal, ValueError, RuntimeError) as error:
        print(f"run-checks: {error}", file=sys.stderr)
        return 2


sys.exit(main())
PY
