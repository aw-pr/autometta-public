#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

usage() {
  printf 'Usage: %s [--dry-run|--keep-plist|<repo_path>]\n' "$(basename "$0")" >&2
  exit 1
}

resolve_path() {
  local input_path="$1"
  python3 - "$input_path" <<'PY'
import os
import sys
print(os.path.realpath(sys.argv[1]))
PY
}

waiting_snapshot() {
  local file repo waiting
  while IFS= read -r file; do
    [[ "$(read_subscriber_field "$file" enabled)" == true ]] || continue
    repo="$(read_subscriber_field "$file" repo_path)"
    [[ -n "$repo" ]] || continue
    if waiting="$(yq -o=json '.' "$repo/state/state.yaml" 2>/dev/null |
      jq -ces --arg repo "$repo" '
        if length != 1 or (.[0].stages | type) != "array" then error("invalid state")
        else .[0].stages | {repo:$repo,
          pending: [ .[] | select(.status == "pending") | .id ],
          in_progress: [ .[] | select(.status == "in_progress") | .id ] }
        end' 2>/dev/null)"; then
      jq -c 'select((.pending | length) + (.in_progress | length) > 0)' <<<"$waiting"
    else
      jq -cn --arg repo "$repo" '{repo:$repo, unreadable:true}'
    fi
  done < <(sort_subscribers)
}

print_waiting() {
  if [[ -z "$1" ]]; then
    printf 'nothing pending or in progress\n'
    return
  fi
  jq -r '
    "waiting: " + .repo + ": " +
    (if .unreadable then "state unreadable"
     else [
       (select(.pending | length > 0) | "pending " + (.pending | join(", "))),
       (select(.in_progress | length > 0) | "in progress " + (.in_progress | join(", ")))
     ] | join("; ") end)' <<<"$1"
}

announce_waiting() {
  local stamp="$1" snapshot="$2" row repo
  while IFS= read -r row; do
    [[ -n "$row" ]] || continue
    [[ "$(jq -r '.unreadable // false' <<<"$row")" == false ]] || continue
    repo="$(jq -r '.repo' <<<"$row")"
    python3 -B "$script_dir/lib/lifecycle_events.py" fleet-tick-unloaded "$repo" "$stamp" <<<"$row"
  done <<<"$snapshot"
}

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf 'not macOS, skipping LaunchAgent uninstall\n'
  exit 0
fi

if [[ $# -gt 1 ]]; then
  usage
fi

label="com.autometta.tick.fleet"
mode=""
if [[ $# -eq 1 ]]; then
  case "$1" in
    --dry-run|--keep-plist) mode="$1" ;;
    -*) usage ;;
    *)
      repo_path="$(resolve_path "$1")"
      repo_slug="$(basename "$repo_path")"
      if [[ "$repo_slug" == fleet ]]; then
        printf 'refusing repo named fleet; omit the repo argument to remove com.autometta.tick.fleet\n' >&2
        exit 1
      fi
      label="com.autometta.tick.${repo_slug}"
      ;;
  esac
fi
if [[ ! "$label" =~ ^[A-Za-z0-9.-]+$ ]]; then
  printf 'invalid LaunchAgent label from repo name: %s\n' "$label" >&2
  exit 1
fi

plist_file="$HOME/Library/LaunchAgents/${label}.plist"
uid="$(id -u)"

if [[ "$label" == com.autometta.tick.fleet ]]; then
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  # shellcheck source=./subscribers.sh
  source "$script_dir/subscribers.sh"
  before="$(waiting_snapshot)"
  print_waiting "$before"
  [[ "$mode" != --dry-run ]] || exit 0
fi

if launchctl bootout "gui/${uid}/${label}" 2>/dev/null; then
  if [[ "$label" == com.autometta.tick.fleet ]]; then
    stamp="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    after="$(waiting_snapshot)"
    if [[ "$after" != "$before" ]]; then
      print_waiting "$after"
    fi
    announce_waiting "$stamp" "$after"
  fi
elif [[ "$mode" == --keep-plist ]]; then
  printf 'could not unload %s\n' "$label" >&2
  exit 1
fi

if [[ "$mode" == --keep-plist ]]; then
  printf 'PASS launchagent unloaded %s, kept plist %s\n' "$label" "$plist_file"
  exit 0
fi
rm -f "$plist_file"

printf 'PASS launchagent removed %s\n' "$label"
if [[ "$label" != com.autometta.tick.fleet ]]; then
  printf 'PASS launchagent com.autometta.tick.fleet unaffected\n'
fi
