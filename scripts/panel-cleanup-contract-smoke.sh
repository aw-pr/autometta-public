#!/usr/bin/env bash
# Offline contract test for card 394: a verifier panel stops what it started,
# without reading the process table, and names what it could not stop.
# Usage: panel-cleanup-contract-smoke.sh [controls | CASE...]
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
fail() { printf 'FAIL: 394-panel-cleanup: %s\n' "$1"; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/394-panel-cleanup-without-process-listing.md
real_path="$PATH"
owner_digest='sha256:dfa1d6397b58e4cab25537020dbcba338e392b44b8c278cc494c0136fb62e4a5'

# Only processes this test recorded are ever signalled, each by its exact pid.
# Records go after each case, and as soon as a process is seen to have ended,
# because a busy machine reuses process ids within minutes.
sweep() {
  local file pid
  for file in "$scratch"/*/pids/*; do
    [[ -s "$file" ]] || continue
    pid="$(cat "$file")"
    [[ ! "$pid" =~ ^[1-9][0-9]*$ ]] || builtin kill -KILL "$pid" 2>/dev/null
    rm -f -- "$file"
  done
}
trap 'sweep; rm -rf -- "$scratch"' EXIT
trap 'exit 143' TERM INT HUP

mkdir -p "$scratch/bin" "$scratch/home" "$scratch/controller" "$scratch/codex-home"
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$scratch/home/.config" XDG_STATE_HOME="$scratch/home/.local/state"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export AUTOMETTA_LOCAL_REFS="$scratch/no-local-refs.sh" AUTOMETTA_CODEX_HOME="$scratch/codex-home"
export OP_REF_ANTHROPIC_API_KEY="op://smoke-vault/anthropic/credential"
export OP_REF_OPENAI_API_KEY="op://smoke-vault/openai/credential"
export AUTOMETTA_CLAUDE_MODE=api
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_CODEX_MODE AUTOMETTA_CLAUDE_MODE_VERIFIER \
  AUTOMETTA_CODEX_MODE_VERIFIER AUTOMETTA_DRY_RUN AUTOMETTA_PANEL_POLL_INTERVAL
: >"$scratch/no-local-refs.sh"
printf '{"auth_mode":"apikey"}\n' >"$scratch/codex-home/auth.json"

# The process table is refused on every seat, as the Codex sandbox refuses it.
for tool in ps pgrep pkill killall; do
  printf '#!/bin/sh\necho "%s: Cannot get process list" >&2\nexit 3\n' "$tool" >"$scratch/bin/$tool"
done
# macOS mktemp ignores TMPDIR, so a bare "mktemp -d" is sent to the fixture.
cat >"$scratch/bin/mktemp" <<'STUB'
#!/bin/sh
if [ "$*" = -d ] && [ -n "${FIXTURE:-}" ]; then exec /usr/bin/mktemp -d "$FIXTURE/tmp/tmp.XXXXXX"; fi
exec /usr/bin/mktemp "$@"
STUB
printf '#!/bin/sh\necho "GPT-6.1 Sol <gpt-6-1-sol@local>"\n' >"$scratch/bin/agent-whoami"

# One process below a panellist: records itself, then outlives its parent.
cat >"$scratch/bin/fixture-child" <<'STUB'
#!/usr/bin/env bash
[[ "$2" != stubborn ]] || trap '' TERM INT HUP
echo "$$" >"$FIXTURE/pids/$1.child.tmp"
mv "$FIXTURE/pids/$1.child.tmp" "$FIXTURE/pids/$1.child"
exec sleep 45
STUB

# A panellist. FIXTURE_<ROLE> says what it does:
#   vote      vote PASS and exit
#   leave     vote PASS and exit, with its child still running
#   votehang  vote PASS and never exit
#   hang      never vote, never exit
#   stubborn  as hang, with a child that ignores TERM
#   signal    as hang, but records that it started and sends TERM to the panel
#             before anything else
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
while [[ $# -gt 0 && "$1" != -- ]]; do shift; done
shift
role="" out=""
if [[ "$1" == python3 ]]; then
  while [[ $# -gt 0 ]]; do
    [[ "$1" != --out ]] || out="$2"
    shift
  done
  role="$(basename "$out" .json)"
else
  role=codex
  for last in "$@"; do :; done
  out="$(printf '%s\n' "$last" | grep -oE '[^[:space:]`"]*/codex\.json' | head -n1)"
fi
name="FIXTURE_$(printf '%s' "$role" | tr '[:lower:]' '[:upper:]')"
mode="${!name}"
if [[ "$mode" == signal ]]; then
  until [[ -s "$FIXTURE/pids/panel" ]]; do sleep 0.05; done
  echo "$role" >"$FIXTURE/signalling"
  kill -TERM "$(cat "$FIXTURE/pids/panel")"
fi
echo 'Total tokens: 1000'
python3 -c 'import os; print(os.getpgrp())' >"$FIXTURE/groups/$role"
if [[ "$mode" != vote ]]; then
  # Two levels down, so stopping the panellist's direct children is not enough.
  ( fixture-child "$role" "$mode"; : ) &
  until [[ -s "$FIXTURE/pids/$role.child" ]]; do sleep 0.05; done
fi
case "$mode" in vote|leave|votehang) printf '{"overall":"PASS","criteria":[]}\n' >"$out" ;; esac
echo "$$" >"$FIXTURE/pids/$role.leader"
case "$mode" in vote|leave) exit 0 ;; esac
wait
STUB
chmod +x "$scratch/bin"/*
export PATH="$scratch/bin:$real_path"

# fixture <name> <verifier wall-clock seconds> <opus> <sonnet> <codex>
fixture() {
  repo="$scratch/$1"
  export FIXTURE="$repo" FIXTURE_OPUS="$3" FIXTURE_SONNET="$4" FIXTURE_CODEX="$5"
  stage=01-panel
  card="$repo/stage-cards/$stage.md"
  verdict="$repo/state/verifiers/$stage.json"
  verifier_log="$repo/state/logs/$stage-verifier.log"
  mkdir -p "$repo/pids" "$repo/groups" "$repo/tmp" "$repo/stage-cards" "$repo/state/logs" "$repo/state/verifiers"
  printf '%s\n' "# Stage card $stage: fixture" '' '## Metadata' '' '- **Verifier panel:** true' '' \
    '## Deliverables' '' '1. `src/a.txt`' '' '## Budget' '' "- **Verifier wall-clock:** $2 seconds" >"$card"
  git -C "$repo" init -q -b dev
  printf 'state/**\npids/\ngroups/\ntmp/\n' >"$repo/.gitignore"
  git -C "$repo" add .gitignore stage-cards
  git -C "$repo" -c user.name=smoke -c user.email=smoke@local commit -qm base
  printf '{"current_stage":"%s","stages":[{"id":"%s","status":"in_progress","verifier_pid":null,"verifier_artefact":null}]}\n' \
    "$stage" "$stage" >"$repo/state/state.yaml"
}

alive() { builtin kill -0 "$1" 2>/dev/null; }
within() { # within <seconds> <command...>: the command succeeds in time
  local end=$(( $(date +%s) + $1 )); shift
  until "$@"; do (( $(date +%s) < end )) || return 1; sleep 0.1; done
}
recorded() { local f; for f in "$@"; do [[ -s "$repo/pids/$f" ]] || return 1; done; }
all_started() { recorded opus.leader opus.child sonnet.leader sonnet.child codex.leader codex.child; }
gone() { ! alive "$(cat "$repo/pids/$1")"; }
ended() { ! alive "$1"; }

# Witness: the processes a case is about were running before the panel stopped.
started() {
  local f
  within 20 all_started || fail "$1: fixture: the three panellists did not start"
  for f in "$repo"/pids/*.child "$repo"/pids/*.leader; do
    alive "$(cat "$f")" || fail "$1: fixture: $(basename "$f") was not running before the stop"
  done
}
stopped() { # stopped <case> [seconds] [role to leave out]
  local f role
  for f in "$repo"/pids/*.leader "$repo"/pids/*.child; do
    role="$(basename "$f")"
    [[ "${role%.*}" != "${3:-none}" ]] || continue
    within "${2:-3}" gone "$role" || fail "$1: $role (pid $(cat "$f")) outlived the panel"
    rm -f -- "$f"
  done
}
silent() {
  ! grep -qi 'incomplete cleanup' "$2" || fail "$1: a complete cleanup was reported as incomplete: $(grep -i -m1 'incomplete cleanup' "$2")"
}
passes() { [[ "$(jq -r '.overall' "$2" 2>/dev/null)" == PASS ]] || fail "$1: two PASS votes on disk did not give a PASS synthesis"; }

# The panel's own shell gets default signal handling, so INT can reach it. Its
# process group is not this test's, and holds a bystander, as a caller's would.
start_read_only() {
  python3 -c '
import os, signal, subprocess, sys
os.setsid()
near = subprocess.Popen(["sleep", "60"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
with open(os.environ["FIXTURE"] + "/pids/near", "w") as record:
    print(near.pid, file=record)
for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    signal.signal(number, signal.SIG_DFL)
os.execvp(sys.argv[1], sys.argv[1:])' \
    bash "$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" --read-only >"$repo/out" 2>"$repo/err" &
  panel=$!
  echo "$panel" >"$repo/pids/panel"
}
start_background() {
  panel="$(bash "$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" 2>"$repo/err")" ||
    fail "$1: fixture: the background panel did not start: $(tail -n1 "$repo/err")"
  echo "$panel" >"$repo/pids/panel"
}

# At the deadline every process of every panellist goes, and the votes on disk count.
case_deadline() {
  fixture deadline 8 votehang votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  local rc=0
  start_read_only
  started deadline
  wait "$panel" || rc=$?
  stopped deadline
  passes deadline "$repo/out"
  [[ "$rc" == 0 ]] || fail "deadline: a PASS majority exited $rc"
  silent deadline "$repo/err"
}

# A process that ignores TERM is killed.
case_stubborn() {
  fixture stubborn 8 votehang votehang stubborn
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  start_read_only
  started stubborn
  wait "$panel"
  stopped stubborn
  silent stubborn "$repo/err"
}

# A panellist that finished can still have left something running.
case_finished() {
  fixture finished 60 leave leave leave
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  local rc=0
  start_read_only
  within 20 all_started || fail "finished: fixture: the three panellists did not start"
  wait "$panel" || rc=$?
  stopped finished
  passes finished "$repo/out"
  [[ "$rc" == 0 ]] || fail "finished: a PASS majority exited $rc"
  silent finished "$repo/err"
}

# The card gives a signalled panel two seconds. Four allows for whole-second
# counting and a busy host. tick_stop holds the panel to the tick's own KILL.
panel_limit=4
# The panel's last word, written once its own cleanup is over.
said_stopped() {
  [[ "$(grep -c '^panel: stopped by ' "$3")" == 1 ]] && grep -qxF "panel: stopped by $2" "$3" ||
    fail "$1: the panel did not say once 'panel: stopped by $2' after its cleanup"
}

# A panel told to stop takes its panellists with it and gives no verdict.
signalled() {
  local name="$1" number="$2" rc=0
  fixture "signal-$name" 60 votehang votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  start_read_only
  started "$name"
  [[ -n "$(find "$repo/tmp" -name opus.json)" ]] || fail "signal_$name: fixture: no temporary artefacts to clean up"
  builtin kill "-$name" "$panel"
  within "$panel_limit" ended "$panel" || fail "signal_$name: the panel was still running two seconds after $name"
  wait "$panel" || rc=$?
  stopped "signal_$name"
  [[ "$rc" == "$number" ]] || fail "signal_$name: the stopped panel exited $rc, not $number"
  said_stopped "signal_$name" "$name" "$repo/err"
  [[ ! -s "$repo/out" ]] || fail "signal_$name: a stopped panel printed a verdict"
  [[ -z "$(ls -A "$repo/tmp")" ]] || fail "signal_$name: a stopped panel left its temporary artefacts"
  silent "signal_$name" "$repo/err"
}
case_signal_TERM() { signalled TERM 143; }
case_signal_INT() { signalled INT 130; }
case_signal_HUP() { signalled HUP 129; }

# The signal arrives while the panel is still launching: its first panellist sends
# it. A slow prompt render keeps the launch open for half a second more. The
# witness is written before the signal is sent: a panel may stop the panellist as
# soon as the signal lands.
case_signal_launching() {
  fixture signal-launching 60 signal hang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  mkdir "$repo/bin"
  cat >"$repo/bin/sed" <<'STUB'
#!/bin/sh
case "$*" in *'<<artefact-path>>'*) sleep 0.5 ;; esac
exec /usr/bin/sed "$@"
STUB
  chmod +x "$repo/bin/sed"
  local rc=0
  PATH="$repo/bin:$PATH"
  start_read_only
  within 20 test -s "$repo/signalling" || fail "signal_launching: fixture: the first panellist did not start"
  within "$panel_limit" ended "$panel" || fail "signal_launching: the panel was still running two seconds after TERM"
  wait "$panel" || rc=$?
  sleep 1 # a panellist that was still starting has recorded itself by now
  for f in "$repo"/pids/*.leader "$repo"/pids/*.child; do
    [[ ! -e "$f" ]] || gone "$(basename "$f")" || fail "signal_launching: $(basename "$f") outlived the panel"
  done
  [[ "$rc" == 143 ]] || fail "signal_launching: the stopped panel exited $rc, not 143"
  said_stopped signal_launching TERM "$repo/err"
  [[ ! -s "$repo/out" ]] || fail "signal_launching: a stopped panel printed a verdict"
}

# The tick's own stop: TERM to the recorded pid, then KILL two seconds later.
# The default poll interval is ten seconds, so the panel cannot wait it out.
case_tick_stop() {
  fixture tick-stop 60 votehang votehang stubborn
  unset AUTOMETTA_PANEL_POLL_INTERVAL
  start_background tick_stop
  started tick_stop
  sleep 3 # past registration, so the signal lands inside the ten-second wait
  (
    source "$root/scripts/tick.sh" >/dev/null 2>&1
    terminate_process_tree "$panel"
  ) 2>/dev/null &
  local tick=$! f
  # The line comes from the panel, so the panel finished before the tick's KILL,
  # and it comes after the cleanup, so nothing may be left when it appears.
  within 5 grep -qxF 'panel: stopped by TERM' "$verifier_log" ||
    fail "tick_stop: the panel did not finish its own cleanup before the tick's KILL"
  for f in "$repo"/pids/*.leader "$repo"/pids/*.child; do
    gone "$(basename "$f")" || { sleep 0.2; gone "$(basename "$f")"; } ||
      fail "tick_stop: the panel said it had stopped while $(basename "$f") was running"
  done
  wait "$tick"
  within 3 ended "$panel" || fail "tick_stop: fixture: the tick did not stop the panel"
  stopped tick_stop
  [[ ! -e "$verdict" ]] || fail "tick_stop: a stopped panel wrote a verdict"
  silent tick_stop "$verifier_log"
}

# The stage is recorded before any panellist starts. This record write takes five
# seconds and then fails. Panellists that vote at once would have published by then.
fake_yq() {
  mkdir "$repo/bin"
  cat >"$repo/bin/yq" <<STUB
#!/usr/bin/env bash
[[ "\$*" == *verifier_pid* ]] || exit 1
printf '%s\n' "\$PID" >"\$FIXTURE/pids/panel"
$1
STUB
  chmod +x "$repo/bin/yq"
}
nothing_started() {
  [[ ! -e "$verdict" ]] || fail "$1: a panel that was never recorded published a verdict"
  [[ -z "$(ls "$repo/groups")" ]] || fail "$1: panellists started before the stage was recorded: $(ls "$repo/groups" | tr '\n' ' ')"
}
case_unrecorded() {
  fixture unrecorded 60 vote vote vote
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  fake_yq 'for _ in {1..50}; do [[ ! -e "$FIXTURE/state/verifiers/01-panel.json" ]] || break; sleep 0.1; done
exit 1'
  local rc=0
  PATH="$repo/bin:$PATH" bash "$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" >"$repo/out" 2>"$repo/err" || rc=$?
  [[ -s "$repo/pids/panel" ]] || fail "unrecorded: fixture: the record was not attempted"
  [[ "$rc" == 1 ]] || fail "unrecorded: a panel that could not be recorded exited $rc, not 1"
  within 3 gone panel || fail "unrecorded: the unrecorded panel is still running"
  nothing_started unrecorded
}
# The launcher dies while it writes the record: nobody will ever release the panel.
case_launcher_dies() {
  fixture launcher-dies 60 vote vote vote
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  fake_yq 'until [[ -s "$FIXTURE/pids/launcher" ]]; do sleep 0.05; done
kill -KILL "$(cat "$FIXTURE/pids/launcher")"
exit 1'
  PATH="$repo/bin:$PATH" bash "$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" >"$repo/out" 2>"$repo/err" &
  local launcher=$!
  echo "$launcher" >"$repo/pids/launcher"
  within 20 test -s "$repo/pids/panel" || fail "launcher_dies: fixture: the record was not attempted"
  within 5 ended "$launcher" || fail "launcher_dies: fixture: the launcher did not die"
  within 5 gone panel || fail "launcher_dies: the panel is still waiting for a launcher that died"
  nothing_started launcher_dies
}

# Signals to the Codex panellist are refused; everything else is delivered.
refuse_codex() {
  kill() {
    local arg probe=0 hit=0 group="" leader="" child=""
    # Builtins only: the panel probes often, inside a two-second limit.
    { read -r group <"$FIXTURE/groups/codex"; read -r leader <"$FIXTURE/pids/codex.leader"; read -r child <"$FIXTURE/pids/codex.child"; } 2>/dev/null
    [[ "$1" != -0 && "$1 ${2:-}" != "-s 0" && "$1 ${2:-}" != "-n 0" ]] || probe=1
    for arg in "$@"; do
      case "${arg#-}" in "${group:-none}"|"${leader:-none}"|"${child:-none}") hit=1 ;; esac
    done
    if (( hit && ! probe )); then echo 'kill: Operation not permitted' >&2; return 1; fi
    builtin kill "$@"
  }
  export -f kill
}
reported() { # reported <case> <file>
  local group want
  group="$(cat "$repo/groups/codex")"
  want="panel: incomplete cleanup: codex process group $group is still running"
  [[ "$(grep -c 'incomplete cleanup' "$2")" == 1 ]] && grep -qxF "$want" "$2" ||
    fail "$1: the panel did not say once '$want'; it said '$(grep -m1 'incomplete cleanup' "$2")'"
}
case_report_deadline() {
  fixture report-deadline 8 votehang votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  refuse_codex
  local rc=0
  start_read_only
  started report_deadline
  within 25 ended "$panel" || fail "report_deadline: the panel waited for a panellist it could not stop"
  wait "$panel" || rc=$?
  alive "$(cat "$repo/pids/codex.child")" || fail "report_deadline: fixture: the protected process did not survive"
  reported report_deadline "$repo/err"
  stopped report_deadline 3 codex
  passes report_deadline "$repo/out"
  [[ "$rc" == 0 ]] || fail "report_deadline: a PASS majority exited $rc"
}
case_report_background() {
  fixture report-background 8 votehang votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  refuse_codex
  start_background report_background
  started report_background
  within 25 ended "$panel" || fail "report_background: the panel waited for a panellist it could not stop"
  reported report_background "$verifier_log"
  passes report_background "$verdict"
}
case_report_stop() {
  fixture report-stop 60 votehang votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  refuse_codex
  start_read_only
  started report_stop
  builtin kill -TERM "$panel"
  within "$panel_limit" ended "$panel" || fail "report_stop: the panel was still running two seconds after TERM"
  reported report_stop "$repo/err"
  said_stopped report_stop TERM "$repo/err"
  stopped report_stop 3 codex
}

# panel-run-tree-smoke.sh, interrupted while its first panel is running.
run_tree_smoke() {
  fixture "$1" 60 hang hang hang
  mkdir "$repo/bin"
  cat >"$repo/bin/sleep" <<'STUB'
#!/usr/bin/env bash
[[ "$*" != 30 ]] || echo "$$" >"$FIXTURE/pids/sleeper.$$"
exec /bin/sleep "$@"
STUB
  chmod +x "$repo/bin/sleep"
  [[ "$1" != smoke-report ]] || {
    # From the interruption on, nothing the smoke recorded can be stopped.
    kill() {
      [[ "$1" == -0 || ! -e "$FIXTURE/refuse" ]] || return 1
      builtin kill "$@"
    }
    export -f kill
  }
  PATH="$repo/bin:$PATH" bash "$root/scripts/panel-run-tree-smoke.sh" >"$repo/out" 2>"$repo/err" &
  smoke=$!
  echo "$smoke" >"$repo/pids/smoke"
  within 60 smoke_panel_up || fail "$1: fixture: the smoke's first panel did not start: $(tail -n1 "$repo/out")"
  for file in "$repo"/tmp/*/70-panel-pass/state/active-agents/*.json; do
    pid="$(jq -r '.pid' "$file")"
    echo "$pid" >"$repo/pids/agent.$pid"
  done
  : >"$repo/refuse"
  builtin kill -TERM "$smoke"
  # The card lets the smoke wait five seconds; the other five are for a busy host.
  within 10 ended "$smoke" || fail "$1: the interrupted smoke was still running after its five seconds and five more"
  wait "$smoke"
}
smoke_panel_up() {
  [[ "$(find "$repo/pids" -name 'sleeper.*' | wc -l | tr -d ' ')" -ge 3 ]] || return 1
  [[ "$(find "$repo"/tmp/*/70-panel-pass/state/active-agents -name '*.json' 2>/dev/null | wc -l | tr -d ' ')" -ge 4 ]]
}
case_smoke_interrupted() {
  local f
  run_tree_smoke smoke-interrupted
  for f in "$repo"/pids/sleeper.* "$repo"/pids/agent.*; do
    within 3 gone "$(basename "$f")" || fail "smoke_interrupted: $(basename "$f") outlived the interrupted panel-run-tree-smoke.sh"
  done
  [[ -z "$(ls -A "$repo/tmp")" ]] || fail "smoke_interrupted: the interrupted smoke left its temporary directory"
  silent smoke_interrupted "$repo/err"
}
case_smoke_report() {
  local f want got
  run_tree_smoke smoke-report
  for f in "$repo"/pids/agent.* "$repo"/pids/sleeper.*; do
    alive "$(cat "$f")" || fail "smoke_report: fixture: $(basename "$f") did not survive the refused signals"
  done
  # The smoke recorded the panel and its three panellists. The sleepers below them
  # are not in its records, so it names each of the four once and nothing else.
  want="$(for f in "$repo"/pids/agent.*; do
    printf 'panel-run-tree-smoke: incomplete cleanup: process %s is still running\n' "$(cat "$f")"
  done | sort)"
  got="$(grep -i 'incomplete cleanup' "$repo/err" | sort)"
  [[ "$(wc -l <<<"$want" | tr -d ' ')" == 4 ]] || fail "smoke_report: fixture: the smoke did not record four processes"
  [[ "$got" == "$want" ]] || fail "smoke_report: want one line for each of the four recorded processes, got: $(tr '\n' ';' <<<"$got")"
}

