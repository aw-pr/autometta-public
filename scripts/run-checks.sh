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


def common_git_dir(root, env):
    directory = git_read(root, env, "rev-parse", "--git-common-dir")
    return (root / os.fsdecode(directory).removesuffix("\n")).resolve()


def card_checkout(arguments, env):
    cards = []
    root = None
    top = git_read(None, env, "rev-parse", "--show-toplevel", allowed=(0, 128))
    caller = Path(os.fsdecode(top).removesuffix("\n")).resolve() if top else None
    for argument in arguments:
        card = Path(argument).resolve()
        if not card.is_file():
            raise Refusal(f"no such card: {argument}")
        checkout = Path(os.fsdecode(git_read(card.parent, env, "rev-parse", "--show-toplevel")).removesuffix("\n")).resolve()
        if caller and caller != checkout and common_git_dir(caller, env) == common_git_dir(checkout, env):
            copy = caller / card.relative_to(checkout)
            raise Refusal(f"card belongs to {checkout}, running from {caller}. Pass {copy} instead")
        if root is not None and checkout != root:
            raise Refusal("cards must belong to one checkout")
        root = checkout
        cards.append(card)
    return root, cards


def read_checks(linter, root, cards, env, skipped=None):
    if not cards:
        return []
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
            relative = str(card.relative_to(root))
            commands = [row[1] for row in plan["checks"]]
            problem = None
            if not commands or any(kind == "checks" for kind, _ in plan["findings"]):
                problem = "missing or malformed Checks"
            elif any(not isinstance(command, str) or not command.strip() or "\0" in command for command in commands):
                problem = "malformed Check command"
            if problem:
                if skipped is None:
                    raise Refusal(f"{card}: {problem}")
                skipped.append(relative)
                continue
            declared.append(dict(path=relative, commands=commands))
        return declared
    except (KeyError, TypeError, ValueError, IndexError) as error:
        raise Refusal(f"invalid card-lint output: {error}") from None


def collect_plan(linter, root, arguments, out, env):
    cards, skipped = [], []
    for argument in arguments:
        card = root / argument
        try:
            if not card.resolve().is_relative_to(root) or not card.is_file():
                raise OSError("card is absent or outside the checkout")
            card.read_text(encoding="utf-8")
        except (OSError, UnicodeError, RuntimeError):
            skipped.append(argument)
        else:
            cards.append(card)
    declared = read_checks(linter, root, cards, env, skipped)
    with out.open("x", encoding="utf-8") as stream:
        json.dump(dict(cards=declared, skipped=skipped), stream)
        stream.write("\n")
    return 0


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
    return digest.hexdigest(), head.decode().strip() or "no commit"


def is_digest(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value) is not None


def valid_header(header):
    if not isinstance(header, dict) or set(header) != {"format", "checkout", "cards", "tree"}:
        return False
    if (header["format"] != format_name or not isinstance(header["checkout"], str)
            or not os.path.isabs(header["checkout"]) or not is_digest(header["tree"])):
        return False
    return valid_cards(header["cards"])


def valid_cards(cards):
    if not isinstance(cards, list) or not cards:
        return False
    return all(isinstance(card, dict) and set(card) == {"path", "commands"}
               and isinstance(card["path"], str) and card["path"] and not os.path.isabs(card["path"])
               and isinstance(card["commands"], list) and card["commands"]
               and all(isinstance(command, str) and command.strip() for command in card["commands"])
               for card in cards)


def saved_plan(path):
    plan = json.loads(Path(path).read_text(encoding="utf-8"))
    if not isinstance(plan, dict) or not valid_cards(plan.get("cards")):
        raise Refusal(f"invalid Check plan: {path}")
    # The merged pass runs distinct commands even when only one card landed.
    return [dict(path=card["path"], commands=list(dict.fromkeys(card["commands"])))
            for card in plan["cards"]]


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


def report(root, head, rows, total):
    print(f"checkout {root} at {head}")
    for row in rows:
        print(f"{row['card']} check {row['check']}: exit {row['exit']} ({row['seconds']:.2f}s) - {row['command']}")
        if row["exit"]:
            print("\n".join(row["output"].splitlines()[-10:]))
    print(f"{len(rows)} of {total}")
    if len(rows) < total:
        return 3
    return int(any(row["exit"] != 0 for row in rows))


