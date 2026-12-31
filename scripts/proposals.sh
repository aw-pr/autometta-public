#!/usr/bin/env bash
# proposals.sh - the harness proposals ledger (memory/proposals.jsonl).
#
# A proposal is a suggested change to the harness itself, raised while a run
# was being worked: by the orchestration chat on acking an escalation, or
# lifted from a verifier's HARNESS: findings (`unlifted` lists the lines no
# proposal has cited yet, and `dismiss` records one judged to be outside the
# harness, so it stops being listed). The ledger is append-only and
# committed; every line is one event against a proposal id and the newest
# event other than recurred is the proposal's status. The weekly review
# (skills/autometta-weekly-review) reads it, the operator decides, and approved
# items become cards.
# Contract: docs/learning-log.md. Schema: schemas/proposals-ledger.json.
#
# Usage:
#   proposals.sh add --title T --kind K --target PATH[,PATH] --change TEXT \
#                    --evidence REF[,REF] [--repo NAME] [--stage ID] [--run ID] \
#                    [--advice TEXT] [--applies-to PATH] [--capability TAG] [--share-advice]
#   proposals.sh recur <id> --evidence REF[,REF] [--repo NAME] [--stage ID] [--run ID] [--note TEXT]
#   proposals.sh list [--status proposed|approved|rejected|merged|carded|landed|dismissed|open|all]
#   proposals.sh due [--seen FILE]
#   proposals.sh show <id>
#   proposals.sh approve <id> --note TEXT
#   proposals.sh reject  <id> --note TEXT
#   proposals.sh merge   <id> --into <id> [--note TEXT]
#   proposals.sh card    <id> --stage <stage-id> [--note TEXT]
#   proposals.sh land    <id> --commit <sha> [--note TEXT]
#   proposals.sh dismiss --repo NAME --evidence REF[,REF] --note TEXT [--stage ID]
#   proposals.sh unlifted
#   proposals.sh lint [FILE]
#   proposals.sh match REPO CARD --role author|worker|verifier [--json]
#   proposals.sh match REPO --role orchestrator [--json]
#
# Every writing verb needs the recording agent's identity, in git author
# form, from --agent or $AUTOMETTA_AGENT. There is no default: a line with an
# invented identity is a permanent wrong line. Claude chats get theirs from
# `agent-whoami --model '<model id>'`; Codex chats from `agent-whoami`.
#
# Every verb reads and writes one ledger: memory/proposals.jsonl under the
# effective Autometta root (resolve-root.sh: a usable $AUTOMETTA_ROOT, then a
# usable controller autometta_root, then this script's own tree). A non-empty
# $PROPOSALS_LEDGER_PATH names the ledger instead (smokes point it at a temp
# file) and exempts write verbs from the guard; `lint FILE` reads FILE. Without
# that override a write verb refuses, before any lookup, lock or append, unless
# this script's tree is a git checkout and is physically the effective root.
# A write is never redirected. Exit 0 on success, 1 when a check fails, 2 on a
# usage error.
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
schema_path="$repo_root/schemas/proposals-ledger.json"
# shellcheck source=./resolve-root.sh
source "$script_dir/resolve-root.sh"
autometta_resolve_root "$repo_root"
ledger_root="$AUTOMETTA_ROOT_RESOLVED"
ledger_path="${PROPOSALS_LEDGER_PATH:-$ledger_root/memory/proposals.jsonl}"

