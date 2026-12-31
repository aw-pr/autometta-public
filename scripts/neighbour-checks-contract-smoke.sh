#!/usr/bin/env bash
# Frozen contract for stage card 427. Lint notes the Checks of the last five
# cards that landed on a claimed file when the card under lint never names
# them. It is a note: it never makes a finding or moves the exit status.
# Offline: every card and history is written to a temporary repository.
#
# Usage: neighbour-checks-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/427-neighbour-checks.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
KEY = "neighbour-checks"
ME = "90-example"
TOOL = "scripts/tool.sh"
GIT = ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false"]

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-23
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** {decisions}
{meta}

## Objective

Count fixtures.

## Inputs

- `scripts/tool.sh`

## Deliverables

Count the fixtures.

## Checks

{checks}

## Acceptance criteria

1. Verifier: the count is right.

## Contract test

- **Test file:** {test}

## Out of scope

{outside}

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
"""


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def git(*args):
    subprocess.run([*GIT, *args], check=True, capture_output=True)


def smoke(name):
    Path("scripts", name).write_text("true\n")
    return f"- green: bash scripts/{name}"


def land(stage, *rows, subject=None, path=TOOL):
    """One landing on `path`, with the card's own Checks rows."""
    if rows:
        Path(f"stage-cards/{stage}.md").write_text(f"# Stage card\n\n## Checks\n\n" + "\n".join(rows) + "\n\n## Budget\n")
    with open(path, "a") as handle:
        handle.write(f"# {stage}\n")
    git("add", "-A")
    git("commit", "-qm", subject or f"{stage}: a change")


def lint(*args, status=0, checks="- green: true", meta=f"- **Path claims:** {TOOL}", outside="Nothing.", decisions="none", test="None"):
    Path(f"stage-cards/{ME}.md").write_text(CARD.format(checks=checks, meta=meta, outside=outside, decisions=decisions, test=test))
    proc = subprocess.run([root / "scripts/card-lint.sh", *args, f"stage-cards/{ME}.md"], text=True, capture_output=True)
    expect(proc.returncode == status, f"lint exits {proc.returncode}, not {status}: {(proc.stdout + proc.stderr).strip()[-300:]}")
    return proc.stdout


def notes(**fields):
    plan = json.loads(lint("--strict", "--json", **fields))
    expect(plan["findings"] == [], f"a note became a finding: {plan['findings']}")
    return [message for key, message in plan["notes"] if key == KEY]


def one(label, present=(), absent=(), **fields):
    found = notes(**fields)
    expect(len(found) == 1, f"{label}: want 1 {KEY} note, got {found}")
    for term in present:
        expect(term in found[0], f"{label}: the note does not say {term}: {found[0]}")
    for term in absent:
        expect(term not in found[0], f"{label}: the note says {term}: {found[0]}")


def none(label, **fields):
    found = notes(**fields)
    expect(found == [], f"{label}: want no {KEY} note, got {found}")


def case_missed():
    """Card 393's shape: a neighbour's Check that the new card never names."""
    land("11-first", smoke("landing-smoke.sh"), smoke("known-smoke.sh"))
    land("12-second", "- red: bash scripts/landing-smoke.sh --quick", smoke("other-smoke.sh"))
    one("missed", [TOOL, "scripts/landing-smoke.sh", "11", "12", "scripts/other-smoke.sh", "Rehearse"], ["known-smoke.sh", "--quick"],
        checks="- green: bash scripts/known-smoke.sh")
    one("half named", ["scripts/other-smoke.sh"], ["landing-smoke.sh"],
        checks="- green: bash scripts/known-smoke.sh\n- green: bash scripts/landing-smoke.sh part")


def case_advice_only():
    """The note reaches a reader in both modes and never refuses the card."""
    land("11-first", smoke("landing-smoke.sh"))
    for args in (["--strict"], []):
        out = lint(*args).splitlines()
        expect(sum(f"NOTE stage-cards/{ME}.md: {KEY}: " in line for line in out) == 1, f"{args}: the note is not printed once: {out}")
        expect(out[-1] == f"card-lint: OK stage-cards/{ME}.md", f"{args}: the card is no longer OK: {out}")


