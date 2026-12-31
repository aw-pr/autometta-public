#!/usr/bin/env bash
# Frozen contract for stage card 507. Strict lint refuses a card whose evidence
# says that an amended contract or the unit suite was not run, and the guidance
# holds admission until each has run on the merged stand-ins.
#
# Usage: amended-contracts-must-have-run-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/507-amended-contracts-must-have-run.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-31
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** none
- **Dispatch:** serial

## Surfacing concern

{surfacing}

## Objective

Count fixtures.

## Deliverables

1. Count.

## Amended frozen contracts

{amended}

## Constraints

{constraints}

## Checks

- green: true

## Acceptance criteria

1. Verifier: the count is right.

## Contract test

- **Test file:** None
{contract}

## Review evidence

{review}

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes

## Dispatch envelope

Return the counts.

## Family-specific notes

None

## Re-brief

{rebrief}

## Recovery log

{recovery}
"""
SECTIONS = ("surfacing", "amended", "constraints", "contract", "review", "rebrief", "recovery")
# The note on cat-herdr card 97 that cost an attempt, word for word.
REAL = ("Cards 89 to 96 exist only as cards, so the patch was made on their drafts, with card 93's own patch applied first, "
        "and the amended 91 and 93 were compiled and not run. Before dispatch the orchestrator runs card-test and "
        "`git apply --check contracts/fixtures/97-amendments.patch` on the landed base.")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Repo:
    def __init__(self, work):
        self.repo = Path(work) / "subject"
        (self.repo / "stage-cards").mkdir(parents=True)
        self.env = dict(PATH=os.environ["PATH"], HOME=str(work), AUTOMETTA_HOME=str(Path(work) / "controller"), TMPDIR=str(work))
        subprocess.run(["git", "init", "-q", str(self.repo)], env=self.env, check=True, capture_output=True, timeout=30)
        self.count = 100

    def card(self, **fields):
        self.count += 1
        path = self.repo / f"stage-cards/{self.count}-example.md"
        path.write_text(CARD.format(**{**dict.fromkeys(SECTIONS, "None."), "contract": "", **fields}))
        return path

    def lint(self, *flags_and_card):
        return subprocess.run(["bash", str(root / "scripts/card-lint.sh"), *map(str, flags_and_card)], cwd=self.repo, env=self.env,
                              text=True, stdin=subprocess.DEVNULL, capture_output=True, timeout=60)

    def findings(self, **fields):
        done = self.lint("--json", self.card(**fields))
        try:
            return [kind for kind, _ in json.loads(done.stdout)["findings"]]
        except (ValueError, KeyError):
            raise AssertionError(f"card-lint printed no findings: {done.stderr.strip()[-200:]}")


def refuses(work):
    """Each of these says that an amended contract or the unit suite has not run."""
    repo = Repo(work)
    require(repo.findings() == [], f"fixture: the plain card has findings: {repo.findings()}")
    for section, text in (
            ("review", REAL),
            ("contract", "- **Oracle proof:** Red on the base. The amended contract has not yet been run against the merged stand-ins."),
            ("contract", "- **Residual risk:** The amended `scripts/one-smoke.sh` was not run."),
            ("contract", "- **Preparation receipt:** Every Check passes; the unit suite was never run."),
            ("review", "The unit tests were not run, because the host was busy."),
            ("review", "The two amended frozen tests\nwere not run for lack of time."),
            ("review", "The amended cases were not run on a stand-in."),
            ("review", "The amended 91, 92 and `scripts/one-smoke.sh` were not run."),
            ("amended", "- Contract 93, re-frozen. The amended 93 was compiled and not run before dispatch.")):
        found = repo.findings(**{section: text})
        require(found == ["unrun-amendment"], f"{text[:90]!r} in {section}: findings {found}, not one unrun-amendment")


def every_word(work):
    """Each word the card's table lists does its part, in the middle of a paragraph as well as alone."""
    repo = Repo(work)

    def judge(expected, clauses):
        for clause in clauses:
            found = repo.findings(review=f"Read on the host. {clause} Usage is with the parent.")
            require(found == expected, f"{clause!r}: findings {found}, not {expected}")

    subjects = ["amended " + noun for noun in ("contract", "tests", "smoke", "cases", "assertion", "oracles", "93", "101a", "`one-smoke.sh`")]
    subjects += ["AMENDED frozen contract", "unit suite", "unit test suite", "unit tests"]
    judge(["unrun-amendment"], [f"The {subject} was not run." for subject in subjects])
    judge(["unrun-amendment"], [f"The amended contract was {admission}." for admission in (
        "not yet run", "not been run", "never run", "Not run", "not run yet", "not run because it is slow", "not run for time", "not run before queueing",
        "not run together with it", "not run on the merged stand-ins", "not run against a stand-in")])
    judge([], [f"The amended contract was not run {place}." for place in ("on the base", "in the sandbox", "from this seat", "twice", "under load")])
    judge([], [f"The amended contract passes{split} live smoke was not run." for split in (
        ", the", "; the", ": the", " but the", " while the", " though the", " although the", " whereas the",
        " and the", " and its", " and no", " and every", " and all", " and other")])
    require(repo.findings(review="The amended contract was not run. The unit suite was not run.") == ["unrun-amendment"] * 2,
            "two clauses in one paragraph do not give two findings")


