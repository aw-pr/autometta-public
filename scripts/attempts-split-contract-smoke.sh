#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/231-attempts-and-fix-rounds-columns.md
setup="$(mktemp)"
git -C "$root" show c5364911c4adde283ae22c3ebe8599ea050aa95e:scripts/attempts-display-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^cases=/,$d' >"$setup"
source "$setup"
rm "$setup"
case_e2e
repo="$scratch/e2e"; st=73-end-to-end; card="$repo/stage-cards/$st.md"
ledger="$repo/state/uat/$st/attempts.jsonl"
printf '{"v":1,"seq":5,"ts":"2026-11-30T13:00:00Z","stage":"%s","event":"fixer_round","attempt":2,"round":1,"source":"live","key":"fixer_round:1"}\n' "$st" >>"$ledger"
check_ceiling() {
  local expected="$1"
  "$root/scripts/aggregate-dashboard.sh" --repo "$repo" >"$scratch/data.json"
  jq -e --arg stage "$st" --argjson expected "$expected" '.stages[] | select(.id==$stage) | .attempts_ledger |
    has("fixer_ceiling") and .fixer_ceiling==$expected' "$scratch/data.json" >/dev/null || fail "FAIL: 231: expected fixer_ceiling $expected"
}
for value in 'Fix rounds:7:7' 'Recovery attempts:5:4' 'Fix rounds:lots:null'; do
  IFS=: read -r key val wanted <<<"$value"
  printf '# Stage card 73\n- **%s:** %s\n' "$key" "$val" >"$card"
  check_ceiling "$wanted"
done
echo '# Stage card 73' >"$card"; check_ceiling 9
rm "$card"; check_ceiling null
printf '# Stage card 73\n- **Recovery attempts:** 10\n- **Recovery attempt:** 2\n- **Fix rounds:** 4\n' >"$card"
check_ceiling 4
view="$(web "$scratch/data.json")"; row="$(web_row "$view" "$st")"
has "$row" 'attempt 2/10' 'e2e web attempts'; has "$row" '1/4' 'e2e web fix rounds'
jq '{polls:[.]}' "$scratch/data.json" >"$scratch/polls.json"
has "$(frame "$scratch/polls.json" 119 40)" 'fix loops 1/4' 'e2e TUI fix rounds'

payload "$scratch/polls.json"
jq '(.polls[0] | (.stages[],.current_run.stages[]) | select(.id=="70-ledger-stage").attempts_ledger.fixer_ceiling)=7' "$scratch/polls.json" >"$scratch/with-ceiling.json"
mv "$scratch/with-ceiling.json" "$scratch/polls.json"
jq '.polls[0]' "$scratch/polls.json" >"$scratch/sample.json"
view="$(web "$scratch/sample.json")"
jq -e '. as $d | (.headers|index("Attempts")) as $a | (.headers|index("Fix loops")) as $f |
   $a==8 and $f==9 and any(.rows[]; (.key|contains("70-ledger-stage")) and
     (.cells[$a]|contains("attempt 3/10") and contains("F F P") and (contains("fixer round")|not)) and .cells[$f]=="1/7")
   and any(.rows[]; (.key|contains("71-second-stage")) and .cells[$f]=="-")
   and any(.rows[]; (.key|contains("72-no-ledger")) and .cells[$f]=="") and (.run|contains("1 fixer round"))' <<<"$view" >/dev/null
jq '(.stages[]|select(.id=="71-second-stage").attempts_ledger) |= (.fixer_ceiling=null | .fixer_rounds=2)' "$scratch/sample.json" >"$scratch/unknown.json"
view="$(web "$scratch/unknown.json")"; has "$(web_row "$view" 71-second-stage)" '2/?' 'web unknown ceiling'
mkdir -p "$scratch/repo/stage-cards"
printf '# Detail fixture
First visible line.
' >"$scratch/repo/stage-cards/70-ledger-stage.md"
for size in '119 40' '80 60'; do
  IFS=' ' read -r w h <<<"$size"
  f="$(frame "$scratch/polls.json" "$w" "$h" '2,j,j')"; detail="$(pane "$f")"
  for term in 'attempt 3/10' 'F F P' 'fix loops 1/7'; do has "$detail" "$term" "pane missing $term"; done
  hasnt "$detail" 'fixer round' 'old pane field'
  if [[ "$w" == 80 ]]; then has "$f" 'Detail fixture' 'narrow heading'; has "$f" 'First visible line.' 'narrow text'; fi
