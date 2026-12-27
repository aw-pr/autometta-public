#!/usr/bin/env bash
# Frozen contract for stage card 469. A Claude usage read that timed out while
# the last reading was low is tried again after a minute with more time, and
# the back-off record says why the read failed. A session line the reader
# cannot parse makes the whole reply unknown.
#
# Every case runs the real scripts/quota-window.py against a stand-in claude
# binary in a temporary directory. Nothing here starts the real CLI.
#
# Usage: slow-usage-read-retries-soon-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 469-slow-usage-read-retries-soon: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/469-slow-usage-read-retries-soon.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
case "$only" in
  ''|cause|retry|second-timeout|new-streak|low-line|other-causes|setting|session-line|docs) ;;
  *) fail "no case named $only" ;;
esac
reader="$root/scripts/quota-window.py"
stub="$scratch/claude"
unset AI_QUOTA_NOW_EPOCH AUTOMETTA_CLAUDE_LIVE_READ CODEX_SANDBOX_NETWORK_DISABLED AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS
export AUTOMETTA_CLAUDE_BIN="$stub" AUTOMETTA_CODEX_LIVE_READ=0 AI_QUOTA_STALE_SECONDS=600

cat > "$stub" <<'STUB'
#!/usr/bin/env bash
printf 'CALL\n' >> "${STUB_LOG:?}"
usage='{"result":"Current session: 12% used\nCurrent week (all models): 39% used"}'
case "$(cat "${STUB_MODE:?}")" in
  usage) printf '%s\n' "$usage" ;;
  late) sleep 22; printf '%s\n' "$usage" ;;
  later) sleep 36; printf '%s\n' "$usage" ;;
  hang) exec sleep 90 ;;
  exit) exit 1 ;;
  killed) kill -KILL $$ ;;
  no-text) printf '{"result":null}\n' ;;
  not-json) printf 'Something else entirely\n' ;;
  bad-session) printf '{"result":"%s\\nCurrent week (all models): 39%% used"}\n' "$(cat "${STUB_MODE}.line")" ;;
  no-session) printf '{"result":"Current week (all models): 39%% used"}\n' ;;
  no-weekly) printf '{"result":"Current session: 12%% used"}\n' ;;
esac
STUB
chmod +x "$stub"

# setup NAME MODE [SESSION WEEKLY]: a reading an hour old, or none.
setup() {
  local dir="$scratch/case-$1"
  mkdir -p "$dir/quota"
  export AI_QUOTA_DIR="$dir/quota" STUB_LOG="$dir/calls" STUB_MODE="$dir/mode" AUTOMETTA_HOME="$dir/home"
  : > "$STUB_LOG"
  printf '%s\n' "$2" > "$STUB_MODE"
  [[ -n "${3:-}" ]] || return 0
  python3 - "$AI_QUOTA_DIR/claude.json" "$3" "$4" <<'PY'
import json, sys, time
g = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + s))
json.dump({"fetched_at": g(-3600), "observed_at": g(-3600), "source": "older-publisher",
           "windows": [{"key": "5-hour", "label": "5-hour", "utilization": float(sys.argv[2]), "resets_at": g(7200)},
                       {"key": "weekly", "label": "Weekly", "utilization": float(sys.argv[3]), "resets_at": g(259200)}]},
          open(sys.argv[1], "w"))
