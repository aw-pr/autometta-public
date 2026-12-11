"""Validate and apply an episode-bound referee ruling under the controller's lock."""
from contextlib import ExitStack
import datetime as dt
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from reassessment import contents, episode, field, git, receipt_path, require, sha, stage_state


SCRIPTS = Path(__file__).resolve().parents[1]
SCHEMA = SCRIPTS.parent / "schemas/referee-ruling.json"


def validate_value(value, spec, definitions, name):
    if "$ref" in spec:
        spec = definitions[spec["$ref"].split("/")[-1]]
    kind = spec["type"]
    if kind == "object":
        require(isinstance(value, dict) and set(value) == set(spec["required"]), "invalid fields in " + name)
        for key, item in value.items():
            validate_value(item, spec["properties"][key], definitions, name + "." + key)
    elif kind == "array":
        require(isinstance(value, list) and len(value) >= spec["minItems"], "empty or invalid " + name)
        for item in value:
            validate_value(item, spec["items"], definitions, name)
    elif kind == "string":
        require(isinstance(value, str) and value.strip() and len(value) <= spec["maxLength"], "invalid " + name)
        require("pattern" not in spec or re.fullmatch(spec["pattern"], value), "invalid " + name)
    elif kind == "integer":
        require(type(value) is int and value >= spec["minimum"], "invalid " + name)
    elif kind == "boolean":
        require(type(value) is bool, "invalid " + name)
    else:
        raise ValueError("unsupported referee schema type " + kind)


def validate_ruling(data):
    schema = contents(SCHEMA)
    require(isinstance(data, dict), "expected a ruling object")
    rule = next((v for v in schema["oneOf"] if v["properties"]["kind"]["const"] == data.get("kind")), None)
    require(rule, "unknown ruling kind")
    required = set(schema["required"] + rule["required"])
    allowed = {k for k in schema["properties"] if rule["properties"].get(k) is not False}
    require(required <= data.keys() <= allowed, "invalid fields for " + data["kind"])
    for key, deps in schema["dependentRequired"].items():
        require(key not in data or all(d in data for d in deps), "missing companion field for " + key)
    for key, value in data.items():
        spec = rule["properties"]["proofs"] if key == "proofs" else schema["properties"][key]
        validate_value(value, spec, schema["$defs"], key)


def plain_path(root, relative):
    path = root / relative
    require(not Path(relative).is_absolute() and path.resolve() == path and path.is_relative_to(root),
            "unsafe path " + str(relative))
    return path


def round_path(repo, stage, number):
    require(type(number) is int and number >= 1, "invalid referee round")
    return plain_path(repo, f"state/uat/{stage}/referee/{number}")


def dispatch_path(repo, stage, number):
    folder = round_path(repo, stage, number)
    return plain_path(folder.parent, folder.name + ".dispatch.json")


def card_authority(repo, base, card):
    original = git(repo, "show", f"{base}:{card.relative_to(repo)}").decode()
    return field(original, "Amendment authority") or "decide-and-flag"


def effective_authority(card, run):
    require(all(value in ("park", "decide-and-flag") for value in (card, run)),
            "invalid amendment authority")
    return "park" if "park" in (card, run) else "decide-and-flag"


def flag_lines(repo):
    path = plain_path(repo, "state/referee-flags.jsonl")
    if not path.exists():
        return []
    with path.open("rb") as flags:
        lines = flags.readlines()
    require(not lines or lines[-1].endswith(b"\n"), "incomplete hand-back flag")
    return lines


def read_dispatch(repo, stage, row):
    path = dispatch_path(repo, stage, row["referee_round"])
    raw = path.read_bytes()
    require(sha(raw) == row.get("referee_dispatch_sha256"), "referee dispatch record digest mismatch")
    record = json.loads(raw)
    require(record["stage_id"] == stage, "referee dispatch belongs to another stage")
    return record


