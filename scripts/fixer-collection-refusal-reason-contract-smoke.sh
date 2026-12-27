#!/usr/bin/env bash
# Frozen contract for stage card 327. When the tick refuses a fixer's
# envelope, the round's durable record says why and keeps what was refused:
# the attempt ledger's fixer_round and fix_collected rows carry a reason built
# only from key names and fixed phrases, the refused round's directory keeps a
# byte copy of the rejected envelope, a fixer_collected lifecycle notice sets
# the fixer's claim beside what the tick collected, the fixer_finished notice
# labels its status as a claim, and the fixer prompt lists the keys and types
# each status accepts.
#
# Case a drives reassessment.py fix-envelope directly, once through the
# Python jsonschema package and once through the jsonschema CLI fallback.
# Case b drives the tick's own fire through two fix rounds with a stub fixer
# whose first envelope is refused. Every string value in a refused envelope
# carries a sentinel that must never surface outside the retained copies.
#
# Usage: fixer-collection-refusal-reason-contract-smoke.sh [case]
#   case: one case name, or its letter (a, b, c, d).
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do [[ -n "$p" ]] && kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
only="${1:-}"
fail() { printf 'FAIL: 327-fixer-collection-refusal-reason: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/327-fixer-collection-refusal-reason.md
package_python=""
for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
  if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then package_python="$candidate"; break; fi
done
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export FIX_SCRATCH="$scratch" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$HOME" "$scratch/bin" "$TMPDIR"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { return 0; }
budget_gate_dispatch() { return 0; }
budget_ensure_window() { return 0; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }
spawn_verifier_for_stage() {
  write_verdict PASS
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$stage"
}


die() { printf '%s\n' "$1" >&2; exit 1; }
stage=99-fixer
worker_id='GPT-6.2 Astra <gpt-6-2-astra@local>'
marker=AUTOMETTA-CONTRACT-
sentinel=LEAKSENTINEL

# A fixed envelope for round R from commit C in which every free-text value
# carries the sentinel, merged with the jq object EXTRA.
envelope() {
  local r="$1" c="$2" extra="${3:-}"
  [[ -n "$extra" ]] || extra='{}'
  jq -n --arg id "$stage" --argjson r "$r" --arg w "$worker_id $sentinel-identity" --arg c "$c" --arg s "$sentinel" --argjson x "$extra" \
    '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"fixed",criteria:[{criterion:"1",
      red:{command:("cat output " + $s + "-red"),observed:($s + "-wrong")},defect_class:($s + "-class"),swept:[],
      sweep_note:($s + "-sweep"),green:{command:("cat output " + $s + "-green"),observed:($s + "-right")}}]} + $x'
}

