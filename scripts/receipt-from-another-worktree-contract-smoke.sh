#!/usr/bin/env bash
# Usage: receipt-from-another-worktree-contract-smoke.sh [case]
# Frozen contract for stage card 505. Queue insertion takes a card-test receipt
# from any worktree of the same repository. Offline: receipts are fixtures.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/505-receipt-from-another-worktree.md
python3 -IB - "$root" "${1:-}" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root, only = Path(sys.argv[1]), sys.argv[2]
EARLY, LATE = "2026-12-28T10:00:00Z", "2026-12-28T11:00:00Z"
CARD = """# Stage card {number}: fixture

## Metadata

- **Authored:** 2026-12-31
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Dispatch:** serial

## Contract test

- **Test file:** None
- **Assertions digest:** None
"""


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class World:
    """A subscriber with thirty committed cards, and a carding worktree beside it at the same commit."""

    def __init__(self, work):
        self.work, self.repo, self.lane = work, work / "subscriber", work / "a lane"
        self.count = 9
        home = work / "home"
        home.mkdir()
        (home / "empty.jsonl").touch()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(home), AUTOMETTA_HOME=str(home), PHAT_CONTROLLER_HOME=str(home),
                        PROPOSALS_LEDGER_PATH=str(home / "empty.jsonl"), TMPDIR=str(work), GIT_CONFIG_NOSYSTEM="1",
                        GIT_CONFIG_GLOBAL=os.devnull, AUTOMETTA_CLAUDE_LIVE_READ="0", AUTOMETTA_CODEX_LIVE_READ="0")
        (self.repo / "stage-cards").mkdir(parents=True)
        (self.repo / "state").mkdir()
        (self.repo / "state/state.yaml").write_text("current_stage: null\nstages: []\n")
        (self.repo / ".gitignore").write_text("state\n")
        for number in range(10, 40):
            (self.repo / f"stage-cards/{number}-card.md").write_text(CARD.format(number=number))
        self.git("init", "-q", "-b", "dev")
        self.git("add", "-A")
        self.git("commit", "-qm", "base")
        self.git("worktree", "add", "-q", str(self.lane), "-b", "cards")

    def git(self, *args, cwd=None):
        return subprocess.run(["git", "-c", "user.name=fixture", "-c", "user.email=fixture@local", *args], cwd=cwd or self.repo,
                              env=self.env, check=True, capture_output=True, text=True).stdout.strip()

    def receipt(self, where, statuses=("PASS",), at=EARLY, **changes):
        """What card-test leaves in WHERE for the next card."""
        stage = f"{self.count + 1}-card"
        card = self.repo / f"stage-cards/{stage}.md"
        body = dict(stage_id=stage, card=f"stage-cards/{stage}.md", card_sha256=hashlib.sha256(card.read_bytes()).hexdigest(),
                    base_commit=self.git("rev-parse", "HEAD"), checked_at=at, outputs={},
                    results=[dict(check=f"check-{n}", status=status, reason="fixture") for n, status in enumerate(statuses, 1)])
        body.update(changes)
        path = where / f"state/card-tests/{stage}.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(body))
        return path

    def queue(self, label, quiet):
        """Queue the next card: it is always added, with a warning unless a receipt stands."""
        self.count += 1
        stage = f"{self.count}-card"
        done = subprocess.run(["bash", str(root / "scripts/add-stage.sh"), str(self.repo), str(self.repo / f"stage-cards/{stage}.md")],
                              cwd=self.work, env=self.env, capture_output=True, text=True, timeout=120)
        said = done.stdout + done.stderr
        require(done.returncode == 0 and f"added: {stage}" in said, f"{label}: exit {done.returncode}: {said[-300:]}")
        require("Traceback" not in said, f"{label}: {said[-300:]}")
        require((f"WARN card-test: {stage} has no fresh passing receipt" in said) != quiet,
                f"{label}: {'warned' if quiet else 'did not warn'}")


