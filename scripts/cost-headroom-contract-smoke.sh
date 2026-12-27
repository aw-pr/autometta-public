#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/326-cost-headroom.md
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$tmp/controller/subscribers"
test -f scripts/cost-headroom.py || { echo 'missing cost-headroom.py'; exit 1; }
mkdir "$tmp/state"
printf 'stages:\n  - id: a\n    status: completed\n  - id: b\n    status: verifier_failed\n' > "$tmp/state/state.yaml"
echo '{"totals":{"cost_usd_est":2}}' >"$tmp/prep"
jq -nc '
def row($id;$route;$cost;$paid): {ts:"2026-12-17T00:00:00Z",dispatch_id:$id,stage_id:"a",role:"worker",model:"m",total_tokens:100,result:"pass",auth_route:$route,cost_usd_est:1,total_cost_usd_est:$cost,metered_api_usd_est:$paid,pricing:{pricing_status:"exact"}};
row("one";"api";4;2),row("one";"api";4;2),(row("two";"subscription";3;null)|.role="verifier"|.subscription_usage.status="observed"),(row("three";"subscription";1;null)|.stage_id="b"|.result="fail"),(row("four";"api";30;30)|.ts="2026-12-16T23:59:59Z")' >"$tmp/state/cost-log.jsonl"
report() { python3 -B scripts/cost-headroom.py "$tmp" --day 2026-12-17 --api-cap "$1" --prep "$tmp/prep"; }
cp "$tmp/state/cost-log.jsonl" "$tmp/before"
report 5 | jq -e '.total_tokens==300 and .equivalent_usd==8 and .metered_api_usd_est==2 and .headroom_usd==3 and .status=="within" and .landed_cards==1 and .per_landed_usd==10 and .failed_usd==1 and .by_model.m==8 and .by_role.worker==5 and .by_stage.a==7 and .observed==1 and .unavailable==1 and .partial_rows==0'
report 2 | jq -e '.status=="reached" and .headroom_usd==0'
report 1 | jq -e '.status=="reached" and .headroom_usd== -1'
cmp "$tmp/before" "$tmp/state/cost-log.jsonl"
jq -c 'select(.dispatch_id=="one")|.dispatch_id="thin"|.pricing.pricing_status="partial"' "$tmp/before" | head -1 >>"$tmp/state/cost-log.jsonl"
report 5 | jq -e '.status=="unknown" and has("headroom_usd") and .headroom_usd==null and .partial_rows==1 and .per_landed_usd==null'
if report -1; then exit 1; fi
jq -c 'select(.dispatch_id=="two")|.total_tokens=999' "$tmp/before" >>"$tmp/state/cost-log.jsonl"
if report 5; then exit 1; fi
# AUTOMETTA-CONTRACT-END
echo PASS
