#!/usr/bin/env bash
# Frozen contract for stage card 367. The fleet picture reports a stage left
# parked once its escalation has been acknowledged, the operator's holds, a chat
# sitting at a question and a silence in the tick log. It no longer counts an
# escalation whose stage has since landed, and idle queues take one line.
#
# Everything runs the real scripts/fleet-watch.sh against temporary homes and
# repos with a saved quota reading. No network, socket or process table.
#
# Usage: fleet-watch-sees-parked-and-waiting-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 367-fleet-watch-sees-parked-and-waiting: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/367-fleet-watch-sees-parked-and-waiting.md
case "$only" in
  ''|parked|landed-escalation|holds|idle-line|question|tick-gap|skill) ;;
  *) fail "unknown case $only" ;;
esac
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
unset AUTOMETTA_ESCALATIONS AUTOMETTA_CONTROLLER_MANDATE CLAUDE_CONFIG_DIR AUTOMETTA_CLAUDE_PROJECTS_DIR
for name in $(compgen -e | grep '^FLEET_WATCH_' || true); do unset "$name"; done

now="$(date -u +%s)"
iso() { python3 -c 'import datetime as d, sys
print(d.datetime.fromtimestamp(int(sys.argv[1]), d.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$((now + $1))"; }

setup() {
  base="$scratch/$1"
  export HOME="$base/user" AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home"
  mkdir -p "$HOME" "$AUTOMETTA_HOME"/{subscribers,wakeups,log,escalations/pending}
  printf '{"families":{}}\n' >"$base/quota.json"
  printf '%s fleet tick\n' "$(iso -60)" >"$AUTOMETTA_HOME/log/tick-fixture.log"
  owners='{}'
}
# repo NAME STAGES-JSON [HOLD-JSON]
repo() {
  mkdir -p "$base/repos/$1/state"
  jq -n --argjson s "$2" '{stages: $s}' >"$base/repos/$1/state/state.yaml"
  jq -n --argjson h "${3:-null}" '{token_cap_total:1000, tokens_spent:0, clock_tick_cap:100,
    clock_ticks_used:0, consecutive_failure_cap:5, consecutive_failures:0, halted:false}
    + (if $h == null then {} else {operator_hold:$h} end)' >"$base/repos/$1/state/budget.json"
  printf 'repo_path: "%s"\nweight: 100\nenabled: true\n' "$base/repos/$1" >"$AUTOMETTA_HOME/subscribers/$1.yaml"
}
# escalation REPO STAGE AGE-SECONDS ID
escalation() {
  printf -- '---\nrepo: "%s"\nstage: "%s"\nkind: "verifier_failed"\ncreated: "%s"\n---\n\nbody\n' \
    "$base/repos/$1" "$2" "$(iso "-$3")" >"$AUTOMETTA_HOME/escalations/pending/$4.md"
}
# owner REPO FAMILY SESSION LEASE-SECONDS
owner() {
  owners="$(jq -c --arg s "$base/repos/$1" --arg f "$2" --arg c "$3" --argjson e "$((now + $4))" \
    '.[$s] = {family:$f, session:$c, expires_at:$e, registered_at:1, closed:false, error:null, pending:null, seen:{}, last_sent:0}' <<<"$owners")"
  jq -n --argjson o "$owners" '{version:1, enabled:true, attempts:[], seen_actions:{}, owners:$o}' >"$AUTOMETTA_HOME/wakeups/state.json"
}
watch() { "$root/scripts/fleet-watch.sh" --quota-json "$base/quota.json" --now "$now" "$@"; }
look() { picture="$(watch --json)" || fail "$1: fleet-watch.sh exited non-zero"; }
# has SCOPE SIGNAL [SUBJECT] [WATCH]
has() {
  jq -e --arg s "$1" --arg k "$2" --arg t "${3:-}" --arg w "${4:-}" 'any(.signals[]; .scope == $s and .signal == $k
    and ($t == "" or .subject == $t) and ($w == "" or (.watch | tostring) == $w))' <<<"$picture" >/dev/null
}
row() { jq -r --arg n "$1" ".repos[] | select(.name == \$n) | $2" <<<"$picture"; }

if run_case parked; then
  setup parked
  blocked() { printf '[{"id":"01-a","status":"%s","blocked_at":%s,"started_at":"%s"}%s]' "$1" "$2" "$(iso -90000)" "${3:-}"; }
  repo failed "$(blocked verifier_failed "\"$(iso -7200)\"")"
  repo stalled "$(blocked stalled "\"$(iso -7200)\"" ',{"id":"02-b","status":"pending"}')"
  repo undated '[{"id":"01-a","status":"failed","started_at":null}]'
  repo recent "$(blocked verifier_failed "\"$(iso -600)\"")"
  repo asked "$(blocked verifier_failed "\"$(iso -7200)\"")"
  repo looping "[{\"id\":\"01-a\",\"status\":\"verifier_failed\",\"blocked_at\":\"$(iso -7200)\",\"fix_loop\":{\"state\":\"open\"}}]"
  repo done '[{"id":"01-a","status":"completed"}]'
  bad_time() { printf '[{"id":"01-a","status":"failed","blocked_at":"not a time","verifier_started_at":null,"started_at":"%s"}]' "$(iso "-$1")"; }
  repo garbled "$(bad_time 7200)"
  repo garbled-recent "$(bad_time 600)"
  for name in fixing lapsed-claim torn-claim; do
    repo "$name" "$(blocked verifier_failed "\"$(iso -7200)\"")"
    mkdir -p "$base/repos/$name/state/repair-claims"
  done
  # claim REPO EXPIRES-IN: a repair claim on the stage's present failure
  claim() {
    python3 -IB - "$root" "$base/repos/$1" "$now" "$2" <<'PY'
import json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
from reassessment import receipt_path
repo, now = Path(sys.argv[2]), int(sys.argv[3])
row = json.loads((repo / "state/state.yaml").read_text())["stages"][0]
(repo / "state/repair-claims/01-a.json").write_text(json.dumps(dict(
    episode=receipt_path(repo, "01-a", row).name, status=row["status"], phase="fixing", owner="fixture",
    started_at=now - 600, updated_at=now - 600, expires_at=now + int(sys.argv[4]))))
PY
  }
  claim fixing 600
  claim lapsed-claim -60
  printf '{' >"$base/repos/torn-claim/state/repair-claims/01-a.json"
  escalation asked 01-a 7100 asked-a
  look parked
  has failed stage-parked 01-a true || fail "parked: a stage blocked for two hours with no pending escalation raised no stage-parked signal in the digest"
  has stalled stage-parked 01-a true || fail "parked: a stalled stage beside a pending one raised no stage-parked signal"
  has undated stage-parked 01-a true || fail "parked: a blocked stage with no timestamp raised no stage-parked signal"
  ! has recent stage-parked || fail "parked: a stage blocked for ten minutes was called parked"
  ! has asked stage-parked || fail "parked: a stage whose escalation is still pending was signalled twice"
  has asked escalation-waiting asked-a || fail "parked: the pending escalation is no longer signalled"
  ! has looping stage-parked || fail "parked: a stage in an open fix loop was called parked"
  [[ "$(row garbled '.parked | tojson')" == '[{"stage":"01-a","seconds":7200}]' ]] || fail "parked: an unreadable blocked_at hid the readable started_at beside it: $(row garbled .parked)"
  ! has garbled-recent stage-parked || fail "parked: an unreadable blocked_at made a ten-minute-old failure count as parked"
  has lapsed-claim repair-unattended 01-a && has torn-claim repair-ownership-unreadable 01-a || fail "parked: control: the repair signals are missing"
  for name in fixing lapsed-claim torn-claim; do
    ! has "$name" stage-parked || fail "parked: $name has repair activity on its stage and was also called parked"
  done
  ! has done stage-parked || fail "parked: a completed stage was called parked"
  for name in failed undated recent asked looping; do
    ! has "$name" queue-empty || fail "parked: $name has a blocked stage and still reads queue-empty"
  done
  has 'done' queue-empty || fail "parked: a repo with only landed work no longer reads queue-empty"
  [[ "$(row failed '.parked | tojson')" == '[{"stage":"01-a","seconds":7200}]' ]] || fail "parked: the row does not carry the parked stage and its age: $(row failed .parked)"
  watch | grep -Eq '^failed .* 1 \(2h00m\) ' || fail "parked: the table does not show how long the stage has been parked"
  picture="$(FLEET_WATCH_PARKED_SECONDS=300 watch --json)"
  has recent stage-parked 01-a || fail "parked: FLEET_WATCH_PARKED_SECONDS does not set the threshold"
  printf 'PASS parked\n'
