#!/usr/bin/env bash
# Frozen contract for stage card 512. The fleet picture shows the age of the
# fleet owner's last turn, says when it has gone quiet, names a chat that is
# probably held at a permission prompt, and labels a pause by its own reason.
#
# Everything runs the real scripts/fleet-watch.sh against temporary homes and
# repos with a saved quota reading. No network, socket or process table.
#
# Usage: fleet-picture-silent-watcher-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/512-fleet-picture-silent-watcher.md
python3 -IB - "$root" "$@" <<'PY'
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

root = Path(sys.argv[1])
NOW = int(time.time())
MINUTE = 60
WORK = [dict(id="01-a", status="pending")]


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def stamp(ago, millis=877):
    """A transcript's own time format: UTC with milliseconds."""
    return datetime.fromtimestamp(NOW - ago, timezone.utc).strftime("%Y-%m-%dT%H:%M:%S") + f".{millis:03d}Z"


def second(ago):
    return datetime.fromtimestamp(NOW - ago, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


# Rows in the shapes Claude Code 2.1.352 to 2.1.358 writes.
def assistant(ago, message, *blocks, **extra):
    return dict(type="assistant", isSidechain=False, timestamp=stamp(ago),
                message=dict(id=message, role="assistant", content=list(blocks)), **extra)


def says(ago, message="msg-say"):
    return assistant(ago, message, dict(type="text", text="Unchanged."))


def call(ago, ident, name="Bash", message=None, **fields):
    return assistant(ago, message or "msg-" + ident, dict(type="tool_use", id=ident, name=name, input=fields))


def started(ago, ident, name="Bash"):
    return dict(type="call-started", sessionId="s", timestamp=stamp(ago), toolUseId=ident, name=name, input={})


def result(ago, ident):
    return dict(type="user", isSidechain=False, timestamp=stamp(ago),
                message=dict(role="user", content=[dict(type="tool_result", tool_use_id=ident, content="done")]))


def prompt(ago):
    return dict(type="user", isSidechain=False, timestamp=stamp(ago), message=dict(role="user", content="[AUTOMETTA_CHECKIN]"))


def attachment(ago):
    return dict(type="attachment", isSidechain=False, timestamp=stamp(ago), attachment=dict(type="hook_success"))


def queued(ago):
    return dict(type="queue-operation", operation="enqueue", timestamp=stamp(ago), content="<task-notification>")


def exactly(ago, row):
    """The same row stamped a whole number of seconds ago, to the millisecond."""
    return dict(row, timestamp=stamp(ago, 0))


def side(row):
    return dict(row, isSidechain=True)


class Fleet:
    def __init__(self, work, name):
        self.base = Path(work) / name
        self.home, self.user = self.base / "home", self.base / "user"
        self.projects = self.user / ".claude/projects/-fixture"
        for path in (self.home / "subscribers", self.home / "wakeups", self.home / "log",
                     self.home / "escalations/pending", self.projects):
            path.mkdir(parents=True)
        (self.home / "log/tick-fixture.log").write_text(f"{second(30)} fleet tick\n")
        (self.base / "quota.json").write_text('{"families":{}}\n')
        self.owners = {}
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.user), TMPDIR=str(self.base), AUTOMETTA_ROOT=str(root),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home), AUTOMETTA_NOTIFY="0",
                        AUTOMETTA_WAKEUPS="0")

    def repo(self, name, stages=WORK, **budget):
        repo = self.base / "repos" / name
        (repo / "state").mkdir(parents=True)
        (repo / "state/state.yaml").write_text(json.dumps(dict(stages=stages)))
        (repo / "state/budget.json").write_text(json.dumps(dict(dict(
            token_cap_total=1000, tokens_spent=0, clock_tick_cap=100, clock_ticks_used=0, consecutive_failure_cap=5,
            consecutive_failures=0, halted=False), **budget)))
        (self.home / f"subscribers/{name}.yaml").write_text(f'repo_path: "{repo}"\nweight: 100\nenabled: true\n')
        return repo

    def owner(self, scope, *rows, family="claude", lease=36000, transcript=True):
        session = "chat-" + scope.replace("#", "-")
        key = scope if scope == "fleet" else str(self.base / "repos" / scope)
        self.owners[key] = dict(family=family, session=session, expires_at=NOW + lease, registered_at=1, closed=False,
                                error=None, pending=None, seen={}, last_sent=0)
        (self.home / "wakeups/state.json").write_text(json.dumps(dict(
            version=1, enabled=True, attempts=[], seen_actions={}, owners=self.owners)))
        path = self.projects / f"{session}.jsonl"
        if transcript:
            path.write_text("".join(json.dumps(row) + "\n" for row in rows))
        elif path.exists():
            path.unlink()

    def watch(self, *argv, later=0):
        done = subprocess.run(["bash", str(root / "scripts/fleet-watch.sh"), "--quota-json", str(self.base / "quota.json"),
                               "--now", str(NOW + later), *argv], env=self.env, text=True, stdin=subprocess.DEVNULL,
                              capture_output=True, timeout=120)
        require(done.returncode == 0, "fleet-watch.sh failed: " + (done.stderr.strip().splitlines() or ["no message"])[-1])
        return done.stdout

    def picture(self, later=0):
        return json.loads(self.watch("--json", later=later))

    def header(self):
        return next(line for line in self.watch().splitlines() if line.startswith("tick "))


