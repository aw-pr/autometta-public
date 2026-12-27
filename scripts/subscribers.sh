#!/usr/bin/env bash
# The subscriber registry: one reader, one ordering rule.
#
# Source this file; do not execute it. ~/.autometta/subscribers holds one
# YAML file per subscribed repo, plus a template.yaml that is an example and
# never a subscriber, plus any number of <slug>.yaml.disabled entries for repos
# that have been retired without being forgotten. Anything that walks the fleet
# -- the tick, a fleet-wide refresh -- reads it through these functions so the
# same file means the same thing to all of them.

subscribers_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./resolve-root.sh
source "$subscribers_script_dir/resolve-root.sh"

autometta_subscribers_dir() {
  printf '%s/subscribers' "$(autometta_controller_home)"
}

read_subscriber_field() {
  local file_path="$1"
  local key="$2"
  local raw
  raw="$(sed -n "s/^${key}:[[:space:]]*//p" "$file_path" | head -n1)"
  # Strip surrounding double or single quotes if present. subscribe-repo.sh
  # writes quoted strings; the template uses unquoted form. Accept both.
  raw="${raw%\"}"
  raw="${raw#\"}"
  raw="${raw%\'}"
  raw="${raw#\'}"
  printf '%s' "$raw"
}

# Every registered subscriber, enabled or not, in weight order. Callers filter
# on `enabled` themselves, because "skipped, and here is why" is part of what a
# fleet command owes its operator.
sort_subscribers() {
  local dir="${subscribers_dir:-$(autometta_subscribers_dir)}"
  for file in "$dir"/*.yaml; do
    [[ -e "$file" ]] || continue
    # Skip the example template; only real subscribers are processed.
    [[ "$(basename "$file")" == "template.yaml" ]] && continue
    local weight
    weight="$(read_subscriber_field "$file" "weight")"
    printf '%s\t%s\n' "${weight:-9999}" "$file"
  done | sort -n | cut -f2-
}

# Retired registry entries, one path per line. They are candidates for nothing,
# but a fleet command that silently omitted them would read as "covered
# everything" when it had not.
list_disabled_subscribers() {
  local dir="${subscribers_dir:-$(autometta_subscribers_dir)}"
  local file
  for file in "$dir"/*.yaml.disabled; do
    [[ -e "$file" ]] || continue
    printf '%s\n' "$file"
  done
}

enabled_subscriber_for_repo() {
  local repo="$1" file registered
  while IFS= read -r file; do
    [[ "$(read_subscriber_field "$file" enabled)" == true ]] || continue
    registered="$(read_subscriber_field "$file" repo_path)"
    [[ -n "$registered" && "$repo" -ef "$registered" ]] && return 0
  done < <(sort_subscribers)
  return 1
}

tick_request_dir() {
  printf '%s/tick-requests' "$(autometta_controller_home)"
}

warn_if_fleet_tick_unloaded() {
  local repo="$1" stage_id="$2" listing
  [[ -d "$(tick_request_dir)" ]] || return 0
  enabled_subscriber_for_repo "$repo" || return 0
  if listing="$(launchctl list 2>/dev/null)" &&
    awk '$3 == "com.autometta.tick.fleet" { found = 1 } END { exit found ? 1 : 0 }' <<<"$listing"; then
    printf 'warning: com.autometta.tick.fleet is not loaded; stage %s is queued; ask the operator to resume the fleet tick\n' "$stage_id" >&2
  fi
  return 0
}

tick_request_dir_safe() {
  local dir="$1"
  [[ -d "$dir" && ! -L "$dir" && -O "$dir" ]] &&
    [[ "$(find "$dir" -prune -perm 0700 -print)" == "$dir" ]]
}

request_fleet_tick() {
  local repo="$1" dir
  dir="$(tick_request_dir)"
  [[ -e "$dir" || -L "$dir" ]] || return 0
  enabled_subscriber_for_repo "$repo" || return 0
  if tick_request_dir_safe "$dir"; then
    # mkdir publishes demand atomically. Every writer uses the same entry.
    if mkdir -m 0700 "$dir/pending" 2>/dev/null ||
      [[ -d "$dir/pending" && ! -L "$dir/pending" ]]; then
      return 0
    fi
  fi
  printf 'warning: could not request a fleet tick in %s; the queued card remains eligible for the heartbeat\n' "$dir" >&2
}

consume_fleet_tick_request() (
  local dir entry
  dir="$(tick_request_dir)"
  [[ -e "$dir" || -L "$dir" ]] || return 0
  tick_request_dir_safe "$dir" && [[ -r "$dir" && -x "$dir" ]] || return 1
  cd -- "$dir" || return 1
  shopt -s dotglob nullglob
  for entry in ./*; do
    # launchd fires on any entry. Clear stray files and empty directories too.
    if [[ -d "$entry" && ! -L "$entry" ]]; then
      rmdir "$entry" || return 1
    else
      rm -f -- "$entry" || return 1
    fi
  done
)

# A killed group leader can leave its commands working under the same lock.
repo_lock_owner_alive() {
  kill -0 "$1" 2>/dev/null || kill -0 -- "-$1" 2>/dev/null
}

# The tick, controller verbs and direct admission share the same state lock.
acquire_repo_lock() {
  local repo_root="$1" lock_dir lock_pid stale
  lock_dir="$repo_root/state/.tick.lock"
  if ! mkdir "$lock_dir" 2>/dev/null; then
    lock_pid="$(cat "$lock_dir/pid" 2>/dev/null || true)"
    [[ "$lock_pid" =~ ^[1-9][0-9]*$ ]] && ! repo_lock_owner_alive "$lock_pid" || return 1

    # Elect one reclaimer and move the stale directory out of the way atomically.
    # Recheck the PID in case this is already a different holder's directory.
    mkdir "$lock_dir/reclaim" 2>/dev/null || return 1
    if [[ "$(cat "$lock_dir/pid" 2>/dev/null || true)" != "$lock_pid" ]] ||
      ! stale="$(mktemp -d "$repo_root/state/.tick-lock-stale.XXXXXX")"; then
      rmdir "$lock_dir/reclaim" 2>/dev/null || true
      return 1
    fi
    if ! mv "$lock_dir" "$stale/lock"; then
      rmdir "$stale" "$lock_dir/reclaim" 2>/dev/null || true
      return 1
    fi
    rm -rf "$stale"
    printf 'stale tick lock for %s (pid %s not running), reclaimed\n' "$repo_root" "$lock_pid" >&2
    mkdir "$lock_dir" 2>/dev/null || return 1
  fi
  if ! printf '%s\n' "${tick_subscriber_pid:-$$}" > "$lock_dir/pid"; then
    release_repo_lock "$repo_root"
    return 1
  fi
}

release_repo_lock() {
  rm -rf "$1/state/.tick.lock"
}