def checked_dispatch(repo, stage, card, state, row, *, collected=False):
    record = read_dispatch(repo, stage, row)
    require(record["dispatch_base_tip"] == row["dispatch_base_tip"], "referee dispatch base changed")
    require(record["card_authority"] == card_authority(repo, record["dispatch_base_tip"], card),
            "committed card authority differs from referee dispatch")
    require(record["run_authority"] == state.get("amendment_authority", "decide-and-flag"),
            "run amendment authority changed")
    require(record["stage"]["referee_authority"] == effective_authority(record["card_authority"], record["run_authority"]),
            "referee authority differs from the card and run")
    require(record["fixer_step_up"] == row.get("fixer_step_up"), "fixer step-up changed")
    for key, value in record["stage"].items():
        expected = None if collected and key == "referee_pid" else value
        require(row.get(key) == expected, "referee dispatch changed: " + key)
    lines = flag_lines(repo)
    count = record["flag_lines"]
    require(len(lines) >= count and sha(b"".join(lines[:count])) == record["flags_sha256"],
            "existing hand-back flags changed")
    stage_flags = [flag for flag in map(json.loads, lines[count:]) if flag["stage_id"] == stage]
    require(collected or not stage_flags, "unexpected hand-back flag for this stage")
    return record, stage_flags


def inputs(repo, work, rel):
    card = plain_path(repo, rel)
    run_card = plain_path(work, rel)
    test_name = field(card.read_text(), "Test file")
    if re.fullmatch(r"None(?:\s*\([^\n]*\)|\s*[:\-].*)?\.?", test_name, re.I):
        test_name = ""
    test = plain_path(work, test_name) if test_name else None
    if test:
        require(test.is_file() and test != run_card and test.relative_to(work).parts[0] not in (".git", "state"),
                "invalid contract test path")
    return card, run_card, test


def snapshot(card, run_card, test):
    return dict(primary_card=sha(card.read_bytes()), run_card=sha(run_card.read_bytes()),
                test=sha(test.read_bytes()) if test else None)


def check_idle(repo, stage, row):
    pids = [row.get(role + "_pid") for role in ("worker", "verifier", "fixer")]
    for path in (repo / "state/active-agents").glob("*.json"):
        agent = contents(path)
        if agent.get("stage_id") == stage or Path(agent.get("card_path") or "").stem == stage:
            pids.append(agent["pid"])
    for pid in filter(None, pids):
        require(type(pid) is int and pid > 0, "invalid recorded PID")
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            continue
        raise ValueError(f"live stage process {pid}")


def prepare(repo, stage, work, card, verdict, state, row):
    require(row["status"] == "verifier_failed", "stage must be verifier_failed")
    check_idle(repo, stage, row)
    report = contents(verdict)
    require(report.get("stage_id") == stage and report.get("overall") == "FAIL", "expected a matching FAIL")
    rel = card.relative_to(repo)
    base = row["dispatch_base_tip"]
    binding = episode(repo, stage, row, receipt_path(repo, stage, row))
    candidate = binding["preserved"]
    require(re.fullmatch("[a-f0-9]{40}", candidate or ""), "missing preserved commit")
    require(re.fullmatch("[a-f0-9]{40}", base or ""), "invalid dispatch base")
    git(repo, "merge-base", "--is-ancestor", base, candidate)
    if not row.get("reassessment"):
        require(row.get("wip_branch") and git(repo, "rev-parse", "refs/heads/" + row["wip_branch"]).decode().strip() == candidate,
                "preservation ref differs from candidate")
    require(git(work, "rev-parse", "HEAD").decode().strip() == candidate, "candidate differs from worktree")
    digest = sha(verdict.read_bytes())
    require(binding["report_sha256"] == digest, "verdict differs from the current FAIL")
    card_policy = card_authority(repo, base, card)
    run_policy = state.get("amendment_authority", "decide-and-flag")
    number = row.get("referee_round", 0) + 1
    require(not round_path(repo, stage, number).exists(), "round directory already exists")
    require(not dispatch_path(repo, stage, number).exists(), "dispatch record already exists")
    require(not git(repo, "status", "--porcelain", "--", str(rel)), "primary card has uncommitted changes")
    fields = dict(referee_round=number, referee_candidate=candidate, referee_verdict_sha256=digest,
                  referee_authority=effective_authority(card_policy, run_policy),
                  referee_snapshot=snapshot(*inputs(repo, work, rel)))
    flags = flag_lines(repo)
    return dict(stage_id=stage, dispatch_base_tip=base, card_authority=card_policy, run_authority=run_policy,
                stage=fields, fixer_step_up=row.get("fixer_step_up"),
                flag_lines=len(flags), flags_sha256=sha(b"".join(flags)))


