"""Inspect a failed verification episode and bind its reassessment to the evidence."""
import datetime as dt
from decimal import Decimal, localcontext
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

# Total implementation attempts, counting the first, when a card omits the ceiling.
RECOVERY_ATTEMPTS_DEFAULT = 10


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(root, *args):
    return subprocess.check_output(["git", "-C", root, *args])


def contents(path):
    return json.loads(path.read_bytes())


def failure_details(criterion):
    return {field: criterion.get(field, "unclassified")
            for field in ("failure_class", "defect_class", "breaks")}


def stage_state(repo, stage):
    state = json.loads(subprocess.check_output(["yq", "-o=json", ".", repo / "state/state.yaml"]))
    rows = [r for r in state["stages"] if r["id"] == stage]
    require(len(rows) == 1, "stage absent or not unique")
    return state, rows[0]


def receipt_path(repo, stage, row):
    # blocked_at was added after the first deployed version of the loop.
    fields = [stage, row.get("run_id"), row.get("started_at"), row.get("blocked_at"),
              row.get("verifier_started_at"), row.get("verifier_attempts")]
    return repo / "state/uat" / stage / "reassessments" / sha(json.dumps(fields).encode())


def archived_report(folder, recorded, base, preserved):
    candidates = []
    for path in folder.glob("*/decision.json"):
        report = path.with_name("verifier.json")
        if (not report.is_file() or path.parent.is_symlink() or path.is_symlink()
                or report.is_symlink()):
            continue
        if path.parent != recorded:
            try:
                prior = contents(path)["episode"]
            except (ValueError, TypeError, KeyError):
                continue
            if (not isinstance(prior, dict) or not base or not preserved or
                    (prior.get("dispatch_base"), prior.get("preserved")) != (base, preserved)):
                continue
        candidates.append((path.stat().st_mtime_ns, report))
    return max(candidates)[1] if candidates else None


def read_episode(repo, stage, row, archive):
    previous = row.get("reassessment") or {}
    preserved = previous.get("candidate") or row.get("wip_commit")
    base = row.get("dispatch_base_tip")
    report = repo / "state/verifiers" / (stage + ".json")
    if not report.exists():
        recorded = repo / previous["archive"] if previous.get("archive") else None
        report = archived_report(archive.parent, recorded, base, preserved)
    data = report.read_bytes() if report else None
    binding = dict(repo=str(repo), stage=stage, run=row.get("run_id"), worker_started=row.get("started_at"),
                   dispatch_base=base, blocked_at=row.get("blocked_at"), verifier_started=row.get("verifier_started_at"),
                   verifier_attempts=row.get("verifier_attempts"), status=row["status"], preserved=preserved,
                   report_sha256=sha(data) if data is not None else None)
    return binding, report, data


def episode(repo, stage, row, archive):
    return read_episode(repo, stage, row, archive)[0]


def field(card, name):
    values = re.findall(r"^- \*\*" + re.escape(name) + r":\*\*[ \t]*(.*?)\s*$", card, re.M)
    require(len(values) <= 1, "duplicate " + name)
    return values[0].strip("\x60") if values else ""


def number(card, key, default):
    value = field(card, key) or str(default)
    require(re.fullmatch(r"[1-9]\d{0,5}", value), "invalid " + key)
    return int(value)


def recovery_ceiling(card):
    return number(card, "Recovery attempts", RECOVERY_ATTEMPTS_DEFAULT)


def fixer_rounds_used(row):
    rounds = row.get("fixer_round")
    return rounds if type(rounds) is int and rounds > 0 else 0


def loop_field(card, name):
    values = re.findall(r"^- \*\*" + re.escape(name) + r":\*\*[ \t]*(.*)$", card, re.M)
    require(len(values) <= 1, "duplicate " + name)
    if not values:
        return None
    value = values[0].strip()
    return value[1:-1] if value.startswith("`") and value.endswith("`") else value


def operator_criteria(card):
    if card is None or not card.is_file():
        return []
    metadata = re.search(r"^## Metadata[ \t]*\n(.*?)(?=^## |\Z)", card.read_text(), re.M | re.S)
    if metadata is None:
        return []
    declarations = re.findall(r"^- \*\*Operator criteria:\*\*[ \t]*(.*)$", metadata[1], re.M)
    if len(declarations) != 1:
        return []
    ids = [value.strip() for value in declarations[0].split(",")]
    return ids if all(re.fullmatch(r"[1-9][0-9]*", value) for value in ids) else []


def split_verifier_criteria(criteria, card):
    failed, not_judged, operator = [], [], []
    declared = operator_criteria(card) if any(c.get("verdict") == "OPERATOR" for c in criteria) else []
    declared_numbers = {int(value): value for value in declared}
    for criterion in criteria:
        verdict = criterion.get("verdict")
        criterion_id = criterion.get("id")
        declared_id = str(criterion_id)
        if verdict == "OPERATOR" and type(criterion_id) in (int, float):
            declared_id = declared_numbers.get(criterion_id)
        if verdict == "OPERATOR" and declared_id in declared:
            operator.append(declared_id)
        elif verdict in ("NOT JUDGED", "OPERATOR"):
            not_judged.append(dict(id=criterion.get("id"), name=criterion.get("name"),
                                   verdict="NOT JUDGED", evidence=criterion.get("evidence")))
        elif verdict != "PASS":
            failed.append(criterion)
    return failed, not_judged, list(dict.fromkeys(operator))


def verifier_intake(path, original, card):
    raw = path.read_bytes()
    try:
        report = json.loads(raw)
    except (ValueError, UnicodeError):
        return []
    if not isinstance(report, dict) or "panellists" in report:
        return []
    criteria = report.get("criteria")
    if not isinstance(criteria, list):
        return []
    _, not_judged, operator = split_verifier_criteria([c for c in criteria if isinstance(c, dict)], card)
    if not_judged and report.get("overall") != "FAIL":
        # Publish the original first so an interrupted intake can be retried
        # without ever sealing bytes whose provenance was lost.
        report["overall"] = "FAIL"
        for target, data in ((original, raw), (path, (json.dumps(report, indent=2) + "\n").encode())):
            with tempfile.NamedTemporaryFile(dir=target.parent, prefix="." + target.name + ".", delete=False) as stream:
                temporary = Path(stream.name)
                try:
                    stream.write(data)
                    stream.close()
                    temporary.replace(target)
                finally:
                    temporary.unlink(missing_ok=True)
    return operator if report.get("overall") == "PASS" else []


