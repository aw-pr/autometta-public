#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/321-dispatch-economics.md
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$tmp/controller/subscribers"
source scripts/cost-log.sh
mkdir -p "$tmp/state"
work="$tmp/work"
mkdir -p "$work" "$(budget_transcript_dir "$work")"
echo '{"requestId":"a","timestamp":"2026-12-10T00:00:00Z","message":{"usage":{"input_tokens":1000000,"cache_creation_input_tokens":2000000,"cache_creation":{"ephemeral_5m_input_tokens":1000000,"ephemeral_1h_input_tokens":1000000},"cache_read_input_tokens":1000000,"output_tokens":1000000}}}' >"$(budget_transcript_dir "$work")/s.jsonl"
echo 'advisor: model=claude-opus-5-5 input=1000000 output=0' >"$tmp/log"
for route in api subscription; do
  AUTOMETTA_CLAUDE_MODE_VERIFIER="$route" costlog_append "$tmp" batch-verification verifier 'Claude Opus 5.5 <claude-opus-5-5@local>' "$tmp/log" 4 pass "$work" 0
done
echo 'cache: write=1000000 read=0 input=0 output=0' >"$tmp/log"
AUTOMETTA_CLAUDE_MODE_VERIFIER=api costlog_append "$tmp" sdk verifier 'Claude Opus 5.5 <claude-opus-5-5@local>' "$tmp/log" 4 pass
echo 'Total tokens: 42' >"$tmp/log"
AUTOMETTA_CLAUDE_MODE_VERIFIER=api costlog_append "$tmp" thin verifier 'Claude Opus 5.5 <claude-opus-5-5@local>' "$tmp/log" 4 pass
python3 -IB - "$tmp/state/cost-log.jsonl" <<'PY'
import sys,json
a,s,w,t=map(json.loads,open(sys.argv[1]))
assert [a['auth_route'],s['auth_route']]==['api','subscription'],(a,s)
for row in a,s:
    assert row['total_tokens']==5000000 and row['model']=='claude-opus-5-5',row
    assert row['service_tier']=='standard' and row['pricing']['pricing_status']=='exact'
    assert row['cache_write_short_tokens']==row['cache_write_long_tokens']==1000000
    assert row['cost_usd_est']==37.2 and row['total_cost_usd_est']==41.2
assert a['metered_api_usd_est']==41.2 and s['metered_api_usd_est'] is None
assert w['pricing']['pricing_status']=='partial' and w['metered_api_usd_est']==4
assert t['total_tokens']==42 and t['metered_api_usd_est'] is None and t['total_cost_usd_est'] is None
PY
# AUTOMETTA-CONTRACT-END
echo PASS
