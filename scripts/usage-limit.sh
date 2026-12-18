#!/usr/bin/env bash
# usage-limit.sh - shared detection for provider refusals.
#
# A subscription worker that has run out of window does not crash and does not
# work: the CLI prints one short refusal and exits clean. On 2026-08-16 that
# looked like a 63-byte log reading
#
#   You've hit your session limit · resets 1:10pm (Europe/London)
#
# Nothing in the reap path could tell that apart from a stage that genuinely
# failed, so two stages that were never attempted were marked stalled and the
# refusals walked the consecutive-failure cap into a halt. A refusal is not a
# failure — the work has not been tried yet.
#
# Sourced by tick.sh to classify provider refusals. The dashboard scanner
# uses its own banner rule in scan-usage-limits.sh.

# Matched case-insensitively against the whole log.
USAGE_LIMIT_PATTERN='session[ _-]limit|usage[ _-]limit|limit reached|hit your .{0,24}limit|reached your .{0,24}limit|too many requests|rate[ _-]limit|overloaded_error|quota exceeded|credit balance|insufficient credit|at capacity|HTTP 429|status 429|"code": *429'

# Lines that merely *name* this machinery are not refusals. This is a narrow
# first pass; the completion signal supplied to usage_limit_hit is the
# load-bearing distinction between a provider refusal and completed work that
# discussed one. Applied after USAGE_LIMIT_PATTERN, never instead of it.
USAGE_LIMIT_EXCLUDE='scan-usage-limits|usage-limit\.sh|USAGE_LIMIT_|usage_limit_|--usage-limit'
PROVIDER_CONTENT_REFUSAL_PATTERN='^ERROR: This content was flagged for possible cybersecurity risk[.]($| .+)'

# A reset named shortly before the refusal was parsed has already happened.
USAGE_LIMIT_RESET_GRACE_SECONDS=900

# Provider session windows are five hours. Even a bad date inference must not
# park dispatch for longer than one complete window plus margin.
USAGE_LIMIT_MAX_PAUSE_SECONDS=21600

# A worker exit is an instant refusal, rewound with its run worktree left as
# it was, only when its log was last written within this many seconds of
# started_at (inclusive). A later match may be the worker's own output, so its
# work is pinned on a wip ref before any rewind. Log size is not part of the
# bound: a codex log opens with a multi-kilobyte echo of the prompt.
# shellcheck disable=SC2034 # read by tick.sh, which sources this file
USAGE_LIMIT_INSTANT_SECONDS=60

# How many non-instant limit exits one stage may be pinned and rewound before
# the next takes the ordinary missing-envelope path and counts as a failure.
# shellcheck disable=SC2034 # read by tick.sh, which sources this file
USAGE_LIMIT_MAX_REWINDS=2

# usage_limit_hit <log_path> [completion_signal]
# Exit 0 and print the first matching line when the log carries a refusal.
# Exit 1 otherwise (including a missing log or a completed role). Provider
# refusals do not produce a worker handoff or verifier artefact; finished work
# does, even when its source, prompt or commit subject contains limit wording.
usage_limit_hit() {
  local log_path="${1:-}"
  local completion_signal="${2:-}"
  [[ -n "$log_path" && -f "$log_path" ]] || return 1
  [[ -z "$completion_signal" || ! -f "$completion_signal" ]] || return 1
  local hit
  hit="$(grep -iE "$USAGE_LIMIT_PATTERN" "$log_path" 2>/dev/null \
         | grep -ivE "$USAGE_LIMIT_EXCLUDE" 2>/dev/null \
         | grep -vE -e $'^ *[0-9]+\t' -e "$PROVIDER_CONTENT_REFUSAL_PATTERN" \
         | head -n 1 || true)"
  [[ -n "$hit" ]] || return 1
  printf '%s\n' "$hit"
}

