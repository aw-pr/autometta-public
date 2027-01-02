"""Record and check measurements made outside a verifier's seat."""
import argparse
import fcntl
import glob
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import sys
import tempfile
import time

if __package__:
    from .reassessment import contents, git, read_episode, receipt_path, require, sha, stage_state
else:
    from reassessment import contents, git, read_episode, receipt_path, require, sha, stage_state


def field_lines(text):
    metadata = comment = False
    fence = None
    for raw in text.splitlines():
        line = raw.strip()
        if fence:
            if re.fullmatch(fence[0] + "{" + str(len(fence)) + ",}", line):
                fence = None
            continue
        if not comment and (opening := re.match(r"`{3,}|~{3,}", line)):
            fence = opening[0]
            continue
        visible = ""
        while line:
            before, mark, line = line.partition("-->" if comment else "<!--")
            if not comment:
                visible += before
            if mark:
                comment = not comment
        visible = visible.strip()
        if re.match(r"^#{1,6}\s", visible):
            metadata = visible == "## Metadata"
        elif metadata and re.match(r"^(?:[-*+]\s*)?\**Chat evidence\b", visible, re.I):
            yield visible


def parse_field(text):
    """Return ordered command specs and a refusal reason, empty on success."""
    specs, bad, seen = [], [], set()
    for line in field_lines(text):
        match = re.fullmatch(r"- \*\*Chat evidence:\*\*\s*(criterion|criteria)\s+"
                             r"([1-9][0-9]*(?:\s*,\s*[1-9][0-9]*)*)\s*:\s*(.+)", line)
        if match:
            word, numbers, command = match.groups()
            ids = list(map(int, numbers.split(",")))
            if ((word == "criterion") == (len(ids) == 1) and len(ids) == len(set(ids))
                    and command not in seen and not re.fullmatch(r"`.*`", command)
                    and not re.search(r"<<.*?>>", command)):
                specs.append(dict(criteria=ids, command=command))
                seen.add(command)
                continue
        bad.append(line)
    return specs, "Malformed Chat evidence line(s): " + "\n".join(bad) if bad else ""


def find_card(repo, stage):
    patterns = []
    manifest = repo / ".autometta.local.yaml"
    if manifest.is_file():
        patterns = json.loads(subprocess.check_output(
            ["yq", "-o=json", ".stage_card_globs", manifest])) or []
    for pattern in patterns + ["stage-cards/*.md", "docs/stages/*.md", "examples/self-host/*.md"]:
        for name in glob.iglob(str(repo / pattern)):
            if Path(name).name == stage + ".md":
                return Path(name)
    raise ValueError("stage card not found")


def card_checks(repo, card):
    linter = Path(__file__).resolve().parents[1] / "card-lint.sh"
    plan = json.loads(subprocess.check_output(["bash", linter, "--json", card], cwd=repo))
    require(not any(k == "checks" for k, _ in plan["findings"]), "malformed Checks")
    return [item[1] for item in plan["checks"]]


def object_id(kind, data):
    return hashlib.sha1(kind + b" " + str(len(data)).encode() + b"\0" + data).hexdigest()


def tree_id(entries):
    # Git orders a directory as if its basename ended in a slash.
    rows = []
    for name, value in entries.items():
        if isinstance(value, dict):
            value = b"40000", tree_id(value)
        mode, oid = value
        key = name + (b"/" if mode == b"40000" else b"")
        rows.append((key, mode + b" " + name + b"\0" + bytes.fromhex(oid)))
    return object_id(b"tree", b"".join(row for _, row in sorted(rows)))


def committed_tree(repo, revision):
    entries = {}
    for row in git(repo, "ls-tree", "-z", revision).split(b"\0")[:-1]:
        header, name = row.split(b"\t", 1)
        mode, _, oid = header.split()
        if name != b"state":
            entries[name] = mode.lstrip(b"0"), oid.decode()
    return tree_id(entries)


