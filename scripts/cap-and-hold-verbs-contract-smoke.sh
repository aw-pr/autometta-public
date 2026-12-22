#!/usr/bin/env bash
# Frozen contract for stage card 369. `autometta caps REPO [--ticks N]
# [--failures N]` sets a repo's work tick cap and consecutive failure cap under
# the tick lock and prints each before and after. `hold`, `release` and `caps`
# accept a subscriber's registry name. The yolo skill uses the caps verb only
# while the operator is present, reads the power log and lid state before
# admission, repeats a dependant's red check once its head has landed, and
# registers for its own run where another live chat owns the repo.
#
# Offline. Every case runs in temporary directories and starts no agent.
#
# Usage: cap-and-hold-verbs-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 369-cap-and-hold-verbs: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/369-cap-and-hold-verbs.md
case "$only" in
  ""|path-kept|caps-set|caps-refused|caps-narrow|caps-lock|registry-name|surfaces|yolo-caps|yolo-power|yolo-red-repeat|yolo-run) ;;
  *) fail "unknown case: $only" ;;
esac
export HOME="$scratch/user" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 GIT_CEILING_DIRECTORIES="$scratch"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers"
cli="$root/bin/autometta"

run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
has() { [[ "$2" == *"$3"* ]] || fail "$1: missing [$3]"; }
line() { grep -qxF -- "$3" <<<"$2" || fail "$1: no output line [$3]"; }
rc_of() { local rc=0; "$@" >/dev/null 2>&1 || rc=$?; printf '%s' "$rc"; }
seed() {
  mkdir -p "$1/state"
  jq -n --arg day "$(date -u +%F)" '{version:1, token_cap_total:100000000, tokens_spent:7, lifetime_tokens_spent:9,
    clock_tick_cap:400, clock_ticks_used:120, idle_ticks_used:3, consecutive_failure_cap:3, consecutive_failures:1,
    halted:false, window_started_at:$day}' >"$1/state/budget.json"
}
b() { jq -r "$2" "$1/state/budget.json"; }
sum() { shasum "$1/state/budget.json" | cut -d' ' -f1; }
caps_of() { b "$1" '"\(.clock_tick_cap) \(.consecutive_failure_cap)"'; }
rest_of() { b "$1" 'del(.clock_tick_cap, .consecutive_failure_cap) | tojson'; }

if run_case path-kept; then
  here="$scratch/path-kept"; repo="$here/loose"; seed "$repo"
  want "path-kept absolute path" "$(rc_of "$cli" hold "$repo") $(b "$repo" .operator_hold.state)" "0 held"
  want "path-kept absolute release" "$(rc_of "$cli" release "$repo") $(b "$repo" '.operator_hold // "none"')" "0 none"
  cd "$here"
  want "path-kept unregistered relative directory" "$(rc_of "$cli" hold loose) $(b "$repo" .operator_hold.state)" "0 held"
  "$cli" release ./loose >/dev/null || fail "path-kept: release ./loose failed"
  printf 'repo_path: "%s"\nenabled: true\n' "$scratch/elsewhere" >"$AUTOMETTA_HOME/subscribers/loose.yaml"
  seed "$scratch/elsewhere"; before="$(sum "$scratch/elsewhere")"
  want "path-kept ./NAME stays a path beside a registry entry" "$(rc_of "$cli" hold ./loose) $(b "$repo" .operator_hold.state)" "0 held"
  want "path-kept ./NAME leaves the registered repo alone" "$(sum "$scratch/elsewhere")" "$before"
  rm "$AUTOMETTA_HOME/subscribers/loose.yaml"
  cd "$root"
  printf 'PASS path-kept\n'
fi