# The guide no longer promises a synthesis from every panel, and names both lines.
case_guidance() {
  local guide="$root/docs/verifier-panel.md" text
  text="$(tr -s '[:space:]' ' ' <"$guide")"
  [[ "$text" != *"panel always writes a synthesis"* ]] || fail "guidance: docs/verifier-panel.md still says the panel always writes a synthesis"
  [[ "$text" == *"panel: incomplete cleanup:"* ]] || fail "guidance: docs/verifier-panel.md does not name the incomplete cleanup line"
  [[ "$text" == *"panel: stopped by"* ]] || fail "guidance: docs/verifier-panel.md does not name the stopped line"
}

# Controls: true before the change and after it.
control_ordinary() {
  fixture ordinary 60 vote vote vote
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  local rc=0
  start_read_only
  wait "$panel" || rc=$?
  passes ordinary "$repo/out"
  [[ "$rc" == 0 ]] || fail "ordinary: a PASS panel exited $rc"
  stopped ordinary
  silent ordinary "$repo/err"
}
# Two bystanders: one in the panel's own process group (see start_read_only), one
# in another.
control_bystanders() {
  fixture bystanders 8 votehang votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  local near far
  python3 -c 'import os; os.setsid(); os.execvp("sleep", ["sleep", "60"])' & far=$!
  echo "$far" >"$repo/pids/far"
  start_read_only
  started bystanders
  near="$(cat "$repo/pids/near")"
  alive "$near" && alive "$far" || fail "bystanders: fixture: a bystander was not running before the stop"
  wait "$panel"
  sleep 1
  alive "$near" || fail "bystanders: a process in the caller's group was stopped with the panel"
  alive "$far" || fail "bystanders: an unrelated process was stopped with the panel"
}
# A group that emptied when its panellist finished is not signalled later: by the
# deadline its id may belong to somebody else.
control_exited() {
  fixture exited 8 vote votehang hang
  export AUTOMETTA_PANEL_POLL_INTERVAL=1
  local group
  kill() {
    local IFS=' '
    printf ' %s \n' "$*" >>"$FIXTURE/signals"
    builtin kill "$@"
  }
  export -f kill
  start_read_only
  within 20 all_exited_started || fail "exited: fixture: the three panellists did not start"
  wait "$panel"
  grep -q ' -0 ' "$repo/signals" || fail "exited: fixture: the panel's signals were not seen"
  for group in "$(cat "$repo/groups/opus")" "$(cat "$repo/opus.wrapper")"; do
    ! grep -v ' -0 ' "$repo/signals" | grep -qE " -?$group " ||
      fail "exited: the panel signalled $group, whose process had finished: $(grep -v ' -0 ' "$repo/signals" | grep -m1 -E " -?$group ")"
  done
}
all_exited_started() {
  recorded opus.leader sonnet.leader codex.leader || return 1
  [[ -s "$repo/opus.wrapper" ]] || sed -n 's/^panel: pids opus=\([0-9]*\) .*/\1/p' "$repo/err" >"$repo/opus.wrapper"
  [[ -s "$repo/opus.wrapper" ]]
}
control_owner() {
  [[ "$("$root/scripts/check-contract-test-gate.sh" print "$root/scripts/panel-run-tree-smoke.sh")" == "$owner_digest" ]] ||
    fail "owner: the frozen block of card 170 in scripts/panel-run-tree-smoke.sh changed"
}

cases=(case_deadline case_stubborn case_finished case_signal_TERM case_signal_INT case_signal_HUP case_signal_launching case_tick_stop
  case_unrecorded case_launcher_dies
  case_report_deadline case_report_background case_report_stop case_smoke_interrupted case_smoke_report case_guidance)
controls=(control_ordinary control_bystanders control_exited control_owner)
if [[ "${1:-}" == controls ]]; then
  selected=("${controls[@]}")
elif [[ $# -gt 0 ]]; then
  selected=("$@")
else
  selected=("${cases[@]}")
fi
passed=0
for name in "${selected[@]}"; do
  : >"$scratch/said"
  if ( "$name" ) >"$scratch/said" 2>"$scratch/notes"; then
    passed=$((passed + 1))
  elif [[ ! -s "$scratch/said" ]]; then
    tail -n 3 "$scratch/notes"
  fi
  cat "$scratch/said"
  sweep
done
[[ "$passed" == "${#selected[@]}" ]] || fail "$passed of ${#selected[@]} cases passed"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 394-panel-cleanup: %s cases\n' "$passed"
