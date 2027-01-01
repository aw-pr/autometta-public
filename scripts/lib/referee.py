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

from leak_guard import commit_card, commit_log
from reassessment import (check_preserved, contents, episode, field, git, receipt_path,
                          require, sha, stage_state)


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


def proposal_text(data, ruling):
    amendment = data["amendment"]
    proposal = ["PROPOSED-AMENDMENT", "", "Criterion: " + amendment["criterion"],
                "Reads now: " + amendment["reads_now"], "Proposed reading: " + amendment["reads_after"],
                "Reason: " + data["reason"], "Ruling: " + ruling]
    return "\n".join(" ".join(line.splitlines()) for line in proposal)


APPROVAL_LINES = {"at": "Approved by the operator: ", "by": "Recorded by: ",
                  "note": "Operator's words: ", "ruling_sha256": "Ruling SHA-256: "}


def ruling_section(data, old, new, path, approval=None):
    def line(value):
        return " ".join(value.splitlines())
    lines = ["## Referee ruling", "", f"Round {data['round']} ({data['kind']}).",
             "Criteria: " + ", ".join(map(line, data["criteria"])), "Reason: " + line(data["reason"]),
             f"Previous digest: {old}", f"Current digest: {new}", f"Ruling: {path}"]
    if data["kind"] == "amend":
        amendment = data["amendment"]
        lines += ["Criterion: " + line(amendment["criterion"]), "Reads now: " + line(amendment["reads_now"]),
                  "Reads after: " + line(amendment["reads_after"])]
        if approval is None:
            lines.append("The referee decided this reading and flagged it for the operator.")
        else:
            lines.extend(label + approval[key] for key, label in APPROVAL_LINES.items())
    return "\n".join(lines)


def parked_card(repo, card, dispatch, data, ruling, ruling_sha):
    rel = str(card.relative_to(repo))
    raw = card.read_bytes()
    require(not git(repo, "--literal-pathspecs", "status", "--porcelain", "--", rel)
            and git(repo, "show", "HEAD:" + rel) == raw, "primary card is dirty")
    proposal = ("\n" + proposal_text(data, ruling) + "\n").encode()
    approval = None
    if not raw.endswith(proposal):
        # Only a complete, committed approval can resume an interrupted write.
        tail = raw.decode().splitlines()[-len(APPROVAL_LINES):]
        approval = {key: line.removeprefix(label) for (key, label), line in zip(APPROVAL_LINES.items(), tail)}
        require(approval.keys() == APPROVAL_LINES.keys() and all(v.strip() for v in approval.values())
                and approval["ruling_sha256"] == ruling_sha
                and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", approval["at"]),
                "missing or invalid approval on the card")
        dt.datetime.strptime(approval["at"], "%Y-%m-%dT%H:%M:%SZ")
        old = field(raw.decode(), "Assertions digest")
        section = ("\n" + ruling_section(data, old, old, ruling, approval) + "\n").encode()
        require(raw.endswith(section), "card differs from the approved referee ruling")
        raw = raw[:-len(section)]
    require(raw.endswith(proposal) and sha(raw[:-len(proposal)]) == dispatch["referee_snapshot"]["primary_card"],
            "card differs from the referee snapshot and proposal")
    return raw[:-len(proposal)].decode(), approval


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


def commit_files(undo, root, changes, message, trailers, author, *, primary_head=None, run_log=None):
    paths = [str(path.relative_to(root)) for path in changes]
    if primary_head:
        before, branch = primary_head.splitlines()
    else:
        before, branch = git(root, "rev-parse", "HEAD").decode().strip(), "HEAD"
    git(root, "--literal-pathspecs", "ls-files", "--error-unmatch", "--", *paths)
    require(not git(root, "--literal-pathspecs", "status", "--porcelain", "--", *paths),
            "refusing to commit paths with existing changes")
    if primary_head:
        card, = changes
        undo.callback(replace_bytes, card, card.read_bytes())
        replace_bytes(card, changes[card])
        after = commit_card(root, card, primary_head, author, message, trailers)
        undo.callback(git, root, "--literal-pathspecs", "restore", "--source=" + before,
                      "--staged", "--", *paths)
    else:
        undo.callback(git, root, "--literal-pathspecs", "restore", "--source=" + before,
                      "--staged", "--worktree", "--", *paths)
        for path, data in changes.items():
            replace_bytes(path, data)
        subprocess.run(["git", "--literal-pathspecs", "commit", "--only", "--author=" + author,
                        "-m", message, "-m", trailers, "--", *paths], cwd=root, check=True,
                       stdout=run_log, stderr=run_log)
        after = git(root, "rev-parse", "HEAD").decode().strip()
    undo.callback(git, root, "update-ref", branch, before, after)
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