# Case a: the refusal reason for each fixture under each validator route,
# including an envelope that was never written.
case_a_reason() {
  local dir="$scratch/a" route name extra want got status started plan allowed='^[A-Za-z0-9_ ,:;./()-]+$'
  mkdir -p "$dir"
  [[ -n "$package_python" ]] || die "(a) no python with the jsonschema package for the package route"
  command -v jsonschema >/dev/null 2>&1 || die "(a) no jsonschema CLI for the fallback route"
  started=$(( $(date +%s) - 60 ))
  plan="$(jq -nc --arg id "$stage" '{episode:{stage:$id,preserved:"1111111111111111111111111111111111111111"},failed_criteria:[{id:1}]}')"
  # name|extra merged into the fixed envelope|expected status|expected reason ("" means accepted)
  local -a fixtures=(
    'extra-keys|{"result":"LEAKSENTINEL-result","limitations":["LEAKSENTINEL-limit"]}|refused|unexpected keys: limitations, result'
    'notes-string|{"notes":"LEAKSENTINEL-note"}|refused|not accepted with status fixed: notes'
    'notes-array|{"notes":["LEAKSENTINEL-note"]}|refused|not accepted with status fixed: notes'
    'dispute-notes-string|{"status":"dispute","criteria":null,"disputes":[{"criterion":"1","claim":"LEAKSENTINEL-claim","evidence":"LEAKSENTINEL-ev"}],"notes":"LEAKSENTINEL-note"}|missing|notes: expected array'
    'nested|{"criteria":[{"criterion":"1","red":{"command":"LEAKSENTINEL-c","observed":"LEAKSENTINEL-o"},"defect_class":"LEAKSENTINEL-d","swept":[],"sweep_note":"LEAKSENTINEL-s","green":{"command":"LEAKSENTINEL-c","observed":"LEAKSENTINEL-o"},"why":"LEAKSENTINEL-why"}]}|refused|criteria: does not match schemas/fix-envelope.json'
    'unsafe-keys|{"result":"LEAKSENTINEL-result","LEAKSENTINEL\"{key}":"LEAKSENTINEL-value","aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa":1,"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb":2,"x.y-z_1":3}|refused|unexpected keys: bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb, result, x.y-z_1, 2 other keys'
    'unsafe-key-only|{"LEAKSENTINEL\"{key}":"LEAKSENTINEL-value"}|refused|unexpected keys: 1 other key'
    'two-clauses|{"result":"LEAKSENTINEL-result","notes":"LEAKSENTINEL-note"}|refused|unexpected keys: result; not accepted with status fixed: notes'
    'missing-common|{"fixer_identity":null}|refused|missing keys: fixer_identity'
    'round-type|{"round":"LEAKSENTINEL-round"}|refused|round: expected integer'
    'missing-file|{}|missing|no fix envelope was written'
    'valid|{}|fixed|'
  )
  for route in package cli; do
    # Without site-packages the helper cannot import jsonschema and takes the CLI fallback.
    local -a python=("$package_python")
    [[ "$route" == package ]] || python=(python3 -S)
    for entry in "${fixtures[@]}"; do
      IFS='|' read -r name extra status want <<<"$entry"
      rm -f "$dir/$name.json"
      [[ "$name" == missing-file ]] ||
        envelope 1 1111111111111111111111111111111111111111 "$extra" | jq 'with_entries(select(.value != null))' >"$dir/$name.json"
      got="$("${python[@]}" "$root/scripts/lib/reassessment.py" fix-envelope "$dir/$name.json" 1 "$started" <<<"$plan" 2>"$dir/$name.err")" \
        || die "(a $route $name) fix-envelope exited non-zero: $(tail -n 1 "$dir/$name.err")"
      [[ "$(jq -r .status <<<"$got")" == "$status" ]] || die "(a $route $name) status is $(jq -r .status <<<"$got"), not $status"
      if [[ -z "$want" ]]; then
        jq -e 'has("reason") | not' <<<"$got" >/dev/null || die "(a $route $name) an accepted envelope carries a reason"
        continue
      fi
      local reason
      reason="$(jq -r '.reason // ""' <<<"$got")"
      [[ -n "$reason" ]] || die "(a $route $name) the refusal has no reason"
      [[ "$reason" != *"$sentinel"* ]] || die "(a $route $name) the reason quotes an envelope value"
      [[ "$reason" =~ $allowed ]] || die "(a $route $name) the reason holds characters beyond names and fixed phrases: $reason"
      [[ "$reason" != *'{key}'* ]] || die "(a $route $name) the reason quotes an unsafe key name: $reason"
      [[ "$reason" == "$want" ]] || die "(a $route $name) the reason is '$reason', not '$want'"
    done
  done
}