def digest(path):
    return subprocess.check_output([SCRIPTS / "check-contract-test-gate.sh", "print", path], text=True).strip()


def ruling_section(data, old, new, path):
    def line(value):
        return " ".join(value.splitlines())
    lines = ["## Referee ruling", "", f"Round {data['round']} ({data['kind']}).",
             "Criteria: " + ", ".join(map(line, data["criteria"])), "Reason: " + line(data["reason"]),
             f"Previous digest: {old}", f"Current digest: {new}", f"Ruling: {path}"]
    if data["kind"] == "amend":
        amendment = data["amendment"]
        lines += ["Criterion: " + line(amendment["criterion"]), "Reads now: " + line(amendment["reads_now"]),
                  "Reads after: " + line(amendment["reads_after"]), "The referee decided this reading and flagged it for the operator."]
    return "\n".join(lines)


def replace_bytes(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        tmp = Path(out.name)
        try:
            out.write(data)
            out.flush()
            if path.exists():
                tmp.chmod(path.stat().st_mode & 0o777)
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def tightened(old, new):
    # Compare inside the markers so an earlier assertion copied into setup
    # outside the frozen block cannot satisfy this check.
    begin, end = (b"AUTOMETTA-CONTRACT-" + s for s in (b"BEGIN", b"END"))

    def lines(blob):
        all_lines = blob.splitlines(keepends=True)
        first, = (i for i, line in enumerate(all_lines) if begin in line)
        last, = (i for i, line in enumerate(all_lines) if end in line)
        require(first < last, "invalid frozen block")
        return all_lines[:first], all_lines[first:last + 1], all_lines[last + 1:]

    prefix, frozen, suffix = lines(old)
    new_prefix, new_frozen, new_suffix = lines(new)
    require(prefix == new_prefix and suffix == new_suffix, "tightening changed lines outside the frozen block")
    remaining = iter(new_frozen)
    return all(any(line == old_line for line in remaining) for old_line in frozen)


def commit_files(undo, root, changes, message, trailers, author):
    paths = [str(path.relative_to(root)) for path in changes]
    before = git(root, "rev-parse", "HEAD").decode().strip()
    git(root, "--literal-pathspecs", "ls-files", "--error-unmatch", "--", *paths)
    require(not git(root, "--literal-pathspecs", "status", "--porcelain", "--", *paths),
            "refusing to commit paths with existing changes")
    undo.callback(git, root, "--literal-pathspecs", "restore", "--source=" + before,
                  "--staged", "--worktree", "--", *paths)
    for path, data in changes.items():
        replace_bytes(path, data)
    git(root, "--literal-pathspecs", "commit", "--only", "--author=" + author,
        "-m", message, "-m", trailers, "--", *paths)
    after = git(root, "rev-parse", "HEAD").decode().strip()
    undo.callback(git, root, "update-ref", "HEAD", before, after)
    return after


def changed_card(card, data, old, new, ruling):
    original = card.read_bytes().decode()
    if "test_file" in data:
        pattern = r"^(- \*\*Assertions digest:\*\* `?)" + re.escape(old) + r"(`?)(?=\r?$)"
        original, count = re.subn(pattern, lambda m: m[1] + new + m[2], original, flags=re.M)
        require(count == 1, "expected exactly one digest line")
    newline = "\r\n" if "\r\n" in original else "\n"
    separator = newline if original.endswith(newline) else newline * 2
    section = ruling_section(data, old, new, ruling).replace("\n", newline)
    return (original + separator + section + newline).encode()


def apply(repo, stage, work, card, state, row, plan, stepped_identity):
    number = row["referee_round"]
    folder = round_path(repo, stage, number)
    rel_folder = folder.relative_to(repo)
    path = plain_path(folder, "ruling.json")
    if not path.exists():
        ruling = str(path.relative_to(repo))
        return dict(stage_id=stage, round=number, status="failed", next="park", kind=None,
                    reason="referee exited without " + ruling, ruling=ruling, decision=None,
                    brief=None, fixer_identity=None, flagged=False, old_digest=None, new_digest=None)
    record, _ = checked_dispatch(repo, stage, card, state, row)
    dispatch = record["stage"]
    require(path.is_file(), "ruling must be a regular file")
    data = contents(path)
    validate_ruling(data)
    kind = data["kind"]
    for key, expected in dict(stage_id=stage, round=number, referee_identity=row["referee_identity"],
                              candidate=row["referee_candidate"], verdict_sha256=row["referee_verdict_sha256"]).items():
        require(data[key] == expected, "ruling differs from dispatch: " + key)
    require(row["status"] == "verifier_failed" and plan["episode"]["preserved"] == data["candidate"] and
            plan["episode"]["report_sha256"] == data["verdict_sha256"], "failure episode changed")
    rel = card.relative_to(repo)
    card, run_card, test = inputs(repo, work, rel)
    require(snapshot(card, run_card, test) == row["referee_snapshot"], "card or test changed during dispatch")
    require(not git(repo, "status", "--porcelain", "--", str(rel)), "primary card is dirty")
    old = field(card.read_text(), "Assertions digest")
    new = old
    ruling = str(path.relative_to(repo))
    identity = (row.get("fixer_step_up") or {}).get("to") or field(card.read_text(), "Fixer") or field(card.read_text(), "Worker")
    result = dict(stage_id=stage, round=number, status="ruled", next="park", kind=kind, reason=data["reason"],
                  decision=None, brief=None, fixer_identity=identity, flagged=False, ruling=ruling,
                  old_digest=old, new_digest=new)
    # The process may leave proof artefacts. Controller outputs are reserved.
    for name in ("decision.json", "evidence.md", "brief.md"):
        require(not os.path.lexists(folder / name), "controller output already exists: " + name)
    if kind == "park":
        return dict(result, park=data["park"])
    if kind == "rebrief":
        if data.get("step_up"):
            require(not row.get("fixer_step_up") and stepped_identity, "fixer has already stepped up or has no higher rung")
            result.update(step_up={"from": identity, "to": stepped_identity, "round": number}, fixer_identity=stepped_identity)
        (folder / "brief.md").write_text(data["brief"] + "\n")
        return dict(result, next="fix", brief=str(rel_folder / "brief.md"))

    flags = plain_path(repo, "state/referee-flags.jsonl")
    if kind != "reverify":
        require(git(repo, "symbolic-ref", "--short", "HEAD").decode().strip() == row["base_branch"],
                "primary checkout left the base branch")
    if kind == "amend" and dispatch["referee_authority"] == "park":
        amendment = data["amendment"]
        proposal = ["PROPOSED-AMENDMENT", "", "Criterion: " + amendment["criterion"],
                    "Reads now: " + amendment["reads_now"], "Proposed reading: " + amendment["reads_after"],
                    "Reason: " + data["reason"], "Ruling: " + ruling]
        return dict(result, proposal="\n".join(" ".join(line.splitlines()) for line in proposal))
    require(kind != "amend" or dispatch["referee_authority"] == "decide-and-flag", "amendment authority missing")
    candidate = data["candidate"]
    change = "test_file" in data
    if change:
        replacement = plain_path(folder, data["test_file"])
        require(replacement.is_file() and replacement != path and test and old == digest(test), "invalid replacement or old digest")
        new = digest(replacement)
        require(new != old, "replacement leaves assertions digest unchanged")
        if kind == "tighten":
            require(tightened(test.read_bytes(), replacement.read_bytes()), "tightening removed a frozen line")
    reference = dict(round=number, kind=kind, ruling=ruling, old_digest=old, new_digest=new)
    if kind == "amend":
        reference["reads_after"] = data["amendment"]["reads_after"]
    decision = rel_folder / "decision.json"
    evidence = rel_folder / "evidence.md"
    with ExitStack() as undo:
        if kind != "reverify":
            updated = changed_card(card, data, old, new, ruling)
            message = f"{stage}: referee round {number} ({kind})"
            trailers = "Autometta-Referee: " + data["referee_identity"]
            if change:
                trailers += f"\nAutometta-Contract-Amended: {old} {new}"
                candidate = commit_files(undo, work, {test: replacement.read_bytes(), run_card: updated},
                                         message, trailers, data["referee_identity"])
            commit_files(undo, repo, {card: updated}, message, trailers, data["referee_identity"])
        plan.update(route="oracle" if change else "evidence", candidate=candidate, diagnosis=data["reason"],
                    evidence=str(evidence), referee=reference, **data.get("proofs", {}))
        for relative, material in ((evidence, data["evidence"]), (decision, json.dumps(plan, indent=2))):
            output = repo / relative
            replace_bytes(output, (material + "\n").encode())
            undo.callback(output.unlink, missing_ok=True)
        if kind != "reverify":
            flag = dict(at=dt.datetime.now(dt.timezone.utc).isoformat(), stage_id=stage, round=number, kind=kind,
                        criteria=data["criteria"], old_digest=old, new_digest=new, meaning_changed=kind == "amend",
                        candidate=candidate, ruling=ruling)
            previous = flags.read_bytes() if flags.exists() else b""
            require(not previous or previous.endswith(b"\n"), "hand-back list ends with an incomplete record")
            replace_bytes(flags, previous + (json.dumps(flag) + "\n").encode())
            result.update(flagged=True, new_digest=new)
        undo.pop_all()
    return dict(result, next="reassess", decision=str(decision))


def parse_time(value):
    parsed = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=dt.timezone.utc)


