#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/budget.sh"
source "$script_dir/subscribers.sh"

usage() {
  printf '%s\n' 'Usage: autometta hold REPO [--at UTC | --on-next-pause]' \
    '       autometta schedule REPO --at UTC [--reason TEXT]' \
    '       autometta release REPO' \
    '       autometta caps REPO [--ticks N] [--failures N]' \
    '       REPO is a registry name or a repo path.' >&2
  exit 2
}

verb="${1:-}"
repo="${2:-}"
[[ -n "$repo" && "$repo" != -* ]] || usage
shift 2
state=held
at=''
reason=''
ticks=''
failures=''
case "$verb" in
  hold)
    if [[ $# == 1 && "$1" == --on-next-pause ]]; then
      state=armed
    elif [[ $# == 2 && "$1" == --at ]]; then
      state=scheduled
      at="$2"
    else
      [[ $# == 0 ]] || usage
    fi
    ;;
  schedule)
    while [[ $# -gt 0 ]]; do
      [[ $# -ge 2 ]] || usage
      case "$1" in
        --at) [[ -z "$at" && -n "$2" ]] || usage; at="$2" ;;
        --reason)
          [[ -z "$reason" && "$2" =~ [^[:space:]] && "$2" != *$'\n'* && "$2" != *$'\r'* ]] || usage
          reason="$2"
          ;;
        *) usage ;;
      esac
      shift 2
    done
    [[ -n "$at" ]] || usage
    state=scheduled
    ;;
  release) [[ $# == 0 ]] || usage ;;
  caps)
    [[ $# -gt 0 ]] || usage
    while [[ $# -gt 0 ]]; do
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]{0,8}$ ]] || usage
      case "$1" in
        --ticks) [[ -z "$ticks" ]] || usage; ticks="$2" ;;
        --failures) [[ -z "$failures" ]] || usage; failures="$2" ;;
        *) usage ;;
      esac
      shift 2
    done
    ;;
  *) usage ;;
esac

if [[ "$state" == scheduled ]]; then
  [[ "$at" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2})?Z$ ]] || usage
  if [[ ${#at} == 17 ]]; then at="${at%Z}:00Z"; fi
  epoch="$(python3 -c 'from datetime import datetime, timezone; import sys; print(int(datetime.strptime(sys.argv[1], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp()))' \
    "$at" 2>/dev/null)" || usage
  [[ "$at" > "$(date -u +%Y-%m-%dT%H:%M:%SZ)" ]] || usage
fi

if [[ "$repo" != */* && "$repo" != template ]]; then
  entry="$(autometta_subscribers_dir)/$repo.yaml"
  if [[ -e "$entry" ]]; then
    if ! registered_repo="$(read_subscriber_field "$entry" repo_path)" || [[ -z "$registered_repo" ]]; then
      printf '%s: registry entry has no repo_path: %s\n' "$verb" "$entry" >&2
      exit 1
    fi
    repo="$registered_repo"
  fi
fi

if ! budget_readable "$repo"; then
  printf '%s: missing or unreadable budget: %s\n' "$verb" "$(budget_file "$repo")" >&2
  exit 1
fi
deadline=$((SECONDS + 60))
until acquire_repo_lock "$repo"; do
  if (( SECONDS >= deadline )); then
    printf '%s: timed out waiting for the tick lock on %s\n' "$verb" "$repo" >&2
    exit 1
  fi
  sleep 1
done
trap 'release_repo_lock "$repo"' EXIT
trap 'exit 1' HUP INT TERM
budget_readable "$repo" || exit 1
stamp="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
[[ "$state" != scheduled || "$at" > "$stamp" ]] || usage
if [[ "$verb" == hold || "$verb" == release ]]; then
  previous_hold="$(jq -c '.operator_hold' "$(budget_file "$repo")" 2>/dev/null)" || previous_hold=''
fi

publish_hold_change() {
  python3 -B "$script_dir/lib/lifecycle_events.py" operator-hold-changed "$repo" "${1:-}" \
    <<<"$previous_hold" >/dev/null 2>&1 || true
}

if [[ "$verb" == caps ]]; then
  budget_set_caps "$repo" "$ticks" "$failures"
elif [[ "$verb" == schedule ]]; then
  budget_schedule_start "$repo" "$epoch" "scheduled start${reason:+: $reason}"
  printf 'scheduled start: %s\n' "$at"
  detail="$(budget_hold_detail "$repo")"
  if [[ -n "$detail" ]]; then
    printf 'operator hold: %s\n' "$detail"
  fi
elif [[ "$verb" == release ]]; then
  detail="$(budget_hold_detail "$repo")"
  if jq -e 'has("operator_hold")' "$(budget_file "$repo")" >/dev/null; then
    budget_release_hold "$repo"
    publish_hold_change "$detail"
  fi
  if [[ -n "$detail" ]]; then
    printf 'released operator hold: %s\n' "$detail"
  else
    printf 'no operator hold on %s\n' "$repo"
  fi
elif budget_hold_in_force "$repo"; then
  printf 'operator hold already in force: %s\n' "$(budget_hold_detail "$repo")"
else
  budget_set_hold "$repo" "$state" "$at" "$stamp"
  publish_hold_change
  printf 'operator hold: %s\n' "$(budget_hold_detail "$repo")"
fi
