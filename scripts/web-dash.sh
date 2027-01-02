#!/usr/bin/env bash
# web-dash.sh: serve the fleet's dashboard data over loopback, read-only.
# A prototype and a view only: nothing in the loop may depend on it.
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=resolve-root.sh
. "$script_dir/resolve-root.sh"
AUTOMETTA_HOME="$(autometta_controller_home)"
export AUTOMETTA_HOME

# exec, so a signal sent to this process reaches the server itself.
exec python3 -I -B "$script_dir/lib/web_dash.py" "$@"
