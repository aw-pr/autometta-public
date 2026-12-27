#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/320-cache-write-durations.md
cd "$(dirname "$0")/.."
source scripts/budget.sh
tmp="$(mktemp -d "$PWD/.cache-duration.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$tmp/sessions"
work="$tmp/work"
project="$(budget_transcript_dir "$work")"
mkdir -p "$work" "$project" "$tmp/sessions" "$tmp/state"
cat > "$project/dispatch.jsonl" <<'JSON'
{"timestamp":"2023-01-01T00:00:00Z","requestId":"old","message":{"usage":{"input_tokens":99,"cache_creation_input_tokens":90,"cache_creation":{"ephemeral_5m_input_tokens":40,"ephemeral_1h_input_tokens":50}}}}
{"timestamp":"2024-01-01T00:00:00Z","requestId":"a","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":30,"output_tokens":4,"cache_creation_input_tokens":12,"cache_creation":{"ephemeral_5m_input_tokens":5,"ephemeral_1h_input_tokens":7}}}}
{"timestamp":"2024-01-01T00:00:01Z","requestId":"a","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":30,"output_tokens":4,"cache_creation_input_tokens":12,"cache_creation":{"ephemeral_5m_input_tokens":5,"ephemeral_1h_input_tokens":7}}}}
{"timestamp":"2024-01-01T00:00:02Z","requestId":"b","message":{"usage":{"input_tokens":3,"cache_read_input_tokens":6,"output_tokens":2,"cache_creation_input_tokens":13,"cache_creation":{"ephemeral_5m_input_tokens":2,"ephemeral_1h_input_tokens":11}}}}
{"timestamp":"2024-01-01T00:00:03Z","requestId":"c","message":{"usage":{"input_tokens":1,"cache_creation_input_tokens":9,"output_tokens":3}}}
JSON
cat > "$tmp/sessions/run.jsonl" <<JSON
{"type":"session_meta","payload":{"timestamp":"2024-01-01T00:00:00Z","cwd":"$work"}}
{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":40,"cached_input_tokens":17,"output_tokens":8,"total_tokens":48}}}}
JSON

fail() { printf 'FAIL: 320-cache-write-durations: %s\n' "$*" >&2; exit 1; }
unset AUTOMETTA_TOKEN_CACHE_WRITES AUTOMETTA_TOKEN_CACHE_DURATIONS
since=1704067200
expect() {
  local got
  got="$(budget_parse_dispatch_tokens_from_transcript "$work" "$since" "$1")" || fail "$1 parser exited non-zero"
  [[ "$got" == "$2" ]] || fail "$1 expected [$2], got [$got]"
}

if [[ "${1:-}" != legacy ]]; then
  AUTOMETTA_TOKEN_CACHE_WRITES=1 AUTOMETTA_TOKEN_CACHE_DURATIONS=1 expect claude '48 36 9 34 7 18'
  AUTOMETTA_TOKEN_CACHE_WRITES=1 AUTOMETTA_TOKEN_CACHE_DURATIONS=1 expect codex '23 17 8 0 0 0'
fi
for family in claude codex; do
  if [[ "$family" == claude ]]; then
    triple='48 36 9'
    writes=34
  else
    triple='23 17 8'
    writes=0
  fi
  expect "$family" "$triple"
  AUTOMETTA_TOKEN_CACHE_DURATIONS=1 expect "$family" "$triple"
  AUTOMETTA_TOKEN_CACHE_WRITES=1 expect "$family" "$triple $writes"
  AUTOMETTA_TOKEN_CACHE_WRITES=1 AUTOMETTA_TOKEN_CACHE_DURATIONS=0 expect "$family" "$triple $writes"
done

echo '{"tokens_spent":2,"lifetime_tokens_spent":10}' > "$tmp/state/budget.json"
budget_account_tokens_from_dispatch "$tmp" "$tmp/unused.log" worker "$work" "$since" claude
jq -e '.tokens_spent == 95 and .lifetime_tokens_spent == 103' "$tmp/state/budget.json" >/dev/null || fail 'expected a 93 token charge'
# AUTOMETTA-CONTRACT-END
echo 'PASS: 320-cache-write-durations'