def strict_only(work):
    repo = Repo(work)
    plain, bad = repo.card(), repo.card(review=REAL)
    done = repo.lint("--strict", plain)
    require(done.returncode == 0, f"fixture: the plain card fails strict lint: {done.stdout[-200:]}{done.stderr[-200:]}")
    done = repo.lint("--strict", bad)
    said = done.stdout + done.stderr
    require(done.returncode == 1 and "unrun-amendment" in said, f"strict lint exits {done.returncode} on the real note")
    line = next(line for line in said.splitlines() if "unrun-amendment" in line)
    require("the amended 91 and 93 were compiled and not run" in line, f"the finding does not quote the words it read: {line}")
    require("stand-in" in line and "coverage exception" in line, f"the finding does not say what would settle it: {line}")


def accepts(work):
    """Honest notes, most of them from landed cards."""
    repo = Repo(work)
    for section, text in (
            ("contract", "- **Oracle proof:** The amended `scripts/one-smoke.sh` was not run on the base, since the card's own case covers it."),
            ("contract", "- **Neighbours left out:** The others were not run on the base, since none failed."),
            ("contract", "- **Residual risk:** `sdk-cache-smoke.sh` needs a live API key and was not run."),
            ("review", "The amended 93 has run on the merged stand-ins and passes."),
            ("review", "The unit suite was not run in the Codex sandbox; on the host all 778 tests pass."),
            ("review", "The amended contracts pass, and the other neighbours were not run."),
            ("review", "The amended contract passes but the live smoke was not run."),
            ("review", "The unit suite passes; `scripts/one-smoke.sh` was not run."),
            ("review", "The amended wording was not run."),
            ("review", "The amended 93 was not run against the stand-in, under the operator's coverage exception of 30 December 2026."),
            ("review", 'A note such as "the amended 93 was not run, for want of time" is refused.'),
            ("review", "A note such as `the unit suite was not run` is refused."),
            ("review", "<!-- The amended 93 was not run. -->"),
            ("review", "```\nThe amended 93 was not run.\n```"),
            ("surfacing", REAL), ("constraints", REAL), ("rebrief", REAL),
            ("recovery", "- Attempt 1 failed: the amended 93 had been compiled and not run before dispatch.")):
        found = repo.findings(**{section: text})
        require(found == [], f"{text[:90]!r} in {section}: findings {found}, not none")


def passage(path, heading, start):
    text = (root / path).read_text()
    match = re.search(rf"^{re.escape(heading)}\n(.*?)(?=^#{{1,{len(heading.split()[0])}}} |\Z)", text, re.M | re.S)
    require(match, f"{path}: the heading {heading!r} is gone")
    blocks = [" ".join(block.split()) for block in re.split(r"\n\s*\n", match[1])]
    found = [block for block in blocks if re.search(start, block, re.I)]
    require(found, f"{path}, {heading}: no paragraph names the amended contracts and the unit suite together")
    return " ".join(found)


def guidance(work):
    both = r"^(?=.*\bamend)(?=.*\bunit suite\b)"
    for path, heading in (("skills/autometta-run-design/SKILL.md", "## 1. Decompose into cards"),
                          ("skills/autometta-card-review/SKILL.md", "### Regression rehearsal")):
        text = passage(path, heading, both)
        for what, pattern in (("the merged stand-ins", r"\bmerged stand-ins?\b"), ("that admission waits", r"\badmi(?:t|ssion)\b"),
                              ("that compiling is not a run", r"\bcompil(?:e|ed|ing)\b")):
            require(re.search(pattern, text, re.I), f"{path}, {heading}: the rule does not mention {what}")
    require("unrun-amendment" in (root / "skills/autometta-card-review/SKILL.md").read_text(), "card-review does not name the lint finding")


cases = [refuses, every_word, strict_only, accepts, guidance]
chosen = sys.argv[2:] or [case.__name__ for case in cases]
if set(chosen) - {case.__name__ for case in cases}:
    sys.exit(f"FAIL: 507-amended-contracts-must-have-run: unknown case in {chosen}")
failed = False
for case in cases:
    if case.__name__ not in chosen:
        continue
    with tempfile.TemporaryDirectory() as work:
        try:
            case(os.path.realpath(work))
            print(f"PASS {case.__name__}")
        except (AssertionError, OSError, StopIteration, subprocess.SubprocessError) as problem:
            failed = True
            print(f"FAIL: 507-amended-contracts-must-have-run: {case.__name__}: {problem}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 507 amended contracts must have run\n'
