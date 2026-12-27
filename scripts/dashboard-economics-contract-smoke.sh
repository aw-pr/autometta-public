#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/325-dashboard-economics.md
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$tmp/controller/subscribers"
repo="$tmp/repo"
mkdir -p "$repo/state"
printf 'repo_path: "%s"\nmanifest_path: "%s/.autometta.local.yaml"\nweight: 100\nenabled: true\n' "$repo" "$repo" >"$tmp/controller/subscribers/repo.yaml"
echo 'version: 1' > "$repo/.autometta.local.yaml"
printf 'version: 1\ncurrent_stage: null\nstages: []\n' >"$repo/state/state.yaml"
jq -nc --arg ts "$(date -u +%FT%TZ)" '
def row($route;$cost;$api): {ts:$ts,stage_id:"01-test",role:"worker",identity:"Worker",model:"gpt-6.2-sol",auth_route:$route,total_tokens:3,input_tokens:1,cached_input_tokens:1,output_tokens:1,result:"pass",cost_usd_est:$cost,total_cost_usd_est:$cost,metered_api_usd_est:$api,pricing:{pricing_status:"exact",cache_savings_usd:1,cache_write_usd:2,batch_savings_usd:0}};
(row("api";5;3)|.total_cost_usd_est=6|.pricing.batch_savings_usd=3),row("subscription";7;null),(row("api";null;null)|del(.pricing)),(row("api";100;100)|.ts="2000-01-01T00:00:00Z")' >"$repo/state/cost-log.jsonl"
bash scripts/aggregate-dashboard.sh --repo "$repo" > "$tmp/out"
jq -e '.spend.economics | .equivalent_usd==13 and .subscription_equivalent_usd==7 and .metered_api_usd_est==3 and .partial_rows==1 and .cache_savings_usd==2 and .cache_write_usd==4 and .batch_savings_usd==3' "$tmp/out" || { echo 'missing or incorrect economics'; exit 1; }
node - "$tmp/out" <<'JS'
const fs=require('fs'),assert=require('assert'),vm=require('vm')
const source=fs.readFileSync('dashboard/dashboard.js','utf8')
const start=source.indexOf('  function renderSpend(')
assert(start>=0)
const el={}, repo=JSON.parse(fs.readFileSync(process.argv[2]))
const context={document:{getElementById:()=>el},renderSimpleTable:()=>{},visibleRepos:()=>[repo],fmtInt:String}
vm.runInNewContext(source.slice(start,source.indexOf('\n  }',start)+4)+'; renderSpend({}, {})',context)
for(const token of ['API equivalent','$13.00','Metered API est.','$3.00','Subscription equivalent','$7.00','Cache reads saved','$2.00','Cache writes','$4.00','Batch saved','partial','tokens']) assert(el.textContent.includes(token),el.textContent)
JS
# AUTOMETTA-CONTRACT-END
echo PASS