def main():
    command, root, *args = sys.argv[1:]
    repo = Path(root).resolve()
    if command == "dispatch-fields":
        print(json.dumps(read_dispatch(repo, args[0], json.load(sys.stdin))["stage"]))
        return
    if command == "record":
        record = json.load(sys.stdin)
        fields = record["stage"]
        path = dispatch_path(repo, record["stage_id"], fields["referee_round"])
        raw = (json.dumps(record, indent=2) + "\n").encode()
        if not args:
            with path.open("xb") as stream:
                stream.write(raw)
            return
        # The PID becomes known once the spawn returns. Preserve an altered
        # record so collection can account for the dispatch and refuse it.
        fields["referee_pid"] = int(args[0])
        final = (json.dumps(record, indent=2) + "\n").encode()
        if path.is_file() and path.read_bytes() == raw:
            replace_bytes(path, final)
        print(json.dumps(dict(fields, referee_dispatch_sha256=sha(final))))
        return
    if command == "flags":
        since = parse_time(args[0]) if args else None
        flags = repo / "state/referee-flags.jsonl"
        if flags.exists():
            with flags.open() as stream:
                for line in stream:
                    if since is None or parse_time(json.loads(line)["at"]) >= since:
                        print(line, end="")
        return
    stage, work, card, extra = args
    state, row = stage_state(repo, stage)
    if command == "prepare":
        result = prepare(repo, stage, Path(work), Path(card), Path(extra), state, row)
    else:
        result = apply(repo, stage, Path(work), Path(card), state, row, json.load(sys.stdin), extra)
    print(json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, TypeError, KeyError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