def fixer_round_limit(card, loop=None):
    limit = max(0, recovery_ceiling(card) - number(card, "Recovery attempt", 1))
    value = loop_field(card, "Fix rounds")
    if value is not None:
        digits = re.fullmatch(r"0*([0-9]{1,3})", value)
        require(digits and int(digits[1]) <= 100, "invalid Fix rounds")
        limit = min(limit, int(digits[1]))
    if loop and loop.get("state") == "open":
        limit = min(limit, loop["rounds_limit"])
    return limit


def token_figure(value, label):
    require(re.fullmatch(r"[0-9]+(?:\.[0-9]+M|M)?", value), f"invalid {label}")
    if not value.endswith("M"):
        return int(value)
    with localcontext() as context:
        context.prec = max(context.prec, len(value) + 6)
        tokens = Decimal(value[:-1]) * 1_000_000
        require(tokens == tokens.to_integral_value(), f"invalid {label}: fractional token")
    return int(tokens)


def spend_basis_tokens(card):
    basis = loop_field(card, "Spend basis")
    if basis is None:
        return None
    figure = (basis.split(maxsplit=1) or [""])[0]
    if figure.startswith("`") and figure.endswith("`"):
        figure = figure[1:-1]
    return token_figure(figure, "Spend basis")


def fix_loop_settings(card):
    limit = fixer_round_limit(card)
    allowance = loop_field(card, "Loop allowance")
    basis = spend_basis_tokens(card)
    if allowance is not None:
        allowance = token_figure(allowance, "Loop allowance")
    else:
        require(basis is not None, "missing Loop allowance and Spend basis")
        allowance = 3 * basis
    return {"rounds_limit": limit, "allowance_tokens": allowance}


def waiting_reassessment(row, binding):
    return bool(row.get("reassessment") and
                row.get("stall_marker") == "reassessment-held-before-dispatch" and
                binding["verifier_attempts"] == row["reassessment"]["verifier_floor"])


def verifier_attempts_left(row, binding, cap):
    """Verifier attempts a reassessment may still use; the plan and the guard share it.

    A stage normally reaches recovery having consumed a verifier attempt. A
    verdict the tick wrote before any verifier ran (the candidate failed the
    required contract check) returns its attempt, so a verifier_failed stage
    with no consumed attempt qualifies when its completion receipt names
    attempt 0 and matches the FAIL, as does a held reassessment whose floor
    is 0.
    """
    used = binding["verifier_attempts"] or 0
    if not used:
        receipt = row.get("verifier_completed_receipt") or {}
        settled_without_verifier = (
            binding["status"] == "verifier_failed" and binding["report_sha256"] is not None and
            binding["verifier_started"] and receipt.get("sha256") == binding["report_sha256"] and
            receipt.get("dispatch") == f"0:{binding['verifier_started']}")
        if not (settled_without_verifier or waiting_reassessment(row, binding)):
            return 0
    return max(0, int(cap) - used)


def card_comparison(card, route, fixer=False):
    if fixer:
        return re.sub(r"^- \*\*Recovery attempts:\*\*[^\n]*(?:\n|$)", "", card, flags=re.M).strip()
    text = re.sub(r"^- \*\*Recovery attempt:\*\* [0-9]+\s*$", "", card, flags=re.M)
    if route == "oracle":
        text = re.sub(r"^(- \*\*Assertions digest:\*\* )\x60?sha256:[0-9a-f]{64}\x60?$",
                      r"\1DIGEST", text, flags=re.M)
    return text.strip()


def carries_recovery_card(repo, candidate, base, path, accepted_sha):
    cards = []
    for tip in (candidate, base):
        entry = git(repo, "--literal-pathspecs", "ls-tree", tip, "--", path)
        if not entry.startswith(b"100644 blob "):
            return False
        cards.append(git(repo, "cat-file", "blob", entry.split()[2]))
    run_card, base_card = cards
    if sha(base_card) != accepted_sha or run_card == base_card:
        return False

    # Keep all bytes other than the attempt number, including line endings.
    attempt = re.compile(rb"^(- \*\*Recovery attempt:\*\* )[0-9]+(?=[ \t]*\r?$)", re.M)
    before, run_attempts = attempt.subn(rb"\g<1>0", run_card)
    after, base_attempts = attempt.subn(rb"\g<1>0", base_card)
    if run_attempts != base_attempts or run_attempts > 1 or not after.startswith(before):
        return False
    if after == before:
        return True

    appendix = after[len(before):]
    if not before.endswith(b"\n") and not appendix.startswith((b"\n", b"\r\n")):
        return False
    heading = re.compile(rb" {0,3}##[ \t]+Recovery log(?:[ \t]+#+)?[ \t]*")
    lines = appendix.splitlines()
    first = next((line for line in lines if line.strip()), b"")
    if not heading.fullmatch(first):
        return False
    previous = b""
    for line in lines:
        if re.match(rb" {0,3}#{1,2}(?:[ \t]|$)", line) and not heading.fullmatch(line):
            return False
        if previous.strip() and re.fullmatch(rb" {0,3}(?:=+|-+)[ \t]*", line):
            return False
        previous = line
    return True


def declared_contract_tests(repo, revision):
    layouts = ("stage-cards", "docs/stages", "examples/self-host")
    result = subprocess.run(
        ["git", "-C", repo, "grep", "-h", "-E", r"^[[:space:]]*-[[:space:]]+\*\*Test file:\*\*",
         revision, "--", *[f":(glob){layout}/*.md" for layout in layouts]],
        stdout=subprocess.PIPE, text=True)
    if result.returncode != 1:
        result.check_returncode()
    paths = set()
    for line in result.stdout.splitlines():
        declarations = line.split("Test file:", 1)[1].translate(str.maketrans("", "", "*`"))
        for entry in declarations.split(","):
            path = re.sub(r"\s*\([^)]*\)\s*$", "", entry).strip()
            if path and path not in {"None", "<<fill at dispatch>>", "<<contract-test-path-or-None>>"}:
                paths.add(path)
    return paths


