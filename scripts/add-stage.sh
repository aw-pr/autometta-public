#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./subscribers.sh
source "$script_dir/subscribers.sh"
# shellcheck source=./vendor-set.sh
source "$script_dir/vendor-set.sh"

log_msg() {
  printf '%s\n' "$1" >&2
}

extract_identity() {
  local card_path="$1"
  local field="$2"
  sed -n "s/^- \\*\\*${field}:\\*\\* //p" "$card_path" | head -n1
}

extract_gate() {
  local card_path="$1"
  local gate_line
  gate_line="$(grep -m1 -E '^- \*\*Gate' "$card_path" || true)"

  if [[ -z "$gate_line" ]]; then
    printf '\t\n'
  elif [[ "$gate_line" =~ ^-\ \*\*Gate:\*\*\ queue-empty([.]([[:space:]].*)?)?$ ]]; then
    printf 'queue_empty\t\n'
  elif [[ "$gate_line" =~ ^-\ \*\*Gate:\*\*\ stage-completed:\ ([0-9]{2,}[a-z]*-[a-z0-9-]+)([.]([[:space:]].*)?)?$ ]]; then
    printf 'stage_completed\t%s\n' "${BASH_REMATCH[1]}"
  else
    log_msg "refusing unparseable Gate line: ${gate_line}"
    exit 1
  fi
}

