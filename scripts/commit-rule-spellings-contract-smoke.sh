#!/usr/bin/env bash
# Frozen contract for stage card 489: three spellings that strict lint's
# worker-commit rule (card 470) read wrongly. Offline: every card is temporary.
#
# Usage: commit-rule-spellings-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/489-commit-rule-spellings.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "489-commit-rule-spellings"

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-28
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** none
- **Dispatch:** serial

## Objective

Count fixtures.

## Deliverables

1. Count.

## Constraints

None.

## Checks

- green: true

## Acceptance criteria

1. Verifier: the count is right.

## Contract test

- **Test file:** None

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes

## Dispatch envelope

{envelope}

## Family-specific notes

None
"""

ACTORS = "orchestrator operator parent tick harness verifier fixer referee lead".split()
# The words that may follow "git commit" when it has no backticks: those that may follow an opening "Commit".
AFTER = ("the your all both every each it them what only this these those any everything code changes work files "
         "before after on when once with as and then to atomically").split()


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def lint(paths):
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", *paths], text=True, capture_output=True)
    plans = [json.loads(line) for line in proc.stdout.splitlines()]
    expect(len(plans) == len(paths), f"card-lint printed {len(plans)} plans, not {len(paths)}: {proc.stderr.strip()[-300:]}")
    return [plan["findings"] for plan in plans]


def envelopes(texts):
    paths = []
    for number, text in enumerate(texts, 100):
        paths.append(f"stage-cards/{number}-example.md")
        Path(paths[-1]).write_text(CARD.format(envelope=text))
    return zip(texts, lint(paths))


def told(*texts):
    for text, found in envelopes(texts):
        expect([key for key, _ in found] == ["worker-commit"], f"{text!r}: expected one worker-commit finding, got {found}")
        expect("Dispatch envelope" in found[0][1], f"{text!r}: the finding does not name the section: {found[0][1]}")


def quiet(*texts):
    for text, found in envelopes(texts):
        expect(found == [], f"{text!r}: expected no finding, got {found}")


def case_heading_told():
    """A heading of any level ends the paragraph before it and is no part of the one after it."""
    told("### Notes\nCommit the code.",
         *(f"{'#' * level} Worker\nCommit the code before the envelope." for level in (3, 4, 5, 6)),
         "Return the counts\n### Worker\nCommit the code.",
         "On PASS the tick lands the stage\n### Worker\nStage it and commit the code.",
         "### The tick\nStage it and commit the code.",
         "###\nCommit the code.")


def case_heading_read_as_before():
    """The heading's own text is still read, and text under a blank line still is."""
    told("### Run the Checks and commit the result", "### Notes\n\nCommit the code.")


def case_heading_quiet():
    """What a heading separates is not joined up. One or two # still open another section, and seven are no heading."""
    quiet("### Notes\nReturn the counts.", "### Commit\nThe tick does it.", "### Notes\nDo not commit the code.",
          "On PASS the tick will stage\n#470 and commit the code.",
          "# Worker\nCommit the code.", "## Worker\nCommit the code.", "####### Worker\nCommit the code.")


def case_actor_in_code():
    """A code span that is a listed actor and nothing else names that actor."""
    quiet("On PASS the `tick` will stage and commit the code.",
          *(f"On PASS the `{word}{plural}` will stage and commit the code." for word in ACTORS for plural in ("", "s")),
          *(f"Commit the evidence {link} the `{word}` after PASS." for word in ACTORS for link in ("by", "through")),
          "On PASS the ``tick`` will stage and commit the code.", "On PASS the `Tick` will stage and commit the code.")


def case_other_code():
    """Any other code span is not an actor, and an actor excuses only the commit it covers."""
    told("Run `scripts/tick.sh` and commit the result.", "Run `autometta tick` and commit the result.",
         "Read `tick-loop.md`, then commit the code.", "Fill in `not` and commit the code.",
         "Commit the code before the `verifier` starts.", "The `tick` lands it. Commit the code.")


def case_command_without_backticks():
    """"Run" and a git commit command open the sentence, with no backticks."""
    told("Run git commit -am done.", "Run git commit.", "Run git commit", "Then run git commit --all.", "Please run git commit.",
         "Run the Checks; run git commit -am done.", "RUN GIT COMMIT.", "- Run git commit, then stop.",
         *(f"Run git commit {word} the Checks." for word in AFTER))


def case_command_quiet():
    """The same words as a noun, another command, an exception, or not at the start."""
    quiet("Run git commit messages through the reader.", "Run git commit-tree in the fixture.", "Run git committer checks.",
          "Do not run git commit.", "The worker must never run git commit.", "On PASS the tick will run git commit.",
          "It runs git commit on PASS.", "Run git commit through the tick.", "Run git status before the envelope.")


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
printf 'PASS: 489-commit-rule-spellings\n'
