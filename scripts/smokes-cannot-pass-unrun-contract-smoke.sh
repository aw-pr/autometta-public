#!/usr/bin/env bash
# Frozen contract test for stage card 416: a dashboard smoke that cannot run
# does not report a pass, and three tick guards refuse as documented. Offline;
# every tick runs in a disposable controller home with a stub launcher.
# Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/416-smokes-cannot-pass-unrun.md
fail() { echo "FAIL: 416-smokes-cannot-pass-unrun: $*" >&2; exit 1; }
dashboards=(dashboard-clock dashboard-liveness)
bare_path=/usr/bin:/bin

case_no_node() {
  local name rc
  [[ -z "$(PATH="$bare_path" command -v node || true)" ]] || fail "no_node: $bare_path holds node, so the case cannot hide it"
  for name in "${dashboards[@]}"; do
    rc=0
    PATH="$bare_path" bash "$root/scripts/$name-smoke.sh" >"$scratch/out" 2>&1 || rc=$?
    [[ "$rc" == 77 ]] || fail "no_node: $name-smoke.sh exits $rc without node, want 77"
    [[ "$(cat "$scratch/out")" == "SKIP: node is not on PATH" ]] || fail "no_node: $name-smoke.sh prints '$(head -1 "$scratch/out")', want only the SKIP line"
  done
  grep -Eq '^# Exit .*\b77\b' "$root/scripts/dashboard-liveness-smoke.sh" || fail "no_node: the header of dashboard-liveness-smoke.sh lists its exits without 77"
}

case_with_node() {
  local name
  command -v node >/dev/null || fail "with_node: this seat has no node"
  for name in "${dashboards[@]}"; do
    bash "$root/scripts/$name-smoke.sh" >"$scratch/out" 2>&1 || fail "with_node: $name-smoke.sh fails with node: $(grep -m1 FAIL "$scratch/out" || true)"
    grep -q '^  PASS: ' "$scratch/out" || fail "with_node: $name-smoke.sh asserted nothing"
  done
}

# The runner behind `phat-controller.sh smokes`, on a repo holding one of them.
case_runner() {
  local name repo rc
  for name in "${dashboards[@]}"; do
    repo="$scratch/runner-$name"
    mkdir -p "$repo/scripts" "$repo/dashboard"
    git init -q -b dev "$repo"
    cp "$root/scripts/$name-smoke.sh" "$repo/scripts/"
    cp "$root/dashboard/dashboard.js" "$repo/dashboard/"
    rc=0
    ( export AUTOMETTA_HOME="$scratch/runner-home" PHAT_CONTROLLER_HOME="$scratch/runner-home"
      source "$root/scripts/phat-controller.sh"
      PATH="$bare_path"
      pc_run_offline_smokes "$repo" "$repo/log" ) >/dev/null 2>&1 || rc=$?
    grep -Fxq 'SKIP: node is not on PATH' "$repo/log" || fail "runner: $name-smoke.sh left no SKIP line in the log"
    (( rc != 0 )) || fail "runner: the offline runner counts a skipped $name-smoke.sh as a pass"
  done
}

# fixture NAME: a subscriber repo with one stage card and a stub launcher.
fixture() {
  repo="$scratch/$1/repo" home="$scratch/$1/home" calls="$scratch/$1/calls"
  mkdir -p "$repo/state/envelopes" "$repo/state/logs" "$repo/state/verifiers" "$repo/stage-cards" "$home/subscribers" "$scratch/$1/user" "$scratch/$1/bin"
  printf 'repo_path: "%s"\nenabled: true\nweight: 1\n' "$repo" >"$home/subscribers/repo.yaml"
  for tool in op-fetch claude codex; do
    printf '#!/bin/sh\necho %s >>"%s"\n' "$tool" "$calls" >"$scratch/$1/bin/$tool"
    chmod +x "$scratch/$1/bin/$tool"
  done
  cat >"$repo/stage-cards/41-sample.md" <<'CARD'
# Stage card 41: Sample

## Metadata

- **Worker:** Claude Sonnet 5.6 <claude-sonnet-5-6@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Dispatch:** serial
CARD
  printf 'state/\n' >"$repo/.gitignore"
  git init -q -b dev "$repo"
  git -C "$repo" add -A
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm fixture
  cat >"$repo/state/budget.json" <<JSON
{"version":1,"token_cap_total":1000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,
 "clock_tick_cap":400,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,
 "halted":false,"halt_reason":null,"window_started_at":"$(date -u +%F)"}
JSON
}

