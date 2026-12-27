#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/319-usage-pricing.md
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$tmp/controller/subscribers"
python3 -IB - <<'PY'
import sys,math
sys.path.insert(0,'scripts/lib')
from cost_estimate import price_usage,estimate_usd
def check(expected,model='claude-opus-5-5',**kw):
    args=dict(input_tokens=3000000,cached_input_tokens=1000000,output_tokens=1000000,cache_creation_input_tokens=2000000,cache_write_short_tokens=1000000,cache_write_long_tokens=1000000)
    row=price_usage(model,**{**args,**kw})
    for k,v in zip('pricing_status fresh_usd cache_read_usd cache_write_usd output_usd equivalent_usd service_usd cache_savings_usd batch_savings_usd'.split(),expected):
        assert (row[k]==v if v is None or isinstance(v,str) else math.isclose(row[k],v,abs_tol=1e-10)),(k,row)
check(['exact',4,.2,13,20,37.2,37.2,3.8,0])
check(['exact',2,.1,7.5,10,19.6,9.8,1.9,9.8],'gpt-6.2-sol',service_tier='batch')
check(['exact',8,.4,30,40,78.4,78.4,7.6,0],'gpt-6.3-astra')
check(['exact',8,.2,26,40,74.2,74.2,7.8,0],'claude-fable-5-2')
check(['exact',2,.2,6.5,10,18.7,9.35,1.8,9.35],'claude-sonnet-5-5',service_tier='batch')
check(['partial',4,.2,9,20,33.2,33.2,3.8,0],cache_write_long_tokens=0)
for args in [dict(model='unknown'),dict(input_tokens=1),dict(output_tokens=True),dict(output_tokens=-1),dict(service_tier='fast'),dict(cache_write_short_tokens=1000001),dict(output_tokens=1.5)]:
    check(['unknown']+[None]*8,**args)
assert estimate_usd((1000000,0,0),(4,.2,20))==4
PY
# AUTOMETTA-CONTRACT-END
echo PASS