def frozen_blocks(repo, revision, path):
    obj = revision + ":" + path
    if subprocess.run(["git", "-C", repo, "cat-file", "-e", obj], stderr=subprocess.DEVNULL).returncode:
        return []
    blob = git(repo, "cat-file", "-p", obj)
    begin, end = (b"AUTOMETTA-CONTRACT-" + suffix for suffix in (b"BEGIN", b"END"))
    blocks = []
    current = None
    for line in blob.splitlines(keepends=True):
        if begin in line:
            require(current is None and not blocks and line.count(begin) == 1, "ambiguous frozen block: " + obj)
            current = []
        if end in line:
            require(current is not None and line.count(end) == 1 and begin not in line, "ambiguous frozen block: " + obj)
        if current is not None:
            current.append(line)
            if end in line:
                blocks.append(b"".join(current))
                current = None
    require(current is None, "unterminated frozen block: " + obj)
    return blocks


def check_deadline(decision, *, waiting=False):
    value = decision.get("dispatch_before")
    if waiting:
        require(isinstance(value, str) and value, "waiting requires dispatch_before")
    if value is not None:
        deadline = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
        now = dt.datetime.now(dt.timezone.utc)
        require(deadline.tzinfo and now < deadline, "verifier dispatch deadline passed or lacks timezone")
        if waiting:
            require(deadline <= now + dt.timedelta(hours=24), "dispatch_before must be within 24 hours")
        return deadline


def check_referee_decision(repo, stage, card, state, row, decision, previous_card, current):
    # The flag and the ruling bind the exact card appendix and candidate.
    from referee import checked_dispatch, parked_card, round_path, plain_path, ruling_section, validate_ruling
    ref = decision["referee"]
    require(isinstance(ref, dict) and not row.get("referee_pid"), "collect the referee before reassessment")
    record, flags = checked_dispatch(repo, stage, card, state, row, collected=True)
    folder = round_path(repo, stage, ref["round"])
    path = plain_path(folder, "ruling.json")
    require(ref["ruling"] == str(path.relative_to(repo)), "referee ruling is outside its round")
    raw = path.read_bytes()
    data = json.loads(raw)
    validate_ruling(data)
    kind = data["kind"]
    binding = decision["episode"]
    require((ref["round"], stage, ref["kind"], binding["preserved"], binding["report_sha256"]) ==
            (data["round"], data["stage_id"], kind, data["candidate"], data["verdict_sha256"]),
            "referee ruling belongs to a different episode")
    dispatch = record["stage"]
    require((ref["round"], data["referee_identity"], data["candidate"], data["verdict_sha256"]) ==
            (dispatch["referee_round"], dispatch["referee_identity"], dispatch["referee_candidate"],
             dispatch["referee_verdict_sha256"]),
            "referee dispatch changed")
    require(kind in ("amend", "correct", "tighten", "reverify") and
            decision["route"] == ("oracle" if "test_file" in data else "evidence"), "invalid referee decision route")
    require(decision["diagnosis"] == data["reason"] and
            checked_evidence(repo, stage, decision).decode() == data["evidence"] + "\n", "referee evidence changed")
    require(all(decision.get(key) == value for key, value in data.get("proofs", {}).items()), "referee proofs changed")
    old, new = field(previous_card, "Assertions digest"), field(current, "Assertions digest")
    require((ref["old_digest"], ref["new_digest"]) == (old, new), "referee digests differ from card")
    if kind == "reverify":
        require(not flags, "unexpected hand-back flag for reverify")
        return current
    expected = dict(stage_id=stage, round=ref["round"], kind=kind, criteria=data["criteria"], old_digest=old,
                    new_digest=new, meaning_changed=kind == "amend", candidate=decision["candidate"], ruling=ref["ruling"])
    parked = kind == "amend" and dispatch["referee_authority"] == "park"
    if kind == "amend":
        require(ref.get("reads_after") == data["amendment"]["reads_after"], "unapproved referee amendment")
        if parked:
            require("test_file" not in data and old == new and isinstance(ref.get("approval"), dict),
                    "unapproved referee amendment")
            original, approval = parked_card(repo, card, dispatch, data, ref["ruling"], sha(raw))
            require(approval == ref["approval"], "approval differs from the card")
            expected["approval"] = approval
        else:
            require(dispatch["referee_authority"] == "decide-and-flag" and "approval" not in ref,
                    "unapproved referee amendment")
    require(len(flags) == 1 and all(flags[0].get(k) == v for k, v in expected.items()),
            "referee ruling lacks its hand-back flag")
    if parked:
        return original
    section = "\n\n" + ruling_section(data, old, new, ref["ruling"]) + "\n"
    require(current.endswith(section), "card differs from the flagged referee ruling")
    return current[:-len(section)]


def fixer_round_refusal(current, history, expected_author, actual_author):
    dispatch_round = ("stage_id", "run_id", "worker_started_at", "fixer_round")
    for record in history:
        if (record["decision_digest"] != current["decision_digest"] and
                all(record[key] == current[key] for key in dispatch_round)):
            return "spent"
    if actual_author != expected_author:
        return "author"
    return None


def fixer_round_record(decision, archive):
    binding = decision["episode"]
    return dict(stage_id=binding["stage"], run_id=binding["run"],
                worker_started_at=binding["worker_started"], fixer_round=decision.get("fixer_round"),
                decision_digest=archive.name)


