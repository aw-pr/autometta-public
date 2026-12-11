#!/usr/bin/env bash
# Frozen contract for stage card 207a. The web dashboard and the TUI show,
# per stage, attempts used out of the card's Recovery attempts, the verdict
# sequence, fixer rounds and the stage's cache-inclusive total tokens and
# cost, and the same totals for the current run. The test reads the text the
# renderers emit from fixture payloads in the aggregator's shape (card 207):
# TUI frames through the captured-frame path, dashboard rows through the same
# node vm harness scripts/dashboard-interaction-smoke.sh uses. No browser.
#
# Usage: attempts-display-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export TMPDIR="$scratch/tmp" HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_ESCALATIONS/pending" "$scratch/repo/state" "$TMPDIR" "$HOME"

fail() { printf 'FAIL: 207a-attempts-display: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/207a-attempts-display.md
# Three run stages, which the TUI's run panel lists 72, 71, 70 (so 72 is
# pinned first, and keys 2,j and 2,j,j pin 71 and 70): 70 landed on its third attempt after F F P with one fixer
# round and a lower-bound total; 71 passed first time under a card with no
# ceiling; 72 has neither ledger nor cost rows. The run sums the first two.
payload() { # out-file [long]
  python3 - "$1" "${2:-}" <<'PY'
import json, sys
out, long_seq = sys.argv[1], sys.argv[2] == "long"
w, v = "GPT-6.2 Sol <gpt-6-2-sol@local>", "Claude Fable 5.2 <claude-fable-5-2@local>"
run = "run-20261130-100000"
seq = ["F"] * 13 + ["P"] if long_seq else ["F", "F", "P"]
def stage(sid, status, ledger, totals, attempts):
    return {"id": sid, "status": status, "phase": status, "worker": w, "verifier": v, "run_id": run,
            "card": "stage-cards/%s.md" % sid, "tokens": 0, "verifier_attempts": attempts,
            "started_at": "2026-11-30T10:00:00Z", "attempts_ledger": ledger, "stage_totals": totals}
s70 = stage("70-ledger-stage", "completed",
            {"source": "live", "attempts": 3, "ceiling": 10, "fixer_ceiling": 7, "fixer_rounds": 1, "sequence": seq,
             "landed": {"commit": "a" * 40, "total_tokens": 4200000, "cost_usd_est": 3.0, "unread_rows": 1, "unpriced_rows": 2}},
            {"tokens": 4200000, "cost_usd_est": 3.0, "attempts": 3, "fixer_rounds": 1, "unread_rows": 1, "unpriced_rows": 2,
             "by_role": {"worker": 3050000, "verifier": 900000, "fixer": 250000}}, 2)
s71 = stage("71-second-stage", "completed",
            {"source": "live", "attempts": 1, "ceiling": None, "fixer_rounds": 0, "sequence": ["P"], "landed": None},
            {"tokens": 1300000, "cost_usd_est": 1.3, "attempts": 1, "fixer_rounds": 0, "unread_rows": 0, "unpriced_rows": 0,
             "by_role": {"worker": 900000, "verifier": 400000}}, 1)
s72 = stage("72-no-ledger", "pending", None, None, 0)
stages = [s70, s71, s72]
doc = {"_now": 1795000000, "name": "fixture", "repo_path": "fixture", "current_stage": None,
       "last_tick_at": "2026-11-30T12:00:00Z", "tick_count": 9, "verifier_attempt_cap": 3,
       "effective_token_cap": 150000000, "tokens_spent": 5500000, "agents": [],
       "spend": {"tokens_total": 5500000, "cost_usd_est": 4.3, "by_stage": []}, "stages": stages,
       "current_run": {"id": run, "started_at": "2026-11-30T10:00:00Z", "stages": stages, "tokens_total": 5500000,
                       "cost_usd_est": 4.3, "run_totals": {"stages": 2, "attempts": 4, "fixer_rounds": 1, "tokens": 5500000,
                       "cost_usd_est": 4.3, "unread_rows": 1, "unpriced_rows": 2}},
       "history": {"summary": {"card_count": 0}, "cards": [], "fortnight": {"by_day": [], "by_model": []}}}
json.dump({"polls": [doc]}, open(out, "w"))
PY
}

frame() { # polls width height keys
  LC_ALL=C.UTF-8 TERM=xterm-256color AUTOMETTA_TUI_CAPTURE=true AUTOMETTA_TUI_COLUMNS="$2" AUTOMETTA_TUI_ROWS="$3" \
    AUTOMETTA_TUI_INTERVAL=60 AUTOMETTA_TUI_FIXTURE_POLLS="$1" AUTOMETTA_TUI_KEYS="${4:-}" AUTOMETTA_TUI_ANSI=false \
    "$root/scripts/tui.sh" "$scratch/repo" 2>/dev/null || true
}

# The card detail pane alone: the lines from its box down, the columns from its
# left edge rightwards (right-hand at 119 columns, stacked full width at 80).
pane() {
  python3 -c '
import sys
lines = sys.stdin.read().splitlines()
row = next(i for i, l in enumerate(lines) if "Card detail" in l)
col = lines[row].rfind("\u250c", 0, lines[row].index("Card detail"))
print("\n".join(l[col:] for l in lines[row:]))' <<<"$1" 2>/dev/null || true
}

has() { [[ "$1" == *"$2"* ]] || fail "$3"; }
hasnt() { [[ "$1" != *"$2"* ]] || fail "$3"; }

# Rows and run totals as dashboard.js renders them, printed as JSON.
web() { # data-file [repo-index]
  AUTOMETTA_DASHBOARD_JS="$root/dashboard/dashboard.js" DATA="$1" node <<'NODE'
const fs = require('node:fs'), vm = require('node:vm');
const context = vm.createContext({
  window: { location: { protocol: 'http:' }, localStorage: { getItem: () => null, setItem: () => {} } },
  document: { getElementById: () => ({ getContext: () => ({}), innerHTML: '' }) },
  Chart: function () { this.update = () => {}; this.destroy = () => {}; }
});
const source = fs.readFileSync(process.env.AUTOMETTA_DASHBOARD_JS, 'utf8');
vm.runInContext(source.slice(0, source.lastIndexOf('  var first =')) + `
  window.test = { runTotals: runTotals, captureStages: function (repos) {
    var table = renderPagedTable, order = renderStageOrder, captured;
    renderPagedTable = function (id, headers, rows) { captured = {headers: headers, rows: rows}; };
    renderStageOrder = function () {};
    try { renderStagesTable(repos); } finally { renderPagedTable = table; renderStageOrder = order; }
    return captured;
  } };
})();`, context);
const data = JSON.parse(fs.readFileSync(process.env.DATA, 'utf8'));
const repos = data.repos || [data];
const captured = context.window.test.captureStages(repos);
const named = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', hellip: '\u2026', middot: '\u00b7', thinsp: ' ' };
const text = h => String(h == null ? '' : h).replace(/<[^>]*>/g, '')
  .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
  .replace(/&#([0-9]+);/g, (_, n) => String.fromCodePoint(Number(n)))
  .replace(/&([a-z]+);/gi, (m, n) => named[n.toLowerCase()] || m)
  .replace(/[\s\u00a0]+/g, ' ').trim();
const rows = captured.rows.map(r => ({ key: r.key, expand: text(r.expand),
  cells: r.cells.map(c => text(typeof c === 'object' && c !== null ? c.html : c)) }));
process.stdout.write(JSON.stringify({ headers: captured.headers, rows: rows,
  run: text(context.window.test.runTotals(repos[0])) }));
NODE
}

web_doc() { payload "$scratch/polls.json" "${1:-}"; jq '.polls[0]' "$scratch/polls.json" >"$scratch/data.json"; web "$scratch/data.json"; }
web_row() { jq -r --arg id "$2" '.rows[] | select(.key | contains($id)) | (.cells | join("\n")) + "\n" + .expand' <<<"$1"; }

case_tui_stage() {
  payload "$scratch/polls.json"; local f; f="$(frame "$scratch/polls.json" 119 40 '2,j,j')"
  has "$f" '70-ledger-stage  done' "(tui-stage) the fixture did not pin stage 70"
  f="$(pane "$f")"
  for s in 'attempt 3/10' 'F F P' 'fix loops 1/7' '4,200k+' '$3.00+'; do has "$f" "$s" "(tui-stage) the 119-column frame lacks '$s' for the pinned stage"; done
}

case_tui_verifier_runs() {
  payload "$scratch/polls.json"; local f; f="$(frame "$scratch/polls.json" 119 40 '2,j,j')"
  has "$f" 'verifier runs 2 of 3' "(tui-verifier-runs) the verifier attempt count is not labelled 'verifier runs 2 of 3'"
  hasnt "$f" 'attempt   2 of 3' "(tui-verifier-runs) the old 'attempt   2 of 3' line is still shown"
}

case_tui_run() {
  payload "$scratch/polls.json"; local f; f="$(frame "$scratch/polls.json" 119 40)"
  for s in '5,500k+' '4 attempts'; do has "$f" "$s" "(tui-run) the 119-column frame lacks the run total '$s'"; done
}

case_tui_narrow() {
  payload "$scratch/polls.json"; local f; f="$(frame "$scratch/polls.json" 80 60 '2,j,j')"
  has "$f" '70-ledger-stage  done' "(tui-narrow) the fixture did not pin stage 70"
  f="$(pane "$f")"
  for s in 'attempt 3/10' 'F F P' '4,200k+'; do has "$f" "$s" "(tui-narrow) the 80-column frame lacks '$s'"; done
}

case_tui_other() {
  payload "$scratch/polls.json"; local f g
  f="$(frame "$scratch/polls.json" 119 40 '2,j')"
  has "$f" '71-second-stage  done' "(tui-other) the fixture did not pin stage 71"
  has "$f" 'attempt 1/?' "(tui-other) a stage whose card has no ceiling does not show 'attempt 1/?'"
  g="$(frame "$scratch/polls.json" 119 40)"
  has "$g" '72-no-ledger  queued' "(tui-other) the fixture did not pin stage 72"
  g="$(pane "$g")"
  [[ -n "$g" ]] || fail "(tui-other) the card detail pane was not found"
  grep -Eq 'attempt [0-9]+/' <<<"$g" && fail "(tui-other) the pane of a stage with no ledger shows an attempt chip"
  hasnt "$g" 'fixer round' "(tui-other) the pane of a stage with no ledger shows fixer rounds"
  has "$g" 'verifier runs 0 of 3' "(tui-other) a stage with no ledger lost its verifier runs line"
}

case_web_row() {
  local out row; out="$(web_doc)" || fail "(web-row) dashboard.js did not render the fixture"
  jq -e '.headers | index("Attempts") != null' <<<"$out" >/dev/null || fail "(web-row) the stages table has no Attempts column"
  row="$(web_row "$out" 70-ledger-stage)"
  jq -e '. as $doc | (.headers | index("Fix loops")) as $i | $i != null and any(.rows[]; (.key | contains("70-ledger-stage")) and .cells[$i] == "1/7")' <<<"$out" >/dev/null || fail "(web-row) expected 1/7 in the Fix loops cell"
  for s in 'attempt 3/10' 'F F P'; do has "$row" "$s" "(web-row) stage 70's row lacks '$s'"; done
  has "$(web_row "$out" 71-second-stage)" 'attempt 1/?' "(web-row) stage 71's row lacks 'attempt 1/?'"
}

case_web_total() {
  local out row; out="$(web_doc)" || fail "(web-total) dashboard.js did not render the fixture"
  row="$(web_row "$out" 70-ledger-stage)"
  for s in '4,200,000+' '$3.00+'; do has "$row" "$s" "(web-total) stage 70's row lacks '$s'"; done
  row="$(jq -r '.rows[] | select(.key | contains("70-ledger-stage")) | .expand' <<<"$out")"
  has "$row" '3,050,000' "(web-total) stage 70's expansion does not list the worker's 3,050,000"
  has "$row" 'fixer' "(web-total) stage 70's expansion does not name the fixer role"
  has "$row" '250,000' "(web-total) stage 70's expansion does not list the fixer's 250,000"
  row="$(web_row "$out" 71-second-stage)"
  has "$row" '1,300,000' "(web-total) stage 71's row lacks its total"; hasnt "$row" '1,300,000+' "(web-total) a complete total is marked as a lower bound"
}

case_web_run() {
  local out run; out="$(web_doc)" || fail "(web-run) dashboard.js did not render the fixture"
  run="$(jq -r .run <<<"$out")"
  for s in '5,500,000+' '$4.30+' '4 attempts' '1 fixer round'; do has "$run" "$s" "(web-run) the run totals line lacks '$s'"; done
}

case_web_none() {
  local out row; out="$(web_doc)" || fail "(web-none) dashboard.js did not render the fixture"
  row="$(web_row "$out" 72-no-ledger)"
  [[ -n "$row" ]] || fail "(web-none) the stage with no ledger has no row"
  grep -Eq 'attempt [0-9]+/' <<<"$row" && fail "(web-none) a stage with no ledger shows an attempt chip"
  hasnt "$row" 'fixer round' "(web-none) a stage with no ledger shows fixer rounds"
}

case_web_long() {
  local out row; out="$(web_doc long)" || fail "(web-long) dashboard.js did not render the fixture"
  row="$(web_row "$out" 70-ledger-stage)"
  has "$row" '… F F F F F F F F F F F P' "(web-long) a fourteen-verdict sequence is not shown as an ellipsis and its last twelve"
  hasnt "$row" 'F F F F F F F F F F F F F' "(web-long) more than twelve verdicts are shown"
}

# Through the real aggregator: a ledger and cost rows on disk reach both surfaces.
# The pending sibling keeps the run current, so the TUI has a run to pin the failed stage in.
case_e2e() {
  local repo="$scratch/e2e" st=73-end-to-end f out
  mkdir -p "$repo/state/uat/$st" "$repo/stage-cards"
  printf '# Stage card %s\n\n## Metadata\n\n- **Recovery attempts:** 10\n' "$st" >"$repo/stage-cards/$st.md"
  printf 'version: 1\ncurrent_stage: null\nstages:\n  - id: %s\n    status: verifier_failed\n    run_id: run-20261130-100000\n    worker: "w <w@local>"\n    verifier: "v <v@local>"\n  - id: 74-next\n    status: pending\n    run_id: run-20261130-100000\n    worker: "w <w@local>"\n    verifier: "v <v@local>"\n' "$st" >"$repo/state/state.yaml"
  for i in 1 2; do
    printf '{"v":1,"seq":%s,"ts":"2026-11-30T1%s:00:00Z","stage":"%s","event":"worker_started","attempt":%s,"source":"live","key":"worker_started:%s","identity":"w","family":"codex","pid":%s,"started_at":"2026-11-30T1%s:00:00Z"}\n' \
      $((i * 2 - 1)) "$i" "$st" "$i" "$i" "$i" "$i" >>"$repo/state/uat/$st/attempts.jsonl"
    printf '{"v":1,"seq":%s,"ts":"2026-11-30T1%s:30:00Z","stage":"%s","event":"verdict","attempt":%s,"source":"live","key":"verdict:%s","verdict":"FAIL","verifier":"v","failed":[],"report_sha256":"%s"}\n' \
      $((i * 2)) "$i" "$st" "$i" "$i" "$i" >>"$repo/state/uat/$st/attempts.jsonl"
    printf '{"ts":"2026-11-30T1%s:00:00Z","stage_id":"%s","role":"worker","identity":"w <w@local>","total_tokens":600000,"cost_usd_est":0.6,"result":"pass"}\n' "$i" "$st" >>"$repo/state/cost-log.jsonl"
  done
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/e2e.yaml"
  "$root/scripts/aggregate-dashboard.sh" --repo "$repo" >"$scratch/e2e.json" 2>/dev/null || fail "(e2e) aggregate-dashboard.sh failed"
  jq '{polls: [.]}' "$scratch/e2e.json" >"$scratch/e2e-polls.json"
  f="$(frame "$scratch/e2e-polls.json" 119 40)"
  for s in 'attempt 2/10' 'F F' '2 attempts'; do has "$f" "$s" "(e2e) the TUI over the aggregator's output lacks '$s'"; done
  out="$(web "$scratch/e2e.json")" || fail "(e2e) dashboard.js did not render the aggregator's output"
  row="$(web_row "$out" "$st")"
  for s in 'attempt 2/10' '2 attempts'; do has "$row" "$s" "(e2e) the dashboard row over the aggregator's output lacks '$s'"; done
}

cases=(tui-stage tui-verifier-runs tui-run tui-narrow tui-other web-row web-total web-run web-none web-long e2e)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do [[ "$c" == "$1" || "$c" == "$1"-* ]] && selected+=("$c"); done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
if [[ ${#selected[@]} -eq ${#cases[@]} ]]; then
  printf 'PASS: 207a-attempts-display: all %s cases\n' "${#cases[@]}"
else
  printf 'PASS: 207a-attempts-display: cases %s\n' "${selected[*]}"
fi
