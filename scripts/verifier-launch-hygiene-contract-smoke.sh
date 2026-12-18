#!/usr/bin/env bash
# Frozen contract for stage card 270. Two defects in the spawn path.
#
# 1. A caller that reads a launcher's stdout to get the returned PID gets it
#    at once, while the agent is still running. Every wrapped launch (a
#    `( ... ) &` subshell) in spawn-verifier.sh and spawn-worker.sh gives the
#    detached process its own descriptors, so the caller's pipe is not held
#    open until the agent exits.
# 2. A verifier dry run on a panel card spawns nothing and writes nothing,
#    and prints a preview of the panel it would have launched. The single
#    route's preview stays the prompt a real launch hands the CLI.
#
# Everything runs offline against throwaway repos. op-fetch is a stub on
# PATH that records how it was started and then waits for a release file,
# so a launched "agent" lives exactly as long as the case wants it to.
#
# Usage: verifier-launch-hygiene-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
tmp="$(cd "$tmp" && pwd -P)"
cleanup() {
  touch "$tmp/release" 2>/dev/null || true
  sleep 1
  pkill -f "$tmp/" 2>/dev/null || true
  [[ -n "${KEEP_SCRATCH:-}" ]] || rm -rf "$tmp"
}
trap cleanup EXIT
only="${1:-}"
case_name=setup
fail() { printf 'FAIL: 270-verifier-launch-hygiene: %s: %s\n' "$case_name" "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/270-verifier-launch-hygiene.md
case "$only" in
  ""|verifier_cli|verifier_sdk_routes|worker_cli|codex_cli_guard|single_preview|panel_dry_run|panel_dry_run_no_route) ;;
  *) fail "unknown case: $only" ;;
esac
run_case() { [[ -z "$only" || "$only" == "$1" ]] && { case_name="$1"; return 0; } || return 1; }

export HOME="$tmp/home" AUTOMETTA_ROOT="$root"
export AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CEILING_DIRECTORIES="$tmp" AUTOMETTA_NOTIFY=0
export AUTOMETTA_LOCAL_REFS="$tmp/refs" PROPOSALS_LEDGER_PATH="$tmp/proposals.jsonl"
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export OP_REF_ANTHROPIC_API_KEY=op://fixture/anthropic/key OP_REF_OPENAI_API_KEY=op://fixture/openai/key
export AUTOMETTA_CODEX_HOME="$tmp/codex-api" AUTOMETTA_CODEX_SUBSCRIPTION_HOME="$tmp/codex-sub"
export AUTOMETTA_PANEL_POLL_INTERVAL=1
unset AUTOMETTA_DRY_RUN AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS AUTOMETTA_RECEIPT_LAUNCH_DIR \
  AUTOMETTA_CLAUDE_MODE AUTOMETTA_CODEX_MODE AUTOMETTA_CLAUDE_MODE_VERIFIER AUTOMETTA_CODEX_MODE_VERIFIER \
  AUTOMETTA_CLAUDE_MODE_WORKER AUTOMETTA_CODEX_MODE_WORKER AUTOMETTA_CLAUDE_TRANSPORT AUTOMETTA_CODEX_TRANSPORT
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$tmp/bin" "$tmp/codex-api" "$tmp/codex-sub"
: >"$AUTOMETTA_LOCAL_REFS"
: >"$PROPOSALS_LEDGER_PATH"
printf '{"auth_mode":"apikey","OPENAI_API_KEY":"fixture"}\n' >"$tmp/codex-api/auth.json"
printf '{"auth_mode":"chatgpt","tokens":{"id_token":"fixture"}}\n' >"$tmp/codex-sub/auth.json"
printf 'input the launcher must not hand to the agent\n' >"$tmp/hostile-stdin"

CLAUDE_SEAT='Claude Opus 5.5 <claude-opus-5-5@local>'
CODEX_SEAT='GPT-6.2 Sol <gpt-6-2-sol@local>'
STUB_CAP_SECONDS=60
INIT_LINE='{"type":"system","subtype":"init","session_id":"fixture","model":"fixture"}'
RESULT_LINE='{"type":"result","subtype":"success","is_error":false,"result":"fixture verdict written","session_id":"fixture","usage":{"input_tokens":100,"cache_creation_input_tokens":200,"cache_read_input_tokens":300,"output_tokens":634}}'