def found(picture, scope, kind):
    return [(s["subject"], s["watch"]) for s in picture["signals"] if s["scope"] == scope and s["signal"] == kind]


def silent(picture):
    return found(picture, "fleet", "fleet-owner-silent")


def held(picture, scope):
    return found(picture, scope, "chat-held-at-prompt")


def carries(owner, tool, ago, whose):
    call = owner.get("held_call") or {}
    require(call.get("tool") == tool and call.get("seconds") in range(ago - 5, ago + 6),
            f"{whose} entry does not carry the held call and its age: {owner.get('held_call')}")


def held_text(tool, ago):
    return f"{tool} since {second(ago)}, probably a permission prompt"


def last_turn(work):
    fleet = Fleet(work, "last_turn")
    fleet.repo("alpha")
    fleet.owner("fleet", prompt(20 * MINUTE + 5), says(20 * MINUTE))
    picture = fleet.picture()
    require(picture["fleet_owner"].get("last_turn_seconds") in range(1195, 1206),
            f"fleet_owner.last_turn_seconds is {picture['fleet_owner'].get('last_turn_seconds')}, not about 1200")
    require("last turn 20m ago" in fleet.header() or "last turn 19m ago" in fleet.header(),
            f"the header does not show the age of the last turn: {fleet.header()}")
    require(not silent(picture), "a last turn 20 minutes ago was called silent")
    # A check-in that has only just arrived is a turn.
    fleet.owner("fleet", says(3 * 60 * MINUTE), prompt(MINUTE))
    require(not silent(fleet.picture()), "a prompt that arrived a minute ago was not counted as a turn")
    # The newest turn is the newest by its time, wherever it stands in the file.
    fleet.owner("fleet", says(MINUTE, "msg-new"), says(8 * 60 * MINUTE, "msg-old"))
    picture = fleet.picture()
    require(picture["fleet_owner"]["last_turn_seconds"] in range(55, 66) and not silent(picture),
            f"the last row in the file was taken for the newest turn: {picture['fleet_owner']['last_turn_seconds']}")


def silence(work):
    fleet = Fleet(work, "silence")
    fleet.repo("alpha")
    fleet.owner("fleet", says(59 * MINUTE))
    require(not silent(fleet.picture()), "59 minutes, inside two check-in intervals, was called silent")
    fleet.owner("fleet", exactly(60 * MINUTE, says(0)))
    require(not silent(fleet.picture()), "a last turn exactly 60 minutes ago was called silent")
    fleet.owner("fleet", exactly(60 * MINUTE + 1, says(0)))
    require(len(silent(fleet.picture())) == 1, "a last turn 60 minutes and a second ago was not called silent")
    fleet.owner("fleet", says(61 * MINUTE))
    picture = fleet.picture()
    require(silent(picture) == [(f"last turn {second(61 * MINUTE)}", True)],
            f"61 minutes without a turn: {silent(picture)}")
    require(fleet.picture(later=600)["digest"] == picture["digest"], "the digest moved while the same silence went on")
    fleet.owner("fleet", says(MINUTE))
    require(fleet.picture()["digest"] != picture["digest"], "the end of the silence did not move the digest")
    # What arrives while a turn is held is not a turn, and neither is a subagent's row.
    fleet.owner("fleet", says(8 * 60 * MINUTE), attachment(10), queued(20), side(says(30, "msg-side")),
                started(40, "toolu_x"), dict(type="last-prompt", timestamp=stamp(15)))
    require(len(silent(fleet.picture())) == 1, "a queued notice, attachment or subagent row was counted as a turn")


