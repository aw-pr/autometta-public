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
import calendar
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


def spawn(name, script):
    """A scratch process tree in its own session; `script` prints the pids it wants watched."""
    work = scratch / name
    work.mkdir()
    proc = subprocess.Popen(["bash", "-c", script], cwd=work, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, text=True, start_new_session=True)
    sessions.append(proc.pid)
    pids = [int(word) for word in proc.stdout.readline().split()]
    return work, proc, pids


def stamp(offset=0, at=None):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime((time.time() if at is None else at) + offset))


def began(pid):
    listed = subprocess.run(["ps", "-o", "lstart=", "-p", str(pid)], capture_output=True, text=True, check=True,
                            env=dict(os.environ, LC_ALL="C", TZ="UTC0"))
    return calendar.timegm(time.strptime(listed.stdout.strip(), "%a %b %d %H:%M:%S %Y"))


def register(work, pid, stage=STAGE, offset=0, at=None, text=None):
    folder = work / "state" / "active-agents"
    folder.mkdir(parents=True, exist_ok=True)
    row = {"agent_id": f"{pid}-1", "pid": pid, "role": "worker", "family": "codex", "identity": "Worker <worker@local>",
           "card_path": f"/elsewhere/stage-cards/{stage}.md", "log_path": "/elsewhere/worker.log", "budget_seconds": 1800,
           "started_at": stamp(offset, at), "working_dir": "/elsewhere"}
    (folder / f"{pid}.json").write_text(text if text is not None else json.dumps(row, indent=2, sort_keys=True) + "\n")


def stop(work, pid, path=None):
    """Run the documented block with a stand-in for the worktree removal."""
    command = stop_block().replace("<pid>", str(pid)).replace("<stage-id>", STAGE)
    stubs = work / "scripts"
    stubs.mkdir(exist_ok=True)
    (stubs / "requeue-stage.sh").write_text("#!/bin/sh\ntouch torn-down\n")
    (stubs / "requeue-stage.sh").chmod(0o755)
    env = dict(os.environ, PATH=path + os.pathsep + os.environ["PATH"]) if path else None
    return subprocess.run(["bash", "-c", command], cwd=work, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                          timeout=90)


def told(done):
    return f"(exit {done.returncode}): {(done.stdout + done.stderr).strip()[-300:]}"


# An agent as the spawn scripts leave one: a wrapper that leads its own process
# group, with the model process under it. This one takes two seconds to end.
AGENT = 'trap "sleep 2; exit 0" TERM; sleep 300 & child=$!; sleep 0.3; echo "$$ $child"; exec >/dev/null; wait'


def stopped(name, script, **record):
    """The command must end the agent before it returns, then remove the worktree."""
    can_read_processes()
    work, proc, pids = spawn(name, script)
    register(work, pids[0], **{key: value(pids[0]) if callable(value) else value for key, value in record.items()})
    done = stop(work, pids[0])
    left = [pid for pid in pids if alive(pid)]
    require(not left, f"still running when the command returned {told(done)}")
    require(done.returncode == 0, f"stopped the agent and did not exit 0 {told(done)}")
    require((work / "torn-down").exists(), "stopped the agent and did not go on to remove the worktree")


def case_stops_the_agent():
    stopped("agent", AGENT)


def case_signals_only_that_process():
    """A registered pid that leads no group is signalled alone."""
    can_read_processes()
    work, proc, (leader, target, other) = spawn(
        "alone", 'sleep 300 & a=$!; bash -c \'trap "sleep 2; exit 0" TERM; sleep 300 & wait\' >/dev/null & b=$!; '
        'sleep 0.3; echo "$$ $b $a"; exec >/dev/null; wait')
    register(work, target)
    done = stop(work, target)
    require(not alive(target) and done.returncode == 0, f"still running when the command returned {told(done)}")
    require((work / "torn-down").exists(), "did not go on to remove the worktree")
    time.sleep(0.5)
    require(alive(other) and alive(leader), "it signalled processes beside the registered one")


