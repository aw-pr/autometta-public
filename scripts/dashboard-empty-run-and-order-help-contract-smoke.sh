#!/usr/bin/env bash
# Frozen contract for stage card 403. The web dashboard hides the attempt
# totals of a run with no recorded cost row, and the Per stage heading's help
# text states when queued cards do not lead. Both are text: the run line is the
# string dashboard.js returns and the title is an attribute in index.html.
#
# Usage: dashboard-empty-run-and-order-help-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export TMPDIR="$scratch/tmp" HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME" "$TMPDIR" "$HOME"

fail() { printf 'FAIL: 403-dashboard-empty-run-and-order-help: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/403-dashboard-empty-run-and-order-help.md
# The run line for one repo whose current run has the given run_totals, tags
# stripped and white space collapsed.
run_line() { # run_totals-json
  AUTOMETTA_DASHBOARD_JS="$root/dashboard/dashboard.js" TOTALS="$1" node <<'NODE'
const fs = require('node:fs'), vm = require('node:vm');
const context = vm.createContext({
  window: { location: { protocol: 'http:' }, localStorage: { getItem: () => null, setItem: () => {} } },
  document: { getElementById: () => ({ getContext: () => ({}), innerHTML: '' }) },
  Chart: function () { this.update = () => {}; this.destroy = () => {}; }
});
const source = fs.readFileSync(process.env.AUTOMETTA_DASHBOARD_JS, 'utf8');
vm.runInContext(source.slice(0, source.lastIndexOf('  var first =')) + '\n  window.runTotals = runTotals;\n})();', context);
const run = { id: 'run-20261130-100000', tokens_total: 0, cost_usd_est: 0,
  stages: [{ id: '71-live-stage', status: 'in_progress' }, { id: '73-queued-stage', status: 'pending' }],
  run_totals: JSON.parse(process.env.TOTALS) };
process.stdout.write(context.window.runTotals({ name: 'fixture', agents: [], current_run: run })
  .replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim());
NODE
}

case_empty_run() {
  local line
  line="$(run_line '{"stages":0,"attempts":0,"fixer_rounds":0,"tokens":0,"cost_usd_est":null,"unread_rows":0,"unpriced_rows":0}')" \
    || fail "(empty-run) dashboard.js did not render the run line"
  [[ "$line" == 'fixture run-20261130-100000 0 of 2 stages done 0 processed tokens $0.00 settled' ]] \
    || fail "(empty-run) the run line of an in-progress stage with no recorded cost row reads '$line'"
}

# A recorded cost row whose tokens were unread is a lower bound, not an empty run.
case_unread_run() {
  local line
  line="$(run_line '{"stages":1,"attempts":1,"fixer_rounds":0,"tokens":0,"cost_usd_est":null,"unread_rows":1,"unpriced_rows":1}')" \
    || fail "(unread-run) dashboard.js did not render the run line"
  [[ "$line" == *'settled 0+ tokens 1 attempt' ]] || fail "(unread-run) the totals of a run whose one cost row was unread are missing: '$line'"
}

case_spent_run() {
  local line
  line="$(run_line '{"stages":2,"attempts":4,"fixer_rounds":1,"tokens":5500000,"cost_usd_est":4.3,"unread_rows":1,"unpriced_rows":2}')" \
    || fail "(spent-run) dashboard.js did not render the run line"
  [[ "$line" == *'settled 5,500,000+ tokens $4.30+ 4 attempts 1 fixer round' ]] || fail "(spent-run) the totals of a run with spend changed: '$line'"
}

case_order_help() {
  local title
  title="$(python3 - "$root/dashboard/index.html" <<'PY'
import sys
from html.parser import HTMLParser
class Headings(HTMLParser):
    title, found = None, []
    def handle_starttag(self, tag, attrs):
        if tag == "h2":
            self.title = dict(attrs).get("title") or ""
    def handle_data(self, data):
        if self.title is not None and data.strip() == "Per stage":
            self.found.append(self.title)
    def handle_endtag(self, tag):
        if tag == "h2":
            self.title = None
page = Headings()
page.feed(open(sys.argv[1], encoding="utf-8").read())
assert len(page.found) == 1, "expected one Per stage heading"
print(page.found[0])
PY
)" || fail "(order-help) dashboard/index.html has no single Per stage heading"
  [[ "$title" == 'Click a stage for its card and dispatch breakdown. Queued cards stay at the top unless Attempts is the primary sort or Active queue is on. Cached reads count in token totals; cost equivalents are not subscription charges.' ]] \
    || fail "(order-help) the Per stage help text reads '$title'"
}

cases=(empty-run unread-run spent-run order-help)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do if [[ "$c" == "$1" ]]; then selected+=("$c"); fi; done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
printf 'PASS: 403-dashboard-empty-run-and-order-help: %s of %s cases\n' "${#selected[@]}" "${#cases[@]}"