usage() {
  sed -n '/^# Usage:/,/^#$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

die() { printf 'proposals: %s\n' "$*" >&2; exit 1; }
usage_error() { printf 'proposals: %s\n' "$*" >&2; usage; }

if ! command -v python3 >/dev/null 2>&1; then
  printf 'proposals: python3 not found on PATH\n' >&2
  exit 2
fi
if [[ "${1:-}" != match && "${1:-}" != due ]] && ! command -v jq >/dev/null 2>&1; then
  printf 'proposals: jq not found on PATH\n' >&2
  exit 2
fi

# Append one line under a directory lock so two chats cannot interleave a
# write. macOS has no flock; mkdir is atomic everywhere.
append_line() {
  local line="$1" refusal="$2" lock="$ledger_path.lock" waited=0
  mkdir -p "$(dirname "$ledger_path")"
  until mkdir "$lock" 2>/dev/null; do
    (( waited < 50 )) || die "ledger locked for over 5s: $lock"
    sleep 0.1; waited=$((waited + 1))
  done
  trap 'rmdir "$lock" 2>/dev/null || true' EXIT
  lint_ledger "$line" >/dev/null || die "$refusal (lint above)"
  printf '%s\n' "$line" >> "$ledger_path"
  rmdir "$lock"
  trap - EXIT
}

# Validate the whole ledger plus one candidate line (when given) against the
# schema and the event-specific rules. Structural checks reuse facts-lint.sh
# with this ledger's schema; event fields and transitions are checked here.
lint_ledger() {
  local candidate="${1:-}" tmp
  tmp="$(mktemp)"
  [[ -f "$ledger_path" ]] && cat "$ledger_path" > "$tmp"
  [[ -z "$candidate" ]] || printf '%s\n' "$candidate" >> "$tmp"
  if ! "$script_dir/facts-lint.sh" --schema "$schema_path" "$tmp" >/dev/null; then
    rm -f "$tmp"; return 1
  fi
  local rc=0
  read_ledger "$tmp" lint || rc=$?
  rm -f "$tmp"
  return "$rc"
}

match_lessons() {
  local key path
  local registry=()
  while IFS= read -r -d '' key && IFS= read -r -d '' path; do
    registry+=("$key" "$path")
  done < <(subscriber_entries)
  read_ledger "$ledger_path" \
    match "$ledger_root" "${#registry[@]}" ${registry[@]+"${registry[@]}"} "$@"
}

# Write verbs run only from the tree that owns the selected ledger. A packaged
# copy is refused outright, naming its own ledger path, before roots are
# compared; a checkout that is not physically the effective root (a batch
# clone, or a linked worktree while another root wins) is refused naming both.
# Neither refusal falls through to another ledger.
guard_ledger_write() {
  [[ -z "${PROPOSALS_LEDGER_PATH:-}" ]] || return 0
  autometta_root_is_checkout "$repo_root" ||
    die "refusing to write $repo_root/memory/proposals.jsonl outside a git checkout. Set autometta_root: in the controller config and use autometta proposals, or set PROPOSALS_LEDGER_PATH."
  local own effective
  own="$(cd "$repo_root" && pwd -P)"
  effective="$(cd "$ledger_root" && pwd -P)"
  [[ "$own" == "$effective" ]] ||
    die "refusing to write from $own: the effective root is $effective ($AUTOMETTA_ROOT_ORIGIN) and its memory/proposals.jsonl is the canonical ledger. Use autometta proposals or $effective/scripts/proposals.sh, or set PROPOSALS_LEDGER_PATH to name a ledger."
}

read_ledger() {
  python3 - "$@" <<'PY'
import argparse
import json
import os
import re
import subprocess
import sys
import unicodedata
from collections import Counter
from datetime import datetime, timedelta, timezone
from pathlib import Path

NEEDS = {
    "proposed": ["title", "kind", "target", "change", "evidence"],
    "approved": ["note"],
    "rejected": ["note"],
    "merged": ["into"],
    "carded": ["stage_id"],
    "landed": ["commit"],
    "dismissed": ["evidence", "note"],
    "recurred": ["evidence"],
}
ADVICE_FIELDS = {"advice", "applies_to", "capability", "share_advice"}
ONLY_ON_PROPOSED = {"title", "kind", "target", "change"} | ADVICE_FIELDS
EVIDENCE_EVENTS = {"proposed", "dismissed", "recurred"}
LEGAL = {
    None: {"proposed", "dismissed"},
    "proposed": {"approved", "rejected", "merged", "recurred"},
    "approved": {"carded", "landed", "rejected", "recurred"},
    "carded": {"landed", "rejected", "recurred"},
    "rejected": set(),
    "merged": set(),
    "landed": set(),
    "dismissed": set(),
}

ID = re.compile(r"P-[0-9]{8}-[0-9a-f]{4}")
RECORDED_AT = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")
COMMIT = re.compile(r"[0-9a-f]{7,40}")
PATH = re.compile(r"[A-Za-z0-9._/-]+")
TAG = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")
LIMIT = 300
HEADER = "\n\n## Prior lessons (evidence only)\n"


def path_parts(value):
    if not PATH.fullmatch(value):
        return ()
    parts = tuple(value[:-1].split("/") if value.endswith("/") else value.split("/"))
    return parts if all(part not in ("", ".", "..") for part in parts) else ()


def quoted(value):
    return json.dumps(value, ensure_ascii=False)


def advice_row(pid, advice):
    return f"- {pid}: {quoted(advice)}\n"


def validate_advice(rec):
    if "advice" in rec:
        advice = rec["advice"]
        if not advice.strip() or not advice.isprintable() or len(advice.encode("utf-8")) > 240:
            raise ValueError("advice must be one printable line of at most 240 UTF-8 bytes")
        if len((HEADER + advice_row(rec["id"], advice) + "\n").encode("utf-8")) > LIMIT:
            raise ValueError("quoted advice does not fit the 300-byte advisory block")
    if "applies_to" in rec and not path_parts(rec["applies_to"]):
        raise ValueError("applies-to must be a concrete repo-relative file or directory")
    if "capability" in rec and not TAG.fullmatch(rec["capability"]):
        raise ValueError("capability must be a single tag using letters, digits, dots, underscores or hyphens")
    if "share_advice" in rec and not isinstance(rec["share_advice"], bool):
        raise ValueError("share-advice must be boolean")
    if rec.get("share_advice") and ("advice" not in rec or not {"applies_to", "capability"} & rec.keys()):
        raise ValueError("share-advice needs advice and at least one selector")


def validate(rec, latest):
    pid, event = rec["id"], rec["event"]
    if not ID.fullmatch(pid) or not RECORDED_AT.fullmatch(rec["recorded_at"]):
        raise ValueError("invalid proposal id or recorded time")
    for field in NEEDS[event]:
        if field not in rec:
            raise ValueError(f"{event} needs {field!r}")
    if event != "proposed":
        stray = ONLY_ON_PROPOSED & set(rec)
        if stray:
            raise ValueError(f"{sorted(stray)[0]!r} belongs on the proposed event only")
    if event not in EVIDENCE_EVENTS and "evidence" in rec:
        raise ValueError("'evidence' belongs on proposed, dismissed or recurred events only")
    if event == "recurred" and {"into", "commit"} & rec.keys():
        raise ValueError("'into' and 'commit' do not belong on recurred events")
    for key in ("target", "evidence"):
        if key in rec:
            vals = rec[key]
            if not isinstance(vals, list) or not vals or not all(isinstance(v, str) and v for v in vals):
                raise ValueError(f"{key} must be a non-empty list of strings")
            if key == "target" and any(v.startswith("/") for v in vals):
                raise ValueError("target paths must be repo-relative")
    if event == "merged" and rec["into"] == pid:
        raise ValueError("a proposal cannot merge into itself")
    if event == "merged" and rec["into"] not in latest:
        raise ValueError(f"merge target {rec['into']} is not a known proposal")
    current = latest.get(pid, {}).get("event")
    if event not in LEGAL[current]:
        raise ValueError(f"{pid} cannot go from {current or 'nothing'} to {event}")


def load_proposals(ledger, lint=False):
    opened, latest = {}, {}
    recurrences = Counter()
    if not ledger.is_file():
        raise OSError("proposal ledger is unavailable")
    for lineno, raw in enumerate(ledger.read_text(encoding="utf-8").split("\n"), 1):
        if not raw.strip():
            continue
        try:
            rec = json.loads(raw)
            validate(rec, latest)
            if lint:
                validate_advice(rec)
        except (ValueError, KeyError, TypeError, AttributeError) as exc:
            raise ValueError(f"line {lineno}: {exc}") from exc
        pid = rec["id"]
        if rec["event"] == "proposed":
            opened[pid] = rec
        if rec["event"] == "recurred":
            recurrences[pid] += 1
        else:
            latest[pid] = rec
    return opened, latest, recurrences


def load_review_record(path):
    try:
        record = json.loads(path.read_text(encoding="utf-8")) if path and path.is_file() else {}
    except (OSError, ValueError, RecursionError):
        return {}
    if isinstance(record, dict) and all(
        ID.fullmatch(pid) and type(count) is int and count >= 0
        for pid, count in record.items()
    ):
        return record
    return {}


def review_due(ledger, seen_path):
    opened, latest, recurrences = load_proposals(ledger)
    seen = load_review_record(seen_path)
    cutoff = datetime.now(timezone.utc) - timedelta(hours=72)
    undecided, recurring, aged = [], [], []
    fresh_count = 0
    for pid in sorted(opened, key=lambda pid: opened[pid]["recorded_at"]):
        if latest[pid]["event"] != "proposed":
            continue
        proposal = opened[pid]
        count = recurrences[pid]
        undecided.append(dict(id=pid, kind=proposal["kind"], title=proposal["title"], recurrences=count))
        if pid not in seen or count > seen[pid]:
            fresh_count += 1
            if count:
                recurring.append(pid)
        if pid not in seen:
            recorded_at = datetime.strptime(proposal["recorded_at"], "%Y-%m-%dT%H:%M:%SZ")
            if recorded_at.replace(tzinfo=timezone.utc) <= cutoff:
                aged.append(pid)

    reasons = []
    if fresh_count >= 10:
        reasons.append(f"count: {fresh_count} undecided")
    if recurring:
        reasons.append("recurrence: " + " ".join(recurring))
    if aged:
        reasons.append("age: " + " ".join(aged))
    return dict(reasons=reasons, undecided=undecided)


def card_selectors(text):
    paths, tags = set(), set()
    section, fence, in_comment = "", "", False
    for line in text.splitlines():
        if in_comment:
            in_comment = "-->" not in line
            continue
        delimiter = re.match(r"^\s*(`{3,}|~{3,})", line)
        if delimiter:
            marker = delimiter[1]
            if not fence:
                fence = marker
            elif marker.startswith(fence) and line.strip() == marker:
                fence = ""
            continue
        if fence:
            continue
        if "<!--" in line:
            in_comment = "-->" not in line
            line = line.split("<!--", 1)[0].rstrip()
        heading = re.match(r"^#{1,6}\s+(.+)", line)
        if heading:
            section = re.sub(r"\s+\([^()]*\)$", "", heading[1].strip(), count=1)
            continue
        metadata = re.fullmatch(r"- \*\*(Path claims|Capabilities):\*\*\s*(.*)", line)
        if metadata:
            name, values = metadata.groups()
        elif section in ("Path claims", "Capabilities"):
            name, values = section, re.sub(r"^\s*[-*+]\s+", "", line)
        elif section == "Constraints" and (claim := re.fullmatch(r"[ \t]*Path claims:(.*)", line)):
            values = claim[1].rstrip()
            # One closing full stop is sentence punctuation unless it sits inside backticks.
            if values.endswith(".") and values.count("`") % 2 == 0:
                values = values[:-1]
            name = "Path claims"
        else:
            if section in ("Inputs", "Deliverables"):
                candidates = re.findall(r"`([^`\n]+)`", line)
                item = re.match(r"^\s*(?:[-*+]|\d+\.)\s+([A-Za-z0-9._/-]+)(?=\s|$)", line)
                if item and ("/" in item[1] or "." in item[1] or line.endswith(item[1])):
                    candidates.append(item[1])
                for candidate in candidates:
                    parts = path_parts(re.sub(r":\d+(?:-\d+)?$", "", candidate))
                    if parts:
                        paths.add(parts)
            continue
        for token in values.split(","):
            token = token.strip().strip("`")
            if name == "Capabilities" and TAG.fullmatch(token):
                tags.add(token)
            elif name == "Path claims" and (parts := path_parts(token)):
                paths.add(parts)
    return paths, tags


def git(repo, *args):
    if not (repo / ".git").exists():
        return None
    env = {key: val for key, val in os.environ.items() if key not in {
        "GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
        "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_INDEX_FILE", "GIT_NAMESPACE",
    }}
    env["GIT_NO_LAZY_FETCH"] = "1"
    env["GIT_ALLOW_PROTOCOL"] = ""
    try:
        return subprocess.run(["git", "--no-replace-objects", "-C", str(repo), *args],
                              env=env, capture_output=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None


def git_common_dir(repo):
    result = git(repo, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir")
    if result is not None and result.returncode == 0:
        top, common = os.fsdecode(result.stdout).splitlines()
        if Path(top).resolve() == repo:
            return Path(common).resolve()
    return None


def source_keys(repo, registry):
    registered = [(key, Path(path).resolve()) for key, path in registry if Path(path).is_absolute()]
    keys = {key for key, root in registered if repo == root}
    result = git(repo, "worktree", "list", "--porcelain", "-z")
    if result is not None and result.returncode == 0:
        # A common directory alone does not prove a checkout is a registered worktree.
        worktrees = {Path(os.fsdecode(field[9:])).resolve()
                     for field in result.stdout.split(b"\0") if field.startswith(b"worktree ")}
        common = git_common_dir(repo)
        if common is not None and repo in worktrees:
            keys.update(key for key, root in registered if root in worktrees and git_common_dir(root) == common)
    return keys


def is_ancestor(repo, commit, version):
    result = git(repo, "merge-base", "--is-ancestor", commit, version)
    return result is not None and result.returncode == 0


def vendor_stamp(repo):
    try:
        lines = (repo / ".autometta-vendor").read_text(encoding="utf-8").splitlines()
    except (OSError, ValueError):
        return "", set()
    version = next((line.partition(":")[2].strip() for line in lines if line.startswith("vendored_from:")), "")
    return version, {line.partition(":")[2].strip() for line in lines if line.startswith("file:")}


def retired(proposal, event, repo, source_repo, vendor):
    commit = event.get("commit", "")
    if event["event"] != "landed" or not COMMIT.fullmatch(commit):
        return False
    if is_ancestor(repo, commit, "HEAD"):
        return True
    version, files = vendor
    return (COMMIT.fullmatch(version) is not None and set(proposal["target"]) <= files
            and is_ancestor(source_repo, commit, version))


def specificity(proposal, paths, tags):
    selector = path_parts(proposal.get("applies_to", ""))
    scores = [(2, 0)] if proposal.get("capability") in tags else []
    if selector:
        for path in paths:
            depth = min(len(selector), len(path))
            if selector[:depth] == path[:depth]:
                scores.append((3 if selector == path else 1, depth))
    return max(scores, default=(0, 0))


def matching_lessons(ledger, repo, card_text, source_repo, registry, role, json_output):
    opened, latest, _ = load_proposals(ledger)
    paths, tags = ((), {"orchestration"}) if role == "orchestrator" else card_selectors(card_text)
    uncapped = role == "orchestrator" and json_output
    keys = source_keys(repo, registry)
    vendor = vendor_stamp(repo)
    candidates = []
    for pid, proposal in opened.items():
        source_key = proposal.get("repo", "autometta")
        if not isinstance(source_key, str) or not proposal.get("advice"):
            continue
        same_repo = source_key in keys
        if not same_repo and proposal.get("share_advice") is not True:
            continue
        event = latest[pid]
        if event["event"] in ("rejected", "merged", "dismissed"):
            continue
        try:
            validate_advice(proposal)
        except (ValueError, TypeError, AttributeError):
            continue
        score = specificity(proposal, paths, tags)
        if score[0] and not retired(proposal, event, repo, source_repo, vendor):
            candidates.append((same_repo, score, proposal))
    candidates.sort(key=lambda candidate: candidate[2]["id"])
    candidates.sort(key=lambda candidate: (candidate[0], candidate[1], candidate[2]["recorded_at"]), reverse=True)

    entries, rows, seen = [], [], set()
    remaining = LIMIT - len(HEADER.encode("utf-8")) - 1
    for same_repo, _, proposal in candidates:
        pid, advice = proposal["id"], proposal["advice"].strip()
        normalised = " ".join(unicodedata.normalize("NFC", advice).casefold().split())
        row = advice_row(pid, advice)
        size = len(row.encode("utf-8"))
        if normalised in seen:
            continue
        if not uncapped and size > remaining:
            if role == "orchestrator":
                seen.add(normalised)
            continue
        entry = {"id": pid, "advice": advice}
        if role == "author" and same_repo:
            # Local author output adds references outside the dispatch budget.
            ref = next((ref for ref in proposal["evidence"] if ref.isprintable()), None)
            if ref:
                entry["evidence"] = ref
                row += f"  Evidence: {quoted(ref)}\n"
        entries.append(entry)
        rows.append(row)
        seen.add(normalised)
        remaining -= size
        if not uncapped and len(entries) == 3:
            break
    return entries, HEADER + "".join(rows) + "\n" if rows else ""


ledger, mode, *arguments = sys.argv[1:]
if mode == "lint":
    try:
        _, latest, _ = load_proposals(Path(ledger), lint=True)
    except (OSError, ValueError) as exc:
        print(f"FAIL proposals ledger {exc}", file=sys.stderr)
        raise SystemExit(1)
    print(f"PASS proposals ledger: {len(latest)} proposal{'' if len(latest) == 1 else 's'}")
elif mode == "due":
    parser = argparse.ArgumentParser(prog="proposals.sh due", allow_abbrev=False)
    parser.add_argument("--seen", type=Path)
    args = parser.parse_args(arguments)
    try:
        print(json.dumps(review_due(Path(ledger), args.seen)))
    except (OSError, ValueError, RecursionError) as exc:
        print(f"proposals: {exc}", file=sys.stderr)
        raise SystemExit(1)
else:
    source_repo, count, *arguments = arguments
    count = int(count)
    registry = list(zip(arguments[:count:2], arguments[1:count:2]))
    parser = argparse.ArgumentParser(prog="autometta lessons match", allow_abbrev=False)
    parser.add_argument("repo", type=Path)
    parser.add_argument("card", type=Path, nargs="?")
    parser.add_argument("--role", choices=("author", "worker", "verifier", "orchestrator"), required=True)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(arguments[count:])
    if args.role == "orchestrator" and args.card is not None:
        parser.error("the orchestrator role takes no CARD")
    if args.role != "orchestrator" and args.card is None:
        parser.error(f"the {args.role} role requires a CARD")
    try:
        repo = args.repo.resolve(strict=True)
        if not repo.is_dir() or (args.card is not None and not args.card.is_file()):
            raise ValueError("REPO must be a directory and CARD a regular file")
        card = args.card.read_text(encoding="utf-8") if args.card is not None else None
    except (OSError, ValueError, RuntimeError) as exc:
        parser.error(str(exc))
    try:
        entries, block = matching_lessons(Path(ledger), repo, card, Path(source_repo), registry, args.role, args.json)
    except (OSError, ValueError, RuntimeError, TypeError):
        entries, block = [], ""
    output = json.dumps(entries, ensure_ascii=False) + "\n" if args.json else block
    sys.stdout.buffer.write(output.encode("utf-8"))
PY
}

now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

require_agent() {
  agent="${agent:-${AUTOMETTA_AGENT:-}}"
  [[ -n "$agent" ]] || die "no agent identity: pass --agent or set AUTOMETTA_AGENT (from agent-whoami)"
}

mint_id() {
  local day hex
  day="$(date -u +%Y%m%d)"
  hex="$(python3 -c 'import secrets; print(secrets.token_hex(2))')"
  printf 'P-%s-%s\n' "$day" "$hex"
}

mint_unused_id() {
  local new_id
  new_id="$(mint_id)"
  while [[ -f "$ledger_path" ]] && grep -q "\"id\":\"$new_id\"" "$ledger_path"; do new_id="$(mint_id)"; done
  printf '%s\n' "$new_id"
}

# Every repo path in the subscriber registry, enabled or not: a repo disabled
# after this week's run still holds this week's verifier artefacts.
subscriber_entries() {
  # shellcheck source=./subscribers.sh
  source "$script_dir/subscribers.sh"
  local file key path
  while IFS= read -r file; do
    [[ -n "$file" ]] || continue
    key="${file##*/}"
    path="$(read_subscriber_field "$file" repo_path)"
    [[ -n "$path" ]] && printf '%s\0%s\0' "${key%.yaml}" "$path"
  done < <(sort_subscribers)
}

# HARNESS: lines in subscriber verifier artefacts that no proposed, dismissed
# or recurred event cites. A citation names the artefact as repo-relative
# evidence under the same repo, and counts only if it was recorded after the
# artefact's completion time: a stage re-verified since its line was lifted is
# new. That time is the harness observation recorded in the stage's
# verifier_completed_receipt when it names this dispatch and the SHA-256 of this
# report's bytes, else the report's own ran_at (a legacy report, or one
# rewritten since it was observed).
list_unlifted() {
  local repos=()
  local path
  while IFS= read -r -d '' _ && IFS= read -r -d '' path; do
    repos+=("$path")
  done < <(subscriber_entries)
  python3 - "$ledger_path" "$(basename "$ledger_root")" ${repos[@]+"${repos[@]}"} <<'PY'
import hashlib, json, subprocess, sys
from datetime import datetime
from pathlib import Path

ledger, own_repo, roots = Path(sys.argv[1]), sys.argv[2], sys.argv[3:]

def when(value):
    try:
        return datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except ValueError:
        return None

def stage_receipts(root_path):
    state = root_path / "state" / "state.yaml"
    if not state.is_file():
        return {}
    try:
        doc = json.loads(subprocess.run(["yq", "-o=json", ".", str(state)], capture_output=True,
                                        text=True, check=True).stdout)
    except (OSError, ValueError, subprocess.CalledProcessError):
        try:
            doc = json.loads(state.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {}
    stages = doc.get("stages") if isinstance(doc, dict) else None
    return {s["id"]: s for s in stages if isinstance(s, dict) and "id" in s} if isinstance(stages, list) else {}

def completed_at(stage, rel, data, digest):
    stage = stage or {}
    receipt = stage.get("verifier_completed_receipt")
    observed = when(stage.get("verifier_completed_at"))
    dispatch = f"{stage.get('verifier_attempts') or 0}:{stage.get('verifier_started_at') or ''}"
    if isinstance(receipt, dict) and observed is not None and receipt.get("artefact") == rel \
            and receipt.get("dispatch") == dispatch and receipt.get("sha256") == digest \
            and receipt.get("reported_at") == data.get("ran_at"):
        return observed
    return when(data.get("ran_at"))

citations = []
if ledger.is_file():
    for raw in ledger.read_text(encoding="utf-8").splitlines():
        if not raw.strip():
            continue
        rec = json.loads(raw)
        if rec.get("event") not in ("proposed", "dismissed", "recurred"):
            continue
        for ref in rec.get("evidence", []):
            citations.append((rec.get("repo") or own_repo, ref, when(rec["recorded_at"])))

def is_cited(repo, rel, ran_at):
    for cited_repo, ref, at in citations:
        if cited_repo != repo:
            continue
        if ref != rel and not ref.startswith((rel + "#", rel + ":")):
            continue
        if ran_at is None or at is None or at >= ran_at:
            return True
    return False

seen = set()
for root in roots:
    root_path = Path(root)
    if not root_path.is_dir() or root_path.resolve() in seen:
        continue
    seen.add(root_path.resolve())
    repo = root_path.name
    receipts = stage_receipts(root_path)
    for artefact in sorted((root_path / "state" / "verifiers").glob("*.json")):
        if artefact.name.endswith((".as-written.json", "-classify.json")):
            continue
        try:
            raw = artefact.read_bytes()
            data = json.loads(raw.decode("utf-8"))
        except (OSError, ValueError):
            continue
        digest = hashlib.sha256(raw).hexdigest()
        if not isinstance(data, dict):
            continue
        findings = data.get("additional_findings")
        if isinstance(findings, list):
            findings = "\n".join(str(item) for item in findings)
        if not isinstance(findings, str):
            continue
        harness = [line.strip() for line in findings.splitlines() if line.strip().startswith("HARNESS:")]
        rel = f"state/verifiers/{artefact.name}"
        stage = data.get("stage_id") or artefact.stem
        if not harness or is_cited(repo, rel, completed_at(receipts.get(stage), rel, data, digest)):
            continue
        for line in harness:
            print(f"{repo}\t{stage}\t{rel}\t{line}")
PY
}

csv_to_json_array() {
  printf '%s' "$1" | tr ',' '\n' | sed 's/^ *//;s/ *$//' | jq -R . | jq -sc .
}

current_status() {
  local pid="$1"
  [[ -f "$ledger_path" ]] || return 1
  jq -r --arg id "$pid" 'select(.id == $id and .event != "recurred") | .event' "$ledger_path" | tail -1 | grep . || return 1
}

transition() {
  local event="$1" pid="$2"; shift 2
  local extra="$1"
  require_agent
  current_status "$pid" >/dev/null || die "unknown proposal id: $pid"
  local line
  line="$(jq -nc --arg id "$pid" --arg event "$event" --arg agent "$agent" --arg at "$(now_utc)" \
    --argjson extra "$extra" '{id:$id, event:$event, agent:$agent, recorded_at:$at} + $extra')"
  append_line "$line" "$event refused for $pid"
  printf '%s %s\n' "$pid" "$event"
}

[[ $# -ge 1 ]] || usage
verb="$1"; shift
if [[ "$verb" == match ]]; then
  match_lessons "$@"
  exit
elif [[ "$verb" == due ]]; then
  read_ledger "$ledger_path" due "$@"
  exit
fi
agent=""
title="" kind="" target="" change="" evidence="" repo="" stage="" run="" note="" into="" commit=""
advice="" applies_to="" capability="" share_advice=false
status_filter="open"
pid=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --agent|--title|--kind|--target|--change|--evidence|--repo|--stage|--run|--note|--into|--commit|--status)
      [[ $# -ge 2 ]] || usage_error "$1 needs a value"
      if [[ "$verb" == recur ]]; then
        case "$1" in
          --agent|--evidence|--repo|--stage|--run|--note) [[ -n "$2" ]] || usage_error "$1 needs a value" ;;
          *) usage_error "$1 does not belong on recur" ;;
        esac
      fi
      case "$1" in
        --agent) agent="$2" ;;      --title) title="$2" ;;   --kind) kind="$2" ;;
        --target) target="$2" ;;    --change) change="$2" ;; --evidence) evidence="$2" ;;
        --repo) repo="$2" ;;        --stage) stage="$2" ;;   --run) run="$2" ;;
        --note) note="$2" ;;        --into) into="$2" ;;     --commit) commit="$2" ;;
        --status) status_filter="$2" ;;
      esac
      shift 2 ;;
    --advice|--applies-to|--capability)
      [[ "$verb" == add ]] || usage_error "$1 belongs on add"
      [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || usage_error "$1 needs a value"
      case "$1" in
        --advice) advice="$2" ;;
        --applies-to) applies_to="$2" ;;
        --capability) capability="$2" ;;
      esac
      shift 2 ;;
    --share-advice)
      [[ "$verb" == add ]] || usage_error "$1 belongs on add"
      share_advice=true
      shift ;;
    -h|--help) usage ;;
    -*) usage_error "unknown option: $1" ;;
    *)
      [[ -z "$pid" ]] || usage_error "unexpected argument: $1"
      pid="$1"; shift ;;
  esac
