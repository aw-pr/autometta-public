#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'touch "$tmp/finish"; rm -rf "$tmp"' EXIT
fail() { echo "FAIL verifier-tick-wake: $*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/197-wake-for-verifier-handoffs.md
export AUTOMETTA_HOME="$tmp/controller" AUTOMETTA_ROOT="$root" HOME="$tmp/home"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
repo="$tmp/repo"
stage=01-handoff
queue="$AUTOMETTA_HOME/tick-requests"
mkdir -p "$AUTOMETTA_HOME/subscribers" "$HOME" "$repo/state/envelopes" "$repo/state/verifiers" "$repo/stage-cards"
mkdir -m 0700 "$queue"
printf 'enabled: true\nrepo_path: "%s"\n' "$repo" > "$AUTOMETTA_HOME/subscribers/repo.yaml"
git init -qb dev "$repo"
card="$repo/stage-cards/$stage.md"
printf '# Handoff fixture\n' > "$card"
git -C "$repo" add stage-cards
git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm card
work="$tmp/repo-run-$stage"
git -C "$repo" worktree add -qb "autometta/$stage" "$work" dev
printf '{"stage_id":"%s","status":"pass","notes":"fixture"}\n' "$stage" > "$repo/state/envelopes/$stage.json"
printf '{"current_stage":null,"stages":[{"id":"%s","status":"stalled","verifier_attempts":0}]}' "$stage" > "$repo/state/state.yaml"
ctl() { "$root/bin/autometta" phat-controller "$@"; }
if ctl resume-to-verifier "$repo" 02-missing; then fail 'accepted missing stage'; fi
[[ ! -e "$queue/pending" ]] || fail 'refused resume requested a scan'
ctl resume-to-verifier "$repo" "$stage"
[[ -d "$queue/pending" ]] || fail 'successful resume failed to request a tick'
rmdir "$queue/pending"
# Register a real process, publish the verdict while it lives, then let it exit.
bash -c 'for ((i=0;i<200;i++)); do [[ -f "$1/finish" ]] && exit 0; sleep 0.1; done' fixture "$tmp" &
writer=$!
PID="$writer" yq -i '.stages[0].verifier_pid = (strenv(PID) | tonumber) | .stages[0].verifier_artefact = "state/verifiers/01-handoff.json"' "$repo/state/state.yaml"
"$root/scripts/register-agent.sh" "$repo" "$writer" verifier claude Fixture "$card" "$tmp/verifier.log" 60 "$work" >/dev/null
printf '{"stage_id":"%s","overall":"PASS"}\n' "$stage" > "$repo/state/verifiers/$stage.json"
sleep 0.2
kill -0 "$writer" || fail 'fixture verifier exited early'
[[ ! -e "$queue/pending" ]] || fail 'live verifier woke the scheduler on report write'
touch "$tmp/finish"
wait "$writer"
for ((i=0;i<100;i++)); do [[ -d "$queue/pending" ]] && break; sleep 0.1; done
[[ -d "$queue/pending" ]] || fail 'verifier exit failed to request a tick'
[[ "$(yq -r '.stages[0].status' "$repo/state/state.yaml")" == in_progress ]] || fail 'event handler made a landing decision'
# AUTOMETTA-CONTRACT-END

wait_for_request() {
  local i
  for ((i=0;i<100;i++)); do [[ -d "$queue/pending" ]] && return; sleep 0.1; done
  fail 'no pending request after verifier exit'
}

source "$root/scripts/subscribers.sh"
rmdir "$queue/pending"
for ((i=0;i<4;i++)); do request_fleet_tick "$repo" & done
wait
[[ "$(ls -A "$queue")" == pending ]] || fail 'concurrent hints did not coalesce'
rmdir "$queue/pending"

export PROPOSALS_LEDGER_PATH="$tmp/proposals.jsonl" AUTOMETTA_LOCAL_REFS="$tmp/no-refs.sh"
export AUTOMETTA_CLAUDE_MODE_VERIFIER=subscription AUTOMETTA_CODEX_MODE_VERIFIER=subscription
export AUTOMETTA_CLAUDE_TRANSPORT=cli AUTOMETTA_PANEL_POLL_INTERVAL=1
export OP_REF_ANTHROPIC_API_KEY=op://fixture/api/claude
unset AUTOMETTA_DRY_RUN AUTOMETTA_VERIFIER_PANEL
: >"$AUTOMETTA_LOCAL_REFS"
mkdir "$tmp/bin"
cat >"$tmp/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
set -eu
while [[ "$1" != -- ]]; do shift; done
shift
if [[ "$1" == */lesson-receipts.sh ]]; then
  while [[ "$1" != -- ]]; do shift; done
  shift
fi
case "$1" in
  claude) echo 'short-lived verifier' >&2 ;;
  codex) exit 0 ;;
  python3)
    while [[ "$1" != --out ]]; do shift; done
    printf '{"overall":"PASS","criteria":[]}\n' >"$2"
    ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$tmp/bin/op-fetch"