# Case b: the tick's own fire collects a refused round 1, then a fixed round 2.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$FIX_SCRATCH/pids"
dir="" previous=""
for a in "$@"; do [[ "$previous" == "-C" ]] && dir="$a"; previous="$a"; done
n=$(( $(cat "$FIX_CASE_DIR/fixer-calls" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$FIX_CASE_DIR/fixer-calls"
sleep 1
printf 'fix round %s\n' "$n" >>"$dir/output"
printf 'tokens used\n2,000\n'
started="$(git -C "$dir" rev-parse HEAD)"
if [[ "$n" == 1 ]]; then
  "$FIX_ENVELOPE" "$n" "$started" '{"notes":"LEAKSENTINEL-note"}' >"$FIX_CASE_DIR/round-1-envelope.json"
else
  "$FIX_ENVELOPE" "$n" "$started" '{"criteria":[{"criterion":"1","red":{"command":"cat output","observed":"wrong"},"defect_class":"stale output","swept":[],"sweep_note":"one member","green":{"command":"cat output","observed":"right"}}],"fixer_identity":"GPT-6.2 Astra <gpt-6-2-astra@local>"}' \
    >"$FIX_CASE_DIR/round-$n-envelope.json"
fi
cp "$FIX_CASE_DIR/round-$n-envelope.json" "$FIX_REPO/state/fixers/$FIX_STAGE.json"
STUB
chmod +x "$scratch/bin/op-fetch"
{
  printf '#!/usr/bin/env bash\nset -euo pipefail\nstage=%q worker_id=%q sentinel=%q\n' "$stage" "$worker_id" "$sentinel"
  declare -f envelope
  printf 'envelope "$@"\n'
} >"$scratch/bin/fix-envelope-writer"
chmod +x "$scratch/bin/fix-envelope-writer"
export FIX_ENVELOPE="$scratch/bin/fix-envelope-writer"
export PATH="$scratch/bin:$PATH"

write_verdict() {
  jq -n --arg id "$stage" --arg overall "$1" --arg ran "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    {stage_id:$id, verifier_identity:"Claude Opus 5.5 <claude-opus-5-5@local>", verifier_invocation:"fixture", ran_at:$ran,
     criteria:[if $overall == "PASS" then {id:1,name:"criterion 1",verdict:"PASS",evidence:"fixture pass"}
       else {id:1,name:"criterion 1",verdict:"FAIL",evidence:"fixture finding",failure_class:"implementation",
             defect_class:"fixture defect",breaks:"criterion 1"} end],
     additional_findings:"", overall:$overall}' >"$repo/state/verifiers/$stage.json"
}
fixture() {
  case_dir="$scratch/$case_name"
  repo="$case_dir/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  ledger="$repo/state/uat/$stage/attempts.jsonl"
  export FIX_CASE_DIR="$case_dir" FIX_REPO="$repo" FIX_STAGE="$stage" AUTOMETTA_ESCALATIONS="$case_dir/escalations"
  mkdir -p "$repo" "$AUTOMETTA_ESCALATIONS"
  echo 1 >"$case_dir/verifier-calls"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/fixers" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  {
    printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n' "$worker_id"
    printf -- '- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n'
    printf -- '- **Dispatch:** serial\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n'
    printf '## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n' "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")"
    printf '## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n- **Spend basis:** 1M tokens for one attempt\n'
  } >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  jq -n --arg id "$stage" --arg base "$base" --arg w "$worker_id" \
    '{version:1,current_stage:$id,stages:[{id:$id,run_id:"run-20261130-120000",worker:$w,
    verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"in_progress",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-11-30T12:00:00Z",verifier_started_at:"2026-11-30T12:10:00Z",verifier_attempts:1,
    verifier_pid:99999999,verifier_artefact:("state/verifiers/" + $id + ".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  write_verdict FAIL
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:2000000000,tokens_spent:0,
    clock_tick_cap:1000,clock_ticks_used:0,wall_clock_cap_seconds:600000,wall_clock_elapsed_seconds:0,
    consecutive_failures:0,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
}
field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
events() { [[ -f "$ledger" ]] || return 0; jq -cR 'fromjson? | select(type == "object")' "$ledger"; }
loop_events() { events | jq -s -c --arg e "$1" '[.[] | select(.event == $e)]'; }
notices() { find "$AUTOMETTA_HOME/lifecycle-events" -name '*.json' -exec cat {} + 2>/dev/null | jq -s -c --arg k "$1" '[.[] | select(.kind == $k)] | sort_by(.round)'; }
fire() {
  local p rc=0
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$case_dir/tick.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$case_dir/tick.log")"
  escalations_scan "$repo" >>"$case_dir/tick.log" 2>&1 || true
  p="$(field '.fixer_pid // ""')"
  if [[ -n "$p" && "$p" != null ]]; then
    for _ in $(seq 1 150); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
  fi
}

case_b_collect() {
  fixture
  local i rejected="state/uat/$stage/fix/1/rejected-envelope.json" want='not accepted with status fixed: notes'
  for ((i = 1; i <= 30; i++)); do
    fire
    [[ "$(field .status)" == completed ]] && break
  done
  [[ "$(field .status)" == completed ]] || die "(b) the stage did not land after a refused round and a fixed round: $(tail -n 3 "$case_dir/tick.log" | tr '\n' ' ')"
  [[ "$(cat "$case_dir/fixer-calls")" == 2 ]] || die "(b) $(cat "$case_dir/fixer-calls") fixer rounds ran, not 2"
  # The ledger's collection event and round record carry the reason and the retained envelope.
  loop_events fix_collected | jq -e --arg want "$want" --arg env "$rejected" '
    length == 2 and .[0].round == 1 and .[0].outcome == "refused" and .[0].reason == $want and .[0].envelope == $env
    and .[1].round == 2 and .[1].outcome == "fixed" and .[1].reason == null and .[1].envelope == null' >/dev/null \
    || die "(b) fix_collected does not carry the refusal reason and envelope for round 1 only: $(loop_events fix_collected)"
  loop_events fixer_round | jq -e --arg want "$want" --arg env "$rejected" '
    length == 2 and .[0].round == 1 and .[0].outcome == "none" and .[0].reason == $want and .[0].envelope == $env
    and .[1].round == 2 and .[1].outcome == "fixed" and .[1].reason == null and .[1].envelope == null' >/dev/null \
    || die "(b) fixer_round does not carry the refusal reason and envelope for round 1 only: $(loop_events fixer_round)"
  # The refused round keeps a byte copy of what the fixer wrote; the next round's stale copy is unchanged behaviour.
  cmp -s "$case_dir/round-1-envelope.json" "$repo/$rejected" || die "(b) $rejected is not a byte copy of the refused envelope"
  cmp -s "$case_dir/round-1-envelope.json" "$repo/state/uat/$stage/fix/2/stale-envelope.json" || die "(b) the next round no longer keeps the stale envelope"
  [[ -s "$repo/state/uat/$stage/fix/1/fixer.log" ]] || die "(b) the refused round lost its fixer log"
  [[ ! -e "$repo/state/uat/$stage/fix/2/rejected-envelope.json" ]] || die "(b) the collected round 2 holds a rejected envelope"
  # The collection notice sets the claim beside the collected result.
  notices fixer_collected | jq -e --arg want "$want" '
    length == 2
    and (.[0] | .stage == "99-fixer" and .round == 1 and .claimed == "fixed" and .collected == "refused" and .reason == $want
         and (.summary | contains("claimed fixed") and contains("refused") and contains($want))
         and (.evidence | tostring | endswith("state/uat/99-fixer/fix/1")))
    and (.[1] | .round == 2 and .claimed == "fixed" and .collected == "fixed" and .reason == null)' >/dev/null \
    || die "(b) the fixer_collected notices do not separate claim and collection: $(notices fixer_collected)"
  # Nothing outside the two retained envelope copies quotes an envelope value.
  local hits
  hits="$(grep -rl "$sentinel" "$repo/state" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$case_dir/tick.log" 2>/dev/null \
    | grep -v -e "/state/uat/$stage/fix/1/rejected-envelope.json\$" -e "/state/uat/$stage/fix/2/stale-envelope.json\$" || true)"
  [[ -z "$hits" ]] || die "(b) an envelope value surfaced in $(tr '\n' ' ' <<<"$hits")"
  [[ "$(git -C "$repo" show dev:output | tail -n 1)" == 'fix round 2' ]] || die "(b) the landed output is not round 2's repair"
  [[ -n "$package_python" ]] || die "(b) no python with jsonschema and yaml to validate the state"
  "$package_python" - "$root/schemas/state.yaml.json" "$yaml" <<'PY' || die "(b) the state schema does not accept the final state or a collection carrying a reason and envelope"
import json, sys, yaml, jsonschema
validator = jsonschema.Draft202012Validator(json.load(open(sys.argv[1])))
state = yaml.safe_load(open(sys.argv[2]))
assert not list(validator.iter_errors(state))
row = state["stages"][0]
row["fix_loop"] = dict(row.get("fix_loop") or {}, state="open", opened_at="2026-11-30T12:20:00Z", rounds_limit=9,
                       allowance_tokens=3000000, spend_tokens=0, reason=None,
                       collection=dict(outcome="refused", candidate=None, timed_out=False,
                                       reason="not accepted with status fixed: notes",
                                       envelope="state/uat/99-fixer/fix/1/rejected-envelope.json"))
assert not list(validator.iter_errors(state))
PY
}