def check_ruling(stage, row, plan, data):
    validate_ruling(data)
    for key, expected in dict(stage_id=stage, round=row["referee_round"], referee_identity=row["referee_identity"],
                              candidate=row["referee_candidate"], verdict_sha256=row["referee_verdict_sha256"]).items():
        require(data[key] == expected, "ruling differs from dispatch: " + key)
    require(row["status"] == "verifier_failed" and plan["episode"]["preserved"] == data["candidate"] and
            plan["episode"]["report_sha256"] == data["verdict_sha256"], "failure episode changed")


def publish_decision(undo, repo, folder, plan, data, candidate, old, new, *, approval=None, resume=False):
    relative = folder.relative_to(repo)
    ruling = str(relative / "ruling.json")
    kind = data["kind"]
    reference = dict(round=data["round"], kind=kind, ruling=ruling, old_digest=old, new_digest=new)
    if kind == "amend":
        reference["reads_after"] = data["amendment"]["reads_after"]
    if approval:
        reference["approval"] = approval
    plan.update(route="oracle" if "test_file" in data else "evidence", candidate=candidate, diagnosis=data["reason"],
                evidence=str(relative / "evidence.md"), referee=reference, **data.get("proofs", {}))
    for name, material in (("evidence.md", data["evidence"]), ("decision.json", json.dumps(plan, indent=2))):
        output = plain_path(folder, name)
        raw = (material + "\n").encode()
        if os.path.lexists(output):
            require(resume and output.is_file(), "controller output already exists: " + name)
            if name == "decision.json":
                # Informational plan fields such as attempts left can change between calls.
                prior = contents(output)
                keys = ("episode", "route", "candidate", "diagnosis", "evidence", "referee", *data.get("proofs", {}))
                require(all(prior[key] == plan[key] for key in keys), "interrupted decision differs")
            else:
                require(output.read_bytes() == raw, "interrupted evidence differs")
            continue
        replace_bytes(output, raw)
        undo.callback(output.unlink, missing_ok=True)
    if kind != "reverify":
        flags = plain_path(repo, "state/referee-flags.jsonl")
        flag = dict(at=dt.datetime.now(dt.timezone.utc).isoformat(), stage_id=data["stage_id"], round=data["round"],
                    kind=kind, criteria=data["criteria"], old_digest=old, new_digest=new, meaning_changed=kind == "amend",
                    candidate=candidate, ruling=ruling)
        if approval:
            flag["approval"] = approval
        previous = flags.read_bytes() if flags.exists() else b""
        require(not previous or previous.endswith(b"\n"), "hand-back list ends with an incomplete record")
        replace_bytes(flags, previous + (json.dumps(flag) + "\n").encode())
    return relative / "decision.json"


def parked_ruling(repo, stage, row, number):
    require(number == row.get("referee_round") and row.get("referee_pid") is None,
            "expected the current collected referee round")
    require(row.get("referee_authority") == "park", "no parked amendment")
    folder = round_path(repo, stage, number)
    path = plain_path(folder, "ruling.json")
    require(path.is_file(), "no parked amendment")
    raw = path.read_bytes()
    data = json.loads(raw)
    require(isinstance(data, dict) and data.get("kind") == "amend", "no parked amendment")
    require("test_file" not in data, "replacement tests require the oracle procedure")
    return path, data, sha(raw)