export PATH="$tmp/bin:$PATH"
cat >>"$card" <<'CARD'

## Metadata

- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>

## Budget

- **Verifier wall-clock:** 15 seconds
CARD
rm "$repo/state/verifiers/$stage.json"
for mode in single panel; do
  if [[ "$mode" == panel ]]; then
    printf '\n- **Verifier panel:** true\n' >>"$card"
    export AUTOMETTA_CLAUDE_MODE_VERIFIER=api
  fi
  # Captured stdout must close promptly even for the live aggregate process.
  pid="$(python3 - "$root" "$card" "$repo" "$work" "$tmp/$mode.stderr" <<'PY'
import subprocess
import sys

root, card, repo, work, log = sys.argv[1:]
with open(log, "w") as stderr:
    result = subprocess.run([root + "/scripts/spawn-verifier.sh", card, repo, work],
                            stdout=subprocess.PIPE, stderr=stderr,
                            timeout=8, check=True, text=True)
print(result.stdout.strip())
PY
  )" || { cat "$tmp/$mode.stderr" >&2; fail "$mode spawn"; }
  [[ "$pid" =~ ^[0-9]+$ ]] || fail "$mode spawn lost its PID to redirected output"
  [[ "$(yq -r '.stages[0].verifier_pid' "$repo/state/state.yaml")" == "$pid" ]] || fail "$mode spawn should record the returned verifier PID in stage state"
  registration="$repo/state/active-agents/$pid.json"
  jq -e --argjson pid "$pid" '.pid == $pid and .role == "verifier"' "$registration" >/dev/null
  before="$(shasum "$repo/state/state.yaml")"
  wait_for_request
  [[ "$(shasum "$repo/state/state.yaml")" == "$before" ]] || fail 'hint changed stage state'
  rmdir "$queue/pending"
  if [[ "$mode" == single ]]; then
    grep -Fq 'short-lived verifier' "$repo/state/logs/$stage-verifier.log" || fail 'single verifier lost redirected output'
    [[ ! -f "$repo/state/verifiers/$stage.json" ]] || fail 'single fixture unexpectedly wrote a report'
  else
    jq -e '.overall == "PASS" and .quorum.achieved == 2' "$repo/state/verifiers/$stage.json" >/dev/null ||
      fail 'aggregate panel did not produce PASS'
  fi
done

python3 - "$root" "$repo" "$card" "$stage" "$queue" "$tmp" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

root, repo, card, stage, queue, tmp = sys.argv[1:]
state = Path(repo) / "state/state.yaml"
pending = Path(queue) / "pending"
subscriber = Path(queue).parent / "subscribers/repo.yaml"
original_subscriber = subscriber.read_text()
helper = root + "/scripts/lib/verifier_exit_wake.py"
register = root + "/scripts/register-agent.sh"

def record_verifier(pid):
    state.write_text(json.dumps({
        "current_stage": stage,
        "stages": [{"id": stage, "status": "in_progress", "verifier_pid": pid,
                    "verifier_attempts": 2}],
    }))
    return state.read_bytes()


def registration_args(pid, budget):
    return [register, repo, str(pid), "verifier", "claude", "Fixture", card,
            "/dev/null", budget, repo]


def observer(entry, pid, budget):
    generation = json.loads(entry.read_text())["registration_id"]
    return [sys.executable, helper, repo, str(entry), generation, str(pid), stage, budget]


manual_observer_env = dict(os.environ, AUTOMETTA_PANEL_MEMBER="1")

with subprocess.Popen(["sleep", "30"]) as child:
    try:
        saved = record_verifier(child.pid)
        entry = Path(subprocess.check_output(registration_args(child.pid, "1"),
                                             timeout=2, text=True).strip())
        watch = observer(entry, child.pid, "1")
        start = time.monotonic()
        subprocess.run(watch, timeout=3, check=True)
        assert 0.9 < time.monotonic() - start < 3, "observer did not wait for its finite deadline"
        assert child.poll() is None and not pending.exists(), "deadline woke a live verifier"

        with subprocess.Popen(watch[:-1] + ["10"]) as lost:
            time.sleep(0.2)
            assert lost.poll() is None, "watcher exited before loss could be simulated"
            lost.kill()
            lost.wait()
        child.terminate()
        child.wait()
        assert not pending.exists(), "lost observer published a request"

        # A dead PID can wake without a report, but it must still belong to
        # this registration and the recorded stage.
        subscriber.write_text(original_subscriber.replace("enabled: true", "enabled: false"))
        subprocess.run(watch, timeout=3, check=True)
        assert not pending.exists(), "disabled subscriber woke the fleet"
        subscriber.unlink()
        subprocess.run(watch, timeout=3, check=True)
        assert not pending.exists(), "unregistered repo woke the fleet"
        subscriber.write_text(original_subscriber)
        pending.parent.rmdir()
        subprocess.run(watch, timeout=3, check=True)
        assert not pending.parent.exists(), "timer-only host obtained a request directory"
        pending.parent.mkdir(mode=0o700)
        subprocess.run([sys.executable, "-c",
                        'import runpy, sys; sys.platform = "linux"; runpy.run_path(sys.argv.pop(1), run_name="__main__")',
                        *watch[1:]], timeout=3, check=True)
        assert not pending.exists(), "unsupported platform woke the fleet"
        subprocess.run(watch, timeout=3, check=True)
        assert pending.is_dir(), "already exited verifier did not wake the fleet"
        pending.rmdir()
        assert state.read_bytes() == saved, "observer changed state or attempts"
    finally:
        if child.poll() is None:
            child.terminate()