extract_path_claims() {
  local card_path="$1"
  local claims_line claims_text claim
  claims_line="$(grep -m1 -E '^- \*\*Path claims' "$card_path" || true)"

  if [[ -z "$claims_line" ]]; then
    printf '[]\n'
    return 0
  fi
  if [[ ! "$claims_line" =~ ^-\ \*\*Path\ claims:\*\*\ (.+)$ ]]; then
    log_msg "refusing unparseable Path claims line: ${claims_line}"
    exit 1
  fi
  claims_text="${BASH_REMATCH[1]}"

  local claims_json='[]'
  while IFS= read -r claim; do
    claim="$(printf '%s' "$claim" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s:/*$::')"
    if [[ -z "$claim" || "$claim" = /* || "$claim" =~ (^|/)\.\.?(/|$) \
       || "$claim" =~ // || ! "$claim" =~ ^[A-Za-z0-9._/-]+$ ]]; then
      log_msg "refusing unparseable Path claims line: ${claims_line}"
      exit 1
    fi
    claims_json="$(jq -c --arg claim "$claim" '. + [$claim]' <<<"$claims_json")"
  done < <(printf '%s\n' "$claims_text" | tr ',' '\n')

  if [[ "$(jq 'length' <<<"$claims_json")" == "0" ]]; then
    log_msg "refusing unparseable Path claims line: ${claims_line}"
    exit 1
  fi
  jq -c 'unique' <<<"$claims_json"
}

extract_depends_on() {
  local card_path="$1" lines depends_text dependency depends_json='[]'
  lines="$(grep -E '^- \*\*Depends on:' "$card_path" || true)"
  if [[ -z "$lines" ]]; then
    printf '[]\n'
    return 0
  fi
  if [[ "$(printf '%s\n' "$lines" | wc -l | tr -d ' ')" != "1" ]]; then
    log_msg "refusing duplicate Depends on metadata lines in ${card_path}"
    exit 1
  fi
  if [[ ! "$lines" =~ ^-\ \*\*Depends\ on:\*\*\ (.+)$ ]]; then
    log_msg "refusing unparseable Depends on line: ${lines}"
    exit 1
  fi
  depends_text="${BASH_REMATCH[1]}"
  while IFS= read -r dependency; do
    dependency="$(printf '%s' "$dependency" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    if [[ ! "$dependency" =~ ^[0-9]{2,}[a-z]*-[a-z0-9-]+$ ]]; then
      log_msg "refusing unparseable Depends on line: ${lines}"
      exit 1
    fi
    depends_json="$(jq -c --arg dependency "$dependency" '. + [$dependency]' <<<"$depends_json")"
  done < <(printf '%s\n' "$depends_text" | tr ',' '\n')
  if [[ "$(jq 'length' <<<"$depends_json")" == "0" ]] \
     || [[ "$(jq 'unique | length' <<<"$depends_json")" != "$(jq 'length' <<<"$depends_json")" ]]; then
    log_msg "refusing unparseable or duplicate Depends on line: ${lines}"
    exit 1
  fi
  printf '%s\n' "$depends_json"
}

validate_dependency_graph() {
  local repo_root="$1" state_path="$2" candidate_json="$3" base_branch prospective_state rc=0
  base_branch="$(git -C "$repo_root" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  if [[ -z "$base_branch" ]]; then
    log_msg "refusing dependency card: cannot resolve the target repository base branch"
    exit 1
  fi
  prospective_state="$(mktemp "${TMPDIR:-/tmp}/autometta-dependency-state.XXXXXX")"
  if ! yq -o=json '.' "$state_path" | jq --argjson stage "$candidate_json" '.stages += [$stage]' >"$prospective_state"; then
    rm -f "$prospective_state"
    log_msg "refusing dependency card: could not build prospective queue"
    exit 1
  fi
  "$script_dir/dependency-graph.sh" "$repo_root" "$prospective_state" "$base_branch" >/dev/null || rc=$?
  rm -f "$prospective_state"
  if (( rc != 0 )); then
    log_msg "refusing dependency card: prospective dependency graph is invalid"
    exit 1
  fi
}

# Inspect the queue before the new dependant is appended. A notice is
# informational, so use a subshell and the same claim rules as the tick.
notice_serial_pairs() (
  local repo_root="$1" state_path="$2" stage_id="$3" depends_on_json="$4"
  local pairs head tail head_claims tail_claims
  pairs="$(yq -o=json '.' "$state_path" | jq -r --argjson depends "$depends_on_json" '
    .stages as $rows
    | [$rows[] | (.depends_on // [])[]] as $prerequisites
    | range(0; ($rows | length) - 1) as $i
    | $rows[$i] as $h | $rows[$i + 1] as $t
    | select(($h.status == "pending" or $h.status == "in_progress") and $t.status == "pending")
    | select(($h.path_claims // [] | length) > 0 and ($t.path_claims // [] | length) > 0)
    | select(($h.depends_on // [] | length) == 0 and ($t.depends_on // [] | length) == 0)
    | select(($prerequisites | index($h.id)) == null and ($prerequisites | index($t.id)) == null)
    | select(($depends | index($h.id)) != null or ($depends | index($t.id)) != null)
    | [$h.id, $t.id, ($h.path_claims | tojson), ($t.path_claims | tojson)] | @tsv')" || return 0
  [[ -n "$pairs" ]] || return 0
  source "$script_dir/tick.sh" || return 0
  while IFS=$'\t' read -r head tail head_claims tail_claims; do
    if pipeline_stage_declares_serial "$repo_root" "$state_path" "$head" "" ||
       pipeline_stage_declares_serial "$repo_root" "$state_path" "$tail" "" ||
       pipeline_claims_overlap "$head_claims" "$tail_claims" ||
       pipeline_claims_require_serial "$head_claims" head ||
       pipeline_claims_require_serial "$tail_claims" tail; then
      continue
    fi
    printf 'queueing %s means pipeline pair %s + %s will run serially\n' "$stage_id" "$head" "$tail"
  done <<<"$pairs"
)

extract_stage_id() {
  local card_path="$1"
  local base
  base="$(basename "$card_path")"
  base="${base%.md}"
  if [[ ! "$base" =~ ^[0-9]{2,}[a-z]*-[a-z0-9-]+$ ]]; then
    log_msg "rejecting malformed stage id derived from ${card_path}: ${base}"
    exit 1
  fi
  printf '%s\n' "$base"
}

fresh_card_test() {
  python3 -I - "$@" <<'PY'
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

repo, card = (Path(arg).resolve() for arg in sys.argv[1:3])
stage = sys.argv[3]
git = ["git", "-C", repo]
env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
head = subprocess.check_output([*git, "rev-parse", "--verify", "HEAD"], env=env).decode().strip()
expected = {
    "stage_id": stage,
    "card": card.relative_to(repo).as_posix(),
    "base_commit": head,
    "card_sha256": hashlib.sha256(card.read_bytes()).hexdigest(),
}

worktrees = {repo}
listing = subprocess.run([*git, "worktree", "list", "--porcelain", "-z"],
                         env=env, stdout=subprocess.PIPE)
if listing.returncode == 0:
    prefix = b"worktree "
    worktrees.update(Path(os.fsdecode(field[len(prefix):]))
                     for field in listing.stdout.split(b"\0") if field.startswith(prefix))


def receipt_rank(receipt):
    checked_at = receipt.get("checked_at")
    results = receipt.get("results")
    passes = (isinstance(checked_at, str) and isinstance(results, list) and bool(results)
              and all(isinstance(row, dict) and row.get("status") in ("PASS", "WARN", "GAP")
                      and isinstance(row.get("check"), str) and isinstance(row.get("reason"), str)
                      for row in results))
    utc_seconds = r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z"
    if isinstance(checked_at, str) and re.fullmatch(utc_seconds, checked_at):
        try:
            datetime.strptime(checked_at, "%Y-%m-%dT%H:%M:%SZ")
        except ValueError:
            pass
        else:
            return (1, checked_at, not passes)
    # An undated failure wins over any dated receipt, and an undated pass loses.
    return (0 if passes else 2, "", not passes)


deciding_rank = None
for worktree in worktrees:
    path = worktree / "state" / "card-tests" / (stage + ".json")
    try:
        if not path.is_file():
            continue
        receipt = json.loads(path.read_bytes())
    except (OSError, ValueError, RecursionError):
        continue
    if not isinstance(receipt, dict) or any(receipt.get(key) != value for key, value in expected.items()):
        continue
    rank = receipt_rank(receipt)
    if deciding_rank is None or rank > deciding_rank:
        deciding_rank = rank

sys.exit(0 if deciding_rank is not None and not deciding_rank[2] else 1)
PY
}

validate_contract_test() {
  local card_path="$1"
  local test_file assertions_digest

  test_file="$(extract_identity "$card_path" "Test file")"
  test_file="${test_file#\`}"
  test_file="${test_file%\`}"
  if [[ -z "$test_file" || "$test_file" == "None" ]]; then
    printf 'null\n'
    return 0
  fi

  assertions_digest="$(extract_identity "$card_path" "Assertions digest")"
  assertions_digest="${assertions_digest#\`}"
  assertions_digest="${assertions_digest%\`}"
  if [[ ! "$assertions_digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    log_msg "refusing card ${card_path}: contract test ${test_file} has no valid Assertions digest; run scripts/check-contract-test-gate.sh print ${test_file}"
    exit 1
  fi
  printf '%s\n' "$assertions_digest"
}

verifier_prompt_current() {
  [[ -f "$1" && -f "$2" ]] &&
    { cmp -s "$1" "$2" || autometta_only_filled_placeholders "$1" "$2"; }
}

check_queued_verifier_prompt() (
  local repo="$1" prompt=templates/verifier-prompt.md stamp="$autometta_vendor_stamp_name"
  local stamped=true restore="" entry committed upstream advice quoted_repo unreadable
  printf -v quoted_repo '%q' "$repo"
  if [[ ! -f "$repo/$stamp" ]]; then
    # An unstamped checkout may have no commit yet.
    entry="$(git -C "$repo" ls-tree HEAD -- "$stamp" 2>/dev/null)" || return 0
    if [[ -n "$entry" ]]; then
      restore="run git -C $quoted_repo restore --staged --worktree $stamp, then "
    elif [[ -f "$repo/scripts/vendor-set.sh" ]]; then
      return 0
    else
      stamped=false
    fi
  fi

  # Only a successful empty listing means dispatch falls back to Autometta.
  unreadable="cannot queue: committed $prompt cannot be read. ${restore}check HEAD and the repository objects"
  if ! entry="$(git -C "$repo" ls-tree HEAD -- "$prompt" 2>/dev/null)"; then
    [[ "$stamped" == true ]] || return 0
    log_msg "$unreadable"
    return 1
  fi
  [[ -n "$entry" ]] || return 0
  committed="$(mktemp)" || return 1
  trap 'rm -f "$committed"' EXIT
  if ! git -C "$repo" cat-file blob "HEAD:$prompt" >"$committed" 2>/dev/null; then
    [[ "$stamped" == true ]] || return 0
    log_msg "$unreadable"
    return 1
  fi

  autometta_resolve_root "$(autometta_self_root "$script_dir")"
  upstream="$AUTOMETTA_ROOT_RESOLVED/$prompt"
  verifier_prompt_current "$committed" "$upstream" && return 0
  if [[ "$stamped" == false ]]; then
    log_msg "WARN committed $prompt differs from Autometta's copy"
    return 0
  fi
  if verifier_prompt_current "$repo/$prompt" "$upstream"; then
    advice="commit the refreshed files"
  else
    advice="run autometta refresh-repo $quoted_repo, then commit the refreshed files"
    if [[ ! -f "$upstream" ]]; then
      advice="restore the missing $upstream, then $advice"
    fi
  fi
  log_msg "cannot queue: committed $prompt is out of date. ${restore}${advice}"
  return 1
)

offer_run_wake() {
  [[ ${AUTOMETTA_WAKEUPS:-} != 0 && -n "${CLAUDE_CODE_SESSION_ID:-}${CODEX_THREAD_ID:-}" ]] || return 0
  local home
  home="$(autometta_controller_home)" || return 0
  [[ -f "$home/wakeups/state.json" ]] || return 0
  python3 -IB - "$script_dir/lib" "$1" "$2" <<'PY'
import math
import os
from pathlib import Path
import shlex
import sys
import time

_, lib, repo, run_id = sys.argv
sys.path.insert(0, lib)
from wakeups import live, load

repo = str(Path(repo).resolve())
state = load()
if not state["enabled"]:
    sys.exit()

holder = None
if repo in state["owners"]:
    owner = state["owners"][repo]
    expiry = owner["expires_at"]
    if (type(expiry) not in (int, float) or not math.isfinite(expiry)
            or owner["family"] not in ("claude", "codex")
            or not isinstance(owner["session"], str) or not owner["session"]
            or not isinstance(owner.get("closed", False), bool)):
        sys.exit()
    if live(owner, time.time()):
        holder = owner["family"], owner["session"]

for family, key in (("claude", "CLAUDE_CODE_SESSION_ID"), ("codex", "CODEX_THREAD_ID")):
    session = os.environ.get(key)
    if session and (family, session) != holder:
        print(shlex.join(["autometta", "wake", "enable", family, "--session", session,
                          "--repo", repo, "--run", run_id]))
PY
}

main() {
  local lock_wait_setting="${AUTOMETTA_ADD_STAGE_LOCK_WAIT_SECONDS:-60}" lock_wait_seconds
  # Strip leading zeroes before arithmetic so even very long values cannot wrap.
  lock_wait_seconds="${lock_wait_setting#"${lock_wait_setting%%[!0]*}"}"
  lock_wait_seconds="${lock_wait_seconds:-0}"
  if [[ ! "$lock_wait_setting" =~ ^[0-9]+$ || ${#lock_wait_seconds} -gt 4 ]] || (( lock_wait_seconds > 3600 )); then
    log_msg "Invalid AUTOMETTA_ADD_STAGE_LOCK_WAIT_SECONDS: $lock_wait_setting"
    exit 1
  fi

  local locked_by_controller=false
  if [[ "${1:-}" == --locked && $# -eq 3 ]]; then
    locked_by_controller=true
    shift
  fi
  if [[ $# -ne 2 ]]; then
    log_msg "usage: $0 <repo-root> <stage-card-path>"
    exit 1
  fi

  local repo_root="$1"
  local stage_card_path="$2"
  local state_path="$repo_root/state/state.yaml"

  if [[ ! -f "$stage_card_path" ]]; then
    log_msg "missing stage card: $stage_card_path"
    exit 1
  fi
  if [[ ! -f "$state_path" ]]; then
    log_msg "missing state file: $state_path"
    exit 1
  fi
  if ! command -v yq >/dev/null 2>&1; then
    log_msg "yq is required"
    exit 1
  fi
  if ! command -v jq >/dev/null 2>&1; then
    log_msg "jq is required"
    exit 1
  fi

  local stage_id worker_identity verifier_identity gate_type gate_stage_id gate_json path_claims_json path_claims_state_json depends_on_json dispatch_line landing_action exists_count run_id candidate_json
  local queued_card_sha256 queued_assertions_digest serial_pair_notices=""
  stage_id="$(extract_stage_id "$stage_card_path")"
  local readiness_rc=0
  "$script_dir/worktree-readiness.sh" "$repo_root" "$stage_card_path" || readiness_rc=$?
  case "$readiness_rc" in
    0) ;;
    1) log_msg "worktree dependencies for ${stage_id} are temporarily unavailable; dispatch will recheck" ;;
    *) exit "$readiness_rc" ;;
  esac

  if [[ "$locked_by_controller" == true ]]; then
    if [[ "$(cat "$repo_root/state/.tick.lock/pid" 2>/dev/null || true)" != "$PPID" ]]; then
      log_msg "cannot queue ${stage_id}: parent does not hold the repository lock"
      exit 1
    fi
  else
    local lock_deadline=""
    while ! acquire_repo_lock "$repo_root"; do
      if [[ -z "$lock_deadline" ]] && (( lock_wait_seconds > 0 )); then
        log_msg "waiting up to ${lock_wait_seconds} seconds for the repository lock"
        lock_deadline=$((SECONDS + lock_wait_seconds))
      fi
      if (( lock_wait_seconds == 0 || SECONDS >= lock_deadline )); then
        log_msg "cannot queue ${stage_id}: repository is locked; retry after the lock clears"
        exit 1
      fi
      sleep 1
    done
    locked_repo="$repo_root"
    trap 'release_repo_lock "$locked_repo"' EXIT
  fi
  queued_assertions_digest="$(validate_contract_test "$stage_card_path")"
  queued_card_sha256="$(python3 -I -c 'import hashlib, sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())' <"$stage_card_path")"
  exists_count="$(STAGE_ID="$stage_id" yq -r '.stages | map(select(.id == strenv(STAGE_ID))) | length' "$state_path")"
  if [[ "$exists_count" != "0" ]]; then
    log_msg "exists: ${stage_id}"
    # The lock owner needs to distinguish a new row from a duplicate.
    [[ "$locked_by_controller" != true ]] || exit 10
    exit 0
  fi
  check_queued_verifier_prompt "$repo_root"
  worker_identity="$(extract_identity "$stage_card_path" "Worker")"
  verifier_identity="$(extract_identity "$stage_card_path" "Verifier")"
  IFS=$'\t' read -r gate_type gate_stage_id < <(extract_gate "$stage_card_path")
  path_claims_json="$(extract_path_claims "$stage_card_path")"
  depends_on_json="$(extract_depends_on "$stage_card_path")"
  dispatch_line="$(grep -m1 -E '^- \*\*Dispatch' "$stage_card_path" || true)"
  landing_action="$(grep -Fxm1 -- '- **Landing action:** queue-successor' "$stage_card_path" || true)"
  if [[ "$(grep -cE '^- \*\*Dispatch' "$stage_card_path" || true)" -gt 1 ]]; then
    log_msg 'refusing card with more than one Dispatch line'
    exit 1
  fi
  if [[ "$dispatch_line" == '- **Dispatch:** stacked' && "$(jq 'length' <<<"$depends_on_json")" == "0" ]]; then
    log_msg 'refusing card with "- **Dispatch:** stacked" and no Depends on'
    exit 1
  fi
  if [[ "$(jq 'length' <<<"$depends_on_json")" != "0" ]]; then
    if [[ -n "$gate_type" ]]; then
      log_msg 'refusing dependency card with Gate metadata; Depends on replaces legacy gates'
      exit 1
    fi
    if [[ "$dispatch_line" == '- **Dispatch:** pipeline' ]]; then
      if [[ "$(jq 'length' <<<"$path_claims_json")" == "0" ]]; then
        log_msg 'refusing dependency card with "- **Dispatch:** pipeline" and no Path claims'
        exit 1
      fi
    elif [[ "$dispatch_line" != '- **Dispatch:** stacked' ]]; then
      if [[ "$(jq 'length' <<<"$path_claims_json")" != "0" ]]; then
        log_msg 'refusing dependency card with Path claims and no explicit pipeline or stacked dispatch'
        exit 1
      elif [[ "$dispatch_line" != '- **Dispatch:** serial' ]]; then
        log_msg 'refusing dependency card without explicit serial, pipeline or stacked dispatch'
        exit 1
      fi
    fi
  elif [[ "$(jq 'length' <<<"$path_claims_json")" == "0" ]]; then
    if [[ "$dispatch_line" != '- **Dispatch:** serial' ]]; then
      log_msg 'refusing card without a dispatch declaration: add "- **Path claims:** path/to/file" or "- **Dispatch:** serial"'
      exit 1
    fi
  fi
  path_claims_state_json="$(jq -cn --argjson claims "$path_claims_json" \
    '$claims | if length > 0 then {path_claims:.} else {} end')"
  case "$gate_type" in
    stage_completed)
      gate_json="$(jq -cn --arg stage_id "$gate_stage_id" \
        '{gate:{type:"stage_completed",stage_id:$stage_id}}')"
      ;;
    queue_empty)
      gate_json='{"gate":{"type":"queue_empty"}}'
      ;;
    "") gate_json='{}' ;;
  esac

  candidate_json="$(jq -cn --arg id "$stage_id" --arg worker "$worker_identity" --arg verifier "$verifier_identity" \
    --argjson depends_on "$depends_on_json" '
      {id:$id,status:"pending",worker:$worker,verifier:$verifier,
       worker_pid:null,verifier_pid:null,verifier_artefact:null,
       verifier_attempts:0,started_at:null,completed_at:null}
      + (if ($depends_on | length) > 0 then {depends_on:$depends_on} else {} end)')"
  if [[ "$(jq 'length' <<<"$depends_on_json")" != "0" ]]; then
    validate_dependency_graph "$repo_root" "$state_path" "$candidate_json"
    serial_pair_notices="$(notice_serial_pairs "$repo_root" "$state_path" "$stage_id" "$depends_on_json")" || serial_pair_notices=""
  fi

  # A run remains current while any of its stages are pending or in progress.
  # Records from before run_id existed are historic and do not get backfilled.
  local new_run=false
  run_id="$(yq -r '
    .stages[]? |
    select((.status == "pending" or .status == "in_progress") and .run_id != null) |
    .run_id' "$state_path" | tail -n1)"
  if [[ -z "$run_id" ]]; then
    new_run=true
    run_id="$(date -u +"run-%Y%m%d-%H%M%S")"
  fi

  STAGE_ID="$stage_id" WORKER="$worker_identity" VERIFIER="$verifier_identity" \
    QUEUED_CARD_SHA256="$queued_card_sha256" QUEUED_ASSERTIONS_DIGEST="$queued_assertions_digest" \
    QUEUED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    RUN_ID="$run_id" GATE_JSON="$gate_json" PATH_CLAIMS_STATE_JSON="$path_claims_state_json" DEPENDS_ON_JSON="$depends_on_json" DISPATCH_LINE="$dispatch_line" LANDING_ACTION="$landing_action" yq -i \
    '.stages += [({
      "id": strenv(STAGE_ID),
      "run_id": strenv(RUN_ID),
      "status": "pending",
      "worker": strenv(WORKER),
      "verifier": strenv(VERIFIER),
      "queued_card_sha256": strenv(QUEUED_CARD_SHA256),
      "queued_assertions_digest": (if strenv(QUEUED_ASSERTIONS_DIGEST) == "null" then null else strenv(QUEUED_ASSERTIONS_DIGEST) end),
      "queued_at": strenv(QUEUED_AT),
      "started_at": null,
      "worker_pid": null,
      "verifier_pid": null,
      "verifier_artefact": null,
      "verifier_attempts": 0,
      "completed_at": null
    } + (strenv(GATE_JSON) | from_json)
      + (strenv(PATH_CLAIMS_STATE_JSON) | from_json)
      + (if strenv(DISPATCH_LINE) == "- **Dispatch:** serial" then {"dispatch": "serial"} else {} end)
      + (if strenv(DISPATCH_LINE) == "- **Dispatch:** pipeline" and ((strenv(DEPENDS_ON_JSON) | from_json) | length) > 0 then {"dispatch": "pipeline"} else {} end)
      + (if strenv(DISPATCH_LINE) == "- **Dispatch:** stacked" then {"dispatch": "stacked"} else {} end)
      + (if strenv(LANDING_ACTION) != "" then {"landing_action": "queue-successor"} else {} end)
      + ((strenv(DEPENDS_ON_JSON) | from_json) as $depends
         | if ($depends | length) > 0 then {"depends_on": $depends} else {} end))]' "$state_path"
  if [[ -n "$serial_pair_notices" ]]; then
    log_msg "$serial_pair_notices" || true
  fi
  if ! fresh_card_test "$repo_root" "$stage_card_path" "$stage_id" 2>/dev/null; then
    log_msg "WARN card-test: ${stage_id} has no fresh passing receipt"
  fi
  python3 -B "$script_dir/lib/prep-meter.py" complete "$repo_root" "$stage_id" --card-file "$stage_card_path" || log_msg "could not close preparation meter"
  log_msg "added: ${stage_id}"
  if [[ "$locked_by_controller" == false ]]; then
    release_repo_lock "$repo_root"
    trap - EXIT
    if [[ "$new_run" == true ]]; then
      offer_run_wake "$repo_root" "$run_id" >&2 2>/dev/null || true
    fi
    request_fleet_tick "$repo_root"
    warn_if_fleet_tick_unloaded "$repo_root" "$stage_id"
  fi
}

main "$@"
