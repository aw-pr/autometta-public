#!/usr/bin/env bash
# Frozen contract for stage card 441. A chat whose repair is ready while another
# stage owns the repo can leave one reassessment waiting. The tick arms it at
# the next idle fire with every check repeated, or drops it and says why.
#
# Requests go through the real controller verbs. Fires are the tick's own
# (_process_repo_locked) over a throwaway subscriber with a real preserved
# commit and run worktree. The agents, the provider-window and network gates and
# the state-branch snapshot are stood in for.
#
# Usage: reassessment-waits-for-idle-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local pid
  while IFS= read -r pid; do
    [[ -n "$pid" ]] && kill "$pid" 2>/dev/null || true
  done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 441-reassessment-waits-for-idle: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/441-reassessment-waits-for-idle.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AUTOMETTA_REPAIR_SESSION=alice
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$HOME"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }

stage=01-ready
other=02-busy
next=03-next
marker=AUTOMETTA-CONTRACT-
g() { git -C "$repo" "$@"; }
s() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }
later() { python3 -c 'import datetime,sys; print((datetime.datetime.now(datetime.timezone.utc)+datetime.timedelta(seconds=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"; }
started() { grep -Fxq -- "$1" "$marks/$2-starts"; }

agent() {
  local id="$1" role="$2" pid
  printf '%s\n' "$id" >>"$marks/$role-starts"
  sleep 7193 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  state_apply_json "$state" "(.stages[] | select(.id == \$id)).${role}_pid = \$pid" --arg id "$id" --argjson pid "$pid"
}
spawn_worker_for_stage() { agent "$(basename "$1" .md)" worker; }
spawn_verifier_for_stage() {
  local id
  id="$(basename "$1" .md)"
  agent "$id" verifier
  state_apply_json "$state" '(.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' --arg id "$id"
}

write_card() {
  local id="$1" worker="$2" verifier="$3" file="$4" test="${5:-}"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n' "$id"
    printf -- '- **Worker:** %s Fixture <worker-fixture@local>\n- **Verifier:** %s Fixture <verifier-fixture@local>\n' "$worker" "$verifier"
    printf -- '- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n- **Path claims:** %s\n' "$file"
    printf '\n## Deliverables\n\n1. `%s`\n\n## Acceptance criteria\n\n1. Show the result.\n\n' "$file"
    [[ -z "$test" ]] || printf '## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n' "$test"
    printf '## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n- **Spend basis:** 1M tokens for one attempt\n'
  } >"$repo/stage-cards/$id.md"
}

