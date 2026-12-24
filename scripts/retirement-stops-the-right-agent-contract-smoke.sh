#!/usr/bin/env bash
# Frozen contract for stage card 464. The command that the dispatch contract
# gives for stopping a retired stage's agent is run against scratch processes,
# and requeue-stage.sh is run into its refusal to clear a halt.
#
# The agent cases read the process table through ps, which a Codex
# workspace-write seat cannot do.
#
# Usage: retirement-stops-the-right-agent-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
unset AUTOMETTA_HOST_TOKEN_CAP
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/464-retirement-stops-the-right-agent.md
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import json
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "464-retirement-stops-the-right-agent"
DOC = "docs/dispatch-contract.md"
STAGE = "07-retired-stage"
sessions = []


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def step_two():
    text = (root / DOC).read_text(encoding="utf-8")
    require("**2. Stop anything still running" in text and "**3. Set the status." in text, f"{DOC}: retirement steps 2 and 3 are gone")
    return text[text.index("**2. Stop anything still running"):text.index("**3. Set the status.")]


def stop_block():
    blocks = re.findall(r"(?ms)^```sh\n(.*?)^```", step_two())
    found = [block for block in blocks if "state/active-agents/<pid>.json" in block]
    require(len(found) == 1, f"{DOC}: expected one block that stops the agent, found {len(found)}")
    return found[0]


def can_read_processes():
    try:
        done = subprocess.run(["ps", "-o", "pid=", "-p", str(os.getpid())], capture_output=True, text=True)
    except OSError:
        done = None
    require(done is not None and done.returncode == 0, "this seat cannot read the process table, so the case proves nothing")


def alive(pid):
    state = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    return bool(state) and not state.startswith("Z")


def gone(pid):
    for _ in range(50):
        if not alive(pid):
            return True
        time.sleep(0.1)
    return False


def spawn(name, script):
    """A scratch process tree in its own session; `script` prints the pids it wants watched."""
    work = scratch / name
    work.mkdir()
    proc = subprocess.Popen(["bash", "-c", script], cwd=work, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, text=True, start_new_session=True)
    sessions.append(proc.pid)
    pids = [int(word) for word in proc.stdout.readline().split()]
    return work, proc, pids


def stamp(offset=0):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + offset))


def register(work, pid, stage=STAGE, offset=0, text=None):
    folder = work / "state" / "active-agents"
    folder.mkdir(parents=True, exist_ok=True)
    row = {"agent_id": f"{pid}-1", "pid": pid, "role": "worker", "family": "codex", "identity": "Worker <worker@local>",
           "card_path": f"/elsewhere/stage-cards/{stage}.md", "log_path": "/elsewhere/worker.log", "budget_seconds": 1800,
           "started_at": stamp(offset), "working_dir": "/elsewhere"}
    (folder / f"{pid}.json").write_text(text if text is not None else json.dumps(row, indent=2, sort_keys=True) + "\n")


def stop(work, pid):
    command = stop_block().replace("<pid>", str(pid)).replace("<stage-id>", STAGE)
    stubs = work / "scripts"
    stubs.mkdir(exist_ok=True)
    (stubs / "requeue-stage.sh").write_text("#!/bin/sh\ntouch torn-down\n")
    (stubs / "requeue-stage.sh").chmod(0o755)
    return subprocess.run(["bash", "-c", command], cwd=work, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)


# An agent as the spawn scripts leave one: a wrapper that leads its own process
# group, with the model process under it.
AGENT = 'sleep 300 & child=$!; echo "$$ $child"; exec >/dev/null; wait'


def case_stops_the_agent():
    can_read_processes()
    work, proc, (leader, child) = spawn("agent", AGENT)
    register(work, leader)
    done = stop(work, leader)
    require(gone(leader) and gone(child), f"the registered agent is still running (exit {done.returncode}): {done.stderr.strip()[-300:]}")
    require(done.returncode == 0, f"stopped the agent and exited {done.returncode}: {done.stderr.strip()[-300:]}")


def case_signals_only_that_process():
    """A registered pid that leads no group is signalled alone."""
    can_read_processes()
    work, proc, (leader, target, other) = spawn("alone", 'sleep 300 & a=$!; sleep 300 & b=$!; echo "$$ $a $b"; exec >/dev/null; wait')
    register(work, target)
    done = stop(work, target)
    require(gone(target) and done.returncode == 0, f"the registered process is still running (exit {done.returncode}): {done.stderr.strip()[-300:]}")
    time.sleep(0.5)
    require(alive(other) and alive(leader), "it signalled processes beside the registered one")


def refused(name, why, **record):
    can_read_processes()
    work, proc, (leader, child) = spawn(name, AGENT)
    register(work, leader, **record)
    done = stop(work, leader)
    time.sleep(0.5)
    said = (done.stdout + done.stderr).lower()
    require(alive(leader) and alive(child), f"{why}: a process was signalled")
    require(done.returncode != 0 and "not stopped" in said, f"{why}: not reported (exit {done.returncode}): {said.strip()[-300:]}")
    require(not (work / "torn-down").exists(), f"{why}: the same block went on to remove the worktree")


def case_refuses_a_reused_pid():
    """The process began after the record was written, so it is not the agent."""
    refused("reused", "a pid that is not the registered agent", offset=-3600)