def case_refused_card():
    """A card that lint refuses for another fault keeps that result, and gets the note."""
    fault = {"decisions": "Which file is it?", "status": 1}
    before = json.loads(lint("--strict", "--json", **fault))["findings"]
    expect(before, "the fixture has no fault")
    land("11-first", smoke("landing-smoke.sh"))
    plan = json.loads(lint("--strict", "--json", **fault))
    expect(plan["findings"] == before, f"the findings moved: {before} became {plan['findings']}")
    expect(sum(key == KEY for key, _ in plan["notes"]) == 1, f"no note beside the finding: {plan['notes']}")


def case_unreadable():
    """An unreadable neighbour keeps its place, adds nothing and hides no other."""
    land("10-sixth", smoke("sixth-smoke.sh"))
    for number in range(11, 15):
        land(f"{number}-near", smoke(f"near-{number}-smoke.sh"))
    land("15-broken", smoke("broken-smoke.sh"))
    Path("stage-cards/15-broken.md").write_bytes(b"\xff\xfe## Checks\n")
    one("unreadable", ["near-11-smoke.sh", "near-14-smoke.sh"], ["sixth-smoke.sh", "broken-smoke.sh"])


def case_git_fails():
    """No note when Git cannot list the landings, whatever it printed first."""
    land("11-first", smoke("landing-smoke.sh"))
    one("git answers", ["landing-smoke.sh"])
    real, path = subprocess.check_output(["which", "git"], text=True).strip(), os.environ["PATH"]
    Path("bin").mkdir()
    Path("bin/git").write_text(f'#!/bin/sh\nfor word do\n  if [ "$word" = log ]; then echo "11-first: a change"; exit 128; fi\ndone\nexec "{real}" "$@"\n')
    Path("bin/git").chmod(0o755)
    os.environ["PATH"] = f"{os.getcwd()}/bin:{path}"
    try:
        none("git fails")
    finally:
        os.environ["PATH"] = path


def case_own_test():
    """The card's own frozen test is not a changed file, whoever landed on it."""
    own = "scripts/own-contract-smoke.sh"
    mark = "# AUTOMETTA-CONTRACT-"
    Path(own).write_text(f"{mark}BEGIN card=stage-cards/{ME}.md\nfalse\n{mark}END\n")
    digest = subprocess.check_output(["bash", root / "scripts/check-contract-test-gate.sh", "print", own], text=True).strip()
    land("11-first", smoke("landing-smoke.sh"), path="scripts/other.sh")
    with open(own, "a") as handle:
        handle.write("true\n")
    git("add", "-A")
    git("commit", "-qm", "11-first: touches the test too")
    fields = {"checks": f"- red: bash {own}", "meta": f"- **Path claims:** scripts/other.sh, {own}",
              "test": f"`{own}`\n- **Assertions digest:** `{digest}`\n- **Oracle proof:** red on the base: false"}
    found = notes(**fields)
    expect(len(found) == 1 and "scripts/other.sh" in found[0] and own not in found[0], f"own test: {found}")


def case_window():
    """Five other cards, not five commits, and only commits that a card landed."""
    land("10-sixth", smoke("sixth-smoke.sh"))
    land("11-fifth", smoke("fifth-smoke.sh"))
    for number in range(12, 16):
        land(f"{number}-near", smoke(f"near-{number}-smoke.sh"))
    land("15-near")
    land(ME, "- green: true")
    land("15-near", subject="Tidy the tool by hand")
    land("99-no-card", subject="99-no-card: a landing whose card is not in the tree")
    land("16-named", smoke("named-smoke.sh"), subject="docs: mention 16-named: later")
    one("window", ["fifth-smoke.sh", "near-12-smoke.sh", "near-15-smoke.sh"], ["sixth-smoke.sh", "named-smoke.sh"])