# The tree under test without its network preflight, which would look up a host.
tick() {
  if [[ ! -d "$scratch/harness" ]]; then
    mkdir "$scratch/harness"
    cp -R "$root/bin" "$root/scripts" "$root/templates" "$root/schemas" "$root/op-refs.sh" "$scratch/harness/"
    rm "$scratch/harness/scripts/preflight-network.sh"
  fi
  ( cd "$scratch" && env -i PATH="${home%/home}/bin:$PATH" HOME="${home%/home}/user" TMPDIR="${TMPDIR:-/tmp}" \
      AUTOMETTA_HOME="$home" PHAT_CONTROLLER_HOME="$home" AI_QUOTA_DIR="$home/quota" AUTOMETTA_NOTIFY=0 \
      AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 \
      GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=Fixture GIT_AUTHOR_EMAIL=fixture@local \
      GIT_COMMITTER_NAME=Fixture GIT_COMMITTER_EMAIL=fixture@local \
      bash "$scratch/harness/scripts/tick.sh" ) >"${home%/home}/log" 2>&1 </dev/null || true
}

halted_for() {
  local got
  got="$(jq -r '"\(.halted) \(.halt_reason)"' "$repo/state/budget.json")"
  [[ "$got" == "true $2" ]] || fail "$1: the tick leaves the repo at '$got', want 'true $2'"
  [[ ! -s "$calls" ]] || fail "$1: the tick started $(head -1 "$calls")"
}

case_state_corrupt() {
  local backup
  for backup in none corrupt; do
    fixture "corrupt-$backup"
    printf 'not: [valid\n' >"$repo/state/state.yaml"
    [[ "$backup" == none ]] || printf 'also: [bad\n' >"$repo/state/state.yaml.bak"
    tick
    halted_for "state_corrupt ($backup backup)" state-corrupt
    [[ "$(cat "$repo/state/state.yaml")" == 'not: [valid' ]] || fail "state_corrupt ($backup backup): the tick rewrote state.yaml"
  done
}

case_bad_stage_id() {
  fixture bad-current
  printf 'version: 1\ncurrent_stage: "../escape"\nstages:\n  - {id: "../escape", status: in_progress}\n' >"$repo/state/state.yaml"
  tick
  halted_for "bad_stage_id (current)" invalid-stage-id
  fixture bad-pending
  printf 'version: 1\ncurrent_stage: null\nstages:\n  - {id: "../escape", status: pending}\n' >"$repo/state/state.yaml"
  tick
  halted_for "bad_stage_id (pending)" invalid-stage-id
}

# A finished worker whose run worktree has gone: no verifier reads the main
# checkout in its place.
case_missing_worktree() {
  local tree n
  for tree in absent present; do
    fixture "worktree-$tree"
    printf '{"stage_id":"41-sample","status":"pass","summary":"done"}\n' >"$repo/state/envelopes/41-sample.json"
    cat >"$repo/state/state.yaml" <<YAML
version: 1
current_stage: 41-sample
stages:
  - id: 41-sample
    status: in_progress
    base_branch: dev
    worker: "Claude Sonnet 5.6 <claude-sonnet-5-6@local>"
    verifier: "Claude Opus 5.6 <claude-opus-5-6@local>"
    started_at: "$(date -u +%FT%TZ)"
    worker_attempts: 1
    dispatch_base_tip: $(git -C "$repo" rev-parse HEAD)
YAML
    if [[ "$tree" == present ]]; then
      # The control: with its worktree the same stage does reach a verifier.
      git -C "$repo" worktree add -q -b autometta/41-sample "$repo-run-41-sample"
      ln -s "$repo/state" "$repo-run-41-sample/state"
      tick
      [[ "$(yq -r '.stages[0].verifier_attempts // 0' "$repo/state/state.yaml")" == 1 ]] || fail "missing_worktree: the control with a worktree reached no verifier: $(tail -1 "${home%/home}/log")"
      # The attempt is reserved before the spawn, so wait for the launcher too.
      for (( n = 0; n < 100; n++ )); do [[ ! -s "$calls" ]] || break; sleep 0.1; done
      [[ -s "$calls" ]] || fail "missing_worktree: the control with a worktree reserved an attempt and started no verifier: $(tail -1 "${home%/home}/log")"
    else
      tick
      halted_for missing_worktree dispatch-configuration-fault
      [[ "$(yq -r '.stages[0].verifier_attempts // 0' "$repo/state/state.yaml")" == 0 ]] || fail "missing_worktree: a verifier attempt was spent"
    fi
  done
}

cases=(no_node with_node runner state_corrupt bad_stage_id missing_worktree)
if (( $# > 0 )); then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "no such case: $1"
  cases=("$@")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 416-smokes-cannot-pass-unrun (${cases[*]})"
