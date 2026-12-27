#!/usr/bin/env bash
# Frozen contract for stage card 399. Unloading the fleet tick names every
# stage that will wait and leaves their repos a notice. Queueing a stage while
# the tick is unloaded warns the caller. launchctl is a stub that records its
# calls, so no case reaches the host's launchd.
#
# Usage: paused-tick-is-announced-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/399-paused-tick-is-announced.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
LABEL = "com.autometta.tick.fleet"
KIND = "fleet_tick_unloaded"
# `list` prints the listing file; `bootout` first saves what a reader could
# see at that moment, then answers with the status the case chose.
LAUNCHCTL = """#!/bin/sh
printf '%s\\n' "$*" >>"$FIX/calls"
case "$1" in
  list) [ ! -e "$FIX/list-fails" ] || exit 1; cat "$FIX/listing" ;;
  bootout)
    cp "$FIX/out" "$FIX/out-at-bootout"
    [ ! -e "$FIX/late" ] || cp "$FIX/late" "$FIX/late-target"
    ls "$AUTOMETTA_HOME/lifecycle-events" >"$FIX/notices-at-bootout" 2>/dev/null
    exit "$(cat "$FIX/bootout-status")" ;;
esac
"""


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def card_text(stage):
    return (f"# Stage card {stage}\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
            "- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n- **Dispatch:** serial\n\n"
            "## Objective\n\nA fixture.\n")


