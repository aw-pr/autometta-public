#!/usr/bin/env bash
# Frozen contract for stage card 200. An orchestration chat starts a fixer
# with `phat-controller.sh fix`: in the stage's standing run worktree on the
# preserved commit, in the worker's family and sandbox, registered and logged
# as role fixer, behind every gate a worker dispatch passes, and touching no
# stage property but its own four. Readers of the registry, the cost log and
# the lifecycle records accept the role.
#
# Every case builds its own throwaway subscriber and drives the real scripts.
# A stub op-fetch on PATH stands in for the agent (it records its argv and
# prompt, then sleeps), and the quota gate and network preflight are stood in
# for by redefining them in the shell that sources phat-controller.sh.
#
# Usage: fixer-role-contract-smoke.sh [case]
#   case: one case name, or a prefix (a, b, g, h, i, j, k, l, s, w) to run
#         every case that starts with it.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
cleanup() {
  local p
  if [[ -f "$scratch/pids" ]]; then
    while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  fi
  rm -rf "$scratch"
}
trap cleanup EXIT
only="${1:-}"
fail() { printf 'FAIL: 200-fixer-role: %s\n' "$1" >&2; exit 1; }

# status --repo resolves its target through the controller's subscriber registry.
mkdir -p "$scratch/controller/subscribers"
printf 'repo_path: "%s"\nenabled: true\n' "$scratch/k-readers/repo" >"$scratch/controller/subscribers/subscriber.yaml"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/200-fixer-role.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_REPAIR_SESSION=alice FIXER_CAPTURE_DIR="$scratch/capture"
mkdir -p "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$HOME" "$FIXER_CAPTURE_DIR" "$scratch/bin"
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$FIXER_CAPTURE_DIR/../pids"
for a in "$@"; do printf '%s\n' "$a"; done >"$FIXER_CAPTURE_DIR/$$.argv"
printf '%s' "${@: -1}" >"$FIXER_CAPTURE_DIR/$$.prompt"
sleep "${FIXER_STUB_SLEEP:-20}"
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { [[ -z "${STUB_QUOTA_REFUSE:-}" ]]; }
network_preflight_ok() { [[ -z "${STUB_NETWORK_FAIL:-}" ]]; }

die() { printf '%s\n' "$1" >&2; exit 1; }
ctl() { "$root/bin/autometta" phat-controller "$@"; }
stage=99-fixer
worker_id='GPT-6.2 Astra <gpt-6-2-astra@local>'

# A subscriber whose stage failed verification, with its preserved commit on a
# wip branch, the run worktree standing on it, a FAIL verdict and a budget.
fixture() {
  local attempt="${1:-1}" extra="${2:-}"
  repo="$scratch/$case_name/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  claim="$repo/state/repair-claims/$stage.json"
  form="$scratch/$case_name/form.json"
  brief="$scratch/$case_name/brief.md"
  out="$scratch/$case_name/fix.out"
  mkdir -p "$repo"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** %s\n- **Recovery attempts:** 10\n%s\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
    "$worker_id" "$attempt" "$extra" >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  git -C "$work" add output
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" branch "wip/$stage-attempt-1" "$wip"
  jq -n --arg id "$stage" --arg base "$base" --arg wip "$wip" --arg w "$worker_id" \
    '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261128-120000",worker:$w,
    verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
    wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"output is wrong"}]}' >"$repo/state/verifiers/$stage.json"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  printf 'Look at the second line of output.\n' >"$brief"
  printf 'Original evidence.\n' >"$repo/state/uat/$stage/index.md"
}
take_claim() {
  ctl recovery-plan "$repo" "$stage" >"$form"
  ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
  if [[ "${1:-fixing}" == fixing ]]; then ctl repair-activity "$repo" "$stage" fixing "$form" >/dev/null; fi
}
field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
set_field() { STAGE="$stage" yq -i "(.stages[] | select(.id == strenv(STAGE))) |= ($1)" "$yaml"; }
captures() { find "$FIXER_CAPTURE_DIR" -name '*.argv' | wc -l | tr -d ' '; }
run_fix() {
  local status=0
  set +e
  ( main fix "$repo" "$stage" "$@" ) >"$out" 2>&1
  status=$?
  set -e
  return "$status"
}
await_capture() {
  local i
  for i in $(seq 1 60); do [[ "$(captures)" -ge 1 ]] && return 0; sleep 0.1; done
  return 1
}
snap() {
  {
    cat "$yaml" "$card" "$repo/state/budget.json"
    cat "$claim" 2>/dev/null || true
    git -C "$work" rev-parse HEAD 2>/dev/null || true
    git -C "$work" status --porcelain 2>/dev/null || true
    find "$repo/state/uat" "$repo/state/active-agents" "$repo/state/fixers" "$repo/state/logs" 2>/dev/null | sort || true
  } | shasum
}
live_pid() { sleep 30 >/dev/null 2>&1 & printf '%s\n' "$!" >>"$scratch/pids"; printf '%s\n' "$!"; }

