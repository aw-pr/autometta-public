"""Repository-scoped preparation intervals."""

import argparse
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

from lifecycle_events import home

MARKER_RETENTION_SECONDS = 14 * 86400


def git_path(cwd, flag):
    output = subprocess.check_output(
        ["git", "rev-parse", "--path-format=absolute", flag], cwd=cwd, text=True, timeout=1,
        stderr=subprocess.DEVNULL, env={k: v for k, v in os.environ.items()
                                      if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR")},
    )
    return Path(output.rstrip("\n")).resolve()


def meter_path(root):
    key = hashlib.sha256(os.fsencode(root)).hexdigest()
    return home() / "prep-meter" / (key + ".json")


def marker_path(common_dir, card):
    key = hashlib.sha256(os.fsencode(common_dir) + b"\0" + os.fsencode(card)).hexdigest()
    return home() / "prep-meter" / "cards" / (key + ".json")


def read_marker(path):
    try:
        marker = json.loads(path.read_text())
        datetime.fromisoformat(marker["first_seen"])
        return marker if isinstance(marker["card"], str) and isinstance(marker["by"], str) else None
    except (OSError, ValueError, KeyError, TypeError):
        return None


def observe(repo, card, by):
    # A home init-host has not set up is a fixture or a sandbox: card-test
    # promises to leave such a caller's home as it found it.
    if not (home() / "config.yaml").is_file():
        return
    root, common_dir = git_path(repo, "--show-toplevel"), git_path(repo, "--git-common-dir")
    path = marker_path(common_dir, card)
    path.parent.parent.mkdir(mode=0o700, exist_ok=True)
    path.parent.mkdir(mode=0o700, exist_ok=True)
    cutoff = time.time() - MARKER_RETENTION_SECONDS
    for old in path.parent.glob("*.json"):
        try:
            if old.stat().st_mtime < cutoff:
                old.unlink()
        except FileNotFoundError:
            pass
    if path.exists():
        return
    marker = dict(repo=str(root), common_dir=str(common_dir), card=card,
                  first_seen=datetime.now(timezone.utc).isoformat(), by=by)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent) as output:
        json.dump(marker, output)
        output.flush()
        # A hard link publishes complete bytes and never replaces an earlier sighting.
        try:
            os.link(output.name, path)
        except FileExistsError:
            pass


def find_marker(common_dir, card, any_clone):
    path = marker_path(common_dir, card)
    marker = read_marker(path)
    if marker or not any_clone:
        return path, marker
    matches = [(other, found) for other in path.parent.glob("*.json")
               if (found := read_marker(other)) and found["card"] == card]
    return matches[0] if len(matches) == 1 else (path, None)


def preparation_route(card_file):
    try:
        match = re.search(r"^- \*\*Preparation:\*\*[ \t]+(\S.*?)[ \t]*$", Path(card_file).read_text(), re.M)
    except (OSError, ValueError):
        return None
    return match.group(1) if match else None


def close(root, card, interval, closed_by, card_file=None):
    """Append the finished interval, then remove the card's marker."""
    directory = home() / "prep-meter"
    with (directory / "history.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        path, marker = find_marker(git_path(root, "--git-common-dir"), card, closed_by == "queued")
        starts = []
        if interval:
            starts.append((interval["since"], "prep-start"))
        if marker:
            starts.append((marker["first_seen"], marker["by"]))
        if not starts:
            return
        since, opened_by = min(starts, key=lambda start: datetime.fromisoformat(start[0]))
        until = datetime.now(timezone.utc)
        record = dict(repo=str(root), card=card, since=since, until=until.isoformat(),
                      seconds=max(0, int((until - datetime.fromisoformat(since)).total_seconds())),
                      opened_by=opened_by, closed_by=closed_by,
                      sources=interval.get("sources", []) if interval else [],
                      route=preparation_route(card_file) if card_file else None)
        history = os.open(directory / "history.jsonl", os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        try:
            os.write(history, (json.dumps(record) + "\n").encode())
        finally:
            os.close(history)
        path.unlink(missing_ok=True)


def save(path, state):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
        try:
            json.dump(state, output)
            output.close()
            os.replace(output.name, path)
        finally:
            Path(output.name).unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(prog="autometta")
    commands = parser.add_subparsers(dest="command", required=True)
    start_help = "Start passive preparation measurement in this repository."
    start = commands.add_parser("prep-start", description=start_help, help=start_help)
    start.add_argument("card")
    start.add_argument("--checkpoint", help=argparse.SUPPRESS)
    start.add_argument("--source", nargs=3, action="append", default=[], metavar=("ROLE", "FAMILY", "FILE"),
                       help="extra preparation or cold-read transcript (claude or codex), repeatable")
    commands.add_parser("prep-stop", description="End preparation measurement in this repository.")
    complete = commands.add_parser("complete")
    complete.add_argument("repo")
    complete.add_argument("card")
    complete.add_argument("--card-file")
    observer = commands.add_parser("observe")
    observer.add_argument("repo")
    observer.add_argument("card")
    observer.add_argument("--by", required=True, choices=("card-lint", "card-test"))
    args = parser.parse_args()
    if args.command == "observe":
        try:
            observe(args.repo, Path(args.card).stem, args.by)
        except Exception:
            pass
        return
    root = git_path(getattr(args, "repo", "."), "--show-toplevel")
    path = meter_path(root)
    if args.command == "prep-start":
        for spec in args.source:
            if spec[0] not in ("preparation", "cold-read") or spec[1] not in ("claude", "codex"):
                parser.error("expected source role preparation or cold-read and family claude or codex")
            spec[2] = str(Path(spec[2]).resolve())
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    elif not path.exists() and (args.command == "prep-stop" or not path.parent.is_dir()):
        return
    with path.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.command == "prep-start":
            if path.exists():
                parser.error("a preparation interval is active in this repository")
            since = datetime.now(timezone.utc).isoformat()
            card = Path(args.card).stem
            save(path, dict(card=card, since=since, sources=args.source))
            print(f"Preparation {card} started at {since}")
        else:
            interval = json.loads(path.read_text()) if path.exists() else None
            if args.command == "prep-stop":
                if interval:
                    close(root, interval["card"], interval, "prep-stop")
            else:
                if interval and interval["card"] != args.card:
                    interval = None
                close(root, args.card, interval, "queued", args.card_file)
            if interval:
                path.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
