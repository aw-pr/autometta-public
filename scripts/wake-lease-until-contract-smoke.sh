#!/usr/bin/env bash
# Frozen contract for stage card 221. The operator can set a wake-up lease that
# reaches an agreed stop time (`wakeups.sh enable --lease-until`), bounded by a
# fleet maximum of seven days; one terminal verb (`wakeups.sh renew`) extends
# every live, unlatched owner by the standard lease; and a scheduled check-in
# prompt no longer renews a lease, only a human prompt, `enable --lease-until`
# and `renew` do.
#
# Everything runs the real scripts/wakeups.sh and scripts/lib/wakeups.py against
# a temporary AUTOMETTA_HOME. The prompt hook runs through a wrapper that
# replaces only session_context.headless_ancestor, so the test also passes
# inside a `claude -p` or `codex exec` seat. Claude-family owners only, so no
# socket is needed.
#
# Usage: wake-lease-until-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 221-wake-lease-until: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/221-wake-lease-until.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
unset AUTOMETTA_ESCALATION_HOOK CLAUDECODE CODEX_THREAD_ID
export AUTOMETTA_WAKEUPS=1

repo=""
setup() {
  local base="$scratch/$1"
  export AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home"
  repo="$base/repo"
  mkdir -p "$AUTOMETTA_HOME" "$repo"
}
wk() { "$root/scripts/wakeups.sh" "$@"; }
iso() {
  python3 -c 'import datetime as d, sys
print((d.datetime.now(d.timezone.utc) + d.timedelta(seconds=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"
}
epoch_of() {
  python3 -c 'import datetime as d, sys
print(d.datetime.fromisoformat(sys.argv[1].replace("Z", "+00:00")).timestamp())' "$1"
}
now_plus() { python3 -c 'import sys, time; print(time.time() + float(sys.argv[1]))' "$1"; }
near() { python3 -c 'import sys; sys.exit(0 if abs(float(sys.argv[1]) - float(sys.argv[2])) <= float(sys.argv[3]) else 1)' "$@"; }
fld() { wk status | jq -r --arg s "$1" ".owners[\$s].$2"; }
hook() {
  local session="$1" prompt="$2" payload
  payload="$(jq -cn --arg s "$session" --arg c "$repo" --arg p "$prompt" \
    '{hook_event_name:"UserPromptSubmit", session_id:$s, cwd:$c, prompt:$p}')"
  (cd "$repo" && printf '%s' "$payload" | python3 -c '
import runpy, sys
root, script = sys.argv[1:3]
sys.path.insert(0, root + "/scripts/lib")
import session_context
session_context.headless_ancestor = lambda: False
sys.argv = [script, "hook", "claude"]
runpy.run_path(script, run_name="__main__")
' "$root" "$root/scripts/lib/wakeups.py")
}
# seed SCOPE SESSION KIND: a claude owner of the given kind in the shared state
seed() {
  python3 - "$root" "$@" <<'PY'
import sys, time
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import wakeups
scope, session, kind = sys.argv[2:5]
now = time.time()
wakeups.directory().mkdir(parents=True, exist_ok=True)
state = wakeups.load()
state["enabled"] = True
owner = wakeups.register(state, scope, "claude", session, now - 7200)
if kind == "live1h":
    owner["expires_at"] = now + 3600
elif kind == "live3d":
    owner["expires_at"] = owner["lease_until"] = now + 3 * 86400
elif kind == "closed":
    owner["closed"] = True
elif kind == "lapsed":
    owner["expires_at"] = now - 60
elif kind == "latched":
    owner["error"] = "RuntimeError"
wakeups.save(state)
PY
}
# lapse SCOPE: expire the owner and drop any operator-set end
lapse() {
  python3 - "$root" "$1" <<'PY'
import sys, time
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import wakeups
state = wakeups.load()
owner = state["owners"][sys.argv[2]]
owner["expires_at"] = time.time() - 60
if "lease_until" in owner:
    owner["lease_until"] = time.time() - 60
wakeups.save(state)
PY
}

if run_case lease-until-sets-end; then
  setup lease-until-sets-end
  stamp="$(iso 259200)"
  wk enable claude --session s1 --repo "$repo" --lease-until "$stamp" >/dev/null || fail "lease-until-sets-end: enable --lease-until exited non-zero for a time three days ahead"
  want="$(epoch_of "$stamp")"
  near "$(fld "$repo" expires_at)" "$want" 5 || fail "lease-until-sets-end: expires_at $(fld "$repo" expires_at), want about $want"
  near "$(fld "$repo" lease_until)" "$want" 5 || fail "lease-until-sets-end: lease_until $(fld "$repo" lease_until), want about $want"
  [[ "$(wk status | jq -r '.enabled')" == true ]] || fail "lease-until-sets-end: wake-ups not enabled"
  printf 'PASS lease-until-sets-end\n'
fi

if run_case lease-until-bounds; then
  setup lease-until-bounds
  wk enable claude --session s1 --repo "$repo" --lease-until "$(iso $((7 * 86400 - 120)))" >/dev/null \
    || fail "lease-until-bounds: a time just inside the seven-day maximum was refused"
  kept="$(fld "$repo" expires_at)"
  near "$kept" "$(now_plus $((7 * 86400 - 120)))" 10 || fail "lease-until-bounds: accepted end not recorded"
  refuse() {
    local label="$1" pattern="$2" value="$3" out status
    set +e
    out="$(wk enable claude --session s1 --repo "$repo" --lease-until "$value" 2>&1)"; status=$?
    set -e
    [[ "$status" != 0 ]] || fail "lease-until-bounds: $label was accepted"
    [[ "$out" =~ $pattern ]] || fail "lease-until-bounds: $label refusal does not say why: [$out]"
    [[ "$(fld "$repo" expires_at)" == "$kept" ]] || fail "lease-until-bounds: $label changed the lease"
  }
  refuse "eight days ahead" '7 days' "$(iso $((8 * 86400)))"
  refuse "just over seven days ahead" '7 days' "$(iso $((7 * 86400 + 300)))"
  refuse "a time in the past" 'past' "$(iso -3600)"
  refuse "a time with no zone" 'UTC|zone|offset' "$(iso 3600 | tr -d Z)"
  refuse "text that is not a time" 'UTC|time|invalid' 'tomorrow evening'
  printf 'PASS lease-until-bounds\n'
fi

if run_case lease-until-needs-owner; then
  setup lease-until-needs-owner
  wk enable claude --session s1 --repo "$repo" --lease-until "$(iso 3600)" >/dev/null \
    || fail "lease-until-needs-owner: the same command with a session was refused"
  setup lease-until-needs-owner-bare
  set +e
  out="$(wk enable --lease-until "$(iso 3600)" 2>&1)"; status=$?
  set -e
  [[ "$status" != 0 ]] || fail "lease-until-needs-owner: accepted with no chat to hold the lease"
  [[ ! -e "$AUTOMETTA_HOME/wakeups/state.json" ]] || fail "lease-until-needs-owner: refusal still wrote state"
  printf 'PASS lease-until-needs-owner\n'
fi

if run_case human-prompt-keeps-lease; then
  setup human-prompt-keeps-lease
  stamp="$(iso 259200)"
  wk enable claude --session s1 --repo "$repo" --lease-until "$stamp" >/dev/null || fail "human-prompt-keeps-lease: setup enable failed"
  want="$(epoch_of "$stamp")"
  hook s1 'carry on please'
  near "$(fld "$repo" expires_at)" "$want" 5 || fail "human-prompt-keeps-lease: a human prompt moved an operator-set end to $(fld "$repo" expires_at)"
  lapse "$repo"
  hook s1 'back again'
  near "$(fld "$repo" expires_at)" "$(now_plus 172800)" 60 || fail "human-prompt-keeps-lease: a human prompt after the end did not give the standard 48 hours: $(fld "$repo" expires_at)"
  printf 'PASS human-prompt-keeps-lease\n'
fi

if run_case scheduled-prompt-no-renew; then
  setup scheduled-prompt-no-renew
  seed "$repo" s1 live1h
  hook s1 '[AUTOMETTA_CHECKIN] 30-minute backstop check-in'
  near "$(fld "$repo" expires_at)" "$(now_plus 3600)" 30 || fail "scheduled-prompt-no-renew: a check-in prompt renewed a live lease: $(fld "$repo" expires_at)"
  lapse "$repo"
  before="$(fld "$repo" expires_at)"
  hook s1 '[AUTOMETTA_CHECKIN] 30-minute backstop check-in'
  [[ "$(fld "$repo" expires_at)" == "$before" ]] || fail "scheduled-prompt-no-renew: a check-in prompt revived a lapsed lease"
  [[ "$(fld "$repo" closed)" == false ]] || fail "scheduled-prompt-no-renew: a check-in prompt changed the closed flag"
  hook s1 'please run [AUTOMETTA_CHECKIN] now'
  near "$(fld "$repo" expires_at)" "$(now_plus 172800)" 60 || fail "scheduled-prompt-no-renew: the marker is a prefix rule; a prompt that only mentions it is human"
  setup scheduled-prompt-no-renew-fresh
  mkdir -p "$AUTOMETTA_HOME/subscribers"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/repo.yaml"
  wk enable >/dev/null
  hook s2 '[AUTOMETTA_CHECKIN] 30-minute backstop check-in'
  [[ "$(wk status | jq '.owners | length')" == 0 ]] || fail "scheduled-prompt-no-renew: a check-in prompt registered a chat"
  hook s2 'a human prompt'
  [[ "$(wk status | jq '.owners | length')" == 1 ]] || fail "scheduled-prompt-no-renew: a human prompt no longer registers a chat"
  printf 'PASS scheduled-prompt-no-renew\n'
fi

if run_case renew-all; then
  setup renew-all
  a="$scratch/renew-all/a"; b="$scratch/renew-all/b"; c="$scratch/renew-all/c"; d="$scratch/renew-all/d"; e="$scratch/renew-all/e"
  seed "$a" sa live1h; seed "$b" sb live3d; seed "$c" sc closed; seed "$d" sd lapsed; seed "$e" se latched
  exp_c="$(fld "$c" expires_at)"; exp_d="$(fld "$d" expires_at)"; exp_e="$(fld "$e" expires_at)"
  out="$(wk renew)" || fail "renew-all: renew exited non-zero"
  [[ "$(grep -c '^renewed ' <<<"$out")" == 2 ]] || fail "renew-all: want two 'renewed' lines (live a and b), got: $out"
  [[ "$(grep -c '^not renewed ' <<<"$out")" == 3 ]] || fail "renew-all: want three 'not renewed' lines, got: $out"
  grep -qE "^renewed $a until " <<<"$out" || fail "renew-all: no renewed line for the live owner: $out"
  grep -qE "^renewed $b until " <<<"$out" || fail "renew-all: no renewed line for the operator-set owner: $out"
  grep -qxF "not renewed $c: closed" <<<"$out" || fail "renew-all: closed owner not reported with its reason: $out"
  grep -qxF "not renewed $d: lapsed" <<<"$out" || fail "renew-all: lapsed owner not reported with its reason: $out"
  grep -qxF "not renewed $e: delivery error latched" <<<"$out" || fail "renew-all: latched owner not reported with its reason: $out"
  near "$(fld "$a" expires_at)" "$(now_plus 172800)" 60 || fail "renew-all: live owner not extended to the standard 48 hours"
  near "$(fld "$b" expires_at)" "$(now_plus 259200)" 60 || fail "renew-all: renew shortened an operator-set lease"
  [[ "$(fld "$c" expires_at)" == "$exp_c" && "$(fld "$c" closed)" == true ]] || fail "renew-all: closed owner changed"
  [[ "$(fld "$d" expires_at)" == "$exp_d" ]] || fail "renew-all: lapsed owner changed"
  [[ "$(fld "$e" expires_at)" == "$exp_e" && "$(fld "$e" error)" == RuntimeError ]] || fail "renew-all: latched owner changed"
  printf 'PASS renew-all\n'
fi

if run_case renew-terminal-only; then
  setup renew-terminal-only
  seed "$scratch/renew-terminal-only/control" s0 live1h
  wk renew >/dev/null || fail "renew-terminal-only: renew from a plain terminal failed"
  near "$(fld "$scratch/renew-terminal-only/control" expires_at)" "$(now_plus 172800)" 60 || fail "renew-terminal-only: terminal renew did not extend the lease"
  seed "$repo" s1 live1h
  before="$(fld "$repo" expires_at)"
  for var in CLAUDECODE CODEX_THREAD_ID; do
    set +e
    out="$(env "$var=1" "$root/scripts/wakeups.sh" renew 2>&1)"; status=$?
    set -e
    [[ "$status" != 0 ]] || fail "renew-terminal-only: renew ran with $var set (inside an agent session)"
    [[ "$(fld "$repo" expires_at)" == "$before" ]] || fail "renew-terminal-only: a refused renew still changed the lease ($var)"
  done
  wk disable >/dev/null
  set +e
  out="$(wk renew 2>&1)"; status=$?
  set -e
  [[ "$status" != 0 ]] || fail "renew-terminal-only: renew ran while wake-ups were disabled"
  [[ "$out" == *disabled* ]] || fail "renew-terminal-only: refusal does not say wake-ups are disabled: [$out]"
  [[ "$(fld "$repo" expires_at)" == "$before" ]] || fail "renew-terminal-only: a refused renew changed the lease (disabled)"
  printf 'PASS renew-terminal-only\n'
fi

if run_case waiter-follows-lease; then
  setup waiter-follows-lease
  python3 - "$root" <<'PY' || fail "waiter-follows-lease: the Claude waiter is bounded by the fixed 48 hours, not by the lease"
import sys, time
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import wakeups
now = time.time()
state = wakeups.initial()
state["enabled"] = True
standard = wakeups.register(state, "scope-standard", "claude", "std", now)
long = wakeups.register(state, "scope-long", "claude", "long", now)
long["expires_at"] = long["lease_until"] = now + 3 * 86400
closed = wakeups.register(state, "scope-closed", "claude", "shut", now)
closed["closed"] = True
seconds = wakeups.waiter_seconds
assert 48 * 3600 - 60 <= seconds(state, "std", now) <= 48 * 3600 - 30 + 1, seconds(state, "std", now)
assert 3 * 86400 - 60 <= seconds(state, "long", now) <= 3 * 86400 - 30 + 1, seconds(state, "long", now)
assert seconds(state, "shut", now) == 0
assert seconds(state, "nobody", now) == 0

from unittest.mock import patch
import session_context

for duration in (600, 3 * 86400):
    state = wakeups.initial()
    state["enabled"] = True
    owner = wakeups.register(state, "scope", "claude", "waiter", now)
    owner["lease_until"] = owner["expires_at"] = now + duration
    wakeups.directory().mkdir(parents=True, exist_ok=True)
    wakeups.save(state)
    elapsed = [0]
    steps = iter([duration - 65, duration - 20])
    def advance(_):
        elapsed[0] = next(steps)
    payload = {"session_id": "waiter", "hook_event_name": "Stop"}
    with patch.object(session_context, "headless_ancestor", return_value=False), \
         patch.object(time, "time", lambda: now + elapsed[0]), \
         patch.object(time, "monotonic", lambda: elapsed[0]), \
         patch.object(time, "sleep", advance):
        assert wakeups.wait(payload) == 0
    assert elapsed[0] == duration - 20, (duration, elapsed[0])

PY
  printf 'PASS waiter-follows-lease\n'
fi

if run_case docs-and-skill; then
  has() { grep -qF -- "$2" "$root/$1" || fail "docs-and-skill: $1 does not contain [$2]"; }
  lacks() { ! grep -qF -- "$2" "$root/$1" || fail "docs-and-skill: $1 still contains [$2]"; }
  has skills/yolo/SKILL.md '--lease-until'
  has skills/yolo/SKILL.md '[AUTOMETTA_CHECKIN]'
  has skills/yolo/SKILL.md "I'm off"
  lacks skills/yolo/SKILL.md 'Never later than twelve hours after this prompt'
  has skills/watch-the-watchers/SKILL.md '[AUTOMETTA_CHECKIN]'
  has skills/watch-the-watchers/SKILL.md 'wakeups.sh renew'
  has docs/tick-loop.md '--lease-until'
  has docs/tick-loop.md 'wakeups.sh renew'
  has docs/tick-loop.md '[AUTOMETTA_CHECKIN]'
  has docs/tick-loop.md '7 days'
  lacks docs/tick-loop.md 'the 12-hour lease are not settable'
  has docs/tick-loop.md '48 hours'
  lacks docs/tick-loop.md 'standard 12 hours'
  lacks docs/tick-loop.md 'Standard lease of 12 hours'
  has MANUAL.md 'renew'
  grep -E 'autometta wake <' "$root/bin/autometta" | grep -qF 'renew' || fail "docs-and-skill: bin/autometta usage does not list the renew verb"
  printf 'PASS docs-and-skill\n'
fi
# AUTOMETTA-CONTRACT-END