fi

if run_case landed-escalation; then
  setup landed-escalation
  landed() { printf '[{"id":"01-a","status":"completed","completed_at":"%s","integration":{"state":"%s"}}]' "$(iso "-$1")" "$2"; }
  repo merged "$(landed 3600 merged)"
  repo awaiting "$(landed 3600 awaiting)"
  repo after "$(landed 7200 merged)"
  repo retry '[{"id":"01-a","status":"verifier_failed"}]'
  escalation merged 01-a 5400 merged-a
  escalation awaiting 01-a 5400 awaiting-a
  escalation after 01-a 5400 after-a
  escalation retry 01-a 5400 retry-a
  escalation merged '' 5400 merged-run
  look landed-escalation
  ! has merged escalation-waiting merged-a || fail "landed-escalation: an escalation whose stage has since landed is still waiting"
  [[ "$(row merged .escalations)" == 1 ]] || fail "landed-escalation: the row still counts the landed stage's escalation"
  [[ "$(row merged '.settled_escalations | tojson')" == '["merged-a"]' ]] || fail "landed-escalation: the row does not list the settled escalation"
  has merged escalation-waiting merged-run || fail "landed-escalation: an escalation that names no stage was dropped"
  has awaiting escalation-waiting awaiting-a || fail "landed-escalation: a stage still awaiting integration was treated as landed"
  has after escalation-waiting after-a || fail "landed-escalation: an escalation raised after the landing was dropped"
  has retry escalation-waiting retry-a || fail "landed-escalation: a blocked stage's escalation was dropped"
  printf 'PASS landed-escalation\n'