def check_preserved(repo, stage, row, binding, candidate):
    preserved = binding["preserved"]
    for commit in (preserved, candidate, row.get("dispatch_base_tip")):
        require(isinstance(commit, str) and re.fullmatch("[0-9a-f]{40}", commit), "missing exact commit")
        require(git(repo, "rev-parse", commit + "^{commit}").decode().strip() == commit, "invalid commit")
    git(repo, "merge-base", "--is-ancestor", row["dispatch_base_tip"], preserved)
    previous = row.get("reassessment") or {}
    if previous:
        checked_archive(repo, stage, previous)
    else:
        if row.get("wip_worker_started_at"):
            require(row["wip_worker_started_at"] == binding["worker_started"], "preserved work belongs to another dispatch")
        require(row.get("wip_branch") and git(repo, "rev-parse", "refs/heads/" + row["wip_branch"]).decode().strip() == preserved,
                "preservation ref does not match")
        start = dt.datetime.fromisoformat(binding["worker_started"].replace("Z", "+00:00"))
        require(int(git(repo, "show", "-s", "--format=%ct", preserved)) >= int(start.timestamp()),
                "preserved commit predates this worker")


def validate_decision(repo, stage, card, state, row, decision, binding, archive):
    require(decision["episode"] == binding, "stale episode; inspect this failure again")
    check_deadline(decision)
    route = decision["route"]
    require(route in ("evidence", "repair", "oracle"), "choose evidence, repair or oracle after diagnosis")
    for key in ("diagnosis", "evidence"):
        require(isinstance(decision[key], str) and decision[key].strip(), "missing " + key)
    candidate, preserved = decision["candidate"], binding["preserved"]
    check_preserved(repo, stage, row, binding, candidate)
    previous = row.get("reassessment") or {}
    require((route == "evidence") == (candidate == preserved), "route and candidate delta disagree")
    rel = str(card.relative_to(repo))
    previous_card = (repo / previous["archive"] / "card.md").read_text() if previous else git(
        repo, "show", row["dispatch_base_tip"] + ":" + rel).decode()
    current = card.read_text()
    fixer = "fixer_round" in decision
    before = card_comparison(previous_card, route, fixer)
    comparison = current
    if "referee" in decision:
        require(not fixer, "cannot combine referee and fixer decisions")
        comparison = check_referee_decision(repo, stage, card, state, row, decision, previous_card, current)
    after = card_comparison(comparison, route, fixer)
    appendix = after[len(before):] if after.startswith(before) else ""
    log_heading = "\n\n## Recovery log\n"
    log_only = appendix.startswith(log_heading) and not re.search(
        r"^#{1,2} ", appendix[len(log_heading):], re.M)
    require(after == before or log_only,
            "card changed outside recovery metadata or an appended Recovery log")
    if fixer:
        round_number = decision["fixer_round"]
        require(route == "repair" and type(round_number) is int and
                round_number == row.get("fixer_round") and
                1 <= round_number <= fixer_round_limit(current, row.get("fix_loop")), "invalid fixer round")
        history = (fixer_round_record(contents(path), path.parent)
                   for path in archive.parent.glob("*/decision.json")
                   if re.fullmatch("[0-9a-f]{64}", path.parent.name))
        author = git(repo, "show", "-s", "--format=%an <%ae>", candidate).decode().rstrip("\n")
        refusal = fixer_round_refusal(fixer_round_record(decision, archive), history,
                                      row.get("fixer_identity"), author)
        require(refusal != "spent", "fixer round already spent in another verifier episode")
        require(refusal != "author", "candidate author differs from the dispatched fixer")
        require(log_only, "append the fixer's Recovery log")
    else:
        limit = recovery_ceiling(previous_card)
        require(recovery_ceiling(current) == limit, "attempt limit changed")
    used = number(previous_card, "Recovery attempt", 1)
    implementation_attempt = used + int(route == "repair" and not fixer)
    require(number(current, "Recovery attempt", 1) == implementation_attempt,
            "record the correct Recovery attempt on the primary card")
    if not fixer:
        require(implementation_attempt <= limit, "implementation attempt cap reached")
    checked_evidence(repo, stage, decision)
    if route != "evidence":
        require(git(repo, "show", "-s", "--format=%P", candidate).decode().strip() == preserved,
                "supply one repair commit directly on the preserved revision")
        paths = git(repo, "diff", "--no-renames", "--name-only", "-z", preserved, candidate).decode().split("\0")[:-1]
        require(paths and all(p != "state" and not p.startswith("state/") for p in paths), "invalid repair scope")
        oracle = field(current, "Test file")
        if route == "oracle":
            require(oracle and set(paths) <= {rel, oracle} and oracle in paths, "oracle correction also changes deliverables")
            if field(previous_card, "Assertions digest") != field(current, "Assertions digest"):
                require(rel in paths, "commit the revised digest with the test")
            before_key = "invalid_accepted_before" if decision.get("referee", {}).get("kind") == "tighten" else "valid_rejected_before"
            for key in ("requirement", before_key, "valid_accepted_after", "invalid_rejected_after"):
                require(isinstance(decision.get(key), str) and decision[key].strip(), "missing oracle proof: " + key)
        else:
            require(rel not in paths and oracle not in paths, "repair changes the card or its oracle")
            # The dispatch checker inspects working changes. A committed repair
            # also needs comparison against the preserved tree for other oracles.
            declared = declared_contract_tests(repo, preserved) | declared_contract_tests(repo, candidate)
            for path in paths:
                if path not in declared and not re.fullmatch(r"scripts/[^/]*-smoke\.sh", path):
                    continue
                require(frozen_blocks(repo, preserved, path) == frozen_blocks(repo, candidate, path),
                        "repair changes a frozen assertion block: " + path)
        if rel in paths:
            require(git(repo, "show", candidate + ":" + rel).decode() == current, "candidate card differs from primary card")
    record = dict(candidate=candidate, archive=str(archive.relative_to(repo)), card_sha256=sha(card.read_bytes()),
                  implementation_attempt=implementation_attempt, verifier_floor=binding["verifier_attempts"])
    if fixer:
        record["fixer_round"] = round_number
    return record


def evidence_files(repo, stage):
    root = repo / "state/uat" / stage
    records = {"attempts.jsonl", "chat-evidence", "fix", "reassessments", "referee", "verification-history", "verifier"}
    pending = [root]
    files = {}
    while pending:
        directory = pending.pop()
        with os.scandir(directory) as entries:
            for entry in entries:
                if directory == root and entry.name in records:
                    continue
                path = Path(entry.path)
                if entry.is_dir(follow_symlinks=False):
                    pending.append(path)
                elif entry.is_file(follow_symlinks=False) and entry.stat().st_size:
                    digest = hashlib.sha256()
                    with path.open("rb") as stream:
                        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                            digest.update(chunk)
                    files[str(path.relative_to(repo))] = digest.hexdigest()
    return files


