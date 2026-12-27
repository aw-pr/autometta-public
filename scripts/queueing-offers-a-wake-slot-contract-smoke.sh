#!/usr/bin/env bash
# Frozen contract for stage card 480. When a chat's card starts a new run,
# `add-stage.sh` prints the command that registers that chat for the run. It
# registers nobody itself. Offline.
#
# Usage: queueing-offers-a-wake-slot-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/480-queueing-offers-a-wake-slot.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import time

root = Path(sys.argv[1])
OFFER = "autometta wake enable "
CLAUDE, CODEX = {"CLAUDE_CODE_SESSION_ID": "chat-a"}, {"CODEX_THREAD_ID": "thread-b"}
CARD = """# Stage card

- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Dispatch:** serial

## Contract test

- **Test file:** None
"""


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def owner(family, session, **extra):
    now = time.time()
    return dict(dict(family=family, session=session, socket=None, pid=None, registered_at=now - 60,
                     expires_at=now + 3600, seen={}, pending=None, error=None, last_sent=0, closed=False), **extra)


class Subscriber:
    def __init__(self, work, chat=(), enabled=True, owners=()):
        """`owners` maps "" to the repo's own slot; None for `enabled` leaves the host without wake-up state."""
        self.repo, self.home = work / "a repo's copy", work / "controller"
        for path in (self.repo / "stage-cards", self.repo / "state", self.home / "escalations",
                     self.home / "wakeups", work / "home"):
            path.mkdir(parents=True)
        self.env = dict(PATH=f"{root / 'bin'}:{os.environ['PATH']}", HOME=str(work / "home"), TMPDIR=str(work),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(self.home / "escalations"), AUTOMETTA_NOTIFY="0",
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, **dict(chat))
        subprocess.run(["git", "init", "-q", "-b", "dev", str(self.repo)], env=self.env, check=True)
        self.yaml = self.repo / "state/state.yaml"
        self.yaml.write_text("version: 1\ncurrent_stage: null\nstages: []\n")
        self.wake = self.home / "wakeups/state.json"
        if enabled is not None:
            self.wake.write_text(json.dumps(dict(
                version=1, enabled=enabled, attempts=[], seen_actions={}, decisions={},
                owners={str(self.repo) + suffix: value for suffix, value in dict(owners).items()})))

    def add(self, stage="01-first", *before, given=None):
        """The offers printed. Queueing succeeds and leaves the wake-up state alone in every case."""
        card = self.repo / f"stage-cards/{stage}.md"
        card.write_text(CARD)
        was = self.wake.read_bytes() if self.wake.is_file() else None
        done = subprocess.run([str(root / "scripts/add-stage.sh"), *before, given or str(self.repo), str(card)], env=self.env,
                              cwd=self.repo.parent, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
        lines = self.lines = done.stderr.replace(str(self.repo), "REPO").replace(str(self.home), "HOME").splitlines()
        require(done.returncode == 0 and f"added: {stage}" in lines, f"not queued, exit {done.returncode}: {lines[-1:]}")
        require(OFFER not in done.stdout, "the offer is on stdout")
        require((self.wake.read_bytes() if self.wake.is_file() else None) == was, "add-stage changed the wake-up state")
        return [line[line.index(OFFER):] for line in done.stderr.splitlines() if OFFER in line]

    def run_id(self):
        return json.loads(subprocess.check_output(["yq", "-o=json", ".stages[-1].run_id", str(self.yaml)], env=self.env))

    def command(self, family, session):
        return ["autometta", "wake", "enable", family, "--session", session, "--repo", str(self.repo), "--run", self.run_id()]


def case_offer_works(work):
    """Another chat holds the repo. The printed command, run as it stands, adds a run slot beside it."""
    s = Subscriber(work, CLAUDE, owners={"": owner("codex", "someone-else")})
    before = json.loads(s.wake.read_text())["owners"]
    offers = s.add()
    require(len(offers) == 1, f"{len(offers)} offers, not one")
    require(shlex.split(offers[0]) == s.command("claude", "chat-a"), f"the command is {offers[0]}")
    done = subprocess.run(["bash", "-c", offers[0]], env=s.env, cwd=work, capture_output=True, text=True, timeout=120)
    require(done.returncode == 0, f"the printed command exited {done.returncode}: {done.stderr.splitlines()[-1:]}")
    after = json.loads(s.wake.read_text())["owners"]
    slot = after.pop(f"{s.repo}#{s.run_id()}", {})
    require((slot.get("family"), slot.get("session")) == ("claude", "chat-a"), f"the run slot is {slot}")
    require(after == before, "the live owner's registration changed")


def case_codex(work):
    s = Subscriber(work, CODEX)
    offers = s.add()
    require([shlex.split(line) for line in offers] == [s.command("codex", "thread-b")], f"the offers are {offers}")


def case_both_identities(work):
    """One agent's shell can carry the other's variable, so each is offered and the reader picks its own."""
    s = Subscriber(work, {**CLAUDE, **CODEX})
    offers = sorted(map(shlex.split, s.add()))
    require(offers == [s.command("claude", "chat-a"), s.command("codex", "thread-b")], f"the offers are {offers}")


def case_one_identity_registered(work):
    for index, (holder, left) in enumerate(((("claude", "chat-a"), ("codex", "thread-b")), (("codex", "thread-b"), ("claude", "chat-a")))):
        s = Subscriber(work / str(index), {**CLAUDE, **CODEX}, owners={"": owner(*holder)})
        offers = [shlex.split(line) for line in s.add()]
        require(offers == [s.command(*left)], f"{holder[0]} holds the repo's slot, and the offers are {offers}")


def case_path_given(work):
    """The slot is keyed by the resolved path, however the repository was named."""
    s = Subscriber(work / "relative", CLAUDE)
    offers = [shlex.split(line) for line in s.add(given=s.repo.name)]
    require(offers == [s.command("claude", "chat-a")], f"a relative path: the offers are {offers}")
    s = Subscriber(work / "link", CLAUDE, owners={"": owner("claude", "chat-a")})
    link = work / "link/alias"
    link.symlink_to(s.repo)
    offers = s.add(given=str(link))
    require(offers == [], f"a symlink to a repository this chat owns: {offers}")


def case_once_per_run(work):
    s = Subscriber(work, CLAUDE)
    require(len(s.add()) == 1, "the card that starts the run has no offer")
    first = s.run_id()
    require(s.add("02-second") == [], "a card that joins the run repeats the offer")
    require(s.run_id() == first, "fixture: the second card did not join the run")


def case_lapsed_owner(work):
    for label, extra in (("lapsed", dict(expires_at=time.time() - 60)), ("closed", dict(closed=True))):
        s = Subscriber(work / label, CLAUDE, owners={"": owner("claude", "chat-a", **extra)})
        require(len(s.add()) == 1, f"{label}: this chat's registration is no longer live, and no offer is made")


def case_quiet(work):
    for label, options in (
        ("wake-ups never enabled here", dict(chat=CLAUDE, enabled=None)),
        ("wake-ups disabled", dict(chat=CLAUDE, enabled=False)),
        ("wake-ups switched off in the environment", dict(chat={**CLAUDE, "AUTOMETTA_WAKEUPS": "0"})),
        ("no chat", dict()),
        ("this chat already owns the repo", dict(chat=CLAUDE, owners={"": owner("claude", "chat-a")})),
    ):
        offers = Subscriber(work / label.replace(" ", "-"), **options).add()
        require(offers == [], f"{label}: {offers}")
    s = Subscriber(work / "locked", CLAUDE)
    (s.repo / "state/.tick.lock").mkdir()
    (s.repo / "state/.tick.lock/pid").write_text(f"{os.getpid()}\n")
    require(s.add("01-first", "--locked") == [], "--locked: an offer goes to the controller's log")


def case_unreadable(work):
    """Nothing is printed beyond what a host without wake-ups prints."""
    plain = Subscriber(work / "plain", CLAUDE, enabled=None)
    plain.add()
    require("added: 01-first" in plain.lines, "fixture: the control printed nothing to compare")

    def silent(label, s):
        require(s.add() == [], f"{label}: an offer is made from state nobody can read")
        require(s.lines == plain.lines, f"{label}: stderr is {s.lines}, not {plain.lines}")

    for index, text in enumerate(("{", "[]", '{"version": 1, "enabled": true, "owners": []}')):
        s = Subscriber(work / str(index), CLAUDE)
        s.wake.write_text(text)
        silent(text, s)
    s = Subscriber(work / "directory", CLAUDE, enabled=None)
    s.wake.mkdir()
    silent("a directory in place of the file", s)
    bare = owner("claude", "chat-a")
    del bare["expires_at"]
    for label, broken in (("no expires_at", bare), ("expires_at is text", owner("claude", "chat-a", expires_at="soon")),
                          ("the record is not an object", "chat-a")):
        silent(f"the repo's slot: {label}", Subscriber(work / label.replace(" ", "-"), CLAUDE, owners={"": broken}))
    s = Subscriber(work / "elsewhere", CLAUDE, owners={"-other": "broken", "#run-1": bare})
    require(len(s.add()) == 1, "a broken record of another slot stopped the offer")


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
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 480-queueing-offers-a-wake-slot: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 480-queueing-offers-a-wake-slot\n'