def case_taken(w):
    """A passing receipt counts from a carding worktree, from the main one, and beside an outdated one here."""
    w.receipt(w.lane)
    w.queue("a receipt in a carding worktree", True)
    w.receipt(w.lane, ("PASS", "WARN", "GAP"))
    w.queue("PASS, WARN and GAP", True)
    w.receipt(w.repo, ("FAIL",), LATE, base_commit="0" * 40)
    w.receipt(w.lane)
    w.queue("a FAIL here at another commit", True)
    w.receipt(w.repo).write_text("{ not json")
    w.receipt(w.lane)
    w.queue("a damaged receipt here", True)
    main, w.repo = w.repo, w.lane
    (w.repo / "state").mkdir(exist_ok=True)
    (w.repo / "state/state.yaml").write_text("current_stage: null\nstages: []\n")
    w.receipt(main)
    w.queue("queued from a linked worktree, tested in the main one", True)


def case_every_rule_stays(w):
    """One rule broken at a time, in a carding worktree."""
    w.queue("no receipt anywhere", False)
    for label, changes in (("another commit", dict(base_commit="0" * 40)), ("other card bytes", dict(card_sha256="0" * 64)),
                           ("another stage", dict(stage_id="99-card")), ("another card path", dict(card="docs/x.md")),
                           ("no results", dict(results=[])), ("no time", dict(checked_at=None)),
                           ("a time that is no string", dict(checked_at=1)),
                           ("results of another type", dict(results=dict(check="check-1", status="PASS", reason="x"))),
                           ("a row of another type", dict(results=["PASS"])),
                           ("an unknown status", dict(results=[dict(check="check-1", status="SKIP", reason="x")])),
                           ("a reason of another type", dict(results=[dict(check="check-1", status="PASS", reason=None)])),
                           ("a row without a check", dict(results=[dict(status="PASS", reason="x")])),
                           ("a check of another type", dict(results=[dict(check=1, status="PASS", reason="x")])),
                           ("a row without a reason", dict(results=[dict(check="check-1", status="PASS")]))):
        w.receipt(w.lane, **changes)
        w.queue(label, False)
    w.receipt(w.lane, ("PASS", "FAIL"))
    w.queue("a FAIL row", False)
    w.receipt(w.lane)
    (w.repo / "note").write_text("x")
    w.git("add", "note")
    w.git("commit", "-qm", "HEAD moves")
    w.queue("HEAD has moved since", False)


def case_newest_decides(w):
    """Of the receipts for this commit and these bytes the newest one counts, wherever it is."""
    third = w.work / "third"
    w.git("worktree", "add", "-q", "--detach", str(third))
    for label, here, lane, last, quiet in (
            ("an older PASS here, a newer FAIL in a worktree", ("PASS", EARLY), ("FAIL", LATE), None, False),
            ("an older FAIL here, a newer PASS in a worktree", ("FAIL", EARLY), ("PASS", LATE), None, True),
            ("a newer FAIL here, an older PASS in a worktree", ("FAIL", LATE), ("PASS", EARLY), None, False),
            ("a newer PASS here, an older FAIL in a worktree", ("PASS", LATE), ("FAIL", EARLY), None, True),
            ("PASS and FAIL in the same second", ("PASS", LATE), ("FAIL", LATE), None, False),
            ("FAIL and PASS in the same second", ("FAIL", LATE), ("PASS", LATE), None, False),
            ("two worktrees, the newer FAIL", None, ("PASS", EARLY), ("FAIL", LATE), False),
            ("two worktrees, the newer PASS", None, ("FAIL", EARLY), ("PASS", LATE), True),
            ("a FAIL whose time cannot be read", ("PASS", LATE), ("FAIL", "yesterday"), None, False),
            ("a FAIL whose time is no string", ("PASS", LATE), ("FAIL", None), None, False),
            ("a PASS whose time cannot be read, beside a FAIL", ("FAIL", EARLY), ("PASS", "yesterday"), None, False),
            ("a PASS whose time cannot be read, alone", None, ("PASS", "yesterday"), None, True)):
        for where, entry in ((w.repo, here), (w.lane, lane), (third, last)):
            if entry:
                w.receipt(where, (entry[0],), entry[1])
        w.queue(label, quiet)
    w.receipt(w.repo, at=EARLY)
    w.receipt(w.lane, at=LATE, results=[])
    w.queue("a newer receipt with no results, an older PASS here", False)