if run_case caps-set; then
  repo="$scratch/caps-set"; seed "$repo"
  out="$("$cli" caps "$repo" --ticks 800 --failures 5)" || fail "caps-set: the verb refused two valid caps"
  want "caps-set stored" "$(caps_of "$repo")" "800 5"
  has "caps-set names the repo" "$out" "$repo"
  line caps-set "$out" 'clock_tick_cap: 400 -> 800'
  line caps-set "$out" 'consecutive_failure_cap: 3 -> 5'
  [[ ! -e "$repo/state/.tick.lock" ]] || fail "caps-set: the tick lock was left behind"
  out="$("$cli" caps "$repo" --failures 6)" || fail "caps-set: --failures alone refused"
  want "caps-set --failures alone" "$(caps_of "$repo")" "800 6"
  line caps-set "$out" 'consecutive_failure_cap: 5 -> 6'
  [[ "$out" != *clock_tick_cap* ]] || fail "caps-set: --failures alone reports the tick cap"
  out="$("$cli" caps "$repo" --ticks 800)" || fail "caps-set: --ticks alone refused"
  want "caps-set --ticks alone, same value" "$(caps_of "$repo")" "800 6"
  line caps-set "$out" 'clock_tick_cap: 800 -> 800'
  [[ "$out" != *consecutive_failure_cap* ]] || fail "caps-set: --ticks alone reports the failure cap"
  printf 'PASS caps-set\n'
fi

if run_case caps-refused; then
  repo="$scratch/caps-refused"; seed "$repo"; before="$(sum "$repo")"
  for bad in "" "--ticks" "--ticks|0" "--ticks|-5" "--ticks|08" "--ticks|1.5" "--ticks|1234567890" "--failures|many" \
    "--failures|0" "--ticks|800|--failures|0" "--ticks|800|--ticks|900" "--failures|4|--failures|5" "--tokens|5" \
    "--ticks|800|extra"; do
    IFS='|' read -r -a args <<<"$bad"
    want "caps-refused exit for [$bad]" "$(rc_of "$cli" caps "$repo" ${args[@]+"${args[@]}"})" 2
    want "caps-refused writes nothing for [$bad]" "$(sum "$repo")" "$before"
  done
  want "caps-refused without a repo" "$(rc_of "$cli" caps)" 2
  want "caps-refused option in place of the repo" "$(rc_of "$cli" caps --ticks 800)" 2
  mkdir -p "$scratch/bare"
  want "caps-refused repo without a budget" "$(rc_of "$cli" caps "$scratch/bare" --ticks 800)" 1
  [[ ! -e "$scratch/bare/state/budget.json" ]] || fail "caps-refused: a budget file was created"
  mkdir -p "$scratch/torn/state"; printf '{"clock_tick_cap": 400,' >"$scratch/torn/state/budget.json"
  before="$(sum "$scratch/torn")"
  want "caps-refused unreadable budget" "$(rc_of "$cli" caps "$scratch/torn" --ticks 800)" 1
  want "caps-refused unreadable budget kept" "$(sum "$scratch/torn")" "$before"
  before="$(sum "$repo")"
  want "caps-refused control: a valid call exits 0" "$(rc_of "$cli" caps "$repo" --ticks 999999999)" 0
  [[ "$(sum "$repo")" != "$before" ]] || fail "caps-refused control: a valid call changed nothing"
  printf 'PASS caps-refused\n'
fi

