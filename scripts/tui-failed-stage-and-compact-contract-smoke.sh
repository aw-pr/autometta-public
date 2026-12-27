#!/usr/bin/env bash
# Frozen contract for stage card 381. The TUI shows a failed stage's attempt
# figures when no run is current, keeps one row of content in every panel at
# 80 by 24, hides the total of a run with no recorded cost row and keeps the
# queue phrase on one line. The test reads captured frames. No browser, no
# terminal and no process table.
#
# Usage: tui-failed-stage-and-compact-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export TMPDIR="$scratch/tmp" HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
unset TMUX
mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_ESCALATIONS/pending" "$scratch/repo/state" "$TMPDIR" "$HOME"

fail() { printf 'FAIL: 381-tui-failed-stage-and-compact: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/381-tui-failed-stage-and-compact.md
# Payloads in the aggregator's shape. A scenario is a list of polls.
polls() { # scenario
  python3 - "$scratch/polls.json" "$1" <<'PY'
import json, sys
out, scenario = sys.argv[1:]
w, v = "GPT-6.2 Sol <gpt-6-2-sol@local>", "Claude Fable 5.2 <claude-fable-5-2@local>"
OLD, NEW = "run-20261129-100000", "run-20261130-100000"

def stage(sid, status, run=NEW, ledger=None, totals=None, runs=0):
    return {"id": sid, "status": status, "phase": status, "worker": w, "verifier": v, "run_id": run,
            "card": "stage-cards/%s.md" % sid, "tokens": 0, "verifier_attempts": runs,
            "started_at": "2026-11-30T10:00:00Z", "attempts_ledger": ledger, "stage_totals": totals}

def ledger(attempts, sequence, rounds=0):
    return {"source": "live", "attempts": attempts, "ceiling": 10, "fixer_ceiling": 7,
            "fixer_rounds": rounds, "sequence": sequence, "landed": None}

def totals(tokens, cost, attempts, rounds=0, unread=0, unpriced=0):
    return {"tokens": tokens, "cost_usd_est": cost, "attempts": attempts, "fixer_rounds": rounds,
            "unread_rows": unread, "unpriced_rows": unpriced, "by_role": {"worker": tokens}}

def doc(stages, run=None, run_totals=None, agents=(), queue=(), **more):
    current = None
    if run:
        current = {"id": run, "started_at": "2026-11-30T10:00:00Z", "tokens_total": 5500000, "cost_usd_est": 4.3,
                   "stages": [s for s in stages if s["run_id"] == run]}
        if run_totals is not None:
            current["run_totals"] = run_totals
    base = {"_now": 1795000000, "name": "fixture", "repo_path": "fixture", "current_stage": None,
            "last_tick_at": "2026-11-30T12:00:00Z", "tick_count": 9, "verifier_attempt_cap": 3,
            "effective_token_cap": 150000000, "tokens_spent": 5500000, "agents": list(agents),
            "queue": [{"stage_id": q} for q in queue], "stages": stages, "current_run": current,
            "spend": {"tokens_total": 5500000, "cost_usd_est": 4.3, "by_stage": []},
            "history": {"summary": {"card_count": 0}, "cards": [], "fortnight": {"by_day": [], "by_model": []}}}
    base.update(more)
    return base

def run_total(stages, tokens, cost, attempts, rounds=0, unread=0, unpriced=0):
    return {"stages": stages, "attempts": attempts, "fixer_rounds": rounds, "tokens": tokens,
            "cost_usd_est": cost, "unread_rows": unread, "unpriced_rows": unpriced}

agent = {"stage_id": "71-live-stage", "role": "worker", "family": "codex", "pid": 1,
         "started_at": "2026-11-30T10:00:00Z", "elapsed_seconds": 600, "budget_seconds": 3600}
s70 = stage("70-landed-stage", "completed", ledger=ledger(3, ["F", "F", "P"], 1),
            totals=totals(4200000, 3.0, 3, 1, 1, 2), runs=2)
s71 = stage("71-live-stage", "in_progress", ledger=ledger(2, ["F"]), totals=totals(1300000, 1.3, 1), runs=1)
s72 = stage("72-failed-stage", "verifier_failed", ledger=ledger(1, ["F"]), runs=1)
s73 = stage("73-queued-stage", "pending")
busy = [s70, s71, s72, s73]
busy_total = run_total(2, 5500000, 4.3, 4, 1, 1, 2)
plain = [stage("71-live-stage", "in_progress"), stage("73-queued-stage", "pending")]
nothing = run_total(0, 0, None, 0)
failure = lambda sid, status, run=NEW: stage(sid, status, run, ledger(4, ["F", "F", "F"]), totals(2400000, 2.2, 4), 1)

SCENARIOS = {
    "busy": [doc(busy, NEW, busy_total, [agent], ["73-queued-stage"])],
    "busy-deep": [doc(busy, NEW, busy_total, [agent], ["73-queued-stage"] + ["q%d" % i for i in range(11)])],
    "long": [doc([stage("70-long-stage", "in_progress", ledger=dict(ledger(10, ["F"] * 14, 9), fixer_ceiling=9),
                        totals=totals(123456000, 1234.5, 14, 9, 1, 1), runs=3)], NEW, busy_total)],
    "halted": [doc(busy, NEW, busy_total, halted=True, halt_reason="token cap")],
    "zero": [doc(plain, NEW, nothing, [agent], ["73-queued-stage"])],
    "zero-absent": [doc(plain, NEW, None, [agent], ["73-queued-stage"])],
    "unread": [doc(plain, NEW, run_total(1, 0, None, 1, 0, 1, 1), [agent], ["73-queued-stage"])],
    "verifier_failed": [doc([failure("75-stopped-stage", "verifier_failed")])],
    "failed": [doc([failure("75-stopped-stage", "failed")])],
    "stalled": [doc([failure("75-stopped-stage", "stalled")])],
    # The older failure sits last, as a stage requeued late would, so only the
    # run id says which run is the newest.
    "newest": [doc([failure("74-first-failure", "failed"), failure("75-last-failure", "verifier_failed"),
                    stage("76-landed", "completed"), failure("60-old-failure", "failed", OLD)])],
    "history": [doc([stage("76-landed", "completed"), failure("60-old-failure", "failed", OLD),
                     failure("61-no-run", "failed", None)])],
    "ends": [doc([s70, stage("75-stopped-stage", "in_progress")], NEW, busy_total),
             doc([s70, failure("75-stopped-stage", "verifier_failed")])],
    # A stage of an older run is requeued, so the current run is not the newest.
    "restarts": [doc([failure("75-stopped-stage", "verifier_failed")]),
                 doc([failure("75-stopped-stage", "verifier_failed"), stage("60-requeued-stage", "pending", OLD)],
                     OLD, nothing, queue=["60-requeued-stage"])],
}
json.dump({"polls": SCENARIOS[scenario]}, open(out, "w"))
PY
}

shot() { # polls-file repo width height [keys]
  LC_ALL=C.UTF-8 TERM=xterm-256color AUTOMETTA_TUI_CAPTURE=true AUTOMETTA_TUI_COLUMNS="$3" AUTOMETTA_TUI_ROWS="$4" \
    AUTOMETTA_TUI_INTERVAL=60 AUTOMETTA_TUI_FIXTURE_POLLS="$1" AUTOMETTA_TUI_KEYS="${5:-}" AUTOMETTA_TUI_ANSI=false \
    "$root/scripts/tui.sh" "$2" 2>"$scratch/shot.err" || fail "the TUI did not render: $(tail -1 "$scratch/shot.err")"
}
frame() { polls "$1"; shot "$scratch/polls.json" "$scratch/repo" "$2" "$3" "${4:-}"; }

# The title and content rows of one panel, borders stripped.
panel() { # frame title
  FRAME="$1" TITLE="$2" python3 <<'PY'
import os
lines = os.environ["FRAME"].splitlines()
for top, line in enumerate(lines):
    at = line.find(os.environ["TITLE"])
    if at >= 0:
        left = line.rfind("\u250c", 0, at)
        right = line.index("\u2510", at)
        print(line[left + 1:right])
        for row in lines[top + 1:]:
            if row[left:left + 1] != "\u2502":
                break
            print(row[left + 1:right].strip())
        break
PY
}

# At 80 by 24 the panels hold 1, 3, 1, 1, 1 and 4 rows between their borders.
allocation() { # frame label
  local got
  got="$(FRAME="$1" python3 -c 'import os
rows = []
for line in os.environ["FRAME"].splitlines():
    if line.startswith("\u250c"):
        rows.append(0)
    elif line.startswith("\u2502"):
        rows[-1] += 1
print(" ".join(map(str, rows)))')"
  [[ "$got" == '1 3 1 1 1 4' ]] || fail "($2) the 80 by 24 panels hold '$got' content rows, not '1 3 1 1 1 4'"
}

has() { [[ "$1" == *"$2"* ]] || fail "$3"; }
hasnt() { [[ -n "$1" && "$1" != *"$2"* ]] || fail "$3"; }
size() { # frame columns rows label
  FRAME="$1" python3 -c 'import os,sys
lines = os.environ["FRAME"].splitlines()
sys.exit(not (len(lines) == int(sys.argv[2]) and max(map(len, lines)) <= int(sys.argv[1]) and "[r]un" in lines[-1]))' "$2" "$3" \
    || fail "($4) the frame does not fit $2 by $3 with its footer"
}

# One failed stage, no sibling, through the real aggregator.
case_failed_e2e() {
  local repo="$scratch/e2e" st=73-end-to-end i f p s
  mkdir -p "$repo/state/uat/$st" "$repo/stage-cards"
  printf '# Stage card %s\n\n## Metadata\n\n- **Recovery attempts:** 10\n' "$st" >"$repo/stage-cards/$st.md"
  printf 'version: 1\ncurrent_stage: null\nstages:\n  - id: %s\n    status: verifier_failed\n    run_id: run-20261130-100000\n    worker: "w <w@local>"\n    verifier: "v <v@local>"\n' "$st" >"$repo/state/state.yaml"
  for i in 1 2; do
    printf '{"v":1,"seq":%s,"ts":"2026-11-30T1%s:00:00Z","stage":"%s","event":"worker_started","attempt":%s,"source":"live","key":"worker_started:%s","identity":"w","family":"codex","pid":%s,"started_at":"2026-11-30T1%s:00:00Z"}\n' \
      $((i * 2 - 1)) "$i" "$st" "$i" "$i" "$i" "$i" >>"$repo/state/uat/$st/attempts.jsonl"
    printf '{"v":1,"seq":%s,"ts":"2026-11-30T1%s:30:00Z","stage":"%s","event":"verdict","attempt":%s,"source":"live","key":"verdict:%s","verdict":"FAIL","verifier":"v","failed":[],"report_sha256":"%s"}\n' \
      $((i * 2)) "$i" "$st" "$i" "$i" "$i" >>"$repo/state/uat/$st/attempts.jsonl"
    printf '{"ts":"2026-11-30T1%s:00:00Z","stage_id":"%s","role":"worker","identity":"w <w@local>","total_tokens":600000,"cost_usd_est":0.6,"result":"pass"}\n' "$i" "$st" >>"$repo/state/cost-log.jsonl"
  done
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/e2e.yaml"
  "$root/scripts/aggregate-dashboard.sh" --repo "$repo" >"$scratch/e2e.json" 2>/dev/null || fail "(failed-e2e) aggregate-dashboard.sh failed"
  jq -e '.stages[0].attempts_ledger.attempts == 2 and .stages[0].stage_totals.tokens == 1200000' "$scratch/e2e.json" >/dev/null \
    || fail "(failed-e2e) the fixture ledger did not reach the aggregate"
  jq '{polls: [.]}' "$scratch/e2e.json" >"$scratch/e2e-polls.json"
  f="$(shot "$scratch/e2e-polls.json" "$repo" 119 40)"; p="$(panel "$f" 'Card detail')"
  for s in "$st  V-FAILED" 'attempt 2/10' 'F F' '1,200k' '2 attempts' "# Stage card $st"; do
    has "$p" "$s" "(failed-e2e) the 119 by 40 pane lacks '$s' for a failed stage with no current run"
  done
  f="$(shot "$scratch/e2e-polls.json" "$repo" 80 24)"; size "$f" 80 24 failed-e2e; allocation "$f" failed-e2e; p="$(panel "$f" 'Card detail')"
  for s in "$st  V-FAILED" 'attempt 2/10' 'F F' '1,200k'; do
    has "$p" "$s" "(failed-e2e) the 80 by 24 pane lacks '$s' for a failed stage with no current run"
  done
}

case_failed_statuses() {
  local s p
  for s in verifier_failed failed stalled; do
    p="$(panel "$(frame "$s" 119 40)" 'Card detail')"
    has "$p" '75-stopped-stage' "(failed-statuses) a $s stage of the last run is not in the card detail pane"
    has "$p" 'attempt 4/10' "(failed-statuses) a $s stage of the last run shows no attempt figure"
  done
}

case_failed_newest() {
  local f
  f="$(panel "$(frame newest 119 40)" 'Card detail')"
  has "$f" '75-last-failure' "(failed-newest) the pane does not show the last failure of the newest run"
  # No card file exists, so the o key names the card it looked for.
  f="$(frame newest 119 40 o)"
  has "$f" 'card not found: stage-cards/75-last-failure.md' "(failed-newest) the o key does not act on the failed stage in the pane"
}

# Failures of an older run, or of no run, stay history.
case_failed_history() {
  local p; p="$(panel "$(frame history 119 40)" 'Card detail')"
  has "$p" 'No card selected' "(failed-history) the pane shows a stage although the newest run finished clean"
  hasnt "$p" 'attempt 4/10' "(failed-history) the pane shows an older run's failure"
}

# The other panels keep their current-run scope.
case_failed_scope() {
  local f p; f="$(frame verifier_failed 119 40)"
  has "$(panel "$f" 'This run')" 'no current run · use the history tab' "(failed-scope) the run panel no longer says there is no current run"
  hasnt "$(panel "$f" 'This run')" '75-stopped-stage' "(failed-scope) the run panel lists a stage outside a current run"
  p="$(panel "$f" 'Escalations')"
  has "$p" 'Escalations  0 ' "(failed-scope) the escalations count includes a stage outside a current run"
  has "$p" 'no escalations' "(failed-scope) the escalations panel lists a stage outside a current run"
}

case_failed_polls() {
  local p
  p="$(panel "$(frame ends 119 40)" 'Card detail')"
  has "$p" '75-stopped-stage  V-FAILED' "(failed-polls) the pane drops the failed stage when its run ends"
  p="$(panel "$(frame restarts 119 40)" 'Card detail')"
  has "$p" '60-requeued-stage' "(failed-polls) the pane keeps the old failure after another run becomes current"
}

case_zero_hidden() {
  local f g p size_now
  p="$(panel "$(frame zero 119 40)" 'This run')"
  has "$p" '71-live-stage' "(zero-hidden) the run panel was not found"
  hasnt "$p" 'total 0' "(zero-hidden) an in-progress stage with no recorded cost row gives its run a token total"
  hasnt "$p" '0 attempts' "(zero-hidden) an in-progress stage with no recorded cost row gives its run an attempt total"
  for size_now in 80:24 80:60 119:40; do
    f="$(frame zero "${size_now%:*}" "${size_now#*:}")"; g="$(frame zero-absent "${size_now%:*}" "${size_now#*:}")"
    has "$g" 'This run  0 of 2' "(zero-hidden) the comparison frame did not render"
    [[ "$f" == "$g" ]] || fail "(zero-hidden) at $size_now an empty run total still changes the layout"
  done
}

# A recorded cost row whose tokens were unread is a lower bound, not an empty run.
case_zero_unread() {
  local p; p="$(panel "$(frame unread 119 40)" 'This run')"
  has "$p" 'total 0+ tokens · 1 attempt' "(zero-unread) the total of a run whose one cost row was unread is hidden"
}

case_queue_whole() {
  local p s
  p="$(panel "$(frame busy 119 40 '2,j')" 'Card detail')"
  has "$p" '71-live-stage' "(queue-whole) the fixture did not pin the live stage"
  for s in 'verifier runs 1 of 3' 'running now (1 waiting behind)'; do has "$p" "$s" "(queue-whole) the 119 by 40 pane splits '$s'"; done
  p="$(panel "$(frame busy-deep 119 40 '2,j')" 'Card detail')"
  has "$p" 'running now (12 waiting behind)' "(queue-whole) the 119 by 40 pane splits 'running now (12 waiting behind)'"
  p="$(panel "$(frame busy-deep 119 40 '2,j,j')" 'Card detail')"
  has "$p" '1 of 12 waiting — next up' "(queue-whole) the 119 by 40 pane splits '1 of 12 waiting — next up'"
  p="$(panel "$(frame busy 80 60 '2,j')" 'Card detail')"
  has "$p" 'verifier runs 1 of 3 · running now (1 waiting behind)' "(queue-whole) the 80 by 60 pane no longer shares one row where both fit"
}

case_compact_panels() {
  local f p; f="$(frame busy 80 24)"; size "$f" 80 24 compact-panels
  allocation "$f" compact-panels
  p="$(panel "$f" ']─Status─')"
  has "$p" '● fixture → dev  RUNNING' "(compact-panels) the Status panel lost its running line at 80 by 24"
  has "$p" '4 more' "(compact-panels) the Status panel does not say that four rows are hidden"
  p="$(panel "$f" ']─Agents')"
  has "$p" '● 71-live-stage' "(compact-panels) the Agents panel has no row at 80 by 24"
  has "$p" '1 more' "(compact-panels) the Agents panel does not say that one row is hidden"
  p="$(panel "$f" ']─Escalations')"
  has "$p" 'verifier_failed  needs you' "(compact-panels) the Escalations panel has no row at 80 by 24"
  has "$p" '1 more' "(compact-panels) the Escalations panel does not say that one row is hidden"
  p="$(panel "$f" ']─Status updates')"
  has "$p" 'no tick log entries' "(compact-panels) the Status updates panel has no row at 80 by 24"
  has "$p" '1 more' "(compact-panels) the Status updates panel does not say that one row is hidden"
  p="$(panel "$f" ']─This run')"
  has "$p" 'total 5,500k+ tokens · $4.30+ · 4 attempts · 1 fixer round' "(compact-panels) the run total is gone at 80 by 24"
  has "$p" '72-failed-stage' "(compact-panels) the run panel has no stage row at 80 by 24"
  has "$p" '3 more' "(compact-panels) the run panel does not say that three stages are hidden"
  # The queue phrase may be among the pane's hidden rows, but never in pieces.
  p="$(panel "$(frame busy 80 24 '2,j')" 'Card detail')"
  has "$p" '71-live-stage  WORKER' "(compact-panels) the fixture did not pin the live stage"
  grep -Eq '[0-9]+ more$' <<<"$p" || fail "(compact-panels) the pane does not say how many rows are hidden"
  if [[ "$p" == *'running now'* || "$p" == *'waiting behind'* ]]; then
    has "$p" 'running now (1 waiting behind)' "(compact-panels) the 80 by 24 pane shows part of the queue phrase"
  fi
}

case_compact_halted() {
  local f; f="$(frame halted 80 24)"; size "$f" 80 24 compact-halted; allocation "$f" compact-halted
  has "$(panel "$f" ']─Status─')" '● fixture → dev  HALTED' "(compact-halted) the Status panel lost its halt line at 80 by 24"
}

case_compact_pane() {
  local f p s; f="$(frame busy 80 24 '2,j,j,j')"; size "$f" 80 24 compact-pane; allocation "$f" compact-pane; p="$(panel "$f" 'Card detail')"
  for s in '70-landed-stage  done' 'attempt 3/10' 'F F P' 'fix loops 1/7' 'verifier runs 2 of 3' 'total 4,200k+ tokens · $3.00+ · 3 attempts'; do
    has "$p" "$s" "(compact-pane) the 80 by 24 pane lacks '$s'"
  done
  p="$(panel "$(frame busy 80 24 '2,j,j')" 'Card detail')"
  for s in '73-queued-stage  queued' 'verifier runs 0 of 3'; do has "$p" "$s" "(compact-pane) the 80 by 24 pane of a stage with no ledger lacks '$s'"; done
  hasnt "$p" 'attempt ' "(compact-pane) a stage with no ledger shows an attempt figure"
}

# The widest figures: a stage that keeps failing is the one being read.
case_compact_long() {
  local f p s; f="$(frame long 80 24)"; size "$f" 80 24 compact-long; allocation "$f" compact-long; p="$(panel "$f" 'Card detail')"
  for s in 'attempt 10/10' '… F F F F F F F F F F F F' 'fix loops 9/9' 'verifier runs 3 of 3' 'total 123,456k+ tokens · $1234.50+ · 14 attempts'; do
    has "$p" "$s" "(compact-long) the 80 by 24 pane of a stage with many verdicts lacks '$s'"
  done
}

# The one-row rule belongs to the box, so it holds at larger sizes too.
case_one_row_box() {
  local p; p="$(panel "$(frame busy 119 40)" ']─Escalations')"
  has "$p" 'verifier_failed  needs you' "(one-row-box) a one-row Escalations panel at 119 by 40 shows only a count"
  has "$p" '1 more' "(one-row-box) a one-row Escalations panel does not say that one row is hidden"
}

# Where both do not fit, the line is cut at its right-hand end and the count
# stays whole.
case_one_row_narrow() {
  local f row; f="$(frame busy 40 24)"; size "$f" 40 24 one-row-narrow
  row="$(panel "$f" ']─Agents' | sed -n 2p)"
  [[ "$row" == '● 71-live-stage worker'* ]] || fail "(one-row-narrow) the 40-column Agents row does not keep the start of its first line: '$row'"
  [[ "$row" == *' 1 more' ]] || fail "(one-row-narrow) the 40-column Agents row does not end in the whole hidden count: '$row'"
}

# The O key hands the card in the pane to the desktop. A stub stands in for it.
case_failed_external() {
  local f opener
  mkdir -p "$scratch/bin" "$scratch/repo/stage-cards"
  for opener in open xdg-open; do
    printf '#!/bin/sh\nprintf "%%s\\n" "$@" >>"%s"\n' "$scratch/opened" >"$scratch/bin/$opener"
    chmod +x "$scratch/bin/$opener"
  done
  printf '# Stage card 75-last-failure\n' >"$scratch/repo/stage-cards/75-last-failure.md"
  f="$(PATH="$scratch/bin:$PATH" frame newest 119 40 O)"
  [[ -n "$f" && -f "$scratch/opened" ]] || fail "(failed-external) the O key opened nothing for the failed stage in the pane"
  # The TUI may pass the resolved form of the temporary path.
  [[ "$(cat "$scratch/opened")" -ef "$scratch/repo/stage-cards/75-last-failure.md" ]] \
    || fail "(failed-external) the O key opened '$(cat "$scratch/opened")', not the failed stage's card"
}

case_short_terminal() {
  local f; f="$(frame busy 80 18 '2,j,j,j')"; size "$f" 80 18 short-terminal
  has "$(panel "$f" 'Card detail')" 'attempt 3/10' "(short-terminal) the smallest supported frame lost the attempt figure"
}

cases=(failed-e2e failed-statuses failed-newest failed-history failed-scope failed-polls failed-external zero-hidden zero-unread
  queue-whole compact-panels compact-halted compact-pane compact-long one-row-box one-row-narrow short-terminal)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do if [[ "$c" == "$1" ]]; then selected+=("$c"); fi; done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
printf 'PASS: 381-tui-failed-stage-and-compact: %s of %s cases\n' "${#selected[@]}" "${#cases[@]}"