# Case c: the fixer_finished notice labels the status it read as a claim.
case_c_claim() {
  local dir="$scratch/c" envelope_path
  mkdir -p "$dir/repo/state/fixers"
  envelope_path="$dir/repo/state/fixers/01-claim.json"
  python3 - "$root/scripts/lib" "$dir/repo" "$envelope_path" <<'PY' || die "(c) the fixer_finished notice does not label the claim"
import json, os, sys, time
sys.path.insert(0, sys.argv[1])
import lifecycle_events as lifecycle
repo, envelope = sys.argv[2], sys.argv[3]
doc = dict(role="fixer", pid=10, agent_id="10-one", started_at="2026-10-25T10:00:00Z",
           card_path="stage-cards/01-claim.md", log_path="state/logs/01-claim-fixer.log")
lifecycle.agent_event(repo, dict(doc, agent_id="10-none"), finished=True)
open(envelope, "w").write('{"status":"fixed"}')
lifecycle.agent_event(repo, doc, finished=True)
found = {}
for name in os.listdir(os.path.join(os.environ["AUTOMETTA_HOME"], "lifecycle-events")):
    record = json.load(open(os.path.join(os.environ["AUTOMETTA_HOME"], "lifecycle-events", name)))
    if record["kind"] == "fixer_finished":
        found[record["agent_id"]] = record
claimed, unknown = found["10-one"], found["10-none"]
assert claimed["result"] == "fixed", claimed
assert claimed["summary"] == "Fixer finished: claimed fixed; collection pending", claimed["summary"]
assert unknown["result"] == "unknown", unknown
assert unknown["summary"] == "Fixer finished: unknown; process exited without a fresh verdict; success is unconfirmed", unknown["summary"]
PY
}

