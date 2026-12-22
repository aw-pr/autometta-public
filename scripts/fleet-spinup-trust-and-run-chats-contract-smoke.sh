#!/usr/bin/env bash
# Frozen contract for stage card 387. The fleet spin-up keeps a repo whose runs
# already have their own live chats, by the same rule as the fleet picture, and
# says when a chat it started is waiting at a workspace trust prompt.
#
# Everything runs the real scripts against a temporary controller home. All
# seven launchers and tmux are stubs in the fixture, which is checked before
# anything is launched, so no session, chat, model or wake registration is real.
#
# Usage: fleet-spinup-trust-and-run-chats-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/387-fleet-spinup-trust-and-run-chats.md
python3 -IB - "$root" "${1:-}" <<'PY'
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
RUN, OLD = "run-20261220-120543", "run-20261219-080000"
LAUNCHERS = ("tcl", "tclf", "tcls", "tcxs", "tcxt", "tcxl", "tcxa")
RUN_WHY = "live run chat; pass --replace to start a chat for the repo"
REPO_WHY = "live owner; pass --replace to start a successor"
PARK_WHY = "previous owner has an outstanding wake to reconcile"
case = "setup"

LAUNCHER = """#!/bin/bash
name="$1-$(basename "$0" | cut -c2-)"
[[ "$1" != odd-orch ]] || name="$name-2"
printf '%s\\n' "$(basename "$0") $PWD" >> "$FIXTURE/launches"
[[ "$1" == gone-orch ]] || touch "$FIXTURE/sessions/$name"
printf '%s\\n' "$name"
"""
# Only the two calls the card allows, in the form it gives, reach a session.
TMUX = """#!/bin/bash
printf '%s\\n' "$*" >> "$FIXTURE/tmux"
if [[ $# == 3 && "$1 $2" == "has-session -t" && "$3" == "="* ]]; then
  [[ -e "$FIXTURE/sessions/${3#=}" ]] || exit 1
  [[ "$3" != =vanish-* ]] || rm "$0"
elif [[ $# == 4 && "$1 $2 $3" == "capture-pane -p -t" && "$4" == "="*":" ]]; then
  name="${4#=}"; name="${name%:}"
  [[ -e "$FIXTURE/sessions/$name" ]] || { echo "can't find pane: $4" >&2; exit 1; }
  [[ "$name" != slow-* ]] || read -r -t 30 -u 3 3<>"$FIXTURE/silent" || true
  cat "$FIXTURE/panes/${name%%-orch-*}"
  [[ "$name" != unread-* ]]
else
  echo "unknown command: $*" >&2
  exit 1
fi
"""
YQ = """#!/bin/bash
echo read >> "$FIXTURE/yq"
exec "$REAL_YQ" "$@"
"""

# The pane of 18 December 2026, with the fixture's own path.
CLAUDE = """\
────────────────────────────────────────────────────────────────────────────────
 Accessing workspace:
 /repos/market-emergence
 Quick safety check: Is this a project you created or one you trust? (Like your
 own code, a well-known open source project, or work from your team). If not,
 take a moment to review what's in this folder first.
 Claude Code'll be able to read, edit, and execute files here.
 Files here can run code and change settings without asking. Security guide
 ❯ No, exit
   Yes, I trust this folder
 enter to confirm · esc to cancel
"""
# The same prompt in a pane too narrow for either mark, and the later wording.
NARROW = """\
 Quick safety check: Is this a
 project you created or one
 you trust? (Like your own code)
 ❯ No, exit
   Yes, I trust
   this folder
"""
LATER = """\
 Quick safety check: is this a project you created or one you trust?
 ❯ No, exit
   Yes, I trust this folder and its repository
"""
# Codex's words as they stand in the installed program (0.179.0). Nobody has seen
# them on a screen, so only the case codex-prompt uses them.
CODEX = """\
 Trust this folder?

 Codex can read, edit, and run files here, subject to your permission
 settings. Folder settings can run code automatically, even without a model
 request. Continue only if you trust these files.
"""
CHAT = """\
 ❯ Read the brief and follow it. It is your orchestration brief.
 ⏺ I will read the brief first.
"""


def fail(message):
    sys.exit(f"FAIL: 387-fleet-spinup-trust-and-run-chats: {case}: {message}")


def need(ok, message):
    if not ok:
        fail(message)


def stage(name, run, status="pending"):
    return dict(id=name, run_id=run, status=status)