def case_most_carried_first():
    """A test that several of the cards carry leads the list, with each card's number."""
    land("11-first", smoke("shared-smoke.sh"), smoke("early-smoke.sh"))
    land("12-second", smoke("late-smoke.sh"), "- green: bash scripts/shared-smoke.sh")
    found = notes()
    expect(len(found) == 1, f"order: want 1 {KEY} note, got {found}")
    at = [found[0].find(name) for name in ("shared-smoke.sh", "early-smoke.sh", "late-smoke.sh")]
    expect(0 <= at[0] < min(at[1:]), f"order: the shared test does not come first: {found[0]}")
    said = found[0][at[0]:min(at[1:])]
    expect("11" in said and "12" in said, f"order: the shared test does not name both cards: {found[0]}")


def case_scope_line():
    """A serial dependant claims its files on a Scope line."""
    land("11-first", smoke("landing-smoke.sh"))
    one("scope", ["landing-smoke.sh"], meta=f"- **Dispatch:** serial\n- **Depends on:** 11-first\n- **Scope:** {TOOL}")


def case_each_file():
    """One note for each file, each with its own neighbours."""
    Path("scripts/more.sh").write_text("true\n")
    land("11-first", smoke("landing-smoke.sh"))
    land("12-second", smoke("more-smoke.sh"), path="scripts/more.sh")
    found = notes(meta=f"- **Path claims:** {TOOL}, scripts/more.sh")
    expect(len(found) == 2 and TOOL in found[0] and "landing-smoke.sh" in found[0] and "more-smoke.sh" not in found[0]
           and "scripts/more.sh" in found[1] and "more-smoke.sh" in found[1], f"each file: {found}")


def case_row_forms():
    """A qualified row counts, and every test file in a command, quoted or wrapped. A Check that runs none is compared whole."""
    smoke("later-smoke.sh")
    land("11-first", "- red/green after 10-before: bash scripts/later-smoke.sh", "- green: make lint", "- green: make  types")
    one("rows", ["later-smoke.sh", "make lint"], ["types"], checks="- green: make types")
    smoke("quoted-smoke.sh")
    smoke("second-test.sh")
    smoke("third-test.sh")
    Path("scripts/smoke-data.json").write_text("{}")
    land("12-second", "- green: nice bash 'scripts/quoted-smoke.sh' && bash scripts/second-test.sh scripts/smoke-data.json; bash scripts/third-test.sh")
    one("many tests", ["scripts/quoted-smoke.sh", "scripts/third-test.sh"], ["second-test.sh", "smoke-data.json"],
        checks="- green: make types\n- green: make lint\n- green: bash scripts/later-smoke.sh\n- green: bash scripts/second-test.sh")


def case_silent():
    """Nothing to say: each of these is a good card, before and after."""
    none("no landings")
    land("11-first", smoke("landing-smoke.sh"), smoke("known-smoke.sh"))
    both = "- green: bash scripts/landing-smoke.sh\n- green: bash scripts/known-smoke.sh part"
    none("all carried", checks=both)
    none("left out with a reason", checks="- green: bash scripts/known-smoke.sh",
         outside="`landing-smoke.sh` takes an hour and passed in the rehearsal.")
    none("a directory", meta="- **Path claims:** scripts")
    none("a new file", meta="- **Path claims:** scripts/new.sh, scripts/tool.py")
    none("no claims", meta="- **Dispatch:** serial")
    os.unlink("scripts/landing-smoke.sh")
    none("a test that is gone", checks="- green: bash scripts/known-smoke.sh")


def case_plan_kept():
    """Card-test reads the plan, so its keys stay."""
    plan = json.loads(lint("--strict", "--json"))
    expect(list(plan) == ["checks", "seat_gaps", "worker", "verifier", "test_file", "inputs", "criterion_commands",
                          "requires_fields", "host_access", "findings", "notes"], f"the plan's keys moved: {list(plan)}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit("unknown case: " + unknown[0])
failed = False
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        os.chdir(tmp)
        os.environ.update(HOME=tmp, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
        for folder in ("scripts", "stage-cards"):
            Path(folder).mkdir()
        Path(TOOL).write_text("true\n")
        git("init", "-q", "-b", "dev")
        git("add", "-A")
        git("commit", "-qm", "base")
        try:
            cases[name]()
        except Failed as reason:
            print(f"FAIL: 427-neighbour-checks: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
        os.chdir("/")
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 427-neighbour-checks\n'
