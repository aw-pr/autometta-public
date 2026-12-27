#!/usr/bin/env bash
# Frozen contract for stage card 470. Strict lint refuses a card that tells the
# worker to commit, and the scope guidance leaves out the harness state link.
# Offline: every card and repository is temporary.
#
# Usage: worker-commit-and-state-link-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/470-worker-commit-and-state-link.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "470-worker-commit-and-state-link"
ME = "stage-cards/90-example.md"
DIFF = "git diff --name-only HEAD -- . ':(exclude)state'"
STATUS = "git status --short --untracked-files=all -- . ':(exclude)state'"

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-27
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** none
- **Dispatch:** serial

## Surfacing concern

{concern}

## Objective

Count fixtures.

## Deliverables

{deliverables}

## Constraints

{constraints}

## Checks

- green: true

## Acceptance criteria

{criteria}

## Contract test

- **Test file:** None

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes

## Dispatch envelope

{envelope}

## Family-specific notes

{notes}

{tail}
"""


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def lint(label, **fields):
    text = dict(concern="None.", deliverables="1. Count.", constraints="None.", envelope="Return the counts.",
                notes="None", tail="", criteria="1. Verifier: the count is right.")
    text.update(fields)
    Path(ME).write_text(CARD.format(**text))
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", ME], text=True, capture_output=True)
    expect(proc.stdout.strip(), f"{label}: card-lint printed no plan: {proc.stderr.strip()[-300:]}")
    plan = json.loads(proc.stdout)
    expect(plan["notes"] == [], f"{label}: unexpected notes {plan['notes']}")
    expect(proc.returncode == (1 if plan["findings"] else 0), f"{label}: exit {proc.returncode} with {plan['findings']}")
    return plan["findings"]


def told(label, heading, **fields):
    found = lint(label, **fields)
    expect([key for key, _ in found] == ["worker-commit"], f"{label}: expected one worker-commit finding, got {found}")
    expect(heading in found[0][1], f"{label}: the finding does not name the section {heading!r}: {found[0][1]}")


def quiet(label, **fields):
    found = lint(label, **fields)
    expect(found == [], f"{label}: expected no finding, got {found}")


# The words of emergence-lab cards 224 and 225.
REPORTED = "Missing evidence cannot earn PASS. Commit the code before the envelope. No push, release or publish by the worker."


def case_sections():
    """Each section that instructs the worker is read, and a card gets one finding."""
    told("reported form", "Dispatch envelope", envelope=REPORTED)
    told("notes", "Family-specific notes", notes=REPORTED)
    told("constraints", "Constraints", constraints="- Offline only.\n- Commit the code before the envelope.")
    told("re-brief", "Re-brief", tail="## Re-brief (attempt 2)\n\nCommit the fix on the run branch.")
    told("twice", "Constraints", constraints="Commit the code.", envelope=REPORTED)


def case_wordings():
    """Each row of the card's table of wordings that tell the worker to commit."""
    for label, text in [
        ("opens a sentence", "Run the Checks. Commit the code."),
        ("a wrapped line", "Run the Checks and commit\nthe result before the envelope."),
        ("only", "Commit only this one PNG."),
        ("a code span", "Commit `package.json` with the change."),
        ("a time", "Commit before you write the envelope."),
        ("alone", "Run the Checks; commit."),
        ("emphasis", "**Commit the code** before the envelope."),
        ("joined by and", "Run the Checks and commit the result."),
        ("joined by then", "Run the Checks, then commit your work."),
        ("joined by a comma", "Before the envelope, commit all four files."),
        ("the worker must", "The worker must commit the code."),
        ("the worker should then", "Afterwards the worker should then commit."),
        ("asks the worker to", "This card asks the worker to commit the evidence."),
        ("the worker commits", "The worker commits the code before the envelope."),
        ("run the command", "Run `git commit -am done` before the envelope."),
    ]:
        told(label, "Dispatch envelope", envelope=text)


