#!/usr/bin/env bash
# Frozen contract for stage card 510. A card that names commands for a chat
# holds its verifier until a valid receipt stands for the candidate. The wait
# raises one escalation for each candidate and costs no attempt or failure.
#
# Each case is a disposable subscriber driven by the tick's own repo pass. The
# real chat-evidence verb writes the receipts and the fixer goes through the
# real spawn path with a stub op-fetch on PATH. The verifier is a stand-in; the
# quota, network and budget gates and the state branch are stood in for.
#
# Usage: verifier-waits-for-evidence-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/510-verifier-waits-for-evidence.md
die() { printf '%s\n' "$1" >&2; exit 1; }
unset AUTOMETTA_WORKER_SILENCE_SECONDS AUTOMETTA_SILENCE_KILL_SECONDS AUTOMETTA_DRAIN_FILE AUTOMETTA_REPAIR_SESSION AUTOMETTA_VERIFIER_PANEL
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export WAIT_SCRATCH="$scratch" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$HOME" "$scratch/bin" "$TMPDIR"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
head=90-head tail=91-tail
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
marker=AUTOMETTA-CONTRACT-
command='test -s head.txt; echo frame 5.2 ms'
field_line="- **Chat evidence:** criterion 1: $command"

# The stub fixer repairs the head's deliverable and returns a fixed envelope.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$WAIT_SCRATCH/pids"
dir="" previous=""
for a in "$@"; do [[ "$previous" == "-C" ]] && dir="$a"; previous="$a"; done
echo run >>"$WAIT_CASE/fixer-calls"
started="$(git -C "$dir" rev-parse HEAD)"
printf 'repaired\n' >>"$dir/head.txt"
printf 'tokens used\n2,000\n'
jq -n --arg w "$WAIT_WORKER" --arg c "$started" '{stage_id:"90-head",round:1,fixer_identity:$w,started_from:$c,status:"fixed",
  criteria:[{criterion:"1",red:{command:"cat head.txt",observed:"wrong"},defect_class:"stale output",swept:[],sweep_note:"one member",
    green:{command:"cat head.txt",observed:"right"}}]}' >"$WAIT_REPO/state/fixers/90-head.json"
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH" WAIT_WORKER="$sol"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { return 0; }
budget_gate_dispatch() { return 0; }
budget_ensure_window() { return 0; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }

verdict() { # <stage> <PASS|FAIL>
  jq -n --arg id "$1" --arg v "$2" --arg who "$opus" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    {stage_id:$id,verifier_identity:$who,verifier_invocation:"fixture",ran_at:$at,additional_findings:"",overall:$v,
     criteria:[{id:1,name:"the result",verdict:$v,evidence:"fixture finding"}
       + (if $v == "FAIL" then {failure_class:"implementation",defect_class:"fixture defect",breaks:"criterion 1"} else {} end)]}' \
    >"$repo/state/verifiers/$1.json"
}
# The stand-in verifier returns the case's next verdict, PASS once they run out.
spawn_verifier_for_stage() {
  local id result; id="$(state_json "$yaml" | jq -r .current_stage)"
  echo "$id" >>"$WAIT_CASE/verifier-calls"
  result="$(sed -n "$(grep -c . "$WAIT_CASE/verifier-calls")p" "$WAIT_CASE/verdicts" 2>/dev/null)" || result=""
  verdict "$id" "${result:-PASS}"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$id"
}
field() { state_json "$yaml" | jq -r --arg id "$1" ".stages[] | select(.id == \$id) | $2"; }
edit() { state_apply_json "$yaml" "$@"; }
calls() { cat "$WAIT_CASE/$1-calls" 2>/dev/null | grep -c . || true; }
budget() { jq -r "$1" "$repo/state/budget.json"; }

