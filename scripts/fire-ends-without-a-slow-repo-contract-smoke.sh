#!/usr/bin/env bash
# Frozen contract for stage card 450. A fleet fire ends while a slow subscriber
# is still working, and nothing that kept two ticks off one subscriber is lost.
#
# Every case runs the real scripts/tick.sh from a copied tree against a
# throwaway fleet in a temporary HOME. heartbeat.sh is the seam: tick.sh calls
# it once per subscriber while holding that subscriber's lock, so the stand-in
# can hold one subscriber still. claude, codex, tmux, launchctl and op-fetch
# are stubs that fail. No case needs the process table or the network; cases
# send signals to processes and process groups that they started.
#
# Usage: fire-ends-without-a-slow-repo-contract-smoke.sh [case|controls]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'touch "$scratch/release-all" 2>/dev/null || true; sleep 1; rm -rf "$scratch" 2>/dev/null || { sleep 3; rm -rf "$scratch"; }' EXIT
fail() { printf 'FAIL: 450-fire-ends-without-a-slow-repo: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/450-fire-ends-without-a-slow-repo.md
only="${1:-}"
die() { printf '%s\n' "$1" >&2; exit 1; }
harness="$scratch/harness"
mkdir -p "$harness" "$scratch/bin" "$scratch/home"
cp -R "$root/scripts" "$root/templates" "$root/bin" "$harness/"
for tool in claude codex tmux launchctl op-fetch; do
  printf '#!/bin/sh\nexit 1\n' >"$scratch/bin/$tool"
  chmod +x "$scratch/bin/$tool"
done
cat >"$harness/scripts/heartbeat.sh" <<'STUB'
#!/usr/bin/env bash
set -u
if [ "${1:-}" = --build-check-json ]; then
  printf '{"status":"current","stale":false,"installed_sha":"f","checkout_sha":"f","checked_at":"2026-12-24T00:00:00Z"}\n'
  exit 0
fi
name="$(basename "$1")"
. "$FLEET/../hold.sh"
printf 'start %s\n' "$name" >>"$FLEET/events"
if [ -f "$FLEET/hook" ]; then . "$FLEET/hook"; fi
printf 'end %s\n' "$name" >>"$FLEET/events"
printf 'beat %s\n' "$name"
STUB
# hold SECONDS [FILE]: stay here until the case makes FILE. Give up if the fire
# has not ended after SECONDS, or 300 seconds after that in any event.
cat >"$scratch/hold.sh" <<'STUB'
hold() {
  local n=0
  until [ -e "$FLEET/${2:-release}" ] || [ -e "$SCRATCH/release-all" ]; do
    n=$((n + 1))
    if [ "$n" -ge $(($1 * 5)) ] && { [ ! -e "$FLEET/ended" ] || [ "$n" -ge 1500 ]; }; then : >"$FLEET/gave-up"; break; fi
    sleep 0.2
  done
}
STUB
# hold_mv PATTERN: from now on a fire given "$held_path" stops in the first mv
# whose arguments match PATTERN. That is work deep inside a tick, in a shell the
# process named in the lock has started, and not that process itself.
hold_mv() {
  mkdir -p "$FLEET/bin"
  printf '#!/bin/sh\ncase "$*" in\n  %s) if mkdir "$FLEET/held" 2>/dev/null; then . "$SCRATCH/hold.sh"; hold 30 mv-release; printf "mv done\\n" >>"$FLEET/events"; fi ;;\nesac\nexec /bin/mv "$@"\n' "$1" >"$FLEET/bin/mv"
  chmod +x "$FLEET/bin/mv"
  held_path="$FLEET/bin:$scratch/bin:$PATH"
}
cat >"$harness/scripts/lib/wakeups.py" <<'STUB'
import os, sys
if sys.argv[1:2] == ["flush"]:
    with open(os.path.join(os.environ["FLEET"], "events"), "a") as out:
        out.write("flush\n")
STUB

# new_fleet NAME REPO...: weights follow the order given, not the names.
new_fleet() {
  local name="$1" repo weight=0
  shift
  FLEET="$scratch/$name"
  export FLEET
  mkdir -p "$FLEET/home/subscribers" "$FLEET/home/log" "$FLEET/home/wakeups" "$FLEET/repos"
  printf '{}\n' >"$FLEET/home/wakeups/state.json"
  : >"$FLEET/events"
  for repo in "$@"; do
    weight=$((weight + 10))
    mkdir -p "$FLEET/repos/$repo/state/logs"
    printf 'version: 1\ncurrent_stage: null\nlast_tick_at: "2000-01-01T00:00:00Z"\ntick_count: 0\nclock_tick_budget_remaining: 400\nstages: []\n' \
      >"$FLEET/repos/$repo/state/state.yaml"
    printf '{"version":1,"token_cap_total":1000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,"clock_tick_cap":400,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false,"window_started_at":"%s"}\n' \
      "$(date -u +%F)" >"$FLEET/repos/$repo/state/budget.json"
    printf 'state/**\n' >"$FLEET/repos/$repo/.gitignore"
    git -C "$FLEET/repos/$repo" init -q -b dev
    git -C "$FLEET/repos/$repo" config user.name Fixture
    git -C "$FLEET/repos/$repo" config user.email fixture@local
    git -C "$FLEET/repos/$repo" add .gitignore
    git -C "$FLEET/repos/$repo" -c commit.gpgsign=false commit -qm seed
    printf 'repo_path: "%s"\nweight: %s\nenabled: true\n' "$FLEET/repos/$repo" "$weight" >"$FLEET/home/subscribers/$repo.yaml"
  done
}
# fire [NAME=VALUE...]: one real fleet fire. It waits three seconds for a slow
# subscriber unless told otherwise, or runs without the setting if linger is empty.
linger=AUTOMETTA_FIRE_LINGER_SECONDS=3
fire() {
  local rc=0
  env -u AUTOMETTA_FIRE_PARALLEL -u AUTOMETTA_TICK_PROFILE -u AUTOMETTA_QUOTA_TICK_JSON \
    -u AUTOMETTA_FIRE_LINGER_SECONDS ${linger:+"$linger"} SCRATCH="$scratch" \
    HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/.config" CODEX_HOME="$scratch/home/.codex" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1 \
    AUTOMETTA_ROOT="$harness" AUTOMETTA_HOME="$FLEET/home" PHAT_CONTROLLER_HOME="$FLEET/home" \
    AUTOMETTA_ESCALATIONS="$FLEET/escalations" AUTOMETTA_NOTIFY=0 PATH="$scratch/bin:$PATH" "$@" \
    "$harness/scripts/tick.sh" >>"$FLEET/out" 2>&1 || rc=$?
  touch "$FLEET/ended"
  return "$rc"
}
ticks() { yq -r '.tick_count' "$FLEET/repos/$1/state/state.yaml"; }
tick_log() { cat "$FLEET/home/log"/tick-*.log; }
event_count() { grep -c "^$1\$" "$FLEET/events" || true; }
holder() { cat "$FLEET/repos/$1/state/.tick.lock/pid" 2>/dev/null || true; }
# until_true SECONDS COMMAND...
until_true() {
  local n=$(($1 * 5))
  shift
  until "$@"; do
    n=$((n - 1))
    (( n > 0 )) || return 1
    sleep 0.2
  done
}
dead() { ! kill -0 "$1" 2>/dev/null; }
# ticked_again REPO COUNT: fire, and see whether REPO has been begun COUNT times.
ticked_again() { fire && [[ "$(event_count "start $1")" == "$2" ]]; }
# line_of N EVENT: the line of the Nth such event, or 0.
line_of() { grep -n "^$2\$" "$FLEET/events" | sed -n "$1p" | cut -d: -f1 | grep . || printf '0\n'; }
unlocked() { [[ ! -e "$FLEET/repos/$1/state/.tick.lock" ]]; }
event_seen() { grep -q "^$1\$" "$FLEET/events"; }
# The fire has returned; REPO must still be at work.
still_working() {
  [[ ! -e "$FLEET/gave-up" ]] || die "the fire waited for $1 to finish"
  event_seen "start $1" || die "the fire ended before $1 had begun"
  ! event_seen "end $1" || die "setup: $1 had already finished"
}
hold_slow='[ "$name" != slow ] || hold 30'

case_the_fire_ends_without_it() {
  new_fleet ends slow a b
  # a and b must finish in time on a busy host too: one left working flushes again.
  printf '%s\n' '[ "$name" != slow ] || hold 60' >"$FLEET/hook"
  fire AUTOMETTA_FIRE_LINGER_SECONDS=20 || die "the fire exited $?"
  still_working slow
  [[ "$(ticks slow)$(ticks a)$(ticks b)" == 011 ]] || die "tick counts at the end of the fire: $(ticks slow) $(ticks a) $(ticks b)"
  [[ "$(tick_log | grep -cF "subscriber $FLEET/repos/slow is still working; the fire ends without it")" == 1 ]] \
    || die "the tick log does not say once that slow was left working"
  [[ "$(event_count flush)" == 1 && "$(tail -n 1 "$FLEET/events")" == flush ]] || die "the fire did not flush wake-ups once as it ended"
  touch "$FLEET/release"
  until_true 30 unlocked slow || die "slow never released its lock"
  [[ "$(ticks slow)" == 1 ]] || die "slow did not finish its tick after the fire ended"
  until_true 60 eval '[[ "$(event_count flush)" == 2 ]]' || die "wake-ups were not flushed when slow finished"
  [[ "$(tail -n 1 "$FLEET/events")" == flush ]] || die "wake-ups were flushed before slow finished"
}

# The lock names a process that lives as long as the work does.
case_no_second_tick_joins_it() {
  local pid
  new_fleet joins slow a
  printf '%s\n' "$hold_slow" >"$FLEET/hook"
  fire || die "the fire exited $?"
  still_working slow
  pid="$(holder slow)"
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null || die "the lock of a subscriber still at work names no live process ('$pid')"
  fire || die "the second fire exited $?"
  [[ "$(event_count 'start slow')" == 1 ]] || die "a second fire worked on slow beside the first"
  [[ "$(holder slow)" == "$pid" ]] || die "the held lock changed hands"
  tick_log | grep -cF "tick already in progress for $FLEET/repos/slow, skipping" >/dev/null || die "the skip was not logged"
  [[ "$(ticks a)" == 2 ]] || die "the second fire did not tick the other subscriber"
  touch "$FLEET/release"
  until_true 30 unlocked slow || die "slow never released its lock"
  fire || die "the third fire exited $?"
  [[ "$(ticks slow)$(ticks a)" == 23 ]] || die "after slow finished, a fire did not tick it again"
}

# Kill the process the lock names while a shell it started is still changing
# the repo. The start of a subscriber comes before any dispatch in its tick, so
# a repo that is not begun again has no second worker either.
case_a_killed_tick_is_not_joined() {
  local pid
  new_fleet killed slow a
  hold_mv '*/repos/slow/state/state.yaml'
  fire PATH="$held_path" || die "the fire exited $?"
  [[ ! -e "$FLEET/gave-up" ]] || die "the fire waited for slow to finish"
  [[ -d "$FLEET/held" ]] && event_seen 'end slow' && ! event_seen 'mv done' || die "setup: slow is not held inside its tick"
  pid="$(holder slow)"
  kill -KILL "$pid" 2>/dev/null || die "the lock names no live process ('$pid')"
  until_true 15 dead "$pid" || die "setup: the process named in the lock did not die"
  fire || die "the second fire exited $?"
  [[ "$(event_count 'start slow')" == 1 ]] || die "a second tick joined a repo where a killed tick's work was still running"
  [[ "$(holder slow)" == "$pid" ]] || die "the lock changed hands while a killed tick's work was still running"
  tick_log | grep -cF "tick already in progress for $FLEET/repos/slow, skipping" >/dev/null || die "the skip was not logged"
  [[ "$(ticks a)" == 2 ]] || die "the second fire did not tick the other subscriber"
  ! bash -c 'set -euo pipefail; source "$1/scripts/subscribers.sh"; acquire_repo_lock "$2"' _ "$root" "$FLEET/repos/slow" 2>/dev/null \
    || die "a verb took the lock while a killed tick's work was still running"
  bash -c 'source "$1/scripts/refresh-repo.sh"; autometta_repo_stage_in_flight "$2"' _ "$root" "$FLEET/repos/slow" >/dev/null 2>&1 \
    || die "refresh-repo.sh sees no tick in a repo where a killed tick's work is still running"
  ! event_seen 'mv done' || die "setup: the held work ended too early"
  touch "$FLEET/mv-release"
  until_true 30 event_seen 'mv done' || die "setup: the held work did not end"
  until_true 10 ticked_again slow 2 || die "once the work was gone, no fire reclaimed the lock"
  (( $(line_of 1 'mv done') < $(line_of 2 'start slow') )) || die "slow was begun again before the killed tick's work was gone"
}

# The agents a tick starts outlive it on purpose. They are no part of its work:
# a lock that waited for them would keep the watchdog out of the repo. Workers
# already lead their own process group.
case_a_verifier_is_not_the_ticks_work() {
  local family identity repo pid
  for family in claude codex; do
    new_fleet "verifier-$family" repo
    repo="$FLEET/repos/repo"
    identity='Claude Opus 5.6 <claude-opus-5-6@local>'
    [[ "$family" == claude ]] || identity='GPT-6.2 Sol <gpt-6-2-sol@local>'
    mkdir -p "$repo/stage-cards" "$repo/templates" "$repo/state/verifiers" "$FLEET/bin"
    cp "$root/templates/verifier-prompt.md" "$repo/templates/"
    printf '# Stage card 20-check: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <fixture@local>\n- **Worker:** Fixture <fixture@local>\n- **Verifier:** %s\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** None\n' "$identity" >"$repo/stage-cards/20-check.md"
    git -C "$repo" add stage-cards templates
    git -C "$repo" -c commit.gpgsign=false commit -qm card
    printf 'version: 1\ncurrent_stage: 20-check\nlast_tick_at: "2026-08-23T00:00:00Z"\ntick_count: 1\nclock_tick_budget_remaining: 399\nstages:\n  - id: 20-check\n    status: in_progress\n    started_at: "2026-08-23T00:00:00Z"\n    worker: "Fixture <fixture@local>"\n    verifier: "%s"\n    verifier_attempts: 1\n    base_branch: dev\n    verifier_artefact: state/verifiers/20-check.json\n' "$identity" >"$repo/state/state.yaml"
    printf '#!/bin/bash\n: >"$FLEET/agent"\n. "$SCRATCH/hold.sh"\nhold 60\n' >"$FLEET/bin/op-fetch"
    printf '#!/bin/sh\nexit 0\n' | tee "$FLEET/bin/codex" >"$FLEET/bin/claude"
    chmod +x "$FLEET/bin"/*
    env -u AUTOMETTA_DRY_RUN -u AUTOMETTA_VERIFIER_PANEL SCRATCH="$scratch" HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/.config" \
      CODEX_HOME="$scratch/home/.codex" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AUTOMETTA_ROOT="$harness" AUTOMETTA_HOME="$FLEET/home" \
      PHAT_CONTROLLER_HOME="$FLEET/home" AUTOMETTA_ESCALATIONS="$FLEET/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0 \
      AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli \
      AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 PATH="$FLEET/bin:$scratch/bin:$PATH" \
      "$harness/scripts/spawn-verifier.sh" "$repo/stage-cards/20-check.md" "$repo" >"$FLEET/spawn.log" 2>&1 </dev/null \
      || die "setup: the $family verifier was not started: $(tail -n 1 "$FLEET/spawn.log")"
    until_true 30 test -e "$FLEET/agent" || die "setup: the $family verifier did not begin"
    pid="$(yq -r '.stages[0].verifier_pid' "$repo/state/state.yaml")"
    kill -0 "$pid" 2>/dev/null || die "setup: the $family verifier is not alive ('$pid')"
    kill -0 -- "-$pid" 2>/dev/null || die "a $family verifier shares the process group of the tick that started it"
    touch "$FLEET/release"
  done
}

# count_active SECONDS: hold slow, and have every other subscriber record how many
# are at work.
count_active() {
  mkdir "$FLEET/active"
  printf 'hold_for=%s\n' "$1" >"$FLEET/hook"
  cat >>"$FLEET/hook" <<'HOOK'
mkdir "$FLEET/active/$name"
if [ "$name" = slow ]; then hold "$hold_for"; else
  sleep 1
  ls "$FLEET/active" | wc -l | tr -d ' ' >>"$FLEET/counts"
  sleep 0.5
fi
rmdir "$FLEET/active/$name"
HOOK
}
# Two places. The one slow holds is not free for the next fire.
case_places_hold_across_fires() {
  local most
  new_fleet places slow r1 r2 r3
  count_active 30
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the fire exited $?"
  still_working slow
  : >"$FLEET/counts"
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the second fire exited $?"
  still_working slow
  [[ "$(ticks r1)$(ticks r2)$(ticks r3)" == 222 ]] || die "the second fire did not tick every other subscriber"
  most="$(sort -n "$FLEET/counts" | tail -n 1)"
  [[ "$most" == 2 ]] || die "with two places, $most subscribers were worked on together across two fires"
}

# SIGTERM, unlike SIGKILL, lets the leading process run its exit trap. The place
# must still be held while a shell it started is working, and free afterwards.
case_a_terminated_tick_keeps_its_place() {
  local pid most
  new_fleet terminated slow r1 r2 r3
  count_active 30
  hold_mv '*/repos/slow/state/state.yaml'
  touch "$FLEET/release"
  fire PATH="$held_path" AUTOMETTA_FIRE_PARALLEL=2 || die "the fire exited $?"
  [[ -d "$FLEET/held" ]] && event_seen 'end slow' && ! event_seen 'mv done' || die "setup: slow is not held inside its tick"
  pid="$(holder slow)"
  kill -TERM "$pid" 2>/dev/null || die "the lock names no live process ('$pid')"
  until_true 15 dead "$pid" || die "setup: the process named in the lock did not end on SIGTERM"
  kill -0 -- "-$pid" 2>/dev/null || die "setup: the work of the terminated tick ended with it"
  : >"$FLEET/counts"
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the second fire exited $?"
  [[ "$(event_count 'start slow')" == 1 && "$(holder slow)" == "$pid" ]] || die "a second tick joined a repo where a terminated tick's work was still running"
  ! event_seen 'mv done' || die "setup: the held work ended too early"
  [[ "$(ticks r1)$(ticks r2)$(ticks r3)" == 222 ]] || die "the second fire did not tick every other subscriber"
  most="$(sort -n "$FLEET/counts" | tail -n 1)"
  [[ "$most" == 1 ]] || die "with two places, $most subscribers were begun beside a terminated tick whose work was still running"
  touch "$FLEET/mv-release"
  until_true 30 event_seen 'mv done' || die "setup: the held work did not end"
  until_true 10 ticked_again slow 2 || die "once the work was gone, no fire reclaimed the place and the lock"
  (( $(line_of 1 'mv done') < $(line_of 2 'start slow') )) || die "slow was begun again before the terminated tick's work was gone"
}

# Kill the fire itself while slow is at work. It had no time to say whom it left,
# but slow works on, keeps its place, and is not joined.
case_a_killed_fire_leaves_its_subscriber() {
  local job most
  new_fleet orphan slow r1 r2 r3
  count_active 120
  fire AUTOMETTA_FIRE_PARALLEL=2 AUTOMETTA_FIRE_LINGER_SECONDS=300 bash -c 'echo "$$" >"$FLEET/fire-pid"; exec "$@"' _ &
  job=$!
  until_true 90 eval '[[ "$(ticks r1)$(ticks r2)$(ticks r3)" == 111 ]]' || die "setup: the first fire did not tick the others"
  kill -KILL "$(cat "$FLEET/fire-pid")" || die "setup: the first fire was not there to kill"
  wait "$job" && die "setup: the first fire was not killed"
  still_working slow
  : >"$FLEET/counts"
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the second fire exited $?"
  [[ "$(event_count 'start slow')" == 1 ]] || die "a second fire worked on slow beside the one a killed fire had left"
  still_working slow
  [[ "$(ticks r1)$(ticks r2)$(ticks r3)" == 222 ]] || die "the second fire did not tick every other subscriber"
  most="$(sort -n "$FLEET/counts" | tail -n 1)"
  [[ "$most" == 2 ]] || die "with two places, $most subscribers were worked on together after a fire was killed"
  touch "$FLEET/release"
  until_true 30 unlocked slow || die "slow never released its lock"
  [[ "$(ticks slow)" == 1 ]] || die "slow did not finish its tick after its fire was killed"
}

# The number that counts is that of the fire about to begin somebody: three left
# by a fire with four places keep a fire with two waiting until one is free, and
# a fire with one place begins nobody until all of them have finished.
case_a_narrower_fire_waits() {
  local name job
  new_fleet narrow s1 s2 s3 r
  printf '%s\n' 'case "$name" in s?) hold 30 "go-$name" ;; esac' >"$FLEET/hook"
  fire || die "the fire exited $?"
  for name in s1 s2 s3; do still_working "$name"; done
  [[ "$(ticks r)" == 1 ]] || die "setup: r was not ticked"
  fire AUTOMETTA_FIRE_PARALLEL=2 &
  job=$!
  for name in s1 s2 s3; do
    until_true 60 eval 'tick_log | grep -cF "tick already in progress for $FLEET/repos/$name, skipping" >/dev/null' \
      || die "a fire with two places did not skip $name before it waited for a place"
  done
  sleep 4
  touch "$FLEET/go-s1"
  until_true 30 unlocked s1 || die "s1 never released its lock"
  sleep 4
  touch "$FLEET/go-s2"
  wait "$job" || die "the fire with two places exited $?"
  until_true 30 event_seen 'end s2' || die "setup: s2 did not end"
  (( $(line_of 2 'start r') > $(line_of 1 'end s2') )) || die "with two places, r was begun while two subscribers of an earlier fire were still at work"
  ! event_seen 'end s3' || die "the fire with two places waited for a subscriber it had not begun"
  fire AUTOMETTA_FIRE_PARALLEL=1 &
  job=$!
  sleep 10
  touch "$FLEET/go-s3"
  wait "$job" || die "the fire with one place exited $?"
  until_true 30 event_seen 'end s3' || die "setup: s3 did not end"
  [[ "$(line_of 2 'start s1')" -gt "$(line_of 1 'end s3')" ]] || die "with one place, a subscriber was begun while one of an earlier fire was still at work"
  [[ "$(ticks s1)$(ticks s2)$(ticks s3)$(ticks r)" == 2223 ]] || die "tick counts at the end: $(ticks s1) $(ticks s2) $(ticks s3) $(ticks r)"
}

# side is a worktree of main, as in card 391's fixture.
shared_fleet() {
  new_fleet "$1" main side other
  rm -rf "$FLEET/repos/side/.git" "$FLEET/repos/side/.gitignore"
  git -C "$FLEET/repos/main" worktree add -q -b side "$FLEET/side" 2>/dev/null
  mv "$FLEET/side/.git" "$FLEET/side/.gitignore" "$FLEET/repos/side/"
  git -C "$FLEET/repos/main" worktree repair "$FLEET/repos/side" >/dev/null 2>&1
  [[ "$(git -C "$FLEET/repos/side" rev-parse --path-format=absolute --git-common-dir)" == "$FLEET/repos/main/.git" ]] \
    || die "setup: side is not a worktree of main"
}
case_one_git_repo_across_fires() {
  shared_fleet shared
  printf '[ "$name" != side ] || hold 30\n' >"$FLEET/hook"
  fire || die "the fire exited $?"
  still_working side
  fire || die "the second fire exited $?"
  still_working side
  [[ "$(event_count 'start main')" == 1 ]] || die "main was worked on while an earlier fire still worked on its worktree"
  [[ "$(ticks other)" == 2 ]] || die "an unrelated subscriber was not ticked by the second fire"
  tick_log | grep -cF "an earlier fire is still working in the Git repository of $FLEET/repos/main, skipping" >/dev/null || die "the skip was not logged"
  touch "$FLEET/release"
  until_true 30 unlocked side || die "side never released its lock"
  fire || die "the third fire exited $?"
  [[ "$(ticks main)$(ticks side)" == 22 ]] || die "after side finished, a fire did not tick both worktrees"
}

# An unreadable budget ends the work with an error, after the fire has gone.
case_a_late_failure_is_logged() {
  new_fleet late slow a
  printf '%s\n' "$hold_slow" >"$FLEET/hook"
  fire || die "the fire exited $?"
  still_working slow
  printf '{"halted":' >"$FLEET/repos/slow/state/budget.json"
  touch "$FLEET/release"
  until_true 30 unlocked slow || die "slow never released its lock"
  until_true 60 eval 'tick_log | grep -F "$FLEET/repos/slow" | grep -E "rc=[1-9]" >/dev/null' \
    || die "a failure after the fire ended was not logged with its path and rc="
}

# The host's drain document has its own lock, which every subscriber's tick may
# want. The same three rules hold: it names a live process, nobody takes it from
# work that outlives that process, and it is reclaimed once the work is gone.
drain_held() {
  new_fleet "$1" slow a
  printf '%s\n' "$hold_slow" >"$FLEET/hook"
  hold_mv '*drain.json*'
  fire PATH="$held_path" || die "the fire exited $?"
  still_working slow
  printf '{"version":1,"cap":2000000,"started_at":1,"expires_at":2,"repos":[]}\n' >"$FLEET/home/drain.json"
  touch "$FLEET/release"
  until_true 30 test -d "$FLEET/held" || die "setup: slow never retired the expired drain"
  pid="$(cat "$FLEET/home/drain.json.lock/pid" 2>/dev/null || true)"
}
case_the_drain_lock_follows_the_work() {
  local pid
  drain_held drain
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null || die "the drain lock names no live process ('$pid')"
  kill -KILL "$pid"
  until_true 15 dead "$pid" || die "setup: the process named in the drain lock did not die"
  fire AUTOMETTA_DRAIN_LOCK_ATTEMPTS=10 || die "the second fire exited $?"
  [[ -e "$FLEET/home/drain.json" && "$(cat "$FLEET/home/drain.json.lock/pid" 2>/dev/null)" == "$pid" ]] \
    || die "the drain lock was taken from a killed tick whose work was still running"
  AUTOMETTA_HOME="$FLEET/home" PHAT_CONTROLLER_HOME="$FLEET/home" AUTOMETTA_DRAIN_LOCK_ATTEMPTS=10 \
    bash -c 'set -euo pipefail; source "$1/scripts/budget.sh"; budget_drain_lock_acquire' _ "$root" 2>"$FLEET/asked" \
    && die "another process took the drain lock from a killed tick whose work was still running"
  grep -c 'budget drain: timed out waiting' "$FLEET/asked" >/dev/null || die "setup: nobody asked for the drain lock: $(tail -n 1 "$FLEET/asked")"
  [[ "$(ticks a)" == 2 ]] || die "the second fire did not tick the other subscriber"
  ! event_seen 'mv done' || die "setup: the held work ended too early"
  touch "$FLEET/mv-release"
  until_true 30 test ! -e "$FLEET/home/drain.json.lock" || die "the work did not release the drain lock when it was done"
  [[ ! -e "$FLEET/home/drain.json" ]] || die "the expired drain was left behind"
  drain_held drain-dead
  kill -KILL -- "-$pid" 2>/dev/null || die "the process named in the drain lock leads no process group of its own"
  [[ -e "$FLEET/home/drain.json.lock" ]] || die "setup: the killed tick released the drain lock"
  until_true 10 ticked_again slow 2 || die "a tick killed with all its work kept its repo locked"
  [[ ! -e "$FLEET/home/drain.json.lock" && ! -e "$FLEET/home/drain.json" ]] || die "the drain lock of a tick killed with all its work was not reclaimed"
}

# These fleets wait side by side, so this costs one long wait. The log gives the
# limit the fire worked out; the rows with a short one also show that it is kept.
case_the_wait_follows_the_setting() {
  local rows=('unset|60' '|60' '0|60' 'two|60' '86401|60' '08|8' '86400|86400') row setting want i=0 pids=() took
  for row in "${rows[@]}"; do
    setting="${row%%|*}"
    new_fleet "wait-$i" slow
    printf '%s\n' '[ "$name" != slow ] || hold 130' >"$FLEET/hook"
    (
      SECONDS=0
      linger="AUTOMETTA_FIRE_LINGER_SECONDS=$setting"
      if [[ "$setting" == unset ]]; then linger=""; fi
      fire
      printf '%s\n' "$SECONDS" >"$FLEET/took"
    ) &
    pids+=("$!")
    i=$((i + 1))
  done
  i=0
  for row in "${rows[@]}"; do
    setting="${row%%|*}" want="${row#*|}"
    FLEET="$scratch/wait-$i"
    i=$((i + 1))
    until_true 60 eval 'tick_log 2>/dev/null | grep -cF "every subscriber has begun; the fire ends within $want seconds" >/dev/null' \
      || die "with AUTOMETTA_FIRE_LINGER_SECONDS '$setting' the log does not give $want seconds as the limit"
    [[ "$want" != 86400 ]] || continue
    until_true 120 test -s "$FLEET/took" || die "with AUTOMETTA_FIRE_LINGER_SECONDS '$setting' the fire waited for the slow subscriber"
    still_working slow
    took="$(cat "$FLEET/took")"
    (( took >= want )) || die "with AUTOMETTA_FIRE_LINGER_SECONDS '$setting' the fire ended after $took seconds, before $want"
    [[ "$want" != 8 ]] || (( took < 50 )) || die "with AUTOMETTA_FIRE_LINGER_SECONDS '$setting' the fire took $took seconds, not about 8"
  done
  [[ ! -e "$FLEET/took" ]] || die "with AUTOMETTA_FIRE_LINGER_SECONDS '$setting' the fire did not wait"
  for row in "$scratch"/wait-*; do touch "$row/release"; done
  for i in "${pids[@]}"; do wait "$i"; done
}

# slow is there from the start, and last gets its place when r is done, 14
# seconds later. The case measures from the end of r, which comes just before the
# start of last, so a busy host can only make the time longer. Whole-second
# clocks may lose one second of the ten; anything shorter is a short wait.
case_the_wait_counts_from_the_last_start() {
  local took
  new_fleet countdown slow r last
  printf '%s\n' 'if [ "$name" = r ]; then sleep 14; date +%s >"$FLEET/r-ended"; else hold 45; fi' >"$FLEET/hook"
  fire AUTOMETTA_FIRE_PARALLEL=2 AUTOMETTA_FIRE_LINGER_SECONDS=10 || die "the fire exited $?"
  took="$(($(date +%s) - $(cat "$FLEET/r-ended")))"
  still_working slow
  still_working last
  (( took >= 9 )) || die "the fire ended $took seconds after the last subscriber got its place, not 10"
}

case_docs_describe_it() {
  local text
  text="$(tr -s '[:space:]' ' ' <"$root/docs/tick-loop.md")"
  [[ "$text" == *AUTOMETTA_FIRE_LINGER_SECONDS* ]] || die "docs/tick-loop.md does not name AUTOMETTA_FIRE_LINGER_SECONDS"
  [[ "$text" != *"The fire waits for every subscriber to finish"* ]] || die "docs/tick-loop.md still says a fire waits for every subscriber to finish"
}

# Nobody is left behind before their turn: neither those waiting for a place
# nor a worktree waiting for its repository.
case_everyone_begins_first() {
  local name
  new_fleet begins r1 r2 r3 r4
  printf 'sleep 3\n' >"$FLEET/hook"
  fire AUTOMETTA_FIRE_PARALLEL=2 AUTOMETTA_FIRE_LINGER_SECONDS=1 || die "the fire exited $?"
  for name in r1 r2 r3 r4; do
    event_seen "start $name" || die "the fire ended before $name had a place"
  done
  for name in r1 r2 r3 r4; do until_true 30 unlocked "$name" || die "$name never released its lock"; done
  [[ "$(ticks r1)$(ticks r2)$(ticks r3)$(ticks r4)" == 1111 ]] || die "not every subscriber was ticked once"
  shared_fleet begins-shared
  printf '%s\n' '[ "$name" != main ] || sleep 5' >"$FLEET/hook"
  fire AUTOMETTA_FIRE_LINGER_SECONDS=1 || die "the fire exited $?"
  event_seen 'start side' || die "the fire ended before a worktree waiting for its repository had begun"
  until_true 30 unlocked side || die "side never released its lock"
  [[ "$(grep -E ' (main|side)$' "$FLEET/events" | cut -d' ' -f1 | tr '\n' ' ')" == 'start end start end ' ]] \
    || die "two worktrees of one repository were worked on together"
}

case_one_place_leaves_nobody() {
  local setting
  for setting in AUTOMETTA_FIRE_PARALLEL=1 AUTOMETTA_TICK_PROFILE=1; do
    new_fleet "one-${setting%%=*}" a slow
    printf '%s\n' '[ "$name" != slow ] || sleep 4' >"$FLEET/hook"
    fire "$setting" AUTOMETTA_FIRE_LINGER_SECONDS=1 || die "the fire exited $?"
    [[ "$(ticks a)$(ticks slow)" == 11 ]] || die "with $setting the fire left a subscriber working"
    [[ "$(tail -n 1 "$FLEET/events")" == flush && "$(event_count flush)" == 1 ]] || die "with $setting wake-ups were not flushed once, last"
  done
}

# add-stage.sh and the controller verbs compare or trust this number, and some
# take the lock inside a subshell that ends before the verb does.
case_a_verb_still_records_its_own_script() {
  local got
  new_fleet verb held
  got="$(bash -c 'set -euo pipefail; source "$1/scripts/subscribers.sh"; ( acquire_repo_lock "$2" ); printf "%s %s\n" "$$" "$(cat "$2/state/.tick.lock/pid")"' _ "$root" "$FLEET/repos/held")" \
    || die "a verb could not take the lock"
  [[ "${got%% *}" == "${got##* }" ]] || die "a verb's lock names ${got##* }, not its script ${got%% *}"
}

risks=(the-fire-ends-without-it no-second-tick-joins-it a-killed-tick-is-not-joined a-verifier-is-not-the-ticks-work places-hold-across-fires a-terminated-tick-keeps-its-place a-killed-fire-leaves-its-subscriber a-narrower-fire-waits one-git-repo-across-fires a-late-failure-is-logged the-drain-lock-follows-the-work the-wait-follows-the-setting the-wait-counts-from-the-last-start docs-describe-it)
controls=(everyone-begins-first one-place-leaves-nobody a-verb-still-records-its-own-script)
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

printf 'PASS: 450-fire-ends-without-a-slow-repo: %s case(s)\n' "${#selected[@]}"