fi

if run_case holds; then
  setup holds
  pending='[{"id":"01-a","status":"pending"}]'
  hold() { jq -cn --arg s "$1" --arg a "$2" --arg h "$3" '{state:$s, set_at:"2026-12-01T00:00:00Z", at:(if $a == "" then null else $a end), held_at:(if $h == "" then null else $h end), cause:null, pause_reason:null}'; }
  past="$(iso -600)" ahead="$(iso 600)"
  repo held "$pending" "$(hold held '' "$past")"
  repo due "$pending" "$(hold scheduled "$past" '')"
  repo later "$pending" "$(hold scheduled "$ahead" '')"
  repo armed "$pending" "$(hold armed '' '')"
  repo free "$pending"
  repo odd "$pending" '"yes"'
  look holds
  has held operator-hold "held since $past" true || fail "holds: a hold in force is not in the digest with the time it began"
  has due operator-hold "held since $past" true || fail "holds: a cutoff that has passed is not reported as in force"
  has later operator-hold "cutoff at $ahead" false || fail "holds: a cutoff still ahead is not listed outside the digest"
  has armed operator-hold 'armed for the next pause' false || fail "holds: an armed hold is not listed outside the digest"
  ! has odd operator-hold || fail "holds: a hold that cannot be read was reported as one"
  ! has free operator-hold || fail "holds: a repo with no hold raised one"
  [[ "$(row due '.hold | tojson')" == "{\"state\":\"held\",\"text\":\"held since $past\"}" ]] || fail "holds: the row does not carry the hold: $(row due .hold)"
  [[ "$(row free .hold)" == null ]] || fail "holds: the row invents a hold"
  text="$(watch)"
  for name in held due; do
    grep -Eq "^$name .* held +none" <<<"$text" || fail "holds: the state column does not show the hold on $name"
  done
  grep -Eq '^armed .* ok +none' <<<"$text" || fail "holds: the state column shows an armed hold as in force"
  printf 'PASS holds\n'
