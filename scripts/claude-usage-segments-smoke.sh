#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=standalone quota parser regression, no stage card freezes this file
# Regression smoke: Claude Code's /usage may print extra ` · ` segments
# between "% used" and "· resets" (elapsed time in the session, day of the
# week). quota-window.py must still read the session and weekly windows with
# their resets, and must still refuse a line whose shape it does not know.
#
# Runs the real scripts/quota-window.py against a stand-in claude binary in a
# temporary directory. Nothing here starts the real CLI.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: claude-usage-segments: %s\n' "$1" >&2; exit 1; }

stub="$scratch/bin/claude"
mkdir -p "$scratch/bin"
unset AI_QUOTA_NOW_EPOCH AUTOMETTA_CLAUDE_LIVE_READ CODEX_SANDBOX_NETWORK_DISABLED
export AUTOMETTA_CLAUDE_BIN="$stub" AUTOMETTA_CODEX_LIVE_READ=0 AI_QUOTA_STALE_SECONDS=600
cat > "$stub" <<'STUB'
#!/usr/bin/env bash
cat "${STUB_BODY:?}"
STUB
chmod +x "$stub"

eval "$(python3 - <<'PY'
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo
def words(local):
    hour = local.strftime("%I").lstrip("0") or "12"
    minute = "" if local.minute == 0 else local.strftime(":%M")
    return f"{local.strftime('%b')} {local.day} at {hour}{minute}{local.strftime('%p').lower()}"
london = ZoneInfo("Europe/London")
now = datetime.now(timezone.utc).astimezone(london)
session = (now + timedelta(hours=3)).replace(minute=20, second=0, microsecond=0)
week = (now + timedelta(days=3)).replace(hour=0, minute=0, second=0, microsecond=0)
iso = lambda d: d.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
print(f"session_words='{words(session)} (Europe/London)'; session_iso={iso(session)}")
dated = words(week).replace(" at ", f", {week.year} at ")
print(f"week_dated_words='{dated} (Europe/London)'")
print(f"week_words='{words(week)} (Europe/London)'; week_iso={iso(week)}")
PY
)"

run_with() {
  local name="$1" text="$2"
  local dir="$scratch/$name"
  mkdir -p "$dir/quota"
  export AI_QUOTA_DIR="$dir/quota" AUTOMETTA_HOME="$dir/home" STUB_BODY="$dir/body"
  python3 -c 'import json,sys; print(json.dumps({"is_error":False,"num_turns":0,"result":sys.argv[1]}))' "$text" > "$STUB_BODY"
  python3 "$root/scripts/quota-window.py" claude
}
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
window() { jq -r --arg key "$2" ".windows[] | select(.key == \$key) | $3" <<<"$1"; }

reading="$(run_with segments "You are currently using your subscription to power your Claude Code usage

Current session: 67% used · 3h 35m of 5h · resets ${session_words}
Current week (all models): 52% used · day 5 of 7 · resets ${week_words}
Current week (Fable): 43% used · resets ${week_words}")"
want "segments status" "$(jq -r .status <<<"$reading")" known
want "segments keys" "$(jq -r '[.windows[].key] | sort | join(",")' <<<"$reading")" "5-hour,weekly,weekly-fable"
want "segments session used" "$(window "$reading" 5-hour '.utilization == 67')" true
want "segments session reset" "$(window "$reading" 5-hour .resets_at)" "$session_iso"
want "segments weekly used" "$(window "$reading" weekly '.utilization == 52')" true
want "segments weekly reset" "$(window "$reading" weekly .resets_at)" "$week_iso"
printf 'PASS segments\n'

reading="$(run_with plain "Current session: 10% used · resets ${session_words}
Current week (all models): 39% used · resets ${week_words}")"
want "plain status" "$(jq -r .status <<<"$reading")" known
want "plain session reset" "$(window "$reading" 5-hour .resets_at)" "$session_iso"
printf 'PASS plain\n'

# Claude Code adds the year when a reset falls in the next one.
reading="$(run_with dated "Current week (all models): 6% used · day 1 of 7 · resets ${week_dated_words}
Current week (Fable): 2% used · resets ${week_dated_words}")"
want "dated status" "$(jq -r .status <<<"$reading")" known
want "dated weekly reset" "$(window "$reading" weekly .resets_at)" "$week_iso"
want "dated Fable reset" "$(window "$reading" weekly-fable .resets_at)" "$week_iso"
printf 'PASS dated\n'

reading="$(run_with unknown-shape "Current session: 67 percent used · resets ${session_words}
Current week (all models): 52% used · resets ${week_words}")"
want "unknown-shape status" "$(jq -r .status <<<"$reading")" unknown
printf 'PASS unknown-shape\n'

printf 'PASS: claude-usage-segments\n'