# Case d: the rendered fixer prompt states the accepted keys and types.
case_d_prompt() {
  local prompt prefix line
  prompt="$(
    script_dir="$root/scripts" role=fixer AUTOMETTA_FIX_VERDICT=fixture AUTOMETTA_FIX_BASE=base AUTOMETTA_FIX_START=start AUTOMETTA_FIX_ROUND=1
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/; /^render_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    render_prompt "$root" "$root/stage-cards/327-fixer-collection-refusal-reason.md" fixture 90-fixture fixture None
  )" || die "(d) the fixer prompt did not render"
  prefix="${prompt%%$'\n## This dispatch\n'*}"
  [[ "$prefix" != "$prompt" ]] || die "(d) the rendered prompt has no dispatch heading"
  for line in \
    'The tick checks the envelope against schemas/fix-envelope.json before it accepts the round. A key not listed for your status, or a value of another type, refuses the whole envelope and the round'"'"'s work is not collected.' \
    'With `fixed`, write only stage_id, round, fixer_identity, started_from, status and criteria. Do not add notes, validation, disputes, blocked_reason or any other key.' \
    'With `dispute`, write only stage_id, round, fixer_identity, started_from, status and disputes, optionally with criteria, notes and validation. notes is an array of strings. validation is an array of objects, each with command and observed.' \
    'With `blocked`, write only stage_id, round, fixer_identity, started_from, status and blocked_reason.'; do
    grep -Fxq -- "$line" <<<"$prefix" || die "(d) the fixer prompt lacks the line: $line"
  done
}

all_cases=(a-reason b-collect c-claim d-prompt)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for name in "${selected[@]}"; do
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
(( ${#reasons[@]} == 0 )) || fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
complete=false
(( ${#selected[@]} == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 327-fixer-collection-refusal-reason: a refused fixer round keeps its reason and envelope (4 cases)\n'
else
  printf 'PASS (partial: %s): 327-fixer-collection-refusal-reason\n' "${selected[*]}"
fi