def changed_evidence(repo, stage, envelope, snapshot):
    if snapshot.is_symlink() or not snapshot.is_file():
        return {}
    before = contents(snapshot)
    try:
        raw = envelope.read_bytes()
        worker = json.loads(raw)
    except (OSError, ValueError) as error:
        raise ValueError("unreadable worker envelope") from error
    require(isinstance(worker, dict) and isinstance(worker.get("notes"), str) and worker["notes"].strip(),
            "worker envelope needs non-empty notes")
    original = before["worker"]
    require(worker == {**original, "notes": worker["notes"]}, "worker envelope changed outside notes")
    changes = {}
    if worker != original:
        changes[str(envelope.relative_to(repo))] = sha(raw)
    for path, digest in evidence_files(repo, stage).items():
        if before["files"].get(path) != digest:
            changes[path] = digest
    return changes


def checked_evidence(repo, stage, decision):
    root = repo / "state/uat" / stage
    source = (repo / decision["evidence"]).resolve(strict=True)
    require(source.is_relative_to(root.resolve()) and source.is_file(), "evidence must name a stage UAT file")
    if source.is_relative_to(root.resolve() / "chat-evidence"):
        if __package__:
            from .chat_evidence import validate_evidence
        else:
            from chat_evidence import validate_evidence
        validate_evidence(repo, stage, source, decision)
    require(source.stat().st_size <= 128 * 1024, "supply a short evidence index with references to larger artefacts")
    evidence = source.read_bytes()
    require(evidence.decode().strip(), "empty evidence index")
    return evidence


def archive_episode(repo, stage, card, envelope, archive, decision, binding, row, report):
    evidence = checked_evidence(repo, stage, decision)
    if archive.exists():
        require(contents(archive / "decision.json") == decision and
                (archive / "evidence.md").read_bytes() == evidence and
                (archive / "card.md").read_bytes() == card.read_bytes() and
                (archive / "worker.json").read_bytes() == envelope.read_bytes(),
                "archived decision differs; inspect the interrupted recovery")
        if binding["report_sha256"]:
            require(sha((archive / "verifier.json").read_bytes()) == binding["report_sha256"],
                    "archived FAIL has changed")
        return
    archive.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=archive.parent) as scratch:
        dest = Path(scratch) / "record"
        dest.mkdir()
        (dest / "decision.json").write_text(json.dumps(decision, indent=2) + "\n")
        (dest / "stage.json").write_text(json.dumps(row, indent=2) + "\n")
        (dest / "evidence.md").write_bytes(evidence)
        shutil.copyfile(card, dest / "card.md")
        shutil.copyfile(envelope, dest / "worker.json")
        if binding["report_sha256"]:
            data = report.read_bytes()
            require(sha(data) == binding["report_sha256"], "verdict changed during diagnosis")
            (dest / "verifier.json").write_bytes(data)
        for role in ("worker", "verifier"):
            log = repo / "state/logs" / f"{stage}-{role}.log"
            if log.is_file():
                shutil.copyfile(log, dest / (role + ".log"))
        os.rename(dest, archive)


def handoff_digest(archive):
    return sha(json.dumps([sha((archive / name).read_bytes()) for name in
                           ("card.md", "decision.json", "evidence.md", "worker.json")]).encode())


def checked_archive(repo, stage, record):
    archive = (repo / record["archive"]).resolve(strict=True)
    require(archive.parent == (repo / "state/uat" / stage / "reassessments").resolve() and
            handoff_digest(archive) == record["handoff_sha256"], "reassessment handoff has changed")
    decision = contents(archive / "decision.json")
    old_report = decision["episode"]["report_sha256"]
    if old_report:
        require(sha((archive / "verifier.json").read_bytes()) == old_report, "archived FAIL has changed")
    return archive


def check_manual_fix(repo, stage, row, binding, archive):
    """An applied amendment takes precedence until its own reassessment is bound."""
    from referee import flag_lines, plain_path, round_path

    number = row.get("referee_round")
    if number is None:
        return
    folder = round_path(repo, stage, number)
    path = plain_path(folder, "decision.json")
    relative = path.relative_to(repo)
    try:
        decision = contents(path)
    except FileNotFoundError:
        # A parked proposal has neither a decision nor an amendment flag.
        for flag in map(json.loads, flag_lines(repo)):
            require((flag["stage_id"], flag["round"], flag["kind"]) != (stage, number, "amend"),
                    f"missing flagged decision {relative}; operator review required")
        return

    ref = decision["referee"]
    require(ref["kind"] in ("amend", "correct", "tighten", "reverify")
            and ref["round"] == number and ref["ruling"] == str(folder.relative_to(repo) / "ruling.json")
            and "fixer_round" not in decision, f"invalid referee decision {relative}; operator review required")
    if ref["kind"] != "amend":
        return
    prior = decision["episode"]
    # Identical candidate and report bytes can recur on a fresh dispatch.
    dispatch = ("run", "worker_started", "verifier_started", "verifier_attempts")
    require(isinstance(prior, dict) and prior["stage"] == stage and all(key in prior for key in dispatch),
            f"invalid episode in {relative}; operator review required")
    if any(prior[key] != binding[key] for key in dispatch):
        return
    previous = row.get("reassessment")
    if (previous and checked_archive(repo, stage, previous) == archive
            and contents(archive / "decision.json") == decision):
        return
    require(prior == binding, f"failure evidence differs from {relative}; operator review required")
    raise ValueError(f"pending referee amendment {relative}; resolve the guard and reassess this decision before fixing")