class Fleet:
    def __init__(self, folder):
        self.folder, self.home, self.bin = folder, folder / "home", folder / "bin"
        self.now, self.owners = int(time.time()), {}
        for path in ("user", "home/subscribers", "home/wakeups", "home/escalations/pending", "bin", "sessions", "panes", "repos"):
            (folder / path).mkdir(parents=True)
        for name, text in [(launcher, LAUNCHER) for launcher in LAUNCHERS] + [("tmux", TMUX), ("yq", YQ)]:
            (self.bin / name).write_text(text)
            (self.bin / name).chmod(0o755)
        for name in ("launches", "tmux", "yq"):
            (folder / name).touch()
        os.mkfifo(folder / "silent")
        real = shutil.which("yq")
        need(real, "yq is not on PATH")
        kept = {key: value for key, value in os.environ.items() if not key.startswith(
            ("AUTOMETTA", "PHAT_CONTROLLER", "FLEET_WATCH", "CLAUDE", "CODEX", "TMUX"))}
        self.env = dict(kept, HOME=str(folder / "user"), AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_FLEET_SETTLE_SECONDS="0", FIXTURE=str(folder), REAL_YQ=real, PATH=f"{self.bin}:{os.environ['PATH']}")
        for name in (*LAUNCHERS, "tmux"):
            need(shutil.which(name, path=self.env["PATH"]) == str(self.bin / name), f"{name} is not the fixture's stub")
        self.save()

    def save(self):
        (self.home / "wakeups/state.json").write_text(json.dumps(
            dict(version=1, enabled=True, owners=self.owners, attempts=[], seen_actions={}, decisions={})))

    def repo(self, name, *stages, pane=CHAT, enabled=True, registered=None):
        path = self.folder / "repos" / name
        (path / "state").mkdir(parents=True)
        (path / "state/state.yaml").write_text(json.dumps(dict(stages=stages)))
        (self.home / f"subscribers/{name}.yaml").write_text(
            f'repo_path: "{registered or path}"\nweight: 100\nenabled: {str(enabled).lower()}\n')
        (self.folder / "panes" / name).write_bytes(pane if isinstance(pane, bytes) else pane.encode())
        return path

    def own(self, scope, session="chat-aaaa-1", family="claude", **fields):
        self.owners[str(scope)] = dict(dict(family=family, session=session, socket=None, pid=None, registered_at=self.now - 3600,
                                            expires_at=self.now + 40 * 3600, seen={}, pending=None, error=None, last_sent=0,
                                            closed=False), **fields)
        self.save()

    def escalate(self, repo, stage_id):
        (self.home / f"escalations/pending/{repo.name}.md").write_text(
            f'---\nrepo: "{repo}"\nstage: "{stage_id}"\nkind: "verifier_failed"\ncreated: "{time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(self.now - 60))}"\n---\n')

    def lines(self, name):
        return (self.folder / name).read_text().splitlines()

    def files(self):
        return {str(path): path.read_bytes() for part in (self.home, self.folder / "repos")
                for path in part.rglob("*") if path.is_file()}

    def spinup(self, *args):
        for name in ("launches", "tmux", "yq"):
            (self.folder / name).write_text("")
        return subprocess.run([str(root / "scripts/fleet-spinup.sh"), *args], cwd=self.folder, env=self.env,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)

    def plan(self, *args):
        before = self.files()
        done = self.spinup(*args)
        need(done.returncode == 0, f"the plan exited {done.returncode}: {(done.stderr.strip().splitlines() or [''])[-1]}")
        need(self.files() == before and not self.lines("launches"), "a plan wrote a file or started a chat")
        return done.stdout.splitlines()

    def unowned(self):
        """The repos the fleet picture calls no-live-owner."""
        (self.home / "quota.json").write_text('{"families":{}}')
        done = subprocess.run([str(root / "scripts/fleet-watch.sh"), "--json", "--quota-json", str(self.home / "quota.json")],
                              cwd=self.folder, env=self.env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
        need(done.returncode == 0, "fleet-watch.sh exited non-zero")
        return {item["scope"] for item in json.loads(done.stdout)["signals"] if item["signal"] == "no-live-owner"}


def row(name, owner, action, why="", enabled="enabled"):
    return "\t".join([name, enabled, owner, "claude/tcl", "high", f"{name}-orch-cl", action] + ([why] if why else []))


def run_chat(new):
    """Which repos a run's own chat attends, in the plan and in the fleet picture."""
    fleet = new()
    wake = dict(id="b", status="ready", created_at=fleet.now - 60, message="m")
    queued, both = [stage("01-a", RUN)], [stage("00-z", OLD), stage("01-a", RUN)]
    expected, picture = {}, {}

    def add(name, owner, action, why="", unowned=None, stages=queued, slot=True, slot_fields=None, repo_slot=None, **kwargs):
        path = fleet.repo(name, *stages, **kwargs)
        if slot:
            fleet.own(f"{path}#{RUN}", "chat-bbbb-2", **(slot_fields or {}))
        if repo_slot is not None:
            fleet.own(path, **repo_slot)
        expected[name] = row(name, owner, action, why, "enabled" if kwargs.get("enabled", True) else "disabled")
        if unowned is not None:
            picture[name] = unowned
        return path

    # A live chat for every run with work: nobody is needed.
    add("queued", "none +1 run", "keep", RUN_WHY, False)
    add("flying", "none +1 run", "keep", RUN_WHY, False, stages=[stage("01-a", RUN, "in_progress")])
    add("lapsed", "lapsed claude chat-aaa +1 run", "keep", RUN_WHY, False, repo_slot=dict(expires_at=1))
    add("waking", "none +1 run", "keep", RUN_WHY, False, slot_fields=dict(pending=wake))
    add("idle", "none +1 run", "keep", RUN_WHY, False, stages=[stage("01-a", RUN, "completed")])
    add("off", "none +1 run", "keep", RUN_WHY, enabled=False)
    fleet.own(f'{add("pair", "none +2 run", "keep", RUN_WHY, False, stages=both)}#{OLD}', "chat-cccc-3", "codex")
    # The picture is silent about a blocked stage with no escalation, once the repo has a run slot.
    add("quiet", "none +1 run", "keep", RUN_WHY, False, stages=[stage("00-z", OLD, "verifier_failed"), stage("01-a", RUN)])
    broken = add("broken", "none +1 run", "keep", RUN_WHY, False)
    (broken / "state/state.yaml").write_text("stages: [\n")
    fleet.escalate(add("asked", "none +1 run", "keep", RUN_WHY, False, stages=[
        stage("00-z", OLD, "verifier_failed"), stage("01-a", RUN, "verifier_failed")]), "01-a")
    # Some work has no live chat.
    add("mixed", "none +1 run", "launch", "", True, stages=both)
    add("closed", "none", "launch", "", True, slot_fields=dict(closed=True))
    add("expired", "none", "launch", "", True, slot_fields=dict(expires_at=1))
    add("held", "none", "launch", "", True, slot_fields=dict(closed=True, pending=wake))
    fleet.escalate(add("stray", "none +1 run", "launch", "", True, stages=[
        stage("00-z", OLD, "verifier_failed"), stage("01-a", RUN, "verifier_failed")]), "00-z")
    # Nobody attends an idle repo whose run chat has gone, although the picture has nothing to report.
    add("ended", "none", "launch", "", False, stages=[stage("01-a", RUN, "completed")], slot_fields=dict(closed=True))
    # The repo's own slot is read first, as before.
    add("owned", "live claude chat-aaa +1 run", "keep", REPO_WHY, False, stages=both, repo_slot={})
    add("parked", "lapsed claude chat-aaa +1 run", "park", PARK_WHY, False, repo_slot=dict(expires_at=1, pending=wake))
    # A slot belongs to one repo, whatever its name starts with, and is keyed by the resolved path.
    add("near", "none", "launch", "", True, slot=False)
    fleet.own(f'{fleet.repo("near-by", *queued)}#{RUN}', "chat-dddd-4")
    (fleet.folder / "link").symlink_to(fleet.folder / "repos/linked")
    add("linked", "none +1 run", "keep", RUN_WHY, False, registered=fleet.folder / "link")
    # A session of the expected name still comes before any live chat.
    add("stood", "none +1 run", "exists", "tmux session stood-orch-cl is already there; inspect it", False)
    (fleet.folder / "sessions/stood-orch-cl").touch()

    printed = {line.split("\t")[0]: line for line in fleet.plan(*expected)}
    unowned = fleet.unowned()
    for name in picture:
        need((name in unowned) == picture[name], f"control: the fleet picture gives {name} the wrong owner")
    for name, line in expected.items():
        need(printed.get(name) == line, f"{name}: got {printed.get(name)!r}, expected {line!r}")

    need(fleet.plan("--replace", "queued", "queued", "flying") == [row("queued", "none +1 run", "launch"), expected["flying"]],
         "--replace does not start a chat for the one repo it names")
    done = fleet.spinup("--launch", "--watcher", "w", "queued", "mixed", "pair")
    need(done.returncode == 0 and fleet.lines("launches") == [f"tcl {fleet.folder}/repos/mixed"],
         f"--launch started {fleet.lines('launches')}, expected only the repo with unattended work")


def no_run_chat(new):
    """With no live run chat the plan is what it was, and no queue is read for it."""
    fleet = new()
    work = stage("01-a", RUN)
    fleet.repo("free", work)
    fleet.own(fleet.repo("busy", work), "0000aaaa-old", "codex")
    fleet.own(fleet.repo("late", work), closed=True)
    fleet.own(fleet.repo("stuck", work), expires_at=1, pending=dict(id="b", status="queued"))
    for name, fields in (("shut", dict(closed=True)), ("past", dict(expires_at=1))):
        fleet.own(f'{fleet.repo(name, work)}#{RUN}', **fields)
    fleet.repo("here", work)
    (fleet.folder / "sessions/here-orch-cl").touch()
    need(fleet.plan("free", "busy", "late", "stuck", "shut", "past", "here") == [
        row("free", "none", "launch"), row("busy", "live codex 0000aaaa", "keep", REPO_WHY),
        row("late", "lapsed claude chat-aaa", "launch"), row("stuck", "lapsed claude chat-aaa", "park", PARK_WHY),
        row("shut", "none", "launch"), row("past", "none", "launch"),
        row("here", "none", "exists", "tmux session here-orch-cl is already there; inspect it")], "a plan with no live run chat changed")
    need(not fleet.lines("yq"), "a plan with no live run chat read a queue")


HALF = CHAT + "\n ⏺ The brief quotes: "


class Launches:
    """Launch chats that show the given panes and read what the script says of each."""

    def __init__(self, fleet, panes):
        self.fleet = fleet
        for name, pane in panes.items():
            fleet.repo(name, stage("01-a", RUN), pane=pane)

    def launch(self, *names):
        done, said = self.fleet.spinup("--launch", "--watcher", "w", *names), {}
        for line in done.stdout.splitlines():
            fields = line.split("\t")
            if fields[0] in ("started", "waiting for trust"):
                said[fields[1]] = [fields[0], *fields[2:]]
        return done, said

    def reads(self):
        return [line for line in self.fleet.lines("tmux") if not line.startswith("has-session ")]

    def brief(self, name):
        found = sorted((self.fleet.home / "fleet/briefs").glob(f"*Z-{name}.md"))
        need(len(found) == 1, f"{name} has {len(found)} briefs, expected one")
        return f"brief {found[0]}"

    def all_wait(self, sessions, *others):
        done, said = self.launch(*sessions, *others)
        for name, session in sessions.items():
            name = name.split(":")[0]
            need(said.get(name) == ["waiting for trust", session, f"tmux attach -t {session}", self.brief(name)],
                 f"the {name} pane's trust prompt is reported as {said.get(name)}")
        need(len(said) == len(sessions) and done.returncode == 1, f"a launch with chats waiting for trust exited {done.returncode}, expected 1")
        need(sorted(self.reads()) == sorted(f"capture-pane -p -t ={session}:" for session in sessions.values()),
             f"beyond has-session the launch called tmux with {self.reads()}")
        return done

    def all_start(self, *names):
        done, said = self.launch(*names)
        for name in names:
            need(said.get(name) == ["started", f"{name}-orch-cl", self.brief(name)],
                 f"{name}, not known to be at a trust prompt, is reported as {said.get(name)}: {(done.stderr.strip().splitlines() or [''])[-1]}")
        need(done.returncode == 0 and not done.stderr, f"a launch with no chat waiting exited {done.returncode}")


def trust(new):
    """What a launch says about a Claude Code chat that has not got past its trust prompt."""
    fleet = new()
    # Half a prompt is a chat quoting it. A pane that is empty or cannot be read says nothing.
    calm = dict(chat=CHAT, answer=HALF + "Yes, I trust this folder", question=HALF + "a project you created or one you trust?",
                blank="", unread=CLAUDE)
    run = Launches(fleet, dict(calm, fresh=CLAUDE, narrow=NARROW.encode() + b"\xff\n", later=LATER, upper=CLAUDE.upper(),
                               lower=CLAUDE.lower(), odd=CLAUDE, gone=CLAUDE, standing=CLAUDE))
    (fleet.folder / "sessions/standing-orch-cl").touch()
    run.all_wait(dict(fresh="fresh-orch-cl"))
    run.all_start(*calm)
    done = run.all_wait(dict(narrow="narrow-orch-cl", later="later-orch-cl", upper="upper-orch-cl", lower="lower-orch-cl",
                             odd="odd-orch-cl-2"), "gone", "standing")
    need(done.stderr == "died\tgone\tgone-orch-cl exited after launch\n", "a chat that died is not reported as before")


def codex_prompt(new):
    """The same for Codex, from its program text. Correct this case if the screen differs."""
    calm = dict(title=HALF + "Trust this folder?", body=HALF + "Codex can read, edit, and run files here")
    run = Launches(new(), dict(calm, codex=CODEX, loud=CODEX.upper()))
    run.all_wait({"codex:codex": "codex-orch-cxa", "loud:codex": "loud-orch-cxa"})
    run.all_start(*calm)


def failed_read(new):
    """A pane that does not answer, or a tmux that has gone, leaves the row at started."""
    fleet = new()
    run = Launches(fleet, dict(slow=CLAUDE, vanish=CLAUDE))
    begun = time.monotonic()
    run.all_start("slow")
    need(time.monotonic() - begun < 25, "a pane that does not answer held the launch for 25 seconds")
    # Here no other tmux may be found once the stub removes itself.
    (fleet.bin / "python3").write_text(f'#!/bin/bash\nexec "{sys.executable}" "$@"\n')
    (fleet.bin / "python3").chmod(0o755)
    fleet.env["PATH"] = f"{fleet.bin}:/usr/bin:/bin"
    need(not shutil.which("tmux", path="/usr/bin:/bin"), "this case needs /usr/bin and /bin to hold no tmux")
    run.all_start("vanish")
    need(not (fleet.bin / "tmux").exists(), "control: the stub tmux was still there for the read")


def skill(new):
    text = (root / "skills/autometta-fleet-run/SKILL.md").read_text()

    def section(title):
        return text.split(f"\n## {title}\n", 1)[-1].split("\n## ", 1)[0]

    need("`+N run`" in section("Establish scope"), "the plan's columns do not explain `+N run`")
    rows = [line.split("|") for line in section("Read the plan").splitlines() if line.startswith("| `keep` |")]
    need(len(rows) == 1 and "run" in rows[0][2].split(), "the keep row does not say that a run's chat can attend the repo")
    need("`--replace NAME`" in rows[0][3], "the keep row lost --replace")
    rows = [line.split("|") for line in section("Read the plan").splitlines() if line.startswith("| `launch` |")]
    need(len(rows) == 1 and "run" in rows[0][2].split() and "No live owner and" not in rows[0][2],
         "the launch row does not say that a repo with a live run chat can still need one")
    watch = " ".join(section("Take the watch").split())
    need("one distinct responsive owner per named repo" not in watch and "every run with work" in watch,
         "Take the watch still asks for a single owner per repo")
    need("`waiting for trust`" in watch and "`exists`" in watch.split("`waiting for trust`", 1)[0] and "attach command" in watch.split("`waiting for trust`", 1)[1],
         "Take the watch does not say what to do with a chat still at its trust prompt")
    found = [part for part in section("Start the chats").split("\n\n") if "`waiting for trust`" in part]
    need(len(found) == 1 and "`started`" in found[0], "the outcomes of a launch do not include `waiting for trust`")
    for word in ("first launch", "operator", "attach"):
        need(word in found[0].split("`waiting for trust`", 1)[1], f"the text on `waiting for trust` does not mention {word!r}")


cases = {"run-chat": run_chat, "no-run-chat": no_run_chat, "trust": trust, "codex-prompt": codex_prompt, "failed-read": failed_read, "skill": skill}
if only and only not in cases:
    sys.exit(f"unknown case {only}; choose from {' '.join(cases)}")
for case, check in cases.items():
    if only and case != only:
        continue
    with tempfile.TemporaryDirectory() as folder:
        made = iter(range(100))
        check(lambda: Fleet(Path(folder).resolve() / str(next(made))))
    print(f"PASS {case}", flush=True)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 387-fleet-spinup-trust-and-run-chats\n'
