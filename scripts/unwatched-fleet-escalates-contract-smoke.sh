#!/usr/bin/env bash
# Frozen contract for stage card 390. At the end of a fleet fire the tick
# reads the fleet picture. When some repo has work and no fleet owner is live
# it writes one escalation, and another only when the picture has changed.
#
# Each case is a controller home of its own with fixture subscribers. The real
# main() runs over it: the subscriber pass, the quota read, the host sweeps and
# the dependency check are stood in for, the fleet picture, the escalation
# writer and the wake-up flush are the real ones.
#
# Usage: unwatched-fleet-escalates-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/390-unwatched-fleet-escalates.md
die() { printf '%s\n' "$1" >&2; exit 1; }
unset AUTOMETTA_ESCALATIONS AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_DRAIN_FILE AUTOMETTA_TICK_PROFILE AUTOMETTA_ROOT
unset CLAUDE_CONFIG_DIR AUTOMETTA_CLAUDE_PROJECTS_DIR
export HOME="$scratch/user" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_WAKEUPS=1 AUTOMETTA_NOTIFY=1 AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
harness="$scratch/scripts"
mkdir -p "$HOME" "$scratch/bin" "$harness"
for entry in "$root"/scripts/*; do ln -s "$entry" "$harness/${entry##*/}"; done
rm -f "$harness/check-deps.sh"
printf '#!/usr/bin/env bash\nexit 0\n' >"$harness/check-deps.sh"
# The desktop notification: one line per call.
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${!#}" >>"$FLEET_NOTES"\n' >"$scratch/bin/osascript"
chmod +x "$harness/check-deps.sh" "$scratch/bin/osascript"
export PATH="$scratch/bin:$PATH"

cat >"$scratch/fire.sh" <<'DRIVER'
set -euo pipefail
IFS=$'\n\t'
source "$1/tick.sh"
quota_refresh_tick() {
  AUTOMETTA_QUOTA_TICK_JSON="$(jq -nc --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson used "$FLEET_WEEKLY" '
    {families:{claude:{status:"known",fetched_at:$at,windows:[{key:"weekly",utilization:$used,resets_at:"2099-01-01T00:00:00Z"}]}}}')"
}
quota_log_tick_readings() { log "fixture quota reading"; }
sweep_controller_log_retention() { :; }
reap_idle_dash_sessions() { :; }
# Each subscriber's pass records how many fleet escalations it can see.
process_repo() {
  find "$AUTOMETTA_HOME/escalations/pending" -name '*fleet-unwatched*' 2>/dev/null | grep -c . >>"$FLEET_SEEN" || true
}
main
DRIVER

# fleet <name>: two subscribers, one with a pending stage and one with nothing.
fleet() {
  export AUTOMETTA_HOME="$scratch/$1" PHAT_CONTROLLER_HOME="$scratch/$1" FLEET_WEEKLY=10
  export FLEET_NOTES="$scratch/$1.notes" FLEET_SEEN="$scratch/$1.seen"
  : >"$FLEET_NOTES"; : >"$FLEET_SEEN"
  mkdir -p "$AUTOMETTA_HOME"/{subscribers,wakeups,log}
  printf 'version: 1\ntoken_cap_total: 1000\n' >"$AUTOMETTA_HOME/config.yaml"
  repo_with busy 'pending'
  repo_with idle ''
  owner lapsed
}
repo_with() { # <name> <status of its one stage, or empty>
  local dir="$AUTOMETTA_HOME.repos/$1"
  mkdir -p "$dir/state"
  if [[ -n "$2" ]]; then
    printf 'current_stage: null\nstages:\n  - id: 01-work\n    status: %s\n    started_at: "%s"\n' "$2" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  else
    printf 'current_stage: null\nstages: []\n'
  fi >"$dir/state/state.yaml"
  printf '{"token_cap_total":1000,"tokens_spent":0,"clock_tick_cap":100,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false}\n' \
    >"$dir/state/budget.json"
  printf 'enabled: true\nweight: 100\nrepo_path: "%s"\n' "$dir" >"$AUTOMETTA_HOME/subscribers/$1.yaml"
}
owner() { # <live|lapsed|closed|none>
  local now; now="$(date +%s)"
  jq -n --arg state "$1" --argjson now "$now" '{version:1,enabled:true,attempts:[],seen_actions:{},owners:
    (if $state == "none" then {} else {fleet:{family:"claude",session:"master",registered_at:($now - 90000),last_sent:0,
      expires_at:(if $state == "lapsed" then $now - 60 else $now + 90000 end),closed:($state == "closed"),error:null,pending:null}} end)}' \
    >"$AUTOMETTA_HOME/wakeups/state.json"
}
change() { # a new signal, so a new digest
  jq '.halted = true | .halt_reason = $why' --arg why "$1" "$AUTOMETTA_HOME.repos/busy/state/budget.json" >"$scratch/budget.new"
  mv "$scratch/budget.new" "$AUTOMETTA_HOME.repos/busy/state/budget.json"
}
fire() {
  local rc=0
  bash "$scratch/fire.sh" "$harness" >"$scratch/fire.log" 2>&1 || rc=$?
  (( rc == 0 )) || die "the fire exited $rc: $(tail -n 1 "$scratch/fire.log")"
}
pending() { find "$AUTOMETTA_HOME/escalations/pending" -name '*fleet-unwatched*.md' 2>/dev/null; }
written() { find "$AUTOMETTA_HOME/escalations/pending" "$AUTOMETTA_HOME/escalations/processed" -name '*fleet-unwatched*.md' 2>/dev/null | grep -c . || true; }
want() { # <number written so far> <why>
  local got; got="$(written)"
  [[ "$got" == "$1" ]] || die "$2: $got fleet-unwatched escalations written, not $1"
}
ack() { local file; file="$(pending)"; file="${file##*/}"; "$root/scripts/escalations.sh" ack "${file%.md}" seen || die "setup: the acknowledgement failed"; }
picture() { # [weekly percentage used]
  jq -nc --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson used "${1:-null}" '{families:(if $used == null then {} else
    {claude:{status:"known",fetched_at:$at,windows:[{key:"weekly",utilization:$used,resets_at:"2099-01-01T00:00:00Z"}]}} end)}' >"$scratch/reading"
  bash "$root/scripts/fleet-watch.sh" --json --quota-json "$scratch/reading"
}
record() { cat "$AUTOMETTA_HOME/fleet-unwatched-digest" 2>/dev/null || true; }

