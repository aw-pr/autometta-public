#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=subscribers.sh
. "$script_dir/subscribers.sh"
# Self root, not the resolved root: the plist template and the fallback binary are assets of
# the tree this script is part of. Which root the installed tick then runs is
# the plist's own AUTOMETTA_ROOT, an operator decision, not this script's.
autometta_root="$(autometta_self_root "$script_dir")"
controller_home="$(autometta_controller_home)"
default_interval=300

usage() {
  printf 'Usage: %s [<repo_path>] [--interval N]\n' "$(basename "$0")" >&2
  exit 1
}

resolve_path() {
  local input_path="$1"
  if command -v realpath >/dev/null 2>&1; then
    realpath "$input_path"
  else
    python3 - "$input_path" <<'PY'
import os
import sys
print(os.path.realpath(sys.argv[1]))
PY
  fi
}

xml_escape() {
  printf '%s' "$1" \
    | sed \
      -e 's/&/\&amp;/g' \
      -e 's/</\&lt;/g' \
      -e 's/>/\&gt;/g' \
      -e 's/"/\&quot;/g' \
      -e "s/'/\&apos;/g"
}

sed_escape() {
  printf '%s' "$1" | sed -e 's/[\&|]/\\&/g'
}

replace_placeholder() {
  local key="$1"
  local value="$2"
  sed -e "s|{{${key}}}|$(sed_escape "$(xml_escape "$value")")|g"
}

remove_managed_cron_line() {
  local tmp current
  if ! current="$(crontab -l 2>/dev/null)"; then
    return 0
  fi
  if ! printf '%s\n' "$current" | grep -Eq 'autometta tick.*\.phat-controller/log/cron\.log'; then
    return 0
  fi
  tmp="$(mktemp)"
  printf '%s\n' "$current" \
    | grep -Ev '^[[:space:]]*\*/5[[:space:]]+\*[[:space:]]+\*[[:space:]]+\*[[:space:]]+\*[[:space:]]+autometta tick[[:space:]]*>>[[:space:]]*"?\$HOME/\.phat-controller/log/cron\.log"?[[:space:]]+2>&1[[:space:]]*$' \
    > "$tmp" || true
  crontab "$tmp"
  rm -f "$tmp"
  printf 'PASS removed autometta-managed cron heartbeat if present\n'
}

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf 'not macOS, skipping LaunchAgent install (cron fallback)\n'
  exit 0
fi

repo_path=""
if [[ $# -gt 0 && "$1" != --* ]]; then
  if [[ ! -d "$1" ]]; then
    printf 'MISSING repo %s\n' "$1" >&2
    exit 1
  fi
  repo_path="$(resolve_path "$1")"
  shift
fi
interval="$default_interval"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --interval)
      shift
      [[ $# -gt 0 ]] || usage
      interval="$1"
      ;;
    *)
      usage
      ;;
  esac
  shift
done

if [[ ! "$interval" =~ ^[0-9]+$ || "$interval" -lt 1 ]]; then
  printf 'invalid interval: %s\n' "$interval" >&2
  exit 1
fi

label="com.autometta.tick.fleet"

canonical_template="$autometta_root/templates/launchagent.plist.tpl"
if [[ ! -f "$canonical_template" ]]; then
  printf 'MISSING canonical template %s\n' "$canonical_template" >&2
  exit 1
fi
template="$canonical_template"
if [[ -n "$repo_path" ]]; then
  template="$repo_path/.autometta/launchagent.plist.tpl"
  if [[ ! -f "$template" ]]; then
    mkdir -p "$(dirname "$template")"
    cp "$canonical_template" "$template"
    printf 'PASS template copied %s\n' "$template"
  fi
fi

# Prefer the brew symlink (/opt/homebrew/bin/autometta or similar) over a
# versioned Cellar path. The symlink follows brew upgrades; baking the
# Cellar path into the plist makes every brew upgrade silently break the
# LaunchAgent (the cleanup step removes the old keg and launchd loses
# the binary, exiting 78 every tick until the operator notices).
if [[ -n "${AUTOMETTA_LAUNCHAGENT_BIN:-}" ]]; then
  autometta_bin="$AUTOMETTA_LAUNCHAGENT_BIN"
elif command -v autometta >/dev/null 2>&1; then
  autometta_bin="$(command -v autometta)"
else
  autometta_bin="$autometta_root/bin/autometta"
fi
[[ "$controller_home" = /* ]] || controller_home="$PWD/$controller_home"
log_dir="$controller_home/log"
mkdir -p "$HOME/Library/LaunchAgents" "$log_dir"
request_dir="$(AUTOMETTA_HOME="$controller_home" tick_request_dir)"
if [[ ! -e "$request_dir" && ! -L "$request_dir" ]]; then
  mkdir -m 0700 "$request_dir"
fi
if ! tick_request_dir_safe "$request_dir"; then
  printf 'unsafe fleet tick request directory: %s (expected an owned directory with mode 0700)\n' "$request_dir" >&2
  exit 1
fi

plist_file="$HOME/Library/LaunchAgents/${label}.plist"
path_value="${AUTOMETTA_LAUNCHAGENT_PATH:-$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin}"
rendered_plist="$(mktemp "$plist_file.XXXXXX")"
trap 'rm -f "$rendered_plist"' EXIT

replace_placeholder AUTOMETTA_HOME "$controller_home" < "$template" \
  | replace_placeholder REPO_PATH "$controller_home" \
  | replace_placeholder LABEL "$label" \
  | replace_placeholder INTERVAL_SECONDS "$interval" \
  | replace_placeholder AUTOMETTA_BIN "$autometta_bin" \
  | replace_placeholder LOG_DIR "$log_dir" \
  | replace_placeholder TICK_REQUEST_DIR "$request_dir" \
  | replace_placeholder PATH "$path_value" \
  > "$rendered_plist"
# Subscriber templates can predate these keys. Overlay the fleet settings on
# the rendered plist so the source template and its other settings survive.
python3 - "$rendered_plist" "$controller_home" "$request_dir" <<'PY'
import plistlib
import sys

path, home, request_dir = sys.argv[1:]
with open(path, "rb") as source:
    plist = plistlib.load(source)
plist["QueueDirectories"] = [request_dir]
plist["WorkingDirectory"] = home
plist["AbandonProcessGroup"] = True
env = plist.setdefault("EnvironmentVariables", {})
env["AUTOMETTA_HOME"] = home
env["AUTOMETTA_TICK_INTERVAL_SECONDS"] = str(plist["StartInterval"])
with open(path, "wb") as target:
    plistlib.dump(plist, target)
PY
chmod 0644 "$rendered_plist"
mv -f "$rendered_plist" "$plist_file"

uid="$(id -u)"
for legacy_plist in "$HOME/Library/LaunchAgents"/com.autometta.tick.*.plist; do
  [[ -f "$legacy_plist" || -L "$legacy_plist" ]] || continue
  [[ "$legacy_plist" != "$plist_file" ]] || continue
  legacy_label="$(basename "$legacy_plist" .plist)"
  launchctl bootout "gui/${uid}/${legacy_label}" 2>/dev/null || true
  rm -f "$legacy_plist"
  printf 'PASS removed legacy launchagent %s\n' "$legacy_label"
done
launchctl bootout "gui/${uid}/${label}" 2>/dev/null || true
launchctl bootstrap "gui/${uid}" "$plist_file"
remove_managed_cron_line

printf 'PASS launchagent label %s\n' "$label"
printf 'PASS launchagent plist %s\n' "$plist_file"
