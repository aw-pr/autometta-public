#!/usr/bin/env bash
# Frozen contract for stage card 208. When the Claude snapshot is absent,
# stale or past a reset, quota-window.py asks Claude Code itself
# (`claude -p /usage`, no model turn), parses the three usage lines into the
# snapshot contract, publishes the reading as Autometta's own claude.json and
# leaves the older reading in place on any failure.
#
# Every case runs the real scripts/quota-window.py against a stand-in claude
# binary in a temporary directory. Nothing here starts the real CLI.
#
# Usage: claude-usage-read-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 208-claude-quota-self-read: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/208-claude-quota-self-read.md
reader="$root/scripts/quota-window.py"
stub="$scratch/bin/claude"
mkdir -p "$scratch/bin"
unset AI_QUOTA_NOW_EPOCH AUTOMETTA_CLAUDE_LIVE_READ CODEX_SANDBOX_NETWORK_DISABLED
export AUTOMETTA_CLAUDE_BIN="$stub"
export AUTOMETTA_CODEX_LIVE_READ=0
export AI_QUOTA_STALE_SECONDS=600
export ANTHROPIC_API_KEY=sk-ant-contract-fixture

cat > "$stub" <<'STUB'
#!/usr/bin/env bash
log="${STUB_LOG:?}"
printf 'CALL\n' >> "$log"
printf 'CWD %s\n' "$PWD" >> "$log"
printf 'APIKEY [%s]\n' "${ANTHROPIC_API_KEY:-}" >> "$log"
for arg in "$@"; do printf 'ARG %s\n' "$arg" >> "$log"; done
case "$(cat "${STUB_MODE:?}")" in
  usage) cat "${STUB_BODY:?}" ;;
  fail) exit 1 ;;
  slow) sleep 60 ;;
esac
STUB
chmod +x "$stub"

# Reset strings in the CLI's own wording, built from the real clock so the
# year rollover and the zone conversion are exercised, with expected UTC.
eval "$(python3 - <<'PY'
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo
def words(local):
    hour = local.strftime("%I").lstrip("0") or "12"
    minute = "" if local.minute == 0 else local.strftime(":%M")
    return f"{local.strftime('%b')} {local.day} at {hour}{minute}{local.strftime('%p').lower()}"
now = datetime.now(timezone.utc)
london, york = ZoneInfo("Europe/London"), ZoneInfo("America/New_York")
session = (now.astimezone(london) + timedelta(hours=3)).replace(minute=20, second=0, microsecond=0)
week = (now.astimezone(london) + timedelta(days=40)).replace(hour=0, minute=0, second=0, microsecond=0)
fable = (now.astimezone(york) + timedelta(days=5)).replace(hour=15, minute=0, second=0, microsecond=0)
iso = lambda d: d.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
print(f"session_words='{words(session)} (Europe/London)'; session_iso={iso(session)}")
print(f"week_words='{words(week)} (Europe/London)'; week_iso={iso(week)}")
print(f"fable_words='{words(fable)} (America/New_York)'; fable_iso={iso(fable)}")
PY
)"

write_body() {
  python3 -c 'import json,sys; print(json.dumps({"type":"result","subtype":"success","is_error":False,"num_turns":0,"total_cost_usd":0,"result":sys.argv[1]}))' "$1" > "$STUB_BODY"
}
usage_text="You are currently using your subscription to power your Claude Code usage

Current session: 10% used · resets ${session_words}
Current week (all models): 39% used · resets ${week_words}
Current week (Fable): 44% used · resets ${fable_words}

What's contributing to your usage?
Last 24h · 3090 requests · 43 sessions"