# 01-ready failed verification and its preserved commit stands in its run
# worktree. 02-busy owns the repo with a live worker. 03-next is queued.
new_repo() {
  local id base wip digest
  repo="$scratch/$1"
  state="$repo/state/state.yaml"
  marks="$scratch/marks-$1"
  tick_log="$scratch/$1.tick.log"
  form="$scratch/$1.decision.json"
  out="$scratch/$1.out"
  export AUTOMETTA_ESCALATIONS="$scratch/escalations-$1"
  mkdir -p "$repo/stage-cards" "$marks" "$AUTOMETTA_ESCALATIONS"
  : >"$marks/worker-starts"
  : >"$marks/verifier-starts"
  git -C "$repo" init -q -b dev
  g config user.name Fixture
  g config user.email fixture@local
  g config commit.gpgsign false
  printf '%s\n' '/state' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ -s ready.txt ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  digest="$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")"
  write_card "$stage" Codex Claude ready.txt "$digest"
  write_card "$other" Codex Claude busy.txt
  write_card "$next" Claude Codex next.txt
  g add -A
  g commit -qm seed
  base="$(g rev-parse HEAD)"
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/uat/$stage"
  for id in "$stage" "$other"; do ensure_run_worktree "$repo" "$id" dev "$repo/stage-cards/$id.md" >/dev/null; done
  work="$(worktree_path_for_stage "$repo" "$stage")"
  printf 'ready\n' >"$work/ready.txt"
  git -C "$work" add ready.txt
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  g branch "wip/$stage-attempt-1" "$wip"
  jq -n --arg id "$stage" --arg other "$other" --arg next "$next" --arg base "$base" --arg wip "$wip" --arg now "$(later 0)" '
    {version:1,current_stage:$other,last_tick_at:$now,tick_count:0,clock_tick_budget_remaining:100,stages:[
      {id:$id,run_id:"run-20260101-000000",status:"verifier_failed",worker:"Codex Fixture <worker-fixture@local>",verifier:"Claude Fixture <verifier-fixture@local>",
        base_branch:"dev",dispatch_base_tip:$base,started_at:"2026-01-01T00:00:00Z",blocked_at:"2026-01-01T00:02:00Z",verifier_started_at:"2026-01-01T00:01:00Z",
        verifier_attempts:1,wip_commit:$wip,wip_branch:("wip/" + $id + "-attempt-1"),verifier_artefact:("state/verifiers/" + $id + ".json")},
      {id:$other,run_id:"run-20260101-000000",status:"in_progress",worker:"Codex Fixture <worker-fixture@local>",verifier:"Claude Fixture <verifier-fixture@local>",
        base_branch:"dev",dispatch_base_tip:$base,started_at:$now,verifier_attempts:0,path_claims:["busy.txt"]},
      {id:$next,run_id:"run-20260101-000000",status:"pending",worker:"Claude Fixture <worker-fixture@local>",verifier:"Codex Fixture <verifier-fixture@local>",path_claims:["next.txt"]}]}' >"$state"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["ready.txt"],notes:"fixture"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"fixture",failure_class:"environment",defect_class:"fixture",breaks:"criterion 1"}]}' >"$repo/state/verifiers/$stage.json"
  printf '%s\n' '{"total_tokens":100}' '{"total_tokens":100}' '{"total_tokens":100}' >"$repo/state/cost-log.jsonl"
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,token_cap_total:100000000,tokens_spent:0,clock_tick_cap:1000,clock_ticks_used:0,
    consecutive_failure_cap:3,consecutive_failures:0,wall_clock_cap_seconds:100000,wall_clock_elapsed_seconds:0,halted:false}' >"$repo/state/budget.json"
  printf 'the environment is repaired\n' >"$repo/state/uat/$stage/index.md"
  agent "$other" worker
}
controller() { ( main "$@" ) >"$out" 2>&1; }
plan() {
  controller recovery-plan "$repo" "$stage" || die "setup: no recovery plan: $(tail -n 1 "$out")"
  ( main recovery-plan "$repo" "$stage" ) 2>/dev/null |
    jq --arg before "$1" --arg evidence "state/uat/$stage/index.md" '.route = "evidence" | .diagnosis = "the first diagnosis" | .evidence = $evidence | .dispatch_before = (if $before == "" then null else $before end)' >"$form"
}
claim() { controller repair-activity "$repo" "$stage" claim "$form" 'Alice chat' || die "setup: the repair was not claimed: $(tail -n 1 "$out")"; }
ask() { controller reassess "$repo" "$stage" "$form" --when-idle; }
waiting_repo() {
  new_repo "$1"
  plan "$(later "${2:-7200}")"
  claim
  ask || die "a ready repair could not be left waiting: $(tail -n 1 "$out")"
}
tick() { ( set -e; _process_repo_locked "$repo" "" ) >>"$tick_log" 2>&1 || true; }
# The other stage ends without this test caring how: the repo is idle again.
other_ends() {
  kill "$(s "$other" .worker_pid)" 2>/dev/null || true
  state_apply_json "$state" '(.stages[] | select(.id == $id)) |= (.status = "superseded" | .worker_pid = null) | .current_stage = null' --arg id "$other"
}
armed() { [[ "$(s "$stage" .status)" == in_progress && "$(s "$stage" .reassessment.candidate)" == "$(g rev-parse "wip/$stage-attempt-1")" ]]; }
untouched() { [[ "$(s "$stage" .status)" == verifier_failed && "$(s "$stage" .verifier_attempts)" == 1 && -z "$(s "$stage" .reassessment)" ]]; }
runs_to_verifier() {
  local i
  for i in 1 2 3; do
    if started "$stage" verifier; then break; fi
    tick
  done
  [[ "$(grep -cx "$stage" "$marks/verifier-starts")" == 1 && "$(s "$stage" .verifier_attempts)" == 2 ]] ||
    die "$1: the waiting repair did not reach one fresh verifier: $(s "$stage" .status), $(tail -n 1 "$tick_log")"
  ! started "$next" worker || die "$1: a queued card started before the waiting repair"
}