def corrected_contract_notice(work, stage, row, archive, decision):
    ref = decision["referee"]
    if decision.get("route") != "oracle" or ref["kind"] != "correct":
        return ""
    binding = decision["episode"]
    record = row["reassessment"]
    candidate, base = record["candidate"], row["dispatch_base_tip"]
    if (binding.get("stage") != stage or binding.get("dispatch_base") != base
            or decision.get("candidate") != candidate
            or not all(isinstance(rev, str) and re.fullmatch("[0-9a-f]{40}", rev)
                       for rev in (base, candidate))):
        return ""

    # Only the comparison is optional. The caller has already checked the handoff.
    try:
        card = (archive / "card.md").read_bytes()
        text = card.decode()
        name = field(text, "Test file")
        digest = field(text, "Assertions digest")
        if (not name or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest)
                or digest != ref["new_digest"] or digest == ref["old_digest"]
                or sha(card) != record.get("card_sha256")):
            return ""
        preserved = binding.get("preserved")
        if git(work, "show", "-s", "--format=%H %P", "HEAD").decode().split() != [candidate, preserved]:
            return ""
        # The correction commits the revised card alongside its one replacement test.
        paths = git(work, "diff", "--no-renames", "--name-only", "-z",
                    preserved, candidate).decode().split("\0")[:-1]
        if len(paths) != 2 or name not in paths:
            return ""
        card_path, = (path for path in paths if path != name)
        if git(work, "cat-file", "blob", candidate + ":" + card_path) != card:
            return ""
        test = work.resolve() / name
        if (not test.is_file() or test.resolve() != test
                or test.read_bytes() != git(work, "cat-file", "blob", candidate + ":" + name)):
            return ""
        # Raw bytes catch filtered edits. Git also checks the executable bit.
        git(work, "--literal-pathspecs", "diff", "--quiet", candidate, "--", name)
        checker = Path(__file__).resolve().parents[1] / "check-contract-test-gate.sh"
        if subprocess.check_output([checker, "print", test], text=True).strip() != digest:
            return ""
    except (OSError, ValueError, subprocess.CalledProcessError):
        return ""
    return (f"Corrected contract baseline: {candidate} for {name} only ({digest}).\n"
            f"Review the full scope against {base}. Report the authorised correction separately. "
            "Explicit frozen criteria still apply. If a frozen criterion conflicts with the correction, "
            "report the conflict and withhold PASS.\n")


def verifier_context(work, stage):
    # Legacy and ordinary dispatches have no archive and keep the existing prompt.
    if not (work / "state/uat" / stage / "reassessments").is_dir():
        return ""
    _, row = stage_state(work, stage)
    record = row.get("reassessment")
    if not record:
        return ""
    archive = checked_archive(work, stage, record)
    decision = contents(archive / "decision.json")
    proof = {key: decision[key] for key in ("requirement", "valid_rejected_before", "valid_accepted_after",
                                             "invalid_rejected_after", "invalid_accepted_before") if key in decision}
    referee = ""
    if "referee" in decision:
        ref = decision["referee"]
        referee = (f"Referee ruling: {ref['kind']}. Reason: {decision['diagnosis']}. "
                   f"Previous digest: {ref['old_digest']}. Current digest: {ref['new_digest']}.\n")
        if ref["kind"] == "amend":
            referee += f"Amended reading: {ref['reads_after']}\n"
            if "approval" in ref:
                approval = ref["approval"]
                referee += f"The operator approved this amendment at {approval['at']}. Operator's words: {approval['note']}\n"
        referee += corrected_contract_notice(work, stage, row, archive, decision)
        referee += "FAIL the stage if this change removes anything the card's Objective asks for.\n"
    return (f"\n## Independent reassessment\nCandidate {record['candidate']}. "
            f"Review the implementation with git diff {row['dispatch_base_tip']} {record['candidate']}. "
            f"Prior episode and original report are under {record['archive']}. "
            "Check the failed criteria, affected regressions and every required gate. "
            "Treat the following orchestrator evidence as claims to check independently.\n"
            + referee + decision["diagnosis"] + "\n" + (json.dumps(proof) + "\n" if proof else "") + (archive / "evidence.md").read_text() + "\n")


def fix_schema_reason(data, schema, property_valid):
    generic = "envelope does not match schemas/fix-envelope.json"
    if not isinstance(data, dict):
        return generic

    properties = schema["properties"]
    unknown = data.keys() - properties.keys()
    clauses = []
    if unknown:
        names = sorted(key for key in unknown if re.fullmatch(r"[A-Za-z0-9_.-]{1,64}", key))
        other = len(unknown) - len(names)
        if other:
            names.append("1 other key" if other == 1 else f"{other} other keys")
        clauses.append("unexpected keys: " + ", ".join(names))

    status = data.get("status")
    branch = next((branch for branch in schema["oneOf"]
                   if branch["properties"]["status"]["const"] == status), None)
    forbidden = set()
    required = set(schema["required"])
    if branch is None:
        clauses.append("status: expected fixed, dispute or blocked")
    else:
        forbidden = {key for key, rule in branch["properties"].items() if rule is False}
        rejected = sorted(forbidden & data.keys())
        if rejected:
            clauses.append(f"not accepted with status {status}: " + ", ".join(rejected))
        required.update(branch["required"])
    missing = sorted(required - data.keys())
    if missing:
        clauses.append("missing keys: " + ", ".join(missing))

    accepted = sorted((data.keys() & properties.keys()) - forbidden)
    for key in accepted:
        rule = properties[key]
        if "$ref" in rule:
            rule = schema["$defs"][rule["$ref"].rsplit("/", 1)[-1]]
        expected = rule["type"]
        value = data[key]
        if expected == "integer":
            matches = type(value) is int or (type(value) is float and value.is_integer())
        else:
            matches = isinstance(value, {"array": list, "string": str, "object": dict}[expected])
        if not matches:
            clauses.append(f"{key}: expected {expected}")
    if clauses:
        return "; ".join(clauses)

    for key in accepted:
        property_schema = {"$schema": schema["$schema"], "$defs": schema["$defs"], **properties[key]}
        if not property_valid(data[key], property_schema):
            return f"{key}: does not match schemas/fix-envelope.json"
    return generic