done

case "$verb" in
  add|recur|approve|reject|merge|card|land|dismiss) guard_ledger_write ;;
esac

case "$verb" in
  add)
    require_agent
    [[ -n "$title" && -n "$kind" && -n "$target" && -n "$change" && -n "$evidence" ]] \
      || usage_error "add needs --title, --kind, --target, --change and --evidence"
    new_id="$(mint_unused_id)"
    line="$(jq -nc --arg id "$new_id" --arg agent "$agent" --arg at "$(now_utc)" \
      --arg title "$title" --arg kind "$kind" --arg change "$change" \
      --argjson target "$(csv_to_json_array "$target")" \
      --argjson evidence "$(csv_to_json_array "$evidence")" \
      --arg advice "$advice" --arg applies_to "$applies_to" --arg capability "$capability" \
      --argjson share_advice "$share_advice" \
      --arg repo "$repo" --arg stage "$stage" --arg run "$run" '
      {id:$id, event:"proposed", agent:$agent, recorded_at:$at,
       title:$title, kind:$kind, target:$target, change:$change, evidence:$evidence}
      + (if $repo != "" then {repo:$repo} else {} end)
      + (if $stage != "" then {stage_id:$stage} else {} end)
      + (if $run != "" then {run_id:$run} else {} end)
      + (if $advice != "" then {advice:$advice} else {} end)
      + (if $applies_to != "" then {applies_to:$applies_to} else {} end)
      + (if $capability != "" then {capability:$capability} else {} end)
      + (if $share_advice then {share_advice:true} else {} end)')"
    append_line "$line" 'add refused'
    printf '%s\n' "$new_id"
    ;;
  recur)
    [[ -n "$pid" && -n "$evidence" ]] || usage_error "recur needs <id> --evidence"
    [[ "$evidence" != *, ]] || die "evidence must be a non-empty list of strings"
    transition recurred "$pid" "$(jq -nc \
      --argjson evidence "$(csv_to_json_array "$evidence")" \
      --arg repo "$repo" --arg stage "$stage" --arg run "$run" --arg note "$note" '
      {evidence:$evidence}
      + (if $repo != "" then {repo:$repo} else {} end)
      + (if $stage != "" then {stage_id:$stage} else {} end)
      + (if $run != "" then {run_id:$run} else {} end)
      + (if $note != "" then {note:$note} else {} end)')"
    ;;
  list)
    [[ -z "$pid" ]] || usage_error "list takes no id"
    case "$status_filter" in
      proposed|approved|rejected|merged|carded|landed|dismissed|open|all) ;;
      *) usage_error "unknown --status: $status_filter" ;;
    esac
    [[ -f "$ledger_path" ]] || exit 0
    jq -rs --arg want "$status_filter" '
      group_by(.id) | map({
        id: .[0].id, title: (.[0].title // .[0].note), kind: (.[0].kind // "-"),
        proposed_at: .[0].recorded_at,
        status: ([.[] | select(.event != "recurred") | .event] | last),
        stage: ([.[] | select(.event != "recurred") | .stage_id // empty] | last // "-"),
        recurrences: ([.[] | select(.event == "recurred")] | length)
      })
      | sort_by(.proposed_at)
      | map(select(
          $want == "all"
          or ($want == "open" and (.status == "proposed" or .status == "approved" or .status == "carded"))
          or .status == $want))
      | .[] | "\(.id)\t\(.status)\t\(.kind)\t\(.stage)\t\(.title)\t\(.recurrences)"' "$ledger_path"
    ;;
  show)
    [[ -n "$pid" ]] || usage_error "show needs an id"
    current_status "$pid" >/dev/null || die "unknown proposal id: $pid"
    jq -c --arg id "$pid" 'select(.id == $id)' "$ledger_path"
    ;;
  approve)
    [[ -n "$pid" && -n "$note" ]] || usage_error "approve needs <id> --note"
    transition approved "$pid" "$(jq -nc --arg n "$note" '{note:$n}')"
    ;;
  reject)
    [[ -n "$pid" && -n "$note" ]] || usage_error "reject needs <id> --note"
    transition rejected "$pid" "$(jq -nc --arg n "$note" '{note:$n}')"
    ;;
  merge)
    [[ -n "$pid" && -n "$into" ]] || usage_error "merge needs <id> --into <id>"
    transition merged "$pid" "$(jq -nc --arg i "$into" --arg n "$note" '{into:$i} + (if $n != "" then {note:$n} else {} end)')"
    ;;
  card)
    [[ -n "$pid" && -n "$stage" ]] || usage_error "card needs <id> --stage <stage-id>"
    transition carded "$pid" "$(jq -nc --arg s "$stage" --arg n "$note" '{stage_id:$s} + (if $n != "" then {note:$n} else {} end)')"
    ;;
  land)
    [[ -n "$pid" && -n "$commit" ]] || usage_error "land needs <id> --commit <sha>"
    transition landed "$pid" "$(jq -nc --arg c "$commit" --arg n "$note" '{commit:$c} + (if $n != "" then {note:$n} else {} end)')"
    ;;
  dismiss)
    require_agent
    [[ -z "$pid" ]] || usage_error "dismiss takes no id"
    [[ -n "$repo" && -n "$evidence" && -n "$note" ]] \
      || usage_error "dismiss needs --repo, --evidence and --note"
    new_id="$(mint_unused_id)"
    line="$(jq -nc --arg id "$new_id" --arg agent "$agent" --arg at "$(now_utc)" \
      --arg repo "$repo" --arg stage "$stage" --arg note "$note" \
      --argjson evidence "$(csv_to_json_array "$evidence")" '
      {id:$id, event:"dismissed", agent:$agent, recorded_at:$at,
       repo:$repo, evidence:$evidence, note:$note}
      + (if $stage != "" then {stage_id:$stage} else {} end)')"
    append_line "$line" 'dismiss refused'
    printf '%s dismissed\n' "$new_id"
    ;;
  unlifted)
    [[ -z "$pid" ]] || usage_error "unlifted takes no id"
    list_unlifted
    ;;
  lint)
    [[ -z "$pid" ]] || ledger_path="$pid"
    if [[ ! -f "$ledger_path" ]]; then
      printf 'PASS %s: no ledger yet (0 proposals)\n' "$ledger_path"
      exit 0
    fi
    lint_ledger
    ;;
  *) usage_error "unknown verb: $verb" ;;
esac
