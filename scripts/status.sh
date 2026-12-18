#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=budget.sh
. "$script_dir/budget.sh"
controller_home="$(autometta_controller_home)"
subscribers_dir="$controller_home/subscribers"
controller_log_dir="$controller_home/log"
status_width="${AUTOMETTA_TICKER_COLUMNS:-${COLUMNS:-$(tput cols 2>/dev/null || printf 120)}}"
loop_label="com.autometta.tick.fleet"
loop_plist="$HOME/Library/LaunchAgents/${loop_label}.plist"

format_age() {
  local seconds="$1"
  if (( seconds < 60 )); then
    printf '%ss ago' "$seconds"
  elif (( seconds < 3600 )); then
    printf '%sm ago' "$((seconds / 60))"
  elif (( seconds < 86400 )); then
    printf '%sh ago' "$((seconds / 3600))"
  else
    printf '%sd ago' "$((seconds / 86400))"
  fi
}

file_mtime() {
  stat -f '%m' "$1" 2>/dev/null || stat -c '%Y' "$1" 2>/dev/null
}

latest_controller_log() {
  local candidate latest=""
  for candidate in "$controller_log_dir"/tick-*.log; do
    [[ -e "$candidate" ]] || continue
    if [[ -z "$latest" || "$candidate" -nt "$latest" ]]; then
      latest="$candidate"
    fi
  done
  printf '%s' "$latest"
}

loop_interval() {
  [[ -f "$loop_plist" ]] || return 1
  /usr/libexec/PlistBuddy -c 'Print :StartInterval' "$loop_plist" 2>/dev/null
}

print_loop_status() {
  local latest_log interval mtime now age
  if ! command -v launchctl >/dev/null 2>&1; then
    printf 'loop: unknown (launchctl unavailable)\n'
    return 0
  fi
  # Drain the listing so pipefail can report launchctl's own exit status.
  if ! launchctl list 2>/dev/null | grep -F "$loop_label" >/dev/null; then
    printf 'loop: NOT LOADED -- run: autometta install-launchagent\n'
    return 0
  fi

  latest_log="$(latest_controller_log)"
  if [[ -z "$latest_log" ]]; then
    printf 'loop: loaded (%s, last fire unknown)\n' "$loop_label"
    return 0
  fi
  mtime="$(file_mtime "$latest_log")" || {
    printf 'loop: loaded (%s, last fire unknown)\n' "$loop_label"
    return 0
  }
  now="$(date +%s)"
  age=$((now - mtime))
  (( age < 0 )) && age=0
  interval="$(loop_interval 2>/dev/null || true)"
  if [[ "$interval" =~ ^[0-9]+$ && "$interval" -gt 0 && "$age" -gt $((interval * 3)) ]]; then
    printf 'loop: loaded (%s, WARNING last fire %s; interval %ss)\n' "$loop_label" "$(format_age "$age")" "$interval"
  else
    printf 'loop: loaded (%s, last fire %s)\n' "$loop_label" "$(format_age "$age")"
  fi
}

print_compact_repo() {
  local repo="$1" enabled="$2" stage="$3" status="$4" budget="$5" process="$6"
  printf '%-*.*s %s %.*s\n' "$((status_width > 12 ? status_width - 12 : 1))" \
    "$((status_width > 12 ? status_width - 12 : 1))" "$repo" "$enabled" 8 "$stage"
  printf '  %-12.12s %-14.14s %.*s\n' "$status" "$budget" \
    "$((status_width > 31 ? status_width - 31 : 1))" "$process"
}

read_field() {
  local file_path="$1"
  local key="$2"
  local raw
  raw="$(sed -n "s/^${key}:[[:space:]]*//p" "$file_path" | head -n1)"
  raw="${raw%\"}"
  raw="${raw#\"}"
  raw="${raw%\'}"
  raw="${raw#\'}"
  printf '%s' "$raw"
}

pid_state() {
  local pid="$1"
  if [[ -z "$pid" || "$pid" == "null" ]]; then
    printf '-'
  elif kill -0 "$pid" 2>/dev/null; then
    printf 'running:%s' "$pid"
  else
    printf 'stale:%s' "$pid"
  fi
}

latest_stage_log() {
  local repo_root="$1"
  local stage_id="$2"
  local role="$3"
  local path="$repo_root/state/logs/${stage_id}-${role}.log"
  if [[ -f "$path" ]]; then
    printf '%s' "$path"
  else
    printf '-'
  fi
}

state_value() {
  local state_file="$1"
  local filter="$2"
  yq -r "$filter" "$state_file" 2>/dev/null || printf '-'
}

