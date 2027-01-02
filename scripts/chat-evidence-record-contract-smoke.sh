#!/usr/bin/env bash
# Frozen contract for stage card 509. A chat runs the commands a card names, a
# receipt binds the result to one candidate, and the verifier is told of it.
# Drives the real verb, verifier prompt and reassess verb on a disposable
# subscriber with a run worktree. Offline; no agent starts.
#
# Usage: chat-evidence-record-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/509-chat-evidence-record.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_WAKEUPS=0 AUTOMETTA_NOTIFY=0 AUTOMETTA_ACTOR=fixture-chat
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I -B - "$root" "$scratch" "$@" <<'PY'
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT, SCRATCH = Path(sys.argv[1]), Path(sys.argv[2])
STAGE = "90-timed"
FIELD = "- **Chat evidence:** "


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def call(*argv, cwd=None, env=None):
    return subprocess.run([str(a) for a in argv], cwd=cwd, env={**os.environ, **(env or {})},
                          capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)


def last(done):
    return " ".join((done.stderr or done.stdout).strip().split("\n")[-3:])[-300:]


def git(place, *args):
    done = call("git", "-C", place, "-c", "user.name=Fixture", "-c", "user.email=fixture@local", *args)
    require(done.returncode == 0, f"fixture git {args}: {done.stderr}")
    return done.stdout.strip()