def refused(work, pid, why, watched=(), says="", path=None):
    done = stop(work, pid, path)
    time.sleep(0.3)
    said = (done.stdout + done.stderr).lower()
    require(all(alive(one) for one in watched), f"{why}: a process was ended {told(done)}")
    require(done.returncode != 0 and "not stopped" in said and says in said, f"{why}: not reported {told(done)}")
    require(not (work / "torn-down").exists(), f"{why}: went on to remove the worktree")


def refused_record(name, why, says="", **record):
    can_read_processes()
    work, proc, pids = spawn(name, AGENT)
    register(work, pids[0], **record)
    refused(work, pids[0], why, pids, says)


def case_outlives_the_signal():
    """An agent, or the process under it, that ignores SIGTERM is reported, not killed."""
    can_read_processes()
    for name, script in (
        ("deaf", 'trap "" TERM; sleep 300 & child=$!; echo "$$ $child"; exec >/dev/null; wait'),
        ("deaf-child", '(trap "" TERM; exec sleep 300) & child=$!; sleep 0.3; echo "$$ $child"; exec >/dev/null; wait'),
    ):
        work, proc, pids = spawn(name, script)
        register(work, pids[0])
        refused(work, pids[0], name, pids[-1:], "still running")


def case_window_edges():
    """Registration may follow the start by 0 to 300 seconds."""
    stopped("edge-0", AGENT, at=began)
    stopped("edge-300", AGENT, at=lambda pid: began(pid) + 300)
    for name, offset in (("edge-before", -1), ("edge-301", 301)):
        work, proc, pids = spawn(name, AGENT)
        register(work, pids[0], at=began(pids[0]) + offset)
        refused(work, pids[0], f"registered {offset} seconds after the start", pids)


def case_refuses_a_reused_pid():
    """The process began after the record was written, so it is not the agent."""
    refused_record("reused", "a pid that is not the registered agent", offset=-3600)


def case_refuses_an_older_process():
    """The process began long before the record was written."""
    refused_record("older", "a process older than the registration", offset=3600)


def case_refuses_another_stage():
    refused_record("stage", "a record for another stage", stage="08-some-other-stage")


def case_refuses_a_dead_pid():
    can_read_processes()
    work = scratch / "dead"
    work.mkdir()
    ended = subprocess.Popen(["true"])
    ended.wait()
    register(work, ended.pid)
    refused(work, ended.pid, "a pid that is not running", says="not running")


def case_refuses_an_unreadable_record():
    refused_record("broken", "a truncated record", text='{"pid": ')
    refused_record("nopid", "a record with no pid", text='{"card_path": "stage-cards/07-retired-stage.md", "started_at": "2026-01-01T00:00:00Z"}')
    work = scratch / "missing"
    work.mkdir()
    refused(work, 999999, "a missing record", says="cannot read")


def case_refuses_without_a_process_table():
    """The command itself refuses when ps is denied."""
    can_read_processes()
    work, proc, pids = spawn("blind", AGENT)
    register(work, pids[0])
    blind = work / "blind-bin"
    blind.mkdir()
    (blind / "ps").write_text("#!/bin/sh\necho 'ps: Operation not permitted' >&2\nexit 1\n")
    (blind / "ps").chmod(0o755)
    refused(work, pids[0], "no process table", pids, "process table", str(blind))


def case_no_pidfile_on_json():
    """No instruction hands a JSON record to pkill or pgrep as a pid file."""
    files = [root / name for name in ("MANUAL.md", "README.md", "CLAUDE.md")]
    for folder in ("docs", "skills", "templates"):
        files += [path for path in (root / folder).rglob("*") if path.is_file()]
    for path in files:
        found = re.search(r"\bp(?:kill|grep)\b[^\n|;&]*\s-F\s+\S*\.json\b", path.read_text(encoding="utf-8", errors="replace"))
        require(not found, f"{path.relative_to(root)}: {found and found[0]}")


