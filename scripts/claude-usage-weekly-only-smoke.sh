#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=regression suite; no stage card freezes it
#
# A Claude plan with no session limit prints no "Current session" line in
# /usage. The live read must still publish the weekly windows, and a plan that
# brings the session line back must report it again.
#
# Runs the real scripts/quota-window.py against a stand-in claude binary.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: claude-usage-weekly-only: %s\n' "$1" >&2; exit 1; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }

reader="$root/scripts/quota-window.py"
stub="$scratch/claude"
unset AI_QUOTA_NOW_EPOCH AUTOMETTA_CLAUDE_LIVE_READ CODEX_SANDBOX_NETWORK_DISABLED
export AUTOMETTA_CLAUDE_BIN="$stub" AUTOMETTA_CODEX_LIVE_READ=0
export STUB_BODY="$scratch/body"
printf '#!/usr/bin/env bash\ncat "$STUB_BODY"\n' > "$stub"
chmod +x "$stub"

write_body() {
  python3 -c 'import json,sys; print(json.dumps({"type":"result","subtype":"success","is_error":False,"num_turns":0,"total_cost_usd":0,"result":sys.argv[1]}))' "$1" > "$STUB_BODY"
}
fresh_case() {
  export AI_QUOTA_DIR="$scratch/quota-$1" AUTOMETTA_HOME="$scratch/home-$1"
  mkdir -p "$AI_QUOTA_DIR"
}
read_claude() { python3 "$reader" claude; }
keys() { jq -r '[.windows[].key] | sort | join(",")' <<<"$1"; }

weekly_lines="Current week (all models): 12% used · day 5 of 7 · resets Dec 21 at 12am (Europe/London)
Current week (Fable): 3% used · resets Dec 21 at 12am (Europe/London)"

write_body "You are currently using your subscription to power your Claude Code usage

$weekly_lines"
fresh_case weekly-only
reading="$(read_claude)"
want "weekly-only status" "$(jq -r .status <<<"$reading")" known
want "weekly-only keys" "$(keys "$reading")" "weekly,weekly-fable"
want "weekly-only used" "$(jq -r '.windows[] | select(.key == "weekly") | .utilization == 12' <<<"$reading")" true
want "weekly-only published" "$(jq -r '[.windows[].key] | sort | join(",")' "$AI_QUOTA_DIR/claude.json")" "weekly,weekly-fable"
printf 'PASS weekly-only\n'

write_body "Current session: 10% used · resets Dec 21 at 3:20pm (Europe/London)
$weekly_lines"
fresh_case session-returns
reading="$(read_claude)"
want "session-returns keys" "$(keys "$reading")" "5-hour,weekly,weekly-fable"
printf 'PASS session-returns\n'

write_body "Current session: 10% used · resets Dec 21 at 3:20pm (Europe/London)"
fresh_case session-alone
reading="$(read_claude)"
want "session-alone status" "$(jq -r .status <<<"$reading")" unknown
printf 'PASS session-alone\n'