# The stub agent. Every launch reaches it through op-fetch; it records its
# argv, its PID, whether its stdin is /dev/null and the -p prompt, then
# lives until the case writes the release file (or the cap runs out).
cat >"$tmp/bin/op-fetch" <<STUB
#!/usr/bin/env bash
set -u
calls="$tmp/calls"
while [[ \$# -gt 0 && "\$1" != -- ]]; do shift; done
shift
if [[ "\${1:-}" == */lesson-receipts.sh ]]; then
  while [[ \$# -gt 0 && "\$1" != -- ]]; do shift; done
  shift
fi
mkdir -p "\$calls"
printf '%s\n' "\$@" >"\$calls/\$\$.argv"
python3 -c 'import os, stat; a = os.fstat(0); b = os.stat("/dev/null"); print("devnull" if stat.S_ISCHR(a.st_mode) and a.st_rdev == b.st_rdev else "inherited")' >"\$calls/\$\$.stdin"
previous="" out=""
for arg in "\$@"; do
  [[ "\$previous" == -p ]] && printf '%s' "\$arg" >"\$calls/\$\$.prompt"
  [[ "\$previous" == --out ]] && out="\$arg"
  previous="\$arg"
done
if [[ "\${1:-}" == codex ]]; then printf '%s' "\${@: -1}" >"\$calls/\$\$.prompt"; fi
printf '%s\n' "\$\$" >>"$tmp/started"
if [[ "\${1:-}" == claude ]]; then
  printf '%s\n' '$INIT_LINE'
  printf 'stub agent is running\n' >&2
fi
for ((i = 0; i < $STUB_CAP_SECONDS * 10; i++)); do
  [[ -f "$tmp/release" ]] && break
  sleep 0.1
done
if [[ "\${1:-}" == claude ]]; then
  printf '%s\n' '$RESULT_LINE'
fi
if [[ -n "\$out" ]]; then
  printf '{"overall":"PASS","criteria":[],"additional_findings":""}\n' >"\$out"
fi
exit 0
STUB
chmod +x "$tmp/bin/op-fetch"
for program in claude codex; do
  printf '#!/bin/sh\necho "%s called directly" >>"%s/direct-calls"\nexit 97\n' "$program" "$tmp" >"$tmp/bin/$program"
  chmod +x "$tmp/bin/$program"
done
# The agent-sdk route checks for its python package before launching; the
# check is answered here, every other python3 call runs the real one.
real_python="$(command -v python3)"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = --check-sdk ] && exit 0; done\nexec "%s" "$@"\n' "$real_python" >"$tmp/bin/python3"
chmod +x "$tmp/bin/python3"
export PATH="$tmp/bin:$PATH"

# fixture <name> <worker-seat> <verifier-seat> [panel]: a committed repo with
# one stage card and a state.yaml naming its stage in progress.
fixture() {
  local name="$1" worker="$2" verifier="$3" panel="${4:-false}"
  repo="$tmp/$name"
  stage="01-launch"
  card="$repo/stage-cards/$stage.md"
  mkdir -p "$repo/stage-cards" "$repo/src" "$repo/state/logs" "$repo/state/verifiers"
  git init -qb dev "$repo"
  printf 'state/\n' >"$repo/.gitignore"
  printf 'base\n' >"$repo/src/a.txt"
  {
    printf '# Stage card 01: launch fixture\n\n## Metadata\n\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker" "$verifier"
    printf -- '- **Worker effort:** high\n- **Verifier effort:** high\n- **Verifier panel:** %s\n\n' "$panel"
    printf '## Objective\n\nChange `src/a.txt`.\n\n## Deliverables\n\n1. `src/a.txt`\n\n'
    printf '## Acceptance criteria\n\n1. `src/a.txt` reads changed.\n\n'
    printf '## Budget\n\n- **Worker wall-clock:** 1 minutes\n- **Verifier wall-clock:** 1 minutes\n'
  } >"$card"
  git -C "$repo" add .gitignore src stage-cards
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm base
  printf 'stages:\n  - id: %s\n    status: in_progress\n' "$stage" >"$repo/state/state.yaml"
  rm -f "$tmp/started" "$tmp/release"
  rm -rf "$tmp/calls"
}

# launch <out-var> <script> [args...]: run a launcher the way the tick and
# the fixer path do, reading its stdout for the PID, with an open stdin of
# the caller's own that the agent must not inherit.
launch() {
  local __var="$1"; shift
  local __out
  __out="$("$@" <"$tmp/hostile-stdin" 2>"$tmp/launch.err")" || fail "launcher exited non-zero: $(tail -n 3 "$tmp/launch.err" | tr '\n' ' ')"
  printf -v "$__var" '%s' "$__out"
}

# assert_returned_while_running <printed-pid> <state-field>: the caller has
# the PID, the agent has not been released and is still running, and the
# printed PID is the one recorded in state.yaml and is itself alive.
assert_returned_while_running() {
  local printed="$1" field="$2" waited agent recorded
  [[ "$printed" =~ ^[1-9][0-9]*$ ]] || fail "the launcher printed no PID: [$printed]"
  for ((waited = 0; waited < 300; waited++)); do [[ -s "$tmp/started" ]] && break; sleep 0.1; done
  [[ -s "$tmp/started" ]] || fail "the stub agent never started"
  [[ ! -e "$tmp/release" ]] || fail "fixture error: released before the check"
  agent="$(head -n 1 "$tmp/started")"
  kill -0 "$agent" 2>/dev/null \
    || fail "the caller got the PID only after the agent exited (the launcher held the caller's stdout open)"
  recorded="$(yq -r ".stages[0].$field" "$repo/state/state.yaml")"
  [[ "$recorded" == "$printed" ]] || fail "printed PID $printed is not the recorded $field [$recorded]"
  kill -0 "$printed" 2>/dev/null || fail "printed PID $printed is not alive while the agent runs"
  [[ -f "$repo/state/active-agents/$printed.json" ]] || fail "the printed PID $printed is not registered"
}

# release_and_wait <printed-pid>: let the agent finish; the printed PID
# must exit with it.
release_and_wait() {
  local printed="$1" waited
  touch "$tmp/release"
  for ((waited = 0; waited < 600; waited++)); do kill -0 "$printed" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$printed" 2>/dev/null; then fail "printed PID $printed outlived its released agent"; fi
}

# assert_agent_seat <log>: gotchas 1, 6 and 12 still hold for the stub agent.
assert_agent_seat() {
  local log="$1" agent tokens
  agent="$(head -n 1 "$tmp/started")"
  [[ "$(cat "$tmp/calls/$agent.stdin")" == devnull ]] || fail "the agent's stdin is not /dev/null"
  grep -A1 -x -- '--effort' "$tmp/calls/$agent.argv" | grep -qx 'high' \
    || fail "--effort and high did not reach the CLI as two adjacent arguments"
  if grep -qx -- '--effort high' "$tmp/calls/$agent.argv"; then fail "--effort high reached the CLI as one argument"; fi
  grep -qF 'stub agent is running' "$log" || fail "the agent's stderr did not reach $log"
  grep -qF 'fixture verdict written' "$log" || fail "the stream-json result did not reach $log through claude-token-log.sh"
  tokens="$(grep -c '^Total tokens: 1234$' "$log" || true)"
  [[ "$tokens" == 1 ]] || fail "want exactly one 'Total tokens: 1234' line in $log, found $tokens"
}

# state_snapshot: every path under state/ with a content hash for files.
state_snapshot() {
  (cd "$repo/state" && find . -print | LC_ALL=C sort | while IFS= read -r path; do
    if [[ -f "$path" ]]; then printf '%s %s\n' "$path" "$(shasum -a 256 <"$path" | cut -d' ' -f1)"; else printf '%s\n' "$path"; fi
  done)
}

# seed_panel_state: a panel stage that has already run once, with a
# synthesis, member artefacts and logs a dry run must leave alone.
seed_panel_state() {
  mkdir -p "$repo/state/verifiers/$stage.panel" "$repo/state/active-agents"
  printf 'stages:\n  - id: %s\n    status: in_progress\n    verifier_pid: 4242\n    verifier_artefact: state/verifiers/%s.json\n' "$stage" "$stage" >"$repo/state/state.yaml"
  printf '{"overall":"FAIL","criteria":[],"note":"earlier synthesis"}\n' >"$repo/state/verifiers/$stage.json"
  for member in opus sonnet codex; do
    printf '{"overall":"FAIL","criteria":[],"note":"earlier %s vote"}\n' "$member" >"$repo/state/verifiers/$stage.panel/$member.json"
  done
  printf 'earlier synthesis log\nTotal tokens: 999\n' >"$repo/state/logs/$stage-verifier.log"
  for n in 0 1 2; do printf 'earlier member log %s\n' "$n" >"$repo/state/logs/$stage-panel-$n.log"; done
}

# add_lesson: one ledger lesson that matches the fixture card, so a panel
# prompt carries a lessons block.
LESSON_ADVICE='Read src/a.txt before judging the fixture.'
add_lesson() {
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/${repo##*/}.yaml"
  AUTOMETTA_AGENT='Fixture <fixture@local>' "$root/scripts/proposals.sh" add --title 'Read the input first' --kind skill \
    --target templates/verifier-prompt.md --applies-to src/a.txt --change 'Fixture lesson for the panel preview' \
    --evidence 'fixture-note#1' --repo "${repo##*/}" --advice "$LESSON_ADVICE" >/dev/null \
    || fail "fixture error: could not add the ledger lesson"
}

# assert_nothing_launched: no stub agent, no direct CLI call.
assert_nothing_launched() {
  sleep 3
  [[ ! -s "$tmp/started" ]] || fail "$1 launched $(wc -l <"$tmp/started" | tr -d ' ') agent(s)"
  [[ ! -s "$tmp/direct-calls" ]] || fail "$1 called a CLI directly"
}

# assert_panel_preview <stdout>: the recommended preview shape.
assert_panel_preview() {
  local out="$1" n
  [[ -n "$out" ]] || fail "the panel dry run printed nothing"
  for n in 0 1 2; do
    grep -Eq "^panel-$n: [^[:space:]]" <<<"$out" || fail "the panel preview has no non-empty 'panel-$n: ' line"
  done
  grep -qF "$card" <<<"$out" || fail "the panel preview does not carry the rendered prompt (no card path)"
  grep -qF "state/verifiers/$stage.panel/codex.json" <<<"$out" \
    || fail "the panel preview does not carry the Codex member's artefact path"
}

if run_case verifier_cli; then
  fixture "$case_name" "$CODEX_SEAT" "$CLAUDE_SEAT"
  AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CLAUDE_TRANSPORT=cli \
    launch printed "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo"
  assert_returned_while_running "$printed" verifier_pid
  release_and_wait "$printed"
  assert_agent_seat "$repo/state/logs/$stage-verifier.log"
  printf 'PASS %s\n' "$case_name"
fi

if run_case verifier_sdk_routes; then
  for route in claude:sdk:api claude:agent-sdk:api codex:sdk:subscription; do
    family="${route%%:*}"; rest="${route#*:}"; transport="${rest%%:*}"; mode="${rest#*:}"
    seat="$CLAUDE_SEAT"; [[ "$family" == codex ]] && seat="$CODEX_SEAT"
    fixture "$case_name-$family-$transport" "$CODEX_SEAT" "$seat"
    if [[ "$family" == claude ]]; then
      AUTOMETTA_CLAUDE_MODE="$mode" AUTOMETTA_CLAUDE_TRANSPORT="$transport" \
        launch printed "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo"
    else
      AUTOMETTA_CODEX_MODE="$mode" AUTOMETTA_CODEX_TRANSPORT="$transport" \
        launch printed "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo"
    fi
    case_name="verifier_sdk_routes ($family $transport)"
    assert_returned_while_running "$printed" verifier_pid
    [[ "$(cat "$tmp/calls/$(head -n 1 "$tmp/started").stdin")" == devnull ]] || fail "the agent's stdin is not /dev/null"
    release_and_wait "$printed"
    case_name=verifier_sdk_routes
  done
  printf 'PASS %s\n' "$case_name"
fi

if run_case worker_cli; then
  fixture "$case_name" "$CLAUDE_SEAT" "$CLAUDE_SEAT"
  AUTOMETTA_CLAUDE_MODE=subscription \
    launch printed "$root/scripts/spawn-worker.sh" "$card" "$repo" "$repo"
  assert_returned_while_running "$printed" worker_pid
  release_and_wait "$printed"
  assert_agent_seat "$repo/state/logs/$stage-worker.log"
  printf 'PASS %s\n' "$case_name"
fi

if run_case codex_cli_guard; then
  fixture "$case_name" "$CLAUDE_SEAT" "$CODEX_SEAT"
  AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli \
    launch printed "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo"
  assert_returned_while_running "$printed" verifier_pid
  release_and_wait "$printed"
  printf 'PASS %s\n' "$case_name"
fi

if run_case single_preview; then
  fixture "$case_name" "$CODEX_SEAT" "$CLAUDE_SEAT"
  # The single route writes its empty MCP config before the preview, as it
  # always has; that file is not judged here.
  before="$(state_snapshot | grep -v '^\./mcp-config-empty\.json ')"
  preview="$(AUTOMETTA_DRY_RUN=1 AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CLAUDE_TRANSPORT=cli \
    "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null 2>"$tmp/preview.err")" \
    || fail "the single dry run exited non-zero: $(tail -n 3 "$tmp/preview.err" | tr '\n' ' ')"
  assert_nothing_launched "the single dry run"
  [[ "$(state_snapshot | grep -v '^\./mcp-config-empty\.json ')" == "$before" ]] || fail "the single dry run changed state/"
  touch "$tmp/release"
  AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CLAUDE_TRANSPORT=cli \
    launch printed "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo"
  for ((waited = 0; waited < 300; waited++)); do [[ -s "$tmp/started" ]] && break; sleep 0.1; done
  agent="$(head -n 1 "$tmp/started")"
  [[ -s "$tmp/calls/$agent.prompt" ]] || fail "fixture error: the real launch handed the CLI no -p prompt"
  [[ "$preview" == "$(cat "$tmp/calls/$agent.prompt")" ]] \
    || fail "the single dry run no longer prints the prompt a real launch hands the CLI"
  printf 'PASS %s\n' "$case_name"
fi

if run_case panel_dry_run; then
  fixture "$case_name" "$CODEX_SEAT" "$CLAUDE_SEAT" true
  seed_panel_state
  add_lesson
  before="$(state_snapshot)"
  touch "$tmp/release"
  out="$(AUTOMETTA_DRY_RUN=1 AUTOMETTA_CLAUDE_MODE=api AUTOMETTA_CODEX_MODE=subscription \
    "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null 2>"$tmp/panel.err")" \
    || fail "the panel dry run exited non-zero: $(tail -n 3 "$tmp/panel.err" | tr '\n' ' ')"
  [[ "$(state_snapshot)" == "$before" ]] \
    || fail "the panel dry run changed state/: $(diff <(printf '%s\n' "$before") <(state_snapshot) | grep '^[<>]' | head -n 4 | tr '\n' ' ')"
  assert_nothing_launched "the panel dry run"
  assert_panel_preview "$out"
  # The preview names what a real launch of the same card starts: each
  # member's registered identity on its line, and the Codex member's prompt.
  rm -f "$tmp/release"
  AUTOMETTA_CLAUDE_MODE=api AUTOMETTA_CODEX_MODE=subscription \
    "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null >/dev/null 2>"$tmp/panel-launch.err" \
    || fail "fixture error: the real panel launch failed: $(tail -n 3 "$tmp/panel-launch.err" | tr '\n' ' ')"
  started_count() { if [[ -f "$tmp/started" ]]; then wc -l <"$tmp/started" | tr -d ' '; else printf '0'; fi; }
  for ((waited = 0; waited < 600; waited++)); do [[ "$(started_count)" == 3 ]] && break; sleep 0.1; done
  [[ "$(started_count)" == 3 ]] || fail "fixture error: the real panel launch did not start three members"
  codex_prompt=""
  for agent in $(cat "$tmp/started"); do
    [[ -s "$tmp/calls/$agent.prompt" ]] && codex_prompt="$(cat "$tmp/calls/$agent.prompt")"
  done
  [[ "$codex_prompt" == *"$LESSON_ADVICE"* ]] || fail "fixture error: the real Codex member prompt carries no lesson"
  [[ "$out" == *"$codex_prompt"* ]] || fail "the panel preview does not carry the Codex prompt a real launch hands that member"
  for n in 0 1 2; do
    registration=""
    for ((waited = 0; waited < 300; waited++)); do
      registration="$(grep -l -- "-panel-$n.log" "$repo"/state/active-agents/*.json 2>/dev/null | head -n 1 || true)"
      [[ -n "$registration" ]] && break
      sleep 0.1
    done
    [[ -n "$registration" ]] || fail "fixture error: member $n was never registered"
    identity="$(jq -r '.identity' "$registration")"
    [[ -n "$identity" ]] || fail "fixture error: member $n has no registered identity"
    grep -E "^panel-$n: " <<<"$out" | grep -qF -- "$identity" \
      || fail "the 'panel-$n: ' line does not name the launched member $identity"
  done
  touch "$tmp/release"
  printf 'PASS %s\n' "$case_name"
fi

if run_case panel_dry_run_no_route; then
  fixture "$case_name" "$CODEX_SEAT" "$CLAUDE_SEAT" true
  seed_panel_state
  before="$(state_snapshot)"
  touch "$tmp/release"
  out="$(AUTOMETTA_DRY_RUN=1 AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_MODE=subscription \
    "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null 2>"$tmp/panel.err")" \
    || fail "a panel dry run with no api route exited non-zero: $(tail -n 3 "$tmp/panel.err" | tr '\n' ' ')"
  assert_panel_preview "$out"
  for flag in "" --read-only; do
    out="$(AUTOMETTA_DRY_RUN=1 AUTOMETTA_CLAUDE_MODE=api AUTOMETTA_CODEX_MODE=subscription \
      "$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" --work-dir "$repo" ${flag:+"$flag"} </dev/null 2>"$tmp/panel.err")" \
      || fail "a direct panel dry run ${flag:-without flags} exited non-zero: $(tail -n 3 "$tmp/panel.err" | tr '\n' ' ')"
    assert_panel_preview "$out"
  done
  [[ "$(state_snapshot)" == "$before" ]] || fail "a panel dry run changed state/"
  assert_nothing_launched "a panel dry run"
  # On a fresh tree the dry run creates nothing either, directories included.
  fixture "$case_name-fresh" "$CODEX_SEAT" "$CLAUDE_SEAT" true
  rmdir "$repo/state/logs" "$repo/state/verifiers"
  before="$(state_snapshot)"
  touch "$tmp/release"
  out="$(AUTOMETTA_DRY_RUN=1 AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_MODE=subscription \
    "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null 2>"$tmp/panel.err")" \
    || fail "a panel dry run on a fresh tree exited non-zero: $(tail -n 3 "$tmp/panel.err" | tr '\n' ' ')"
  assert_panel_preview "$out"
  [[ "$(state_snapshot)" == "$before" ]] \
    || fail "a panel dry run on a fresh tree created: $(diff <(printf '%s\n' "$before") <(state_snapshot) | grep '^>' | tr '\n' ' ')"
  assert_nothing_launched "a panel dry run on a fresh tree"
  printf 'PASS %s\n' "$case_name"
fi
# AUTOMETTA-CONTRACT-END

printf 'verifier-launch-hygiene-contract-smoke: PASS\n'
