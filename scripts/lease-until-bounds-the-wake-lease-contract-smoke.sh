#!/usr/bin/env bash
# Frozen contract for stage card 351. An end set with `wakeups.sh enable
# --lease-until` is exact while it is ahead: no prompt and no plain
# re-registration moves it, and only `renew` or another `--lease-until` does. A
# background task notification, which Claude Code submits as a prompt that
# begins `<task-notification>`, is not the operator, so it renews, revives and
# registers nothing.
#
# Everything runs the real scripts/wakeups.sh and scripts/lib/wakeups.py against
# a temporary controller home. The prompt hook runs through a wrapper that
# replaces only session_context.headless_ancestor, so the test also passes
# inside a `claude -p` or `codex exec` seat. Claude-family owners only, so no
# socket and no process table is needed.
#
# Usage: lease-until-bounds-the-wake-lease-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 351-lease-until-bounds-the-wake-lease: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/351-lease-until-bounds-the-wake-lease.md
case "$only" in
  ''|prompt-keeps-end|reregister-keeps-end|passed-end|task-notification|renew-moves-end|new-end-replaces|docs) ;;
  *) fail "unknown case $only" ;;
esac
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
unset AUTOMETTA_ESCALATION_HOOK CLAUDECODE CODEX_THREAD_ID
export AUTOMETTA_WAKEUPS=1
standard=172800

