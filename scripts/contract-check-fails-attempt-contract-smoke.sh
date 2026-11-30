#!/usr/bin/env bash
# Frozen contract for stage card 199. When the required contract check
# refuses a candidate tree that the dispatch base tree passes, the stage fails
# its attempt with a synthesised verdict and the repo keeps running. A check
# that cannot run, a base tree that fails it too, and a stage carrying a
# reassessment record still halt as a dispatch configuration fault, and a
# clean candidate still reaches its verifier.
#
# Each case builds its own throwaway subscriber with real git repositories,
# real queue admission (add-stage.sh), run worktrees cut by the tick and the
# tick's own fire function (_process_repo_locked), sourced from a copy of
# this autometta tree. The verifier spawn is the real spawn-verifier.sh (and
# spawn-verifier-panel.sh); op-fetch, codex, claude, agent-whoami and dig are
# stubs on PATH that record whether an agent was started. Only the worker,
# the provider quota windows and the quota snapshot are stood in for.
#
# Usage: contract-check-fails-attempt-contract-smoke.sh [case ...]
# Cases a, b, c, d, e, g follow criterion 1 of the card; f runs a and b,
# whose verifier and token assertions are criterion 1(f). No argument runs
# every case. Needs jq, yq and a Python with jsonschema and yaml.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
cleanup() {
  chmod -R u+w "$scratch" 2>/dev/null || true
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() {
  : >"$scratch/fail-reported"
  printf 'FAIL: 199-contract-check-fails-attempt: %s\n' "$1"
  exit 1
}

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/199-contract-check-fails-attempt.md
all_cases=(a b c d e g)
selected=()
if (( $# == 0 )); then
  selected=("${all_cases[@]}")
else
  for want in "$@"; do
    case "$want" in
      a|b|c|d|e|g) selected+=("$want") ;;
      f) selected+=(a b) ;;
      *) fail "unknown case '$want' (cases: a b c d e f g)" ;;
    esac
  done
fi

validator=""
for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
  if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then validator="$candidate"; break; fi
done
[[ -n "$validator" ]] || fail "setup: no python with jsonschema and yaml"
command -v jq >/dev/null && command -v yq >/dev/null || fail "setup: jq and yq must be on PATH"

# Two copies of the tree under test, made before anything else touches it:
# one intact, and one whose checker cannot be started (case c).
mark="AUTOMETTA-CONTRACT-"
tree="$scratch/autometta"
broken_tree="$scratch/autometta-broken"
for copy in "$tree" "$broken_tree"; do
  mkdir -p "$copy"
  rsync -a --exclude=/.git --exclude=/state "$root/" "$copy/"
done

stub_bin="$scratch/bin"
mkdir -p "$stub_bin"
cat >"$stub_bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf 'op-fetch %s\n' "$*" >>"$STUB_MARKS/verifier-started"
printf 'Total tokens: 4242\n'
exit 0
STUB
# A model turn (codex exec, claude -p) is an agent start; the quota probe's
# `codex app-server` is not.
cat >"$stub_bin/codex" <<'STUB'
#!/usr/bin/env bash
[[ "${1:-}" != exec ]] || printf 'codex %s\n' "$*" >>"$STUB_MARKS/agent-started"
exit 0
STUB
cat >"$stub_bin/claude" <<'STUB'
#!/usr/bin/env bash
for arg in "$@"; do
  [[ "$arg" != -p ]] || { printf 'claude %s\n' "$*" >>"$STUB_MARKS/agent-started"; break; }