def case_refuses_an_older_process():
    """The process began long before the record was written."""
    refused("older", "a process older than the registration", offset=3600)


def case_refuses_another_stage():
    refused("stage", "a record for another stage", stage="08-some-other-stage")


def case_refuses_an_unreadable_record():
    refused("broken", "a truncated record", text='{"pid": ')
    refused("nopid", "a record with no pid", text='{"card_path": "stage-cards/07-retired-stage.md", "started_at": "2026-01-01T00:00:00Z"}')


def case_no_pidfile_on_json():
    """No instruction hands a JSON record to pkill or pgrep as a pid file."""
    files = [root / name for name in ("MANUAL.md", "README.md", "CLAUDE.md")]
    for folder in ("docs", "skills", "templates"):
        files += [path for path in (root / folder).rglob("*") if path.is_file()]
    for path in files:
        found = re.search(r"\bp(?:kill|grep)\b[^\n|;&]*\s-F\s+\S*\.json\b", path.read_text(encoding="utf-8", errors="replace"))
        require(not found, f"{path.relative_to(root)}: {found and found[0]}")


def refusal(name, **budget):
    """A repo halted over a cap, requeued into the refusal."""
    repo = scratch / name
    other = scratch / (name + "-other")
    for tree in (repo, other):
        (tree / "state").mkdir(parents=True)
        row = dict(version=1, halted=True, halted_at="2026-12-11T01:00:00Z", halt_reason="tick-cap", token_cap_total=100,
                   tokens_spent=8, lifetime_tokens_spent=120, clock_ticks_used=10, clock_tick_cap=10, idle_ticks_used=0,
                   consecutive_failures=1, consecutive_failure_cap=3, breaches=[])
        row.update(budget)
        (tree / "state/budget.json").write_text(json.dumps(row))
        (scratch / "controller/subscribers" / (tree.name + ".yaml")).write_text(f'repo_path: "{tree}"\nenabled: true\n')
    (repo / "state/state.yaml").write_text(f"version: 1\ncurrent_stage: null\nstages:\n  - id: {STAGE}\n    status: failed\n")
    subprocess.run(["git", "init", "-q", str(repo)], check=True)
    done = subprocess.run(["bash", str(root / "scripts/requeue-stage.sh"), str(repo), STAGE], stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=120)
    halted = json.loads((repo / "state/budget.json").read_text())["halted"]
    require(done.returncode == 3 and halted, f"requeue no longer refuses to clear the halt: exit {done.returncode}: {done.stderr.strip()[-300:]}")
    lines = [line for line in done.stderr.splitlines() if "autometta tick" in line]
    require(lines, f"the refusal names no reset command: {done.stderr.strip()[-300:]}")
    return repo, other, done.stderr, lines


def commands(lines):
    return [match for line in lines for match in re.findall(r"autometta tick (--[^;(]*?)(?=\s*(?:$|[;(]|, ))", line)]


def every(stderr, lines):
    """A form with no repo path says on its own line that it covers every subscriber."""
    for line in lines:
        for command in commands([line]):
            if not re.search(r"--reset-halt\s+\S*/", command):
                require("every enabled subscriber" in line, f"suggests the reset of every subscriber without saying so: {line.strip()}")


def case_refusal_ticks():
    repo, other, stderr, lines = refusal("ticks")
    scoped = f"--reset-halt {repo}"
    require(scoped in commands(lines), f"does not suggest the reset for this repo: {lines}")
    every(stderr, lines)
    require("--reset-tokens" not in stderr, "a tick breach is told to clear token spend")
    before = (other / "state/budget.json").read_text()
    done = subprocess.run(["bash", str(root / "scripts/tick.sh"), *scoped.split(" ", 1)], stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=120)
    after = json.loads((repo / "state/budget.json").read_text())
    require(done.returncode == 0 and after["halted"] is False, f"the suggested command does not clear this halt: {done.stderr.strip()[-200:]}")
    require((other / "state/budget.json").read_text() == before, "the suggested command changed another subscriber")


def case_refusal_tokens():
    repo, other, stderr, lines = refusal("tokens", halt_reason="token-cap", tokens_spent=110, clock_ticks_used=1)
    every(stderr, lines)
    tokens = [line for line in lines if "--reset-tokens" in line]
    require(tokens and all("every enabled subscriber" in line for line in tokens),
            f"does not say that clearing token spend covers every enabled subscriber: {lines}")
    require(not any(re.search(r"--reset-halt\s+\S*/\S*\s+--reset-tokens", line) for line in lines),
            "suggests a scoped token reset, which the tick refuses")
    require("cap" in stderr and "budget.json" in stderr and "Do not clear .halted by hand" in stderr,
            "the refusal lost the other ways out")


def case_latched():
    """Control: the refusal itself is unchanged."""
    repo, other, stderr, lines = refusal("latched", halt_reason="token-cap", tokens_spent=110)
    require("NOT clearing the halt" in stderr, "the refusal no longer says that the halt stays")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
try:
    for name, run in cases.items():
        if only and only != name:
            continue
        try:
            run()
        except (AssertionError, ValueError, OSError, subprocess.SubprocessError) as error:
            print(f"FAIL: {CARD}: {name}: {error}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
finally:
    for leader in sessions:
        try:
            os.killpg(leader, signal.SIGKILL)
        except OSError:
            pass
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 464-retirement-stops-the-right-agent\n'
