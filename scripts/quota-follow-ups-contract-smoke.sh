#!/usr/bin/env bash
# Frozen contract for stage card 214. Three follow-ups from the 208 review and
# the 30 November attendance: a leftover temporary file from a reused process
# id must not stop the quota reader publishing; a failed Claude live read must
# back off instead of costing up to fifteen seconds on every tick; and
# claude-fable-5-2 must have a list price so a cost is never reported as zero.
#
# Every case runs the real scripts/quota-window.py, scripts/rates.sh and
# scripts/lib/prep-usage.py. The Claude binary is a stand-in in a temporary
# directory; nothing here starts the real CLI.
#
# Usage: quota-follow-ups-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 214-quota-follow-ups: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/214-quota-follow-ups.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
reader="$root/scripts/quota-window.py"
stub="$scratch/bin/claude"
mkdir -p "$scratch/bin"
unset AI_QUOTA_NOW_EPOCH AUTOMETTA_CLAUDE_LIVE_READ CODEX_SANDBOX_NETWORK_DISABLED AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS
export AUTOMETTA_CLAUDE_BIN="$stub"
export AUTOMETTA_CODEX_LIVE_READ=0
export AI_QUOTA_STALE_SECONDS=600

cat > "$stub" <<'STUB'
#!/usr/bin/env bash
printf 'CALL\n' >> "${STUB_LOG:?}"
case "$(cat "${STUB_MODE:?}")" in
  usage) cat "${STUB_BODY:?}" ;;
  unrecognised) printf '{"result":"Something else entirely"}\n' ;;
  fail) exit 1 ;;
  slow) sleep 60 ;;
esac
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
print(f"session_words='{words((now + timedelta(hours=3)).replace(minute=20))} (Europe/London)'")
print(f"week_words='{words((now + timedelta(days=4)).replace(hour=0, minute=0))} (Europe/London)'")
PY
)"