def case_missing_worktrees(w):
    """A worktree that has gone, or whose receipt cannot be read, is passed over."""
    gone = w.work / "gone"
    w.git("worktree", "add", "-q", "--detach", str(gone))
    shutil.rmtree(gone)
    w.receipt(w.lane)
    w.queue("beside a deleted worktree", True)
    odd = w.work / "odd"
    w.git("worktree", "add", "-q", "--detach", str(odd))
    w.receipt(odd).write_bytes(b"\xff\xfe[")
    w.receipt(w.lane)
    w.queue("beside a damaged receipt", True)
    path = w.receipt(odd)
    path.unlink()
    path.mkdir()
    w.receipt(w.lane)
    w.queue("beside a receipt that is a folder", True)
    w.receipt(odd).write_text("[]")
    w.queue("a damaged receipt alone", False)
    # A Git that refuses to list worktrees leaves the repository's own receipt.
    shim = w.work / "bin"
    shim.mkdir()
    (shim / "git").write_text(f'#!/bin/bash\n[[ " $* " != *" worktree list "* ]] || exit 129\nexec {shutil.which("git")} "$@"\n')
    (shim / "git").chmod(0o755)
    w.env["PATH"] = f"{shim}:{w.env['PATH']}"
    w.receipt(w.repo)
    w.queue("no list of worktrees, a receipt here", True)
    w.receipt(w.lane)
    w.queue("no list of worktrees, a receipt in one", False)


def case_same_repository_only(w):
    """A clone at the same commit is another repository, and a caller's Git settings choose nothing."""
    clone = w.work / "clone"
    w.git("clone", "-q", str(w.repo), str(clone))
    w.receipt(clone)
    w.queue("a receipt in a clone", False)
    w.receipt(clone)
    w.env.update(GIT_DIR=str(clone / ".git"), GIT_WORK_TREE=str(clone))
    try:
        w.queue("a receipt in a clone that GIT_DIR names", False)
    finally:
        del w.env["GIT_DIR"], w.env["GIT_WORK_TREE"]


def case_reads_only(w):
    """Nothing is written outside the queue: not to the worktrees, their receipts or Git's own list."""
    gone = w.work / "gone"
    w.git("worktree", "add", "-q", "--detach", str(gone))
    shutil.rmtree(gone)
    receipt = w.receipt(w.lane)

    def seen():
        # Every file and folder with its content. A read may refresh the index, so that one is left out.
        found = {str(path): None if path.is_dir() else path.read_bytes() for tree in (w.lane, w.repo / ".git/worktrees")
                 for path in tree.rglob("*") if path.name != "index"}
        return found | {"receipt time": receipt.stat().st_mtime_ns, "copied here": (w.repo / "state/card-tests").exists()}

    before = seen()
    w.queue("a receipt in a carding worktree", True)
    after = seen()
    changed = sorted(name for name in before.keys() | after.keys() if name not in before or name not in after or before[name] != after[name])
    require(not changed, f"queueing changed {changed}")


def case_docs(w):
    """The setup guide says where a receipt may stand."""
    text = " ".join((root / "docs/setup.md").read_text().split())
    said = [s for s in text.replace(". ", ".\n").splitlines() if "receipt" in s]
    require(any("worktree" in s and "same repository" in s for s in said), "docs/setup.md does not say that a receipt may stand in another worktree")
    require(any("newest" in s for s in said), "docs/setup.md does not say that the newest receipt decides")
    require(any("clone" in s for s in said), "docs/setup.md does not say that a clone's receipt does not count")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run_case in cases.items():
    if only and only != name:
        continue
    with tempfile.TemporaryDirectory() as work:
        try:
            run_case(World(Path(work).resolve()))
            print("PASS", name)
        except (AssertionError, KeyError, OSError, ValueError, subprocess.SubprocessError) as error:
            failed = True
            print(f"FAIL: 505-receipt-from-another-worktree: {name}: {' '.join(str(error).split())[:500]}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 505-receipt-from-another-worktree\n'