def unknown(work):
    fleet = Fleet(work, "unknown")
    fleet.repo("alpha")
    old = says(8 * 60 * MINUTE)

    def expect_unknown(what):
        picture = fleet.picture()
        require("last_turn_seconds" in picture["fleet_owner"] and picture["fleet_owner"]["last_turn_seconds"] is None,
                f"{what}: fleet_owner.last_turn_seconds is not null")
        require("last turn unknown" in fleet.header(), f"{what}: the header does not say the last turn is unknown")
        require(not silent(picture), f"{what} was called silent")

    fleet.owner("fleet", old, family="codex")
    expect_unknown("a Codex owner")
    fleet.owner("fleet", transcript=False)
    expect_unknown("an owner with no transcript")
    fleet.owner("fleet", dict(old, timestamp="not a time"), dict(type="last-prompt", timestamp=stamp(9000)))
    expect_unknown("a transcript with no dated turn")
    (fleet.projects / "chat-fleet.jsonl").write_bytes(b'{"type":"assistant"\n[1]\n"text"\n\xff\xfe\n')
    expect_unknown("a transcript that does not parse")
    # Only the last mebibyte is read, as for an open question.
    fleet.owner("fleet", old, *[dict(type="progress", pad="x" * 1000)] * 1100)
    expect_unknown("a transcript whose last mebibyte holds no turn")
    fleet.owner("fleet", old, lease=-60)
    picture = fleet.picture()
    require(not silent(picture) and found(picture, "fleet", "fleet-owner-missing"),
            "a lapsed fleet owner was called silent, or no longer called missing")


def held_prompt(work):
    fleet = Fleet(work, "held_prompt")
    age = 8 * 60 * MINUTE
    chats = dict(
        incident=[prompt(age + 60), call(age, "t1", command="git log"), attachment(age)],
        browser=[call(age, "t1", name="mcp__browser__navigate")],
        over=[call(16 * MINUTE, "t1")],
        exact=[exactly(15 * MINUTE, call(0, "t1"))],
        oldest=[call(20 * MINUTE, "t1", name="Edit", message="m"), call(30 * MINUTE, "t2", name="Write", message="m"),
                call(25 * MINUTE, "t3", name="Bash", message="m")],
        second=[call(age, "t0", message="m"), call(age - 2, "t1", name="Edit", message="m"), started(age, "t0"), result(age - 5, "t0")],
        noise=[dict(type="progress"), call(age, "t1"), side(says(60, "msg-side")), queued(30)],
    )
    for name, rows in chats.items():
        fleet.repo(name)
        fleet.owner(name, *rows)
    picture = fleet.picture()
    want = dict(incident=("Bash", age), browser=("mcp__browser__navigate", age), over=("Bash", 16 * MINUTE), exact=("Bash", 15 * MINUTE),
                oldest=("Write", 30 * MINUTE),
                second=("Edit", age - 2), noise=("Bash", age))
    for name, (tool, ago) in want.items():
        require(held(picture, name) == [(held_text(tool, ago), True)], f"{name}: expected one held chat, got {held(picture, name)}")
    row = next(row for row in picture["repos"] if row["name"] == "incident")
    carries(row["owner"], "Bash", age, "the repo's owner")
    require(fleet.picture(later=600)["digest"] == picture["digest"], "the digest moved though the same prompts were still open")


