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

# Matched case-insensitively against the closing error.
USAGE_LIMIT_PATTERN='session[ _-]limit|usage[ _-]limit|limit reached|hit your .{0,24}limit|reached your .{0,24}limit|too many requests|rate[ _-]limit|overloaded_error|quota exceeded|credit balance|insufficient credit|at capacity|HTTP 429|status 429|"code": *429'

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

# Hold a possible Codex trailer until the number confirms it. A lone
# heading or number must still displace any earlier error.
provider_closing_error() {
  local log_path="${1:-}" completion_signal="${2:-}"
  [[ -f "$log_path" && ! -f "$completion_signal" ]] || return 1
  LC_ALL=C awk '
    { sub(/\r$/, "") }
    /^[[:space:]]*$/ || /^hook: / || /^SessionEnd hook \[/ { next }
    /^Total tokens: [0-9]+[[:space:]]*$/ { next }
    /^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]+([.][0-9]+)?Z[[:space:]]+(ERROR|WARN)[[:space:]]/ { next }
    {
      if (heading && /^[[:space:]]*[0-9]+(,[0-9][0-9][0-9])*[[:space:]]*$/) {
        heading = 0
        next
      }
      if (heading) last = "tokens used"
      heading = /^[[:space:]]*tokens used[[:space:]]*$/
      if (!heading) last = $0
    }
    END { if (!heading && last != "") print last }
  ' "$log_path" | LC_ALL=C grep -iE \
    "^(ERROR: |You've (hit|reached) your |API Error([: ]|$)|Credit balance |(Claude AI )?(usage|session|weekly|5-hour) limit reached|([a-z_][a-z0-9_.]*)?(Error|Exception): |verify-sdk.*: )"
}

provider_limit_error() {
  grep -iqE "$USAGE_LIMIT_PATTERN" <<<"$1" &&
    ! grep -iqE "$PROVIDER_CONTENT_REFUSAL_PATTERN" <<<"$1"
}

# usage_limit_hit <log_path> [completion_signal]
# Print only a closing refusal from an unfinished role. All misses return 1.
usage_limit_hit() {
  local hit
  hit="$(provider_closing_error "$@")" || return 1
  provider_limit_error "$hit" || return 1
  printf '%s\n' "$hit"
}

provider_connection_error() {
  [[ -n "$1" ]] || return 1
  grep -iqE "$PROVIDER_CONTENT_REFUSAL_PATTERN" <<<"$1" && return 1
  grep -iqE \
    -e '(status( code)?|HTTP(/[0-9.]+)?|error( code)?|exception|verify-sdk[^:]*):? +50[234]([^[:alnum:]_]|$)' \
    -e '502 Bad Gateway|503 Service Unavailable|504 Gateway Timeout' \
    -e 'stream disconnected before completion|error sending request|no such host|dns error' \
    -e 'connection (error|refus(ed|al)|reset|closed?|timed?[ -]?out)|unable to connect|fetch failed' \
    -e 'ECONNRESET|ECONNREFUSED|ENOTFOUND|EAI_AGAIN|ETIMEDOUT' <<<"$1"
}

provider_content_refusal() {
  provider_closing_error "$1" | grep -iE "$PROVIDER_CONTENT_REFUSAL_PATTERN" >/dev/null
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