class Subscriber:
    """A subscriber whose stage has a returned worker, or a preserved FAIL."""
    count = 0

    def __init__(self, metadata="", checks="", tracked_state=False):
        Subscriber.count += 1
        self.repo = SCRATCH / f"s{Subscriber.count}"
        self.work = SCRATCH / f"s{Subscriber.count}-run-{STAGE}"
        self.card = self.repo / "stage-cards" / f"{STAGE}.md"
        for name in ("stage-cards", "templates", "state/verifiers", "state/envelopes", "state/logs", f"state/uat/{STAGE}"):
            (self.repo / name).mkdir(parents=True)
        shutil.copy(ROOT / "templates/verifier-prompt.md", self.repo / "templates")
        (self.repo / ".gitignore").write_text("/ignored/\n" if tracked_state else "/state\n/ignored/\n")
        if tracked_state:
            (self.repo / "state/README.md").write_text("tracked\n")
        (self.repo / "app.txt").write_text("base\n")
        self.write_card(metadata, checks)
        git(self.repo, "init", "-qb", "dev")
        git(self.repo, "add", ".")
        git(self.repo, "commit", "-qm", "base")
        self.base = git(self.repo, "rev-parse", "HEAD")
        git(self.repo, "worktree", "add", "-q", "-b", f"autometta/{STAGE}", self.work, "dev")
        if tracked_state:
            shutil.rmtree(self.work / "state")
        (self.work / "state").symlink_to(self.repo / "state")
        (self.work / "app.txt").write_text("candidate\n")
        (self.work / "new.txt").write_text("new file\n")
        self.envelope = self.repo / "state/envelopes" / f"{STAGE}.json"
        self.envelope.write_text(json.dumps(dict(stage_id=STAGE, status="pass", deliverables=["app.txt"], notes="done")))
        self.row = dict(id=STAGE, run_id="run-20261231-120000", worker="Fixture <worker@local>", verifier="Fixture <verifier@local>",
                        status="in_progress", base_branch="dev", dispatch_base_tip=self.base,
                        started_at="2026-01-01T00:00:00Z", verifier_attempts=0)
        self.save(STAGE)
        (self.repo / "state/budget.json").write_text(json.dumps(dict(
            window_started_at=time.strftime("%Y-%m-%d", time.gmtime()), token_cap_total=10000, tokens_spent=1, clock_tick_cap=100,
            clock_ticks_used=1, wall_clock_cap_seconds=6000, wall_clock_elapsed_seconds=1, consecutive_failures=1,
            consecutive_failure_cap=3, halted=False)))

    def write_card(self, metadata="", checks="", tail=""):
        self.card.write_text(
            f"# Stage card {STAGE}: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n"
            "- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n"
            f"- **Recovery attempts:** 3\n- **Recovery attempt:** 1\n{metadata}\n## Objective\n\nHold the frame rate.\n\n"
            f"## Checks\n\n{checks or '- green: true'}\n\n## Acceptance criteria\n\n1. It draws.\n2. It holds the limit.\n3. It opens.\n{tail}")

    def save(self, current=None):
        (self.repo / "state/state.yaml").write_text(json.dumps(dict(version=1, current_stage=current, stages=[self.row])))

    def fail(self, criteria):
        """The tick's shape after a FAIL: the work is one commit, the report stands, no role runs."""
        git(self.work, "add", "app.txt", "new.txt")
        git(self.work, "commit", "-qm", "preserved")
        tip = git(self.work, "rev-parse", "HEAD")
        git(self.repo, "branch", f"wip/{STAGE}-attempt-1", tip)
        self.row.update(status="verifier_failed", verifier_started_at="2026-01-01T00:01:00Z", verifier_attempts=1, wip_commit=tip,
                        wip_branch=f"wip/{STAGE}-attempt-1", verifier_artefact=f"state/verifiers/{STAGE}.json")
        (self.repo / f"state/verifiers/{STAGE}.json").write_text(json.dumps(dict(
            stage_id=STAGE, overall="FAIL", criteria=criteria)))
        self.save()

    def verb(self, name, *args, env=None):
        return call(ROOT / "bin/autometta", "chat-evidence", name, self.repo, STAGE, *args, env=env)

    def run(self, *args, want=0):
        done = self.verb("run", *args)
        require(done.returncode == want, f"run {' '.join(args)}: exit {done.returncode}, not {want}: {last(done)}")
        return done

    def check(self):
        done = self.verb("check")
        try:
            return done.returncode, json.loads(done.stdout)
        except ValueError:
            raise AssertionError(f"check prints no JSON object: exit {done.returncode}: {last(done)}") from None

    def status(self, status, code, why):
        got, data = self.check()
        require((data["status"], got) == (status, code), f"{why}: status {data['status']} and exit {got}, not {status} and {code}")
        require(status == "valid" or data["reason"].strip(), f"{why}: no reason given")
        require(re.fullmatch("[0-9a-f]{40}", data["candidate_tree"]) and type(data["supplied"]) is list
                and (data["receipt"] is None) == (status in ("malformed", "none", "absent")), f"{why}: incomplete answer {data}")
        return data

    def receipts(self):
        return sorted((self.repo / f"state/uat/{STAGE}/chat-evidence").glob("*/receipt.json"), key=lambda p: int(p.parent.name))

    def reassess(self, receipt):
        """The chat's own route after a FAIL, offering the receipt as its evidence."""
        plan = call(ROOT / "bin/autometta", "phat-controller", "recovery-plan", self.repo, STAGE)
        require(plan.returncode == 0, f"no recovery plan: {plan.stderr[-300:]}")
        decision = SCRATCH / "decision.json"
        decision.write_text(json.dumps({**json.loads(plan.stdout), "route": "evidence", "diagnosis": "The seat could not run it",
                                        "evidence": str(receipt.relative_to(self.repo))}))
        return call(ROOT / "bin/autometta", "phat-controller", "reassess", self.repo, STAGE, decision)

    def named(self, receipt):
        """The path as a verifier in the run worktree can open it."""
        return str(receipt.relative_to(self.repo))

    def prompt(self):
        done = call("bash", ROOT / "scripts/spawn-verifier.sh", self.card, self.repo, self.work, env=dict(AUTOMETTA_DRY_RUN="1"))
        require(done.returncode == 0, f"the verifier prompt does not render: {(done.stderr or done.stdout)[-300:]}")
        sdk = call("python3", ROOT / "scripts/verify-sdk.py", "--contract-context", self.card, cwd=self.work)
        require(sdk.returncode == 0, f"the SDK and panel context does not render: {(sdk.stderr or sdk.stdout)[-300:]}")
        return done.stdout.split("\n## This dispatch\n", 1)[1], sdk.stdout