def refusal(name, **budget):
    """A repo, with a space in its path, halted over a cap and requeued into the refusal."""
    repo = scratch / f"{name} repo"
    other = scratch / f"{name} other"
    for tree in (repo, other):
        (tree / "state").mkdir(parents=True)
        row = dict(version=1, halted=True, halted_at="2026-12-11T01:00:00Z", halt_reason="tick-cap", token_cap_total=100,
                   tokens_spent=8, lifetime_tokens_spent=120, clock_ticks_used=10, clock_tick_cap=10, idle_ticks_used=0,
                   consecutive_failures=1, consecutive_failure_cap=3, breaches=[])
        row.update(budget)
        (tree / "state/budget.json").write_text(json.dumps(row))
        (scratch / "controller/subscribers" / (tree.name.replace(" ", "-") + ".yaml")).write_text(
            f'repo_path: "{tree}"\nenabled: true\n')
    (repo / "state/state.yaml").write_text(f"version: 1\ncurrent_stage: null\nstages:\n  - id: {STAGE}\n    status: failed\n")
    subprocess.run(["git", "init", "-q", str(repo)], check=True)
    done = subprocess.run(["bash", str(root / "scripts/requeue-stage.sh"), str(repo), STAGE], stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=120)
    halted = json.loads((repo / "state/budget.json").read_text())["halted"]
    require(done.returncode == 3 and halted, f"requeue no longer refuses to clear the halt {told(done)}")
    lines = [re.sub(r"^requeue:\s*", "", line) for line in done.stderr.splitlines()]
    lines = [line for line in lines if line.startswith("autometta tick")]
    require(lines, f"the refusal gives no reset command on its own line {told(done)}")
    for line in lines:
        if not scoped(line):
            require("every enabled subscriber" in line, f"suggests the reset of every subscriber without saying so: {line}")
    return repo, other, done.stderr, lines


def scoped(line):
    return bool(re.match(r"autometta tick --reset-halt\s+[^-\s]", line))


def as_printed(name, line):
    """Run a suggested line in a shell exactly as printed; return the arguments it passed."""
    bin_dir = scratch / f"{name}-bin"
    bin_dir.mkdir()
    (bin_dir / "autometta").write_text('#!/bin/sh\nprintf \'%s\\0\' "$@" >"$0.args"\nshift\nexec bash "$AUTOMETTA_ROOT/scripts/tick.sh" "$@"\n')
    (bin_dir / "autometta").chmod(0o755)
    done = subprocess.run(["bash", "-c", line], cwd=scratch, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120,
                          env=dict(os.environ, PATH=str(bin_dir) + os.pathsep + os.environ["PATH"]))
    require(done.returncode == 0, f"the suggested command fails: {line} {told(done)}")
    return (bin_dir / "autometta.args").read_text().split("\0")[:-1]


def only_scoped(repo, lines, name):
    found = [line for line in lines if scoped(line)]
    require(len(found) == 1, f"does not suggest the reset for this repo: {lines}")
    args = as_printed(name, found[0])
    require(args == ["tick", "--reset-halt", str(repo)], f"the printed command does not name this repo: {args}")


def case_refusal_ticks():
    repo, other, stderr, lines = refusal("ticks")
    before = (other / "state/budget.json").read_text()
    only_scoped(repo, lines, "ticks")
    require(json.loads((repo / "state/budget.json").read_text())["halted"] is False, "the suggested command does not clear this halt")
    require((other / "state/budget.json").read_text() == before, "the suggested command changed another subscriber")
    require("--reset-tokens" not in stderr, "a tick breach is told to clear token spend")


def case_refusal_tokens():
    repo, other, stderr, lines = refusal("tokens", halt_reason="token-cap", tokens_spent=110, clock_ticks_used=1)
    before = (other / "state/budget.json").read_text()
    only_scoped(repo, lines, "tokens")
    after = json.loads((repo / "state/budget.json").read_text())
    require(after["halted"] is True and after["tokens_spent"] == 110, "the scoped command cleared a token halt")
    require((other / "state/budget.json").read_text() == before, "the suggested command changed another subscriber")
    require("keeps the halt" in stderr, "does not say that the scoped form keeps the halt")
    require([line for line in lines if "--reset-tokens" in line and not scoped(line)],
            f"does not give the form that clears token spend: {lines}")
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