# fix exits 3, changes nothing and starts nothing.
expect_refusal() {
  local label="$1" before rc=0
  shift
  before="$(snap)"
  run_fix "$@" || rc=$?
  [[ "$rc" == 3 ]] || die "$label: fix exited $rc, not 3: $(tail -n 1 "$out")"
  [[ "$(snap)" == "$before" ]] || die "$label: fix changed state, the card, the claim or the worktree"
  [[ "$(captures)" == 0 ]] || die "$label: fix started a dispatch"
}

case_a_start() {
  fixture; take_claim
  local before_row now pid argv prompt entry rc=0
  before_row="$(yq -o=json '.stages[0]' "$yaml")"
  now="$(date +%s)"
  run_fix "$brief" || rc=$?
  [[ "$rc" == 0 ]] || die "fix exited $rc on an eligible stage: $(tail -n 1 "$out")"
  await_capture || die "fix started no dispatch"
  [[ "$(captures)" == 1 ]] || die "fix started $(captures) dispatches"
  pid="$(field .fixer_pid)"
  [[ "$pid" =~ ^[0-9]+$ ]] || die "fixer_pid not recorded ($pid)"
  grep -qx "$pid" "$out" || grep -q "\b$pid\b" "$out" || die "fix did not print the pid"
  grep -qF "state/logs/$stage-fixer.log" "$out" || die "fix did not print the fixer log path"
  grep -qF "state/fixers/$stage.json" "$out" || die "fix did not print the envelope path"
  argv="$FIXER_CAPTURE_DIR/$pid.argv"; prompt="$FIXER_CAPTURE_DIR/$pid.prompt"
  [[ -s "$argv" ]] || die "the recorded fixer_pid is not the dispatched process"
  grep -qx exec "$argv" || die "the fixer is not a codex exec dispatch"
  grep -A1 -x -- '-C' "$argv" | grep -qx "$work" || die "the fixer does not run in the run worktree"
  grep -A1 -x -- '--sandbox' "$argv" | grep -qx workspace-write || die "the fixer is not under workspace-write"
  ! grep -q 'lesson-receipts' "$argv" || die "the fixer dispatch hands over to lesson receipts"
  for needle in "stage-cards/$stage.md" "state/verifiers/$stage.json" "state/uat/$stage/fix/1/brief.md" "$wip" \
                "state/fixers/$stage.json" fixed dispute blocked; do
    grep -qF -- "$needle" "$prompt" || die "the fixer prompt does not name $needle"
  done
  entry="$(grep -l '"role": *"fixer"' "$repo"/state/active-agents/*.json 2>/dev/null | head -n 1 || true)"
  [[ -n "$entry" ]] || die "no registry entry with role fixer"
  jq -e --arg log "state/logs/$stage-fixer.log" '.log_path | endswith($log)' "$entry" >/dev/null \
    || die "the registry entry does not log to state/logs/$stage-fixer.log"
  jq -n --argjson a "$before_row" --argjson b "$(yq -o=json '.stages[0]' "$yaml")" \
    '[($a + $b) | keys[] | select($a[.] != $b[.])] | sort' >"$scratch/$case_name/changed"
  jq -e '. == ["fixer_identity","fixer_pid","fixer_round","fixer_started_at"]' "$scratch/$case_name/changed" >/dev/null \
    || die "fix changed stage properties $(jq -c . "$scratch/$case_name/changed")"
  [[ "$(field .fixer_round)" == 1 && "$(field .fixer_identity)" == "$worker_id" ]] || die "fixer_round or fixer_identity wrong"
  [[ "$(yq -r '.current_stage' "$yaml")" == null ]] || die "fix set current_stage"
  cmp -s "$brief" "$repo/state/uat/$stage/fix/1/brief.md" || die "the brief was not copied to the round directory"
  (( $(jq -r '.expires_at' "$claim") >= now + 300 + 1800 - 5 )) || die "the claim lease was not extended to the wall-clock plus 30 minutes"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" && -L "$work/state" ]] || die "the run worktree left the preserved commit or lost its state link"
}

