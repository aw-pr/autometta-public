#!/usr/bin/env bash
# fleet-spinup-smoke.sh: the fleet spin-up plans without side effects, starts
# each chat through the named family's launcher from the repo root, and leaves
# a live or unreconciled owner alone.
#
# Everything runs against a temporary controller home with stub launchers and a
# stub tmux, so nothing here starts an agent or reads the live fleet.
# AUTOMETTA-CONTRACT-NONE reason=regression suite; no stage card freezes it
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  printf 'FAIL: fleet-spinup: %s\n' "$1" >&2
  exit 1
}

export AUTOMETTA_HOME="$tmp/home" AUTOMETTA_FLEET_SETTLE_SECONDS=0
unset PHAT_CONTROLLER_HOME AUTOMETTA_FLEET_CLAUDE_LAUNCHER AUTOMETTA_FLEET_CODEX_LAUNCHER
now="$(date -u +%s)"
mkdir -p "$AUTOMETTA_HOME"/{subscribers,wakeups} "$tmp/bin" "$tmp/notes"

for name in lab herdr viewer busy stuck; do
  mkdir -p "$tmp/repos/$name"
  enabled=true
  [[ "$name" == viewer ]] && enabled=false
  printf 'repo_path: "%s"\nweight: 100\nenabled: %s\n' "$tmp/repos/$name" "$enabled" \
    > "$AUTOMETTA_HOME/subscribers/$name.yaml"
done

owner() {
  printf '"%s":{"family":"codex","session":"0000aaaa-old","expires_at":%s,"closed":%s,"pending":%s}' \
    "$tmp/repos/$1" "$2" "$3" "$4"
}
printf '{"version":1,"enabled":true,"attempts":[],"seen_actions":{},"owners":{%s,%s,%s}}\n' \
  "$(owner busy "$((now + 3600))" false null)" \
  "$(owner stuck "$((now - 60))" true '{"id":"b1","status":"queued"}')" \
  "$(owner herdr "$((now - 60))" true null)" > "$AUTOMETTA_HOME/wakeups/state.json"

# A launcher records where and how it was called, then names its session.
for launcher in tcl tclf tcxa; do
  cat > "$tmp/bin/$launcher" <<'SH'
