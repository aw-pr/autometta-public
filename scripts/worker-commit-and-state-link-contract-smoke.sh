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


def lint(*rows):
    """Lint one card per (label, fields) row and return each row's findings."""
    paths = []
    for number, (_, fields) in enumerate(rows, 100):
        text = dict(concern="None.", deliverables="1. Count.", constraints="None.", envelope="Return the counts.",
                    notes="None", tail="", criteria="1. Verifier: the count is right.")
        text.update(fields)
        paths.append(f"stage-cards/{number}-example.md")
        Path(paths[-1]).write_text(CARD.format(**text))
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", *paths], text=True, capture_output=True)
    plans = [json.loads(line) for line in proc.stdout.splitlines()]
    expect(len(plans) == len(rows), f"card-lint printed {len(plans)} plans, not {len(rows)}: {proc.stderr.strip()[-300:]}")
    for (label, _), plan in zip(rows, plans):
        expect(plan["notes"] == [], f"{label}: unexpected notes {plan['notes']}")
    expect(proc.returncode == int(any(plan["findings"] for plan in plans)), f"card-lint exits {proc.returncode}")
    return [(label, plan["findings"]) for (label, _), plan in zip(rows, plans)]


def told(*rows):
    """Each (label, section, fields) row earns the one finding, which names the section and says why."""
    for (label, heading, _), (_, found) in zip(rows, lint(*((label, fields) for label, _, fields in rows))):
        expect([key for key, _ in found] == ["worker-commit"], f"{label}: expected one worker-commit finding, got {found}")
        for term in (heading, "tick commits on PASS"):
            expect(term in found[0][1], f"{label}: the finding does not say {term!r}: {found[0][1]}")


def quiet(*rows):
    for label, found in lint(*rows):
        expect(found == [], f"{label}: expected no finding, got {found}")


def told_in_envelope(*texts):
    told(*((text, "Dispatch envelope", dict(envelope=text)) for text in texts))


def quiet_in_envelope(*texts):
    quiet(*((text, dict(envelope=text)) for text in texts))


# The words of emergence-lab cards 224 and 225.
REPORTED = "Missing evidence cannot earn PASS. Commit the code before the envelope. No push, release or publish by the worker."
# The card's closed word lists.
OBJECTS = "the your all both every each it them what only this these those any everything".split()
AFTER_OPENING = OBJECTS + "code changes work files before after on when once with as and then to atomically".split()
MODALS = "must should may can will to".split()
NEGATIONS = "no not never cannot without nor neither don't".split()
ACTORS = "orchestrator operator parent tick harness verifier fixer referee lead".split()


def case_sections():
    """Each section that instructs the worker is read, and a card gets one finding."""
    told(("reported form", "Dispatch envelope", dict(envelope=REPORTED)),
         ("notes", "Family-specific notes", dict(notes=REPORTED)),
         ("constraints", "Constraints", dict(constraints="- Offline only.\n- Commit the code before the envelope.")),
         ("re-brief", "Re-brief", dict(tail="## Re-brief (attempt 2)\n\nCommit the fix on the run branch.")),
         ("twice", "Constraints", dict(constraints="Commit the code.", envelope=REPORTED)))


def case_opening():
    """Row 1: "Commit" opens the sentence."""
    told_in_envelope(*(f"Run the Checks. Commit {word} result." for word in AFTER_OPENING))
    told_in_envelope("Commit `package.json` with the change.", "Run the Checks; commit.", "Commit", "Commit!", "Run it; commit; stop.",
                     "Run it: commit the code.", "Is it green? Commit the code.", "COMMIT THE CODE.", "**Commit the code** first.",
                     "- Commit the code.", "1. Commit the code.", "Then commit the code.", "Please commit the code.")


def case_joined():
    """Row 2: "commit" is joined to what comes before it."""
    told_in_envelope(*(f"Run the Checks and commit {word} result." for word in OBJECTS))
    told_in_envelope("Before the envelope, commit the code.", "Stage or commit the code.", "Run the Checks, then commit the code.",
                     "Run the Checks AND COMMIT THE CODE.", "Run the Checks and commit\nthe result before the envelope.")


def case_worker():
    """Rows 3 to 5: the worker commits, or runs the command."""
    told_in_envelope(*(f"This time the worker {word} commit after the Checks." for word in MODALS))
    told_in_envelope("The worker must then commit.", "The worker should also commit.", "Workers must commit here.",
                     "The worker commits the code before the envelope.",
                     "Run `git commit -am done` before the envelope.", "Then run `git commit`.", "Please run `git commit`.")


def case_exceptions_are_narrow():
    """A negation or an actor excuses only the commit that it covers."""
    told_in_envelope("Commit the code, not the logs.", "Commit the code before the verifier starts.", "Do not push. Commit the code.")


def case_negations():
    """A negation before "commit" in the sentence."""
    quiet_in_envelope(*(f"Here the worker {word} push and commit the code." for word in NEGATIONS))
    quiet_in_envelope("The worker must not commit.", "Do not tell the worker to commit, stage or push.", "The worker must never\ncommit the code.",
                      "Never run it, and never commit the code.", "NOT now, and commit the code.")


def case_actors():
    """Another actor commits."""
    quiet_in_envelope(*(f"On PASS the {word} will stage and commit the code." for word in ACTORS))
    quiet_in_envelope(*(f"On PASS the {word}s stage and commit the code." for word in ACTORS))
    quiet_in_envelope(*(f"Commit the evidence {link} the {word} after PASS." for word in ACTORS for link in ("by", "through")))


def case_other_words():
    """Nouns, words outside the lists, and text that is not read."""
    quiet_in_envelope("Commit nothing from them.", "Commit messages name the stage.", "Commit `50a58a77` corrected those lines.",
                      "Commit evidence is kept.", "Return the paths and commit hash.", "Return the changed paths, the base commit and the counts.",
                      "A worker commit lands too early.", "If the worker commits early, stop.", "It runs `git commit` on PASS.",
                      "Example:\n\n```\nCommit the code.\n```", "<!-- Commit the code. -->\n\nReturn the counts.")
    quiet(("another section", dict(concern=REPORTED, deliverables="1. Commit the diff as one child commit, in the new script.")))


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
        for term in ("`state` link", "everything under `state/`"):
            expect(term in text, f"{path}: the scope step does not say {term}")


def case_commands():
    """The two commands list the candidate alone beside a `state` link, and lint accepts them."""
    Path("checkout").mkdir()
    git = ["git", "-C", "checkout"]
    subprocess.run([*git, "init", "-q"], check=True)
    Path("checkout/kept.txt").write_text("one\n")
    subprocess.run([*git, "add", "kept.txt"], check=True)
    subprocess.run([*git, "-c", "user.name=Fixture", "-c", "user.email=fixture@local", "commit", "-qm", "base"], check=True)
    Path("checkout/kept.txt").write_text("two\n")
    Path("checkout/new.txt").write_text("new\n")
    Path("checkout/state").symlink_to("../stage-cards")

    def lines(command):
        return subprocess.run(["bash", "-c", command], cwd="checkout", check=True, text=True, capture_output=True).stdout.splitlines()

    expect("?? state" in lines("git status --short --untracked-files=all"), "control: the unfiltered listing has no state link")
    expect(lines(DIFF) == ["kept.txt"], f"the diff lists {lines(DIFF)}")
    expect(lines(STATUS) == [" M kept.txt", "?? new.txt"], f"the status lists {lines(STATUS)}")
    quiet(("a scope criterion", dict(criteria=f"1. Verifier: `{DIFF}` and `{STATUS}` name exactly the deliverables.")))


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