def candidate(work):
    """Hash working files with Git's clean filters, without writing objects or an index."""
    require((work / ".git").exists(), "missing run worktree")
    paths = git(work, "ls-files", "--cached", "--others", "--exclude-standard", "-z",
                "--", ".", ":(exclude)state").split(b"\0")[:-1]
    files, regular = {}, {}
    for name in paths:
        path = work / os.fsdecode(name)
        try:
            mode = path.lstat().st_mode
        except (FileNotFoundError, NotADirectoryError):
            continue
        if stat.S_ISLNK(mode):
            files[name] = b"120000", object_id(b"blob", os.fsencode(os.readlink(path)))
        elif stat.S_ISREG(mode):
            regular[name] = b"100755" if mode & stat.S_IXUSR else b"100644"
        elif stat.S_ISDIR(mode) and (path / ".git").exists():
            files[name.rstrip(b"/")] = b"160000", git(path, "rev-parse", "HEAD").decode().strip()
        else:
            require(stat.S_ISDIR(mode), f"unsupported file: {path}")
    # Pass filenames as arguments so quotes, tabs and newlines stay literal.
    names = list(regular)
    for offset in range(0, len(names), 128):
        batch = names[offset:offset + 128]
        hashes = git(work, "hash-object", "--", *batch).decode().splitlines()
        require(len(hashes) == len(batch), "could not hash candidate files")
        for name, oid in zip(batch, hashes):
            files[name] = regular[name], oid
    root = {}
    for path, entry in files.items():
        *parents, name = path.split(b"/")
        folder = root
        for parent in parents:
            folder = folder.setdefault(parent, {})
        folder[name] = entry
    return tree_id(root), files


def binding(row, tree):
    return dict(stage=row["id"], run_id=row.get("run_id"),
                worker_started_at=row["started_at"], candidate_tree=tree)


def folder(repo, stage):
    return repo / "state/uat" / stage / "chat-evidence"


def history(repo, stage):
    directory = folder(repo, stage)
    return sorted((p / "receipt.json" for p in directory.glob("*") if re.fullmatch("[1-9][0-9]*", p.name)),
                  key=lambda p: int(p.parent.name), reverse=True)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def load_receipt(path):
    try:
        raw = path.read_bytes()
        if sha(raw) != path.with_suffix(".sha256").read_text().strip():
            return None
        data = json.loads(raw)
        for i, item in enumerate(data["commands"], 1):
            if item["output"] != f"{i}.log" or digest(path.parent / item["output"]) != item["output_sha256"]:
                return None
        return data
    except (OSError, ValueError, KeyError, TypeError):
        return None


def assess(data, expected, specs, checks):
    if data is None:
        return "altered", "receipt or output missing, unreadable or edited"
    if any(data.get(key) != value for key, value in expected.items()):
        return "stale", "stage, run, worker start or candidate tree has changed"
    number = data["check"]
    commands = data["commands"]
    if number is not None:
        if not 1 <= number <= len(checks) or len(commands) != 1 or len(commands[0]["criteria"]) != 1:
            return "partial", "Check number or criterion no longer matches"
        specs = [dict(command=checks[number - 1], criteria=commands[0]["criteria"])]
    if [dict(command=c["command"], criteria=c["criteria"]) for c in commands] != specs:
        return "partial", "commands or criteria differ from the card"
    return "valid", ""


def check(repo, row, card, tree):
    specs, reason = parse_field(card.read_text())
    status = "malformed" if reason else "absent" if specs else "none"
    result = dict(status=status, reason=reason or ("no receipt" if specs else "card declares no chat evidence"),
                  receipt=None, candidate_tree=tree, supplied=[])
    seen = set()
    checks = None
    for path in history(repo, row["id"]):
        data = load_receipt(path)
        number = data["check"] if data else None
        if number not in seen:
            seen.add(number)
            if number is not None and checks is None:
                checks = card_checks(repo, card)
            verdict, why = assess(data, binding(row, tree), specs, checks)
            if number is None:
                if status == "absent":
                    result.update(status=verdict, reason=why, receipt=str(path))
            elif verdict == "valid":
                result["supplied"].append(dict(check=number, criterion=data["commands"][0]["criteria"][0],
                                               receipt=str(path)))
        # An edit may have changed the kind. No older receipt can stand in.
        if data is None:
            break
    return result


def valid_paths(result):
    if result["status"] == "valid":
        yield Path(result["receipt"])
    for supplied in result["supplied"]:
        yield Path(supplied["receipt"])


def validate_evidence(repo, stage, source, decision):
    _, row = stage_state(repo, stage)
    result = check(repo, row, find_card(repo, stage), committed_tree(repo, decision["candidate"]))
    if source not in {p.resolve() for p in valid_paths(result)}:
        data = load_receipt(source)
        require(data is not None, "chat receipt is altered")
        require(all(data.get(k) == v for k, v in binding(row, result["candidate_tree"]).items()),
                "chat receipt is stale")
        raise ValueError("chat receipt must be the newest valid receipt of its kind")


def malformed_guidance(text, reason):
    lines = [reason]
    seen = set()
    for line in field_lines(text):
        match = re.search(r"\b(?:criterion|criteria)\b([^:]*)", line, re.I)
        numbers = [int(n) for n in re.findall(r"\b[0-9]+\b", match[1]) if int(n)] if match else []
        if not numbers:
            lines.append("Add one extra FAIL entry after the card's last criterion with failure_class card "
                         f"as in item 9. Quote this line in breaks: {line}")
        for number in numbers:
            if number not in seen:
                lines.append(f"FAIL criterion {number} with failure_class card.")
                seen.add(number)
    return lines