# Replay the dashboard before starting the observer, then send usage from
# the actual registered PID while it is alive.
sdk_writer = """
import runpy
import sys
sys.stdin.readline()
runpy.run_path(sys.argv[1])["update_live_usage"](17, 23)
sys.stdin.read()
"""
with subprocess.Popen([sys.executable, "-c", sdk_writer, root + "/scripts/verify-sdk.py"],
                      cwd=repo, stdin=subprocess.PIPE, text=True) as child:
    try:
        saved = record_verifier(child.pid)
        entry = Path(subprocess.check_output(registration_args(child.pid, "30"),
                                             env=manual_observer_env, timeout=2, text=True).strip())
        generation = json.loads(entry.read_text())["registration_id"]
        watch = observer(entry, child.pid, "30")
        original = entry.stat()
        projects = Path(tmp) / "claude-projects"
        transcript_dir = projects / re.sub(r"[^A-Za-z0-9]", "-", repo)
        transcript_dir.mkdir(parents=True)
        (transcript_dir / "fixture.jsonl").write_text(
            '{"type":"assistant","message":{"id":"fixture","usage":{"input_tokens":11,"output_tokens":7}}}\n'
        )
        subprocess.run([root + "/scripts/aggregate-dashboard.sh", "--repo", repo],
                       env=dict(os.environ, AUTOMETTA_CLAUDE_PROJECTS=str(projects)),
                       stdout=subprocess.DEVNULL, check=True, timeout=10)
        dashboard = entry.stat()
        metadata = json.loads(entry.read_text())
        assert dashboard.st_ino != original.st_ino and metadata["transcript_offset"] > 0
        assert metadata["registration_id"] == generation, "dashboard changed the registration ID"

        with subprocess.Popen(watch) as watcher:
            child.stdin.write("update\n")
            child.stdin.flush()
            deadline = time.monotonic() + 2
            while True:
                metadata = json.loads(entry.read_text())
                if metadata.get("live_output_tokens") == 23:
                    break
                assert child.poll() is None and time.monotonic() < deadline, "SDK did not publish live usage"
                time.sleep(0.02)
            assert metadata["live_input_tokens"] == 17 and entry.stat().st_ino != dashboard.st_ino
            assert metadata["registration_id"] == generation, "SDK changed the registration ID"
            assert watcher.poll() is None and not pending.exists(), "metadata rewrite woke a live verifier"
            child.stdin.close()
            child.wait(timeout=2)
            watcher.wait(timeout=10)
        assert pending.is_dir(), "enriched verifier registration lost the exit wake"
        pending.rmdir()
        assert state.read_bytes() == saved, "enriched observer changed stage state"
    finally:
        if child.poll() is None:
            child.terminate()

# Fix the fixture's clock so both real registrations get the same legacy ID.
date = Path(tmp) / "bin/date"
date.write_text('#!/bin/sh\ncase "$*" in\n  +%s) echo 1795986000 ;;\n'
                '  "-u +%Y-%m-%dT%H:%M:%SZ") echo 2026-11-29T21:00:00Z ;;\n'
                '  *) exec /bin/date "$@" ;;\nesac\n')
date.chmod(0o755)
with subprocess.Popen(["sleep", "30"]) as child:
    try:
        saved = record_verifier(child.pid)
        args = registration_args(child.pid, "10")
        entry = Path(subprocess.check_output(args, env=manual_observer_env, timeout=2, text=True).strip())
        old = json.loads(entry.read_text())
        with subprocess.Popen(observer(entry, child.pid, "10")) as old_watcher:
            time.sleep(0.2)
            assert old_watcher.poll() is None, "old observer exited before re-registration"
            subprocess.run(args, env=manual_observer_env, check=True, stdout=subprocess.DEVNULL, timeout=2)
            new = json.loads(entry.read_text())
            assert old["agent_id"] == new["agent_id"] and old["started_at"] == new["started_at"]
            assert old["registration_id"] != new["registration_id"], "same-second registration reused its ID"
            child.terminate()
            child.wait(timeout=2)
            old_watcher.wait(timeout=3)
        assert not pending.exists(), "superseded registration woke the fleet"
        subprocess.run(observer(entry, child.pid, "10"), check=True, timeout=3)
        assert pending.is_dir(), "current registration did not wake the fleet"
        assert state.read_bytes() == saved, "observer changed state or attempts"
    finally:
        if child.poll() is None:
            child.terminate()
PY
echo 'PASS verifier handoff wake-ups'
