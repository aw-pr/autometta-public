#!/usr/bin/env bash
# Frozen contract for stage card 494. At the end of a fleet fire the tick reads
# the proposals ledger and writes one review-due escalation when enough
# undecided proposals have built up. It starts no agent.
#
# Each case is a controller home and an Autometta root of its own. The real
# main() runs over them: the subscriber pass, the quota read, the host sweeps
# and the dependency check are stood in for; proposals.sh, the escalation
# writer and the fleet picture are the real ones.
#
# Usage: review-due-notice-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/494-review-due-notice.md
die() { printf '%s\n' "$1" >&2; exit 1; }
unset AUTOMETTA_ESCALATIONS AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_DRAIN_FILE AUTOMETTA_TICK_PROFILE AUTOMETTA_ROOT
unset CLAUDE_CONFIG_DIR AUTOMETTA_CLAUDE_PROJECTS_DIR PROPOSALS_LEDGER_PATH AUTOMETTA_AGENT
export HOME="$scratch/user" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_WAKEUPS=1 AUTOMETTA_NOTIFY=1 AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
harness="$scratch/scripts"
mkdir -p "$HOME" "$scratch/bin" "$harness"
for entry in "$root"/scripts/*; do ln -s "$entry" "$harness/${entry##*/}"; done
rm -f "$harness/check-deps.sh"
printf '#!/usr/bin/env bash\nexit 0\n' >"$harness/check-deps.sh"
# The desktop notification: one line per call.
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${!#}" >>"$REVIEW_NOTES"\n' >"$scratch/bin/osascript"
# An agent started by the fire leaves a line here.
for agent in claude codex; do printf '#!/usr/bin/env bash\nprintf started >>"$REVIEW_AGENTS"\n' >"$scratch/bin/$agent"; done
chmod +x "$harness/check-deps.sh" "$scratch/bin"/*
export PATH="$scratch/bin:$PATH"

cat >"$scratch/fire.sh" <<'DRIVER'
set -euo pipefail
IFS=$'\n\t'
source "$1/tick.sh"
quota_refresh_tick() { AUTOMETTA_QUOTA_TICK_JSON='{"families":{}}'; }
quota_log_tick_readings() { log "fixture quota reading"; }
sweep_controller_log_retention() { :; }
reap_idle_dash_sessions() { :; }
process_repo() { printf 'passed\n' >>"$REVIEW_PASSES"; }
main
DRIVER

# home <name>: a controller home whose config names an Autometta root.
home() {
  export AUTOMETTA_HOME="$scratch/$1" PHAT_CONTROLLER_HOME="$scratch/$1"
  export REVIEW_NOTES="$scratch/$1.notes" REVIEW_AGENTS="$scratch/$1.agents" REVIEW_PASSES="$scratch/$1.passes"
  : >"$REVIEW_NOTES"; : >"$REVIEW_AGENTS"; : >"$REVIEW_PASSES"
  tree="$scratch/$1.root" busy="$scratch/$1.busy"
  ledger="$tree/memory/proposals.jsonl" record="$AUTOMETTA_HOME/review-due.json"
  mkdir -p "$AUTOMETTA_HOME"/{subscribers,log} "$tree/memory" "$busy/state"
  ln -s "$harness" "$tree/scripts"
  printf 'version: 1\ntoken_cap_total: 1000\nautometta_root: "%s"\n' "$tree" >"$AUTOMETTA_HOME/config.yaml"
  printf 'current_stage: null\nstages: []\n' >"$busy/state/state.yaml"
  printf '{"token_cap_total":1000,"tokens_spent":0,"clock_tick_cap":100,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false}\n' >"$busy/state/budget.json"
  printf 'enabled: true\nweight: 100\nrepo_path: "%s"\n' "$busy" >"$AUTOMETTA_HOME/subscribers/busy.yaml"
  : >"$ledger"
}
id() { printf 'P-20261201-%04x' "$1"; }
# item <first> [last] [age in hours]: undecided proposals, numbered.
item() {
  local n
  for ((n=$1; n<=${2:-$1}; n++)); do
    python3 -c '
import datetime as d, json, sys
at = d.datetime.now(d.timezone.utc) - d.timedelta(hours=float(sys.argv[2]))
print(json.dumps({"id": sys.argv[1], "event": "proposed", "agent": "Fixture <fixture@local>",
    "recorded_at": at.strftime("%Y-%m-%dT%H:%M:%SZ"), "title": "Title of " + sys.argv[1], "kind": "script",
    "target": ["scripts/tick.sh"], "change": "Fixture.", "evidence": ["fixture"]}))' "$(id "$n")" "${3:-1}" >>"$ledger"
  done
}
event() { # <number> <event>
  jq -nc --arg id "$(id "$1")" --arg event "$2" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    {id:$id, event:$event, agent:"Fixture <fixture@local>", recorded_at:$at}
    + ({recurred:{evidence:["fixture"]}, merged:{into:"P-20261201-0001"}, carded:{stage_id:"01-work"}, landed:{commit:"abcdef0"}}[$event] // {note:"fixture"})' >>"$ledger"
}
fire() {
  local rc=0
  bash "$scratch/fire.sh" "$harness" >"$scratch/fire.log" 2>&1 || rc=$?
  (( rc == 0 )) || die "the fire exited $rc: $(tail -n 1 "$scratch/fire.log")"
}
pending() { find "$AUTOMETTA_HOME/escalations/pending" -name '*review-due*.md' 2>/dev/null; }
written() { find "$AUTOMETTA_HOME/escalations/pending" "$AUTOMETTA_HOME/escalations/processed" -name '*review-due*.md' 2>/dev/null | grep -c . || true; }
want() { # <number written so far> <why>
  local got; got="$(written)"
  [[ "$got" == "$1" ]] || die "$2: $got review-due escalations written, not $1"
}
reason() { # <expected reason lines, one per argument>
  local got wanted
  got="$(grep -E '^(count|recurrence|age): ' "$(pending)" || true)"
  wanted="$(printf '%s\n' "$@")"
  [[ "$got" == "$wanted" ]] || die "the reasons are not those expected: $(tr '\n' '|' <<<"$got")"
}
ack() { local file; file="$(pending)"; file="${file##*/}"; "$root/scripts/escalations.sh" ack "${file%.md}" seen || die "setup: the acknowledgement failed"; }