if run_case caps-narrow; then
  repo="$scratch/caps-narrow"; seed "$repo"
  jq '.clock_ticks_used = 400 | .halted = true | .halt_reason = "tick-cap" | .halt_reasons = ["tick-cap"]
    | .halted_at = "2026-12-22T09:00:00Z" | .paused_until = 4102444800 | .paused_reason = "fixture"
    | .operator_hold = {state:"armed", set_at:"2026-12-22T09:00:00Z", at:null, held_at:null, cause:null, pause_reason:null}' \
    "$repo/state/budget.json" >"$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"
  before="$(rest_of "$repo")"
  want "caps-narrow raise exit" "$(rc_of "$cli" caps "$repo" --ticks 800 --failures 5)" 0
  want "caps-narrow raise stored" "$(caps_of "$repo")" "800 5"
  want "caps-narrow a raise keeps the halt, counters, pause, hold and token cap" "$(rest_of "$repo")" "$before"
  want "caps-narrow a cap below the counter is accepted" "$(rc_of "$cli" caps "$repo" --ticks 100 --failures 1)" 0
  want "caps-narrow lower stored" "$(caps_of "$repo")" "100 1"
  want "caps-narrow lowering changes nothing else" "$(rest_of "$repo")" "$before"
  repo="$scratch/caps-warn"; seed "$repo"
  tick_warning='warning: clock_tick_cap 120 is at or below clock_ticks_used 120; the repo will halt at the next tick'
  failure_warning='warning: consecutive_failure_cap 1 is at or below consecutive_failures 1; the repo will halt at the next tick'
  out="$("$cli" caps "$repo" --ticks 121 --failures 2 2>&1)" || fail "caps-narrow: caps just above their counters refused"
  [[ "$out" != *warning* ]] || fail "caps-narrow: caps above their counters draw a warning"
  out="$("$cli" caps "$repo" --ticks 120 2>&1)" || fail "caps-narrow: a tick cap at its counter refused"
  line "caps-narrow tick cap at its counter" "$out" "$tick_warning"
  out="$("$cli" caps "$repo" --failures 1 2>&1)" || fail "caps-narrow: a failure cap at its counter refused"
  line "caps-narrow failure cap at its counter" "$out" "$failure_warning"
  [[ "$out" != *clock_tick* ]] || fail "caps-narrow: --failures alone warns about the tick cap"
  out="$("$cli" caps "$repo" --ticks 50 2>&1)" || fail "caps-narrow: a tick cap below its counter refused"
  line "caps-narrow tick cap below its counter" "$out" "${tick_warning/cap 120/cap 50}"
  want "caps-narrow warned caps are stored" "$(caps_of "$repo")" "50 1"
  printf 'PASS caps-narrow\n'
fi

if run_case caps-lock; then
  repo="$scratch/caps-lock"; seed "$repo"
  mkdir "$repo/state/.tick.lock"; printf '%s\n' "$$" >"$repo/state/.tick.lock/pid"
  "$cli" caps "$repo" --ticks 800 >"$scratch/caps-lock.out" 2>&1 & waiter=$!
  sleep 3
  kill -0 "$waiter" 2>/dev/null || fail "caps-lock: the verb did not wait for the tick lock"
  want "caps-lock nothing written while the tick holds the lock" "$(caps_of "$repo")" "400 3"
  jq '.clock_tick_cap = 450' "$repo/state/budget.json" >"$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"
  rm -rf "$repo/state/.tick.lock"
  rc=0; wait "$waiter" || rc=$?
  want "caps-lock exit after the lock clears" "$rc" 0
  want "caps-lock stored after the lock clears" "$(caps_of "$repo")" "800 3"
  line "caps-lock before is read under the lock" "$(cat "$scratch/caps-lock.out")" 'clock_tick_cap: 450 -> 800'
  printf 'PASS caps-lock\n'
fi

if run_case registry-name; then
  # The registry key is the file stem, so it differs here from the repo's
  # directory name, and the working directory holds a decoy of the same name.
  here="$scratch/registry"; repo="$here/repos/checkout-a"; quiet="$here/repos/checkout-b"; gone="$here/repos/checkout-c"
  seed "$repo"; seed "$quiet"; seed "$gone"; seed "$here/cwd/alpha"
  subs="$AUTOMETTA_HOME/subscribers"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$subs/alpha.yaml"
  printf 'repo_path: %s\nenabled: false\n' "$quiet" >"$subs/beta.yaml"
  printf 'repo_path: "%s"\nenabled: true\n' "$gone" >"$subs/gamma.yaml.disabled"
  printf 'repo_path: "%s"\nenabled: true\n' "$gone" >"$subs/template.yaml"
  printf 'repo_path: ""\nenabled: true\n' >"$subs/blank.yaml"
  mkdir -p "$here/cwd/blank"; seed "$here/cwd/blank"
  decoy="$(sum "$here/cwd/alpha")"; untouched="$(sum "$gone")"; blank="$(sum "$here/cwd/blank")"
  cd "$here/cwd"
  want "registry-name hold" "$(rc_of "$cli" hold alpha) $(b "$repo" '.operator_hold.state // "none"')" "0 held"
  want "registry-name release" "$(rc_of "$cli" release alpha) $(b "$repo" '.operator_hold // "none"')" "0 none"
  want "registry-name hold takes its options" "$(rc_of "$cli" hold alpha --on-next-pause) $(b "$repo" '.operator_hold.state // "none"')" "0 armed"
  want "registry-name caps" "$(rc_of "$cli" caps alpha --ticks 800) $(caps_of "$repo")" "0 800 3"
  want "registry-name the entry wins over a directory of that name" "$(sum "$here/cwd/alpha")" "$decoy"
  want "registry-name an entry with enabled false resolves" "$(rc_of "$cli" hold beta) $(b "$quiet" '.operator_hold.state // "none"')" "0 held"
  for name in gamma template nobody blank; do
    for verb in hold release; do
      want "registry-name $verb $name" "$(rc_of "$cli" "$verb" "$name")" 1
    done
    want "registry-name caps $name" "$(rc_of "$cli" caps "$name" --ticks 800)" 1
  done
  want "registry-name retired and template entries resolve to nothing" "$(sum "$gone")" "$untouched"
  want "registry-name an entry without a path never falls back to a directory" "$(sum "$here/cwd/blank")" "$blank"
  cd "$root"
  printf 'PASS registry-name\n'
