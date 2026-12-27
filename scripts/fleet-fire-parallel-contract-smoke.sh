#!/usr/bin/env bash
# Frozen contract for stage card 391. One fleet fire works on several
# subscribers at once, so a slow one does not hold the others back. What a fire
# does for one subscriber, and when the fire itself ends, stay as they were.
#
# Every case runs the real scripts/tick.sh from a copied tree against a
# throwaway fleet in a temporary HOME. heartbeat.sh is the seam: tick.sh calls
# it once per subscriber while holding that subscriber's lock, so the stand-in
# can hold one subscriber still and watch the others. claude, codex, tmux,
# launchctl and op-fetch are stubs that fail.
#
# Usage: fleet-fire-parallel-contract-smoke.sh [case|controls]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'touch "$scratch/release" 2>/dev/null || true; rm -rf "$scratch" 2>/dev/null || { sleep 2; rm -rf "$scratch"; }' EXIT
fail() { printf 'FAIL: 391-fleet-fire-parallel: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/391-fleet-fire-parallel.md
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
  printf 'x' >>"$FLEET/build-checks"
  sleep 1
  printf '{"status":"current","stale":false,"installed_sha":"f","checkout_sha":"f","checked_at":"2026-12-22T00:00:00Z"}\n'
  exit 0
fi
name="$(basename "$1")"
printf 'start %s\n' "$name" >>"$FLEET/events"
if [ -f "$FLEET/hook" ]; then . "$FLEET/hook"; fi
printf 'end %s\n' "$name" >>"$FLEET/events"
printf 'beat %s\n' "$name"
STUB
cat >"$harness/scripts/lib/wakeups.py" <<'STUB'
import os, sys
fleet = os.environ["FLEET"]
if sys.argv[1:2] == ["flush"]:
    with open(os.path.join(fleet, "events"), "a") as out:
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
  : >"$FLEET/build-checks"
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
# fire [NAME=VALUE...]: one real fleet fire.
fire() {
  env -u AUTOMETTA_FIRE_PARALLEL -u AUTOMETTA_TICK_PROFILE -u AUTOMETTA_QUOTA_TICK_JSON \
    HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/.config" CODEX_HOME="$scratch/home/.codex" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1 \
    AUTOMETTA_ROOT="$harness" AUTOMETTA_HOME="$FLEET/home" PHAT_CONTROLLER_HOME="$FLEET/home" \
    AUTOMETTA_ESCALATIONS="$FLEET/escalations" AUTOMETTA_NOTIFY=0 PATH="$scratch/bin:$PATH" "$@" \
    "$harness/scripts/tick.sh" >>"$FLEET/out" 2>&1
}
ticks() { yq -r '.tick_count' "$FLEET/repos/$1/state/state.yaml"; }
tick_log() { cat "$FLEET/home/log"/tick-*.log; }
visits() { grep -c "^start $1\$" "$FLEET/events" || true; }

# Two places, one of them taken by a subscriber that will not finish until the
# last of the other three has. Starting in fixed pairs would hang as well.
case_a_slow_repo_holds_nobody() {
  new_fleet slow slow a b c
  cat >"$FLEET/hook" <<'HOOK'
if [ "$name" = slow ]; then
  n=0
  until grep -q '^tick_count: 1$' "$FLEET/repos/c/state/state.yaml"; do
    n=$((n + 1))
    [ "$n" -lt 150 ] || { : >"$FLEET/gave-up"; break; }
    sleep 0.2
  done
fi
HOOK
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the fire exited $?"
  [[ "$(ticks slow)$(ticks a)$(ticks b)$(ticks c)" == 1111 ]] || die "not every subscriber was ticked once"
  [[ ! -e "$FLEET/gave-up" ]] || die "subscriber c waited for the slow one to finish"
}

# peak WANT [NAME=VALUE...]: the most subscribers in progress together, of six.
peak() {
  local want="$1"
  shift
  rm -rf "$FLEET/active" "$FLEET/reached" "$FLEET/counts"
  mkdir "$FLEET/active"
  printf '%s\n' "$want" >"$FLEET/want"
  fire "$@" || die "the fire exited $?"
  sort -n "$FLEET/counts" | tail -n 1
}
case_width_is_bounded() {
  local got setting want
  new_fleet width r1 r2 r3 r4 r5 r6
  cat >"$FLEET/hook" <<'HOOK'
mkdir "$FLEET/active/$name"
n=0
until [ -e "$FLEET/reached" ]; do
  [ "$(ls "$FLEET/active" | wc -l)" -lt "$(cat "$FLEET/want")" ] || : >"$FLEET/reached"
  n=$((n + 1))
  [ "$n" -lt 75 ] || : >"$FLEET/reached"
  sleep 0.2
done
sleep 1.5
ls "$FLEET/active" | wc -l | tr -d ' ' >>"$FLEET/counts"
rmdir "$FLEET/active/$name"
HOOK
  got="$(peak 4)"
  [[ "$got" == 4 ]] || die "with no setting, $got subscribers ran together, not 4"
  while IFS='|' read -r setting want; do
    got="$(peak "$want" AUTOMETTA_FIRE_PARALLEL="$setting")"
    [[ "$got" == "$want" ]] || die "with AUTOMETTA_FIRE_PARALLEL='$setting', $got subscribers ran together, not $want"
  done <<'ROWS'
2|2
|4
0|4
-1|4
two|4
99|6
100|4
ROWS
}

case_lines_name_their_repo() {
  local name
  new_fleet lines zeta alpha mid
  fire || die "the fire exited $?"
  for name in zeta alpha mid; do
    [[ "$(tick_log | grep -c "Z heartbeat: beat $name (repo: $name)\$")" == 1 ]] \
      || die "no tick-log line for $name ends with (repo: $name): $(tick_log | grep "beat $name")"
  done
  [[ "$(tick_log | grep -c 'Z quota claude: ')" == 1 ]] || die "the fire did not log one Claude quota reading"
  ! tick_log | grep 'Z quota claude: ' | grep -q '(repo: ' || die "a fleet-wide line names a subscriber"
}

# Both families, and two repos on one family, meet a new slot at the same
# moment. Reading is slowed so that an unguarded read, change and write always
# overlap. The two on one family must be measured from the same base.
case_pace_record_keeps_both_families() {
  local row family candidate pids=() pid
  for row in claude:21.5 codex:21.5 kimi:21.5 kimi:30.5; do
    family="${row%%:*}" candidate="${row#*:}"
    AUTOMETTA_PACE_STATE="$scratch/pace/quota-pace.json" python3 -B - "$root/scripts/quota-window.py" "$family" "$candidate" >"$scratch/pace-$candidate-$family" <<'PY' &
import importlib.util, pathlib, sys, time
spec = importlib.util.spec_from_file_location("quota_window", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
real = pathlib.Path.read_text
def slow(self, *args, **kwargs):
    try:
        return real(self, *args, **kwargs)
    finally:
        if self.name == "quota-pace.json":
            time.sleep(2)
pathlib.Path.read_text = slow
print(module.pace_slot_base(sys.argv[2], "2026-12-28T00:00:00Z", 3, float(sys.argv[3])))
PY
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do wait "$pid" || die "recording a pace base failed"; done
  [[ "$(jq -c '[.claude.base, .codex.base]' "$scratch/pace/quota-pace.json")" == '[21.5,21.5]' ]] \
    || die "one family's pace base was lost: $(cat "$scratch/pace/quota-pace.json")"
  [[ "$(cat "$scratch/pace-21.5-kimi")" == "$(cat "$scratch/pace-30.5-kimi")" \
     && "$(cat "$scratch/pace-21.5-kimi")" == "$(jq -r .kimi.base "$scratch/pace/quota-pace.json")" ]] \
    || die "two repos on one family were measured from different bases: $(cat "$scratch/pace-21.5-kimi") and $(cat "$scratch/pace-30.5-kimi")"
}

case_docs_name_the_setting() {
  grep -q 'AUTOMETTA_FIRE_PARALLEL' "$root/docs/tick-loop.md" || die "docs/tick-loop.md does not name AUTOMETTA_FIRE_PARALLEL"
  ! grep -q 'round-robin within fire' "$root/docs/tick-loop.md" || die "docs/tick-loop.md still says a fire goes round one repo at a time"
}

case_one_at_a_time_keeps_weight_order() {
  local setting want
  want=$'start zeta\nend zeta\nstart alpha\nend alpha\nstart mid\nend mid\nflush'
  for setting in AUTOMETTA_FIRE_PARALLEL=1 AUTOMETTA_TICK_PROFILE=1; do
    new_fleet "order-${setting%%=*}" zeta alpha mid
    printf 'sleep 0.3\n' >"$FLEET/hook"
    fire "$setting" || die "the fire exited $?"
    [[ "$(cat "$FLEET/events")" == "$want" ]] || die "with $setting the visits were: $(tr '\n' ' ' <"$FLEET/events")"
  done
}

case_the_fire_ends_last() {
  local name
  new_fleet ends r1 r2 r3 r4 r5
  printf '[ "$name" != r2 ] || sleep 4\n' >"$FLEET/hook"
  fire || die "the fire exited $?"
  for name in r1 r2 r3 r4 r5; do
    [[ "$(ticks "$name")" == 1 && "$(visits "$name")" == 1 ]] || die "$name was not finished when the fire ended"
    [[ ! -e "$FLEET/repos/$name/state/.tick.lock" ]] || die "$name was still locked when the fire ended"
    [[ "$(jq -c '[.clock_ticks_used, .idle_ticks_used]' "$FLEET/repos/$name/state/budget.json")" == '[0,1]' ]] \
      || die "$name was not charged one idle tick"
  done
  [[ "$(tail -n 1 "$FLEET/events")" == flush && "$(grep -c '^flush$' "$FLEET/events")" == 1 ]] \
    || die "wake-ups were not flushed once, after every subscriber"
  [[ "$(cat "$FLEET/build-checks")" == x ]] || die "the build check did not run exactly once"
}

# A second fire meets a subscriber the first is still working on.
case_a_held_repo_is_skipped() {
  local first n=0 holder
  new_fleet held slow a b
  cat >"$FLEET/hook" <<'HOOK'
if [ "$name" = slow ]; then
  n=0
  until [ -e "$FLEET/release" ] || [ "$n" -ge 300 ]; do n=$((n + 1)); sleep 0.2; done
fi
HOOK
  fire &
  first=$!
  until [[ "$(visits slow)" == 1 ]]; do
    n=$((n + 1))
    (( n < 150 )) || die "the first fire never reached the slow subscriber"
    sleep 0.2
  done
  holder="$(cat "$FLEET/repos/slow/state/.tick.lock/pid")"
  fire || die "the second fire exited $?"
  [[ "$(visits slow)" == 1 && "$(ticks slow)" == 0 ]] || die "two fires worked on one subscriber together"
  [[ "$(cat "$FLEET/repos/slow/state/.tick.lock/pid")" == "$holder" ]] && kill -0 "$holder" 2>/dev/null \
    || die "the held lock changed hands or names no live process"
  tick_log | grep -q "tick already in progress for $FLEET/repos/slow, skipping" || die "the skip was not logged"
  touch "$FLEET/release"
  wait "$first" || die "the first fire exited $?"
  [[ "$(ticks slow)$(ticks a)$(ticks b)" == 122 ]] || die "tick counts after two fires: $(ticks slow) $(ticks a) $(ticks b)"
}

# Two subscribers can be worktrees of one Git repository, and then share its
# refs and worktree list. They take turns, and hold nobody else up meanwhile.
case_one_git_repo_is_worked_on_once() {
  new_fleet "shared-${1:-alone}" main side other
  rm -rf "$FLEET/repos/side/.git" "$FLEET/repos/side/.gitignore"
  git -C "$FLEET/repos/main" worktree add -q -b side "$FLEET/side" 2>/dev/null
  mv "$FLEET/side/.git" "$FLEET/side/.gitignore" "$FLEET/repos/side/"
  git -C "$FLEET/repos/main" worktree repair "$FLEET/repos/side" >/dev/null 2>&1
  [[ "$(git -C "$FLEET/repos/side" rev-parse --path-format=absolute --git-common-dir)" == "$FLEET/repos/main/.git" ]] \
    || die "setup: side is not a worktree of main"
  printf '%s\n' '[ "$name" = other ] || sleep 4' >"$FLEET/hook"
  fire || die "the fire exited $?"
  [[ "$(ticks main)$(ticks side)$(ticks other)" == 111 ]] || die "not every subscriber was ticked once"
  [[ "$(grep -E ' (main|side)$' "$FLEET/events" | cut -d' ' -f1 | tr '\n' ' ')" == 'start end start end ' ]] \
    || die "two worktrees of one repository were worked on together: $(tr '\n' ' ' <"$FLEET/events")"
  if [[ "${1:-}" == others ]]; then
    awk '/^end main$/ { m = NR } /^end other$/ { o = NR } END { exit !(o < m) }' "$FLEET/events" \
      || die "an unrelated subscriber waited for the two worktrees: $(tr '\n' ' ' <"$FLEET/events")"
  fi
}
# An unreadable budget ends one subscriber's work with an error.
case_one_failure_stops_nobody() {
  new_fleet failure broken b c
  printf '{"halted":' >"$FLEET/repos/broken/state/budget.json"
  fire || die "one subscriber's failure ended the fire with $?"
  [[ "$(ticks b)$(ticks c)" == 11 ]] || die "a subscriber after the failed one was not ticked"
  tick_log | grep -F "$FLEET/repos/broken" | grep -Eq 'rc=[1-9]' || die "the failure was not logged with its path and rc="
}

case_shared_git_repo_holds_nobody() { case_one_git_repo_is_worked_on_once others; }

risks=(a-slow-repo-holds-nobody width-is-bounded lines-name-their-repo pace-record-keeps-both-families docs-name-the-setting shared-git-repo-holds-nobody)
controls=(one-at-a-time-keeps-weight-order the-fire-ends-last a-held-repo-is-skipped one-git-repo-is-worked-on-once one-failure-stops-nobody)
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

printf 'PASS: 391-fleet-fire-parallel: %s case(s)\n' "${#selected[@]}"