case_raised() {
  fleet raised
  # A stage in flight with no agent is a signal that the digest leaves out.
  repo_with adrift in_progress
  FLEET_WEEKLY=97
  change fixture-halt
  fire
  want 1 "a lapsed owner and queued work"
  local file; file="$(pending)"
  sed -n '2,5p' "$file" | grep -Fxq 'kind: "fleet-unwatched"' || die "the front matter does not name the kind"
  sed -n '2,5p' "$file" | grep -Fxq 'stage: ""' || die "the front matter names a stage"
  sed -n '2,5p' "$file" | grep -Fxq "repo: \"$AUTOMETTA_HOME/fleet\"" || die "the front matter does not name the fleet folder"
  grep -Fq 'fleet: quota-above-admit-line claude:weekly' "$file" || die "the picture did not use the fire's own quota reading"
  local seen listed wanted; seen="$(picture 97)"
  jq -e 'any(.signals[]; .watch | not) and any(.signals[]; .signal == "queue-empty") and any(.signals[]; .signal == "halted")' <<<"$seen" >/dev/null ||
    die "setup: the picture lacks a signal of each sort"
  grep -Fxq "Digest: $(jq -r .digest <<<"$seen")" "$file" || die "the escalation does not give the picture's digest"
  [[ "$(record)" == "$(jq -r .digest <<<"$seen")" ]] || die "the recorded digest is not the picture's"
  wanted="$(jq -r '.signals[] | select(.watch) | "\(.scope): \(.signal) \(.subject)"' <<<"$seen" | sed 's/ *$//' | sort)"
  listed="$(sed 's/^- //; s/ *$//' "$file" | grep -E '^(fleet|busy|idle|adrift): ' | sort || true)"
  [[ "$listed" == "$wanted" ]] || die "the signals listed are not those the digest covers: $(tr '\n' '|' <<<"$listed")"
  [[ "$(grep -c . "$FLEET_NOTES")" == 1 ]] || die "$(grep -c . "$FLEET_NOTES" || true) desktop notifications, not one"
  [[ "$(tr '\n' ' ' <"$FLEET_SEEN")" == '0 0 0 ' ]] || die "the check ran before the subscribers' passes"
  fire; fire
  want 1 "three fires over one picture"
}
case_owner_states() {
  local state
  for state in none closed; do
    fleet "owner-$state"
    owner "$state"
    fire
    want 1 "owner $state"
  done
}
case_repeats() {
  fleet repeats
  fire
  want 1 "setup"
  change second-picture
  fire
  want 1 "the picture changed while one is pending"
  ack
  fire
  want 1 "an acknowledgement with the picture unchanged since"
  change third-picture
  fire
  want 2 "the picture changed after the acknowledgement"
}
case_new_spell() {
  local gone
  for gone in owner work; do
    fleet "spell-$gone"
    fire
    want 1 "setup"
    ack
    if [[ "$gone" == owner ]]; then owner live; else repo_with busy ''; fi
    fire
    want 1 "$gone: nothing to raise"
    if [[ "$gone" == owner ]]; then owner lapsed; else repo_with busy pending; fi
    fire
    want 2 "$gone: a second spell with the same picture"
  done
}
# Work is anything in flight, pending, blocked or escalated.
case_work() {
  local status
  for status in in_progress verifier_failed failed stalled; do
    fleet "work-$status"
    repo_with busy "$status"
    fire
    want 1 "a stage $status"
  done
  fleet work-escalated
  repo_with busy ''
  AUTOMETTA_NOTIFY=0 bash -c 'source "$1"; escalation_write "$2" "" controller-nonblocking "fixture"' _ "$root/scripts/escalations.sh" "$AUTOMETTA_HOME.repos/busy" >/dev/null
  fire
  want 1 "a pending escalation"
}
case_not_a_signal() {
  fleet signal
  local before after
  # A first fire with an owner, so that the tick log is there both times.
  owner live
  fire
  owner lapsed
  before="$(picture | jq -r .digest)"
  fire
  want 1 "setup"
  after="$(picture)"
  jq -e '[.signals[] | select(.subject | contains("fleet-unwatched"))] == []' <<<"$after" >/dev/null || die "the escalation is a signal in the picture"
  [[ "$(jq -r .digest <<<"$after")" == "$before" ]] || die "the escalation changed the digest"
}
case_unwritable() {
  fleet unwritable
  : >"$AUTOMETTA_HOME/escalations"
  fire
  grep -Fq 'fleet-unwatched' "$scratch/fire.log" || die "a failed write is not logged"
  rm "$AUTOMETTA_HOME/escalations"
  fire
  want 1 "the fire after a failed write"
}
case_unreadable() {
  fleet unreadable
  printf '"not a registry"\n' >"$AUTOMETTA_HOME/wakeups/state.json"
  fire
  want 0 "an unreadable picture"
  grep -Fq 'fleet picture' "$scratch/fire.log" || die "an unreadable picture is not logged"
  owner lapsed
  fire
  want 1 "the fire after an unreadable picture"
  ack
  local kept; kept="$(record)"
  printf '"not a registry"\n' >"$AUTOMETTA_HOME/wakeups/state.json"
  fire
  [[ -n "$kept" && "$(record)" == "$kept" ]] || die "an unreadable picture changed the recorded digest"
}
# A digest that cannot be recorded or forgotten stops nothing and repeats nothing.
case_unrecordable() {
  fleet unrecordable
  local file="$AUTOMETTA_HOME/fleet-unwatched-digest"
  mkdir -p "$file/kept"
  fire
  want 1 "a digest that cannot be recorded"
  grep -Fq 'fleet-unwatched' "$scratch/fire.log" || die "a digest that could not be recorded is not logged"
  fire
  want 1 "a second fire while one is pending"
  owner live
  fire
  grep -Fq 'fleet-unwatched' "$scratch/fire.log" || die "a digest that could not be forgotten is not logged"
  rm -rf "$file"
  owner lapsed
  fire
  want 1 "the digest can be recorded again"
  [[ "$(record)" =~ ^[0-9a-f]{12}$ ]] || die "the next fire did not record the digest"
}
case_guidance() {
  python3 - "$root" <<'PY' || exit 1
from pathlib import Path
import re, sys
root = Path(sys.argv[1])
skill = (root / "skills/watch-the-watchers/SKILL.md").read_text()
step = re.search(r"(?ms)^4\. \*\*Register as the fleet owner.*?(?=^5\. )", skill)
step = " ".join(step.group().split()) if step else ""
if "fleet-unwatched" not in step or "cknowledge" not in step.split("fleet-unwatched")[0][-80:]:
    sys.exit("watch-the-watchers step 4 does not say to acknowledge a pending fleet-unwatched escalation")
doc = (root / "docs/tick-loop.md").read_text()
part = re.search(r"(?ms)^### Escalations$.*?(?=^### )", doc)
if "`fleet-unwatched`" not in (part.group() if part else ""):
    sys.exit("docs/tick-loop.md, Escalations, does not describe fleet-unwatched")
PY
}
# Controls: green on the base as well.
case_quiet() {
  fleet live
  owner live
  fire
  want 0 "a live owner"
  fleet no-work
  repo_with busy ''
  fire
  want 0 "no work anywhere"
  fleet unregistered
  rm "$AUTOMETTA_HOME/wakeups/state.json"
  fire
  want 0 "a host that never registered a chat"
  [[ ! -e "$AUTOMETTA_HOME/fleet-unwatched-digest" ]] || die "a host that never registered a chat has a recorded digest"
}

cases=(raised owner_states repeats new_spell work not_a_signal unwritable unreadable unrecordable guidance quiet)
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
    printf 'FAIL: 390-unwatched-fleet-escalates: %s: %s\n' "$name" "$(tail -n 1 "$scratch/case.log")" >&2
    failed=1
  fi
done
(( ran == 1 && failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: 390-unwatched-fleet-escalates\n'