def validate_fix_schema(data):
    path = Path(__file__).resolve().parents[2] / "schemas/fix-envelope.json"
    schema = contents(path)
    try:
        from jsonschema import Draft202012Validator
    except ImportError:
        # Packaged CLI installations can have their own Python environment.
        cli = shutil.which("jsonschema")
        if not cli:
            sys.exit("fix-collect requires the Python jsonschema package or its CLI")
        def cli_valid(value, schema_path):
            result = subprocess.run([cli, str(schema_path)], input=json.dumps(value),
                                    text=True, capture_output=True)
            if result.returncode not in (0, 1):
                sys.exit("could not run jsonschema")
            return result.returncode == 0

        def property_valid(value, rule):
            with tempfile.NamedTemporaryFile(mode="w", suffix=".json") as temporary:
                json.dump(rule, temporary)
                temporary.flush()
                return cli_valid(value, temporary.name)

        if not cli_valid(data, path):
            raise ValueError(fix_schema_reason(data, schema, property_valid))
        return
    if not Draft202012Validator(schema).is_valid(data):
        raise ValueError(fix_schema_reason(data, schema,
                                           lambda value, rule: Draft202012Validator(rule).is_valid(value)))


def inspect_fix_envelope(path, expected, plan, started):
    data = None
    try:
        try:
            data = contents(path)
        except FileNotFoundError:
            raise ValueError("no fix envelope was written") from None
        except UnicodeDecodeError:
            raise ValueError("fix envelope is not readable JSON") from None
        except OSError:
            raise ValueError("could not read fix envelope") from None
        validate_fix_schema(data)
        require(data["stage_id"] == plan["episode"]["stage"] and data["round"] == expected and
                data["started_from"] == plan["episode"]["preserved"], "fix envelope belongs to another dispatch")
        require(path.stat().st_mtime >= started, "fix envelope predates dispatch")
        if data["status"] == "fixed":
            covered = {entry["criterion"] for entry in data["criteria"]}
            missing = [str(c["id"]) for c in plan["failed_criteria"] if str(c["id"]) not in covered]
            require(not missing, "missing failed criteria " + ", ".join(missing))
        return data
    except (ValueError, FileNotFoundError) as error:
        refused = isinstance(data, dict) and data.get("status") == "fixed"
        return dict(status="refused" if refused else "missing", reason=str(error))


