#!/usr/bin/env bash
# Frozen contract for stage card 362. A package install that briefly takes yq
# off PATH does not halt a subscriber, and the installer keeps every
# subscriber's tick out while it runs. A GUI seat is not started on a battery
# host that can sleep, and a verdict whose environment failures came from a
# run the host slept through is set aside once instead of judged.
#
# Every case builds a throwaway subscriber inside a temporary HOME and drives
# the real scripts: add-stage.sh, the tick's own fire (_process_repo_locked)
# and install-homebrew-local.sh from a copied tree. The verifier process, the
# provider-window, network and route gates and the state-branch snapshot are
# stood in for. Stubs on PATH replace op-fetch, brew and pmset, so no case
# reads this host's power state or touches its packages.
#
# Usage: halt-guards-contract-smoke.sh [case|controls]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local pid
  while IFS= read -r pid; do
    [[ -n "$pid" ]] && builtin kill "$pid" 2>/dev/null || true
  done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 362-halt-guards: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/362-halt-guards.md
only="${1:-}"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_ALLOW_PROTOCOL=file PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 FIXTURE_PIDS="$scratch/pids" FIXTURE_POWER="$scratch/power"
mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_ESCALATIONS" "$HOME/repos" "$scratch/bin" "$FIXTURE_POWER"
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$FIXTURE_PIDS"
exec sleep 7193
STUB
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
# The three reads the card names, in pmset's own layout. Anything else fails.
cat >"$scratch/bin/pmset" <<'STUB'
#!/bin/sh
[ ! -e "$FIXTURE_POWER/broken" ] || exit 1
case "$*" in
  '-g') cat "$FIXTURE_POWER/settings" ;;
  '-g batt') cat "$FIXTURE_POWER/batt" ;;
  '-g log') cat "$FIXTURE_POWER/log" ;;
  *) exit 64 ;;
esac
STUB
chmod +x "$scratch/bin/op-fetch" "$scratch/bin/git-push-check" "$scratch/bin/pmset"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'

quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
commit_state_branch() { return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
id=01-seat
worker_id='GPT-6.2 Sol <gpt-6-2-sol@local>'
verifier_id='Claude Opus 5.6 <claude-opus-5-6@local>'

spawn_verifier_for_stage() {
  local repo_root="$2" pid
  sleep 7193 &
  pid=$!
  printf '%s\n' "$pid" >>"$scratch/pids"
  printf 'Total tokens: 4321\n' >"$repo_root/state/logs/$id-verifier.log"
  state_apply_json "$repo_root/state/state.yaml" \
    '(.stages[] | select(.id == $id)).verifier_pid = $pid
     | (.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' \
    --arg id "$id" --argjson pid "$pid"
}

# power SOURCE SLEEP [SLEEPDISABLED]: the host's power source and sleep rows.
power() {
  printf "Now drawing from '%s'\n -InternalBattery-0 (id=1)\t80%%; discharging; present: true\n" "$1" >"$FIXTURE_POWER/batt"
  printf 'System-wide power settings:\n SleepDisabled\t\t%s\nCurrently in use:\n standby              1\n powernap             1\n disksleep            10\n sleep                %s\n displaysleep         10\n womp                 1\n' \
    "${3:-0}" "$2" >"$FIXTURE_POWER/settings"
  : >"$FIXTURE_POWER/log"
  rm -f "$FIXTURE_POWER/broken"
}

# new_repo NAME [GUI-VALUE]
new_repo() {
  name="$1"
  repo="$HOME/repos/$name"
  yaml="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  log_file="$scratch/$name.tick.log"
  aside="$repo/state/uat/$id/host-sleep"
  mkdir -p "$repo/stage-cards"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf 'state/**\n' >"$repo/.gitignore"
  printf 'base\n' >"$repo/work.txt"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker_id" "$verifier_id"
    [[ -z "${2:-}" ]] || printf -- '- **Requires GUI:** %s\n' "$2"
    printf -- '- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n- **Path claims:** work.txt\n'
    printf '\n## Deliverables\n\n1. `work.txt`: the work.\n'
    printf '\n## Acceptance criteria\n\n1. The frame time holds.\n2. The result is right.\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 90 minutes\n- **Spend basis:** 1M tokens\n'
  } >"$repo/stage-cards/$id.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":5,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$budget"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >"$scratch/$name.admit.log" 2>&1 \
    || die "setup: the card was refused at admission: $(tail -n 1 "$scratch/$name.admit.log")"
}
st() { state_json "$yaml" | jq -r --arg id "$id" "[.stages[] | select(.id == \$id)][0]$1 // empty"; }
bd() { jq -r "$1" "$budget"; }
tick() { ( set -e; _process_repo_locked "$repo" "" ) >>"$log_file" 2>&1 || true; }
last_log() { tail -n 2 "$log_file" | tr '\n' ' '; }
stop_pid() {
  local i
  [[ -n "$1" ]] || die "setup: no recorded process to stop (tick log: $(last_log))"
  builtin kill "$1" 2>/dev/null || true
  for i in $(seq 1 100); do
    builtin kill -0 "$1" 2>/dev/null || return 0
    sleep 0.1
  done
  die "setup: process $1 did not exit"
}
started() { [[ "$(st .status)" == in_progress && -n "$(st .worker_pid)" ]] || die "$1 (status '$(st .status)', tick log: $(last_log))"; }
worker_done() {
  work="$(worktree_path_for_stage "$repo" "$id")"
  printf 'finished work\n' >"$work/work.txt"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture worker"}' >"$repo/state/envelopes/$id.json"
  stop_pid "$(st .worker_pid)"
}
verifying() {
  local i
  for i in 1 2 3; do
    [[ -z "$(st .verifier_pid)" ]] || return 0
    tick
  done
  [[ -n "$(st .verifier_pid)" ]] || die "$1 (tick log: $(last_log))"
}

# ---- yq -----------------------------------------------------------------
# without_yq COMMAND...: run it with every PATH directory that holds a yq
# mirrored minus yq, as a relink leaves it.
without_yq() {
  local dir path='' n=0 saved="$PATH"
  if [[ ! -e "$scratch/no-yq.path" ]]; then
    local -a dirs=()
    IFS=: read -r -a dirs <<<"$PATH"
    for dir in "${dirs[@]}"; do
      if [[ -e "$dir/yq" ]]; then
        n=$((n + 1))
        mkdir -p "$scratch/no-yq/$n"
        find "$dir" -mindepth 1 -maxdepth 1 ! -name yq -exec ln -s {} "$scratch/no-yq/$n/" \;
        dir="$scratch/no-yq/$n"
      fi
      path="$path${path:+:}$dir"
    done
    printf '%s\n' "$path" >"$scratch/no-yq.path"
  fi
  PATH="$(cat "$scratch/no-yq.path")"
  hash -r
  if command -v yq >/dev/null 2>&1; then die "setup: yq is still on PATH"; fi
  "$@"
  PATH="$saved"
  hash -r
}
case_yq_one_miss_does_not_halt() {
  local before
  new_repo yq-once
  before="$(cksum <"$yaml")"
  without_yq tick
  [[ "$(bd .halted)" == false ]] || die "one fire without yq halted the repo: $(bd .halt_reason)"
  [[ "$(cksum <"$yaml")" == "$before" ]] || die "a fire without yq changed state.yaml"
  grep -q yq "$log_file" || die "the skipped fire does not name yq in the tick log"
  tick
  started "the next fire, with yq back, did not start the worker"
  [[ "$(bd .halted)" == false && "$(bd .consecutive_failures)" == 0 ]] || die "the repo halted or counted a failure once yq was back"
}
case_yq_separate_misses_do_not_halt() {
  new_repo yq-apart
  without_yq tick
  tick
  without_yq tick
  [[ "$(bd .halted)" == false ]] || die "two misses with a good fire between them halted the repo: $(bd .halt_reason)"
}
case_yq_two_misses_halt() {
  new_repo yq-gone
  without_yq tick
  without_yq tick
  [[ "$(bd .halted)" == true && "$(bd .halt_reason)" == yq-missing ]] || die "two fires in a row without yq left halted=$(bd .halted), reason '$(bd .halt_reason)'"
  [[ "$(bd '.halt_reasons | join(",")')" == yq-missing ]] || die "halt_reasons is $(bd -c .halt_reasons)"
}

# ---- installer ----------------------------------------------------------
# A copied tree, so the installer's own writes stay in scratch.
installer_tree() {
  tree="$scratch/$1-tree"
  lab="$scratch/$1-lab"
  export AUTOMETTA_HOME="$lab/controller" PHAT_CONTROLLER_HOME="$lab/controller" FIXTURE_LAB="$lab"
  mkdir -p "$tree/dashboard/vendor" "$lab/bin" "$lab/brew" "$AUTOMETTA_HOME/subscribers"
  cp -R "$root/scripts" "$root/packaging" "$tree/"
  : >"$tree/dashboard/vendor/chart.min.js"
  : >"$lab/calls"
  FIXTURE_CHART_SHA="$(sed -n 's/^chartjs_sha256="\(.*\)"$/\1/p' "$root/scripts/install-homebrew-local.sh")"
  FIXTURE_SHASUM="$(command -v shasum)"
  [[ -n "$FIXTURE_CHART_SHA" ]] || die "setup: no pinned Chart.js digest in the installer"
  export FIXTURE_CHART_SHA FIXTURE_SHASUM
  cat >"$lab/bin/shasum" <<'STUB'
#!/bin/sh
case "$*" in *chart.min.js) printf '%s  chart\n' "$FIXTURE_CHART_SHA" ;; *) exec "$FIXTURE_SHASUM" "$@" ;; esac
STUB
  printf '%s\n' '#!/bin/sh' 'echo "fixture: no network" >&2' 'exit 1' >"$lab/bin/curl"
  # During the package step, record for each subscriber whether a live
  # process holds its tick lock.
  cat >"$lab/bin/brew" <<'STUB'
