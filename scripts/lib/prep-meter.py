"""Repository-scoped preparation checkpoints for interactive hook delivery."""

import argparse
from contextlib import ExitStack, contextmanager
from datetime import datetime, timezone
import fcntl
import hashlib
from importlib import import_module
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


def read_receipt(family, transcript):
    # Discovery and receipt parsing share the hook's subprocess deadline.
    state = json.load(sys.stdin)
    sources = [("preparation", family, str(transcript))]
    if family == "claude":
        children = transcript.with_suffix("") / "subagents"
        try:
            files = sorted(p for p in children.iterdir() if p.match("agent-*.jsonl"))
        except FileNotFoundError:
            files = []
        sources.extend(("preparation", family, str(p)) for p in files)
    args = [sys.executable, "-B", str(Path(__file__).with_name("prep-usage.py")),
            "--since", state["since"]]
    for spec in sources + state["sources"]:
        args.extend(["--source", *spec])
    os.execv(sys.executable, args)


def transcript_start(family, transcript):
    usage = import_module("prep-usage")
    source = usage.Source("preparation", family, str(transcript))
    with transcript.open("rb") as stream:
        for _, record in source.records(stream, os.fstat(stream.fileno()).st_size):
            at = usage.instant(record.get("timestamp"))
            if family == "codex" and record.get("type") == "session_meta":
                at = usage.instant(usage.mapping(record.get("payload")).get("timestamp")) or at
            if at is not None:
                return at.astimezone(timezone.utc)


def pending(cwd, family, session, transcript, stack):
    if not transcript or not (home() / "prep-meter").is_dir():
        return
    path = meter_path(cwd)
    if not path.is_file():
        return
    lock = stack.enter_context(path.with_suffix(".lock").open("a"))
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    state = json.loads(path.read_text())
    chat = hashlib.sha256(json.dumps([family, session]).encode()).hexdigest()
    last = state["delivered"].get(chat, 0)
    transcript = cwd / transcript
    receipt = json.loads(subprocess.check_output(
        [sys.executable, "-B", __file__, "read-receipt", family, str(transcript)],
        input=json.dumps(state).encode(), stderr=subprocess.DEVNULL, timeout=2,
    ))
    if not receipt["complete"]:
        return
    tokens = receipt["totals"]["total_tokens"]
    checkpoint = state["checkpoint"]
    crossed = list(range((last // 100 + 1) * 100, (tokens // checkpoint + 1) * 100, 100))
    if last == 0 and tokens * 2 >= checkpoint:
        crossed.insert(0, 50)
    if crossed:
        state["delivered"][chat] = crossed[-1]
        lines = [f"Preparation {state['card']} reached {p}% ({tokens} of {checkpoint} tokens)."
                 for p in crossed]
        if last == 0:
            first = transcript_start(family, transcript)
            since = datetime.fromisoformat(state["since"]).astimezone(timezone.utc)
            if first is not None and first < since:
                lines.append(f"Preparation {state['card']} started late. The span from "
                             f"{first.isoformat()} to {since.isoformat()} is not counted.")
        return path, state, lines


@contextmanager
def delivery(cwd, family, session, transcript):
    """Keep the interval stable until the hook has flushed its response."""
    with ExitStack() as stack:
        try:
            result = pending(cwd, family, session, transcript, stack)
        except Exception:
            # A busy lock or unavailable receipt leaves delivery for a later hook.
            result = None
        yield result[2] if result else []
        if result:
            path, state, _ = result
            try:
                save(path, state)
            except OSError:
                pass


def main():
    parser = argparse.ArgumentParser(prog="autometta")
    commands = parser.add_subparsers(dest="command", required=True)
    start_help = "Report usage at 50% and each whole multiple of the checkpoint in the parent chat."
    start = commands.add_parser("prep-start", description=start_help, help=start_help)
    start.add_argument("card")
    start.add_argument("--checkpoint", type=int, required=True, help="positive cache-inclusive token allowance")
    start.add_argument("--source", nargs=3, action="append", default=[], metavar=("ROLE", "FAMILY", "FILE"),
                       help="extra preparation or cold-read transcript (claude or codex), repeatable")
    commands.add_parser("prep-stop", description="End preparation measurement in this repository.")
    complete = commands.add_parser("complete")
    complete.add_argument("repo")
    complete.add_argument("card")
    args = parser.parse_args()
    path = meter_path(getattr(args, "repo", "."))
    if args.command == "prep-start":
        if args.checkpoint <= 0:
            parser.error("checkpoint must be a positive integer")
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
            save(path, dict(card=card, since=since, checkpoint=args.checkpoint,
                            sources=args.source, delivered={}))
            print(f"Preparation {card} started at {since}")
        elif args.command == "prep-stop" or (path.exists() and json.loads(path.read_text())["card"] == args.card):
            path.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        if sys.argv[1:2] == ["read-receipt"]:
            read_receipt(sys.argv[2], Path(sys.argv[3]))
        else:
            main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