case_a_restore() {
  fixture; take_claim
  git -C "$repo" worktree remove --force "$work"
  local rc=0
  run_fix || rc=$?
  [[ "$rc" == 0 ]] || die "fix exited $rc with the run worktree gone: $(tail -n 1 "$out")"
  [[ "$(git -C "$work" rev-parse HEAD 2>/dev/null)" == "$wip" && -L "$work/state" ]] || die "the run worktree was not restored on the preserved commit"
  await_capture || die "no fixer started after the restore"
}

case_a_own_limit() {
  fixture 10; take_claim
  local rc=0
  run_fix || rc=$?
  [[ "$rc" == 0 && "$(field .fixer_round)" == 1 ]] || die "fix refused a stage whose implementation attempts are spent: $(tail -n 1 "$out")"
  kill "$(field .fixer_pid)" 2>/dev/null || true
  case_name="${case_name}-2"; mkdir -p "$scratch/$case_name"; rm -f "$FIXER_CAPTURE_DIR"/*
  fixture; set_field '.fixer_round = 9'; take_claim
  rc=0
  run_fix || rc=$?
  [[ "$rc" == 0 && "$(field .fixer_round)" == 10 ]] || die "fix refused round 10 of 10: $(tail -n 1 "$out")"
}

case_b_status() { fixture; set_field '.status = "stalled" | del(.verifier_artefact)'; rm "$repo/state/verifiers/$stage.json"; take_claim; expect_refusal "(b) stalled stage"; }
case_b_preserved() { fixture; set_field 'del(.wip_commit) | del(.wip_branch)'; take_claim; expect_refusal "(b) no preserved commit"; }
case_b_dirty() { fixture; take_claim; echo drift >>"$work/output"; expect_refusal "(b) dirty run worktree"; }
case_b_live() { fixture; take_claim; local p; p="$(live_pid)"; set_field ".verifier_pid = $p"; expect_refusal "(b) live verifier"; }
case_b_no_claim() { fixture; expect_refusal "(b) no claim"; }
case_b_other_claim() { fixture; take_claim; AUTOMETTA_REPAIR_SESSION=bob expect_refusal "(b) claim of another session"; }
case_b_expired_claim() { fixture; take_claim; yq -i -o=json '.expires_at = 1' "$claim"; expect_refusal "(b) expired claim"; }
case_b_investigating() { fixture; take_claim investigating; expect_refusal "(b) claim still investigating"; }
case_b_verifier_cap() { fixture; set_field '.verifier_attempts = 3'; take_claim; expect_refusal "(b) verifier attempt cap spent"; }
case_b_rounds() { fixture; set_field '.fixer_round = 10'; take_claim; expect_refusal "(b) fixer rounds at the limit"; }
case_b_active() {
  fixture; take_claim
  yq -i '.stages += [{"id":"100-other","status":"in_progress"}] | .current_stage = "100-other"' "$yaml"
  expect_refusal "(b) another stage in progress"
}
case_b_brief() { fixture; take_claim; expect_refusal "(b) unreadable brief" "$scratch/no-such-brief.md"; }
case_b_halted() { fixture; take_claim; yq -i -o=json '.halted = true' "$repo/state/budget.json"; expect_refusal "(b) halted budget"; }
case_b_quota() { fixture; take_claim; STUB_QUOTA_REFUSE=1 expect_refusal "(b) quota gate refuses"; }
case_b_network() { fixture; take_claim; STUB_NETWORK_FAIL=1 expect_refusal "(b) network preflight fails"; }

case_g_route() {
  fixture
  local fixer worker verifier
  worker="$(unset AUTOMETTA_CODEX_MODE; AUTOMETTA_CODEX_MODE_WORKER=api costlog_auth_route "$repo" codex worker)"
  verifier="$(unset AUTOMETTA_CODEX_MODE; AUTOMETTA_CODEX_MODE_WORKER=api costlog_auth_route "$repo" codex verifier)"
  fixer="$(unset AUTOMETTA_CODEX_MODE; AUTOMETTA_CODEX_MODE_WORKER=api costlog_auth_route "$repo" codex fixer)"
  [[ "$worker" == api && "$verifier" == subscription ]] || die "(g) fixture: worker route $worker, verifier route $verifier"
  [[ "$fixer" == api ]] || die "(g) a fixer cost row resolved route $fixer, not the worker's api route"
}

case_h_tick() {
  fixture; take_claim
  local p
  p="$(live_pid)"
  set_field ".fixer_pid = $p | .fixer_round = 1 | .fixer_identity = \"$worker_id\" | .fixer_started_at = \"2026-01-01T00:02:00Z\""
  spawn_worker_for_stage() { echo worker >>"$scratch/$case_name/spawns"; }
  spawn_verifier_for_stage() { echo verifier >>"$scratch/$case_name/spawns"; }
  _process_repo_locked "$repo" "" >/dev/null 2>&1 || true
  _process_repo_locked "$repo" "" >/dev/null 2>&1 || true
  [[ ! -s "$scratch/$case_name/spawns" && "$(captures)" == 0 ]] || die "(h) a tick fire dispatched during a live fixer"
  [[ "$(field .status)" == verifier_failed && "$(field .fixer_pid)" == "$p" ]] || die "(h) a tick fire changed the stage under a live fixer ($(field .status))"
  kill -0 "$p" 2>/dev/null || die "(h) a tick fire killed the fixer"
  [[ "$(git -C "$work" rev-parse HEAD 2>/dev/null)" == "$wip" && -L "$work/state" ]] || die "(h) a tick fire removed or moved the run worktree"
}

case_i_reassess() {
  fixture
  local p rc=0
  p="$(live_pid)"
  set_field ".fixer_pid = $p | .fixer_round = 1"
  ctl recovery-plan "$repo" "$stage" | jq --arg e "state/uat/$stage/index.md" \
    '.route="evidence" | .diagnosis="evidence only" | .evidence=$e' >"$form"
  ctl reassess "$repo" "$stage" "$form" >"$out" 2>&1 || rc=$?
  [[ "$rc" != 0 ]] || die "(i) reassess accepted while a fixer is live"
  grep -q 'fixer_pid' "$out" || die "(i) the refusal does not name fixer_pid: $(tail -n 1 "$out")"
  [[ "$(field .status)" == verifier_failed ]] || die "(i) reassess changed the stage"
}

case_j_lifecycle() {
  fixture
  local p events="$AUTOMETTA_HOME/lifecycle-events"
  sleep 3 & p=$!
  "$root/scripts/register-agent.sh" "$repo" "$p" fixer codex "$worker_id" "$card" "$repo/state/logs/$stage-fixer.log" 300 "$work" >/dev/null 2>&1 \
    || die "(j) register-agent refused role fixer"
  grep -lq '"kind": *"fixer_started"' "$events"/*.json 2>/dev/null || die "(j) no fixer_started record"
  wait "$p" 2>/dev/null || true
  sleep 1
  mkdir -p "$repo/state/fixers"
  jq -n --arg id "$stage" '{stage_id:$id,status:"dispute"}' >"$repo/state/fixers/$stage.json"
  "$root/scripts/heartbeat.sh" "$repo" >/dev/null 2>&1 || true
  local finished
  finished="$(grep -l '"kind": *"fixer_finished"' "$events"/*.json 2>/dev/null | head -n 1 || true)"
  [[ -n "$finished" ]] || die "(j) no fixer_finished record after the fixer exited"
  jq -e '.result == "dispute"' "$finished" >/dev/null || die "(j) fixer_finished result is $(jq -r .result "$finished"), not the envelope's dispute"
}

case_k_readers() {
  fixture
  local p
  p="$(live_pid)"
  "$root/scripts/register-agent.sh" "$repo" "$p" fixer codex "$worker_id" "$card" "$repo/state/logs/$stage-fixer.log" 300 "$work" >/dev/null 2>&1 \
    || die "(k) register-agent refused role fixer"
  jq -cn --arg ts "$(date -u +%FT%TZ)" --arg id "$stage" --arg w "$worker_id" \
    '{ts:$ts,repo:"repo",stage_id:$id,role:"fixer",identity:$w,tier:"T1",auth_route:"subscription",model:"gpt-6.2-astra",
      input_tokens:100,cached_input_tokens:50,output_tokens:10,total_tokens:160,result:"pass"}' >>"$repo/state/cost-log.jsonl"
  "$root/scripts/heartbeat.sh" "$repo" >/dev/null 2>&1 || die "(k) heartbeat.sh failed with a fixer entry"
  "$root/scripts/status.sh" --repo "$repo" >/dev/null 2>&1 || die "(k) status.sh failed with a fixer entry"
  printf '{"families":{}}\n' >"$scratch/$case_name/quota.json"
  mkdir -p "$AUTOMETTA_HOME/subscribers"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/subscriber.yaml"
  "$root/scripts/fleet-watch.sh" --json --quota-json "$scratch/$case_name/quota.json" | jq -e '.repos | length == 1' >/dev/null 2>&1 \
    || die "(k) fleet-watch.sh failed with a fixer entry"
  "$root/scripts/aggregate-dashboard.sh" --only "$repo" --out-dir "$scratch/$case_name/dash" >/dev/null 2>&1 \
    || die "(k) aggregate-dashboard.sh failed with a fixer row"
  jq -e '.repos[0].spend.by_role | any(.role == "fixer")' "$scratch/$case_name/dash/data.json" >/dev/null \
    || die "(k) the dashboard's by_role has no fixer row"
  python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import wakeups as w; k={"fixer_started","fixer_finished"}; sys.exit(0 if k <= w.KINDS and not k & w.ACTION_KINDS else 1)' \
    "$root/scripts/lib" 2>/dev/null || die "(k) wakeups.py does not hold fixer_started and fixer_finished as routine kinds"
  kill "$p" 2>/dev/null || true
  set_field '.fixer_pid = null | .fixer_round = 1 | .fixer_identity = "x" | .fixer_started_at = null | .fixer_tokens = 5'
  "$root/scripts/requeue-stage.sh" --keep-budget "$repo" "$stage" >/dev/null 2>&1 || die "(k) requeue-stage.sh failed"
  [[ "$(yq -o=json '.stages[0] | [.fixer_pid, .fixer_round, .fixer_identity, .fixer_started_at, .fixer_tokens] | map(select(. != null)) | length' "$yaml")" == 0 ]] \
    || die "(k) requeue-stage.sh left fixer properties on the stage"
}

case_l_family() {
  fixture 1 '- **Fixer:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>'
  take_claim
  local rc=0
  run_fix || rc=$?
  [[ "$rc" != 0 ]] || die "(l) fix accepted a Fixer line of another family"
  [[ "$(captures)" == 0 && "$(field .fixer_pid)" == null ]] || die "(l) a Fixer of another family was started"
  local lint_card="$scratch/$case_name/lint.md" lint_out
  lint_with() {
    grep -v '^- \*\*Fixer:\*\* Claude' "$card" | sed "s/^- \*\*Recovery attempts:\*\* 10$/- **Recovery attempts:** 10\\
$1/" >"$lint_card"
    "$root/scripts/card-lint.sh" "$lint_card" 2>&1 || true
  }
  lint_out="$(lint_with '- **Fixer:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>')"
  grep -q 'Fixer' <<<"$lint_out" || die "(l) card-lint did not report a Fixer of another family"
  lint_out="$(lint_with '- **Fixer effort:** xhigh')"
  grep -q 'Fixer effort' <<<"$lint_out" || die "(l) card-lint did not report Fixer effort xhigh without approval"
  lint_out="$(lint_with "- **Fixer:** $worker_id")"
  ! grep -q 'Fixer' <<<"$lint_out" || die "(l) card-lint reported a Fixer line in the worker's family"
}

case_s_schemas() {
  fixture
  local py=python3
  "$py" -c 'import jsonschema, yaml' 2>/dev/null || py="$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"
  "$py" - "$root/schemas/state.yaml.json" "$root/schemas/fix-envelope.json" "$yaml" "$wip" <<'PY' 2>"$scratch/$case_name/py.err" || die "(s) $(tail -n 1 "$scratch/$case_name/py.err")"
import copy, json, sys, yaml, jsonschema
state_schema, envelope_path, state_path, wip = sys.argv[1:]
def errors(schema, doc):
    return len(list(jsonschema.Draft202012Validator(schema).iter_errors(doc)))
schema = json.load(open(state_schema))
state = yaml.safe_load(open(state_path))
base = errors(schema, state)
good = copy.deepcopy(state)
good["stages"][0].update(fixer_pid=123, fixer_identity="GPT-6.2 Astra <gpt-6-2-astra@local>",
                         fixer_started_at="2026-01-01T00:02:00Z", fixer_round=1, fixer_tokens=0)
nulls = copy.deepcopy(state)
nulls["stages"][0].update(fixer_pid=None, fixer_started_at=None, fixer_round=2)
bad = copy.deepcopy(good)
bad["stages"][0]["fixer_round"] = 0
if errors(schema, good) != base or errors(schema, nulls) != base:
    sys.exit("state schema rejects the fixer properties")
if errors(schema, bad) <= base:
    sys.exit("state schema accepts fixer_round 0")
try:
    env = json.load(open(envelope_path))
except OSError:
    sys.exit("schemas/fix-envelope.json is missing")
head = dict(stage_id="99-fixer", round=1, fixer_identity="GPT-6.2 Astra <gpt-6-2-astra@local>", started_from=wip)
cmd = dict(command="bash check.sh", observed="exit 1")
fixed = dict(head, status="fixed", criteria=[dict(criterion="1", red=cmd, defect_class="off by one",
             swept=[dict(member="last line", command="bash check.sh 2", observed="exit 0")], green=dict(cmd, observed="exit 0"))])
dispute = dict(head, status="dispute", disputes=[dict(criterion="1", claim="the test is wrong", evidence="see log")])
blocked = dict(head, status="blocked", blocked_reason="tool missing")
for name, doc in (("fixed", fixed), ("dispute", dispute), ("blocked", blocked)):
    if errors(env, doc):
        sys.exit("fix envelope schema rejects a valid " + name + " envelope")
for name, doc in (("an unknown property", dict(blocked, notes="x")), ("an unknown status", dict(blocked, status="done")),
                  ("a short started_from", dict(blocked, started_from="abc123")), ("fixed with no criteria", dict(fixed, criteria=[]))):
    if not errors(env, doc):
        sys.exit("fix envelope schema accepts " + name)
PY
}

case_w_worker() {
  fixture
  set_field '.status = "in_progress"'
  local pid rc=0
  pid="$("$root/scripts/spawn-worker.sh" "$card" "$repo" "$work" 2>"$out")" || rc=$?
  [[ "$rc" == 0 && "$pid" =~ ^[0-9]+$ ]] || die "(w) the ordinary worker spawn failed ($rc): $(tail -n 1 "$out")"
  await_capture || die "(w) the ordinary worker spawn reached no dispatch"
  [[ "$(field .worker_pid)" == "$pid" && "$(yq -r .current_stage "$yaml")" == "$stage" ]] || die "(w) the worker spawn no longer writes worker_pid and current_stage"
  [[ "$(field .worker_dispatch_id)" == "worker:"* ]] || die "(w) the worker spawn no longer writes worker_dispatch_id"
  grep -l '"role": *"worker"' "$repo"/state/active-agents/*.json >/dev/null 2>&1 || die "(w) the worker is not registered as role worker"
  grep -q 'lesson-receipts' "$FIXER_CAPTURE_DIR/$pid.argv" || die "(w) the worker spawn no longer hands over to lesson receipts"
}

all_cases=(a-start a-restore a-own-limit b-status b-preserved b-dirty b-live b-no-claim b-other-claim b-expired-claim
  b-investigating b-verifier-cap b-rounds b-active b-brief b-halted b-quota b-network g-route h-tick i-reassess
  j-lifecycle k-readers l-family s-schemas w-worker)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  rm -rf "$FIXER_CAPTURE_DIR"; mkdir -p "$FIXER_CAPTURE_DIR" "$scratch/$name"
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 200-fixer-role: fix starts a gated fixer in the run worktree and the readers accept the role (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 200-fixer-role\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