done
exit 0
STUB
printf '#!/bin/sh\necho "Claude Fixture <claude-fixture@local>"\n' >"$stub_bin/agent-whoami"
printf '#!/bin/sh\necho 192.0.2.1\n' >"$stub_bin/dig"
chmod +x "$stub_bin"/*

export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_LOCAL_REFS="$scratch/no-local-refs.sh" AUTOMETTA_NOTIFY=0
export AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
export AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$scratch/codex-sessions"
export PATH="$stub_bin:$PATH"
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_CLAUDE_TRANSPORT AUTOMETTA_ROOT \
  AUTOMETTA_CLAUDE_MODE_VERIFIER AUTOMETTA_CODEX_MODE_VERIFIER \
  AUTOMETTA_CLAUDE_MODE_WORKER AUTOMETTA_CODEX_MODE_WORKER
mkdir -p "$HOME" "$AUTOMETTA_HOME/log" "$AUTOMETTA_CODEX_TRANSCRIPT_ROOTS"
: >"$AUTOMETTA_LOCAL_REFS"

stage=01-target
next=02-next
test_rel=tests/fixture-contract.sh
helper_rel=scripts/helper-smoke.sh
stale_verifier_tokens=777777

# One case: a fresh subscriber, a fresh TMPDIR, the tick sourced from the
# chosen tree. Everything below runs inside the case's own subshell.
open_case() {
  name="$1"
  autometta="$2"
  repo="$scratch/$name/repo"
  state="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  export STUB_MARKS="$scratch/$name/marks" TMPDIR="$scratch/$name/tmp"
  mkdir -p "$repo" "$STUB_MARKS" "$TMPDIR"
  checker="$autometta/scripts/check-contract-test-gate.sh"
  # shellcheck source=./tick.sh
  source "$autometta/scripts/tick.sh" || fail "($name) setup: could not source the tick"
  set -euo pipefail
  quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
  quota_write_repo_state() { return 0; }
  # The worker is a stand-in: it makes the case's planned change in the run
  # worktree, writes a passing envelope and a usage line, and has exited.
  spawn_worker_for_stage() {
    local card_path="$1" repo_root="$2" work_dir="$3" id pid
    id="$(basename "$card_path" .md)"
    : >"$STUB_MARKS/$id.worker-spawned"
    if [[ "$id" == "$stage" ]]; then
      worker_change "$work_dir"
      printf 'Total tokens: 1000\n' >"$repo_root/state/logs/$id-worker.log"
      jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["src/feature.txt"],notes:"fixture worker"}' \
        >"$repo_root/state/envelopes/$id.json"
    fi
    sleep 0 &
    pid=$!
    wait "$pid" 2>/dev/null || true
    state_apply_json "$repo_root/state/state.yaml" \
      '(.stages[] | select(.id == $id)).worker_pid = $pid' --arg id "$id" --argjson pid "$pid"
  }
}

fire() { _process_repo_locked "$repo" "" >>"$scratch/$name/tick.log" 2>&1 || true; }
st() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
top() { state_json "$state" | jq -r "$1 // empty"; }

write_card() {
  local id="$1" extra="$2" contract="$3"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>'
    printf '%s\n' '- **Worker:** Claude Fixture <claude-fixture@local>'
    printf '%s\n' '- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>' '- **Dispatch:** serial'
    [[ -z "$extra" ]] || printf '%s\n' "$extra"
    printf '\n## Deliverables\n\n1. `src/feature.txt`: the feature line.\n'
    printf '\n## Acceptance criteria\n\n1. The feature line reads `feature v2`.\n2. `bash %s` exits 0.\n' "$test_rel"
    [[ -z "$contract" ]] || printf '\n## Contract test\n\n- **Test file:** `%s`\n- **Assertions digest:** `%s`\n' "$test_rel" "$contract"
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$id.md"
}

# A subscriber with two queued stages: 01-target, which carries a frozen
# contract test, and 02-next, an independent card behind it.
build_subscriber() {
  local extra="$1" digest
  mkdir -p "$repo/stage-cards" "$repo/src" "$repo/tests"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  printf 'feature v1\n' >"$repo/src/feature.txt"
  printf '#!/usr/bin/env bash\n# %sBEGIN card=stage-cards/%s.md\n[[ "$(cat src/feature.txt)" == "feature v2" ]]\n# %sEND\n' \
    "$mark" "$stage" "$mark" >"$repo/$test_rel"
  digest="$("$checker" print "$repo/$test_rel")"
  [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || fail "($name) setup: no digest for the fixture test"
  declared_digest="$digest"
  write_card "$stage" "$extra" "$digest"
  write_card "$next" "" ""
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$state"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$budget"
  "$autometta/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$stage.md" >>"$scratch/$name/admit.log" 2>&1 \
    || fail "($name) setup: $stage was refused at admission"
  "$autometta/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$next.md" >>"$scratch/$name/admit.log" 2>&1 \
    || fail "($name) setup: $next was refused at admission"
}

# Fire 1 dispatches 01-target to the stand-in worker; its change is in place.
run_worker() {
  fire
  [[ "$(st "$stage" .status)" == in_progress ]] || fail "($name) setup: $stage was not dispatched ($(st "$stage" .status))"
  [[ -f "$STUB_MARKS/$stage.worker-spawned" ]] || fail "($name) setup: the stand-in worker did not run"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  base_tip="$(st "$stage" .dispatch_base_tip)"
  [[ -d "$work" && -n "$base_tip" ]] || fail "($name) setup: no run worktree or dispatch base tip"
}

# The checker's own verdict on a tree, as the precondition each case needs.
check_tree() {
  local dir="$1" rc=0
  (cd "$dir" && "$checker" --verify-card "$repo/stage-cards/$stage.md") >"$scratch/$name/check.out" 2>&1 || rc=$?
  printf '%s' "$rc"
}
check_base_tree() {
  local clone="$scratch/$name/base-clone" rc
  git clone -q "$repo" "$clone"
  git -C "$clone" checkout -q --detach "$base_tip"
  rc="$(check_tree "$clone")"
  rm -rf "$clone"
  printf '%s' "$rc"
}
expect_candidate_only_refusal() {
  [[ "$(check_tree "$work")" != 0 ]] || fail "($name) setup: the checker passed the candidate tree"
  [[ "$(check_base_tree)" == 0 ]] || fail "($name) setup: the checker refused the dispatch base tree"
}

schema_valid() {
  "$validator" -I - "$root/schemas/verifier.json" "$1" 2>"$scratch/$name/schema.err" <<'PY'
import json, sys, jsonschema
schema = json.load(open(sys.argv[1]))
errors = list(jsonschema.Draft202012Validator(schema).iter_errors(json.load(open(sys.argv[2]))))
for error in errors[:3]:
    print(list(error.path), error.message, file=sys.stderr)
sys.exit(1 if errors else 0)
PY
}

worktree_count() { git -C "$repo" worktree list --porcelain | grep -c '^worktree '; }

# Criterion 1(a), (b) and (f): the attempt fails, the repo goes on.
assert_attempt_failed() {
  local label="$1" offending="$2" artefact="$repo/state/verifiers/$stage.json" fails crit wip wip_sha
  [[ "$(st "$stage" .status)" == verifier_failed ]] \
    || fail "($label) the stage ended '$(st "$stage" .status)' (stall marker '$(st "$stage" .stall_marker)', halt '$(jq -r '.halt_reason // empty' "$budget")'), want verifier_failed"
  [[ -z "$(st "$stage" .stall_marker)" ]] || fail "($label) the stage carries stall marker '$(st "$stage" .stall_marker)'"
  [[ "$(jq -r '.halted' "$budget")" == false ]] || fail "($label) the budget file is halted ($(jq -r '.halt_reason // empty' "$budget"))"
  [[ -z "$(jq -r '.halt_reason // empty' "$budget")" ]] || fail "($label) the budget file carries halt_reason '$(jq -r '.halt_reason' "$budget")'"
  [[ -z "$(top .current_stage)" ]] || fail "($label) current_stage is still '$(top .current_stage)'"
  [[ -s "$artefact" ]] || fail "($label) no verifier artefact at state/verifiers/$stage.json"
  schema_valid "$artefact" || fail "($label) the artefact fails schemas/verifier.json: $(head -n 1 "$scratch/$name/schema.err")"
  [[ "$(jq -r '.stage_id' "$artefact")" == "$stage" ]] || fail "($label) the artefact names stage '$(jq -r '.stage_id' "$artefact")'"
  [[ "$(jq -r '.overall' "$artefact")" == FAIL ]] || fail "($label) the artefact's overall is '$(jq -r '.overall' "$artefact")', want FAIL"
  jq -r '.verifier_identity' "$artefact" | grep -qi 'contract' \
    || fail "($label) the artefact's identity '$(jq -r '.verifier_identity' "$artefact")' does not name the contract gate"
  fails="$(jq '[.criteria[] | select(.verdict == "FAIL")] | length' "$artefact")"
  [[ "$fails" == 1 ]] || fail "($label) the artefact has $fails FAIL criteria, want exactly 1"
  crit="$(jq -c '[.criteria[] | select(.verdict == "FAIL")][0]' "$artefact")"
  [[ "$(jq -r '.id' <<<"$crit")" == 3 ]] \
    || fail "($label) the failed check is criterion $(jq -r '.id' <<<"$crit"), want 3 (after the card's last acceptance criterion, 2)"
  jq -r '.evidence' <<<"$crit" | grep -qF 'check-contract-test-gate.sh' \
    || fail "($label) the failed criterion's evidence does not name the checker"
  jq -r '.evidence' <<<"$crit" | grep -qF -- "$offending" \
    || fail "($label) the failed criterion's evidence does not name $offending"
  [[ "$(jq -r '.failure_class // empty' <<<"$crit")" == implementation ]] \
    || fail "($label) the failed criterion's failure_class is '$(jq -r '.failure_class // empty' <<<"$crit")', want implementation"
  [[ -n "$(jq -r '.defect_class // empty' <<<"$crit")" ]] || fail "($label) the failed criterion has no defect_class"
  jq -r '.breaks // empty' <<<"$crit" | grep -qi 'contract test' \
    || fail "($label) the failed criterion's breaks '$(jq -r '.breaks // empty' <<<"$crit")' does not name the Contract test"
  wip="$(st "$stage" .wip_branch)"
  wip_sha="$(st "$stage" .wip_commit)"
  [[ -n "$wip" && -n "$wip_sha" ]] || fail "($label) the stage records no wip_branch and wip_commit"
  [[ "$(git -C "$repo" rev-parse --verify -q "refs/heads/$wip" || true)" == "$wip_sha" ]] \
    || fail "($label) the wip ref $wip does not exist at the recorded wip_commit"
  git -C "$repo" diff --name-only "$base_tip" "$wip_sha" | grep -qxF -- "$offending" \
    || fail "($label) the preserved commit does not carry the worker's change to $offending"
  [[ -z "$(git -C "$repo" ls-tree --name-only "$wip_sha" -- state)" ]] || fail "($label) the preserved commit carries the state link"
  [[ -L "$work/state" ]] || fail "($label) the run worktree's state link is gone"
  [[ "$(st "$stage" .verifier_attempts)" == 0 ]] \
    || fail "($label) verifier_attempts is '$(st "$stage" .verifier_attempts)', want the reserved attempt returned (0)"
  [[ "$(jq -r '.consecutive_failures' "$budget")" == 1 ]] \
    || fail "($label) consecutive_failures is $(jq -r '.consecutive_failures' "$budget"), want 1"
  [[ "$(worktree_count)" == 2 ]] || fail "($label) $(worktree_count) worktrees are registered, want 2 (the checkout and the run worktree)"
  [[ -z "$(ls -A "$TMPDIR")" ]] || fail "($label) a temporary checkout or file was left in TMPDIR: $(ls -A "$TMPDIR" | head -n 1)"
  # (f) no verifier ran and none was charged, although a stale verifier log
  # from an earlier attempt sits at the path the accounting falls back to.
  [[ ! -e "$STUB_MARKS/verifier-started" && ! -e "$STUB_MARKS/agent-started" ]] || fail "(f, $label) a verifier agent was started"
  [[ -z "$(st "$stage" .verifier_pid)" ]] || fail "(f, $label) a verifier_pid was recorded"
  [[ "$(st "$stage" .verifier_tokens)" == "" || "$(st "$stage" .verifier_tokens)" == 0 ]] \
    || fail "(f, $label) the stage records verifier_tokens $(st "$stage" .verifier_tokens)"
  [[ "$(jq -r '.tokens_spent' "$budget")" == 1000 ]] \
    || fail "(f, $label) the budget charged $(jq -r '.tokens_spent' "$budget") tokens, want the worker's 1000 alone"
  [[ -z "$(jq -r --arg id "$stage" 'select(.stage_id == $id and .role == "verifier") | .role' "$repo/state/cost-log.jsonl" 2>/dev/null || true)" ]] \
    || fail "(f, $label) a verifier cost-log line was written for a verifier that never ran"
  # The repo goes on: a later fire dispatches the next pending stage.
  fire
  [[ "$(st "$next" .status)" == in_progress && -f "$STUB_MARKS/$next.worker-spawned" ]] \
    || fail "($label) the next pending stage was not dispatched on a later fire ($next is '$(st "$next" .status)')"
  [[ "$(st "$stage" .status)" == verifier_failed ]] || fail "($label) the failed stage moved to '$(st "$stage" .status)' on the later fire"
}

# Criterion 1(c), (d) and (g): a dispatch configuration fault, as today.
assert_configuration_fault() {
  local label="$1"
  [[ "$(st "$stage" .status)" == stalled ]] || fail "($label) the stage ended '$(st "$stage" .status)', want stalled"
  [[ "$(st "$stage" .stall_marker)" == "dispatch_configuration_fault:verifier" ]] \
    || fail "($label) the stall marker is '$(st "$stage" .stall_marker)', want dispatch_configuration_fault:verifier"
  [[ "$(jq -r '.halted' "$budget")" == true ]] || fail "($label) the repo did not halt"
  jq -r '.halt_reason // empty' "$budget" | grep -q '^dispatch-configuration-fault' \
    || fail "($label) the halt reason is '$(jq -r '.halt_reason // empty' "$budget")', want dispatch-configuration-fault"
  [[ "$(st "$stage" .verifier_attempts)" == 0 ]] \
    || fail "($label) verifier_attempts is '$(st "$stage" .verifier_attempts)', want the reserved attempt returned (0)"
  [[ "$(jq -r '.consecutive_failures' "$budget")" == 0 ]] \
    || fail "($label) consecutive_failures is $(jq -r '.consecutive_failures' "$budget"), want 0 as today"
  [[ -z "$(top .current_stage)" ]] || fail "($label) current_stage is still '$(top .current_stage)'"
  [[ ! -e "$repo/state/verifiers/$stage.json" ]] || fail "($label) a verifier artefact was written"
  [[ ! -e "$STUB_MARKS/verifier-started" && ! -e "$STUB_MARKS/agent-started" ]] || fail "($label) a verifier agent was started"
}

plant_stale_verifier_log() {
  printf 'Total tokens: %s\n' "$stale_verifier_tokens" >"$repo/state/logs/$stage-verifier.log"
}

# (a) The candidate changes a frozen assertion of the card's named test.
case_a() {
  open_case a "$tree"
  worker_change() { sed -i.bak 's/feature v2/feature v3/' "$1/$test_rel" && rm -f "$1/$test_rel.bak"; }
  build_subscriber ""
  run_worker
  expect_candidate_only_refusal
  actual_digest="$("$checker" print "$work/$test_rel")"
  [[ "$actual_digest" != "$declared_digest" ]] || fail "(a) setup: the candidate's digest did not move"
  plant_stale_verifier_log
  fire
  assert_attempt_failed a "$test_rel"
  jq -r '.criteria[] | select(.verdict == "FAIL") | .evidence' "$repo/state/verifiers/$stage.json" \
    | grep -qF -- "$declared_digest" || fail "(a) the failed criterion's evidence does not carry the declared digest"
  jq -r '.criteria[] | select(.verdict == "FAIL") | .evidence' "$repo/state/verifiers/$stage.json" \
    | grep -qF -- "$actual_digest" || fail "(a) the failed criterion's evidence does not carry the actual digest"
}

# (b) The 191 case: the candidate adds a smoke that writes a literal BEGIN
# marker, so the tree carries a second frozen block. The card asks for a
# panel, so the refusal also crosses spawn-verifier.sh's exec into
# spawn-verifier-panel.sh.
case_b() {
  open_case b "$tree"
  worker_change() {
    mkdir -p "$1/scripts"
    printf '#!/usr/bin/env bash\ncat <<%s\n# %sBEGIN card=stage-cards/%s.md\n%s\n' "'TXT'" "$mark" "$stage" TXT >"$1/$helper_rel"
  }
  build_subscriber '- **Verifier panel:** true'
  run_worker
  expect_candidate_only_refusal
  plant_stale_verifier_log
  fire
  assert_attempt_failed b "$helper_rel"
}

# (c) The checker cannot be started in either tree: the tree's copy of the
# checker is not executable.
case_c() {
  open_case c "$broken_tree"
  worker_change() { printf 'feature v2\n' >"$1/src/feature.txt"; }
  build_subscriber ""
  chmod a-x "$checker"
  run_worker
  [[ ! -x "$checker" ]] || fail "(c) setup: the checker is still executable"
  fire
  assert_configuration_fault c
}

# (d) The dispatch base tree fails the check before any worker changed it:
# the frozen assertion moved on dev after the card recorded its digest.
case_d() {
  open_case d "$tree"
  worker_change() { printf 'feature v2\n' >"$1/src/feature.txt"; }
  build_subscriber ""
  sed -i.bak 's/feature v2/feature v4/' "$repo/$test_rel" && rm -f "$repo/$test_rel.bak"
  git -C "$repo" commit -qam 'dev moves the frozen assertion without its card'
  run_worker
  [[ "$(check_tree "$work")" != 0 ]] || fail "(d) setup: the checker passed the candidate tree"
  [[ "$(check_base_tree)" != 0 ]] || fail "(d) setup: the checker passed the dispatch base tree"
  fire
  assert_configuration_fault d
}

# (e) A clean candidate reaches its verifier as today.
case_e() {
  open_case e "$tree"
  worker_change() { printf 'feature v2\n' >"$1/src/feature.txt"; }
  build_subscriber ""
  run_worker
  [[ "$(check_tree "$work")" == 0 ]] || fail "(e) setup: the checker refused a clean candidate: $(tail -n 1 "$scratch/$name/check.out")"
  fire
  [[ "$(st "$stage" .status)" == in_progress ]] || fail "(e) a clean candidate ended '$(st "$stage" .status)' ($(st "$stage" .stall_marker)), want in_progress"
  [[ -s "$STUB_MARKS/verifier-started" ]] || fail "(e) a clean candidate's verifier was not started"
  [[ "$(st "$stage" .verifier_pid)" =~ ^[0-9]+$ ]] || fail "(e) no verifier_pid was recorded"
  [[ "$(st "$stage" .verifier_attempts)" == 1 ]] || fail "(e) verifier_attempts is '$(st "$stage" .verifier_attempts)', want 1"
  [[ "$(jq -r '.halted' "$budget")" == false ]] || fail "(e) the repo halted ($(jq -r '.halt_reason // empty' "$budget"))"
  [[ ! -e "$repo/state/verifiers/$stage.json" ]] || fail "(e) a verdict was written before the verifier returned"
}

# (g) A stage that carries a reassessment record keeps today's halt, even
# when its candidate fails the check and its dispatch base tree passes. The
# record is valid, so the reassessment guard admits the dispatch.
case_g() {
  open_case g "$tree"
  worker_change() {
    sed -i.bak 's/feature v2/feature v3/' "$1/$test_rel" && rm -f "$1/$test_rel.bak"
    git -C "$1" add "$test_rel"
    git -C "$1" commit -qm 'preserved candidate'
  }
  build_subscriber ""
  run_worker
  expect_candidate_only_refusal
  local candidate archive_rel archive card_sha handoff record
  candidate="$(git -C "$work" rev-parse HEAD)"
  archive_rel="state/uat/$stage/reassessments/fixture"
  archive="$repo/$archive_rel"
  mkdir -p "$archive"
  cp "$repo/stage-cards/$stage.md" "$archive/card.md"
  cp "$repo/state/envelopes/$stage.json" "$archive/worker.json"
  printf 'Fixture evidence for the reassessed candidate.\n' >"$archive/evidence.md"
  jq -n '{route:"evidence",diagnosis:"Fixture diagnosis.",episode:{report_sha256:null}}' >"$archive/decision.json"
  card_sha="$(shasum -a 256 <"$repo/stage-cards/$stage.md" | cut -d' ' -f1)"
  handoff="$(cd "$autometta/scripts" && python3 -c 'import sys; from pathlib import Path; from lib.reassessment import handoff_digest; print(handoff_digest(Path(sys.argv[1])))' "$archive")"
  record="$(jq -cn --arg c "$candidate" --arg s "$card_sha" --arg a "$archive_rel" --arg h "$handoff" \
    '{candidate:$c,card_sha256:$s,archive:$a,handoff_sha256:$h,verifier_floor:0,implementation_attempt:1,route:"evidence"}')"
  state_apply_json "$state" '(.stages[] | select(.id == $id)).reassessment = $r' --arg id "$stage" --argjson r "$record"
  guard_reassessment "$repo" "$state" "$stage" "$repo/stage-cards/$stage.md" dispatch >>"$scratch/$name/tick.log" 2>&1 \
    || fail "(g) setup: the reassessment record does not pass the dispatch guard"
  fire
  assert_configuration_fault g
}

ran=()
already_ran() {
  local done_case
  for done_case in ${ran[@]+"${ran[@]}"}; do [[ "$done_case" != "$1" ]] || return 0; done
  return 1
}
for c in "${selected[@]}"; do
  ! already_ran "$c" || continue
  rm -f "$scratch/fail-reported"
  set +e
  ( set -e; "case_$c" ) </dev/null
  rc=$?
  set -e
  if (( rc != 0 )); then
    [[ -e "$scratch/fail-reported" ]] || fail "($c) the case exited $rc before reaching a verdict (see the tick log)"
    exit 1
  fi
  ran+=("$c")
done
(( ${#ran[@]} > 0 )) || fail "no case ran"
# AUTOMETTA-CONTRACT-END

printf 'PASS: 199-contract-check-fails-attempt: cases %s\n' "$(IFS=' '; printf '%s' "${ran[*]}")"
