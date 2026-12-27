#!/usr/bin/env bash
# Frozen contract for stage card 407. A fix loop whose stage heads a pipeline
# pair waits while the tail's worker runs, then goes ahead while the returned
# tail waits for its verdict. A repair verb that refuses is quoted in the tick
# log, the attempt ledger and the escalation.
#
# Each case is a throwaway subscriber driven by the tick's own repo pass. The
# head has just failed verification on an implementation defect. The fixer goes
# through the real spawn path with a stub op-fetch on PATH; the verifier is a
# stand-in that passes; the quota, network and budget gates and the state
# branch are stood in for.
#
# Usage: fix-loop-waits-for-pipeline-tail-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
only="${1:-}"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/407-fix-loop-waits-for-pipeline-tail.md
die() { printf '%s\n' "$1" >&2; exit 1; }
unset AUTOMETTA_WORKER_SILENCE_SECONDS AUTOMETTA_SILENCE_KILL_SECONDS AUTOMETTA_DRAIN_FILE AUTOMETTA_REPAIR_SESSION
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export LOOP_SCRATCH="$scratch" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$HOME" "$scratch/bin" "$TMPDIR"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
head=90-head tail=91-tail stray=92-stray
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
marker=AUTOMETTA-CONTRACT-

# The stub fixer repairs the head's deliverable and returns a fixed envelope.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$LOOP_SCRATCH/pids"
dir="" previous=""
for a in "$@"; do [[ "$previous" == "-C" ]] && dir="$a"; previous="$a"; done
echo run >>"$LOOP_CASE/fixer-calls"
started="$(git -C "$dir" rev-parse HEAD)"
printf 'repaired\n' >>"$dir/head.txt"
printf 'tokens used\n2,000\n'
jq -n --arg w "$LOOP_WORKER" --arg c "$started" '{stage_id:"90-head",round:1,fixer_identity:$w,started_from:$c,status:"fixed",
  criteria:[{criterion:"1",red:{command:"cat head.txt",observed:"wrong"},defect_class:"stale output",swept:[],sweep_note:"one member",
    green:{command:"cat head.txt",observed:"right"}}]}' >"$LOOP_REPO/state/fixers/90-head.json"
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH" LOOP_WORKER="$sol"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { return 0; }
budget_gate_dispatch() { return 0; }
budget_ensure_window() { return 0; }
# A case can hold the reassessment of a collected candidate for a fire.
budget_check_caps() { [[ "${FUNCNAME[1]}" != pc_reassessment_locked || ! -e "$LOOP_CASE/hold-reassessment" ]]; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }

verdict() { # <stage> <PASS|FAIL>
  jq -n --arg id "$1" --arg v "$2" --arg who "$opus" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    {stage_id:$id,verifier_identity:$who,verifier_invocation:"fixture",ran_at:$at,additional_findings:"",overall:$v,
     criteria:[{id:1,name:"the result",verdict:$v,evidence:"fixture finding"}
       + (if $v == "FAIL" then {failure_class:"implementation",defect_class:"fixture defect",breaks:"criterion 1"} else {} end)]}' \
    >"$repo/state/verifiers/$1.json"
}
spawn_verifier_for_stage() {
  local id; id="$(state_json "$yaml" | jq -r .current_stage)"
  echo "$id" >>"$LOOP_CASE/verifier-calls"
  verdict "$id" PASS
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$id"
}
field() { state_json "$yaml" | jq -r --arg id "$1" ".stages[] | select(.id == \$id) | $2"; }
edit() { state_apply_json "$yaml" "$@"; }
events() { jq -cR --arg e "$1" 'fromjson? | select(.event == $e)' "$repo/state/uat/$head/attempts.jsonl" 2>/dev/null; }
calls() { cat "$LOOP_CASE/$1-calls" 2>/dev/null | grep -c . || true; }
escalation() { cat "$AUTOMETTA_ESCALATIONS"/pending/*-"$head"-*.md 2>/dev/null; }

make_card() { # <stage> <file>
  local card="$repo/stage-cards/$1.md"
  printf '# %sBEGIN card=stage-cards/%s.md\ntest -s %s\n# %sEND\n' "$marker" "$1" "$2" "$marker" >"$repo/check-$1.sh"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** %s\n' "${1%%-*}" "$sol" "$opus"
    printf -- '- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n- **Path claims:** %s\n\n## Deliverables\n\n1. `%s`\n\n## Acceptance criteria\n\n1. Show the result.\n\n' "$2" "$2"
    printf '## Contract test\n\n- **Test file:** `check-%s.sh`\n- **Assertions digest:** `%s`\n\n' "$1" "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check-$1.sh")"
    printf '## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n- **Spend basis:** 1M cache-inclusive tokens\n'
  } >"$card"
}
run_tree() { # <stage> <file>
  ensure_run_worktree "$repo" "$1" dev "$repo/stage-cards/$1.md" >/dev/null || die "setup: no run worktree for $1"
  printf 'first draft\n' >"$(worktree_path_for_stage "$repo" "$1")/$2"
  jq -n --arg id "$1" --arg f "$2" '{stage_id:$id,status:"pass",deliverables:[$f],notes:"fixture"}' >"$scratch/envelope.$1"
}
# A formed pair: the head's verifier has just left a FAIL, the tail's worker
# has returned.
fixture() {
  LOOP_CASE="$scratch/$1" repo="$scratch/$1/repo"
  yaml="$repo/state/state.yaml"
  export LOOP_CASE LOOP_REPO="$repo" AUTOMETTA_ESCALATIONS="$LOOP_CASE/escalations"
  mkdir -p "$repo"/{stage-cards,state/{verifiers,envelopes,logs,fixers,uat/$head}} "$AUTOMETTA_ESCALATIONS"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  printf '/state\n' >"$repo/.gitignore"
  make_card "$head" head.txt
  make_card "$tail" tail.txt
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  run_tree "$head" head.txt
  run_tree "$tail" tail.txt
  cp "$scratch/envelope.$head" "$repo/state/envelopes/$head.json"
  cp "$scratch/envelope.$tail" "$repo/state/envelopes/$tail.json"
  local now; now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  jq -n --arg head "$head" --arg tail "$tail" --arg base "$base" --arg w "$sol" --arg v "$opus" --arg now "$now" '
    def row($id): {id:$id,run_id:"run-fixture",worker:$w,verifier:$v,status:"in_progress",base_branch:"dev",dispatch_base_tip:$base,started_at:$now};
    {version:1,current_stage:$head,
     pipeline_pair:{head:$head,tail:$tail,base_tip:$base,phase:"workers-overlapped",rebase_required:false},
     stages:[row($head) + {verifier_started_at:$now,verifier_attempts:1,verifier_pid:99999999,verifier_artefact:("state/verifiers/" + $head + ".json")},
             row($tail) + {lands_after:$head,worker_pid:99999999}]}' >"$yaml"
  verdict "$head" FAIL
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:2000000000,tokens_spent:0,clock_tick_cap:1000,
    clock_ticks_used:0,wall_clock_cap_seconds:600000,wall_clock_elapsed_seconds:0,consecutive_failures:0,
    consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
}
tail_works() { # the tail's worker is still running
  rm "$repo/state/envelopes/$tail.json"
  sleep 600 &
  worker=$!
  echo "$worker" >>"$scratch/pids"
  edit '(.stages[] | select(.id == $id)).worker_pid = $pid' --arg id "$tail" --argjson pid "$worker"
}
fire() {
  local n p rc
  for ((n = 0; n < ${1:-1}; n++)); do
    set +e
    ( set -e; _process_repo_locked "$repo" "" ) >>"$LOOP_CASE/tick.log" 2>&1
    rc=$?
    set -e
    (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$LOOP_CASE/tick.log")"
    escalations_scan "$repo" >>"$LOOP_CASE/tick.log" 2>&1 || die "the escalation scan failed"
    p="$(field "$head" '.fixer_pid // empty')"
    if [[ -n "$p" ]]; then
      for _ in $(seq 1 150); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    fi
  done
}
landed() { # <stage> <file>
  [[ "$(field "$1" .status)" == completed ]] ||
    die "$1 is $(field "$1" .status), not completed ($(events fix_loop_closed | jq -r '"loop closed " + .reason' | tail -n 1))"
  git -C "$repo" cat-file -e "dev:$2" || die "$1 did not land $2"
}
# One refusal, on one line and with no local path, reached all four places.
quoted() { # <close reason> <text>
  local where text kept
  kept="$(field "$head" '.fix_loop.refusal // ""')"
  [[ "$(events fix_loop_closed | jq -r .reason)" == "$1" ]] || die "the loop did not close once as $1: $(events fix_loop_closed)"
  for where in ledger stage log escalation; do
    case "$where" in
      ledger) text="$(events fix_loop_closed | jq -r '.refusal // ""')" ;;
      stage) text="$(field "$head" '.fix_loop.refusal // ""')" ;;
      log) text="$(cat "$AUTOMETTA_HOME"/log/*.log | grep -F 'closed its fix loop' | tail -n 1)" ;;
      escalation) text="$(escalation)" ;;
    esac
    grep -Fq -- "$2" <<<"$text" || die "$where: the refusal is not given: ${text:-nothing}"
    [[ "$text" == *"$kept" || "$where" == escalation && "$text" == *"$kept"* ]] || die "$where: the refusal is not the stage's own: $text"
  done
  [[ "$kept" != *$'\n'* ]] || die "the refusal has more than one line"
  [[ "$(events fix_loop_closed | jq -r .refusal)" == "$kept" ]] || die "the ledger and the stage give different refusals"
  [[ "$kept" != *"$scratch"* ]] || die "the refusal names a local path"
}
strayed() { edit '.stages += [{id:$id,status:"in_progress",worker_pid:$pid}]' --arg id "$stray" --argjson pid "${1:-99999999}"; }

case_waits() {
  fixture waits
  tail_works
  fire 4
  [[ "$(field "$head" .fix_loop.state)" == open ]] || die "the loop did not wait for the tail's worker: $(events fix_loop_closed | jq -r .reason)"
  [[ "$(calls fixer)" == 0 ]] || die "a fixer started beside the tail's worker"
  [[ "$(jq .consecutive_failures "$repo/state/budget.json")" == 0 && -z "$(escalation)" ]] || die "a waiting loop counted a failure or escalated"
  [[ "$(jq .clock_ticks_used "$repo/state/budget.json")" == 4 ]] || die "$(jq .clock_ticks_used "$repo/state/budget.json") of 4 fires were charged as work"
  kill -0 "$worker" 2>/dev/null || die "the tail's worker was ended"
  grep -F "$tail" "$LOOP_CASE/tick.log" | grep -Fq "$head" || die "the wait is not logged with both stages"
  kill "$worker"; wait "$worker" 2>/dev/null || true
  cp "$scratch/envelope.$tail" "$repo/state/envelopes/$tail.json"
  fire 8
  landed "$head" head.txt
  landed "$tail" tail.txt
  [[ "$(calls fixer)" == 1 ]] || die "$(calls fixer) fixer rounds, not 1"
}
case_returned() {
  fixture returned
  fire 8
  landed "$head" head.txt
  landed "$tail" tail.txt
  [[ "$(tr '\n' ' ' <"$LOOP_CASE/verifier-calls")" == "$head $tail " ]] || die "the tail was verified before its head's verdict"
}
# The stage in the loop is the tail, and its head has landed.
case_tail_loop() {
  fixture tail_loop
  edit '.pipeline_pair = {head:$tail,tail:$head,base_tip:$base,phase:"tail-rebased",rebase_required:false}
    | (.stages[] | select(.id == $tail)) |= (.status = "completed" | .commit = $base | .integration = {state:"merged",head:$base,base_branch:"dev"}
        | del(.lands_after, .worker_pid))
    | (.stages[] | select(.id == $head)) |= (.pair_rebased_onto = $base | .lands_after = $tail)' --arg tail "$tail" --arg head "$head" --arg base "$base"
  fire 6
  landed "$head" head.txt
}
# The wait ends with the tail's own wall clock: its budget of 5 minutes and
# the usual half again.
case_clock() {
  fixture clock
  tail_works
  edit '(.stages[] | select(.id == $id)).started_at = $at' --arg id "$tail" --arg at "$(date -u -r $(( $(date +%s) - 360 )) +%Y-%m-%dT%H:%M:%SZ)"
  fire 2
  kill -0 "$worker" 2>/dev/null && [[ "$(field "$tail" .status)" == in_progress ]] || die "the tail's worker was ended inside its grace: $(field "$tail" .status)"
  edit '(.stages[] | select(.id == $id)).started_at = $at' --arg id "$tail" --arg at "$(date -u -r $(( $(date +%s) - 7200 )) +%Y-%m-%dT%H:%M:%SZ)"
  fire 2
  [[ "$(field "$tail" .status)" == stalled ]] || die "the tail's worker ran past its wall clock behind the open loop: $(field "$tail" .status)"
  ! kill -0 "$worker" 2>/dev/null || die "the overrun worker was left running"
  fire 6
  landed "$head" head.txt
}
# It ends with that worker's silence limit too.
case_silence() {
  fixture silence
  tail_works
  mkdir -p "$repo/state/active-agents"
  printf 'quiet\n' >"$repo/state/logs/$tail-worker.log"
  touch -t "$(date -r $(( $(date +%s) - 300 )) +%Y%m%d%H%M.%S)" "$repo/state/logs/$tail-worker.log"
  jq -n --argjson pid "$worker" --arg id "$tail" --arg who "$sol" --arg log "$repo/state/logs/$tail-worker.log" --arg wd "$(worktree_path_for_stage "$repo" "$tail")" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '{pid:$pid,family:"codex",role:"worker",identity:$who,stage_id:$id,card_path:($id + ".md"),
      log_path:$log,started_at:$at,budget_seconds:300,working_dir:$wd,log_streams:true}' >"$repo/state/active-agents/$worker.json"
  system_wake_epoch() { :; }
  export AUTOMETTA_SILENCE_KILL_SECONDS=120
  fire 2
  [[ "$(field "$tail" .status)" == stalled ]] || die "the tail's silent worker was left running behind the open loop: $(field "$tail" .status)"
}
case_refused_fixer() {
  fixture refused_fixer
  # An unrelated live worker is waited for as well, and then refuses.
  sleep 600 &
  worker=$!
  echo "$worker" >>"$scratch/pids"
  edit 'del(.pipeline_pair) | .stages |= map(select(.id == $id))' --arg id "$head"
  strayed "$worker"
  fire 2
  [[ "$(field "$head" .fix_loop.state)" == open ]] || die "the loop did not wait for an unrelated live worker"
  kill "$worker"; wait "$worker" 2>/dev/null || true
  fire 2
  [[ "$(calls fixer)" == 0 ]] || die "a fixer started beside an unrelated stage in progress"
  quoted fix-refused 'repo already has active work'
}
case_refused_path() {
  fixture refused_path
  edit 'del(.pipeline_pair) | .stages |= map(select(.id == $id))' --arg id "$head"
  fire
  # The message of this refusal names the fixture's own absolute path.
  mkdir "$scratch/elsewhere"
  mv "$repo/state/fixers" "$LOOP_CASE/fixers"
  : >"$repo/state/fixers"
  fire
  quoted fix-refused state/fixers
}
case_refused_candidate() {
  fixture refused_candidate
  edit 'del(.pipeline_pair) | .stages |= map(select(.id == $id))' --arg id "$head"
  : >"$LOOP_CASE/hold-reassessment"
  fire 3
  [[ "$(field "$head" .fix_loop.collection.outcome)" == fixed ]] || die "setup: no accepted candidate waits for reassessment"
  rm "$LOOP_CASE/hold-reassessment"
  strayed
  fire
  quoted fix-refused 'repo already has active work'
}
case_refused_brief() {
  fixture refused_brief
  edit 'del(.pipeline_pair) | .stages |= map(select(.id == $id))' --arg id "$head"
  fire
  mkdir -p "$repo/state/uat/$head/referee/1"
  printf 'Try again.\n' >"$repo/state/uat/$head/referee/1/brief.md"
  edit '(.stages[] | select(.id == $id)) |= (.referee_round = 1 | .referee_trigger = "dispute" | .fix_loop.referee_next = "fix")' --arg id "$head"
  strayed
  fire
  quoted dispute 'repo already has active work'
}
case_schema() {
  local python="" candidate
  for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
    if "$candidate" -c 'import jsonschema' >/dev/null 2>&1; then python="$candidate"; break; fi
  done
  [[ -n "$python" ]] || die "no python with jsonschema"
  fixture schema
  strayed
  fire 3
  [[ -n "$(field "$head" '.fix_loop.refusal // empty')" ]] || die "no refusal on the stage"
  state_json "$yaml" >"$scratch/state.json"
  "$python" - "$root" "$scratch/state.json" "$repo/state/uat/$head/attempts.jsonl" <<'PY' || die "the refusal does not validate against the schemas"
import json, sys, jsonschema
root, state, ledger = sys.argv[1:]
def check(schema, value, inside):
    found = jsonschema.Draft202012Validator(json.load(open(f"{root}/schemas/{schema}"))).iter_errors(value)
    return [e.message for e in found if inside in map(str, e.absolute_path) or not inside]
bad = check("state.yaml.json", json.load(open(state)), "fix_loop")
for line in open(ledger):
    bad += check("attempt-ledger.json", json.loads(line), "")
def described(node, field):
    if isinstance(node, dict):
        if "refusal" in (node.get("properties") or {}) and field in node["properties"]:
            return True
        return any(described(value, field) for value in node.values())
    return isinstance(node, list) and any(described(value, field) for value in node)
# Beside a field that only the loop, or only its close event, has.
for name, field in (("state.yaml.json", "referee_next"), ("attempt-ledger.json", "reassessment_refused")):
    if not described(json.load(open(f"{root}/schemas/{name}")), field):
        bad.append(name + " does not describe refusal")
print("\n".join(bad), file=sys.stderr)
sys.exit(bool(bad))
PY
}
# Controls: green on the base as well.
case_guards() {
  # Another pair's integration still comes first.
  fixture guards
  edit '.pipeline_pair |= (.head = "88-first" | .tail = "89-second") | .stages |= map(select(.id == $id))' --arg id "$head"
  fire 3
  [[ "$(calls fixer)" == 0 && "$(field "$head" .fix_loop.reason)" == fix-refused ]] || die "a fixer started over another pair's integration"
  # A returned tail whose verifier is alive is still active work.
  fixture judged
  sleep 600 &
  worker=$!
  echo "$worker" >>"$scratch/pids"
  edit '(.stages[] | select(.id == $id)).verifier_pid = $pid' --arg id "$tail" --argjson pid "$worker"
  fire 3
  [[ "$(calls fixer)" == 0 && "$(field "$head" .fix_loop.reason)" == fix-refused ]] || die "a fixer started beside the tail's live verifier"
  # A stacked dependant on its snapshot does not hold the loop, live or not.
  fixture stacked
  tail_works
  edit 'del(.pipeline_pair) | (.stages[] | select(.id == $id)).stacked = {head:$head,cut_commit:$base}' --arg id "$tail" --arg head "$head" --arg base "$base"
  fire 2
  [[ "$(calls fixer)" == 1 ]] || die "the loop waited for a stacked dependant's worker"
  # Outside a loop, a tail in progress is still active work.
  fixture closed
  fire
  edit '(.stages[] | select(.id == $id)).fix_loop |= (.state = "closed" | .reason = "class")' --arg id "$head"
  local rc=0
  python3 -B "$root/scripts/lib/reassessment.py" fixable "$repo" "$head" "$repo/stage-cards/$head.md" "$repo/state/envelopes/$head.json" 3 \
    >"$scratch/out" 2>&1 || rc=$?
  (( rc != 0 )) && grep -Fq 'repo already has active work' "$scratch/out" || die "a closed loop let a repair start beside the tail: $(tail -n 1 "$scratch/out")"
}
case_docs() {
  python3 - "$root/docs/tick-loop.md" <<'PY' || exit 1
import re, sys
part = re.search(r"(?ms)^## Fix loop$.*?(?=^## )", open(sys.argv[1]).read())
text = " ".join(part.group().split()) if part else ""
if not re.search(r"\btail\b[^.]*\bworker\b", text):
    sys.exit("docs/tick-loop.md, Fix loop, does not say that the loop waits for a tail's worker")
if "fix_loop.refusal" not in text:
    sys.exit("docs/tick-loop.md, Fix loop, does not describe fix_loop.refusal")
PY
}

cases=(waits returned tail_loop clock silence refused_fixer refused_path refused_candidate refused_brief schema docs guards)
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
    printf 'FAIL: 407-fix-loop-waits-for-pipeline-tail: %s: %s\n' "$name" "$(tail -n 1 "$scratch/case.log")" >&2
    failed=1
  fi
done
(( ran == 1 && failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
printf 'PASS: 407-fix-loop-waits-for-pipeline-tail\n'
