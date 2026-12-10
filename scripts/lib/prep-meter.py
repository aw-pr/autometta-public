"""Repository-scoped preparation intervals."""

import argparse
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from lifecycle_events import home


def meter_path(cwd):
    root = subprocess.check_output(
        ["git", "rev-parse", "--show-toplevel"], cwd=cwd, text=True, timeout=1,
        stderr=subprocess.DEVNULL, env={k: v for k, v in os.environ.items()
                                      if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR")},
    )
    key = hashlib.sha256(os.fsencode(Path(root.rstrip("\n")).resolve())).hexdigest()
    return home() / "prep-meter" / (key + ".json")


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
    args = parser.parse_args()
    path = meter_path(getattr(args, "repo", "."))
    if args.command == "prep-start":
        for spec in args.source:
            if spec[0] not in ("preparation", "cold-read") or spec[1] not in ("claude", "codex"):
                parser.error("expected source role preparation or cold-read and family claude or codex")
            spec[2] = str(Path(spec[2]).resolve())
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    elif not path.exists():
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
        elif args.command == "prep-stop" or (path.exists() and json.loads(path.read_text())["card"] == args.card):
            path.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