def not_held(work):
    fleet = Fleet(work, "not_held")
    age = 8 * 60 * MINUTE
    question = dict(questions=[dict(question="Which route?", options=[])])
    chats = dict(
        running=[call(age, "t1"), started(age - 1, "t1")],
        queued_behind=[call(age, "t1", message="m"), call(age, "t2", message="m"), started(age - 1, "t1")],
        answered=[call(age, "t1"), result(age - 60, "t1")],
        moved=[call(age, "t1"), says(age - 60, "msg-later")],
        fresh=[call(14 * MINUTE, "t1")],
        just_under=[exactly(15 * MINUTE - 1, call(0, "t1"))],
        asked=[call(age, "t1", name="AskUserQuestion", **question)],
        subagent=[says(age), side(call(age, "t1"))],
    )
    for name, rows in chats.items():
        fleet.repo(name)
        fleet.owner(name, *rows)
    fleet.repo("idle", stages=[])
    fleet.owner("idle", call(age, "t1"))
    fleet.repo("codex")
    fleet.owner("codex", call(age, "t1"), family="codex")
    fleet.repo("lapsed")
    fleet.owner("lapsed", call(age, "t1"), lease=-60)
    picture = fleet.picture()
    for name in [*chats, "idle", "codex", "lapsed"]:
        require(not held(picture, name), f"{name} was called held at a prompt: {held(picture, name)}")
    require(found(picture, "asked", "chat-waiting-on-operator") == [("Which route?", True)], "an open question lost its own signal")


def held_watcher(work):
    fleet = Fleet(work, "held_watcher")
    fleet.repo("alpha")
    fleet.owner("fleet", prompt(20 * MINUTE + 5), call(20 * MINUTE, "t1"))
    picture = fleet.picture()
    require(held(picture, "fleet") == [(held_text("Bash", 20 * MINUTE), True)], f"a held fleet chat: {held(picture, 'fleet')}")
    require(not silent(picture), "a fleet chat held for 20 minutes was already called silent")
    carries(picture["fleet_owner"], "Bash", 20 * MINUTE, "the fleet owner")
    fleet.owner("fleet", call(20 * MINUTE, "t1"), started(20 * MINUTE, "t1"))
    require(not held(fleet.picture(), "fleet"), "a fleet chat with a running command was called held")
    fleet.owner("fleet", call(20 * MINUTE, "t1", name="AskUserQuestion", questions=[dict(question="Which route?", options=[])]))
    require(not held(fleet.picture(), "fleet"), "a fleet chat at an open question was called held at a permission prompt")
    fleet.repo("runs", stages=[dict(id="01-a", status="pending", run_id="run-1")])
    fleet.owner("runs#run-1", call(8 * 60 * MINUTE, "t1"))
    picture = fleet.picture()
    require(len(held(picture, "runs")) == 1, "a chat registered for one run was not looked at")
    row = next(row for row in picture["repos"] if row["name"] == "runs")
    carries(row["run_owners"]["run-1"], "Bash", 8 * 60 * MINUTE, "the run's owner")