def approve_amendment(repo, stage, card, state, row, plan, number, note, author, trailers):
    path, data, ruling_sha = parked_ruling(repo, stage, row, number)
    folder = path.parent
    card = plain_path(repo, card.relative_to(repo))
    record, flags = checked_dispatch(repo, stage, card, state, row, collected=True)
    require(not flags, "referee round already flagged")
    require((row.get("fix_loop") or {}).get("state") != "open", "fix loop is open")
    check_idle(repo, stage, row)
    check_ruling(stage, row, plan, data)
    check_preserved(repo, stage, row, plan["episode"], data["candidate"])
    if row.get("reassessment"):
        pin = "refs/autometta/reassessments/" + stage + "/" + Path(row["reassessment"]["archive"]).name
        require(git(repo, "rev-parse", pin).decode().strip() == data["candidate"], "reassessment ref changed")
    head = primary_head(repo, row)
    ruling = str(path.relative_to(repo))
    original, approval = parked_card(repo, card, record["stage"], data, ruling, ruling_sha)
    old = field(original, "Assertions digest")
    resume = approval is not None
    note = " ".join(note.splitlines())
    require(note.strip() and len(author.splitlines()) == 1, "invalid approval note or author")
    if resume:
        require(approval["note"] == note, "a different approval is already on the card")
    else:
        for name in ("decision.json", "evidence.md"):
            require(not os.path.lexists(folder / name), "controller output already exists: " + name)
        approval = dict(at=dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                        by=author, note=note, ruling_sha256=ruling_sha)
    with ExitStack() as undo:
        if not resume:
            section = ruling_section(data, old, old, ruling, approval)
            updated = card.read_bytes() + ("\n" + section + "\n").encode()
            commit_files(undo, repo, {card: updated}, f"{stage}: approve amendment for referee round {number}",
                         trailers, author, primary_head=head)
        decision = publish_decision(undo, repo, folder, plan, data, data["candidate"], old, old,
                                    approval=approval, resume=resume)
        undo.pop_all()
    return repo / decision


def primary_head(repo, row):
    head = git(repo, "rev-parse", "HEAD", "--symbolic-full-name", "HEAD").decode().strip()
    require(head.splitlines()[-1] == "refs/heads/" + row["base_branch"], "primary checkout left the base branch")
    return head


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
    check_ruling(stage, row, plan, data)
    kind = data["kind"]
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

    if kind != "reverify":
        head = primary_head(repo, row)
    if kind == "amend" and dispatch["referee_authority"] == "park":
        return dict(result, proposal=proposal_text(data, ruling))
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
    with ExitStack() as undo:
        if kind != "reverify":
            updated = changed_card(card, data, old, new, ruling)
            message = f"{stage}: referee round {number} ({kind})"
            trailers = "Autometta-Referee: " + data["referee_identity"]
            if change:
                trailers += f"\nAutometta-Contract-Amended: {old} {new}"
                with commit_log(repo, stage) as log:
                    candidate = commit_files(undo, work, {test: replacement.read_bytes(), run_card: updated},
                                             message, trailers, data["referee_identity"], run_log=log)
            commit_files(undo, repo, {card: updated}, message, trailers, data["referee_identity"],
                         primary_head=head)
        decision = publish_decision(undo, repo, folder, plan, data, candidate, old, new)
        if kind != "reverify":
            result.update(flagged=True, new_digest=new)
        undo.pop_all()
    return dict(result, next="reassess", decision=str(decision))


def parse_time(value):
    parsed = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=dt.timezone.utc)


def main():
    command, root, *args = sys.argv[1:]
    repo = Path(root).resolve()

    def primary_card(path):
        # Resolve the checkout alias without following links inside the checkout.
        if Path(path).is_relative_to(repo):
            return Path(path)
        return repo / Path(path).relative_to(root)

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
    if command == "parked-candidate":
        stage, number = args
        _, row = stage_state(repo, stage)
        parked_ruling(repo, stage, row, int(number))
        print(row["referee_candidate"])
        return
    if command == "approve-amendment":
        stage, card, number, note, author, trailers = args
        state, row = stage_state(repo, stage)
        print(approve_amendment(repo, stage, primary_card(card), state, row, json.load(sys.stdin),
                                int(number), note, author, trailers))
        return
    stage, work, card, extra = args
    state, row = stage_state(repo, stage)
    if command == "prepare":
        result = prepare(repo, stage, Path(work), primary_card(card), Path(extra), state, row)
    else:
        result = apply(repo, stage, Path(work), primary_card(card), state, row, json.load(sys.stdin), extra)
    print(json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, TypeError, KeyError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