def tree(place, *parts):
    """Every file under a place with its digest, for a before and after."""
    return {str(p.relative_to(place)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(place.rglob("*")) if p.is_file() and not p.is_symlink()}


def case_grammar():
    """One row of the card's grammar table each."""
    s = Subscriber()
    good = {
        "one criterion": (FIELD + "criterion 2: true a\n", [([2], "true a")]),
        "several criteria": (FIELD + "criteria 1, 3: true a\n", [([1, 3], "true a")]),
        "two lines, in order": (FIELD + "criterion 2: true b\n" + FIELD + "criterion 1: true a\n", [([2], "true b"), ([1], "true a")]),
        "one criterion, two commands": (FIELD + "criterion 2: true a\n" + FIELD + "criterion 2: true b\n", [([2], "true a"), ([2], "true b")]),
        "whitespace round the commas": (FIELD + "criteria 1 ,3:true a\n", [([1, 3], "true a")]),
        "outer whitespace": ("- **Chat evidence:** \t criterion  2 :\t true  a:b  \n", [([2], "true  a:b")]),
    }
    folder = s.repo / f"state/uat/{STAGE}/chat-evidence"
    for name, (metadata, wanted) in good.items():
        shutil.rmtree(folder, ignore_errors=True)
        s.write_card(metadata)
        s.status("absent", 1, name)
        s.run()
        got = json.loads(s.receipts()[-1].read_text())["commands"]
        require([(c["criteria"], c["command"]) for c in got] == wanted, f"{name}: recorded {got}")
    none = {
        "no line": ("", ""),
        "another section": ("", "\n## Family-specific notes\n\n" + FIELD + "criterion 2: true\n"),
        "fenced": ("\n```text\n" + FIELD + "criterion 2: true\n```\n", ""),
        "commented out": ("<!-- For example:\n" + FIELD + "criterion 2: true\n-->\n", ""),
    }
    for name, (metadata, tail) in none.items():
        s.write_card(metadata, tail=tail)
        s.status("none", 3, name)
        require("declares no" in s.run(want=2).stderr, f"{name}: run does not say the card declares none")
    count = len(s.receipts())
    for name, value in {
        "no criterion": "true", "criterion 0": "criterion 0: true", "no number": "criterion: true", "no command": "criterion 2:",
        "a word for a number": "criterion two: true", "backticks": "criterion 2: `true`", "a placeholder": "criterion 2: <<command>>",
        "empty": "", "one criterion as criteria": "criteria 2: true", "two as criterion": "criterion 1, 2: true", "a capital": "Criterion 2: true",
        "a criterion twice": "criteria 2, 2: true",
        "a command twice": "criterion 2: true\n" + FIELD + "criterion 3: true",
    }.items():
        s.write_card(FIELD + value + "\n")
        reason = s.status("malformed", 2, name)["reason"]
        require(s.run(want=2).stderr.strip(), f"{name}: run gives no reason")
        require(value.split("\n")[0].strip() in reason or "true" in reason, f"{name}: the reason does not show the line: {reason}")
    for line in ("- **Chat evidence**: criterion 2: true", "- **Chat evidence:**criterion 2 true"):
        s.write_card(line + "\n")
        s.status("malformed", 2, line)
    s.write_card(FIELD + "criterion 2: true\n" + FIELD + "true\n")
    s.status("malformed", 2, "a good line beside a bad one")
    require(len(s.receipts()) == count, "a malformed or absent field left a receipt")


def case_record():
    """Exactly the declared commands, in order, in the run worktree, with every field of the receipt."""
    log = SCRATCH / "ran.log"
    s = Subscriber(FIELD + f"criterion 2: pwd >>{log}; cat app.txt; echo 5.2 ms\n" + FIELD + f"criterion 1: echo second >>{log}; echo drawn >&2\n")
    s.status("absent", 1, "before the run")
    s.run()
    require(log.read_text().split() == [str(s.work), "second"], f"ran {log.read_text().split()}")
    path, = s.receipts()
    data = s.status("valid", 0, "after the run")
    require(data["receipt"] == str(path), f"check names {data['receipt']}")
    r = json.loads(path.read_text())
    require(r["timeout_seconds"] == 1800, f"the default timeout is {r['timeout_seconds']}, not 1800 seconds")
    require((r["stage"], r["run_id"], r["worker_started_at"], r["recorded_by"]) ==
            (STAGE, s.row["run_id"], s.row["started_at"], "fixture-chat"), f"the receipt is bound to {r}")
    require(re.fullmatch("[0-9a-f]{40}", r["candidate_tree"]) and r["candidate_tree"] == data["candidate_tree"], "no candidate tree")
    require(re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", r["recorded_at"]), "no time")
    for command, text in zip(r["commands"], ("candidate\n5.2 ms\n", "drawn\n")):
        output = (path.parent / command["output"]).read_bytes()
        require(output.decode() == text, f"the output of {command['command']!r} is {output!r}")
        require(command["output_sha256"] == hashlib.sha256(output).hexdigest() and command["exit"] == 0
                and command["seconds"] >= 0 and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", command["started_at"]), f"incomplete: {command}")


def case_recorded_by():
    """The actor is AUTOMETTA_ACTOR, else unknown. A standing receipt of a pass is not measured again."""
    s = Subscriber(FIELD + "criterion 2: true\n")
    done = call("env", "-u", "AUTOMETTA_ACTOR", ROOT / "bin/autometta", "chat-evidence", "run", s.repo, STAGE)
    require(done.returncode == 0, f"run without an actor: {last(done)}")
    s.run()
    path, = s.receipts()
    require(json.loads(path.read_text())["recorded_by"] == "unknown", "no actor is not recorded as unknown")


# A shell, its child and a grandchild. The mark holds the PIDs of the first and the last.
FAMILY = "bash -c 'sleep 300 & echo $! >{0}.child; wait' & while ! test -s {0}.child; do sleep 0.1; done; echo $$ $(cat {0}.child) >{0}; wait"


def gone(mark, when):
    pids, deadline = [int(n) for n in mark.read_text().split()], time.monotonic() + 30
    require(len(pids) == 2, f"{when}: the command had not started its family: {pids}")
    for name, pid in zip(("command", "grandchild"), pids):
        while True:
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                break
            if time.monotonic() > deadline:
                os.kill(pid, signal.SIGKILL)
                raise AssertionError(f"{when}: the {name} is still alive")
            time.sleep(0.05)


def case_missed():
    """A command that fails or runs out of time is recorded. The receipt is valid evidence of a miss."""
    mark = SCRATCH / "timed-out"
    s = Subscriber(FIELD + "criterion 2: echo 8.4 ms over 7.5; exit 7\n" + FIELD + f"criterion 3: {FAMILY.format(mark)}\n")
    s.run("--timeout", "4", want=1)
    gone(mark, "after a timeout")
    require(json.loads(s.receipts()[0].read_text())["timeout_seconds"] == 4, "the receipt does not hold the timeout used")
    require([c["exit"] for c in json.loads(s.receipts()[0].read_text())["commands"]] == [7, 124], "the exits are not 7 and 124")
    s.status("valid", 0, "a miss")
    s.run("--timeout", "4", want=1)
    require(len(s.receipts()) == 1, "asking again without a reason measured again")


def case_invalid():
    """Each way a receipt stops being valid, and what does not touch it."""
    command = FIELD + "criterion 2: echo 5.2 ms\n"
    s = Subscriber(command)
    s.run()
    path, = s.receipts()
    kept, output = path.read_bytes(), path.parent / json.loads(path.read_text())["commands"][0]["output"]
    (s.repo / "state/logs/other.log").write_text("noise")
    (s.work / "ignored").mkdir()
    (s.work / "ignored/cache").write_text("noise")
    s.status("valid", 0, "state/ and ignored files changed")
    for name in ("app.txt", "new.txt"):
        before = (s.work / name).read_text()
        (s.work / name).write_text("changed\n")
        s.status("stale", 1, f"{name} changed")
        (s.work / name).write_text(before)
        s.status("valid", 0, f"{name} restored")
    (s.work / "extra.txt").write_text("x")
    s.status("stale", 1, "a file was added")
    (s.work / "extra.txt").unlink()
    started, s.row["started_at"] = s.row["started_at"], "2026-01-02T00:00:00Z"
    s.save(STAGE)
    s.status("stale", 1, "another worker attempt")
    s.row["started_at"] = started
    s.save(STAGE)
    changed = json.loads(kept)
    changed["commands"][0]["exit"] = 1
    for name, data in (("its exit was edited", json.dumps(changed).encode()), ("it was cut short", kept[:len(kept) // 2]), ("it is empty", b"")):
        path.write_bytes(data)
        s.status("altered", 1, name)
    path.write_bytes(kept)
    text = output.read_bytes()
    output.write_bytes(text.replace(b"5.2", b"4.2"))
    s.status("altered", 1, "the output was edited")
    output.unlink()
    s.status("altered", 1, "the output is gone")
    output.write_bytes(text)
    s.write_card(command + FIELD + "criterion 1: echo more\n")
    s.status("partial", 1, "the card declares another command")
    s.write_card(FIELD + "criterion 1: echo 5.2 ms\n")
    s.status("partial", 1, "the command serves another criterion")
    s.write_card(command)
    s.status("valid", 0, "restored")


def case_precedence():
    """Which row wins when two apply, and which receipt is the newest."""
    command = FIELD + "criterion 2: echo 5.2 ms\n"
    s = Subscriber(command)
    s.run()
    first, = s.receipts()
    # Ten follows nine, whatever their names sort like or their times say.
    nine = first.parent.with_name("9")
    first.parent.rename(nine)
    s.run("--again", "second reading")
    ten = nine.with_name("10") / "receipt.json"
    require(ten.is_file(), f"the receipt after 9 is not 10: {s.receipts()}")
    os.utime(nine / "receipt.json", (time.time() + 60,) * 2)
    require(s.status("valid", 0, "ten and nine")["receipt"] == str(ten), "the newest is not the highest number")
    kept = ten.read_bytes()
    for name, data in (("an array", b"[]"), ("a string", b'"valid"'), ("an empty object", b"{}"), ("null", b"null"),
                       ("commands of the wrong type", json.dumps({**json.loads(kept), "commands": None}).encode()),
                       ("the kind edited", json.dumps({**json.loads(kept), "check": 1}).encode())):
        ten.write_bytes(data)
        s.status("altered", 1, f"the newest is {name}, the older one good")
    (s.work / "app.txt").write_text("changed\n")
    s.status("altered", 1, "altered and stale")
    ten.write_bytes(kept)
    s.write_card(FIELD + "criterion 1: echo other\n")
    s.status("stale", 1, "stale and partial")
    s.write_card(command + FIELD + "true\n")
    s.status("malformed", 2, "malformed with a stale receipt")
    s.write_card(command)
    (s.work / "app.txt").write_text("candidate\n")
    s.status("valid", 0, "restored")
    s.row["run_id"] = "run-20261231-130000"
    s.save(STAGE)
    s.status("stale", 1, "another run")


def case_another_stage():
    """A receipt copied from another stage with the same candidate, run and start is not this stage's."""
    global STAGE
    s, mine = Subscriber(FIELD + "criterion 2: true\n"), STAGE
    s.run()
    other = "91-other"
    shutil.copytree(s.repo / f"state/uat/{mine}/chat-evidence", s.repo / f"state/uat/{other}/chat-evidence")
    shutil.copy(s.card, s.card.with_name(other + ".md"))
    (s.repo / "state/envelopes" / f"{other}.json").write_text(s.envelope.read_text().replace(mine, other))
    git(s.repo, "worktree", "move", s.work, str(s.work).replace(mine, other))
    s.row["id"] = other
    s.save(other)
    try:
        STAGE = other
        s.status("stale", 1, "another stage's receipt")
    finally:
        STAGE = mine


def case_same_candidate_once_preserved():
    """The dirty tree and the commit that later preserves it are one candidate, whether or not state/ is tracked."""
    for tracked in (False, True):
        s = Subscriber(FIELD + "criterion 2: true\n", tracked_state=tracked)
        s.run()
        s.fail([ENVIRONMENT])
        s.status("valid", 0, f"preserved, state/ tracked: {tracked}")
        armed = s.reassess(s.receipts()[0])
        require(armed.returncode == 0, f"state/ tracked: {tracked}: reassess refused the receipt: {armed.stderr[-300:]}")


def case_refused():
    """No candidate, or a role of the stage at work: nothing runs and nothing is recorded."""
    ran = SCRATCH / "refused.log"
    s = Subscriber(FIELD + f"criterion 2: echo ran >>{ran}\n")
    dead = subprocess.Popen(["true"])
    dead.wait()
    saved, envelope = dict(s.row), s.envelope.read_text()
    for role in ("worker", "verifier", "fixer", "referee"):
        s.row = {**saved, role + "_pid": os.getpid()}
        s.save(STAGE)
        require(role in s.run(want=2).stderr, f"a live {role}: the refusal does not name it")
    for status in ("pending", "completed", "superseded"):
        s.row = {**saved, "status": status}
        s.save(STAGE)
        s.run(want=2)
    s.row = saved
    s.save(STAGE)
    for text in (None, json.dumps(dict(stage_id=STAGE, status="fail"))):
        s.envelope.unlink() if text is None else s.envelope.write_text(text)
        s.run(want=2)
    s.envelope.write_text(envelope)
    require(not ran.exists() and not s.receipts(), "a refused run ran a command or left a receipt")
    s.envelope.write_text(json.dumps(dict(stage_id="91-other", status="pass")))
    s.run(want=2)
    s.envelope.write_text(json.dumps(dict(stage_id=STAGE, status="partial")))
    s.work.rename(SCRATCH / "moved")
    s.run(want=2)
    (SCRATCH / "moved").rename(s.work)
    require(not ran.exists() and not s.receipts(), "a refused run ran a command or left a receipt")
    s.row = {**saved, "worker_pid": dead.pid, "status": "stalled"}
    s.save(STAGE)
    s.run()
    require(ran.read_text() == "ran\n" and len(s.receipts()) == 1, "the control did not run once")


def case_candidate_kept():
    """A command that changes the candidate leaves no receipt, and the refusal names the file."""
    s = Subscriber(FIELD + "criterion 2: echo x >left-behind.txt\n")
    require("left-behind.txt" in s.run(want=2).stderr, "the refusal does not name the changed file")
    s.status("absent", 1, "after a run that changed the candidate")
    s = Subscriber(FIELD + "criterion 2: perl -pi -e 's/2026-01-01T00:00:00Z/2026-01-03T00:00:00Z/' state/state.yaml\n")
    require(s.run(want=2).stderr.strip() and not s.receipts(), "a new worker attempt during the run left a receipt")


def case_interrupted():
    """A run that is stopped leaves nothing that reads as a receipt, and its command does not outlive it.
    A second run beside it is refused."""
    mark = SCRATCH / "interrupted"
    s = Subscriber(FIELD + f"criterion 2: {FAMILY.format(mark)}\n")
    process = subprocess.Popen([str(ROOT / "bin/autometta"), "chat-evidence", "run", str(s.repo), STAGE],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    deadline = time.monotonic() + 60
    while not (mark.exists() and mark.read_text().strip()):
        require(process.poll() is None and time.monotonic() < deadline, "the command did not start")
        time.sleep(0.05)
    s.run(want=2)
    os.killpg(process.pid, signal.SIGTERM)
    process.wait(timeout=60)
    s.status("absent", 1, "after an interrupted run")
    gone(mark, "after the run was stopped")


def case_again():
    """A second measurement needs a reason, keeps the first, and shows the verifier both."""
    count = SCRATCH / "again.log"
    s = Subscriber(FIELD + f"criterion 2: echo x >>{count}; test $(wc -l <{count}) -gt 1\n")
    s.run(want=1)
    s.run(want=1)
    require(count.read_text() == "x\n", "a valid receipt did not stop a second measurement")
    s.run("--again", "a backup was running")
    first, second = s.receipts()
    require(json.loads(first.read_text())["commands"][0]["exit"] == 1, "the first receipt was changed")
    data = s.status("valid", 0, "after the repeat")
    require(data["receipt"] == str(second), f"check names {data['receipt']}, not the newest")
    for text in s.prompt():
        for part in (s.named(first), s.named(second), "a backup was running"):
            require(part in text, f"the verifier is not told: {part}")
    second.write_text("{")
    s.status("altered", 1, "the newest is damaged; the older one does not stand in for it")


def case_read_only():
    """The check changes nothing: not state/, not the worktree, not the index, not the object store."""
    s = Subscriber(FIELD + "criterion 2: true\n")
    for status, code in (("absent", 1), ("valid", 0)):
        before = tree(s.repo), tree(s.work)
        s.status(status, code, "read only")
        require((tree(s.repo), tree(s.work)) == before, f"{status}: check wrote to the repository or the worktree")
        s.run()


def one_line(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def case_verifier_told():
    """Every route's dispatch carries the receipt and how to judge from it."""
    s = Subscriber(FIELD + "criterion 2: echo frame 5.2 ms\n")
    for text in s.prompt():
        flat = one_line(text)
        require("no valid receipt" in flat and "criterion 2" in flat and re.search(r"\bfail\b[^.]*\benvironment\b", flat),
                "without a receipt the verifier is not told the evidence is missing")
    s.run()
    path, = s.receipts()
    for text in s.prompt():
        flat = one_line(text)
        for part in (s.named(path), "echo frame 5.2 ms", "\nframe 5.2 ms\n"):
            require(part in text, f"the verifier is not given {part!r}")
        require("no valid receipt" not in flat and "exited 0" in flat, "the valid receipt is not stated")
        require(re.search(r"\bfail\b[^.]*\bimplementation\b[^.]*\bnot missing evidence\b", flat), "a missed limit is not called a FAIL")
        require(re.search(r"\bevery other criterion yourself\b", flat), "the verifier is not told to judge the rest itself")
        require(re.search(r"\b(?:do not|never) run\b[^.]*\bagain\b", flat), "the verifier is not told to leave the commands alone")
    (s.work / "app.txt").write_text("fixed\n")
    for text in s.prompt():
        require(s.named(path) not in text and "stale" in text, "a stale receipt is offered to the verifier")


def case_verifier_told_malformed():
    """A malformed field: each number that can be read fails, and a line with none earns one extra entry."""
    s = Subscriber()
    extra = r"\bone extra fail entry\b[^.]*\bafter the card's last criterion\b[^.]*\bcard\b"
    for value, numbers, extras in (("criterion 2: `true`", [2], 0), ("criterion 1, 3: true", [1, 3], 0), ("Criterion 2: true", [2], 0),
                                   ("criterion 2: true\n" + FIELD + "criterion 3:", [2, 3], 0), ("", [], 1), ("true 2", [], 1),
                                   ("criterion: true", [], 1), ("criterion 0: true", [], 1), ("criterion two: run 4", [], 1),
                                   ("criterion 2: true\n" + FIELD + "none", [2], 1)):
        s.write_card(FIELD + value + "\n")
        for text in s.prompt():
            told = text.split("## Chat evidence", 1)[1].split("\n## ", 1)[0]
            flat = one_line(told)
            failed = [int(n) for n in re.findall(r"\bfail criterion (\d+) with failure_class card\b", flat)]
            require(failed == numbers, f"{value!r}: criteria {failed} fail for the card, not {numbers}")
            require(len(re.findall(extra, flat)) == extras, f"{value!r}: {len(re.findall(extra, flat))} extra entries, not {extras}")
            line = (FIELD + value).split("\n")[-1].rstrip()
            require(line in told, f"{value!r}: the line is not quoted")


def silent(s, when):
    for text in s.prompt():
        for place in (SCRATCH, ROOT):  # where the host put the fixture and the checkout is not the dispatch's wording
            text = text.replace(str(place), "")
        require("chat evidence" not in text.lower() and "chat-evidence" not in text.lower(),
                f"{when}: the dispatch mentions chat evidence")


def case_unchanged_without_the_field():
    """A card without the field dispatches as before."""
    silent(Subscriber(), "no field")


def case_field_removed():
    """A receipt left from a line since removed from the card is not mentioned."""
    s = Subscriber(FIELD + "criterion 2: true\n")
    s.run()
    s.write_card()
    silent(s, "field removed")


ENVIRONMENT = dict(id=3, name="opens", verdict="FAIL", evidence="Firefox did not start", failure_class="environment",
                   defect_class="browser launch", breaks="Acceptance criterion 3")
IMPLEMENTATION = dict(ENVIRONMENT, id=2, failure_class="implementation")


def case_supplied():
    """A receipt for the Check a verifier's seat could not run reaches the next verifier through reassess."""
    log = SCRATCH / "supplied.log"
    s = Subscriber(checks=f"- red: false\n- green: echo ran >>{log}; echo firefox opened")
    s.run("--check", "2", "--criterion", "3", want=2)  # still in progress, so there is no FAIL to answer
    s.fail([dict(id=1, verdict="PASS", evidence="ok"), IMPLEMENTATION, ENVIRONMENT])
    for args in (("--check", "2", "--criterion", "2"), ("--check", "2", "--criterion", "1"), ("--check", "2", "--criterion", "9"),
                 ("--check", "3", "--criterion", "3"), ("--check", "2"), ()):
        s.run(*args, want=2)
    require(not log.exists() and not s.receipts(), "a refused run ran the Check or left a receipt")
    s.run("--check", "2", "--criterion", "3")
    path, = s.receipts()
    require(log.read_text() == "ran\n", "the Check did not run once")
    code, data = s.check()
    require((data["status"], code) == ("none", 3), "a supplied receipt counts as one the card declares")
    require(data["supplied"] == [dict(check=2, criterion=3, receipt=str(path))], f"check reports supplied {data['supplied']}")
    kept = path.read_bytes()
    path.write_bytes(kept.replace(b'"exit": 0', b'"exit": 1'))
    refused = s.reassess(path)
    require(refused.returncode != 0 and "altered" in refused.stderr, f"reassess took an altered receipt: {refused.stderr[-300:]}")
    path.write_bytes(kept)
    armed = s.reassess(path)
    require(armed.returncode == 0, f"reassess refused a valid receipt: {armed.stderr[-400:]}")
    for text in s.prompt():
        for part in (s.named(path), "firefox opened", "Check 2"):
            require(part in text, f"the reassessing verifier is not given {part!r}")


def case_supplied_newest():
    """Of two receipts for one Check only the newest is offered or taken. Neither stands in for a declared command."""
    s = Subscriber(FIELD + "criterion 2: true\n", checks="- red: false\n- green: echo firefox opened")
    s.run()
    declared, = s.receipts()
    s.fail([ENVIRONMENT])
    s.run("--check", "2", "--criterion", "3")
    s.run("--check", "2", "--criterion", "3")
    require(len(s.receipts()) == 2, "a standing receipt for the Check was measured again")
    s.run("--check", "2", "--criterion", "3", "--again", "the first was slow")
    _, older, newer = s.receipts()
    data = s.status("valid", 0, "a declared receipt older than two supplied ones")
    require(data["receipt"] == str(declared), "a supplied receipt displaced the declared one")
    require([row["receipt"] for row in data["supplied"]] == [str(newer)], f"supplied: {data['supplied']}")
    refused = s.reassess(older)
    require(refused.returncode != 0 and "newest" in refused.stderr, f"reassess took a superseded receipt: {refused.stderr[-300:]}")
    kept = newer.read_bytes()
    newer.write_bytes(kept[:len(kept) // 2])
    require(s.status("altered", 1, "the newest supplied receipt is damaged, the declared one good")["supplied"] == [],
            "an older supplied receipt stands in for a damaged one")
    require(s.reassess(older).returncode != 0, "reassess took an older receipt behind a damaged one")
    newer.write_bytes(kept)
    shutil.rmtree(declared.parent)
    require(s.status("absent", 1, "only supplied receipts")["supplied"], "the supplied receipt is gone")
    s.row["started_at"] = "2026-01-02T00:00:00Z"
    s.save()
    require(s.check()[1]["supplied"] == [], "a stale receipt is listed as supplied")


def case_reassess_changed_candidate():
    """A receipt that was valid until the candidate changed cannot support a reassessment of the new one."""
    s = Subscriber(FIELD + "criterion 2: true\n")
    s.run()
    receipt = s.receipts()[0]
    s.status("valid", 0, "before the candidate changed")
    (s.work / "app.txt").write_text("another candidate\n")
    s.fail([ENVIRONMENT])
    refused = s.reassess(receipt)
    require(refused.returncode != 0 and re.search("receipt is stale", refused.stderr), f"reassess took a stale receipt: {refused.stderr[-300:]}")
    s.run()
    armed = s.reassess(s.receipts()[-1])
    require(armed.returncode == 0, f"reassess refused the new candidate's receipt: {armed.stderr[-300:]}")


def case_fixer_evidence():
    """A chat's receipt is not counted among the evidence files a fixer changed."""
    s = Subscriber(FIELD + "criterion 2: true\n")
    (s.repo / f"state/uat/{STAGE}/shot.txt").write_text("worker evidence")
    s.run()
    done = call("python3", ROOT / "scripts/lib/reassessment.py", "fix-evidence-before", s.repo, STAGE, s.envelope)
    files = json.loads(done.stdout)["files"]
    require(list(files) == [f"state/uat/{STAGE}/shot.txt"], f"evidence files: {sorted(files)}")


def case_documented():
    """The verb and the field are where their readers look."""
    require("autometta chat-evidence run REPO STAGE" in (ROOT / "bin/autometta").read_text(), "bin/autometta usage lacks the verb")
    rows = [line for line in (ROOT / "MANUAL.md").read_text().splitlines() if line.startswith("| `autometta chat-evidence")]
    require(rows and all(any(term in row for row in rows) for term in ("run", "check", "--again", "--criterion")), "MANUAL.md has no full row")
    guide = ROOT / "docs/chat-evidence.md"
    require(guide.is_file(), "docs/chat-evidence.md is missing")
    guide = one_line(guide.read_text())
    require("- chat evidence: criterion " in guide and "chat-evidence run repo stage" in guide, "docs/chat-evidence.md does not give the field and the verb")
    require("does not prove" in guide, "docs/chat-evidence.md does not say what a receipt does not prove")
    skill = (ROOT / "skills/autometta-escalations/SKILL.md").read_text()
    after = skill.split("For an `environment-reverify` stop", 1)
    require(len(after) == 2 and "chat-evidence run" in after[1] and "--criterion" in after[1],
            "skills/autometta-escalations does not offer the verb where an environment stop is worked")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[3:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = False
for name in chosen:
    try:
        cases[name]()
    except (AssertionError, KeyError, ValueError, TypeError, IndexError, OSError, subprocess.SubprocessError) as error:
        print(f"FAIL: 509-chat-evidence-record: {name}: {type(error).__name__ + ': ' if not isinstance(error, AssertionError) else ''}{error}",
              file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 509-chat-evidence-record\n'