done
has "$(pane "$(frame "$scratch/polls.json" 119 40 '2,j')")" 'fix loops -' 'no loop'
hasnt "$(pane "$(frame "$scratch/polls.json" 119 40)")" 'fix loops' 'no ledger'
f="$(frame "$scratch/polls.json" 119 40)"; has "$f" '4 attempts' 'run attempts'; has "$f" '1 fixer round' 'run rounds'

# Build the boundary through the same queue projection as the dashboard.
sort_repo="$scratch/queue-sort"
mkdir -p "$sort_repo/state" "$sort_repo/stage-cards"
printf 'repo_path: "%s"\nenabled: true\n' "$sort_repo" >"$AUTOMETTA_HOME/subscribers/queue-sort.yaml"
cat >"$sort_repo/state/state.yaml" <<'YAML'
version: 1
stages:
  - id: 74-queued-low
    status: pending
  - id: 75-queued-high
    status: pending
  - id: 76-done-low
    status: completed
  - id: 77-done-high
    status: completed
  - id: 78-no-ledger
    status: completed
YAML
"$root/scripts/aggregate-dashboard.sh" --repo "$sort_repo" >"$scratch/queue.json"
jq -e '[.queue[].stage_id] == ["74-queued-low","75-queued-high"] and (.stages|length)==5'   "$scratch/queue.json" >/dev/null || fail 'FAIL: 231: aggregator queue fixture did not reach the queue boundary'
# Supply distinct display counts on both sides, with attempts and rounds opposed.
jq '.stages[] |= (if .id == "78-no-ledger" then . else .attempts_ledger = ({
  "74-queued-low":{attempts:4,fixer_rounds:0},
  "75-queued-high":{attempts:2,fixer_rounds:2},
  "76-done-low":{attempts:8,fixer_rounds:1},
  "77-done-high":{attempts:6,fixer_rounds:3}
}[.id] + {ceiling:10,fixer_ceiling:7}) end)' "$scratch/queue.json" >"$scratch/sort.json"
node - "$root/dashboard/dashboard.js" "$scratch/sort.json" <<'JS'
const fs = require('node:fs'), vm = require('node:vm'), assert = require('node:assert/strict');
const [script, fixture] = process.argv.slice(2);
const source = fs.readFileSync(script, 'utf8');
const ctx = vm.createContext({window:{location:{protocol:'http:'},localStorage:{getItem:()=>null}},
  document:{getElementById:()=>({})}, Chart:function(){}});
vm.runInContext(source.slice(0, source.lastIndexOf('  var first =')) + `
window.test = (repo, col, dir) => {
  renderStageOrder = () => {};
  state.sorts.stages = [{col, dir}];
  const stop = {};
  let order, cells;
  const orderDescriptor = Object.getOwnPropertyDescriptor(state.rowOrder, 'stages');
  Object.defineProperty(state.rowOrder, 'stages', {configurable:true, set(keys){order = keys; throw stop;}});
  const render = renderPagedTable;
  renderPagedTable = (id, headers, rows, key, footer) => {
    cells = Object.fromEntries(rows.map(row => [row.key, [row.cells[8].html, row.cells[9].html]]));
    return render(id, headers, rows, key, footer);
  };
  try { renderStagesTable([repo]); } catch (error) { if (error !== stop) throw error; }
  finally {
    renderPagedTable = render;
    if (orderDescriptor) Object.defineProperty(state.rowOrder, 'stages', orderDescriptor);
    else delete state.rowOrder.stages;
  }
  return {columns:STAGE_COLUMN_ORDER, order, cells};
};})();`, ctx);
const repo = JSON.parse(fs.readFileSync(fixture));
const cases = [[9,'asc',[74,75,78,76,77]], [9,'desc',[75,74,77,76,78]],
  [8,'asc',[78,75,74,77,76]], [8,'desc',[76,77,74,75,78]]];
