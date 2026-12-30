#!/usr/bin/env bash
# Frozen contract for stage card 490. `add-stage.sh` offers a wake slot only
# from a state file that `wakeups.sh` would accept. Each file is also given to
# `wakeups.sh enable`, so the two cannot drift apart. Offline.
#
# Usage: wake-offer-needs-usable-state-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/490-wake-offer-needs-usable-state.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
OFFER = "autometta wake enable "
GONE = object()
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


class Host:
    """One repository and controller home. `change` edits a sound wake-up state; None leaves the host without one."""

    def __init__(self, work, change):
        self.repo, self.home = work / "repo", work / "controller"
        for path in (self.repo / "stage-cards", self.repo / "state", self.home / "escalations",
                     self.home / "wakeups", work / "home"):
            path.mkdir(parents=True)
        self.env = dict(PATH=f"{root / 'bin'}:{os.environ['PATH']}", HOME=str(work / "home"), TMPDIR=str(work),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(self.home / "escalations"), AUTOMETTA_NOTIFY="0",
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, CLAUDE_CODE_SESSION_ID="chat-a")
        subprocess.run(["git", "init", "-q", "-b", "dev", str(self.repo)], env=self.env, check=True)
        (self.repo / "state/state.yaml").write_text("version: 1\ncurrent_stage: null\nstages: []\n")
        self.wake = self.home / "wakeups/state.json"
        if change is not None:
            state = dict(version=1, enabled=True, owners={}, attempts=[], seen_actions={}, fleet_actions={}, decisions={})
            state.update(change)
            self.wake.write_text(json.dumps({key: value for key, value in state.items() if value is not GONE}))
        self.before = self.bytes()

    def bytes(self):
        return self.wake.read_bytes() if self.wake.exists() else None

    def add(self):
        """Queue one card. It succeeds, keeps stdout clean and leaves the wake-up state alone whatever the state is."""
        card = self.repo / "stage-cards/01-first.md"
        card.write_text(CARD)
        done = subprocess.run([str(root / "scripts/add-stage.sh"), str(self.repo), str(card)], env=self.env,
                              cwd=self.repo, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
        self.lines = done.stderr.replace(str(self.repo), "REPO").replace(str(self.home), "HOME").splitlines()
        require(done.returncode == 0 and "added: 01-first" in self.lines, f"not queued, exit {done.returncode}: {self.lines[-1:]}")
        require(OFFER not in done.stdout, "the offer is on stdout")
        require(self.bytes() == self.before, "add-stage changed the wake-up state")
        return [line[line.index(OFFER):] for line in done.stderr.splitlines() if OFFER in line]

    def enable(self):
        """The exit status of the command the offer names."""
        run = subprocess.check_output(["yq", "-r", ".stages[-1].run_id", str(self.repo / "state/state.yaml")],
                                      env=self.env, text=True).strip()
        self.command = ["autometta", "wake", "enable", "claude", "--session", "chat-a", "--repo", str(self.repo), "--run", run]
        return subprocess.run([str(root / "scripts/wakeups.sh"), *self.command[2:]], env=self.env, cwd=self.repo,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120).returncode


def refused(work, label, change):
    plain, host = Host(work / "plain", None), Host(work / "host", change)
    require(plain.add() == [], "fixture: a host without wake-ups made an offer")
    offers = host.add()
    require(host.enable() != 0 and host.bytes() == host.before, f"fixture: wakeups.sh accepts {label}")
    require(offers == [], f"{label}: wakeups.sh refuses this state, and add-stage offers {offers}")
    require(host.lines == plain.lines, f"{label}: stderr is {host.lines}, not {plain.lines}")


def case_version(work):
    for index, value in enumerate((2, GONE, "1", None)):
        refused(work / str(index), f"version {'missing' if value is GONE else repr(value)}", dict(version=value))


def case_attempts(work):
    for index, value in enumerate((GONE, {}, None)):
        refused(work / str(index), f"attempts {'missing' if value is GONE else repr(value)}", dict(attempts=value))


def case_seen_actions(work):
    for index, value in enumerate(([], None)):
        refused(work / str(index), f"seen_actions {value!r}", dict(seen_actions=value))


def case_fleet_actions(work):
    for index, value in enumerate(([], None)):
        refused(work / str(index), f"fleet_actions {value!r}", dict(fleet_actions=value))


def case_accepted(work):
    """What wakeups.sh accepts is still offered, so a stricter test than its own fails here."""
    for index, (label, change) in enumerate((
        ("a sound state", {}),
        ("no seen_actions", dict(seen_actions=GONE)),
        ("no fleet_actions", dict(fleet_actions=GONE)),
        ("no decisions", dict(decisions=GONE)),
        ("decisions of the wrong type", dict(decisions=[])),
        ("a key nobody knows", dict(later="x")),
    )):
        host = Host(work / str(index), change)
        offers = host.add()
        require(host.enable() == 0, f"fixture: wakeups.sh refuses {label}")
        require([shlex.split(line) for line in offers] == [host.command], f"{label}: the offers are {offers}")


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
        print(f"FAIL: 490-wake-offer-needs-usable-state: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 490-wake-offer-needs-usable-state\n'