#!/usr/bin/env bash
self="$(basename "$0")"
[[ "$1" == broken-orch ]] && { echo "error: cannot start" >&2; exit 1; }
{ printf '%s|%s' "$self" "$PWD"; printf '|%s' "$@"; printf '\n'; } >> "$SPINUP_LOG"
printf '%s-%s\n' "$1" "${self#t}" | tee -a "$SPINUP_SESSIONS"
SH
done
cat > "$tmp/bin/tmux" <<'SH'
#!/usr/bin/env bash
[[ "$1" == has-session ]] && grep -qxF "${3#=}" "$SPINUP_SESSIONS" 2>/dev/null
SH
chmod +x "$tmp/bin"/*
export PATH="$tmp/bin:$PATH" SPINUP_LOG="$tmp/launches" SPINUP_SESSIONS="$tmp/sessions"
: > "$SPINUP_LOG"; : > "$SPINUP_SESSIONS"

spinup() { "$script_dir/fleet-spinup.sh" "$@"; }

# With nothing named, a repo orchestrator is Claude Opus at high effort.
out="$(spinup lab)"
grep -q $'^lab\tenabled\tnone\tclaude/tcl\thigh\tlab-orch-cl\tlaunch$' <<<"$out" || fail "defaults: $out"

# A repo's own model or family beats the fleet-wide one it contradicts.
out="$(spinup --family codex --model astra lab herdr::fable viewer:claude)"
grep -q $'^lab\t.*\tcodex/tcxa\t' <<<"$out" || fail "fleet-wide codex: $out"
grep -q $'^herdr\t.*\tclaude/tclf\t' <<<"$out" || fail "a per-repo model did not imply its family: $out"
grep -q $'^viewer\t.*\tclaude/tcl\t' <<<"$out" || fail "a per-repo family kept the other family's model: $out"

# A plan reports every row and changes nothing.
out="$(spinup --family codex --effort xhigh lab viewer busy stuck)"
[[ ! -s "$SPINUP_LOG" && ! -e "$AUTOMETTA_HOME/fleet" ]] || fail "a plan launched or wrote a brief"
grep -q $'^lab\tenabled\tnone\tcodex/tcxa\txhigh\tlab-orch-cxa\tlaunch$' <<<"$out" || fail "plan row for lab: $out"
grep -q $'^viewer\tdisabled\t.*\tlaunch$' <<<"$out" || fail "a disabled subscriber is not shown as such"
grep -q $'^busy\t.*\tkeep\t' <<<"$out" || fail "a live owner is not kept"
grep -q $'^stuck\t.*\tpark\t' <<<"$out" || fail "an outstanding wake is not parked"

# Bad input stops everything before any launch.
if out="$(spinup --launch --watcher w --family codex lab cat-herder 2>&1)"; then fail "unknown name accepted"; fi
grep -q 'cat-herder: not a subscriber; did you mean herdr' <<<"$out" || fail "no suggestion: $out"
if out="$(spinup --launch --watcher w --model mystery lab 2>&1)"; then fail "an unknown model without a family was accepted"; fi
grep -q 'give its family as well' <<<"$out" || fail "unknown model message: $out"
if spinup --launch --watcher w --family claude --model astra lab >/dev/null 2>&1; then
  fail "a codex model was accepted for claude"
fi
if spinup --launch --family codex lab >/dev/null 2>&1; then fail "launch without a watcher"; fi
[[ ! -s "$SPINUP_LOG" ]] || fail "bad input still launched"

# Launch: fleet defaults, a per-repo override, and the rows that must not start.
printf 'Hold stage 177 for the operator.\n' > "$tmp/notes/lab.md"
out="$(spinup --launch --watcher 'claude chat abc' --family codex --notes "$tmp/notes" \
  --lease-until 2030-01-01T09:00:00Z --replace stuck lab herdr:claude:fable:xhigh viewer busy stuck)"
[[ "$(wc -l < "$SPINUP_LOG" | tr -d ' ')" == 3 ]] || fail "expected three launches: $(cat "$SPINUP_LOG")"
grep -q "^tcxa|$tmp/repos/lab|lab-orch|--no-attach|-e|high|Read .*-lab.md and follow it" "$SPINUP_LOG" ||
  fail "codex launch line: $(cat "$SPINUP_LOG")"
grep -q "^tclf|$tmp/repos/herdr|herdr-orch|--no-attach|-e|xhigh|" "$SPINUP_LOG" || fail "per-repo override ignored"
grep -q "^tcxa|$tmp/repos/viewer|" "$SPINUP_LOG" || fail "disabled subscriber was not launched"
grep -q $'^started\tlab\tlab-orch-cxa\tbrief ' <<<"$out" || fail "no started line: $out"
brief="$(ls "$AUTOMETTA_HOME"/fleet/briefs/*-lab.md)"
grep -q 'fleet watcher is claude chat abc' "$brief" || fail "brief lacks the watcher"
grep -q "wakeups.sh enable codex --session <your session id> --repo $tmp/repos/lab --lease-until 2030-01-01T09:00:00Z" "$brief" ||
  fail "brief lacks the registration command"
grep -q 'Hold stage 177' "$brief" || fail "brief lacks the carried-forward notes"
grep -q 'wakeups.sh enable claude ' "$AUTOMETTA_HOME"/fleet/briefs/*-herdr.md || fail "claude brief names the wrong family"
grep -q 'subscription is disabled' "$AUTOMETTA_HOME"/fleet/briefs/*-viewer.md || fail "viewer brief omits the disabled note"

# A second run finds the sessions standing and starts nothing more.
out="$(spinup --launch --watcher w --family codex lab)"
grep -q $'\texists\t' <<<"$out" || fail "an existing session was not reported: $out"
[[ "$(wc -l < "$SPINUP_LOG" | tr -d ' ')" == 3 ]] || fail "an existing session was launched over"

# --replace starts a successor for a live owner; a failed launcher is reported.
spinup --launch --watcher w --replace busy busy >/dev/null
grep -q "^tcl|$tmp/repos/busy|busy-orch|--no-attach|-e|high|Read " "$SPINUP_LOG" || fail "--replace did not launch on the defaults"
mkdir -p "$tmp/repos/broken"
printf 'repo_path: "%s"\nenabled: true\n' "$tmp/repos/broken" > "$AUTOMETTA_HOME/subscribers/broken.yaml"
if out="$(spinup --launch --watcher w --family codex broken 2>&1)"; then fail "a failed launcher exited zero"; fi
grep -q $'^failed\tbroken\terror: cannot start' <<<"$out" || fail "launcher error not surfaced: $out"

printf 'fleet-spinup-smoke: PASS\n'