case_dir=""
setup_case() {
  case_dir="$scratch/case-$1"
  mkdir -p "$case_dir/quota"
  export AI_QUOTA_DIR="$case_dir/quota" STUB_LOG="$case_dir/calls" STUB_MODE="$case_dir/mode" STUB_BODY="$case_dir/body"
  export AUTOMETTA_HOME="$case_dir/home"
  : > "$STUB_LOG"
  printf 'usage\n' > "$STUB_MODE"
  write_body "$usage_text"
}
snapshot_at() {
  local age="$1" target="${2:-$AI_QUOTA_DIR/claude.json}"
  python3 - "$age" "$target" <<'PY'
import json, sys, time
age, target = int(sys.argv[1]), sys.argv[2]
stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - age))
json.dump({"fetched_at": stamp, "observed_at": stamp, "source": "older-publisher",
           "windows": [{"key": "5-hour", "label": "5-hour", "utilization": 7,
                        "resets_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 7200))}]},
          open(target, "w"))
PY
}
calls() { grep -c '^CALL$' "$STUB_LOG" || true; }
read_claude() { python3 "$reader" claude; }
window() { jq -r --arg key "$2" ".windows[] | select(.key == \$key) | $3" <<<"$1"; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }

if run_case stale-refreshes; then
  setup_case stale-refreshes
  snapshot_at 3600
  reading="$(read_claude)"
  want "stale-refreshes status" "$(jq -r .status <<<"$reading")" known
  want "stale-refreshes source" "$(jq -r .source <<<"$reading")" claude-usage-command
  want "stale-refreshes calls" "$(calls)" 1
  want "stale-refreshes keys" "$(jq -r '[.windows[].key] | sort | join(",")' <<<"$reading")" "5-hour,weekly,weekly-fable"
  want "stale-refreshes session label" "$(window "$reading" 5-hour .label)" 5-hour
  want "stale-refreshes session used" "$(window "$reading" 5-hour '.utilization == 10')" true
  want "stale-refreshes session reset" "$(window "$reading" 5-hour .resets_at)" "$session_iso"
  want "stale-refreshes weekly label" "$(window "$reading" weekly .label)" Weekly
  want "stale-refreshes weekly used" "$(window "$reading" weekly '.utilization == 39')" true
  want "stale-refreshes weekly reset" "$(window "$reading" weekly .resets_at)" "$week_iso"
  want "stale-refreshes fable label" "$(window "$reading" weekly-fable .label)" "Weekly (Fable)"
  want "stale-refreshes fable used" "$(window "$reading" weekly-fable '.utilization == 44')" true
  want "stale-refreshes fable reset" "$(window "$reading" weekly-fable .resets_at)" "$fable_iso"
  age=$(( $(date +%s) - $(python3 -c 'import sys,datetime;print(int(datetime.datetime.fromisoformat(sys.argv[1].replace("Z","+00:00")).timestamp()))' "$(jq -r .fetched_at <<<"$reading")") ))
  (( age >= 0 && age <= 120 )) || fail "stale-refreshes fetched_at is ${age}s old, want the time of the live read"
  printf 'PASS stale-refreshes\n'
fi

if run_case absent-refreshes; then
  setup_case absent-refreshes
  reading="$(read_claude)"
  want "absent-refreshes source" "$(jq -r .source <<<"$reading")" claude-usage-command
  want "absent-refreshes calls" "$(calls)" 1
  printf 'PASS absent-refreshes\n'
fi

if run_case reset-passed-refreshes; then
  setup_case reset-passed-refreshes
  python3 - "$AI_QUOTA_DIR/claude.json" <<'PY'
import json, sys, time
g = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + s))
json.dump({"fetched_at": g(-60), "source": "older-publisher",
           "windows": [{"key": "5-hour", "label": "5-hour", "utilization": 100, "resets_at": g(-30)}]},
          open(sys.argv[1], "w"))
PY
  reading="$(read_claude)"
  want "reset-passed-refreshes source" "$(jq -r .source <<<"$reading")" claude-usage-command
  printf 'PASS reset-passed-refreshes\n'
fi