# A stage whose run branch could not be fast-forwarded into base is
# completed but not integrated: the commit exists only on autometta/<stage>
# and a person has to merge it. That is the common outcome whenever the
# operator commits to base during a session, and until it was printed here
# the only trace was one appended line in HANDOFF.md. Printed under the
# repo's row rather than in it, because there can be several and the
# operator needs the branch name to act on.
print_awaiting_integration() {
  local state_file="$1"
  [[ -f "$state_file" ]] || return 0
  yq -r '
    .stages[]
    | select(.integration.state == "awaiting")
    | "    awaiting integration: " + .id
      + " -> merge " + (.integration.run_branch // "?")
      + " into " + (.integration.base_branch // "?")
      + " (pushed to origin: " + (.integration.pushed // false | tostring) + ")"
  ' "$state_file" 2>/dev/null || true
}

print_operator_hold() {
  local detail
  if detail="$(budget_hold_detail "$1" 2>/dev/null)" && [[ -n "$detail" ]]; then
    printf '  operator hold: %s\n' "$detail"
  fi
}

live_agent_lines() {
  local repo_root="$1"
  local entry fields pid role family stage
  for entry in "$repo_root"/state/active-agents/*.json; do
    [[ -f "$entry" && -r "$entry" ]] || continue
    fields="$(jq -ers '
      select(length == 1) | .[0] | select(type == "object")
      | select(.pid | type == "number" and . > 0 and . <= 2147483647 and . == floor)
      | select(all(.role, .family, .card_path; type == "string" and length > 0))
      | [.pid, .role, .family, (.card_path | split("/") | last | rtrimstr(".md"))]
      | @tsv
    ' "$entry" 2>/dev/null)" || continue
    IFS=$'\t' read -r pid role family stage <<< "$fields"
    if [[ -n "$stage" ]] && kill -0 "$pid" 2>/dev/null; then
      printf '  in flight: %s %s %s %s\n' "$role" "$family" "$pid" "$stage"
    fi
  done
}

print_repo() {
  local subscriber_file="$1"
  local enabled repo_root repo_name state_file budget_file current_stage halted halt_reason tick_count failures status worker_pid verifier_pid pid_summary log_path

  enabled="$(read_field "$subscriber_file" "enabled")"
  repo_root="$(read_field "$subscriber_file" "repo_path")"
  repo_name="$(basename "$repo_root")"
  state_file="$repo_root/state/state.yaml"
  budget_file="$repo_root/state/budget.json"

  if [[ "$enabled" != "true" ]]; then
    local agent_lines
    agent_lines="$(live_agent_lines "$repo_root")"
    status="-"
    [[ -z "$agent_lines" ]] || status="in-flight"
    if (( status_width < 80 )); then print_compact_repo "$repo_name" off - "$status" - -
    else printf '%-24s %-8s %-18s %-14s %-18s %s\n' "$repo_name" "off" "-" "$status" "-" "-"; fi
    [[ -z "$agent_lines" ]] || printf '%s\n' "$agent_lines"
    print_operator_hold "$repo_root"
    return 0
  fi

  if [[ ! -f "$state_file" ]]; then
    if (( status_width < 80 )); then print_compact_repo "$repo_name" missing - - - "$state_file"
    else printf '%-24s %-8s %-18s %-14s %-18s %s\n' "$repo_name" "missing" "-" "-" "-" "$state_file"; fi
    print_operator_hold "$repo_root"
    return 0
  fi

  current_stage="$(state_value "$state_file" '.current_stage')"
  halted="$(state_value "$state_file" '.halted // false')"
  halt_reason="$(state_value "$state_file" '.halt_reason // "-"')"
  tick_count="$(state_value "$state_file" '.tick_count // 0')"
  failures="-"
  if [[ -f "$budget_file" ]]; then
    if jq -e '.halted == true' "$budget_file" >/dev/null 2>&1; then
      halted=true
      halt_reason="$(jq -r '.halt_reason // "unknown"' "$budget_file")"
    fi
    failures="$(jq -r '.consecutive_failures // 0' "$budget_file" 2>/dev/null || printf '-')"
  fi

  if [[ "$current_stage" == "null" || -z "$current_stage" ]]; then
    current_stage="-"
    status="idle"
    pid_summary="-"
    log_path="-"
  else
    status="$(STAGE_ID="$current_stage" state_value "$state_file" '.stages[] | select(.id == strenv(STAGE_ID)) | .status')"
    worker_pid="$(STAGE_ID="$current_stage" state_value "$state_file" '.stages[] | select(.id == strenv(STAGE_ID)) | .worker_pid')"
    verifier_pid="$(STAGE_ID="$current_stage" state_value "$state_file" '.stages[] | select(.id == strenv(STAGE_ID)) | .verifier_pid')"
    if [[ -z "$status" || "$status" == "-" ]]; then
      status="missing-stage-record"
      pid_summary="-"
      log_path="-"
    elif [[ "$verifier_pid" != "null" && "$verifier_pid" != "-" && -n "$verifier_pid" ]]; then
      pid_summary="$(pid_state "$verifier_pid")"
      log_path="$(latest_stage_log "$repo_root" "$current_stage" "verifier")"
    else
      pid_summary="$(pid_state "$worker_pid")"
      log_path="$(latest_stage_log "$repo_root" "$current_stage" "worker")"
    fi
  fi

  local repair_lines
  if repair_lines="$(yq -o=json '.' "$state_file" | python3 "$script_dir/lib/repair_activity.py" lines "$repo_root")"; then
    if [[ -n "$repair_lines" && "$status" == idle ]]; then status="recovery"; fi
  else
    repair_lines="  repair activity unavailable"
  fi
  if [[ "$halted" == "true" ]]; then
    status="halted:${halt_reason}"
  fi

  if (( status_width < 80 )); then
    print_compact_repo "$repo_name" on "$current_stage" "$status" "tick:${tick_count}/fail:${failures}" "$pid_summary"
  else
    printf '%-24s %-8s %-18s %-14s %-18s %s\n' "$repo_name" "on" "$current_stage" "$status" "ticks:${tick_count}/fail:${failures}" "$pid_summary $log_path"
  fi
  print_operator_hold "$repo_root"
  local overrun
  if overrun="$(budget_overrun "$repo_root" --read-only)" && [[ -n "$overrun" ]]; then
    printf '  budget overrun: %s\n' "$overrun"
  fi
  [[ -z "$repair_lines" ]] || printf '%s\n' "$repair_lines"
  if [[ -r "$repo_root/state/quota-window.json" ]]; then
    jq -r '.families as $f | .data_holds[]? |
      "  Waiting for quota data · \(.stage) \(.role) · \(.family) · \(.reason) · source \($f[.family].source // "unknown"), last observation \($f[.family].fetched_at // "unknown")"' \
      "$repo_root/state/quota-window.json" 2>/dev/null || true
  fi
  print_awaiting_integration "$state_file"
}

usage() {
  printf 'Usage: %s [--repo <path>]\n' "$(basename "$0")" >&2
  exit 1
}

resolve_path() {
  local input_path="$1"
  if command -v realpath >/dev/null 2>&1; then
    realpath "$input_path" 2>/dev/null || printf '%s' "$input_path"
  else
    python3 - "$input_path" <<'PY' 2>/dev/null || printf '%s' "$input_path"
import os
import sys
print(os.path.realpath(sys.argv[1]))
PY
  fi
}

main() {
  local filter_repo=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo)
        [[ $# -ge 2 ]] || usage
        filter_repo="$(resolve_path "$2")"
        shift 2
        ;;
      -*)
        usage
        ;;
      *)
        usage
        ;;
    esac
  done

  if [[ ! -d "$subscribers_dir" ]]; then
    printf 'MISSING subscribers dir %s\n' "$subscribers_dir" >&2
    exit 1
  fi
  if ! command -v yq >/dev/null 2>&1; then
    printf 'MISSING yq required for status reads\n' >&2
    exit 1
  fi
  if ! command -v jq >/dev/null 2>&1; then
    printf 'MISSING jq required for budget reads\n' >&2
    exit 1
  fi

  print_loop_status
  printf 'autometta home: %s\n' "$controller_home"
  if [[ -d "$controller_log_dir" ]]; then
    local latest_log
    latest_log="$(latest_controller_log)"
    printf 'latest controller log: %s\n' "${latest_log:-"-"}"
  fi
  if [[ -n "$filter_repo" ]]; then
    printf 'scoped to repo: %s\n' "$filter_repo"
  fi
  printf '\n'
  if (( status_width < 80 )); then
    printf '%.*s\n' "$status_width" 'repo / enabled / stage; status / budget / process'
    printf '%*s\n' "$status_width" '' | tr ' ' '-'
  else
    printf '%-24s %-8s %-18s %-14s %-18s %s\n' "repo" "enabled" "stage" "status" "budget" "process/log"
    printf '%-24s %-8s %-18s %-14s %-18s %s\n' "------------------------" "--------" "------------------" "--------------" "------------------" "-----------"
  fi

  local subscriber_file matched=0
  for subscriber_file in "$subscribers_dir"/*.yaml; do
    [[ -e "$subscriber_file" ]] || continue
    [[ "$(basename "$subscriber_file")" == "template.yaml" ]] && continue
    if [[ -n "$filter_repo" ]]; then
      local sub_repo_path sub_repo_resolved
      sub_repo_path="$(read_field "$subscriber_file" "repo_path")"
      [[ -n "$sub_repo_path" ]] || continue
      sub_repo_resolved="$(resolve_path "$sub_repo_path")"
      [[ "$sub_repo_resolved" == "$filter_repo" ]] || continue
      matched=1
    fi
    print_repo "$subscriber_file"
  done

  if [[ -n "$filter_repo" && "$matched" -eq 0 ]]; then
    printf '(no subscriber matches --repo %s)\n' "$filter_repo"
  fi
}

main "$@"