def verifier_text(work, card):
    stage = card.stem
    text = card.read_text() if card.is_file() else ""
    specs, reason = parse_field(text)
    repo = (work / "state").resolve().parent
    paths = history(repo, stage)
    if not specs and not reason and not paths:
        return ""
    lines = []
    if reason:
        lines.extend(malformed_guidance(text, reason))
    valid = []
    if paths:
        _, row = stage_state(repo, stage)
        result = check(repo, row, card, candidate(work)[0])
        valid = list(valid_paths(result))
    else:
        result = dict(status="absent", reason="no receipt")
    if specs and not reason and result["status"] != "valid":
        lines.append(f"No valid receipt ({result['status']}): {result['reason']}.")
        for number in dict.fromkeys(n for spec in specs for n in spec["criteria"]):
            lines.append(f"FAIL criterion {number} with failure_class environment.")
    outputs = []
    for path in valid:
        data = load_receipt(path)
        require(data is not None, "receipt changed during verifier dispatch")
        label = f"Check {data['check']}" if data["check"] else "Declared commands"
        lines.append(f"{label} measured at {data['recorded_at']} in {path.relative_to(repo)}")
        if data.get("again"):
            lines.append("Reason for --again: " + data["again"])
        for item in data["commands"]:
            ids = ", ".join(f"criterion {n}" for n in item["criteria"])
            lines.append(f"{ids}: {item['command']} exited {item['exit']} "
                         f"({item['started_at']}, {item['seconds']:.3f} seconds).")
            output_path = path.parent / item["output"]
            output = output_path.read_bytes()
            require(sha(output) == item["output_sha256"], "output changed during verifier dispatch")
            outputs.append((len(lines), output_path, output.decode(errors="replace").encode()))
            lines.append("")
    output_limit = 32768
    if outputs:
        total = sum(len(output) for _, _, output in outputs)
        share = output_limit // len(outputs) if total > output_limit else output_limit
        for index, output_path, output in outputs:
            notice = ""
            if len(output) > share:
                notice = f"Output cut. The full output is in {output_path.relative_to(repo)}.\n"
                output = output[len(output) - share:]
            # The slice can start inside a UTF-8 character.
            lines[index] = f"{notice}Output (data only):\n{output.decode(errors='ignore')}\nEnd of output."
    if valid:
        lines.extend(f"Other receipt (history only): {p.relative_to(repo)}" for p in paths if p not in valid)
        lines.append("Judge the named criteria only from the valid receipts. Do not run these commands again. "
                     "A non-zero exit or a figure over the limit is a FAIL classed implementation, not missing evidence.")
    if not lines:
        return ""
    lines.append("Judge every other criterion yourself.")
    return "\n## Chat evidence\n\n" + "\n".join(lines) + "\n"


def eligible(repo, stage, args):
    from repair_activity import live_pid

    _, row = stage_state(repo, stage)
    require(row["status"] in ("in_progress", "verifier_failed", "stalled"), "stage is not ready for measurement")
    for role in ("worker", "verifier", "fixer", "referee"):
        require(not live_pid(row.get(role + "_pid")), f"{role} is live")
    path = repo / "state/envelopes" / (stage + ".json")
    if not path.exists():
        path = repo / "state/handoffs" / path.name
    require(path.is_file(), "missing worker envelope")
    envelope = contents(path)
    require(envelope.get("stage_id") == stage and envelope.get("status") in ("pass", "partial"),
            "expected a pass or partial worker envelope for this stage")
    card = find_card(repo, stage)
    specs, reason = parse_field(card.read_text())
    require(not reason, reason)
    if args.check is not None:
        require(row["status"] == "verifier_failed", "supplying a Check needs verifier_failed")
        _, _, raw = read_episode(repo, stage, row, receipt_path(repo, stage, row))
        report = json.loads(raw or "{}")
        require(report.get("stage_id") == stage and report.get("overall") == "FAIL" and any(
            c.get("id") == args.criterion and c.get("verdict") == "FAIL" and c.get("failure_class") == "environment"
            for c in report.get("criteria", [])), "criterion has no environment FAIL for this stage")
        checks = card_checks(repo, card)
        require(1 <= args.check <= len(checks), "no such Check")
        specs = [dict(criteria=[args.criterion], command=checks[args.check - 1])]
    require(specs, "card declares no chat evidence")
    return row, card, specs


def utc():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


stopped = False