fi

if run_case surfaces; then
  help="$("$cli" --help 2>&1 || true)"
  has "surfaces --help" "$help" 'autometta caps REPO [--ticks N] [--failures N]'
  has "surfaces --help names both forms of REPO" "$help" 'registry name'
  row="$(grep -F '| `autometta caps REPO' "$root/MANUAL.md" || true)"
  for term in '--ticks' '--failures' 'operator is present' 'halt'; do has "surfaces MANUAL.md caps row" "$row" "$term"; done
  rows="$(grep -E '^\| `autometta (hold|release|caps) REPO' "$root/MANUAL.md" || true)"
  has "surfaces MANUAL.md verb rows" "$rows" 'registry name'
  printf 'PASS surfaces\n'
fi

skill_check() {
  python3 -IB - "$root/skills/yolo/SKILL.md" "$1" <<'PY' || fail "$1: see the line above"
import re
import sys
from pathlib import Path

text, case = Path(sys.argv[1]).read_text(), sys.argv[2]
BEFORE, ALONE = "Before the operator leaves", "Deciding alone"


def flat(part):
    return " ".join(part.replace("**", "").split())


def section(doc, heading):
    found = re.search(rf"^## {re.escape(heading)}[^\n]*\n(.*?)(?=^## |\Z)", doc, re.M | re.S)
    return found.group(1) if found else ""


def step(doc, number):
    parts = re.split(r"(?m)^(?=\d+\. )", section(doc, BEFORE))
    return next((flat(p) for p in parts if p.startswith(f"{number}. ")), "")


def bullet(doc, lead):
    parts = re.split(r"(?m)^(?=- |\| )|\n\s*\n", section(doc, ALONE))
    return next((flat(p) for p in parts if p and flat(p).startswith("- " + lead)), "")


def missing(unit, terms):
    return [label for label, pattern in terms if not re.search(pattern, unit, re.I)]


def caps(doc):
    apply = step(doc, 3)
    lost = missing(apply, [
        ("the verb with both flags", r"autometta caps <repo>[^.]*--ticks[^.]*--failures"),
        ("caps fixed once the operator has gone", r"once the operator has gone the caps are fixed"),
    ])
    after = re.split(r"once the operator has gone", apply, flags=re.I)[-1]
    if not re.search(r"(never|do not|must not|not run)[^.]*autometta caps", after, re.I):
        lost.append("a ban on autometta caps after the operator has gone")
    if not re.search(r"autometta caps[^.]*(\braise\b[^.]*\blower\b|\blower\b[^.]*\braise\b)", after, re.I):
        lost.append("a ban that covers raising and lowering")
    if doc.count("autometta caps") != section(doc, BEFORE).count("autometta caps"):
        lost.append("no mention of the verb outside Before the operator leaves")
    return lost


def power(doc):
    check = step(doc, 4)
    lost = missing(check, [
        ("the last hour of the power log", r"last hour of `?pmset -g log"),
        ("the lid state from ioreg", r"ioreg[^.]*AppleClamshellState|AppleClamshellState[^.]*ioreg"),
        ("the newest entry", r"newest Sleep, DarkWake or Wake entry"),
        ("an older entry when the last hour has none", r"last hour has no such entry[^.]*newest older one"),
        ("the lid when the log has none", r"log has none[^.]*\blid\b"),
        ("at admission", r"admission"),
        ("again immediately before the first add-stage", r"immediately before the first `?add-stage"),
        ("a full wake", r"full `?wake"),
        ("queue nothing", r"queue nothing"),
        ("tell the operator", r"tell the operator"),
        ("wait for the wake", r"\bwait\b"),
        ("slow commands as a sign", r"wall-clock[^.]*sleep|sleep[^.]*wall-clock"),
    ])
    if not any(re.search(r"prevent", s, re.I) and re.search(r"dark wake", s, re.I)
               for s in re.split(r"(?<=[.;])\s+", check)):
        lost.append("sleep reported as prevented between dark wakes")
    return lost


def repeat(doc):
    rule = bullet(doc, "Keep red checks clear of dispatch.")
    return missing(rule, [
        ("the existing rule", r"Never run a card's oracle or red check while the tick could dispatch that card"),
        ("a dependant", r"dependant"),
        ("its head landing", r"head[^.]*\bland(s|ed)\b"),
        ("the repeat before dispatch", r"(repeat|again|re-?run)[^.]*before[^.]*dispatch"),
        ("reading each red case", r"each (red )?case"),
        ("the hold set while the head is running", r"hold the repo while the head|hold[^.]*while[^.]*head[^.]*running"),
        ("the release when the head fails", r"head[^.]*\bfails?\b[^.]*release the hold|release the hold[^.]*head[^.]*\bfails?\b"),
        ("the hold only once the head has dispatched", r"once the head has dispatched[^.]*hold the repo"),
        ("skipping the repeat over an armed or scheduled hold", r"armed or scheduled hold is[^.]*\bskip[^.]*\blog"),
        ("no release of another's hold", r"never release a hold you did not place"),
        ("no hold over an armed or scheduled one", r"place none over an armed or scheduled hold"),
    ])


def run_slot(doc):
    check = step(doc, 4)
    lost = missing(check, [
        ("another live chat owning the repo", r"another live chat owns the repo"),
        ("the run registration", r"wakeups\.sh enable <family> --session <id> --repo <repo> --run <run id>"),
        ("the agreed end on that registration", r"--run <run id> --lease-until <stop time utc>"),
        ("a run already in the queue", r"once the run has a stage in the queue"),
        ("the live owner's repo slot kept", r"live owner's repo slot stays"),
        ("the run slot confirmed in status", r"run slot[^.]*wakeups\.sh status|wakeups\.sh status[^.]*run slot"),
    ])
    if doc.count("--run <run id>") != check.count("--run <run id>"):
        lost.append("no run registration outside step 4")
    return lost


GOOD = f"""## {BEFORE}

3. **Apply.** Use `autometta caps <repo> --ticks N --failures N` for the caps.
   Once the operator has gone the caps are fixed: never run `autometta caps` then,
   to raise or to lower one.
4. **Check.** At admission and immediately before the first `add-stage` read the last hour of `pmset -g log` and
   the lid (`ioreg`, AppleClamshellState). If the newest Sleep, DarkWake or Wake entry is not a full wake, queue nothing, tell the operator and wait.
   If the last hour has no such entry, use the newest older one. If the log has none, an open lid is enough.
   `pmset -g` says sleep is prevented between dark wakes. A slow wall-clock time is a sign of sleep.
   If another live chat owns the repo, register for your run with `scripts/wakeups.sh enable <family>
   --session <id> --repo <repo> --run <run id> --lease-until <stop time UTC>` and find the run slot in
   `scripts/wakeups.sh status`, once the run has a stage in the queue. The live owner's repo slot stays.

## {ALONE}

- **Keep red checks clear of dispatch.** Never run a card's oracle or red
  check while the tick could dispatch that card. Never release a hold you did not place, and place none over an armed or scheduled hold.
  For a dependant, once the head has dispatched, hold the repo while the head
  is running, repeat the check once the head has landed and before it dispatches, and read
  each red case. If the head fails, release the hold so its fixer can start. If an armed or scheduled hold is recorded, skip it and log that.
- **Other.** Text.
"""
CHECKS = {
    "yolo-caps": (caps, [
        ("no ban", ": never run `autometta caps` then,\n   to raise or to lower one", ""),
        ("a ban on raising only", "to raise or to lower one", "to raise one"),
        ("the verb offered while deciding alone", "- **Other.** Text.", "- **Other.** Run `autometta caps <repo> --ticks 900`."),
        ("the fixed-caps rule gone", "Once the operator has gone the caps are fixed: n", "Once the operator has gone n"),
    ]),
    "yolo-power": (power, [
        ("a check at admission only", "At admission and immediately before the first `add-stage`", "At admission"),
        ("a second check at any time before queueing", "immediately before", "before"),
        ("no window on the log", "the last hour of ", ""),
        ("the lid without its source", "`ioreg`, ", ""),
        ("any entry instead of the newest", "the newest Sleep", "a Sleep"),
        ("an awake host left waiting", " If the last hour has no such entry, use the newest older one.".strip(), ""),
        ("no evidence for an empty log", " If the log has none, an open lid is enough.", ""),
        ("the guidance in another step", "4. **Check.**", "5. **Check.**"),
        ("sleep prevented taken as proof", " between dark wakes", ""),
    ]),
    "yolo-run": (run_slot, [
        ("a registration without the run", " --run <run id>", ""),
        ("a registration without its end", " --lease-until <stop time UTC>", ""),
        ("a run with no stage yet", ", once the run has a stage in the queue", ""),
        ("the live owner's slot unprotected", " The live owner's repo slot stays.", ""),
        ("the condition dropped", "If another live chat owns the repo, register", "Register"),
        ("the registration offered while deciding alone", "- **Other.** Text.", "- **Other.** Use `--run <run id>`."),
    ]),
    "yolo-red-repeat": (repeat, [
        ("the guidance in another bullet", "  For a dependant,", "- **Later.** For a dependant,"),
        ("the operator's hold ignored", " If an armed or scheduled hold is recorded, skip it and log that.", ""),
        ("any hold released", "Never release a hold you did not place, and place", "Place"),
        ("an operator's hold overwritten", ", and place none over an armed or scheduled hold", ""),
        ("a hold before the head starts", "once the head has dispatched, ", ""),
        ("a hold that blocks the head's own repair", " If the head fails, release the hold so its fixer can start.", ""),
        ("no hold for the repeat", "hold the repo while the head\n  is running, ", ""),
    ]),
}
check, near = CHECKS[case]
if check(GOOD):
    sys.exit(f"{case}: control rejected a complete text: {check(GOOD)}")
for label, old, new in near:
    if old not in GOOD or not check(GOOD.replace(old, new)):
        sys.exit(f"{case}: control accepted {label}")
lost = check(text)
if lost:
    sys.exit(f"{case}: the yolo skill lacks {lost[0]}")
PY
  printf 'PASS %s\n' "$1"
}
if run_case yolo-run; then
  help="$("$cli" --help 2>&1 || true)"
  grep -E '^ +autometta wake <' <<<"$help" | grep -F -- '--run RUN_ID' | grep -qF -- '--lease-until UTC' \
    || fail "yolo-run: the wake usage line does not name --run RUN_ID beside --lease-until UTC"
  grep -F '| `autometta wake <enable' "$root/MANUAL.md" | grep -qF -- '--run RUN_ID' \
    || fail "yolo-run: the MANUAL.md wake row does not name --run RUN_ID"
fi
for skill_case in yolo-caps yolo-power yolo-red-repeat yolo-run; do
  if run_case "$skill_case"; then skill_check "$skill_case"; fi
done
# AUTOMETTA-CONTRACT-END
printf 'PASS: 369-cap-and-hold-verbs\n'