def sourced(fleet, script, *argv):
    done = subprocess.run(["bash", "-c", 'source "$1/scripts/tick.sh"; set +e; shift; ' + script, "_", str(root), *map(str, argv)],
                          env=fleet.env, cwd=fleet.base, text=True, stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
    require(done.returncode == 0, f"fixture: {script}: {done.stderr[-300:]}")


def pauses(work):
    """Each pause the harness can write, written by the code that writes it."""
    fleet = Fleet(work, "pauses")
    limit = "You have hit your session limit. The quota reserve: nothing left; a scheduled start would help"
    log = fleet.base / "worker.log"
    log.write_text(limit + "\n")
    start = datetime.fromtimestamp(NOW + 7200, timezone.utc).strftime("%Y-%m-%dT%H:%MZ")

    def schedule(repo, *argv):
        done = subprocess.run(["bash", str(root / "scripts/hold.sh"), "schedule", str(repo), "--at", start, *argv],
                              env=fleet.env, text=True, stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
        require(done.returncode == 0, f"fixture: schedule: {done.stderr[-300:]}")

    schedule(fleet.repo("timed"))
    schedule(fleet.repo("timed_because"), "--reason", "after the quota reserve: weekly resets")
    sourced(fleet, 'budget_pause_until "$1" "$2" "quota reserve: claude 5-hour; resets at later" true 5-hour', fleet.repo("reserve"), NOW + 7200)
    refuse = 'handle_limit_refusal "$1" 01-a worker "$2"'
    sourced(fleet, refuse, fleet.repo("refused"), log)
    # A refusal that lands on a scheduled start keeps that start's dispatch_pause record.
    both = fleet.repo("refused_while_timed")
    schedule(both)
    sourced(fleet, refuse, both, log)
    sourced(fleet, 'budget_pause_until "$1" "$2" "a kind added later"', fleet.repo("later_kind"), NOW + 7200)
    ledger = [dict(started_at=NOW - 60, until=NOW + 7200, reason=reason) for reason in
              ("usage limit reached", "quota reserve: codex Weekly; resets at later", "scheduled start: nine")]
    fleet.repo("not_in_ledger", paused_until=NOW + 7200, paused_reason="a kind added later", pause_windows=ledger)
    fleet.repo("reserve_in_ledger", paused_until=NOW + 7200, paused_reason=ledger[1]["reason"], pause_windows=ledger)
    fleet.repo("timed_in_ledger", paused_until=NOW + 7200, paused_reason=ledger[2]["reason"], pause_windows=ledger)
    fleet.repo("not_text", paused_until=NOW + 7200, paused_reason=5)
    fleet.repo("no_reason", paused_until=NOW + 7200)
    fleet.repo("blank", paused_until=NOW + 7200, paused_reason=" ")
    fleet.repo("elapsed", paused_until=NOW - 60, paused_reason="scheduled start")
    picture = fleet.picture()
    want = dict(timed="scheduled start", timed_because="scheduled start", reserve="quota reserve", refused="provider limit",
                refused_while_timed="provider limit", later_kind="unrecognised reason", no_reason="reason not recorded",
                blank="reason not recorded", not_text="reason not recorded", not_in_ledger="unrecognised reason",
                reserve_in_ledger="quota reserve", timed_in_ledger="scheduled start")
    for name, label in want.items():
        require(found(picture, name, "paused") == [(label, False)], f"{name}: {found(picture, name, 'paused')}, not {label} outside the digest")
    require(not found(picture, "elapsed", "paused"), "a pause that has ended is still shown")


def reads_only(work):
    fleet = Fleet(work, "reads_only")
    fleet.repo("alpha")
    fleet.owner("alpha", call(9000, "t1"))
    fleet.owner("fleet", says(9000))

    def tree():
        return {str(p.relative_to(fleet.base)): p.read_bytes() for p in sorted(fleet.base.rglob("*")) if p.is_file()}

    before = tree()
    fleet.watch()
    require(tree() == before, "the picture wrote a file")


def docs(work):
    text = (root / "docs/observability.md").read_text()
    paragraph = next((p for p in text.split("\n\n") if "fleet-owner-silent" in p), "")
    for word in ("chat-held-at-prompt", "last turn", "unknown", "60 minutes", "15 minutes", "permission prompt"):
        require(word in paragraph, f"docs/observability.md: the passage on fleet-owner-silent does not say {word!r}")


cases = [last_turn, silence, unknown, held_prompt, not_held, held_watcher, pauses, reads_only, docs]
chosen = sys.argv[2:] or [case.__name__ for case in cases]
failures = 0
if set(chosen) - {case.__name__ for case in cases}:
    sys.exit(f"FAIL: 512-fleet-picture-silent-watcher: unknown case in {chosen}")
for case in cases:
    if case.__name__ not in chosen:
        continue
    with tempfile.TemporaryDirectory() as work:
        try:
            case(os.path.realpath(work))
            print(f"PASS {case.__name__}")
        except (AssertionError, KeyError, OSError, ValueError, subprocess.TimeoutExpired) as problem:
            failures += 1
            print(f"FAIL: 512-fleet-picture-silent-watcher: {case.__name__}: {type(problem).__name__ + ': ' if not isinstance(problem, AssertionError) else ''}{problem}", file=sys.stderr)
sys.exit(1 if failures else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 512 fleet picture silent watcher\n'