def main():
    if sys.argv[1:] == ["recovery-default"]:
        print(RECOVERY_ATTEMPTS_DEFAULT)
        return
    if sys.argv[1] == "operator-criteria":
        print(json.dumps(operator_criteria(Path(sys.argv[2]))))
        return
    if sys.argv[1] == "verifier-intake":
        _, _, path, original, card = sys.argv
        print(json.dumps(verifier_intake(Path(path), Path(original), Path(card))))
        return
    if sys.argv[1] == "fix-loop-settings":
        print(json.dumps(fix_loop_settings(Path(sys.argv[2]).read_text())))
        return
    if sys.argv[1] == "fix-envelope":
        _, _, path, round_number, started = sys.argv
        print(json.dumps(inspect_fix_envelope(Path(path), int(round_number), json.load(sys.stdin), int(started))))
        return
    if sys.argv[1] == "fix-evidence-before":
        _, _, root, stage, envelope = sys.argv
        print(json.dumps(dict(worker=contents(Path(envelope)), files=evidence_files(Path(root), stage))))
        return
    if sys.argv[1] == "fix-evidence-index":
        _, _, root, stage, envelope, snapshot = sys.argv
        changes = changed_evidence(Path(root), stage, Path(envelope), Path(snapshot))
        for path, digest in sorted(changes.items()):
            print(f"- {json.dumps(path, ensure_ascii=False)} sha256:{digest}")
        return
    if sys.argv[1] == "integrity":
        _, _, root, stage, record, phase = sys.argv
        archive = checked_archive(Path(root), stage, json.loads(record))
        if phase == "dispatch":
            check_deadline(contents(archive / "decision.json"))
        return
    if sys.argv[1] == "carry-recovery-card":
        sys.exit(0 if carries_recovery_card(*sys.argv[2:]) else 1)
    mode, root, stage, card_arg, envelope_arg, cap, *args = sys.argv[1:]
    repo, card, envelope = Path(root).resolve(), Path(card_arg).resolve(), Path(envelope_arg)
    state, row = stage_state(repo, stage)
    cut = (row.get("stacked") or {}).get("cut_commit")
    if mode != "plan":
        require(not cut or row.get("dispatch_base_tip") != cut,
                f"{stage} is still on its stacked snapshot")
    archive = receipt_path(repo, stage, row)
    binding, report, report_data = read_episode(repo, stage, row, archive)
    if mode == "manual-fixable":
        check_manual_fix(repo, stage, row, binding, archive)
        mode = "fixable"
    live_report = repo / "state/verifiers" / (stage + ".json")
    searched = f"Searched {live_report.relative_to(repo)} and {archive.parent.relative_to(repo)}/*/verifier.json."
    candidate = binding["preserved"]
    if mode == "plan":
        from repair_activity import current_view
        verdict_path = str(report.relative_to(repo)) if report else None
        findings = json.loads(report_data).get("criteria", []) if report else []
        failed, not_judged, _ = split_verifier_criteria(findings, card)
        attempts_left = verifier_attempts_left(row, binding, cap)
        if not attempts_left and not binding["verifier_attempts"]:
            review = "No verifier attempt was used and no tick verdict binds this episode; requeue rather than reassess."
        elif not attempts_left:
            review = "Park until the operator reviews the exhausted verifier allowance."
        elif not binding["report_sha256"]:
            review = "Diagnose the missing verdict and test the environment before evidence-only reassessment."
        else:
            review_parts = []
            if failed or not not_judged:
                review_parts.append("Compare each failed criterion to its reproduction and approved requirement before selecting a route.")
            if not_judged:
                review_parts.append("Review the evidence needed to judge each criterion marked NOT JUDGED.")
            review = " ".join(review_parts)
        if not binding["report_sha256"]:
            review += " " + searched
        card_text = card.read_text()
        worker_attempt = number(card_text, "Recovery attempt", 1)
        worker_cap = recovery_ceiling(card_text)
        print(json.dumps(dict(
            review=review, repair_activity=current_view(repo, row), episode=binding, route="park", candidate=candidate, diagnosis="", evidence="", dispatch_before=None,
            verifier_cap=int(cap), verifier_attempts_left=attempts_left,
            implementation_attempt=worker_attempt, implementation_cap=worker_cap,
            worker_attempt=worker_attempt, worker_attempt_cap=worker_cap,
            worker_attempts_left=max(0, worker_cap - worker_attempt),
            fixer_rounds_used=fixer_rounds_used(row),
            verifier_report=verdict_path, verdict=verdict_path,
            **({"not_judged_criteria": not_judged} if not_judged else {}),
            failed_criteria=[dict(id=c.get("id"), name=c.get("name"), verdict=c.get("verdict"),
                                  evidence=c.get("evidence"), **failure_details(c))
                             for c in failed]), indent=2))
        return
    require(row["status"] in ("verifier_failed", "stalled"), "stage is not awaiting failure recovery")
    if row["status"] == "verifier_failed":
        require(report, f"missing matching FAIL. {searched}")
    loop_open = (row.get("fix_loop") or {}).get("state") == "open"
    active = [r for r in state["stages"] if r["status"] == "in_progress"]
    pair = state.get("pipeline_pair") or {}
    waiting = False
    if mode == "when-idle":
        require(not loop_open, "stage belongs to an open fix loop")
        require(stage not in (pair.get("head"), pair.get("tail")), "stage belongs to the running pair")
        waiting = bool(active or state.get("current_stage") or pair or
                       any((r.get("fix_loop") or {}).get("state") == "open" for r in state["stages"]))
    elif loop_open:
        from repair_activity import live_pid

        def on_head_snapshot(other):
            stacked = other.get("stacked") or {}
            return (stacked.get("head") == stage and stacked.get("cut_commit") and
                    stacked["cut_commit"] == other.get("dispatch_base_tip"))

        active = [r for r in active if not on_head_snapshot(r)]
        if pair.get("head") == stage:
            # The tail cannot be verified until the head's verdict is settled.
            active = [r for r in active if r["id"] != pair.get("tail")
                      or live_pid(r.get("worker_pid")) or live_pid(r.get("verifier_pid"))]
            pair = {}
        elif pair.get("tail") == stage:
            # Rebase can already have removed lands_after.
            head = next((s for s in state["stages"] if s["id"] == pair.get("head")), {})
            if (head.get("status") == "completed" and (head.get("integration") or {}).get("state") == "merged"
                    and head.get("commit")):
                pair = {}
    if not waiting:
        require(not active and not state.get("current_stage"), "repo already has active work")
        require(not pair, "resolve the prior integration first")
    require((row.get("integration") or {}).get("state") != "merged", "resolve the prior integration first")
    if row.get("lands_after"):
        head = next((s for s in state["stages"] if s["id"] == row["lands_after"]), {})
        require(head.get("status") == "completed" and (head.get("integration") or {}).get("state") == "merged"
                and head.get("commit"), "predecessor has not landed")
        git(repo, "merge-base", "--is-ancestor", head["commit"], binding["preserved"])
    require(verifier_attempts_left(row, binding, cap), "verifier attempt cap reached")
    require(binding["worker_started"] and (binding["verifier_started"] or waiting_reassessment(row, binding)),
            "missing dispatch identity")
    for role in ("verifier_pid", "worker_pid", "fixer_pid", "referee_pid"):
        if row.get(role):
            try:
                os.kill(row[role], 0)
            except ProcessLookupError:
                continue
            raise ValueError("live " + role)
    returned = contents(envelope)
    require(returned.get("stage_id") == stage and returned.get("status") in ("pass", "partial"),
            "no matching returned worker envelope")
    archived = report is not None and report != live_report
    if binding["status"] == "verifier_failed" or archived:
        if archived:
            archived_digest = contents(report.with_name("decision.json"))["episode"].get("report_sha256")
            if archived_digest is not None:
                require(archived_digest == binding["report_sha256"], "archived FAIL has changed")
        verdict = json.loads(report_data)
        require(verdict.get("overall") == "FAIL" and verdict.get("stage_id") == stage, "missing matching FAIL")
        receipt = row.get("verifier_completed_receipt")
        if receipt:
            require(receipt["sha256"] == binding["report_sha256"] and
                    receipt["dispatch"] == f"{binding['verifier_attempts'] or 0}:{binding['verifier_started']}",
                    "FAIL differs from recorded dispatch receipt")
    else:
        require(binding["report_sha256"] is None, "stalled stage has a verdict; reconcile it first")
    if mode == "fixable":
        require(row["status"] == "verifier_failed", "fix requires a failed verification")
        require(isinstance(candidate, str) and re.fullmatch("[0-9a-f]{40}", candidate)
                and git(repo, "rev-parse", candidate + "^{commit}").decode().strip() == candidate,
                "missing preserved commit")
        require(binding["dispatch_base"] and re.fullmatch("[0-9a-f]{40}", binding["dispatch_base"]),
                "missing dispatch base")
        git(repo, "merge-base", "--is-ancestor", binding["dispatch_base"], candidate)
        for entry in (repo / "state/active-agents").glob("*.json"):
            agent = contents(entry)
            if agent.get("stage_id") == stage or Path(agent.get("card_path") or "").stem == stage:
                try:
                    os.kill(agent["pid"], 0)
                except ProcessLookupError:
                    continue
                raise ValueError("live registered agent for " + stage)
        card_text = card.read_text()
        round_number = row.get("fixer_round", 0) + 1
        require(1 <= round_number <= fixer_round_limit(card_text, row.get("fix_loop")), "fixer round limit reached")
        print(json.dumps(dict(episode=binding, round=round_number, verdict=str(report.relative_to(repo)),
                              identity=(row.get("fixer_step_up") or {}).get("to") or field(card_text, "Fixer") or field(card_text, "Worker"))))
        return
    decision = contents(Path(args[0]))
    record = validate_decision(repo, stage, card, state, row, decision, binding, archive)
    if waiting:
        record["waiting"] = True
    if mode == "archive":
        archive_episode(repo, stage, card, envelope, archive, decision, binding, row, report)
        record["handoff_sha256"] = handoff_digest(archive)
    print(json.dumps(record))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"reassessment refused: {error}")