case_dir=""
setup_case() {
  case_dir="$scratch/case-$1"
  mkdir -p "$case_dir/quota"
  export AI_QUOTA_DIR="$case_dir/quota" STUB_LOG="$case_dir/calls" STUB_MODE="$case_dir/mode" STUB_BODY="$case_dir/body"
  export AUTOMETTA_HOME="$case_dir/home"
  : > "$STUB_LOG"
  printf 'usage\n' > "$STUB_MODE"
  python3 -c 'import json,sys; print(json.dumps({"result":sys.argv[1]}))' "Current session: 10% used · resets ${session_words}
Current week (all models): 39% used · resets ${week_words}" > "$STUB_BODY"
}
stale_snapshot() {
  python3 - "$AI_QUOTA_DIR/claude.json" <<'PY'
import json, sys, time
stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 3600))
json.dump({"fetched_at": stamp, "observed_at": stamp, "source": "older-publisher",
           "windows": [{"key": "5-hour", "label": "5-hour", "utilization": 7,
                        "resets_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 7200))}]},
          open(sys.argv[1], "w"))
PY
}
backoff_file() { printf '%s' "$AI_QUOTA_DIR/claude-live-backoff.json"; }
# failed_ago SECONDS: the back-off record as it stands that long after a failure
failed_ago() {
  python3 - "$(backoff_file)" "$1" <<'PY'
import json, sys, time
json.dump({"failed_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - float(sys.argv[2])))}, open(sys.argv[1], "w"))
PY
}
calls() { grep -c '^CALL$' "$STUB_LOG" || true; }
read_claude() { python3 "$reader" claude; }
timed_read() {  # timed_read: reading in $reading, seconds in $elapsed
  local started
  started=$(date +%s)
  reading="$(read_claude)"
  elapsed=$(( $(date +%s) - started ))
}

if run_case leftover-temp; then
  setup_case leftover-temp
  victim="$case_dir/victim.txt"
  printf 'untouched\n' > "$victim"
  python3 - "$reader" "$AI_QUOTA_DIR" "$victim" <<'PY' || fail "leftover-temp: a leftover temporary file from a reused process id stopped publication (or published through a link)"
import importlib.util, json, os, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("quota_window", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
quota_dir, victim = Path(sys.argv[2]), Path(sys.argv[3])
os.environ["AI_QUOTA_DIR"] = str(quota_dir)
module.os.getpid = lambda: 4242
reading = {"family": "claude", "fetched_at": "2026-12-01T10:00:00Z", "source": "claude-usage-command",
           "windows": [{"key": "5-hour", "label": "5-hour", "utilization": 1.0, "resets_at": None}]}
(quota_dir / "claude.json.tmp.4242").write_text("leftover\n")
assert module.publish_snapshot(reading) is True, "regular leftover"
assert json.loads((quota_dir / "claude.json").read_text())["source"] == "claude-usage-command"
assert not (quota_dir / "claude.json.tmp.4242").exists(), "leftover remains"
(quota_dir / "claude.json.tmp.4242").symlink_to(victim)
assert module.publish_snapshot(reading) is True, "linked leftover"
assert victim.read_text() == "untouched\n", "wrote through a link"
assert not (quota_dir / "claude.json.tmp.4242").is_symlink(), "link remains"
PY
  printf 'PASS leftover-temp\n'
fi

if run_case backoff-after-failure; then
  for mode in fail unrecognised; do
    setup_case "backoff-$mode"
    stale_snapshot
    printf '%s\n' "$mode" > "$STUB_MODE"
    before="$(shasum -a 256 "$AI_QUOTA_DIR/claude.json")"
    read_claude >/dev/null
    want "backoff-$mode first read calls" "$(calls)" 1
    [[ -f "$(backoff_file)" ]] || fail "backoff-$mode: no back-off record under AI_QUOTA_DIR after a failed read"
    jq -e '.failed_at | type == "string"' "$(backoff_file)" >/dev/null || fail "backoff-$mode: the record carries no failed_at"
    timed_read
    want "backoff-$mode second read calls" "$(calls)" 1
    want "backoff-$mode second read status" "$(jq -r .status <<<"$reading")" unknown
    [[ "$(jq -r .reason <<<"$reading")" == *"snapshot stale"* ]] || fail "backoff-$mode: the back-off read lost the stale snapshot's reason: $(jq -r .reason <<<"$reading")"
    (( elapsed <= 5 )) || fail "backoff-$mode: the read inside the back-off took ${elapsed}s"
    want "backoff-$mode snapshot untouched" "$(shasum -a 256 "$AI_QUOTA_DIR/claude.json")" "$before"
    failed_ago 120
    read_claude >/dev/null
    want "backoff-$mode inside 300 s still quiet" "$(calls)" 1
    failed_ago 301
    read_claude >/dev/null
    want "backoff-$mode after 300 s calls again" "$(calls)" 2
    leftovers="$(find "$AI_QUOTA_DIR" -name '*.tmp.*' | wc -l | tr -d ' ')"
    want "backoff-$mode no temporary files left" "$leftovers" 0
  done
  setup_case backoff-absent
  printf 'fail\n' > "$STUB_MODE"
  read_claude >/dev/null
  read_claude >/dev/null
  want "backoff-absent calls" "$(calls)" 1
  printf 'PASS backoff-after-failure\n'
fi

if run_case backoff-after-timeout; then
  setup_case backoff-timeout
  stale_snapshot
  printf 'slow\n' > "$STUB_MODE"
  timed_read
  (( elapsed <= 25 )) || fail "backoff-timeout: the failing read took ${elapsed}s"
  [[ -f "$(backoff_file)" ]] || fail "backoff-timeout: no back-off record after a timed-out read"
  timed_read
  want "backoff-timeout second read calls" "$(calls)" 1
  (( elapsed <= 5 )) || fail "backoff-timeout: the read inside the back-off took ${elapsed}s, want no wait"
  printf 'PASS backoff-after-timeout\n'
fi

if run_case backoff-clears; then
  setup_case backoff-clears
  stale_snapshot
  printf 'fail\n' > "$STUB_MODE"
  read_claude >/dev/null
  printf 'usage\n' > "$STUB_MODE"
  failed_ago 301
  reading="$(read_claude)"
  want "backoff-clears source" "$(jq -r .source <<<"$reading")" claude-usage-command
  [[ ! -e "$(backoff_file)" ]] || fail "backoff-clears: the record outlived a successful read"
  printf 'PASS backoff-clears\n'
fi

if run_case backoff-bounds; then
  setup_case backoff-garbage
  stale_snapshot
  printf 'not json\n' > "$(backoff_file)"
  read_claude >/dev/null
  want "backoff-bounds unreadable record calls" "$(calls)" 1
  setup_case backoff-future
  stale_snapshot
  failed_ago -3600
  read_claude >/dev/null
  want "backoff-bounds future record calls" "$(calls)" 1
  setup_case backoff-env
  stale_snapshot
  printf 'fail\n' > "$STUB_MODE"
  AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=0 python3 "$reader" claude >/dev/null
  AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=0 python3 "$reader" claude >/dev/null
  want "backoff-bounds zero turns it off" "$(calls)" 2
  setup_case backoff-env-long
  stale_snapshot
  printf 'fail\n' > "$STUB_MODE"
  AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=7200 python3 "$reader" claude >/dev/null
  failed_ago 3600
  AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=7200 python3 "$reader" claude >/dev/null
  want "backoff-bounds override lengthens it" "$(calls)" 1
  setup_case backoff-fresh
  python3 - "$AI_QUOTA_DIR/claude.json" <<'PY'
import json, sys, time
g = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + s))
json.dump({"fetched_at": g(-30), "source": "older-publisher",
           "windows": [{"key": "5-hour", "label": "5-hour", "utilization": 7, "resets_at": g(7200)}]}, open(sys.argv[1], "w"))
PY
  failed_ago 10
  reading="$(read_claude)"
  want "backoff-bounds fresh snapshot source" "$(jq -r .source <<<"$reading")" older-publisher
  want "backoff-bounds fresh snapshot calls" "$(calls)" 0
  printf 'PASS backoff-bounds\n'
fi

if run_case fable-5-2-priced; then
  rate() { bash -c '. "$1"; rate_for_model "$2"' _ "$root/scripts/rates.sh" "$1"; }
  want "fable-5-2-priced rate" "$(rate claude-fable-5-2)" '8.0 0.20 40.0'
  want "fable-5-1 unchanged" "$(rate claude-fable-5-1)" '10.0 0.25 50.0'
  want "fable-5 unchanged" "$(rate claude-fable-5)" '10.0 1.0 50.0'
  want "opus-5-5 unchanged" "$(rate claude-opus-5-5)" '4.0 0.2 20.0'
  slug="$(bash -c '. "$1"; claude_model_for_identity "$2"' _ "$root/scripts/models.sh" 'Claude Fable 5.2 <claude-fable-5-2@local>')"
  want "fable-5-2-priced identity routes to" "$slug" claude-fable-5-2
  python3 - "$root" <<'PY' || fail "fable-5-2-priced: prep-usage reports no list price for claude-fable-5-2"
import importlib.util, sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root / "scripts" / "lib"))
spec = importlib.util.spec_from_file_location("prep_usage", root / "scripts" / "lib" / "prep-usage.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
assert module.rates_for("claude-fable-5-2") == (8.0, 0.20, 40.0), module.rates_for("claude-fable-5-2")
PY
  printf 'PASS fable-5-2-priced\n'
fi

if run_case current-identities-priced; then
  for identity in 'Claude Sonnet 5.5 <claude-sonnet-5-5@local>' 'Claude Opus 5.5 <claude-opus-5-5@local>' 'Claude Fable 5.2 <claude-fable-5-2@local>'; do
    model="$(bash -c '. "$1"; claude_model_for_identity "$2"' _ "$root/scripts/models.sh" "$identity")"
    priced="$(bash -c '. "$1"; rate_for_model "$2"' _ "$root/scripts/rates.sh" "$model")"
    [[ -n "$priced" ]] || fail "current-identities-priced: $identity runs on $model, which has no list price"
  done
  for identity in 'GPT-6.2 Sol <gpt-6-2-sol@local>' 'GPT-6.2 Astra <gpt-6-2-astra@local>' 'GPT-6.1 Sol <gpt-6-1-sol@local>'; do
    model="$(bash -c '. "$1"; codex_cloud_model_for_identity "$2"' _ "$root/scripts/models.sh" "$identity")"
    priced="$(bash -c '. "$1"; rate_for_model "$2"' _ "$root/scripts/rates.sh" "$model")"
    [[ -n "$priced" ]] || fail "current-identities-priced: $identity runs on $model, which has no list price"
  done
  printf 'PASS current-identities-priced\n'
fi
if run_case docs; then
  for term in claude-live-backoff.json AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS 'Unknown is not zero utilisation'; do
    python3 - "$root/docs/observability.md" "$term" <<'PY' || fail "docs: observability.md does not say [$term]"
import re, sys
text = re.sub(r"\s+", " ", open(sys.argv[1]).read())
sys.exit(0 if sys.argv[2] in text else 1)
PY
  done
  grep -qF AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS "$root/docs/tick-loop.md" || fail "docs: tick-loop.md does not name AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS"
  printf 'PASS docs\n'
fi
# AUTOMETTA-CONTRACT-END