const expected = {74:[4,'-'],75:[2,'2/7'],76:[8,'1/7'],77:[6,'3/7'],78:[null,'']};
for (const [col, dir, expectedOrder] of cases) {
  const {columns, order, cells} = ctx.window.test(repo, col, dir);
  assert.deepEqual(Array.from(columns), [0,1,2,8,9,3,4,5,6,7]);
  const number = key => Number(key.split('/').at(-1).split('-')[0]);
  assert.deepEqual(Array.from(order, number), expectedOrder, `column ${col} ${dir} queue order`);
  for (const key of order) {
    const [attempts, rounds] = expected[number(key)];
    if (attempts === null) assert.equal(cells[key][0], '', key);
    else assert.ok(cells[key][0].includes(`attempt ${attempts}/10`), key);
    assert.equal(cells[key][1], rounds, key);
  }
}
JS

# Feed the ticker a live verifier registration and the same recorded ledger.
mkdir -p "$repo/state/active-agents"
now="$(date -u +%FT%TZ)"
STAGE="$st" yq -i '.current_stage=strenv(STAGE) | .stages[0].status="in_progress" | .stages[0].verifier_attempts=2' "$repo/state/state.yaml"
jq -n --argjson pid "$$" --arg stage "$st" --arg started "$now" --arg dir "$repo" '{
  pid:$pid,family:"claude",role:"verifier",identity:"Claude Fixture",stage_id:$stage,
  card_path:("stage-cards/"+$stage+".md"),started_at:$started,budget_seconds:600,working_dir:$dir
}' >"$repo/state/active-agents/$$.json"
ticker() { AUTOMETTA_TICKER_COLUMNS="$1" NO_COLOR=1 "$root/scripts/repo-ticker.sh" "$repo" --once | awk '/^NOW/{p=1;next}/^NEXT/{p=0}p'; }
row="$(ticker 119)"
for term in 'attempt 2/10' 'fix loops 1/4' 'verifier runs 2/3'; do has "$row" "$term" "ticker missing $term"; done
for width in 100 90 80 70 60 50 40; do
  row="$(ticker "$width")"
  if [[ "$row" == *'verifier runs '* ]]; then has "$row" 'fix loops 1/4' 'ticker dropped fix loops first'; fi
  if [[ "$row" == *'fix loops '* ]]; then has "$row" 'attempt 2/10' 'ticker dropped worker attempts first'; fi
done
mv "$ledger" "$scratch/saved-ledger"
row="$(ticker 119)"; has "$row" 'attempt 2/3' 'legacy ticker'; hasnt "$row" 'fix loops' 'legacy ticker gained a field'
# Compare the legacy NOW text on identical input, including its time-dependent fields.
"$root/scripts/aggregate-dashboard.sh" --repo "$repo" >"$scratch/no-ledger.json"
git -C "$root" show c536491:scripts/lib/repo-ticker-render.py >"$scratch/base-render.py"
python3 -IB - "$root/scripts/lib/repo-ticker-render.py" "$scratch/base-render.py" "$scratch/no-ledger.json" "$repo" <<'PYTHON'
from contextlib import redirect_stdout
import io, os, runpy, sys, time
from pathlib import Path
from unittest.mock import patch

current, base, payload, repo = sys.argv[1:]
now = time.time()
def now_rows(script):
    output=io.StringIO()
    with patch.dict(os.environ,AUTOMETTA_TICKER_PAYLOAD=Path(payload).read_text(),NO_COLOR="1"), \
         patch.object(time,"time",return_value=now), \
         patch.object(sys,"argv",[script,repo,"119","40","5","1200"]), redirect_stdout(output):
        try:
            runpy.run_path(script,run_name="__main__")
        except SystemExit as exc:
            if exc.code not in (None,0): raise
    rows=output.getvalue().split("NOW\n",1)[1].split("\nNEXT",1)[0]
    assert rows.strip() and "attempt 2/3" in rows, rows
    return rows
assert now_rows(current)==now_rows(base), "legacy NOW row differs"
PYTHON
for doc in dashboard observability; do
  grep -Eiq 'dash|hyphen' "$root/docs/$doc.md" || fail "$doc lacks the dash meaning"
  for term in 'fixer_ceiling' 'Fix loops'; do grep -Fiq "$term" "$root/docs/$doc.md" || fail "$doc lacks $term"; done
done
# AUTOMETTA-CONTRACT-END
echo 'PASS: 231 attempts and fix rounds'