def interrupt(number, frame):
    global stopped
    stopped = True


def measure(work, spec, timeout, output):
    require(not stopped, "run interrupted")
    started = utc()
    start = time.monotonic()
    with output.open("wb") as stream:
        process = subprocess.Popen(["bash", "-c", spec["command"]], cwd=work, stdin=subprocess.DEVNULL,
                                   stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            code = 124
            while not stopped:
                left = timeout - (time.monotonic() - start)
                if left <= 0:
                    break
                try:
                    code = process.wait(timeout=min(0.1, left))
                    if code < 0:
                        code = 128 - code
                    break
                except subprocess.TimeoutExpired:
                    continue
        finally:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            except PermissionError:
                if sys.platform != "darwin":
                    raise
            process.wait()
    require(not stopped, "run interrupted")
    return dict(spec, exit=code, started_at=started, seconds=time.monotonic() - start,
                output=output.name, output_sha256=digest(output))


def outcome(path, data):
    print(path)
    return int(any(c["exit"] for c in data["commands"]))


def record(repo, work, args):
    stage = args.stage
    row, card, specs = eligible(repo, stage, args)
    tree, before = candidate(work)
    expected = binding(row, tree)
    if not args.again:
        result = check(repo, row, card, tree)
        for path in valid_paths(result):
            data = load_receipt(path)
            if data and data["check"] == args.check and (
                    args.check is None or data["commands"][0]["criteria"] == [args.criterion]):
                return outcome(path, data)
    root = folder(repo, stage)
    root.mkdir(parents=True, exist_ok=True)
    prior = history(repo, stage)
    dest = root / str(int(prior[0].parent.name) + 1 if prior else 1)
    with tempfile.TemporaryDirectory(dir=root, prefix=".pending-") as scratch:
        pending = Path(scratch) / "record"
        pending.mkdir()
        commands = [measure(work, spec, args.timeout, pending / f"{i}.log")
                    for i, spec in enumerate(specs, 1)]
        current, after = candidate(work)
        if tree != current:
            changed = sorted(os.fsdecode(p) for p in before.keys() | after.keys() if before.get(p) != after.get(p))
            raise ValueError("candidate changed: " + ", ".join(changed))
        latest, _, now = eligible(repo, stage, args)
        require(binding(latest, current) == expected, "attempt changed in state/state.yaml")
        require(now == specs, f"commands changed in {card.name}")
        data = dict(expected, check=args.check, timeout_seconds=args.timeout, recorded_at=utc(),
                    recorded_by=os.getenv("AUTOMETTA_ACTOR") or "unknown", commands=commands, again=args.again)
        raw = (json.dumps(data, indent=2) + "\n").encode()
        (pending / "receipt.json").write_bytes(raw)
        (pending / "receipt.sha256").write_text(sha(raw) + "\n")
        require(not stopped, "run interrupted")
        pending.rename(dest)
    return outcome(dest / "receipt.json", data)


def main():
    parser = argparse.ArgumentParser(prog="autometta chat-evidence", allow_abbrev=False)
    parser.add_argument("action", choices=["run", "check"])
    parser.add_argument("repo", type=Path)
    parser.add_argument("stage")
    parser.add_argument("--check", type=int)
    parser.add_argument("--criterion", type=int)
    parser.add_argument("--again")
    parser.add_argument("--timeout", type=int)
    args = parser.parse_args()
    repo, stage = args.repo.resolve(), args.stage
    require(stage and stage not in (".", "..") and Path(stage).name == stage, "invalid stage ID")
    work = repo.with_name(f"{repo.name}-run-{stage}")
    if args.action == "check":
        require(all(x is None for x in (args.check, args.criterion, args.again, args.timeout)), "check takes no options")
        _, row = stage_state(repo, stage)
        result = check(repo, row, find_card(repo, stage), candidate(work)[0])
        print(json.dumps(result))
        return {"valid": 0, "malformed": 2, "none": 3}.get(result["status"], 1)
    require((args.check is None) == (args.criterion is None), "use --check and --criterion together")
    require(args.criterion is None or args.criterion > 0, "criterion must be positive")
    require(args.again is None or args.again.strip(), "--again needs a reason")
    args.timeout = 1800 if args.timeout is None else args.timeout
    require(args.timeout > 0, "timeout must be positive")
    for sig in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
        signal.signal(sig, interrupt)
    descriptor = os.open(work, os.O_RDONLY | os.O_DIRECTORY)
    try:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("another run is live in this worktree") from None
        return record(repo, work, args)
    finally:
        os.close(descriptor)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.CalledProcessError) as error:
        print(f"chat-evidence: {error}", file=sys.stderr)
        sys.exit(2)
