#!/usr/bin/env bash
# Frozen contract for stage card 450. A fleet fire ends while a slow subscriber
# is still working, and nothing that kept two ticks off one subscriber is lost.
#
# Every case runs the real scripts/tick.sh from a copied tree against a
# throwaway fleet in a temporary HOME. heartbeat.sh is the seam: tick.sh calls
# it once per subscriber while holding that subscriber's lock, so the stand-in
# can hold one subscriber still. claude, codex, tmux, launchctl and op-fetch
# are stubs that fail. No case needs the process table or the network.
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
# hold SECONDS: stay here until the case says otherwise, or give up.
hold() {
  local n=0
  until [ -e "$FLEET/release" ] || [ -e "$SCRATCH/release-all" ]; do
    n=$((n + 1))
    [ "$n" -lt $(($1 * 5)) ] || { : >"$FLEET/gave-up"; break; }
    sleep 0.2
  done
}
printf 'start %s\n' "$name" >>"$FLEET/events"
if [ -f "$FLEET/hook" ]; then . "$FLEET/hook"; fi
printf 'end %s\n' "$name" >>"$FLEET/events"
printf 'beat %s\n' "$name"
STUB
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
  env -u AUTOMETTA_FIRE_PARALLEL -u AUTOMETTA_TICK_PROFILE -u AUTOMETTA_QUOTA_TICK_JSON \
    -u AUTOMETTA_FIRE_LINGER_SECONDS ${linger:+"$linger"} SCRATCH="$scratch" \
    HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/.config" CODEX_HOME="$scratch/home/.codex" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1 \
    AUTOMETTA_ROOT="$harness" AUTOMETTA_HOME="$FLEET/home" PHAT_CONTROLLER_HOME="$FLEET/home" \
    AUTOMETTA_ESCALATIONS="$FLEET/escalations" AUTOMETTA_NOTIFY=0 PATH="$scratch/bin:$PATH" "$@" \
    "$harness/scripts/tick.sh" >>"$FLEET/out" 2>&1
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
unlocked() { [[ ! -e "$FLEET/repos/$1/state/.tick.lock" ]]; }
event_seen() { grep -q "^$1\$" "$FLEET/events"; }
# The fire has returned; REPO must still be at work.
still_working() {
  [[ ! -e "$FLEET/gave-up" ]] || die "the fire waited for $1 to finish"
  event_seen "start $1" || die "the fire ended before $1 had begun"
  ! event_seen "end $1" || die "setup: $1 had already finished"
}
hold_slow='[ "$name" != slow ] || hold 40'

case_the_fire_ends_without_it() {
  new_fleet ends slow a b
  printf '%s\n' "$hold_slow" >"$FLEET/hook"
  fire || die "the fire exited $?"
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

# The lock must name the process that does the work. Killing that process must
# stop the work, and only then may a later fire take the subscriber.
case_no_second_tick_joins_it() {
  local pid
  new_fleet joins slow a
  printf '%s\n' '[ "$name" != slow ] || hold 50' >"$FLEET/hook"
  fire || die "the fire exited $?"
  still_working slow
  pid="$(holder slow)"
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null || die "the lock of a subscriber still at work names no live process ('$pid')"
  fire || die "the second fire exited $?"
  [[ "$(event_count 'start slow')" == 1 ]] || die "a second fire worked on slow beside the first"
  [[ "$(holder slow)" == "$pid" ]] || die "the held lock changed hands"
  tick_log | grep -cF "tick already in progress for $FLEET/repos/slow, skipping" >/dev/null || die "the skip was not logged"
  [[ "$(ticks a)" == 2 ]] || die "the second fire did not tick the other subscriber"
  kill -KILL "$pid"
  touch "$FLEET/release"
  until_true 15 event_seen 'end slow' || die "setup: the held heartbeat did not end"
  sleep 3
  [[ "$(ticks slow)" == 0 ]] || die "the work carried on after the process named in the lock was killed"
  fire || die "the third fire exited $?"
  [[ "$(event_count 'start slow')" == 2 && "$(ticks slow)" == 1 ]] || die "a dead holder's lock was not reclaimed by the next fire"
}

# Two places. The one slow holds is not free for the next fire.
case_places_hold_across_fires() {
  local most
  new_fleet places slow r1 r2 r3
  mkdir "$FLEET/active"
  cat >"$FLEET/hook" <<'HOOK'
mkdir "$FLEET/active/$name"
if [ "$name" = slow ]; then hold 50; else
  sleep 1
  ls "$FLEET/active" | wc -l | tr -d ' ' >>"$FLEET/counts"
  sleep 0.5
fi
rmdir "$FLEET/active/$name"
HOOK
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the fire exited $?"
  still_working slow
  : >"$FLEET/counts"
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the second fire exited $?"
  still_working slow
  [[ "$(ticks r1)$(ticks r2)$(ticks r3)" == 222 ]] || die "the second fire did not tick every other subscriber"
  most="$(sort -n "$FLEET/counts" | tail -n 1)"
  [[ "$most" == 2 ]] || die "with two places, $most subscribers were worked on together across two fires"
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
  printf '[ "$name" != side ] || hold 50\n' >"$FLEET/hook"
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

# The host's drain document has its own lock. A subscriber the fire has left
# must hold it under a live process too, or another tick takes it from under it.
case_the_drain_lock_names_a_live_process() {
  local pid
  new_fleet drain slow a
  printf '%s\n' "$hold_slow" >"$FLEET/hook"
  mkdir "$FLEET/bin"
  cat >"$FLEET/bin/mv" <<'STUB'
#!/bin/sh
case "$*" in
  *drain.json*)
    : >"$FLEET/draining"
    n=0
    until [ -e "$FLEET/drained" ] || [ -e "$SCRATCH/release-all" ] || [ "$n" -ge 100 ]; do n=$((n + 1)); sleep 0.2; done ;;
esac
exec /bin/mv "$@"
STUB
  chmod +x "$FLEET/bin/mv"
  fire PATH="$FLEET/bin:$scratch/bin:$PATH" || die "the fire exited $?"
  still_working slow
  printf '{"version":1,"cap":2000000,"started_at":1,"expires_at":2,"repos":[]}\n' >"$FLEET/home/drain.json"
  touch "$FLEET/release"
  until_true 20 test -e "$FLEET/draining" || die "setup: slow never retired the expired drain"
  pid="$(cat "$FLEET/home/drain.json.lock/pid" 2>/dev/null || true)"
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null || die "the drain lock names no live process ('$pid')"
  touch "$FLEET/drained"
  until_true 30 unlocked slow || die "slow never released its lock"
  [[ ! -e "$FLEET/home/drain.json.lock" && ! -e "$FLEET/home/drain.json" ]] || die "the drain lock or the expired drain was left behind"
}

# Six fleets wait side by side, so this costs one long wait, not six.
case_the_wait_follows_the_setting() {
  local rows=('unset|60' '0|60' 'two|60' '86401|60' '08|8' '86400|never') row setting want i=0 pids=() took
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
    [[ "$want" != never ]] || continue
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

risks=(the-fire-ends-without-it no-second-tick-joins-it places-hold-across-fires one-git-repo-across-fires a-late-failure-is-logged the-drain-lock-names-a-live-process the-wait-follows-the-setting docs-describe-it)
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