class Fleet:
    """Four enabled subscribers and a disabled one. `alpha` queues for real."""

    def __init__(self, work):
        self.fix, self.home, user = work / "fix", work / "controller", work / "home"
        self.agents = user / "Library/LaunchAgents"
        for path in (self.fix / "bin", self.home / "subscribers", self.home / "escalations", self.agents):
            path.mkdir(parents=True)
        (self.home / "tick-requests").mkdir(mode=0o700)
        (self.home / "empty.jsonl").touch()
        self.plist = self.agents / f"{LABEL}.plist"
        self.plist.write_text("the operator's own settings\n")
        for name, text in (("launchctl", LAUNCHCTL), ("crontab", "#!/bin/sh\nexit 1\n")):
            (self.fix / "bin" / name).write_text(text)
            (self.fix / "bin" / name).chmod(0o755)
        (self.fix / "bootout-status").write_text("0\n")
        self.env = dict(PATH=f"{self.fix / 'bin'}:{os.environ['PATH']}", HOME=str(user), TMPDIR=str(work), FIX=str(self.fix),
                        AUTOMETTA_ROOT=str(root), AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(self.home / "escalations"), AUTOMETTA_NOTIFY="0", AUTOMETTA_WAKEUPS="0",
                        PROPOSALS_LEDGER_PATH=str(self.home / "empty.jsonl"),
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        self.repos = {}
        self.subscribe("alpha")
        self.subscribe("beta", ("11-running", "in_progress"), ("13-sooner", "pending"), ("14-paired", "in_progress"),
                       ("12-next", "pending"), ("10-done", "completed"))
        self.subscribe("gamma", ("21-parked", "verifier_failed"), ("20-done", "completed"))
        self.subscribe("delta", ("31-forgotten", "pending"), enabled=False)
        self.subscribe("omega")
        (self.repos["omega"] / "state/state.yaml").write_text("stages: [\n")
        self.repo = self.repos["alpha"]
        for stage in ("01-first", "02-second", "03-third"):
            (self.repo / f"stage-cards/{stage}.md").write_text(card_text(stage))
        for args in (("init", "-q", "-b", "dev"), ("add", "-A"),
                     ("-c", "user.name=f", "-c", "user.email=f@local", "-c", "core.hooksPath=/dev/null", "commit", "-qm", "base")):
            require(self.run("git", *args).returncode == 0, f"fixture: git {args[0]}")
        self.loaded()

    def subscribe(self, name, *stages, enabled=True):
        repo = self.repos[name] = self.fix.parent / "repos" / name
        (repo / "stage-cards").mkdir(parents=True)
        (repo / "state").mkdir()
        (repo / ".gitignore").write_text("state/\n")
        (repo / "state/state.yaml").write_text(json.dumps(dict(
            version=1, current_stage=None, stages=[dict(id=i, status=s) for i, s in stages])) + "\n")
        (repo / "state/budget.json").write_text(json.dumps(dict(
            version=1, token_cap_total=1000000, tokens_spent=0, clock_tick_cap=1000, clock_ticks_used=0,
            consecutive_failure_cap=3, consecutive_failures=0, halted=False)) + "\n")
        (self.home / f"subscribers/{name}.yaml").write_text(f'repo_path: "{repo}"\nenabled: {str(enabled).lower()}\n')

    def run(self, *argv, env=None):
        with open(self.fix / "out", "w") as out:
            done = subprocess.run([str(a) for a in argv], cwd=self.repos["alpha"], env=env or self.env, text=True,
                                  stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.PIPE, timeout=120)
        done.stdout = (self.fix / "out").read_text()
        return done

    def listing(self, *labels, tail=0):
        rows = ["PID\tStatus\tLabel", *(f"123\t0\t{label}" for label in labels), *(["456\t0\tcom.example.after"] * tail)]
        (self.fix / "listing").write_text("\n".join(rows) + "\n")

    def loaded(self):
        self.listing("com.example.before", LABEL)

    def calls(self, verb):
        path = self.fix / "calls"
        return [line for line in (path.read_text().splitlines() if path.exists() else []) if line.split()[0] == verb]

    def add(self, stage="01-first", env=None):
        return self.run(root / "scripts/add-stage.sh", self.repo, self.repo / f"stage-cards/{stage}.md", env=env)

    def requeue(self, stage="01-first"):
        return self.run(root / "scripts/requeue-stage.sh", self.repo, stage)

    def controller(self, *argv):
        return self.run(root / "scripts/phat-controller.sh", *argv)

    def unload(self, *argv):
        return self.run(root / "bin/autometta", "uninstall-launchagent", *argv)

    def status(self, stage="01-first"):
        state = json.loads(self.run("yq", "-o=json", ".", self.repo / "state/state.yaml").stdout)
        return next((row["status"] for row in state["stages"] if row["id"] == stage), None)

    def rows(self):
        """What the hooks' own reader finds for all five repos, as (repo name, notice)."""
        found = self.run(sys.executable, "-B", "-c", "import json, sys\nsys.path.insert(0, sys.argv[1])\n"
                         "from lifecycle_events import records\nprint(json.dumps(records(sys.argv[2:])))",
                         root / "scripts/lib", *self.repos.values())
        require(found.returncode == 0, f"fixture: records: {found.stderr[-200:]}")
        names = {str(path.resolve()): name for name, path in self.repos.items()}
        return [(names[row["repo"]], row) for row in json.loads(found.stdout) if row["kind"] == KIND]

    def notices(self):
        rows = self.rows()
        require(len(dict(rows)) == len(rows), f"more than one notice for a repo: {[name for name, _ in rows]}")
        return dict(rows)


def warnings(done):
    return [line for line in done.stderr.splitlines() if LABEL in line]


def warned(label, done, stage):
    require(done.returncode == 0, f"{label}: exited {done.returncode}: {done.stderr[-200:]}")
    lines = warnings(done)
    require(len(lines) == 1, f"{label}: {len(lines)} warnings that {LABEL} is not loaded, not 1")
    for words in ("warning:", "not loaded", stage, "ask the operator"):
        require(words in lines[0], f"{label}: the warning lacks {words!r}: {lines[0]}")
    require(LABEL not in done.stdout, f"{label}: the warning is on standard output")


def silent(label, done):
    require(done.returncode == 0, f"{label}: exited {done.returncode}: {done.stderr[-200:]}")
    require(not warnings(done), f"{label}: warned: {warnings(done)}")


def case_queue(work):
    f = Fleet(work)
    f.listing("com.example.before")
    warned("add-stage", f.add(), "01-first")
    require(f.status() == "pending", "the stage was not queued")
    warned("requeue-stage", f.requeue(), "01-first")
    require(f.status() == "pending", "the stage was not requeued")
    f.listing(f"{LABEL}.old", f"{LABEL}2", f"x{LABEL}")
    warned("labels that only resemble it", f.add("02-second"), "02-second")


def case_verbs(work):
    """These verbs send the scripts' output to a log, so they warn themselves."""
    f = Fleet(work)
    f.listing("com.example.before")
    warned("queue-card", f.controller("queue-card", f.repo, f.repo / "stage-cards/01-first.md"), "01-first")
    require(f.status() == "pending", "queue-card did not queue the stage")
    warned("requeue", f.controller("requeue", f.repo, "01-first"), "01-first")
    f.loaded()
    silent("queue-card with the tick loaded", f.controller("queue-card", f.repo, f.repo / "stage-cards/02-second.md"))
    silent("requeue with the tick loaded", f.controller("requeue", f.repo, "02-second"))


def case_silent(work):
    """No warning without evidence that the tick of this fleet is unloaded."""
    f = Fleet(work)
    silent("loaded", f.add())
    require(f.calls("list"), "add-stage did not ask launchctl")
    before = len(f.calls("list"))
    silent("requeue, loaded", f.requeue())
    require(len(f.calls("list")) > before, "requeue-stage did not ask launchctl")
    f.listing(LABEL, tail=200000)
    silent("loaded, long listing", f.add("02-second"))
    f.listing("com.example.before")
    silent("already queued", f.add())
    (f.fix / "list-fails").touch()
    silent("launchctl fails", f.requeue())
    (f.fix / "list-fails").unlink()
    entry = f.home / "subscribers/alpha.yaml"
    entry.write_text(entry.read_text().replace("true", "false"))
    silent("disabled subscriber", f.requeue())
    entry.write_text(entry.read_text().replace("false", "true"))
    (f.home / "tick-requests/pending").rmdir()
    (f.home / "tick-requests").rmdir()
    silent("a home with no installed tick", f.requeue())
    (f.home / "tick-requests").mkdir(mode=0o700)
    warned("the same fixture again", f.requeue(), "01-first")
    tools = work / "tools"
    tools.mkdir()
    for folder in reversed(f.env["PATH"].split(":")[1:]):
        for tool in Path(folder).glob("*") if Path(folder).is_dir() else ():
            if tool.name != "launchctl":
                (tools / tool.name).unlink(missing_ok=True)
                (tools / tool.name).symlink_to(tool)
    silent("no launchctl", f.add("03-third", env=dict(f.env, PATH=str(tools))))
    require(f.status("03-third") == "pending", "the stage was not queued without launchctl")


def listed(f, label, text):
    lines = [line for line in text.splitlines() if line.startswith("waiting: ")]
    require(len(lines) == 3, f"{label}: {len(lines)} waiting lines, not alpha, beta and omega: {lines}")
    for name, words in (("alpha", "pending 01-first"), ("omega", "state unreadable"),
                        ("beta", "pending 13-sooner, 12-next; in progress 11-running, 14-paired")):
        line = next((line for line in lines if f"/{name}:" in line), "")
        require(line == f"waiting: {f.repos[name]}: {words}", f"{label}: the line for {name} is {line!r}, not {words!r}")


def case_list(work):
    f = Fleet(work)
    f.add()
    done = f.unload("--dry-run")
    require(done.returncode == 0, f"--dry-run exited {done.returncode}: {done.stderr[-200:]}")
    listed(f, "--dry-run", done.stdout)
    require(not f.calls("bootout") and f.plist.exists() and not f.notices(), "--dry-run unloaded, removed or announced something")
    for name in ("alpha", "beta", "omega"):
        (f.repos[name] / "state/state.yaml").write_text("version: 1\ncurrent_stage: null\nstages: []\n")
    done = f.unload("--dry-run")
    require(done.returncode == 0 and "nothing pending or in progress" in done.stdout, f"an idle fleet: {done.stdout!r}")


def announced(f, label):
    require(len(f.calls("bootout")) == 1 and f.calls("bootout")[0].endswith("/" + LABEL), f"{label}: calls {f.calls('bootout')}")
    listed(f, f"{label}, before the unload", (f.fix / "out-at-bootout").read_text())
    require(not (f.fix / "notices-at-bootout").read_text(), f"{label}: announced before the tick was unloaded")
    found = f.notices()
    require(sorted(found) == ["alpha", "beta"], f"{label}: notices for {sorted(found)}, not alpha and beta")
    for name, pending, running in (("alpha", ["01-first"], []), ("beta", ["13-sooner", "12-next"], ["11-running", "14-paired"])):
        row = found[name]
        require(row["pending"] == pending and row["in_progress"] == running, f"{label}: the notice for {name} is {row}")
        require(row.get("wake_action") is False, f"{label}: the notice for {name} claims an action wake")
        for words in (*pending, *running, "unloaded", "autometta status"):
            require(words in row["summary"], f"{label}: the summary for {name} lacks {words!r}: {row['summary']}")
        require(re.search(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", row["summary"]), f"{label}: the summary for {name} has no time")


def case_pause(work):
    """The stage queued after an earlier look is on the list and gets a notice."""
    f = Fleet(work)
    require("/alpha:" not in f.unload("--dry-run").stdout, "fixture: alpha has work before it queues")
    f.add()
    done = f.unload("--keep-plist")
    require(done.returncode == 0, f"--keep-plist exited {done.returncode}: {done.stderr[-200:]}")
    announced(f, "--keep-plist")
    require(f.plist.read_text() == "the operator's own settings\n", "--keep-plist changed the plist")
    require(str(f.plist) in done.stdout, "--keep-plist does not say where the plist is")


def case_remove(work):
    f = Fleet(work)
    f.add()
    done = f.unload()
    require(done.returncode == 0, f"uninstall-launchagent exited {done.returncode}: {done.stderr[-200:]}")
    announced(f, "uninstall-launchagent")
    require(not f.plist.exists(), "uninstall-launchagent left the plist")
    require(f"PASS launchagent removed {LABEL}" in done.stdout, "uninstall-launchagent lost its result line")


def case_late(work):
    """A stage queued between the list and the unload saw a loaded tick."""
    f = Fleet(work)
    target = f.repo / "state/state.yaml"
    (f.fix / "late").write_text(json.dumps(dict(version=1, current_stage=None, stages=[dict(id="04-late", status="pending")])) + "\n")
    (f.fix / "late-target").symlink_to(target)
    done = f.unload("--keep-plist")
    require(done.returncode == 0, f"exited {done.returncode}: {done.stderr[-200:]}")
    require("04-late" not in (f.fix / "out-at-bootout").read_text(), "fixture: the stage was queued before the list")
    require(f.notices().get("alpha", {}).get("pending") == ["04-late"], "its repo has no notice that names it")
    require(f"waiting: {f.repo}: pending 04-late" in done.stdout.splitlines(), f"the operator was not shown it: {done.stdout!r}")


def case_again(work):
    """Each unload is announced, also when two fall in the same second."""
    f = Fleet(work)
    (f.fix / "bin/date").write_text("#!/bin/sh\necho 2026-12-23T10:00:00Z\n")
    (f.fix / "bin/date").chmod(0o755)
    for turn in (1, 2):
        done = f.unload("--keep-plist")
        require(done.returncode == 0, f"unload {turn} exited {done.returncode}: {done.stderr[-200:]}")
        names = [name for name, _ in f.rows()]
        require(names == ["beta"] * turn, f"after unload {turn} the notices are for {names}")


def case_refused(work):
    """Nothing was unloaded, so nothing is announced."""
    f = Fleet(work)
    f.add()
    (f.fix / "bootout-status").write_text("3\n")
    done = f.unload("--keep-plist")
    require(done.returncode == 1 and LABEL in done.stderr, f"a failed pause exited {done.returncode}: {done.stderr!r}")
    require("PASS" not in done.stdout and f.plist.exists() and not f.notices(), "a failed pause was reported, announced or removed the plist")
    for label, listing in (("launchctl refuses", LABEL), ("the tick is not loaded", "com.example.before")):
        f.listing(listing)
        f.plist.write_text("x")
        done = f.unload()
        require(done.returncode == 0 and not f.plist.exists() and not f.notices(), f"a plain uninstall when {label} failed, kept the plist or was announced")


def case_repo(work):
    f = Fleet(work)
    f.add()
    done = f.unload(f.repos["beta"])
    require(done.returncode == 0 and "waiting:" not in done.stdout and not f.notices(), "a legacy repo agent was treated as the fleet's")
    require(f.calls("bootout") == [f"bootout gui/{os.getuid()}/com.autometta.tick.beta"], f"calls {f.calls('bootout')}")
    require(f.plist.exists(), "removing a legacy agent removed the fleet plist")
    for argv in (("--pause",), ("--keep-plist", "--dry-run"), ("--keep-plist", f.repos["beta"])):
        for done in (f.unload(*argv), f.run(root / "scripts/uninstall-launchagent.sh", *argv)):
            require(done.returncode == 1 and len(f.calls("bootout")) == 1 and f.plist.exists() and not f.notices(),
                    f"{argv} exited {done.returncode} or did something")


def case_guide(work):
    skill = (root / "skills/watch-the-watchers/SKILL.md").read_text()
    sections = re.split(r"(?m)^## ", skill)
    section = next((" ".join(s.split()) for s in sections if s.startswith("Pausing the fleet\n")), "")
    require(section, "the watcher skill has no section Pausing the fleet")
    steps = ["Only when the operator asks", "autometta uninstall-launchagent --dry-run", "Name them to the operator before",
             "autometta uninstall-launchagent --keep-plist", "launchctl bootout"]
    places = [section.find(step) for step in steps]
    require(-1 not in places and places == sorted(places), f"the section does not give {steps} in that order: {places}")
    docs = (root / "docs/tick-loop.md").read_text()
    notices = docs[docs.index("### Lifecycle notices"):]
    notices = notices[:notices.index("\n### ", 5)]
    require(KIND in notices and "--keep-plist" in notices, f"Lifecycle notices does not describe {KIND}")
    manual = next((line for line in (root / "MANUAL.md").read_text().splitlines()
                   if line.startswith("| `autometta uninstall-launchagent [")), "")
    usage = subprocess.run([root / "bin/autometta", "--help"], capture_output=True, text=True, stdin=subprocess.DEVNULL).stdout
    usage = next((line for line in usage.splitlines() if line.startswith("  autometta uninstall-launchagent [")), "")
    for flag in ("--dry-run", "--keep-plist"):
        require(flag in manual, f"the MANUAL.md row lacks {flag}")
        require(flag in usage, f"the usage text lacks {flag}")
    require("launchctl bootstrap" in manual, "the MANUAL.md row does not say how a kept plist is loaded again")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = []
for name in chosen:
    try:
        with tempfile.TemporaryDirectory() as temp:
            cases[name](Path(temp).resolve())
    except (AssertionError, OSError, ValueError, KeyError, StopIteration, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 399-paused-tick-is-announced: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 399-paused-tick-is-announced\n'