case_count() {
  home count
  item 1 9
  fire
  want 0 "nine undecided"
  item 10
  fire
  want 1 "ten undecided"
  reason 'count: 10 undecided'
  local file n; file="$(pending)"
  sed -n '2,5p' "$file" | grep -Fxq 'kind: "review-due"' || die "the front matter does not name the kind"
  sed -n '2,5p' "$file" | grep -Fxq 'stage: ""' || die "the front matter names a stage"
  sed -n '2,5p' "$file" | grep -Fxq "repo: \"$tree\"" || die "the front matter does not name the effective root"
  for n in 1 5 10; do
    grep -F -- "$(id "$n")" "$file" | grep -Fq "Title of $(id "$n")" || die "the body does not list $(id "$n") with its title"
  done
  [[ "$(grep -c . "$REVIEW_NOTES")" == 1 ]] || die "not one desktop notification"
  if grep -Fq 'Title of' "$REVIEW_NOTES"; then die "the notification gives a proposal's title"; fi
  fire; fire
  want 1 "three fires over one ledger"
  [[ "$(grep -c . "$REVIEW_PASSES")" == 4 ]] || die "setup: the subscriber was not passed on each fire"
}
case_recurrence() {
  home recurrence
  item 1 2
  event 2 recurred
  fire
  want 1 "an undecided proposal that recurred"
  reason "recurrence: $(id 2)"
}
case_age() {
  home age
  item 1 1 71.9
  fire
  want 0 "undecided for just under 72 hours"
  item 2 2 72.1
  fire
  want 1 "undecided for just over 72 hours"
  reason "age: $(id 2)"
}
case_together() {
  home together
  item 1 9
  item 10 10 73
  event 3 recurred
  fire
  reason 'count: 10 undecided' "recurrence: $(id 3)" "age: $(id 10)"
}
# Every status but proposed is decided, however old or often it recurs.
case_decided() {
  home decided
  item 1 14 200
  local n
  for n in 1 2 3; do event "$n" approved; done
  event 2 carded; event 3 carded; event 3 landed
  for n in 4 5 6 7 8; do event "$n" rejected; done
  for n in 9 10 11 12 13 14; do event "$n" merged; done
  event 1 recurred; event 2 recurred
  event 20 dismissed
  fire
  want 0 "decided proposals only"
}
# Held items stay undecided after a review and are not raised again.
case_held() {
  home held
  item 1 5 100
  event 5 recurred
  fire
  want 1 "setup"
  ack
  fire
  want 1 "held items after the acknowledgement"
  item 6 14
  fire
  want 1 "nine new items beside five held ones"
  item 15
  fire
  want 2 "ten new items"
  reason 'count: 10 undecided'
  ack
  event 1 recurred
  fire
  want 3 "a held item that recurs"
  reason "recurrence: $(id 1)"
  ack
  event 5 recurred
  fire
  want 4 "a held item that recurs again"
}
# What arrives after the escalation was written is not taken as reviewed.
case_arrived_later() {
  home later
  item 1 1 100
  fire
  want 1 "setup"
  item 2 2 100
  fire
  want 1 "an arrival while one is pending"
  ack
  fire
  want 2 "the arrival after the acknowledgement"
  reason "age: $(id 2)"
}
case_not_a_signal() {
  home signal
  mkdir -p "$AUTOMETTA_HOME/wakeups"
  printf '{"version":1,"enabled":true,"attempts":[],"seen_actions":{},"owners":{}}\n' >"$AUTOMETTA_HOME/wakeups/state.json"
  mkdir -p "$tree/state"
  cp "$busy/state/"* "$tree/state/"
  printf 'enabled: true\nweight: 100\nrepo_path: "%s"\n' "$tree" >"$AUTOMETTA_HOME/subscribers/root.yaml"
  printf '{"families":{}}\n' >"$scratch/reading"
  fire
  local before after
  before="$(bash "$root/scripts/fleet-watch.sh" --json --quota-json "$scratch/reading" | jq -r .digest)"
  item 1 10
  fire
  want 1 "setup"
  after="$(bash "$root/scripts/fleet-watch.sh" --json --quota-json "$scratch/reading")"
  jq -e '[.repos[].escalations] | add == 0' <<<"$after" >/dev/null || die "the escalation counts as work in the picture"
  [[ -n "$before" && "$(jq -r .digest <<<"$after")" == "$before" ]] || die "the escalation changed the picture's digest"
  fire
  [[ -z "$(find "$AUTOMETTA_HOME/escalations/pending" -name '*fleet-unwatched*')" ]] || die "the escalation raised fleet-unwatched"
}
case_faults() {
  home faults
  item 1 10
  local kept; kept="$(cat "$ledger")"
  printf 'not json\n' >>"$ledger"
  fire
  want 0 "an unreadable ledger"
  grep -Fq 'review-due' "$scratch/fire.log" || die "an unreadable ledger is not logged"
  printf '%s\n' "$kept" >"$ledger"
  : >"$AUTOMETTA_HOME/escalations"
  fire
  grep -Fq 'review-due' "$scratch/fire.log" || die "a failed write is not logged"
  [[ ! -e "$record" ]] || die "a failed write was recorded"
  rm "$AUTOMETTA_HOME/escalations"
  mkdir -p "$record/kept"
  fire
  want 1 "a record that cannot be written"
  grep -Fq 'review-due' "$scratch/fire.log" || die "a record that cannot be written is not logged"
  fire
  want 1 "a second fire while one is pending"
  rm -r "$record"
  ack
  printf 'not json\n' >"$record"
  fire
  want 2 "a damaged record counts as none"
  jq -e 'type == "object"' "$record" >/dev/null || die "the damaged record was not replaced"
}
# The fire reads the ledger and the subscriber, and changes neither.
case_reads_only() {
  home readonly
  item 1 10
  local before after
  before="$(cat "$ledger" "$busy/state/"* | shasum)"
  fire
  want 1 "setup"
  after="$(cat "$ledger" "$busy/state/"* | shasum)"
  [[ "$before" == "$after" ]] || die "the fire changed the ledger or a subscriber's state"
  [[ ! -e "$ledger.lock" ]] || die "the fire left the ledger locked"
  [[ ! -s "$REVIEW_AGENTS" ]] || die "the fire started an agent"
}
case_verb() {
  home verb
  item 1 10
  local before out; before="$(shasum <"$ledger")"
  out="$(PROPOSALS_LEDGER_PATH="$ledger" bash "$root/scripts/proposals.sh" due)" || die "proposals.sh due failed"
  jq -e '.reasons == ["count: 10 undecided"] and (.undecided | length == 10)' <<<"$out" >/dev/null || die "proposals.sh due does not report the reasons and the undecided items"
  [[ "$(shasum <"$ledger")" == "$before" ]] || die "proposals.sh due wrote to the ledger"
}
case_guidance() {
  python3 - "$root" <<'PY' || exit 1
from pathlib import Path
import re, sys
root = Path(sys.argv[1])
flat = lambda path: " ".join((root / path).read_text().split())
review = flat("skills/autometta-weekly-review/SKILL.md")
if "`review-due`" not in review:
    sys.exit("the review skill does not name review-due")
if re.search(r"one review per week|runs once a week", review, re.I):
    sys.exit("the review skill still sets a weekly limit")
if not re.search(r"cknowledge|\back\b", review):
    sys.exit("the review skill does not say to acknowledge the escalation")
if "`review-due`" not in flat("skills/autometta-escalations/SKILL.md"):
    sys.exit("the escalations skill does not name review-due")
part = re.search(r"(?ms)^### Escalations$.*?(?=^### )", (root / "docs/tick-loop.md").read_text())
if "`review-due`" not in (part.group() if part else "") or "review-due.json" not in part.group():
    sys.exit("docs/tick-loop.md, Escalations, does not describe review-due and its record")
if "`review-due`" not in flat("docs/learning-log.md"):
    sys.exit("docs/learning-log.md does not name review-due")
if "`due`" not in flat("MANUAL.md"):
    sys.exit("MANUAL.md does not list the due verb")
for path in ("README.md", "CLAUDE.md", "docs/learning-log.md"):
    if re.search(r"once a week", flat(path), re.I):
        sys.exit(f"{path} still says once a week")
PY
}
# Controls: green on the base as well.
case_quiet() {
  home no-ledger
  rm "$ledger"
  fire
  want 0 "a root with no ledger"
  home empty
  fire
  want 0 "an empty ledger"
  home few
  item 1 9
  fire
  want 0 "nine new proposals"
  [[ ! -e "$record" ]] || die "a quiet fire left a record"
}

cases=(count recurrence age together decided held arrived_later not_a_signal faults reads_only verb guidance quiet)
failed=0 ran=0
for name in "${cases[@]}"; do
  [[ -z "$only" || "$only" == "$name" ]] || continue
  ran=1
  set +e
  ( set -e; "case_$name" ) >"$scratch/case.log" 2>&1
  code=$?
  set -e
  if (( code == 0 )); then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL: 494-review-due-notice: %s: %s\n' "$name" "$(tail -n 1 "$scratch/case.log")" >&2
    failed=1
  fi
done
(( ran == 1 && failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: 494-review-due-notice\n'