case_waits() {
  local before
  new_repo waits
  plan "$(later 7200)"
  claim
  ! controller reassess "$repo" "$stage" "$form" || die "a plain reassess was accepted while another stage runs"
  before="$(cksum <"$state")"
  ask || die "a ready repair could not be left waiting: $(tail -n 1 "$out")"
  [[ "$(cksum <"$state")" == "$before" && -s "$repo/state/verifiers/$stage.json" ]] || die "leaving a repair to wait changed the stage"
  tick
  untouched && ! started "$stage" verifier || die "the repair was armed while another stage ran"
  # A landing looks for the next card while a pipeline tail may still run.
  ( dispatch_pending_stage_if_available "$repo" "$state" "" ) >>"$tick_log" 2>&1 || true
  untouched || die "the repair was armed from the landing path while another stage ran"
  # The request holds its own copy of the decision.
  jq '.diagnosis = "a later diagnosis"' "$form" >"$form.next" && mv "$form.next" "$form"
  other_ends
  runs_to_verifier "after the other stage ended"
  [[ "$(jq -r .diagnosis "$repo/$(s "$stage" .reassessment.archive)/decision.json")" == 'the first diagnosis' ]] || die "the armed decision is not the one that was left waiting"
  armed || die "the candidate is not the preserved commit"
}
# With nothing in the way the option changes nothing: it arms at once.
case_idle_now() {
  new_repo idle
  other_ends
  plan "$(later 7200)"
  claim
  ask || die "an idle repo refused the repair: $(tail -n 1 "$out")"
  armed || die "an idle repo did not arm the repair at once"
}
# A running pair or a stacked start would leave no idle fire to wait for.
case_no_new_tail() {
  local with
  for with in control waiting expired; do
    case "$with" in
      control) new_repo tail-control ;;
      waiting) waiting_repo tail-waiting ;;
      expired) waiting_repo tail-expired 4; sleep 5 ;;
    esac
    jq -n --arg id "$other" '{stage_id:$id,status:"pass",deliverables:["busy.txt"],notes:"fixture"}' >"$repo/state/envelopes/$other.json"
    printf 'busy\n' >"$(worktree_path_for_stage "$repo" "$other")/busy.txt"
    kill "$(s "$other" .worker_pid)" 2>/dev/null || true
    wait "$(s "$other" .worker_pid)" 2>/dev/null || true
    tick
    tick
    started "$other" verifier || die "setup: $other was not sent to its verifier: $(tail -n 1 "$tick_log")"
    if [[ "$with" == control ]]; then
      started "$next" worker || die "setup: no tail started beside the head: $(tail -n 1 "$tick_log")"
    elif [[ "$with" == expired ]]; then
      started "$next" worker || die "a request past its deadline still holds the tail back"
    else
      ! started "$next" worker || die "a tail started while a repair was waiting"
      # Its verdict is written, but its verifier has not exited yet.
      jq -n --arg id "$other" '{stage_id:$id,overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$other.json"
      tick
      kill -0 "$(s "$other" .verifier_pid)" 2>/dev/null || die "setup: the verifier of $other ended early"
      ! started "$next" worker || die "a tail started beside a verifier that had not exited"
      kill "$(s "$other" .verifier_pid)" 2>/dev/null || true
      wait "$(s "$other" .verifier_pid)" 2>/dev/null || true
      tick
      [[ "$(s "$other" .status)/$(s "$other" .integration.state)" == completed/merged ]] || die "setup: $other did not land: $(tail -n 1 "$tick_log")"
      runs_to_verifier "after the other stage landed"
    fi
  done
}
refused() {
  local want="$1" what="$2"
  if ask; then die "$what was accepted"; fi
  grep -Fq "$want" "$out" || die "$what: the refusal does not say '$want': $(tail -n 1 "$out")"
  untouched || die "$what: the stage changed"
  other_ends
  tick
  tick
  untouched || die "$what: a refused request was armed later"
}
case_refuses() {
  new_repo no-claim
  plan "$(later 7200)"
  refused 'claim' "a request with no repair claim"
  new_repo not-owner
  plan "$(later 7200)"
  claim
  AUTOMETTA_REPAIR_SESSION=bob refused 'Alice chat' "a request from another chat"
  new_repo no-deadline
  plan ''
  claim
  refused 'dispatch_before' "a request with no deadline"
  new_repo far
  plan "$(later 90000)"
  claim
  refused '24 hours' "a deadline more than 24 hours away"
  new_repo stale
  plan "$(later 7200)"
  claim
  jq '.episode.verifier_attempts = 9' "$form" >"$form.next" && mv "$form.next" "$form"
  refused 'stale episode' "a decision about another failure"
  # The tick runs an open loop and hands its repairs over in the same fire.
  new_repo open-loop
  plan "$(later 7200)"
  claim
  state_apply_json "$state" '(.stages[] | select(.id == $id)).fix_loop = {state:"open",opened_at:"2026-01-01T00:00:00Z",rounds_limit:3,allowance_tokens:9000000,spend_tokens:0,reason:null,cost_offset:0,failure_streaks:{}}' --arg id "$stage"
  if ask; then die "a request from a stage in an open fix loop was accepted"; fi
  grep -Fq 'fix loop' "$out" || die "an open fix loop: the refusal does not say so: $(tail -n 1 "$out")"
  [[ ! -e "$repo/state/pending-reassessment.json" ]] || die "an open fix loop: the refused request was kept"
}
# One repair waits at a time.
case_one_at_a_time() {
  local first="$stage" second=04-second base wip
  waiting_repo single
  base="$(g rev-parse dev)"
  write_card "$second" Codex Claude second.txt
  g add stage-cards
  g commit -qm second
  base="$(g rev-parse dev)"
  ensure_run_worktree "$repo" "$second" dev "$repo/stage-cards/$second.md" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$second")"
  printf 'second\n' >"$work/second.txt"
  git -C "$work" add second.txt
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  g branch "wip/$second-attempt-1" "$wip"
  state_apply_json "$state" '.stages += [(.stages[0] | .id = $id | .dispatch_base_tip = $base | .wip_commit = $wip | .wip_branch = ("wip/" + $id + "-attempt-1") | .verifier_artefact = ("state/verifiers/" + $id + ".json"))]' \
    --arg id "$second" --arg base "$base" --arg wip "$wip"
  mkdir -p "$repo/state/uat/$second"
  cp "$repo/state/uat/$first/index.md" "$repo/state/uat/$second/index.md"
  jq --arg id "$second" '.stage_id = $id' "$repo/state/verifiers/$first.json" >"$repo/state/verifiers/$second.json"
  jq --arg id "$second" '.stage_id = $id' "$repo/state/envelopes/$first.json" >"$repo/state/envelopes/$second.json"
  stage="$second"
  plan "$(later 7200)"
  claim
  if ask; then die "a second repair was left waiting"; fi
  grep -Fq "$first" "$out" || die "the refusal does not name the repair already waiting: $(tail -n 1 "$out")"
  stage="$first"
  other_ends
  runs_to_verifier "after a second request was refused"
  # The same stage replaces its own. The claim is not shortened with it.
  waiting_repo replaced
  first="$(claim_end)"
  jq --arg before "$(later 3600)" '.diagnosis = "the second diagnosis" | .dispatch_before = $before' "$form" >"$form.next" && mv "$form.next" "$form"
  ask || die "the same stage could not replace its request: $(tail -n 1 "$out")"
  (( $(claim_end) >= first )) || die "replacing a request shortened the repair claim"
  other_ends
  runs_to_verifier "after the request was replaced"
  [[ "$(jq -r .diagnosis "$repo/$(s "$stage" .reassessment.archive)/decision.json")" == 'the second diagnosis' ]] || die "the replaced decision was armed"
}
# Every binding is checked again when the repo is idle.
dropped() {
  local want="$1" what="$2" note
  other_ends
  tick
  untouched || die "$what: the repair was armed"
  note="$(grep -rlF -- "$stage" "$AUTOMETTA_ESCALATIONS/pending" 2>/dev/null | head -n 1)" || true
  [[ -n "$note" ]] || die "$what: no escalation says that the request was dropped"
  grep -Fq "$want" "$note" || die "$what: the escalation does not say '$want': $(tail -n 3 "$note" | tr '\n' ' ')"
  [[ ! -e "$repo/state/pending-reassessment.json" ]] || die "$what: the dropped request was kept"
  grep -F -- "$stage" "$tick_log" | grep -F dropped | grep -Fq "$want" || die "$what: the tick log does not say that it was dropped and why"
  tick
  started "$next" worker || die "$what: the queue did not go on"
  untouched && ! started "$stage" verifier || die "$what: the dropped request came back"
}
case_drops() {
  waiting_repo expired 4
  sleep 5
  dropped 'deadline' "a request past its deadline"
  waiting_repo takeover
  jq '.session = "another"' "$repo/state/repair-claims/$stage.json" >"$scratch/claim.next" && mv "$scratch/claim.next" "$repo/state/repair-claims/$stage.json"
  dropped 'claim' "a repair that another chat holds now"
  waiting_repo card
  printf '\n## Recovery log\n\nAdded later.\n' >>"$repo/stage-cards/$stage.md"
  dropped 'changed' "a card changed after the request"
  waiting_repo evidence
  printf 'and more\n' >>"$repo/state/uat/$stage/index.md"
  dropped 'changed' "evidence changed after the request"
  waiting_repo envelope
  jq '.notes = "rewritten"' "$repo/state/envelopes/$stage.json" >"$scratch/envelope.next" && mv "$scratch/envelope.next" "$repo/state/envelopes/$stage.json"
  dropped 'changed' "a worker envelope changed after the request"
  waiting_repo report
  jq '.criteria[0].evidence = "rewritten"' "$repo/state/verifiers/$stage.json" >"$scratch/report.next" && mv "$scratch/report.next" "$repo/state/verifiers/$stage.json"
  dropped 'stale episode' "a verdict changed after the request"
  waiting_repo tree
  printf 'edited\n' >"$work/ready.txt"
  dropped 'run worktree' "a run worktree edited after the request"
}
# Letting go of the claim withdraws the request, and nothing needs saying.
case_release() {
  waiting_repo release
  controller repair-activity "$repo" "$stage" release "$form" || die "setup: the claim was not released: $(tail -n 1 "$out")"
  [[ ! -e "$repo/state/pending-reassessment.json" ]] || die "a withdrawn request was kept"
  other_ends
  tick
  tick
  untouched && started "$next" worker || die "a withdrawn request held the queue or was armed"
  [[ -z "$(find "$AUTOMETTA_ESCALATIONS" -type f -name '*.md' 2>/dev/null)" ]] || die "a withdrawn request raised an escalation"
}
# The claim outlasts its usual half hour while the request waits.
claim_end() { jq -r .expires_at "$repo/state/repair-claims/$stage.json"; }
case_claim_kept() {
  local before phase want
  before="$(later 7200)"
  new_repo kept
  plan "$before"
  claim
  ask || die "a ready repair could not be left waiting: $(tail -n 1 "$out")"
  want="$(python3 -c 'import datetime,sys; print(int(datetime.datetime.fromisoformat(sys.argv[1].replace("Z", "+00:00")).timestamp()))' "$before")"
  (( $(claim_end) >= want )) || die "the repair claim ends before the request does"
  # The owner's own updates renew the claim. They do not cut it short.
  for phase in investigating fixing; do
    controller repair-activity "$repo" "$stage" "$phase" "$form" || die "setup: the claim was not updated: $(tail -n 1 "$out")"
    (( $(claim_end) >= want )) || die "marking the repair as $phase cut the claim short"
  done
  claim
  (( $(claim_end) >= want )) || die "claiming the repair again cut the claim short"
}
# A budget pause keeps the request. It is not a reason to drop it.
pause() {
  jq --argjson until "$(( $(date +%s) + 600 ))" '.paused_until = $until | .paused_reason = "fixture"' "$repo/state/budget.json" >"$scratch/budget.next" && mv "$scratch/budget.next" "$repo/state/budget.json"
}
case_paused() {
  # An idle repo that is paused refuses, as a plain reassess does.
  new_repo paused-idle
  other_ends
  plan "$(later 7200)"
  claim
  pause
  ! ask || die "an idle, paused repo accepted the repair"
  untouched && [[ ! -e "$repo/state/pending-reassessment.json" ]] || die "an idle, paused repo kept or armed the repair"
  # A busy one takes the request, paused or not.
  new_repo paused
  plan "$(later 7200)"
  claim
  pause
  ask || die "a busy, paused repo refused the request: $(tail -n 1 "$out")"
  other_ends
  tick
  untouched || die "a paused repo armed the repair"
  jq 'del(.paused_until, .paused_reason)' "$repo/state/budget.json" >"$scratch/budget.next" && mv "$scratch/budget.next" "$repo/state/budget.json"
  runs_to_verifier "after the pause"
}
case_docs() {
  local loop
  # The paragraph that names the option carries both of its limits.
  loop="$(awk 'BEGIN { RS = "" } /--when-idle/' "$root/docs/tick-loop.md" | tr '\n' ' ' | tr -s ' ')"
  [[ "$loop" == *'--when-idle'* && "$loop" == *'dispatch_before'* && "$loop" == *'24 hours'* ]] || die "tick-loop.md does not describe --when-idle and its deadline"
  ( main --help ) 2>&1 | grep -F -- '--when-idle' >/dev/null || die "the usage text does not list --when-idle"
}
all_cases=(waits idle_now no_new_tail refuses one_at_a_time drops release claim_kept paused docs)
selected=("$@")
(( $# )) || selected=("${all_cases[@]}")
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.stdout" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 441-reassessment-waits-for-idle: %s case(s)\n' "${#selected[@]}"