#!/bin/sh
case "$1" in
  --repository) printf '%s\n' "$FIXTURE_LAB/brew" ;;
  list) exit "${FIXTURE_BREW_LISTED:-0}" ;;
  install|reinstall)
    printf '%s\n' "$1" >>"$FIXTURE_LAB/calls"
    for state in "$FIXTURE_LAB"/repos/*/state; do
      repo="$(basename "$(dirname "$state")")"
      pid="$(cat "$state/.tick.lock/pid" 2>/dev/null)"
      if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then echo "$repo held"; else echo "$repo free"; fi
    done >"$FIXTURE_LAB/locks"
    exit "${FIXTURE_BREW_RC:-0}" ;;
  *) exit 64 ;;
esac
STUB
  chmod +x "$lab/bin/shasum" "$lab/bin/curl" "$lab/bin/brew"
}
# subscriber NAME ENABLED [no-state|absent]
subscriber() {
  case "${3:-}" in
    absent) ;;
    no-state) mkdir -p "$lab/repos/$1" ;;
    *) mkdir -p "$lab/repos/$1/state" ;;
  esac
  printf 'repo_path: "%s"\nenabled: %s\nweight: 1\n' "$lab/repos/$1" "$2" >"$AUTOMETTA_HOME/subscribers/$1.yaml"
}
install_rc() {
  local rc=0
  PATH="$lab/bin:$PATH" bash "$tree/scripts/install-homebrew-local.sh" "$@" >"$lab/out" 2>&1 </dev/null || rc=$?
  printf '%s\n' "$rc"
}
locks_left() { find "$lab/repos" -name .tick.lock 2>/dev/null | sort | tr '\n' ' '; }
case_install_holds_every_tick_lock() {
  local rc
  installer_tree holds
  subscriber alpha true
  subscriber beta true
  subscriber retired false
  subscriber bare true no-state
  subscriber gone true absent
  # A crashed tick's lock is reclaimed, not waited on.
  mkdir "$lab/repos/beta/state/.tick.lock"
  printf '99999999\n' >"$lab/repos/beta/state/.tick.lock/pid"
  rc="$(AUTOMETTA_INSTALL_LOCK_WAIT_SECONDS=3 install_rc)"
  [[ "$rc" == 0 && "$(cat "$lab/calls")" == reinstall ]] || die "the install exited $rc: $(tail -n 1 "$lab/out")"
  [[ "$(cat "$lab/locks")" == $'alpha held\nbeta held\nretired free' ]] || die "tick locks during the package step: $(tr '\n' ',' <"$lab/locks")"
  [[ -z "$(locks_left)" ]] || die "the finished install left a tick lock: $(locks_left)"
}
case_install_waits_then_refuses() {
  local rc holder began took
  installer_tree busy
  subscriber alpha true
  subscriber beta true
  sleep 7193 &
  holder=$!
  printf '%s\n' "$holder" >>"$scratch/pids"
  mkdir "$lab/repos/beta/state/.tick.lock"
  printf '%s\n' "$holder" >"$lab/repos/beta/state/.tick.lock/pid"
  began="$(date +%s)"
  rc="$(AUTOMETTA_INSTALL_LOCK_WAIT_SECONDS=6 install_rc)"
  took=$(($(date +%s) - began))
  [[ "$rc" != 0 && ! -s "$lab/calls" ]] || die "with a tick running in beta the install exited $rc and ran: $(tr '\n' ' ' <"$lab/calls")"
  grep -q "$lab/repos/beta" "$lab/out" || die "the refusal does not name the busy subscriber: $(tail -n 1 "$lab/out")"
  [[ "$(cat "$lab/repos/beta/state/.tick.lock/pid" 2>/dev/null)" == "$holder" ]] || die "the refused install removed the running tick's lock"
  [[ ! -e "$lab/repos/alpha/state/.tick.lock" ]] || die "the refused install kept alpha's lock"
  # A second of rounding below; above, room for a busy host but not for the
  # default of 120.
  (( took >= 5 && took < 90 )) || die "told to wait 6 seconds, the install refused after $took"
  # A tick that ends inside it lets the install through.
  ( sleep 2; rm -rf "$lab/repos/beta/state/.tick.lock" ) &
  rc="$(AUTOMETTA_INSTALL_LOCK_WAIT_SECONDS=30 install_rc)"
  wait $! 2>/dev/null || true
  [[ "$rc" == 0 && "$(cat "$lab/calls")" == reinstall ]] || die "the install did not go on once the tick ended (exit $rc: $(tail -n 1 "$lab/out"))"
}
case_install_failure_releases_locks() {
  local rc
  installer_tree broken
  subscriber alpha true
  rc="$(FIXTURE_BREW_LISTED=1 FIXTURE_BREW_RC=7 install_rc)"
  [[ "$rc" != 0 && "$(cat "$lab/calls")" == install ]] || die "a failed package step exited $rc after: $(tr '\n' ' ' <"$lab/calls")"
  [[ -z "$(locks_left)" ]] || die "a failed install left a tick lock: $(locks_left)"
}
case_install_dry_run_takes_no_lock() {
  local rc
  installer_tree dry
  subscriber alpha true
  mkdir "$lab/repos/alpha/state/.tick.lock"
  printf '%s\n' "$$" >"$lab/repos/alpha/state/.tick.lock/pid"
  rc="$(AUTOMETTA_INSTALL_LOCK_WAIT_SECONDS=1 install_rc --dry-run)"
  [[ "$rc" == 0 && ! -s "$lab/calls" ]] || die "a dry run beside a running tick exited $rc"
  [[ "$(cat "$lab/repos/alpha/state/.tick.lock/pid")" == "$$" ]] || die "a dry run touched the running tick's lock"
}

# ---- battery hold -------------------------------------------------------
untouched() {
  [[ "$(bd .halted)" == false && "$(bd .consecutive_failures)" == 0 ]] || die "$1 halted the repo or counted a failure"
  [[ "$(bd .clock_ticks_used)" == "$2" ]] || die "$1 charged a work tick ($2 -> $(bd .clock_ticks_used))"
  [[ "$(bd .idle_ticks_used)" == "$3" ]] || die "$1 did not charge one idle tick a fire ($(bd .idle_ticks_used), not $3)"
}
case_battery_holds_a_gui_worker() {
  new_repo battery-worker true
  # An assertion does not survive a closed lid, so it does not lift the hold.
  power 'Battery Power' '1 (sleep prevented by caffeinate)'
  tick
  tick
  [[ "$(st .status)" == pending && -z "$(st .started_at)" ]] || die "a GUI worker started on battery with sleep enabled (status '$(st .status)')"
  [[ ! -e "$(worktree_path_for_stage "$repo" "$id")" ]] || die "the hold cut a run worktree"
  untouched "the hold" 0 2
  grep -F "$id" "$log_file" | grep -qi battery || die "no tick-log line names the stage and the battery"
  power 'AC Power' 1
  tick
  started "back on AC power the worker did not start"
}
case_battery_holds_a_gui_verifier() {
  local used idle
  new_repo battery-verifier true
  power 'AC Power' 1
  tick
  started "setup: the worker was not dispatched"
  worker_done
  power 'Battery Power' 1
  used="$(bd .clock_ticks_used)"
  idle="$(bd .idle_ticks_used)"
  # This fire also collects the finished worker, so it did work.
  tick
  [[ -z "$(st .worker_pid)" ]] || die "setup: the first held fire did not collect the worker"
  [[ "$(bd .clock_ticks_used)" == $((used + 1)) && "$(bd .idle_ticks_used)" == "$idle" ]] \
    || die "a held fire that collected the worker was not charged as one work tick (work $used -> $(bd .clock_ticks_used), idle $idle -> $(bd .idle_ticks_used))"
  tick
  [[ -z "$(st .verifier_pid)" && "$(st .status)" == in_progress ]] || die "a GUI verifier started on battery with sleep enabled (status '$(st .status)')"
  [[ "$(st '.verifier_attempts')" =~ ^0?$ && -z "$(st .verifier_started_at)" ]] || die "the hold spent a verifier attempt"
  untouched "the hold" "$((used + 1))" "$((idle + 1))"
  power 'AC Power' 1
  verifying "back on AC power the verifier did not start"
  [[ "$(st .verifier_attempts)" == 1 ]] || die "the released verifier is attempt $(st .verifier_attempts), not 1"
}
case_other_starts_are_not_held() {
  local row gui source sleep disabled n=0
  while IFS='|' read -r row gui source sleep disabled; do
    new_repo "start-$row" "$gui"
    power "$source" "$sleep" "$disabled"
    [[ "$row" != no-reading ]] || : >"$FIXTURE_POWER/broken"
    tick
    started "$row: the worker was held"
    n=$((n + 1))
  done <<'ROWS'
no-gui||Battery Power|1|0
gui-false|false|Battery Power|1|0
sleep-never|true|Battery Power|0|0
sleep-disabled|true|Battery Power|1|1
ac-power|true|AC Power|1|0
no-reading|true|Battery Power|1|0
ROWS
  (( n == 6 )) || die "$n start rows ran, not 6"
}

# ---- host sleep ---------------------------------------------------------
# judged NAME GUI OVERALL CLASS-1 CLASS-2: take the stage to a finished
# verifier that ran from 55 minutes ago to 5 minutes ago. A class of PASS
# passes that criterion. The next tick collects the verdict.
judged() {
  new_repo "$1" "$2"
  power 'AC Power' 1
  tick
  started "setup: the worker was not dispatched"
  worker_done
  verdict "$3" "$4" "$5"
}
verdict() {
  verifying "setup: the verifier was not dispatched"
  local pid
  pid="$(st .verifier_pid)"
  now="$(date +%s)"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)).verifier_started_at = ($at | todate)' --arg id "$id" --argjson at "$((now - 3300))"
  jq -n --arg id "$id" --arg overall "$1" --arg one "$2" --arg two "$3" '
    def row($n; $class): {id:$n, name:"criterion \($n)"} + (if $class == "PASS" then {verdict:"PASS", evidence:"ok"}
      else {verdict:"FAIL", evidence:"fixture", failure_class:$class, defect_class:"fixture", breaks:"criterion \($n)"} end);
    {stage_id:$id, overall:$overall, headline:"fixture verdict", criteria:[row(1; $one), row(2; $two)]}' >"$repo/state/verifiers/$id.json"
  python3 -c 'import os, sys; os.utime(sys.argv[1], (int(sys.argv[2]),) * 2)' "$repo/state/verifiers/$id.json" "$((now - 300))"
  written="$(shasum -a 256 <"$repo/state/verifiers/$id.json")"
  stop_pid "$pid"
}
# sleep_rows KIND AGE...: power-log rows AGE seconds before now, in a zone
# that is not UTC, as the log writes them.
sleep_rows() {
  python3 - "$now" "$@" >>"$FIXTURE_POWER/log" <<'PY'
import datetime, sys
now, kind = int(sys.argv[1]), sys.argv[2]
zone = datetime.timezone(datetime.timedelta(hours=5, minutes=30))
text = {"sleep": ("Sleep", "Entering Sleep state due to 'Maintenance Sleep':TCPKeepAlive=active Using Batt (Charge:54%) 900 secs"),
        "dark": ("Sleep", "Entering DarkWake state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:54%)"),
        "wake": ("Wake", "Wake from Deep Idle [CDNVA] : due to UserActivity Assertion Using Batt (Charge:54%)"),
        "talk": ("Assertions", "PID 1(powerd) Created PreventUserIdleSystemSleep \"Entering Sleep state\" 00:00:00")}[kind]
for age in sys.argv[3:]:
    at = datetime.datetime.fromtimestamp(now - int(age), zone)
    print(f"{at:%Y-%m-%d %H:%M:%S %z} {text[0]:<20}\t{text[1]}")
PY
}
judged_as_today() {
  [[ ! -e "$aside" ]] || die "$1: the verdict was set aside"
  [[ "$(shasum -a 256 <"$repo/state/verifiers/$id.json")" == "$written" ]] || die "$1: the verdict file moved or changed"
  [[ "$(st .status)" == "$2" ]] || die "$1: the stage is '$(st .status)', not $2 (tick log: $(last_log))"
}
case_slept_verdict_is_set_aside_once() {
  local kept
  judged slept true FAIL environment implementation
  sleep_rows sleep 1800
  tick
  [[ "$(st .status)" == in_progress && "$(state_json "$yaml" | jq -r .current_stage)" == "$id" ]] || die "a verdict from a run the host slept through was judged (status '$(st .status)')"
  [[ -z "$(st .fix_loop)$(st .referee_pid)$(st .fix_loop_admission)" ]] || die "the set-aside verdict opened a fix loop or a referee"
  [[ "$(st .verifier_attempts)" =~ ^0?$ ]] || die "the set-aside verdict spent verifier attempt $(st .verifier_attempts)"
  [[ "$(bd .halted)" == false && "$(bd .consecutive_failures)" == 0 ]] || die "the set-aside verdict halted the repo or counted a failure"
  [[ ! -e "$repo/state/verifiers/$id.json" ]] || die "the set-aside verdict is still where the tick collects verdicts"
  kept="$(find "$aside" -type f 2>/dev/null || true)"
  [[ -n "$kept" && "$(shasum -a 256 <"$kept")" == "$written" ]] || die "the verdict was not kept unchanged as one file under state/uat/$id/host-sleep"
  [[ "$(jq -s '[.[] | select(.stage_id == "'"$id"'" and .role == "verifier")] | length' "$repo/state/cost-log.jsonl")" == 1 ]] || die "the verifier that ran was not costed exactly once"
  [[ "$(jq -s '[.[] | select(.stage_id == "'"$id"'" and .role == "verifier") | .total_tokens] | add' "$repo/state/cost-log.jsonl")" == 4321 && "$(bd .tokens_spent)" == 4321 ]] \
    || die "the 4321 tokens the verifier used are not all charged (cost log $(jq -c 'select(.role == "verifier") | .total_tokens' "$repo/state/cost-log.jsonl"), budget $(bd .tokens_spent))"
  grep -F "$id" "$log_file" | grep -qi 'slept' || die "no tick-log line says the host slept during $id"
  [[ "$(cat "$work/work.txt")" == 'finished work' ]] || die "the candidate changed"
  # A fresh verifier judges the same candidate. If the host sleeps again the
  # verdict stands, so a sleeping host cannot buy verifiers without end.
  : >"$FIXTURE_POWER/log"
  verdict FAIL environment implementation
  [[ "$(st .verifier_attempts)" == 1 ]] || die "the fresh verifier is attempt $(st .verifier_attempts), not 1"
  sleep_rows sleep 1800
  tick
  [[ "$(st .status)" == verifier_failed ]] || die "the second slept verdict was not judged (status '$(st .status)')"
  [[ "$(find "$aside" -type f | wc -l | tr -d ' ')" == 1 && -f "$repo/state/verifiers/$id.json" ]] || die "the second slept verdict was set aside as well"
  # A requeue starts another worker, and its verdict has its own chance.
  "$root/scripts/requeue-stage.sh" "$repo" "$id" >>"$log_file" 2>&1 || die "setup: requeue failed: $(last_log)"
  : >"$FIXTURE_POWER/log"
  tick
  started "setup: the requeued worker was not dispatched"
  worker_done
  verdict FAIL environment implementation
  sleep_rows sleep 1800
  tick
  [[ "$(st .status)" == in_progress && "$(find "$aside" -type f | wc -l | tr -d ' ')" == 2 ]] \
    || die "after a new worker dispatch the first slept verdict was not set aside (status '$(st .status)')"
}
# Intake can rewrite a verdict before it is judged. Here a criterion that was
# not judged turns a claimed PASS into a FAIL.
rewritten() {
  jq '.overall = "PASS" | .criteria[1] |= {id, name, verdict: "NOT JUDGED", evidence: "no time"}' "$repo/state/verifiers/$id.json" >"$scratch/claimed"
  cat "$scratch/claimed" >"$repo/state/verifiers/$id.json"
  python3 -c 'import os, sys; os.utime(sys.argv[1], (int(sys.argv[2]),) * 2)' "$repo/state/verifiers/$id.json" "$((now - 300))"
}
case_rewritten_verdict_keeps_its_time() {
  local kept
  judged rewritten true FAIL environment implementation
  rewritten
  sleep_rows sleep 1800
  tick
  kept="$(find "$aside" -type f 2>/dev/null || true)"
  [[ -n "$kept" ]] || die "a rewritten slept verdict was not set aside (status '$(st .status)')"
  jq -e '.overall == "FAIL" and .criteria[0].failure_class == "environment" and .criteria[1].verdict == "NOT JUDGED"' "$kept" >/dev/null \
    || die "the file kept is not the verdict as judged: $(jq -c . "$kept")"
  cmp -s "$scratch/claimed" "$repo/state/verifiers/$id.as-written.json" || die "the verifier's own bytes were lost"
  # The host slept after the verifier wrote and before the tick collected.
  judged rewritten-late true FAIL environment implementation
  rewritten
  sleep_rows sleep 60
  tick
  [[ ! -e "$aside" && "$(st .status)" == verifier_failed ]] || die "a sleep after the verdict was written counted, because intake rewrote the file (status '$(st .status)')"
}
case_repair_verdicts_stand() {
  local row filter
  # Each excluded alone. Their integrity checks are other cards' contracts.
  guard_reassessment() { return 0; }
  for row in reassessed open-loop; do
    judged "repair-$row" true FAIL environment PASS
    filter='.reassessment = {candidate:$c, verifier_floor:0}'
    [[ "$row" == reassessed ]] || filter='.fixer_round = 1 | .fix_loop = {state:"open", opened_at:"2026-01-01T00:00:00Z", rounds_limit:3, allowance_tokens:9000000, spend_tokens:0, reason:null, cost_offset:0, failure_streaks:{}}'
    state_apply_json "$yaml" "(.stages[] | select(.id == \$id)) |= ($filter)" --arg id "$id" --arg c "$(git -C "$work" rev-parse HEAD)"
    sleep_rows sleep 1800
    tick
    [[ ! -e "$aside" && "$(shasum -a 256 <"$repo/state/verifiers/$id.json")" == "$written" ]] || die "$row: the verdict was set aside"
    [[ "$(st .status)" == verifier_failed && "$(st .verifier_attempts)" == 1 ]] || die "$row: the verdict was not judged (status '$(st .status)', attempts $(st .verifier_attempts), tick log: $(last_log))"
  done
}
case_sleep_outside_the_run_is_ignored() {
  judged outside true FAIL environment PASS
  sleep_rows sleep 3600 60
  sleep_rows dark 1800
  sleep_rows wake 1700
  sleep_rows talk 1600
  tick
  judged_as_today "sleeps before and after the run" verifier_failed
}
case_other_verdicts_stand() {
  judged impl true FAIL implementation PASS
  sleep_rows sleep 1800
  tick
  judged_as_today "no environment failure" verifier_failed
  judged no-gui '' FAIL environment PASS
  sleep_rows sleep 1800
  tick
  judged_as_today "a card without a GUI seat" verifier_failed
  judged no-log true FAIL environment PASS
  : >"$FIXTURE_POWER/broken"
  tick
  judged_as_today "an unreadable power log" verifier_failed
  judged pass true PASS PASS PASS
  sleep_rows sleep 1800
  tick
  judged_as_today "a PASS" completed
}

risks=(yq-one-miss-does-not-halt yq-separate-misses-do-not-halt install-holds-every-tick-lock
  install-waits-then-refuses battery-holds-a-gui-worker battery-holds-a-gui-verifier slept-verdict-is-set-aside-once
  rewritten-verdict-keeps-its-time)
controls=(yq-two-misses-halt install-failure-releases-locks install-dry-run-takes-no-lock
  other-starts-are-not-held sleep-outside-the-run-is-ignored other-verdicts-stand repair-verdicts-stand)
selected=()
for case_id in "${risks[@]}" "${controls[@]}"; do
  if [[ -z "$only" || "$case_id" == "$only" ]]; then selected+=("$case_id"); fi
done
if [[ "$only" == controls ]]; then selected=("${controls[@]}"); fi
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for case_id in "${selected[@]}"; do
  set +e
  ( set -e; "case_${case_id//-/_}" ) >"$scratch/$case_id.out" 2>"$scratch/$case_id.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_id: $(grep -v '^[[:space:]]*$' "$scratch/$case_id.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_id"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 362-halt-guards: %s case(s)\n' "${#selected[@]}"