make_card() { # <stage> <file> [metadata line] [trailing text]
  local card="$repo/stage-cards/$1.md"
  printf '# %sBEGIN card=stage-cards/%s.md\ntest -s %s\n# %sEND\n' "$marker" "$1" "$2" "$marker" >"$repo/check-$1.sh"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** %s\n' "${1%%-*}" "$sol" "$opus"
    [[ -z "${3:-}" ]] || printf '%s\n' "$3"
    printf -- '- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n- **Path claims:** %s\n\n## Deliverables\n\n1. `%s`\n\n## Acceptance criteria\n\n1. Show the result.\n\n' "$2" "$2"
    printf '## Contract test\n\n- **Test file:** `check-%s.sh`\n- **Assertions digest:** `%s`\n\n' "$1" "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check-$1.sh")"
    printf '## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n- **Spend basis:** 1M cache-inclusive tokens\n%s' "${4:-}"
  } >"$card"
}
# The head's worker has returned and the tail is queued behind it.
fixture() { # <case> [metadata line] [trailing text]
  WAIT_CASE="$scratch/$1" repo="$scratch/$1/repo"
  yaml="$repo/state/state.yaml"
  export WAIT_CASE WAIT_REPO="$repo" AUTOMETTA_ESCALATIONS="$WAIT_CASE/escalations"
  mkdir -p "$repo"/{stage-cards,state/{verifiers,envelopes,logs,fixers,uat/$head}} "$AUTOMETTA_ESCALATIONS"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  printf '/state\n' >"$repo/.gitignore"
  make_card "$head" head.txt "${2-$field_line}" "${3:-}"
  make_card "$tail" tail.txt
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$head" dev "$repo/stage-cards/$head.md" >/dev/null || die "setup: no run worktree"
  work="$(worktree_path_for_stage "$repo" "$head")"
  printf 'first draft\n' >"$work/head.txt"
  jq -n --arg id "$head" '{stage_id:$id,status:"pass",deliverables:["head.txt"],notes:"fixture"}' >"$repo/state/envelopes/$head.json"
  jq -n --arg head "$head" --arg tail "$tail" --arg base "$base" --arg w "$sol" --arg v "$opus" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    def row($id): {id:$id,run_id:"run-20261231-120000",worker:$w,verifier:$v,status:"pending",base_branch:"dev"};
    {version:1,current_stage:$head,stages:[
      row($head) + {status:"in_progress",dispatch_base_tip:$base,started_at:$now,worker_pid:99999999}, row($tail)]}' >"$yaml"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:2000000000,tokens_spent:0,clock_tick_cap:1000,
    clock_ticks_used:0,wall_clock_cap_seconds:600000,wall_clock_elapsed_seconds:0,consecutive_failures:0,
    consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
}
alone() { edit '.stages |= map(select(.id == $id))' --arg id "$head"; }
fire() {
  local n p rc
  for ((n = 0; n < ${1:-1}; n++)); do
    set +e
    ( set -e; _process_repo_locked "$repo" "" ) >>"$WAIT_CASE/tick.log" 2>&1
    rc=$?
    set -e
    (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$WAIT_CASE/tick.log")"
    escalations_scan "$repo" >>"$WAIT_CASE/tick.log" 2>&1 || die "the escalation scan failed"
    p="$(field "$head" '.fixer_pid // empty')"
    if [[ -n "$p" ]]; then
      for _ in $(seq 1 150); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    fi
  done
}
record() { # [exit wanted]
  local rc=0
  "$root/bin/autometta" chat-evidence run "$repo" "$head" >"$WAIT_CASE/record.log" 2>&1 || rc=$?
  (( rc == ${1:-0} )) || die "setup: chat-evidence run exited $rc: $(tail -n 1 "$WAIT_CASE/record.log")"
}
asked() { # <pending> <processed>: how many evidence escalations stand in each
  local folder want=("$1" "$2") n=0 found
  for folder in pending processed; do
    found="$(grep -lx 'kind: "evidence-wanted"' "$AUTOMETTA_ESCALATIONS/$folder"/*.md 2>/dev/null | grep -c . || true)"
    [[ "$found" == "${want[n]}" ]] || die "${3:-}: $found evidence escalations $folder, not ${want[n]}"
    n=$((n + 1))
  done
}
waiting() { # <when>
  [[ "$(field "$head" '[.status, (.verifier_attempts // 0), (.verifier_started_at // "none"), (.verifier_pid // "none")] | join(" ")')" == "in_progress 0 none none" ]] ||
    die "$1: the stage does not wait with no attempt used: $(field "$head" '[.status, .verifier_attempts, .verifier_started_at]|tostring')"
  [[ "$(field "$head" '.evidence_wait | type')" == object ]] || die "$1: the stage does not record its wait"
}
released() { # <when> <verifier calls>
  [[ "$(calls verifier)" == "$2" ]] || die "$1: $(calls verifier) verifiers started, not $2"
  [[ "$(field "$head" '.evidence_wait // "none"')" == none ]] || die "$1: the wait is still recorded"
}

case_waits() {
  local before pending
  fixture waits
  fire
  waiting "after the worker passed"
  asked 1 0 "after one fire"
  pending="$(echo "$AUTOMETTA_ESCALATIONS"/pending/*evidence-wanted.md)"
  grep -Fq "chat-evidence run" "$pending" && grep -Fq "$command" "$pending" && grep -Fxq "stage: \"$head\"" "$pending" ||
    die "the escalation does not give the stage, the verb and the command"
  grep -Fq "$("$root/bin/autometta" chat-evidence check "$repo" "$head" 2>/dev/null | jq -r .reason)" "$pending" || die "the escalation does not give the reason"
  field "$head" . | jq -e --arg id "$(basename "$pending" .md)" \
    --arg tree "$("$root/bin/autometta" chat-evidence check "$repo" "$head" 2>/dev/null | jq -r .candidate_tree)" '
      .started_at as $started | .evidence_wait | .worker_started_at == $started and .candidate_tree == $tree
        and .escalation == $id and (.since | test("^[0-9-]{10}T[0-9:]{8}Z$"))' >/dev/null ||
    die "the wait does not record the attempt, candidate, time and escalation: $(field "$head" '.evidence_wait | tojson')"
  [[ "$(state_json "$yaml" | jq -r .current_stage)" == "$head" && "$(field "$tail" .status)" == pending ]] || die "the queue behind the wait moved"
  before="$(state_json "$yaml" | jq -S 'del(.last_tick_at, .tick_count)')"
  local ticks; ticks="$(budget .clock_ticks_used)"
  local n seen
  for n in 2 3 4; do
    seen="$(grep -c '' "$WAIT_CASE/tick.log")"
    fire
    [[ "$(tail -n "+$((seen + 1))" "$WAIT_CASE/tick.log" | grep -F "$head" | grep -ic evidence)" == 1 ]] ||
      die "fire $n does not leave one log line about the stage's evidence: $(tail -n "+$((seen + 1))" "$WAIT_CASE/tick.log")"
  done
  [[ "$(state_json "$yaml" | jq -S 'del(.last_tick_at, .tick_count)')" == "$before" ]] || die "a repeated fire changed the queue"
  asked 1 0 "after four fires"
  [[ "$(budget .clock_ticks_used)" == "$ticks" ]] || die "waiting used clock ticks: $(budget .clock_ticks_used), from $ticks"
  [[ "$(budget '[.consecutive_failures, .halted] | join(" ")')" == "0 false" ]] || die "waiting counted a failure or halted the repo"
  escalations_main ack "$(basename "$pending" .md)" "seen" || die "setup: could not acknowledge"
  fire 2
  asked 0 1 "acknowledged with no receipt"
  waiting "acknowledged with no receipt"
  [[ "$(calls verifier)" == 0 ]] || die "a verifier started without a receipt"
  before="$(cat "$AUTOMETTA_ESCALATIONS"/processed/*evidence-wanted.md)"
  record
  fire
  released "a receipt after a chat's own acknowledgement" 1
  [[ "$(cat "$AUTOMETTA_ESCALATIONS"/processed/*evidence-wanted.md)" == "$before" ]] || die "settling rewrote what a chat had acknowledged"
}
case_released() {
  local kept
  fixture released
  fire
  waiting "before the receipt"
  record
  fire
  released "with a receipt" 1
  [[ "$(field "$head" .verifier_attempts)" == 1 ]] || die "the dispatch did not use one attempt"
  asked 0 1 "with a receipt"
  kept="$(sed -n '/^acked: /,$p' "$AUTOMETTA_ESCALATIONS"/processed/*evidence-wanted.md)"
  [[ "$kept" == *"chat-evidence/1/receipt.json"* ]] || die "the settled escalation does not name the receipt"
}
# Each answer that is not valid holds the verifier. A field taken off the card
# lets it go.
case_answers() {
  local kind receipt
  for kind in partial altered unreadable removed; do
    fixture "answer_$kind"
    record
    receipt="$repo/state/uat/$head/chat-evidence/1/receipt.json"
    case "$kind" in
      partial) make_card "$head" head.txt "$field_line; true" ;;
      altered) printf '{}\n' >"$receipt" ;;
      unreadable|removed) rm -r "${receipt%/*}" ;;
    esac
    if [[ "$kind" == unreadable ]]; then
      # The verb cannot answer: the envelope and tree stand, but Git cannot read the candidate.
      mv "$(git -C "$work" rev-parse --path-format=absolute --git-path HEAD)" "$WAIT_CASE/HEAD"
    fi
    fire 2
    waiting "$kind"
    [[ "$kind" != unreadable || "$(field "$head" '.evidence_wait.candidate_tree | tojson')" == '""' ]] ||
      die "an answer that names no candidate leaves candidate_tree $(field "$head" '.evidence_wait.candidate_tree | tojson')"
    [[ "$(calls verifier)" == 0 ]] || die "$kind: a verifier started"
    asked 1 0 "$kind"
  done
  make_card "$head" head.txt
  fire
  released "the field was removed from the card" 1
  asked 0 1 "the field was removed from the card"
}
# A recorded miss is evidence: the verifier judges it. A receipt that stands
# before the tick looks raises nothing.
case_miss_and_early() {
  fixture miss "- **Chat evidence:** criterion 1: echo 9.1 ms; exit 4"
  record 1
  fire
  released "a receipt before the first fire" 1
  asked 0 0 "a receipt before the first fire"
}
# The candidate moves under the wait, then a fix round moves it again.
case_new_candidate() {
  fixture new_candidate
  alone
  printf 'FAIL\nPASS\n' >"$WAIT_CASE/verdicts"
  fire
  printf 'second draft\n' >"$work/head.txt"
  fire 2
  waiting "the candidate changed during the wait"
  asked 1 1 "the candidate changed during the wait"
  record
  fire
  released "the first verdict" 1
  fire 4
  [[ "$(calls fixer)" == 1 ]] || die "setup: $(calls fixer) fixer rounds, not 1"
  [[ "$(calls verifier)" == 1 ]] || die "the repaired candidate went to a verifier on the old receipt"
  asked 1 2 "after a fix round"
  [[ "$(field "$head" '[.status, .fix_loop.state] | join(" ")')" == "in_progress open" ]] || die "the fix loop did not wait: $(field "$head" '[.status, .fix_loop.state]|tostring')"
  record
  fire
  [[ "$(calls verifier)" == 2 ]] || die "the repaired candidate was not verified on its own receipt"
  asked 0 3 "after the second receipt"
  fire 2
  [[ "$(field "$head" .status)" == completed ]] || die "the stage did not land: $(field "$head" .status)"
  [[ "$(budget .consecutive_failures)" == 0 ]] || die "the waits counted a failure"
}
# The attempt ends by another route. The hold keeps the tick from starting it again.
case_attempt_ends() {
  local route
  for route in requeued superseded failed restarted; do
    fixture "ends_$route"
    fire
    waiting "$route: before"
    budget_set_hold "$repo" held '' "$(date -u +%FT%TZ)"
    case "$route" in
      requeued) "$root/scripts/requeue-stage.sh" --discard "$repo" "$head" >"$WAIT_CASE/requeue.log" 2>&1 || die "setup: requeue refused: $(tail -n 2 "$WAIT_CASE/requeue.log")" ;;
      superseded|failed) edit '(.stages[] | select(.id == $id)).status = $to | .current_stage = null' --arg id "$head" --arg to "$route" ;;
      restarted)
        rm "$repo/state/envelopes/$head.json"
        sleep 600 &
        echo "$!" >>"$scratch/pids"
        edit '(.stages[] | select(.id == $id)) |= (.started_at = $at | .worker_pid = $pid)' --arg id "$head" --argjson pid "$!" \
          --arg at "$(date -u -r $(( $(date +%s) + 1 )) +%Y-%m-%dT%H:%M:%SZ)" ;;
    esac
    fire
    asked 0 1 "$route"
    released "$route" 0
  done
}
# A reassessment waits like a first dispatch, and goes ahead at once on a
# receipt that is still valid for its candidate.
case_reassessment() {
  local kind
  for kind in with without; do
    fixture "reassessment_$kind"
    alone
    [[ "$kind" == without ]] || record
    git -C "$work" add head.txt
    git -C "$work" commit -qm preserved
    git -C "$repo" branch "wip/$head-attempt-1" "$(git -C "$work" rev-parse HEAD)"
    verdict "$head" FAIL
    edit '(.stages[] | select(.id == $id)) |= (.status = "in_progress" | .worker_pid = null | .verifier_attempts = 1
        | .wip_commit = $tip | .wip_branch = ("wip/" + $id + "-attempt-1"))' --arg id "$head" --arg tip "$(git -C "$work" rev-parse HEAD)"
    edit '(.stages[] | select(.id == $id)) |= (.status = "verifier_failed" | .verifier_started_at = $at
        | .verifier_artefact = ("state/verifiers/" + $id + ".json")) | .current_stage = null' --arg id "$head" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    mkdir -p "$repo/state/uat/$head"
    printf 'The host was busy.\n' >"$repo/state/uat/$head/note.md"
    "$root/bin/autometta" phat-controller recovery-plan "$repo" "$head" 2>"$WAIT_CASE/plan.log" |
      jq --arg e "state/uat/$head/note.md" '. + {route:"evidence",diagnosis:"The host was busy",evidence:$e}' >"$WAIT_CASE/decision.json"
    "$root/bin/autometta" phat-controller reassess "$repo" "$head" "$WAIT_CASE/decision.json" >"$WAIT_CASE/reassess.log" 2>&1 ||
      die "setup: reassess refused: $(tail -n 2 "$WAIT_CASE/reassess.log")"
    if [[ "$kind" == without ]]; then
      budget_set_hold "$repo" held '' "$(date -u +%FT%TZ)"
      fire
      asked 0 0 "a reassessment the operator's hold has stopped"
      jq 'del(.operator_hold)' "$repo/state/budget.json" >"$WAIT_CASE/budget" && mv "$WAIT_CASE/budget" "$repo/state/budget.json"
    fi
    fire
    if [[ "$kind" == with ]]; then
      released "a reassessment with a receipt" 1
      asked 0 0 "a reassessment with a receipt"
    else
      [[ "$(calls verifier)" == 0 && "$(field "$head" '[.status, .verifier_attempts, (.reassessment.candidate | type)] | join(" ")')" == "in_progress 1 string" ]] ||
        die "a reassessment without a receipt did not wait intact"
      asked 1 0 "a reassessment without a receipt"
      record
      fire
      released "a reassessment once recorded" 1
    fi
  done
}
# A tail already at work carries on, one still on its head's snapshot is not
# asked for evidence, and an eligible one is not started during the wait.
case_tail() {
  local worker
  fixture tail
  sleep 600 &
  worker=$!
  echo "$worker" >>"$scratch/pids"
  edit '.pipeline_pair = {head:$head,tail:$tail,base_tip:$base,phase:"workers-overlapped",rebase_required:false}
    | (.stages[] | select(.id == $tail)) |= (.status = "in_progress" | .lands_after = $head | .dispatch_base_tip = $base | .started_at = $now | .worker_pid = $pid)' \
    --arg head "$head" --arg tail "$tail" --arg base "$base" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson pid "$worker"
  fire 2
  waiting "with a tail at work"
  asked 1 0 "with a tail at work"
  kill -0 "$worker" 2>/dev/null && [[ "$(field "$tail" '[.status, .worker_pid] | join(" ")')" == "in_progress $worker" ]] || die "the tail's worker was disturbed"
  [[ "$(state_json "$yaml" | jq -r .pipeline_pair.head)" == "$head" ]] || die "the pair was dissolved"

  fixture tail_eligible
  spawn_worker_for_stage() { echo started >>"$WAIT_CASE/worker-calls"; }
  edit '(.stages[] | select(.id == $head)).path_claims = ["head.txt"] | (.stages[] | select(.id == $tail)).path_claims = ["tail.txt"]' --arg head "$head" --arg tail "$tail"
  fire 2
  waiting "with an eligible tail"
  [[ "$(calls worker)" == 0 && "$(field "$tail" .status)" == pending ]] || die "a tail was started behind the wait"

  fixture tail_snapshot
  edit '(.stages[] | select(.id == $head)) |= (.stacked = {head:$tail,cut_commit:$base,cut_tree:$tree})
    | (.stages[] | select(.id == $tail)).status = "in_progress"' \
    --arg head "$head" --arg tail "$tail" --arg base "$base" --arg tree "$(git -C "$repo" rev-parse "$base^{tree}")"
  fire 2
  asked 0 0 "a dependant still on its head's snapshot"
  [[ "$(calls verifier)" == 0 ]] || die "a snapshot went to a verifier"
}
# A hold stops starts. A stage in flight waits, asks and is verified under it.
case_hold() {
  fixture hold
  budget_set_hold "$repo" held '' "$(date -u +%FT%TZ)"
  fire
  waiting "under a hold"
  asked 1 0 "under a hold"
  record
  fire
  released "under a hold" 1
  [[ "$(field "$tail" .status)" == pending ]] || die "the hold let the next card start"
  # A start the battery gate refuses is not yet asked for evidence.
  fixture battery "$field_line"$'\n- **Requires GUI:** true'
  pmset() { if [[ "${2:-}" == batt ]]; then echo "Now drawing from 'Battery Power'"; else echo " sleep 1"; fi; }
  fire
  asked 0 0 "a stage the battery gate holds"
  [[ "$(calls verifier)" == 0 ]] || die "setup: the battery gate did not hold"
}
# Two days of waiting is not a stall, a silent agent or a finished run.
case_not_a_stall() {
  local picture kinds
  rm -rf "$AUTOMETTA_HOME/lifecycle-events"
  fixture not_a_stall
  edit '(.stages[] | select(.id == $id)).started_at = $at' --arg id "$head" --arg at "$(date -u -r $(( $(date +%s) - 172800 )) +%Y-%m-%dT%H:%M:%SZ)"
  fire 2
  waiting "two days on"
  "$root/scripts/heartbeat.sh" "$repo" >"$WAIT_CASE/heartbeat.log" 2>&1 || die "the heartbeat failed: $(tail -n 1 "$WAIT_CASE/heartbeat.log")"
  waiting "after a heartbeat"
  [[ "$(jq -r '[.. | objects | select(has("flags")) | .flags[]?] | length' "$repo/state/heartbeat.json")" == 0 ]] || die "the heartbeat flags the wait: $(cat "$repo/state/heartbeat.json")"
  # Only what this wait decides: other signals are other cards' business.
  mkdir -p "$AUTOMETTA_HOME/subscribers"
  printf 'repo_path: "%s"\nweight: 100\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/fixture.yaml"
  printf '{}\n' >"$WAIT_CASE/quota.json"
  picture="$(FLEET_WATCH_ESCALATION_WAIT_SECONDS=0 "$root/scripts/fleet-watch.sh" --json --quota-json "$WAIT_CASE/quota.json" 2>"$WAIT_CASE/picture.log")" ||
    die "the fleet picture could not be read: $(tail -n 1 "$WAIT_CASE/picture.log")"
  jq -e '[.signals[] | select(.scope == "fixture" and .watch) | .signal] | index("escalation-waiting") != null
    and (map(select(test("halted|repair|failure"))) == [])' <<<"$picture" >/dev/null ||
    die "the fleet picture does not show a waiting escalation, or shows a fault: $(jq -c '[.signals[] | select(.watch) | .signal]' <<<"$picture")"
  jq -e '.repos[] | select(.name == "fixture") | .blocked == 0 and .halted == null' <<<"$picture" >/dev/null || die "the fleet picture counts the wait as blocked or halted"
  rm "$AUTOMETTA_HOME/subscribers/fixture.yaml"
  kinds="$(jq -r .kind "$AUTOMETTA_HOME"/lifecycle-events/*.json 2>/dev/null)" || kinds=""
  ! grep -Eq 'finished|blocked' <<<"$kinds" || die "the wait published a finished or blocked notice: $kinds"
}
# An idle chat can be woken once for each candidate, and not after the receipt.
case_wakes_a_chat() {
  local event first
  wake_notices() { grep -l '"wake_action": true' "$AUTOMETTA_HOME"/lifecycle-events/*.json 2>/dev/null || true; }
  fixture wakes
  rm -rf "$AUTOMETTA_HOME/lifecycle-events"
  fire 3
  event="$(wake_notices)"
  [[ "$(grep -c . <<<"$event")" == 1 && -n "$event" ]] || die "the wait published $(grep -c . <<<"$event" || true) wake notices, not 1"
  open_decision() {
    python3 -B - "$root/scripts/lib" "$event" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
import wakeups
record = json.load(open(sys.argv[2]))
print(record["stage"], record["kind"] in wakeups.KINDS and wakeups.action_candidate(record), wakeups.decision_episode(record, {})[0])
PY
  }
  [[ "$(open_decision)" == "$head True open" ]] || die "the notice is not an open decision for this stage: $(open_decision)"
  first="$event"
  printf 'second draft\n' >"$work/head.txt"
  fire 2
  [[ "$(open_decision)" == "$head True resolved" ]] || die "the notice for the earlier candidate still asks: $(open_decision)"
  event="$(wake_notices | grep -vxF "$first" || true)"
  [[ -n "$event" && "$(grep -c . <<<"$event")" == 1 && "$(open_decision)" == "$head True open" ]] || die "the new candidate did not publish one notice of its own"
  record
  fire
  [[ "$(open_decision)" == "$head True resolved" ]] || die "the notice still asks once the receipt stands: $(open_decision)"
}
# What cannot be read holds the verifier, and an escalation that cannot be
# written is tried again.
case_fails_closed() {
  local row counters
  fixture malformed "- **Chat evidence:** criterion one: true"
  fire 3
  waiting "a malformed field"
  asked 1 0 "a malformed field"
  grep -Fq "criterion one: true" "$AUTOMETTA_ESCALATIONS"/pending/*evidence-wanted.md || die "the escalation does not show the malformed line"

  fixture unwritable
  rm -rf "$AUTOMETTA_ESCALATIONS"
  : >"$AUTOMETTA_ESCALATIONS"
  # The fire that collects the worker clears its PID.
  row="$(field "$head" 'del(.worker_pid) | tojson')"
  counters="$(budget '[.tokens_spent, .consecutive_failures, .halted] | tojson')"
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$WAIT_CASE/tick.log" 2>&1
  set -e
  [[ "$(calls verifier)" == 0 ]] || die "a verifier started because the escalation could not be written"
  [[ "$(field "$head" 'del(.worker_pid) | tojson')" == "$row" ]] ||
    die "an escalation that could not be written changed the stage: $(field "$head" 'del(.worker_pid) | tojson'), from $row"
  [[ "$(budget '[.tokens_spent, .consecutive_failures, .halted] | tojson')" == "$counters" ]] || die "an escalation that could not be written moved a counter"
  rm "$AUTOMETTA_ESCALATIONS"
  fire
  waiting "once the folder is back"
  asked 1 0 "once the folder is back"
}
# A card without the field, one that only mentions it included.
case_unchanged_without_the_field() {
  local text
  for text in '' $'\n## Family-specific notes\n\nNo Chat evidence is declared here.\n'; do
    fixture "plain${#text}" "" "$text"
    fire
    [[ "$(calls verifier)" == 1 && "$(field "$head" .verifier_attempts)" == 1 ]] || die "an ordinary card was not verified on the first fire"
    [[ "$(field "$head" 'has("evidence_wait")')" == false ]] || die "an ordinary card records a wait"
    [[ -z "$(ls "$AUTOMETTA_ESCALATIONS/pending" 2>/dev/null)" ]] || die "an ordinary card raised an escalation"
  done
}
case_lint() {
  local name value want got found reason
  fixture lint
  while IFS='|' read -r want name value; do
    make_card "$head" head.txt "$value"
    found="$("$root/scripts/card-lint.sh" "$repo/stage-cards/$head.md" 2>&1 | grep 'chat-evidence:' || true)"
    got="$(grep -c . <<<"$found" || true)"
    [[ "$got" == "$want" ]] || die "$name: $got chat-evidence findings, not $want"
    [[ "$name" == malformed* ]] || continue
    # The verb gives the parser's own words for the same card.
    reason="$("$root/bin/autometta" chat-evidence check "$repo" "$head" 2>/dev/null | jq -r 'select(.status == "malformed") | .reason')" || true
    [[ -n "$reason" ]] || die "setup: $name: the verb does not call the field malformed"
    [[ "$found" == *"$reason"* ]] || die "$name: the finding does not carry the parser's reason, $reason: $found"
  done <<ROWS
0|no field|
0|one criterion|- **Chat evidence:** criterion 1: true
1|malformed, no command|- **Chat evidence:** criterion 1:
1|malformed, no criterion|- **Chat evidence:** true
1|malformed, a criterion twice|- **Chat evidence:** criteria 1, 1: true
1|a criterion the card lacks|- **Chat evidence:** criteria 1, 7: true
2|two criteria the card lacks|- **Chat evidence:** criteria 7, 8: true
0|commented out|<!-- - **Chat evidence:** true -->
ROWS
  make_card "$head" head.txt "" "$(printf '```text\n- **Chat evidence:** nothing\n```')"
  [[ "$("$root/scripts/card-lint.sh" "$repo/stage-cards/$head.md" 2>&1)" != *chat-evidence:* ]] || die "a fenced example is linted as a declaration"
}
case_documented() {
  local place
  fixture documented
  fire
  jq -e --argjson wait "$(field "$head" '.evidence_wait | tojson')" '.properties.stages.items.properties.evidence_wait as $s
    | $s.additionalProperties == false and (($wait | keys) - ($s.properties | keys) == []) and (($s.required // []) - ($wait | keys) == [])' \
    "$root/schemas/state.yaml.json" >/dev/null || die "schemas/state.yaml.json does not describe the recorded wait"
  python3 - "$root/templates/stage-card.md" <<'PY' || die "templates/stage-card.md does not offer the field as an optional commented line"
import re, sys
text = open(sys.argv[1]).read()
comments = re.findall(r"<!--.*?-->", text, re.S)
assert any("- **Chat evidence:** criterion" in c for c in comments)
assert "- **Chat evidence:**" not in re.sub(r"<!--.*?-->", "", text, flags=re.S)
PY
  for place in docs/tick-loop.md docs/chat-evidence.md skills/autometta-escalations/SKILL.md; do
    grep -Fq 'evidence-wanted' "$root/$place" || die "$place does not name the escalation"
  done
}

all=(waits released answers miss_and_early new_candidate attempt_ends reassessment tail hold not_a_stall wakes_a_chat fails_closed unchanged_without_the_field lint documented)
(( $# )) && all=("$@")
status=0
for name in "${all[@]}"; do
  declare -F "case_$name" >/dev/null || die "unknown case: $name"
  # Not in a condition: errexit must stay live inside a fire.
  set +e
  ( set -e; "case_$name" ) 2>"$scratch/$name.err"
  rc=$?
  set -e
  if (( rc == 0 )); then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL: 510-verifier-waits-for-evidence: %s: %s\n' "$name" "$(tail -n 1 "$scratch/$name.err")" >&2
    status=1
  fi
done
(( status == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: 510-verifier-waits-for-evidence\n'
