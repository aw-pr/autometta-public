#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/184-preparation-receipts.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root" PHAT_CONTROLLER_HOME="$tmp/controller" AUTOMETTA_HOME="$tmp/controller"
mkdir "$tmp/controller"
cat >"$tmp/claude" <<'DATA'
{"type":"assistant","requestId":"old","timestamp":"2026-11-24T23:59:00Z","message":{"id":"m0","model":"claude-sonnet-5-5","usage":{"input_tokens":100,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":5}}}
{"type":"assistant","requestId":"a","timestamp":"2026-11-25T00:00:01Z","message":{"id":"m1","model":"claude-sonnet-5-5","usage":{"input_tokens":7,"cache_creation_input_tokens":3,"cache_read_input_tokens":40,"output_tokens":2}}}
{"type":"assistant","requestId":"a","timestamp":"2026-11-25T00:00:02Z","message":{"id":"m1","model":"claude-sonnet-5-5","usage":{"input_tokens":7,"cache_creation_input_tokens":3,"cache_read_input_tokens":40,"output_tokens":2}}}
DATA
cat >"$tmp/codex" <<'DATA'
{"type":"session_meta","timestamp":"2026-11-24T22:00:00Z","payload":{"id":"example"}}
{"type":"turn_context","timestamp":"2026-11-24T22:00:01Z","payload":{"model":"gpt-6.2-sol"}}
{"type":"event_msg","timestamp":"2026-11-24T23:59:59Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"cached_input_tokens":90,"output_tokens":10,"total_tokens":110}}}}
{"type":"event_msg","timestamp":"2026-11-25T00:01:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":210,"cached_input_tokens":190,"output_tokens":15,"total_tokens":225}}}}
{"type":"event_msg","timestamp":"2026-11-25T00:03:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":500,"cached_input_tokens":400,"output_tokens":30,"total_tokens":530}}}}
DATA
receipt() {
  "$root/bin/autometta" prep-usage --since 2026-11-25T00:00:00Z --until 2026-11-25T00:02:00Z "$@"
}
receipt --source preparation claude "$tmp/claude" --source cold-read codex "$tmp/codex" >"$tmp/receipt"
jq -e '.elapsed_seconds == 120 and .complete == true and
  (.totals | [.input_tokens,.cached_input_tokens,.output_tokens,.total_tokens] == [20,140,7,167]) and
  (.totals.cost_usd_est > 0) and
  (.roles.preparation.total_tokens == 52) and (.roles["cold-read"].total_tokens == 115)' "$tmp/receipt" >/dev/null
receipt --source preparation claude "$tmp/claude" --source preparation claude "$tmp/claude" |
  jq -e '.totals.total_tokens == 52' >/dev/null
if receipt --source attendance claude "$tmp/missing" >"$tmp/missing.json"; then
  echo 'FAIL: unavailable source reported success' >&2; exit 1
fi
jq -e '.complete == false and .totals.total_tokens == null' "$tmp/missing.json" >/dev/null
# AUTOMETTA-CONTRACT-END
echo 'PASS: attributed preparation receipts'