repo=""
setup() {
  local base="$scratch/$1"
  export HOME="$base/user" AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home"
  repo="$base/repo"
  mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$repo"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/repo.yaml"
}
wk() { "$root/scripts/wakeups.sh" "$@"; }
iso() {
  python3 -c 'import datetime as d, sys
print((d.datetime.now(d.timezone.utc) + d.timedelta(seconds=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"
}
field() { wk status | jq -r --arg s "$repo" ".owners[\$s].$1"; }
# left FIELD SECONDS: the field, an epoch second, is about SECONDS from now
left() {
  python3 -c 'import sys, time; sys.exit(0 if abs(float(sys.argv[1]) - time.time() - float(sys.argv[2])) <= 60 else 1)' "$(field "$1")" "$2"
}
# hook EVENT [PROMPT]: run the installed hook command for session s1
hook() {
  local payload
  payload="$(jq -cn --arg e "$1" --arg c "$repo" --arg p "${2:-}" \
    '{hook_event_name:$e, session_id:"s1", cwd:$c} + (if $p == "" then {} else {prompt:$p} end)')"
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
# edit PYTHON: change the owner record in place (`owner`, `now` are bound)
edit() {
  python3 - "$root" "$repo" "$1" <<'PY'
import sys, time
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import wakeups
now = time.time()
state = wakeups.load()
exec(sys.argv[3], {"owner": state["owners"][sys.argv[2]], "now": now})
wakeups.save(state)
PY
}
enable_until() { wk enable claude --session s1 --repo "$repo" --lease-until "$(iso "$1")" >/dev/null || fail "$2: enable --lease-until failed"; }
enable_plain() { wk enable claude --session s1 --repo "$repo" >/dev/null || fail "$1: a plain enable failed"; }

# The shape Claude Code 2.1.355 gives the hook for a finished background command.
notification='<task-notification>
<task-id>b4g9gxw4r</task-id>
<status>completed</status>
<summary>Background command "Time the suite" completed (exit code 0)</summary>
</task-notification>'

if run_case prompt-keeps-end; then
  setup prompt-control
  enable_plain prompt-keeps-end
  edit 'owner["expires_at"] = now + 3600'
  hook UserPromptSubmit 'carry on please'
  left expires_at "$standard" || fail "prompt-keeps-end: with no agreed end a human prompt no longer gives the standard 48 hours"
  setup prompt-keeps-end
  enable_until 3600 prompt-keeps-end
  before="$(field expires_at)"
  hook UserPromptSubmit 'carry on please'
  [[ "$(field expires_at)" == "$before" ]] || fail "prompt-keeps-end: a human prompt moved an agreed end one hour away from $before to $(field expires_at)"
  hook UserPromptSubmit "$notification"
  [[ "$(field expires_at)" == "$before" ]] || fail "prompt-keeps-end: a task notification moved an agreed end"
  printf 'PASS prompt-keeps-end\n'
fi

if run_case reregister-keeps-end; then
  setup reregister-keeps-end
  enable_until 3600 reregister-keeps-end
  before="$(field expires_at)"
  enable_plain reregister-keeps-end
  [[ "$(field expires_at)" == "$before" ]] || fail "reregister-keeps-end: a plain enable by the same chat moved the agreed end to $(field expires_at)"
  hook SessionEnd
  [[ "$(field closed)" == true ]] || fail "reregister-keeps-end: SessionEnd did not close the owner"
  hook UserPromptSubmit 'back in the same chat'
  [[ "$(field closed)" == false ]] || fail "reregister-keeps-end: a human prompt did not reopen the closed owner"
  [[ "$(field expires_at)" == "$before" ]] || fail "reregister-keeps-end: reopening before the agreed end moved it to $(field expires_at)"
  hook SessionEnd
  enable_plain reregister-keeps-end
  [[ "$(field closed)" == false ]] || fail "reregister-keeps-end: a plain enable did not reopen the closed owner"
  [[ "$(field expires_at)" == "$before" ]] || fail "reregister-keeps-end: a plain enable of the closed owner moved the agreed end to $(field expires_at)"
  printf 'PASS reregister-keeps-end\n'
fi

if run_case passed-end; then
  setup passed-end
  enable_until 3600 passed-end
  edit 'owner["expires_at"] = owner["lease_until"] = now - 60'
  before="$(field expires_at)"
  hook UserPromptSubmit "$notification"
  [[ "$(field expires_at)" == "$before" ]] || fail "passed-end: a task notification revived a lease whose agreed end had passed"
  hook UserPromptSubmit 'back again'
  left expires_at "$standard" || fail "passed-end: a human prompt after the agreed end did not give the standard 48 hours"
  printf 'PASS passed-end\n'
fi

if run_case task-notification; then
  setup task-notification
  enable_plain task-notification
  edit 'owner["expires_at"] = now + 3600'
  before="$(field expires_at)"
  hook UserPromptSubmit "$notification"
  [[ "$(field expires_at)" == "$before" ]] || fail "task-notification: a task notification renewed a live standard lease"
  hook SessionEnd
  hook UserPromptSubmit "$notification"
  [[ "$(field closed)" == true && "$(field expires_at)" == "$before" ]] || fail "task-notification: a task notification reopened a closed owner"
  hook UserPromptSubmit "what does a <task-notification> line mean?"
  [[ "$(field closed)" == false ]] || fail "task-notification: a prompt that only mentions the tag is human and must reopen the owner"
  left expires_at "$standard" || fail "task-notification: a prompt that only mentions the tag is human and must renew"
  setup task-notification-fresh
  wk enable >/dev/null
  hook UserPromptSubmit "$notification"
  [[ "$(wk status | jq '.owners | length')" == 0 ]] || fail "task-notification: a task notification registered a chat"
  hook UserPromptSubmit 'a human prompt'
  [[ "$(wk status | jq '.owners | length')" == 1 ]] || fail "task-notification: a human prompt no longer registers a chat"
  printf 'PASS task-notification\n'
fi

if run_case renew-moves-end; then
  setup renew-moves-end
  enable_until 3600 renew-moves-end
  out="$(wk renew)" || fail "renew-moves-end: renew from a terminal exited non-zero"
  [[ "$out" == "renewed $repo until "* ]] || fail "renew-moves-end: renew did not report the owner: $out"
  left expires_at "$standard" || fail "renew-moves-end: renew did not move an agreed end one hour away to 48 hours from now"
  after="$(field expires_at)"
  hook UserPromptSubmit 'thanks'
  [[ "$(field expires_at)" == "$after" ]] || fail "renew-moves-end: the prompt after renew moved the end from $after to $(field expires_at)"
  left lease_until "$standard" || fail "renew-moves-end: the recorded agreed end did not move with renew"
  printf 'PASS renew-moves-end\n'
fi

if run_case new-end-replaces; then
  setup new-end-replaces
  enable_until 7200 new-end-replaces
  enable_until 3600 new-end-replaces
  left expires_at 3600 || fail "new-end-replaces: an earlier --lease-until did not replace the end"
  enable_until 259200 new-end-replaces
  left expires_at 259200 || fail "new-end-replaces: a later --lease-until did not replace the end"
  hook UserPromptSubmit 'carry on'
  left expires_at 259200 || fail "new-end-replaces: a human prompt moved the replaced end"
  printf 'PASS new-end-replaces\n'
fi

if run_case docs; then
  flat="$(tr '\n' ' ' <"$root/docs/tick-loop.md" | tr -s ' ')"
  [[ "$flat" == *'`<task-notification>`'* ]] || fail "docs: docs/tick-loop.md does not name the <task-notification> prefix"
  if [[ "$flat" == *'preserves a later operator-set end'* ]]; then
    fail "docs: docs/tick-loop.md still says a prompt only preserves a later end"
  fi
  printf 'PASS docs\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 351 lease-until bounds the wake lease\n'