def case_quiet():
    """The wordings and places the card's tables leave out."""
    for label, text in [
        ("do not", "Do not commit the code."),
        ("never", "Never stage, push or commit the code."),
        ("no", "No push and commit the worker's own."),
        ("must not", "The worker must not commit."),
        ("a wrapped negation", "The worker must never\ncommit the code."),
        ("negated asker", "Do not tell the worker to commit, stage or push."),
        ("nothing", "Commit nothing from them."),
        ("the orchestrator", "On PASS the orchestrator will stage and commit the code."),
        ("the tick", "The tick checks the envelope and commits the result."),
        ("by another seat", "Commit the evidence by the orchestrator after PASS."),
        ("a noun", "Return the changed paths, the base commit and the counts."),
        ("a hash", "Commit `50a58a77` corrected those lines."),
        ("a message", "Commit messages name the stage."),
        ("a quoted command", "The tick runs `git commit` on PASS."),
    ]:
        quiet(label, envelope=text)
    quiet("a fence", envelope="Example:\n\n```\nCommit the code.\n```")
    quiet("a comment", envelope="<!-- Commit the code. -->\n\nReturn the counts.")
    quiet("another section", concern=REPORTED, deliverables="1. Commit the diff as one child commit, in the new script.")


def section(path, start, end):
    text = (root / path).read_text()
    expect(text.count(start) == 1, f"{path}: {start!r} is not there once")
    body = text.split(start, 1)[1]
    expect(end in body, f"{path}: nothing follows {start!r}")
    return " ".join(body.split(end, 1)[0].split())


def case_guidance():
    """Both places that word a scope criterion give the two commands and say why."""
    for path, start, end in [
        ("templates/stage-card.md", "\n## Acceptance criteria\n", "<<numbered-list-of-acceptance-criteria>>"),
        ("skills/autometta-card-review/SKILL.md", "\n5. **Claims closure.**", "\n6. **Out of scope.**"),
    ]:
        text = section(path, start, end)
        for command in (DIFF, STATUS):
            expect(f"`{command}`" in text, f"{path}: the scope step does not give `{command}`")
        expect("`state` link" in text, f"{path}: the scope step does not name the `state` link")


def case_commands():
    """The two commands list the candidate alone in a run worktree, and lint accepts them."""
    Path("run").mkdir()
    git = ["git", "-C", "run"]
    subprocess.run([*git, "init", "-q"], check=True)
    Path("run/kept.txt").write_text("one\n")
    subprocess.run([*git, "add", "kept.txt"], check=True)
    subprocess.run([*git, "-c", "user.name=Fixture", "-c", "user.email=fixture@local", "commit", "-qm", "base"], check=True)
    Path("run/kept.txt").write_text("two\n")
    Path("run/new.txt").write_text("new\n")
    Path("run/state").symlink_to("../stage-cards")

    def lines(command):
        return subprocess.run(["bash", "-c", command], cwd="run", check=True, text=True, capture_output=True).stdout.splitlines()

    expect("?? state" in lines("git status --short --untracked-files=all"), "control: the unfiltered listing has no state link")
    expect(lines(DIFF) == ["kept.txt"], f"the diff lists {lines(DIFF)}")
    expect(lines(STATUS) == [" M kept.txt", "?? new.txt"], f"the status lists {lines(STATUS)}")
    quiet("a scope criterion", criteria=f"1. Verifier: `{DIFF}` and `{STATUS}` name exactly the deliverables.")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: {NAME}: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
with tempfile.TemporaryDirectory() as tmp:
    for key in [key for key in os.environ if key.startswith("GIT_")]:
        del os.environ[key]
    os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                      GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
    os.chdir(tmp)
    Path("stage-cards").mkdir()
    subprocess.run(["git", "init", "-q", "-b", "dev"], check=True)
    for name in wanted or cases:
        try:
            cases[name]()
        except Failed as reason:
            print(f"FAIL: {NAME}: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
    os.chdir("/")
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 470-worker-commit-and-state-link\n'