PY
}
record() { printf '%s' "$AI_QUOTA_DIR/claude-live-backoff.json"; }
# aged SECONDS: the reader's own record, as it stands that long after the failure
aged() {
  python3 - "$(record)" "$1" <<'PY'
import json, sys, time
value = json.load(open(sys.argv[1]))
value["failed_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - float(sys.argv[2])))
json.dump(value, open(sys.argv[1], "w"))
PY
}
calls() { grep -c '^CALL$' "$STUB_LOG" || true; }
elapsed=0
read_claude() {
  local started
  started=$(date +%s)
  reading="$(python3 "$reader" claude)"
  elapsed=$(( $(date +%s) - started ))
}
# held NAME CALLS: no new read ran, and the old reading was not passed off as current
held() {
  want "$1 calls" "$(calls)" "$2"
  want "$1 reading" "$(jq -r '"\(.status) \(.windows | length)"' <<<"$reading")" "unknown 0"
}
fresh() {
  want "$1 calls" "$(calls)" "$2"
  want "$1 reading" "$(jq -r '"\(.status) \(.source) \(.windows[] | select(.key == "weekly") | .utilization == 39)"' <<<"$reading")" "known claude-usage-command true"
  [[ ! -e "$(record)" ]] || fail "$1: the back-off record outlived a good read"
}
# The reader writes one real timeout record; later cases copy it.
timed_out() {
  if [[ ! -f "$scratch/timeout.json" ]]; then
    local mode
    mode="$(cat "$STUB_MODE")"
    printf 'hang\n' > "$STUB_MODE"
    read_claude
    held "a first read that hangs" 1
    (( elapsed <= 25 )) || fail "a first read took ${elapsed}s, want the 15 second limit"
    cp "$(record)" "$scratch/timeout.json"
    printf '%s\n' "$mode" > "$STUB_MODE"
    : > "$STUB_LOG"
  fi
  cp "$scratch/timeout.json" "$(record)"
}

if run_case cause; then
  while IFS=' ' read -r mode cause; do
    setup "cause-$mode" "$mode" 7 20
    read_claude
    held "cause $mode" 1
    want "cause recorded for $mode" "$(jq -r .cause "$(record)")" "$cause"
    jq -e '.failed_at | type == "string"' "$(record)" >/dev/null || fail "cause $mode: no failed_at"
  done <<'MODES'
exit exit
killed exit
not-json unrecognised
no-text unrecognised
no-weekly unrecognised
MODES
  setup cause-hang hang 7 20
  timed_out
  want "cause recorded for a hang" "$(jq -r .cause "$(record)")" timeout
  printf 'PASS cause\n'
fi

if run_case retry; then
  setup retry late 7 20
  timed_out
  aged 45
  read_claude
  held "45 s after a timeout" 0
  aged 65
  read_claude
  fresh "a 22 second reply 65 s after a timeout" 1
  printf 'PASS retry\n'
fi

if run_case second-timeout; then
  setup second-timeout hang 7 20
  timed_out
  aged 65
  read_claude
  held "a retry that hangs" 1
  (( elapsed >= 40 && elapsed <= 60 )) || fail "a retry that hangs took ${elapsed}s, want the 45 second limit"
  want "a second timeout's cause" "$(jq -r .cause "$(record)")" timeout
  aged 280
  read_claude
  held "280 s after a second timeout" 1
  aged 305
  printf 'later\n' > "$STUB_MODE"
  read_claude
  fresh "a 36 second reply 305 s after a second timeout" 2
  printf 'PASS second-timeout\n'
fi

# Another publisher's good reading, newer than the second failure and stale by
# now, ends the run of timeouts: the next one is a first one again.
if run_case new-streak; then
  setup new-streak hang 7 20
  timed_out
  aged 65
  read_claude
  held "a second timeout in a row" 1
  aged 2000
  python3 - "$AI_QUOTA_DIR/claude.json" <<'PY'
import json, sys, time
value = json.load(open(sys.argv[1]))
value["fetched_at"] = value["observed_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 1200))
json.dump(value, open(sys.argv[1], "w"))
PY
  read_claude
  held "a timeout after a good reading" 2
  aged 65
  printf 'usage\n' > "$STUB_MODE"
  read_claude
  fresh "65 s after a timeout that follows a good reading" 3
  printf 'PASS new-streak\n'
fi

if run_case low-line; then
  setup low-at-50 usage 50 50
  timed_out
  aged 65
  read_claude
  fresh "every window at 50" 1
  for pair in "7 51" "51 7"; do
    setup "high-${pair/ /-}" usage "${pair% *}" "${pair#* }"
    timed_out
    aged 65
    read_claude
    held "windows at $pair, 65 s" 0
    aged 305
    read_claude
    fresh "windows at $pair, 305 s" 1
  done
  setup high-limit hang 7 51
  timed_out
  aged 305
  read_claude
  held "windows at 7 51, a read that hangs" 1
  (( elapsed <= 25 )) || fail "windows at 7 51: the read took ${elapsed}s, want the 15 second limit"
  for kind in absent malformed; do
    setup "last-$kind" usage
    [[ "$kind" == absent ]] || printf 'not json\n' > "$AI_QUOTA_DIR/claude.json"
    timed_out
    aged 65
    read_claude
    held "a last reading that is $kind" 0
  done
  setup last-no-source usage 7 20
  python3 - "$AI_QUOTA_DIR/claude.json" <<'PY'
import json, sys
value = json.load(open(sys.argv[1]))
del value["source"]
json.dump(value, open(sys.argv[1], "w"))
PY
  timed_out
  aged 65
  read_claude
  held "a last reading with low windows and no source" 0
  printf 'PASS low-line\n'
fi

if run_case other-causes; then
  for mode in exit no-weekly; do
    setup "other-$mode" "$mode" 7 20
    read_claude
    aged 65
    read_claude
    held "65 s after $mode" 1
    aged 305
    printf 'usage\n' > "$STUB_MODE"
    read_claude
    fresh "305 s after $mode" 2
  done
  setup other-old-record usage 7 20
  printf '{"failed_at": ""}\n' > "$(record)"
  aged 65
  read_claude
  held "a record with no cause, 65 s" 0
  aged 305
  read_claude
  fresh "a record with no cause, 305 s" 1
  printf 'PASS other-causes\n'
fi

if run_case setting; then
  export AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=20
  setup setting-20 hang 7 20
  read_claude
  held "a 20 second setting, a read that hangs" 1
  aged 30
  printf 'usage\n' > "$STUB_MODE"
  read_claude
  fresh "a 20 second setting, 30 s after a timeout" 2
  export AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=7200
  setup setting-7200 exit 7 20
  read_claude
  aged 3600
  printf 'usage\n' > "$STUB_MODE"
  read_claude
  held "a 7200 second setting, 3600 s after a failure" 1
  export AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=0
  setup setting-0 exit 7 20
  read_claude
  [[ ! -e "$(record)" ]] || fail "a zero setting left a back-off record"
  read_claude
  held "a zero setting, the next read" 2
  unset AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS
  printf 'PASS setting\n'
fi

if run_case session-line; then
  number=0
  while IFS= read -r line; do
    number=$((number + 1))
    setup "session-line-$number" bad-session 7 20
    printf '%s' "$line" > "$STUB_MODE.line"
    read_claude
    held "a reply with [$line]" 1
    want "cause for [$line]" "$(jq -r '.cause // empty' "$(record)" 2>/dev/null || true)" unrecognised
    want "published after [$line]" "$(jq -r .source "$AI_QUOTA_DIR/claude.json")" older-publisher
  done <<'LINES'
Current session: 67 percent used
Current session: unavailable
Current session (5 hours): 67% used
   Current session: 67 percent used
LINES
  setup session-line-absent no-session 7 20
  read_claude
  fresh "a reply with no session line" 1
  want "windows with no session line" "$(jq -r '[.windows[].key] | join(",")' <<<"$reading")" weekly
  printf 'PASS session-line\n'
fi

if run_case docs; then
  python3 - "$root/docs/observability.md" <<'PY' || fail "docs: the claude-live-backoff.json paragraph does not give the causes, the 50% line and the retry"
import re, sys
paragraphs = [re.sub(r"\s+", " ", p) for p in open(sys.argv[1]).read().split("\n\n")]
text = " ".join(p for p in paragraphs if "claude-live-backoff.json" in p)
missing = [t for t in ("`timeout`", "`exit`", "`unrecognised`", "50%", "45 seconds", "one minute") if t not in text]
sys.exit(f"missing {missing}" if missing else 0)
PY
  printf 'PASS docs\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: slow-usage-read-retries-soon\n'