fi

if run_case idle-line; then
  setup idle-line
  for name in alpha bravo charlie; do repo "$name" '[]'; done
  repo working '[{"id":"01-a","status":"pending"}]'
  look idle-line
  for name in alpha bravo charlie; do
    has "$name" queue-empty '' true || fail "idle-line: $name lost its queue-empty signal, so a queue running dry would not move the digest"
  done
  text="$(watch)"
  [[ "$(grep -c 'queue-empty' <<<"$text")" == 1 ]] || fail "idle-line: idle queues take $(grep -c 'queue-empty' <<<"$text") lines, expected one"
  line="$(grep 'queue-empty' <<<"$text")"
  [[ "$line" == *'alpha, bravo, charlie'* && "$line" != *working* ]] || fail "idle-line: the line does not name exactly the idle repos: $line"
  digest="$(jq -r .digest <<<"$picture")"
  repo working '[]'
  [[ "$(watch --since-digest "$digest")" != unchanged* ]] || fail "idle-line: a queue running dry kept the old digest"
  printf 'PASS idle-line\n'
fi

if run_case question; then
  setup question
  # say FILE ROW...: a chat transcript in the shape Claude Code 2.1.352 writes
  say() { local file="$1"; shift; mkdir -p "$(dirname "$file")"; printf '%s\n' "$@" >"$file"; }
  ask() { jq -cn --arg t "$(iso "-$1")" --arg i "$2" --argjson q "$3" '{type:"assistant", isSidechain:false, timestamp:$t,
    message:{id:("msg-" + $i), role:"assistant", content:[{type:"tool_use", id:$i, name:"AskUserQuestion", input:{questions:$q}}]}}'; }
  answer() { jq -cn --arg t "$(iso "-$1")" --arg i "$2" '{type:"user", isSidechain:false, timestamp:$t,
    message:{role:"user", content:[{type:"tool_result", tool_use_id:$i, content:"done"}]}}'; }
  speak() { jq -cn --arg t "$(iso "-$1")" --arg i "$2" '{type:"assistant", isSidechain:false, timestamp:$t,
    message:{id:$i, role:"assistant", content:[{type:"text", text:"Working on it."}]}}'; }
  other='{"type":"assistant","isSidechain":false,"message":{"id":"msg-q1","role":"assistant","content":[{"type":"tool_use","id":"b1","name":"Bash","input":{"command":"true"}}]}}'
  queued="{\"type\":\"queue-operation\",\"operation\":\"enqueue\",\"timestamp\":\"$(iso -60)\",\"content\":\"<task-notification>\"}"
  one='[{"question":"Use today'"'"'s one\n  failure-cap clear?","header":"Halt","options":[]}]'
  two='[{"question":"Which route?","options":[]},{"question":"Which seed?","options":[]}]'
  long="$(python3 -c 'print("x" * 500)')"
  projects="$HOME/.claude/projects/-fixture"
  work='[{"id":"01-a","status":"pending"}]'
  for name in waiting parallel pair wordy answered moved fresh lapsed codex long buried branch beside noise folder shapeless; do
    repo "$name" "$work"
    owner "$name" claude "chat-$name" 36000
  done
  repo idle '[]'
  owner idle claude chat-idle 36000
  owner lapsed claude chat-lapsed -60
  owner codex codex chat-codex 36000
  say "$projects/chat-waiting.jsonl" "$(speak 900 msg-0)" "$(ask 800 q0 "$two")" "$(answer 700 q0)" "$(ask 600 q1 "$one")" '{"type":"last-prompt"}' "$queued"
  say "$projects/chat-parallel.jsonl" "$(ask 600 q1 "$one")" "$other" "$(answer 590 b1)"
  say "$projects/chat-pair.jsonl" "$(ask 600 q1 "$two")"
  say "$projects/chat-wordy.jsonl" "$(ask 600 q1 "[{\"question\":\"$long\"}]")"
  say "$projects/chat-answered.jsonl" "$(ask 600 q1 "$one")" "$(answer 500 q1)"
  say "$projects/chat-moved.jsonl" "$(ask 600 q1 "$one")" "$(speak 400 msg-9)"
  say "$projects/chat-fresh.jsonl" "$(ask 60 q1 "$one")"
  for name in lapsed codex idle; do say "$projects/chat-$name.jsonl" "$(ask 600 q1 "$one")"; done
  side() { jq -c '.isSidechain = true' <<<"$1"; }
  # pad FILE: more than a mebibyte of rows that say nothing about the dialog
  pad() { python3 -c 'print(("{\"type\":\"progress\",\"pad\":\"" + "x" * 1000 + "\"}\n") * 1100, end="")' >>"$1"; }
  : >"$projects/chat-long.jsonl"
  pad "$projects/chat-long.jsonl"
  ask 600 q1 "$one" >>"$projects/chat-long.jsonl"
  ask 600 q1 "$one" >"$projects/chat-buried.jsonl"
  pad "$projects/chat-buried.jsonl"
  say "$projects/chat-branch.jsonl" "$(side "$(ask 600 q1 "$one")")"
  say "$projects/chat-beside.jsonl" "$(ask 600 q1 "$one")" "$(side "$(speak 400 msg-9)")"
  { printf '{"type":"assistant"\n[1]\n"text"\n\377\376\n'; ask 600 q1 "$one"; printf '{"type":"user","message":"text"}\n{"cut'; } >"$projects/chat-noise.jsonl"
  mkdir "$projects/chat-folder.jsonl"
  say "$projects/chat-shapeless.jsonl" "$(ask 600 q1 '"not a list"')"
  look question
  text="Use today's one failure-cap clear?"
  has waiting chat-waiting-on-operator "$text" true || fail "question: a chat ten minutes into a question raised no chat-waiting-on-operator signal with the question text"
  [[ "$(row waiting '.owner.question | tojson')" == "{\"text\":\"$text\",\"seconds\":600}" ]] || fail "question: the row does not carry the question and its age: $(row waiting .owner.question)"
  has parallel chat-waiting-on-operator "$text" || fail "question: another tool's result was taken for the answer"
  has pair chat-waiting-on-operator 'Which route? (+1 more)' || fail "question: a dialog with two questions does not show the first and count the rest"
  has wordy chat-waiting-on-operator "${long:0:200}" || fail "question: a long question is not cut to 200 characters"
  has long chat-waiting-on-operator "$text" || fail "question: a question at the end of a transcript over a mebibyte long was missed"
  ! has buried chat-waiting-on-operator || fail "question: more than the last mebibyte of a transcript was read"
  has beside chat-waiting-on-operator "$text" || fail "question: a subagent's message was taken for the chat moving on"
  ! has branch chat-waiting-on-operator || fail "question: a subagent's row was taken for the chat's own question"
  has noise chat-waiting-on-operator "$text" || fail "question: lines that do not parse hid the question among them"
  for name in answered moved fresh lapsed codex idle folder; do
    ! has "$name" chat-waiting-on-operator || fail "question: $name was reported as waiting on the operator"
  done
  before="$(jq -r .digest <<<"$picture")"
  now=$((now + 120))
  [[ "$(watch --json | jq -r .digest)" == "$before" ]] || fail "question: the digest moved though the same questions were still open"
  now=$((now - 120))
  picture="$(FLEET_WATCH_QUESTION_SECONDS=30 watch --json)"
  has fresh chat-waiting-on-operator "$text" || fail "question: FLEET_WATCH_QUESTION_SECONDS does not set the threshold"
  mkdir -p "$base/elsewhere/projects"
  mv "$HOME/.claude/projects/-fixture" "$base/elsewhere/projects/-fixture"
  picture="$(CLAUDE_CONFIG_DIR="$base/elsewhere" watch --json)"
  has waiting chat-waiting-on-operator "$text" || fail "question: CLAUDE_CONFIG_DIR is not honoured"
  look question
  ! has waiting chat-waiting-on-operator || fail "question: a missing transcript raised a question"
  printf 'PASS question\n'
fi

if run_case tick-gap; then
  setup tick-gap
  repo working '[{"id":"01-a","status":"pending"}]'
  lines() { local at; for at in "$@"; do printf '%s fleet tick\n' "$(iso "-$at")"; done; }
  { lines 100000 90000 40000 39700; printf 'a line with no time\n'; lines 32500 32200 31600 1200 900 300 60; } >"$AUTOMETTA_HOME/log/tick-fixture.log"
  look tick-gap
  has fleet tick-gap '' false || fail "tick-gap: a silence of hours in the tick log raised no signal, or raised one in the digest"
  want="$(jq -cn --arg a "$(iso -90000)" --arg b "$(iso -40000)" --arg c "$(iso -39700)" --arg d "$(iso -32500)" --arg e "$(iso -31600)" --arg f "$(iso -1200)" \
    '[{start:$a,end:$b,seconds:50000},{start:$c,end:$d,seconds:7200},{start:$e,end:$f,seconds:30400}]')"
  [[ "$(jq -c .tick_gaps <<<"$picture")" == "$want" ]] || fail "tick-gap: the gaps that ended in the last day are wrong: $(jq -c .tick_gaps <<<"$picture")"
  # The same lines across two logs that overlap, the older by content written last.
  { lines 100000 90000 40000 39700 900 300 60; } >"$AUTOMETTA_HOME/log/tick-fixture.log"
  { lines 32500 32200 31600 1200 900 300; } >"$AUTOMETTA_HOME/log/tick-other.log"
  touch -t 202601010000 "$AUTOMETTA_HOME/log/tick-other.log"
  look tick-gap
  [[ "$(jq -c .tick_gaps <<<"$picture")" == "$want" ]] || fail "tick-gap: two overlapping logs do not give the gaps of their lines in time order: $(jq -c .tick_gaps <<<"$picture")"
  mkdir "$AUTOMETTA_HOME/log/tick-folder.log"
  look tick-gap
  [[ "$(jq -c .tick_gaps <<<"$picture")" == "$want" ]] || fail "tick-gap: a tick log that cannot be read changed the gaps in the others"
  setup tick-gap-none
  repo working '[{"id":"01-a","status":"pending"}]'
  lines 1500 900 300 60 >"$AUTOMETTA_HOME/log/tick-fixture.log"
  look tick-gap
  ! has fleet tick-gap || fail "tick-gap: ten minutes between lines was called a gap"
  [[ "$(jq -c .tick_gaps <<<"$picture")" == '[]' ]] || fail "tick-gap: a steady log has gaps"
  printf 'PASS tick-gap\n'
fi

if run_case skill; then
  section="$(awk '/^## /{on = ($0 == "## Reading the picture")} on' "$root/skills/watch-the-watchers/SKILL.md")"
  [[ -n "$section" ]] || fail "skill: the Reading the picture section is missing"
  for signal in stage-parked operator-hold chat-waiting-on-operator tick-gap; do
    line="$(grep -E "^\\| [^|]*\`$signal\`" <<<"$section" || true)"
    [[ "$(awk -F'|' 'NF >= 5 && $3 ~ /[a-z]/ && $4 ~ /[a-z]/' <<<"$line" | wc -l | tr -d ' ')" == 1 ]] \
      || fail "skill: the signal table has no single complete row for $signal"
  done
  line="$(grep '`chat-waiting-on-operator`' <<<"$section")"
  [[ "$line" == *ceiling* && "$line" == *operator* ]] || fail "skill: the chat-waiting-on-operator row does not say how the agreed ceilings bear on the question"
  printf 'PASS skill\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 367 fleet watch sees parked and waiting\n'