if run_case fresh-skips; then
  setup_case fresh-skips
  snapshot_at 30
  reading="$(read_claude)"
  want "fresh-skips source" "$(jq -r .source <<<"$reading")" older-publisher
  want "fresh-skips calls" "$(calls)" 0
  printf 'PASS fresh-skips\n'
fi

if run_case publishes-own-file; then
  setup_case publishes-own-file
  mkdir -p "$case_dir/app"
  snapshot_at 3600 "$case_dir/app/claude-usage.json"
  app_before="$(shasum -a 256 "$case_dir/app/claude-usage.json")"
  ln -s "$case_dir/app/claude-usage.json" "$AI_QUOTA_DIR/claude.json"
  read_claude >/dev/null
  [[ -f "$AI_QUOTA_DIR/claude.json" && ! -L "$AI_QUOTA_DIR/claude.json" ]] || fail "publishes-own-file: claude.json is not a regular file after a live read"
  want "publishes-own-file app file untouched" "$(shasum -a 256 "$case_dir/app/claude-usage.json")" "$app_before"
  published="$(cat "$AI_QUOTA_DIR/claude.json")"
  want "publishes-own-file source" "$(jq -r .source <<<"$published")" claude-usage-command
  want "publishes-own-file windows" "$(jq -r '.windows | length' <<<"$published")" 3
  jq -e '.fetched_at | type == "string"' <<<"$published" >/dev/null || fail "publishes-own-file: no fetched_at"
  [[ "$published" != *sk-ant-contract-fixture* ]] || fail "publishes-own-file: credential-shaped value published"
  second="$(read_claude)"
  want "publishes-own-file reuse calls" "$(calls)" 1
  want "publishes-own-file reuse source" "$(jq -r .source <<<"$second")" claude-usage-command
  printf 'PASS publishes-own-file\n'
fi

if run_case invocation; then
  setup_case invocation
  read_claude >/dev/null
  args="$(sed -n 's/^ARG //p' "$STUB_LOG" | paste -sd' ' -)"
  for token in -p /usage --output-format json --setting-sources project --strict-mcp-config; do
    grep -qx -- "ARG $token" "$STUB_LOG" || fail "invocation: argument $token missing from [$args]"
  done
  grep -qx 'ARG --output-format' "$STUB_LOG" && [[ "$args" == *"--output-format json"* ]] || fail "invocation: --output-format is not json in [$args]"
  [[ "$args" == *"--setting-sources project"* ]] || fail "invocation: --setting-sources is not project in [$args]"
  want "invocation api key stripped" "$(sed -n 's/^APIKEY //p' "$STUB_LOG")" "[]"
  cwd="$(sed -n 's/^CWD //p' "$STUB_LOG")"
  [[ "$cwd" != "$root" && "$cwd" != "$PWD" && "$cwd" != "$AI_QUOTA_DIR" ]] || fail "invocation: ran in $cwd, want a fresh temporary directory"
  [[ ! -e "$cwd" ]] || fail "invocation: temporary directory $cwd left behind"
  printf 'PASS invocation\n'
fi

if run_case no-reset-line; then
  setup_case no-reset-line
  write_body "Current session: 0% used
Current week (all models): 39% used · resets ${week_words}"
  reading="$(read_claude)"
  want "no-reset-line status" "$(jq -r .status <<<"$reading")" known
  want "no-reset-line session used" "$(window "$reading" 5-hour '.utilization == 0')" true
  want "no-reset-line session reset" "$(window "$reading" 5-hour .resets_at)" null
  want "no-reset-line weekly reset" "$(window "$reading" weekly .resets_at)" "$week_iso"
  printf 'PASS no-reset-line\n'
fi

if run_case failure-keeps-older; then
  for mode in unrecognised api-summary no-weekly fail slow; do
    setup_case "failure-$mode"
    snapshot_at 3600
    before="$(shasum -a 256 "$AI_QUOTA_DIR/claude.json")"
    case "$mode" in
      unrecognised) write_body "Something else entirely" ;;
      api-summary) write_body "Total cost:            \$0.0000