def run(args, root, declared, out, env):
    checks = check_plan(declared)
    header, rows, unfinished = read_results(out)
    tree, head = fingerprint(root, out, env)
    reset = (header is None or header["checkout"] != str(root) or header["cards"] != declared
             or (rows[-1]["tree"] if rows else header["tree"]) != tree)
    check_running()
    if not reset and unfinished is None and len(rows) == len(checks):
        return report(root, head, rows, len(checks))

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
            deadline = math.inf if args.stop_after is None else time.monotonic() + args.stop_after
            while len(rows) < len(checks) and time.monotonic() < deadline:
                check_running()
                before, head = fingerprint(root, out, env)
                if before != tree:
                    rows = []
                    reset_results(stream, root, declared, before)
                if time.monotonic() >= deadline:
                    break
                row = run_check(root, checks[len(rows)], args.timeout)
                tree, _ = fingerprint(root, out, env)
                row.update(changed_tree=tree != before, tree=tree)
                check_running()
                write_record(stream, row)
                rows.append(row)
        return report(root, head, rows, len(checks))
    except (OSError, Refusal, ValueError, RuntimeError) as error:
        # FILE may already contain results. Leave them available for a retry.
        print(f"run-checks: unable to continue: {error}", file=sys.stderr)
        return 3


def main():
    parser = argparse.ArgumentParser(prog="run-checks.sh", allow_abbrev=False)
    parser.add_argument("--out", required=True, metavar="FILE")
    parser.add_argument("--timeout", type=positive_integer, default=600)
    parser.add_argument("--stop-after", type=positive_integer,
                        help="stop starting Checks after this many seconds (default: 300 in card mode)")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--collect", action="store_true",
                       help="save a Check plan from CARD paths relative to --checkout, listing unreadable cards")
    modes.add_argument("--plan", metavar="FILE",
                       help="run the saved Check plan in --checkout, with no default stop-after limit")
    parser.add_argument("--checkout", metavar="DIR", help="checkout for --collect or --plan")
    parser.add_argument("cards", nargs="*", metavar="CARD")
    args = parser.parse_args(sys.argv[2:])
    if bool(args.checkout) != bool(args.collect or args.plan):
        parser.error("--checkout is required with --collect or --plan")
    if args.plan and args.cards:
        parser.error("CARD arguments cannot accompany --plan")
    if not (args.collect or args.plan) and not args.cards:
        parser.error("at least one CARD is required")
    if args.stop_after is None and not args.plan:
        args.stop_after = 300
    for number in (signal.SIGINT, signal.SIGTERM):
        signal.signal(number, interrupt)
    try:
        env = os.environ.copy()
        for name in git_read(None, env, "rev-parse", "--local-env-vars").decode().splitlines():
            env.pop(name, None)
        out = Path(args.out).resolve()
        if args.checkout:
            root = Path(args.checkout).resolve()
            top = os.fsdecode(git_read(root, env, "rev-parse", "--show-toplevel")).removesuffix("\n")
            if Path(top).resolve() != root:
                raise Refusal("--checkout must be the root of a checkout")
            if args.collect:
                return collect_plan(sys.argv[1], root, args.cards, out, env)
        else:
            root, cards = card_checkout(args.cards, env)
        # The directory descriptor provides a checkout-wide lock without
        # writing a lock file or leaving a stale lock after an interruption.
        descriptor = os.open(root, os.O_RDONLY | os.O_DIRECTORY)
        try:
            try:
                fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise Refusal(f"another run is live in {root}") from None
            declared = saved_plan(args.plan) if args.plan else read_checks(sys.argv[1], root, cards, env)
            return run(args, root, declared, out, env)
        finally:
            os.close(descriptor)
    except Interrupted:
        return 128 + interrupted
    except (OSError, Refusal, ValueError, RuntimeError) as error:
        print(f"run-checks: {error}", file=sys.stderr)
        return 2


sys.exit(main())
PY
