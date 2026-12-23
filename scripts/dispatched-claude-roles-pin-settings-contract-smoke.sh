#!/usr/bin/env bash
# Frozen contract for stage card 428. A dispatched Claude role runs without the
# advisor from the operator's settings and with one tool call at a time, and
# its dispatch says so.
#
# Usage: dispatched-claude-roles-pin-settings-contract-smoke.sh [CASE...]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/428-dispatched-claude-roles-pin-settings.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_MODE=subscription
export AUTOMETTA_CLAUDE_TRANSPORT=cli AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 AUTOMETTA_RESERVE_GATED=1
export AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
unset AUTOMETTA_{CLAUDE,CODEX}_MODE_{WORKER,VERIFIER} CLAUDE_CODE_{DISABLE_ADVISOR_TOOL,MAX_TOOL_USE_CONCURRENCY}
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$scratch/bin"

# As op-fetch does: the child gets a short list of variables, those named by
# --pass, and nothing else.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
keep=(PATH HOME TMPDIR)
while [[ $# -gt 0 && "$1" != -- ]]; do
  if [[ "$1" == --pass ]]; then keep+=("$2"); shift; fi
  shift
done
shift
child=("SEEN=$(cd "$(dirname "$0")/.." && pwd -P)/seen")
for name in "${keep[@]}"; do [[ -z "${!name+x}" ]] || child+=("$name=${!name}"); done
exec env -i "${child[@]}" "$@"
STUB
# Both agents write down their environment and leave.
cat >"$scratch/bin/claude" <<'STUB'
#!/usr/bin/env bash
{ printf 'cli=%s\n' "$(basename "$0")"; env; } >"$SEEN.part"
mv "$SEEN.part" "$SEEN"
STUB
cp "$scratch/bin/claude" "$scratch/bin/codex"
chmod +x "$scratch"/bin/*
export PATH="$scratch/bin:$PATH"

stage=01-card
repo="$scratch/repo"
card="$repo/stage-cards/$stage.md"
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
notice='claude-role settings: advisor=off tool-calls=one-at-a-time'
die() { printf 'FAIL: 428-dispatched-claude-roles-pin-settings: %s\n' "$1" >&2; exit 1; }

fixture() {
  rm -rf "$repo" "$scratch/seen"
  mkdir -p "$repo/stage-cards" "$repo/state/logs" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/referee"
  git init -qb dev "$repo"
  printf '# Stage card 01: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** %s\n- **Verifier panel:** false\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Budget\n\n- **Worker wall-clock:** 1 minutes\n- **Verifier wall-clock:** 1 minutes\n' \
    "$1" "$1" >"$card"
  printf 'version: 1\nstages:\n  - id: %s\n    status: in_progress\n' "$stage" >"$repo/state/state.yaml"
  git -C "$repo" add stage-cards
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm base
}

# dispatch NAME COMMAND...: run one real launch and wait for the agent to
# leave. A launch prints the agent's PID, and nothing else, on stdout. The
# failure-class question waits for its agent itself and prints nothing.
dispatch() {
  local name="$1" i pid rc=0 printed='^[1-9][0-9]*$'
  shift
  [[ " $* " != *" --classify "* ]] || printed='^$'
  rm -f "$scratch/seen"
  "$@" >"$scratch/pid" 2>"$scratch/said" || rc=$?
  [[ "$rc" == 0 ]] || die "$name: the launch exited $rc: $(tail -n 3 "$scratch/said")"
  pid="$(<"$scratch/pid")"
  [[ "$pid" =~ $printed ]] || die "$name: stdout is '$pid', expected to match $printed"
  for i in $(seq 1 200); do
    if [[ -f "$scratch/seen" ]] && { [[ -z "$pid" ]] || ! kill -0 "$pid" 2>/dev/null; }; then return 0; fi
    sleep 0.1
  done
  die "$name: no agent was started: $(tail -n 3 "$scratch/said")"
}

seen() { sed -n "s/^$1=//p" "$scratch/seen"; }

pinned() {
  local name="$1"
  [[ "$(seen cli)" == claude ]] || die "$name: started $(seen cli), not claude"
  [[ "$(seen CLAUDE_CODE_DISABLE_ADVISOR_TOOL)" == 1 ]] \
    || die "$name: the claude process has CLAUDE_CODE_DISABLE_ADVISOR_TOOL='$(seen CLAUDE_CODE_DISABLE_ADVISOR_TOOL)', expected '1'"
  [[ "$(seen CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY)" == 1 ]] \
    || die "$name: the claude process has CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY='$(seen CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY)', expected '1'"
  [[ "$(grep -cF "$notice" "$scratch/said" || true)" == 1 ]] \
    || die "$name: the dispatch does not say once '$notice': $(cat "$scratch/said")"
}

worker() { dispatch "$1" "$root/scripts/spawn-worker.sh" "$card" "$repo"; }
verifier() { dispatch "$1" "$root/scripts/spawn-verifier.sh" "$card" "$repo"; }

case_worker() { fixture "$opus"; worker worker; pinned worker; }
case_verifier() { fixture "$opus"; verifier verifier; pinned verifier; }
failed_once() {
  fixture "$opus"
  jq -n '{stage_id:"01-card",overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"wrong"}]}' >"$repo/state/verifiers/$stage.json"
  AUTOMETTA_FIX_BASE="$(git -C "$repo" rev-parse HEAD)"
  export AUTOMETTA_FIX_BASE AUTOMETTA_FIX_START="$AUTOMETTA_FIX_BASE" AUTOMETTA_FIX_ROUND=1
  export AUTOMETTA_FIX_VERDICT="state/verifiers/$stage.json"
}
fixer() { failed_once; dispatch "$1" "$root/scripts/spawn-worker.sh" --role fixer "$card" "$repo"; }
referee() {
  failed_once
  export AUTOMETTA_REFEREE_IDENTITY="$opus" AUTOMETTA_REFEREE_RULING="state/referee/ruling.json"
  export AUTOMETTA_REFEREE_BUDGET_SECONDS=60 AUTOMETTA_REFEREE_DIGEST=none AUTOMETTA_REFEREE_TRIGGER=class
  export AUTOMETTA_REFEREE_AUTHORITY=park
  dispatch "$1" "$root/scripts/spawn-worker.sh" --role referee "$card" "$repo"
}
classify() {
  failed_once
  dispatch "$1" "$root/scripts/spawn-verifier.sh" --classify "$card" "$repo" "$repo" "state/verifiers/$stage.json" 1
}
case_fixer() { fixer fixer; pinned fixer; }
case_referee() { referee referee; pinned referee; }
case_classify() { classify classify; pinned classify; }
# What the operator's own shell exports does not reach a role.
case_shell() {
  local role
  export CLAUDE_CODE_DISABLE_ADVISOR_TOOL=0 CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY=8
  for role in worker verifier fixer referee classify; do
    ( fixture "$opus"; "$role" "shell: the $role"; pinned "shell: the $role" ) || exit 1
  done
}
# A Codex role has neither setting, and is not said to.
case_codex() {
  local role
  fixture "$sol"
  for role in worker verifier; do
    "$role" "codex: the $role"
    [[ "$(seen cli)" == codex ]] || die "codex: the $role: started $(seen cli)"
    ! grep -q '^CLAUDE_CODE_' "$scratch/seen" || die "codex: the $role: has a Claude Code setting"
    ! grep -qF 'claude-role settings' "$scratch/said" || die "codex: the $role: the dispatch claims a Claude setting"
  done
}

cases=(worker verifier fixer referee classify shell codex)
[[ $# -eq 0 ]] || cases=("$@")
failed=0
for name in "${cases[@]}"; do ( "case_$name" ) || failed=1; done
[[ "$failed" == 0 ]] || exit 1
printf 'PASS: 428 dispatched Claude roles run with the pinned settings (%s)\n' "${cases[*]}"
# AUTOMETTA-CONTRACT-END
