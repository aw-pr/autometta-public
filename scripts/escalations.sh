#!/usr/bin/env bash

escalations_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./resolve-root.sh
source "$escalations_script_dir/resolve-root.sh"
# shellcheck source=./alert-statuses.sh
source "$escalations_script_dir/alert-statuses.sh"

escalations_dir() {
  printf '%s\n' "${AUTOMETTA_ESCALATIONS:-$(autometta_controller_home)/escalations}"
}

escalation_write() (
  local repo="$1" stage="$2" kind="$3" summary="$4" detail="${5:-}" admission="${6:-}"
  local dir stamp created base path tmp envelope verifier suffix=1
  local stage_row="" recorded="" alert facts episode="" binding_tmp=""
  dir="$(escalations_dir)" || return 1
  mkdir -p "$dir/pending" "$dir/processed" || return 1
  stamp="$(date -u +%Y%m%dT%H%M%SZ)" || return 1
  created="$(date -u +%Y-%m-%dT%H:%M:%SZ)" || return 1
  base="$stamp-$(basename "$repo")-${stage:-run}-$kind"
  tmp="$(mktemp "$dir/pending/.write.XXXXXX")" || return 1
  trap 'rm -f "$tmp"; if [[ -n "$binding_tmp" ]]; then rm -f "$binding_tmp"; fi' EXIT

  if [[ -n "$stage" ]]; then
    if [[ -f "$repo/state/state.yaml" ]]; then
      stage_row="$(yq -o=json '.' "$repo/state/state.yaml" 2>/dev/null \
        | jq -c --arg id "$stage" '.stages[]? | select(.id == $id)')" || stage_row=""
      recorded="$(jq -r '.verifier_artefact // empty' <<<"$stage_row")" || recorded=""
    fi
    verifier="${recorded:-state/verifiers/$stage.json}"
    [[ "$verifier" == /* ]] || verifier="$repo/$verifier"
  fi
  if [[ -n "$stage_row" || "$kind" == halted ]]; then
    episode="$(python3 -B - "$escalations_script_dir/lib" "$repo" "$stage" "$kind" "$created" \
      3<<<"$stage_row" <<'PY'
import json
import os
from pathlib import Path
import sys

sys.path.insert(0, sys.argv[1])
from lifecycle_events import read_wake_state
from wakeups import epoch, escalation_episode

repo, stage, kind, created = sys.argv[2:]
try:
    with os.fdopen(3) as snapshot:
        state = ({"stages": [json.load(snapshot)]} if stage
                 else read_wake_state(repo, "run_blocked"))
    resolved = escalation_episode(str(Path(repo).resolve()), stage, kind, state)
    if resolved and epoch(created) >= int(resolved[1]):
        print(json.dumps(resolved[0]["id"]))
except (OSError, TypeError, ValueError, RuntimeError):
    pass
PY
    )" || episode=""
  fi

  {
    printf '%s\n' '---'
    jq -nr --arg repo "$repo" --arg stage "$stage" --arg kind "$kind" --arg created "$created" \
      '{repo:$repo, stage:$stage, kind:$kind, created:$created}
       | to_entries[] | "\(.key): \(.value | tojson)"' || return 1
    printf '%s\n\n%s\n' '---' "$summary"
    if [[ -n "$stage" ]]; then
      for alert in "${AUTOMETTA_ALERT_STAGE_STATUSES[@]}"; do
        [[ "$kind" == "$alert" ]] || continue
        facts="$(python3 -B - "$escalations_script_dir/lib" "$repo" "$stage" "$verifier" "$kind" \
          3<<<"$stage_row" <<'PY'
import json
import os
from pathlib import Path
import re
import sys

sys.path.insert(0, sys.argv[1])
from attempt_ledger import cost_rows, read
from reassessment import RECOVERY_ATTEMPTS_DEFAULT, failure_details, field, fixer_rounds_used


def attempt_fact(repo, stage, row):
    try:
        recorded = row.get("card")
        if recorded:
            card = repo / recorded
        else:
            candidates = (repo / directory / f"{stage}.md" for directory in
                          ("stage-cards", "docs/stages", "examples/self-host"))
            card = next(path for path in candidates if path.exists())
        metadata = card.read_text(encoding="utf-8")
    except (OSError, StopIteration, TypeError, ValueError):
        return "unavailable"

    values = []
    for name in ("Recovery attempt", "Recovery attempts"):
        try:
            value = field(metadata, name)
        except ValueError:
            return f"malformed {name}"
        if value and not re.fullmatch(r"[1-9][0-9]{0,5}", value):
            return f"malformed {name}"
        values.append(value)

    attempt, limit = values
    defaults = []
    if not attempt:
        defaults.append("attempt")
    if not limit:
        defaults.append("limit")
    attempt = int(attempt or 1)
    limit = int(limit or RECOVERY_ATTEMPTS_DEFAULT)
    fact = f"{attempt} of {limit}, {max(0, limit - attempt)} left"
    if defaults:
        fact += f" (default {' and '.join(defaults)})"

    try:
        starts = sum(row.get("event") == "worker_started" for row in read(repo, stage))
    except (OSError, ValueError, RecursionError):
        return fact
    if starts and starts != attempt:
        fact += f"\nWorker starts: {starts} recorded, card says attempt {attempt}"
    return fact


def pin_fact(row):
    if row is None:
        return "unavailable"
    branch = row.get("wip_branch")
    commit = row.get("wip_commit")
    started = row.get("wip_worker_started_at")
    if branch and commit and started and started == row.get("started_at"):
        return f"{branch} at {commit}"
    return "not pinned"


def spend_fact(repo, stage):
    usable = unread = total = 0
    try:
        for row in cost_rows(repo):
            if row.get("stage_id") != stage:
                continue
            tokens = row.get("total_tokens")
            if type(tokens) is int and tokens >= 0:
                usable += 1
                total += tokens
            else:
                unread += 1
    except (OSError, RecursionError):
        return "unavailable"
    if not usable:
        return "unavailable"
    prefix = "at least " if unread else ""
    return f"{prefix}{total} tokens"


def criteria_fact(verifier):
    try:
        report = json.loads(verifier.read_bytes())
    except FileNotFoundError:
        return " no verifier artefact"
    except (OSError, ValueError, RecursionError):
        return " unavailable"
    criteria = report.get("criteria") if isinstance(report, dict) else None
    if not isinstance(criteria, list):
        return " unavailable"
    failures = []
    for criterion in criteria:
        if (not isinstance(criterion, dict) or type(criterion.get("id")) is not int
                or not isinstance(criterion.get("name"), str)):
            return " unavailable"
        verdict = criterion.get("verdict")
        if verdict not in ("FAIL", "NOT JUDGED"):
            continue
        failure_class = ("not judged" if verdict == "NOT JUDGED"
                         else failure_details(criterion)["failure_class"] or "unclassified")
        name = " ".join(criterion["name"].split())
        failures.append(f"- {criterion['id']} {failure_class}: {name}")
    return "\n" + "\n".join(failures) if failures else " none"


def environment_guidance(repo, stage, row):
    loop = row.get("fix_loop") or {}
    if (row.get("status") != "verifier_failed" or loop.get("state") != "closed"
            or loop.get("reason") != "environment-reverify"):
        return
    from reassessment import contents, episode, receipt_path
    from referee import plain_path, round_path

    # A later verifier can fail on identical bytes with the old loop still closed.
    try:
        folder = round_path(repo, stage, row["referee_round"])
        decision = contents(plain_path(folder, "decision.json"))
        ref = decision["referee"]
        relative = folder.relative_to(repo)
        if (ref["kind"] != "reverify" or ref["round"] != row["referee_round"]
                or ref["ruling"] != f"{relative}/ruling.json"
                or decision["episode"] != episode(repo, stage, row, receipt_path(repo, stage, row))):
            return
    except (KeyError, OSError, TypeError, ValueError, RecursionError):
        return
    print(f"\nenvironment-reverify. Read the reason in {relative}/ruling.json "
          f"and the evidence in {relative}/evidence.md.")
    print(f"Confirm and record the prerequisite before requesting reassess with {relative}/decision.json.")


repo, stage, verifier = Path(sys.argv[2]), sys.argv[3], Path(sys.argv[4])
with os.fdopen(3) as state:
    try:
        row = json.load(state)
    except (ValueError, RecursionError):
        row = None
rounds = fixer_rounds_used(row or {})
if rounds:
    print("Worker recovery attempts (card only)")
print(f"Attempt: {attempt_fact(repo, stage, row or {})}")
if rounds:
    print(f"Fixer rounds used: {rounds}")
print(f"Pinned: {pin_fact(row)}")
print(f"Spent: {spend_fact(repo, stage)}")
print(f"Failed criteria:{criteria_fact(verifier)}")
if sys.argv[5] == "verifier_failed":
    environment_guidance(repo.resolve(), stage, row or {})
PY
        )" || facts=$'Attempt: unavailable\nPinned: unavailable\nSpent: unavailable\nFailed criteria: unavailable'
        printf '\n%s\n' "$facts"
        break
      done
    fi
    if [[ -n "$admission" ]]; then
      printf '\n%s\n' "$admission"
    fi
    if [[ -n "$detail" ]]; then
      printf '\n'
      cat "$detail" || return 1
    fi
    if [[ -n "$stage" ]]; then
      envelope="$repo/state/envelopes/$stage.json"
      if [[ ! -f "$envelope" && -f "$repo/state/handoffs/$stage.json" ]]; then
        envelope="$repo/state/handoffs/$stage.json"
      fi
      if [[ -f "$envelope" ]]; then
        printf '\nWorker envelope: %s\n' "$envelope"
        jq -r '"status: \(.status // "unknown")\nnotes: \(.notes // "")"' "$envelope" 2>/dev/null \
          || printf 'Worker envelope could not be read as JSON.\n'
      fi
      if [[ -f "$verifier" ]]; then
        printf '\nVerifier artefact: %s\n' "$verifier"
      fi
      for path in "$repo/state/uat/$stage/" "$repo/state/logs/$stage-worker.log" \
        "$repo/state/logs/$stage-verifier.log"; do
        if [[ -e "$path" ]]; then
          printf '\nEvidence: %s\n' "$path"
        fi
      done
    fi
  } > "$tmp" || return 1

  # A hard link publishes a complete file and refuses collisions atomically.
  path="$dir/pending/$base.md"
  while :; do
    if [[ ! -e "$dir/processed/${path##*/}" ]] && ln "$tmp" "$path" 2>/dev/null; then
      break
    fi
    if [[ ! -e "$path" && ! -e "$dir/processed/${path##*/}" ]]; then
      return 1
    fi
    suffix=$((suffix + 1))
    path="$dir/pending/$base-$suffix.md"
  done
  # Pending is scanned recursively by consumers counting escalation files.
  if [[ -n "$episode" ]] && mkdir -p "$dir/.episodes" \
    && binding_tmp="$(mktemp "$dir/.episodes/.write.XXXXXX")"; then
    printf '%s\n' "$episode" >"$binding_tmp" \
      && mv "$binding_tmp" "$dir/.episodes/${path##*/}.json" || true
  fi
  if [[ "${AUTOMETTA_NOTIFY:-1}" != 0 ]]; then
    osascript -e 'on run argv
      display notification (item 1 of argv) with title "Autometta escalation"
    end run' "$summary" >/dev/null 2>&1 || true
  fi
  printf '%s\n' "$path"
)

escalations_scan() (
  local repo="$1" ledger="$1/state/escalated-episodes.json"
  local stages='[]' halt='[]' episodes episode key stage kind summary admission tmp result=0
  [[ -d "$repo/state" ]] || return 0
  if [[ -f "$repo/state/state.yaml" ]]; then
    stages="$(yq -o=json '.' "$repo/state/state.yaml" | jq -c \
      --argjson alerts "$(alert_stage_statuses_json)" '
      [.stages[]? | select(.fix_loop.state != "open")
       | select(.status as $status | $alerts | index($status))
       | {stage:.id, kind:.status, summary:("Stage " + .id + " entered " + .status),
          admission:(if .status == "verifier_failed" and .fix_loop_admission then .fix_loop_admission |
            "No fix loop opened: \(.rule). \(.detail)" + (if (.unclassified | length) > 0 then
              " Unclassified criteria: \(.unclassified | join(", "))." else "" end)
            elif .status == "verifier_failed" and .fix_loop.refusal then
              "Repair refused: \(.fix_loop.refusal)"
            else "" end),
          episode:[.id, .status, .started_at, .verifier_attempts, .stall_marker]}]')" \
      || { stages='[]'; result=1; }
  fi
  if [[ -f "$repo/state/budget.json" ]]; then
    halt="$(jq -c '[select(.halted == true)
      | {stage:"", kind:"halted", summary:("Repo halted: " + (.halt_reason // "unknown")),
         episode:[.halt_reason, .halted_at]}]' "$repo/state/budget.json")" \
      || { halt='[]'; result=1; }
  fi
  episodes="$(jq -nc --argjson stages "$stages" --argjson halt "$halt" '$stages + $halt')" || return 1
  [[ "$episodes" != '[]' ]] || return "$result"
  tmp="$(mktemp "$repo/state/.escalated-episodes.XXXXXX")" || return 1
  trap 'rm -f "$tmp"' EXIT
  if [[ ! -f "$ledger" ]]; then
    printf '[]\n' > "$tmp" && mv "$tmp" "$ledger" || return 1
  fi
  jq -e 'type == "array"' "$ledger" >/dev/null || return 1
  while IFS= read -r episode; do
    key="$(printf '%s\n' "$episode" | jq -c '.episode')" || return 1
    if jq -e --argjson key "$key" 'any(.[]; . == $key)' "$ledger" >/dev/null; then
      continue
    fi
    stage="$(printf '%s\n' "$episode" | jq -r '.stage')" || return 1
    kind="$(printf '%s\n' "$episode" | jq -r '.kind')" || return 1
    summary="$(printf '%s\n' "$episode" | jq -r '.summary')" || return 1
    admission="$(jq -r '.admission // empty' <<<"$episode")" || return 1
    escalation_write "$repo" "$stage" "$kind" "$summary" "" "$admission" >/dev/null || return 1
    jq --argjson key "$key" '. + [$key]' "$ledger" > "$tmp" \
      && mv "$tmp" "$ledger" || return 1
  done < <(printf '%s\n' "$episodes" | jq -c '.[]')
  return "$result"
)

escalations_census() {
  local dir="$1"
  shift
  python3 -B - "$dir/processed" "$@" <<'PY'
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import sys


def census_row(path, escalation_id):
    lines = path.read_text(encoding="utf-8").split("\n")
    if lines[0] != "---":
        raise ValueError("missing front matter")
    try:
        end = lines.index("---", 1)
    except ValueError:
        raise ValueError("unclosed front matter") from None

    fields = {}
    for line in lines[1:end]:
        key, separator, value = line.partition(":")
        key, value = key.strip(), value.strip()
        if not separator or not key:
            raise ValueError("invalid front matter line")
        if key in fields:
            raise ValueError("repeated front matter key")
        fields[key] = json.loads(value) if value.startswith('"') else value

    kind, repo = fields.get("kind"), fields.get("repo")
    if not kind or not repo:
        raise ValueError("missing kind or repo")
    body = lines[end + 1:]
    headline = next((line for line in body if line.strip()), None)
    if headline is None:
        raise ValueError("missing headline")

    note_start = len(body)
    for index, line in enumerate(body):
        if line.startswith("acked: "):
            note_start = index + 1
    note = "\n".join(body[note_start:])
    proposals = dict.fromkeys(re.findall(r"P-[0-9]{8}-[0-9a-f]{4}", note))

    repo = os.path.basename(repo.rstrip("/")) or "/"
    columns = [field.replace("\t", " ") for field in (kind, repo, headline)]
    columns.extend((escalation_id, ",".join(proposals) or "-"))
    if any("\n" in field or "\r" in field or "\t" in field for field in columns):
        raise ValueError("field contains a row delimiter")
    return "\t".join(columns).encode("utf-8")


args = sys.argv[2:]
if len(args) == 2 and args[0] == "--days" and re.fullmatch(r"[0-9]+", args[1]):
    days = args[1].lstrip("0")
else:
    days = ""
if not days or len(days) > 4:
    print("Usage: escalations.sh census --days N (1..9999)", file=sys.stderr)
    sys.exit(2)

cutoff = datetime.now(timezone.utc) - timedelta(days=int(days))
rows = []
result = 0
try:
    paths = list(Path(sys.argv[1]).iterdir())
except FileNotFoundError:
    sys.exit(0)
except OSError as error:
    print(f"census: {error}", file=sys.stderr)
    sys.exit(1)

for path in paths:
    if not path.name.endswith(".md"):
        continue
    escalation_id = path.name[:-3]
    try:
        if path.is_dir():
            continue
        stamp = re.match(r"[0-9]{8}T[0-9]{6}Z", escalation_id)
        if not stamp:
            raise ValueError("missing creation stamp")
        created = datetime.strptime(stamp.group(), "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc)
        if created < cutoff:
            continue
        if not path.is_file():
            raise ValueError("unreadable file")
        rows.append(census_row(path, escalation_id))
    except (OSError, ValueError) as error:
        print(f"census: malformed {escalation_id}: {error}", file=sys.stderr)
        result = 1

for row in sorted(rows):
    sys.stdout.buffer.write(row + b"\n")
sys.exit(result)
PY
}

escalations_main() {
  local command="${1:-}" id="${2:-}" note="${3:-}" dir path
  dir="$(escalations_dir)" || return 1
  case "$command" in
    list)
      [[ -d "$dir/pending" ]] || return 0
      local files=() file
      for file in "$dir/pending"/*.md; do
        [[ ! -f "$file" ]] || files+=("$file")
      done
      [[ ${#files[@]} -gt 0 ]] || return 0
      while IFS= read -r path; do
        file="${path##*/}"
        printf '%s\n' "${file%.md}"
      done < <(ls -1tr "${files[@]}")
      ;;
    show|ack)
      [[ -n "$id" && "$id" != */* && -f "$dir/pending/$id.md" ]] || return 1
      path="$dir/pending/$id.md"
      if [[ "$command" == show ]]; then
        cat "$path"
      else
        mkdir -p "$dir/processed" || return 1
        [[ ! -e "$dir/processed/$id.md" ]] || return 1
        printf '\nacked: %s\n%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$note" >> "$path" || return 1
        mv "$path" "$dir/processed/$id.md" || return 1
        rm -f "$dir/.episodes/$id.md.json" "$dir/pending/.episodes/$id.md.json" || true
      fi
      ;;
    census)
      escalations_census "$dir" "${@:2}"
      ;;
    *)
      printf 'Usage: escalations.sh list | show <id> | ack <id> [note] | census --days N\n' >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  escalations_main "$@"
fi