# Match the last substantive record, skipping a complete Codex usage trailer.
provider_content_refusal() {
  local log_path="$1"
  [[ -f "$log_path" ]] || return 1
  awk -v refusal_pattern="$PROVIDER_CONTENT_REFUSAL_PATTERN" '
    /[^[:space:]]/ {
      sub(/\r$/, "")
      before_trailer = previous
      previous = last
      last = $0
    }
    END {
      if (previous ~ /^[[:space:]]*tokens used[[:space:]]*$/ &&
          last ~ /^[[:space:]]*[0-9]+(,[0-9][0-9][0-9])*[[:space:]]*$/)
        last = before_trailer
      exit (last !~ refusal_pattern)
    }
  ' "$log_path"
}

# usage_limit_reset_epoch <refusal_line> [now_epoch]
# Print the capped reset epoch from a Claude "resets" or Codex "try again at"
# time. Print nothing when the line carries no usable reset time.
#
# The optional clock is an offline-fixture seam; production callers omit it.
usage_limit_reset_epoch() {
  local line="${1:-}"
  local now_epoch="${2:-}"
  [[ -n "$line" ]] || return 0
  python3 - "$line" "$now_epoch" \
    "$USAGE_LIMIT_RESET_GRACE_SECONDS" "$USAGE_LIMIT_MAX_PAUSE_SECONDS" <<'PY'
import datetime as dt
import re
import sys
import time
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError


def claude_reset_zone(parenthesis):
    if parenthesis is None:
        return None
    if re.fullmatch(r"in\s+(?:about\s+)?\d+\s+(?:days?|hours?|minutes?|seconds?)",
                    parenthesis.strip(), re.IGNORECASE):
        return None
    return ZoneInfo(parenthesis)


line = sys.argv[1]
now_epoch = sys.argv[2]
grace_seconds = int(sys.argv[3])
max_pause_seconds = int(sys.argv[4])
claude = re.search(
    r"\bresets?\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?"
    r"(?:\s*([ap]\.?m\.?))?(?![\w:])(?:\s*\(([^()]*)\))?",
    line,
    re.IGNORECASE,
)
month = day = year = zone_name = None
if claude:
    hour, minute, meridiem, zone_name = claude.groups()
else:
    codex = re.search(
        r"\btry again at\s+(?:([a-z]{3})\s+(\d{1,2})(?:st|nd|rd|th)?,\s+(\d{4})\s+)?"
        r"(\d{1,2}):(\d{2})\s+([ap]m)\b",
        line,
        re.IGNORECASE,
    )
    if not codex:
        sys.exit(0)
    month, day, year, hour, minute, meridiem = codex.groups()

hour = int(hour)
minute = int(minute or 0)
if meridiem:
    if not 1 <= hour <= 12:
        sys.exit(0)
    hour = hour % 12 + (12 if meridiem.lower().startswith("p") else 0)

try:
    now_epoch = int(now_epoch) if now_epoch else int(time.time())
    zone = claude_reset_zone(zone_name)
    if month is not None:
        months = "jan feb mar apr may jun jul aug sep oct nov dec".split()
        target = dt.datetime(int(year), months.index(month.lower()) + 1, int(day), hour, minute)
        reset = int(target.timestamp())
        if reset < now_epoch:
            sys.exit(0)
    else:
        now = dt.datetime.fromtimestamp(now_epoch, zone)
        target = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
        reset = int(target.timestamp())
        # A reset just passed, including across midnight, means the window is open.
        if reset > now_epoch:
            previous = int((target - dt.timedelta(days=1)).timestamp())
        else:
            previous = reset
        if 0 <= now_epoch - previous <= grace_seconds:
            reset = now_epoch
        elif reset <= now_epoch:
            reset = int((target + dt.timedelta(days=1)).timestamp())
except (OSError, OverflowError, ValueError, ZoneInfoNotFoundError):
    sys.exit(0)

print(min(reset, now_epoch + max_pause_seconds))
PY
}