Total duration (API):  0s
Usage:                 0 input, 0 output, 0 cache read, 0 cache write" ;;
      no-weekly) write_body "Current session: 10% used · resets ${session_words}" ;;
      fail|slow) printf '%s\n' "$mode" > "$STUB_MODE" ;;
    esac
    started=$(date +%s)
    reading="$(read_claude)"
    elapsed=$(( $(date +%s) - started ))
    want "failure-$mode status" "$(jq -r .status <<<"$reading")" unknown
    [[ "$(jq -r .reason <<<"$reading")" == *"snapshot stale"* ]] || fail "failure-$mode: reason $(jq -r .reason <<<"$reading"), want the stale snapshot's"
    want "failure-$mode snapshot untouched" "$(shasum -a 256 "$AI_QUOTA_DIR/claude.json")" "$before"
    (( elapsed <= 25 )) || fail "failure-$mode: reader took ${elapsed}s, want the live read bounded"
  done
  setup_case failure-absent
  write_body "Something else entirely"
  reading="$(read_claude)"
  want "failure-absent reason" "$(jq -r .reason <<<"$reading")" "snapshot absent"
  [[ ! -e "$AI_QUOTA_DIR/claude.json" ]] || fail "failure-absent: wrote a snapshot from an unrecognised reply"
  printf 'PASS failure-keeps-older\n'
fi

if run_case switches-off; then
  setup_case switch-env
  snapshot_at 3600
  reading="$(AUTOMETTA_CLAUDE_LIVE_READ=0 python3 "$reader" claude)"
  want "switch-env calls" "$(calls)" 0
  want "switch-env status" "$(jq -r .status <<<"$reading")" unknown
  setup_case switch-clock
  snapshot_at 3600
  AI_QUOTA_NOW_EPOCH="$(date +%s)" python3 "$reader" claude >/dev/null
  want "switch-clock calls" "$(calls)" 0
  setup_case switch-codex-sandbox
  snapshot_at 3600
  CODEX_SANDBOX_NETWORK_DISABLED=1 python3 "$reader" claude >/dev/null
  want "switch-codex-sandbox calls" "$(calls)" 0
  setup_case switch-missing-binary
  snapshot_at 3600
  reading="$(AUTOMETTA_CLAUDE_BIN="$case_dir/no-such-claude" python3 "$reader" claude)"
  want "switch-missing-binary status" "$(jq -r .status <<<"$reading")" unknown
  printf 'PASS switches-off\n'
fi

if run_case tick-entry; then
  setup_case tick-entry
  snapshot_at 3600
  all="$(python3 "$reader" all)"
  want "tick-entry claude source" "$(jq -r .families.claude.source <<<"$all")" claude-usage-command
  want "tick-entry codex untouched" "$(jq -r '.families.codex | has("status")' <<<"$all")" true
  printf 'PASS tick-entry\n'
fi

if run_case docs; then
  for term in '/usage' AUTOMETTA_CLAUDE_LIVE_READ AUTOMETTA_CLAUDE_BIN; do
    grep -qF -- "$term" "$root/docs/observability.md" || fail "docs: observability.md does not name $term"
  done
  grep -qF AUTOMETTA_CLAUDE_LIVE_READ "$root/docs/tick-loop.md" || fail "docs: tick-loop.md does not name AUTOMETTA_CLAUDE_LIVE_READ"
  python3 - "$root/docs/observability.md" <<'PY' || fail "docs: observability.md still says Autometta makes no request for the Claude reading"
import re, sys
text = re.sub(r"\s+", " ", open(sys.argv[1]).read())
sys.exit(1 if "Autometta makes no network request" in text else 0)
PY
  printf 'PASS docs\n'
fi
# AUTOMETTA-CONTRACT-END
