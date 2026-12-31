#!/usr/bin/env bash
# Frozen contract for stage card 453. Strict lint reads a placeholder that holds
# a space, two redirections and a quoted comment marker for what they are, and
# a plain command named on the card leaves the neighbour-checks note.
# Offline: every card and history is written to a temporary repository.
#
# Usage: lint-reader-follow-ups-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/453-lint-reader-follow-ups.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
ME = "stage-cards/90-example.md"
TOOL = "scripts/tool.sh"
GONE = "- src/gone.tsx"
MISSING = [["inputs", "add the input 'src/gone.tsx' under the repository root or correct its path"]]
GIT = ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", "-c", "core.hooksPath=/dev/null",
       "-c", "commit.gpgsign=false"]

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-23
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** none
{meta}

## Objective

Count fixtures.

## Inputs

{inputs}

## Deliverables

{deliverables}

## Checks

{checks}

## Acceptance criteria

{criteria}

## Contract test

- **Test file:** None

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


def lint(meta="- **Dispatch:** serial", inputs="- `src/present.txt`", deliverables="1. `src/present.txt`: count.",
         checks="- green: true", criteria="1. Verifier: the count is right.", outside="Nothing."):
    Path(ME).write_text(CARD.format(meta=meta, inputs=inputs, deliverables=deliverables, checks=checks,
                                    criteria=criteria, outside=outside))
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", ME], text=True, capture_output=True)
    expect(proc.stdout.strip(), f"card-lint printed no plan: {proc.stderr.strip()[-300:]}")
    plan = json.loads(proc.stdout)
    expect(proc.returncode == (1 if plan["findings"] else 0), f"exit {proc.returncode} with {plan['findings']}")
    return plan


def reports(label, want, **fields):
    """The findings are exactly these, there is no note, and the whole card was read."""
    plan = lint(**fields)
    found = plan["findings"]
    if want and isinstance(want[0], str):
        found = [key for key, _ in found]
    expect(found == want and plan["notes"] == [], f"{label}: expected {want}, got {plan['findings'] + plan['notes']}")
    expect(plan["checks"] == [["green", "true"]], f"{label}: the Checks row was not read: {plan['checks']}")


def scope(label, want, command):
    reports(label, want, criteria=f"1. Verifier: `{command}` lists only claimed paths.")


def index(label, want, command):
    reports(label, want, deliverables=f"1. Run `{command}`.")


def case_spaced_placeholder():
    """Card 375's criterion 1, with the placeholder its frozen test never tried."""
    scope("two revisions", ["scope-base"], "git diff --name-only <dispatch base> HEAD")
    scope("range", ["scope-base"], "git diff --name-only <dispatch base>..HEAD")
    scope("three words", ["scope-base"], "git diff --name-only <the dispatch base> HEAD")
    reports("with a tree reading", [], criteria="1. Verifier: `git diff --name-only <dispatch base> HEAD` and `git status --short`.")


def case_command_in_inputs():
    """Card 375's criterion 3: words inside a code span are not a bare path."""
    reports("reported item", [], inputs="- `scripts/proposals.sh show P-20261218-1b76`")
    reports("words after a present path", [], inputs="- `src/present.txt add` and its options.")
    reports("a later item is still read", MISSING, inputs=f"- `scripts/proposals.sh show P-20261218-1b76`\n{GONE}")


def case_space_before_close():
    """A space before the closing bracket does not split a placeholder."""
    for after in (" HEAD", "..HEAD", "...HEAD", ".."):
        scope(f"then '{after}'", ["scope-base"], f"git diff --name-only <dispatch base >{after}")
    reports("with a tree reading", [], criteria="1. Verifier: `git diff --name-only <dispatch base > HEAD` and `git status --short`.")
    scope("one word", ["scope-base"], "git diff --name-only <base > HEAD")
    reports("at the end", ["scope-base"], criteria="1. Verifier: `git diff --name-only $base HEAD` and "
            "`git diff $base <run tip >` cover only claimed paths.")


def case_two_redirections():
    """An input and an output redirection hide nothing that stands between them."""
    for label, command in [
        ("operator between", "sort <names; git rm src/a.txt>out.log"),
        ("pipe between", "sort <names | xargs git rm>out.log"),
        ("and between", "sort <names && git rm src/a.txt>out.log"),
        ("bracket between", "(xargs <names git rm) > out.log"),
        ("all at once", "sort <names.txt | xargs git rm 2>errors.txt"),
        ("file descriptor", "xargs <names git rm 2>errors.txt"),
        ("file descriptor, spaced", "xargs <names git rm 2> errors.txt"),
        ("an option between", "xargs <names -n1 git rm>out.log"),
        ("a file name first", "xargs <names.txt git rm>out.log"),
        ("a path first", "xargs <lists/names git rm>out.log"),
        ("a variable first", "xargs <$names git rm>out.log"),
        ("a quoted name first", 'xargs <"$names" git rm>out.log'),
        ("text after a spaced bracket", "xargs <names git rm >out.log"),
        ("a parent path after it", "xargs <names git rm >../out.log"),
        ("a file name first, both spaced", "xargs <names.txt git rm > out.log"),
    ]:
        index(label, ["index-step"], command)
    reports("a tree reading between", [], criteria="1. Verifier: `git diff --name-only $base HEAD` is right, "
            "with `wc -l <names.txt; git status --short 2>errors.txt`.")
    index("a placeholder after a redirection", ["index-step"], "sort <names.txt 2>errors.txt; git rm <the old file>")


def case_quoted_marker():
    """A comment marker in code opens no comment, so the rest of the card is read."""
    for label, text in [
        ("opening marker", "- The marker `<!--` opens a comment."),
        ("whole comment", "- The form `<!-- note -->` is a comment."),
        ("both markers apart", "- The marker `<!--` opens it.\n- The marker `-->` closes it."),
        ("double backticks", "- The marker ``<!-- ` `` opens it."),
        ("second span", "- `src/present.txt` holds `<!--` once."),
        ("fence", "```html\n<!--\n```"),
        ("tilde fence", "~~~\n<!-- a note\n~~~"),
    ]:
        reports(f"Inputs, {label}", MISSING, inputs=f"{text}\n{GONE}")
        reports(f"Inputs, {label}, good card", [], inputs=f"{text}\n- src/present.txt")
        reports(f"Deliverables, {label}", ["index-step"], deliverables=f"{text}\n- Run `git mv src/a.txt src/b.txt`.")
        item = text if "\n" not in text else "\n".join("   " + line for line in text.splitlines())
        reports(f"criteria, {label}", ["scope-base"],
                criteria=f"1. Verifier: this is right:\n{item}\n2. Verifier: `git diff --name-only $base HEAD` lists src.")
    reports("in one item", MISSING, inputs="- The marker `<!--` opens it, as `src/gone.tsx` shows.")


def case_real_comment():
    """A comment still hides what it holds, and only that."""
    for label, text in [
        ("one line", f"<!-- {GONE} -->"),
        ("several lines", f"<!--\n{GONE}\n-->"),
        ("a span inside", "<!-- see `src/gone.tsx` -->"),
        ("an odd backtick inside", f"<!-- it`s\n{GONE}\n-->"),
        ("a quoted close ends it", f"<!--\n{GONE}\n`-->`"),
        ("a fence line inside", f"<!--\n```\n{GONE}\n-->"),
        ("after a span", f"- `src/present.txt` <!-- a note\n{GONE}\n-->"),
        ("after an odd backtick", f"- it`s here <!-- a note\n{GONE}\n-->"),
        ("two on one line", f"<!-- one --> <!-- two\n{GONE}\n-->"),
        ("a second opening marker, one line", f"<!-- one <!-- two {GONE} -->"),
        ("a second opening marker, several lines", f"<!-- one\n<!-- two\n{GONE}\n-->"),
        ("whole comment in a fence", f"```html\n<!-- {GONE} -->\n```"),
        ("whole comment over lines in a fence", f"```html\n<!--\n{GONE}\n-->\n```"),
    ]:
        reports(label, [], inputs=f"{text}\n- src/present.txt")
        reports(f"{label}, then a path", [["inputs", "add the input 'src/late.tsx' under the repository root or correct its path"]],
                inputs=f"{text}\n- src/late.tsx")
    reports("a criterion", [], criteria="1. Verifier: the count is right.\n<!-- `git diff --name-only $base HEAD` -->")
    committed = "`git diff --name-only $base HEAD`"
    for label, fenced in [("one line", "<!-- {} -->"), ("several lines", "<!--\n{}\n-->")]:
        move, scoped = (f"```html\n{fenced.format(text)}\n```" for text in ("git mv a b", committed))
        reports(f"Deliverables, whole comment in a fence, {label}", [], deliverables=f"1. Write this:\n\n{move}")
        reports(f"Deliverables, after that fence, {label}", ["index-step"],
                deliverables=f"1. Write this:\n\n{move}\n2. Run `git mv c d`.")
        reports(f"criteria, whole comment in a fence, {label}", [], criteria=f"1. Verifier: this is right:\n\n{scoped}")
        reports(f"criteria, after that fence, {label}", ["scope-base"],
                criteria=f"1. Verifier: this is right:\n\n{scoped}\n2. Verifier: {committed} lists src.")


def land(stage, *rows):
    Path(f"stage-cards/{stage}.md").write_text("# Stage card\n\n## Checks\n\n" + "\n".join(rows) + "\n\n## Budget\n")
    with open(TOOL, "a") as handle:
        handle.write(f"# {stage}\n")
    subprocess.run([*GIT, "add", "-A"], check=True, capture_output=True)
    subprocess.run([*GIT, "commit", "-qm", f"{stage}: a change"], check=True, capture_output=True)


def note(**fields):
    plan = lint(meta=f"- **Path claims:** {TOOL}", deliverables="Count.", **fields)
    expect(plan["findings"] == [], f"a note became a finding: {plan['findings']}")
    found = [message for key, message in plan["notes"] if key == "neighbour-checks"]
    expect(len(found) == len(plan["notes"]) <= 1, f"expected at most one neighbour-checks note, got {plan['notes']}")
    return found[0] if found else ""


SYNTAX = "bash -n scripts/tool.sh"
ADVICE = " Name a plain command whole, in backticks."


def case_named_command():
    """A plain command that the card names whole, in backticks, leaves the note."""
    land("11-first", f"- green: {SYNTAX}", "- green: make  lint")
    expect(SYNTAX in note(), "the fixture's neighbour carries nothing")
    for label, text in [
        ("reported command", f"`{SYNTAX}` is left out: Check 1 runs the file."),
        ("spaces", "`bash  -n scripts/tool.sh` is left out: Check 1 runs the file."),
        ("wrapped", "- Left out, since Check 1 runs the file: `bash -n\n  scripts/tool.sh`."),
        ("after an odd backtick", f"- It`s short.\n- `{SYNTAX}` is left out: Check 1 runs the file."),
        ("after an odd backtick, numbered", f"1. It`s short.\n2. `{SYNTAX}` is left out: Check 1 runs the file."),
        ("after an odd backtick, starred", f"* It`s short.\n  * `{SYNTAX}` is left out: Check 1 runs the file."),
        ("odd backtick in another paragraph", f"It`s short.\n\n`{SYNTAX}` is left out: Check 1 runs the file."),
    ]:
        said = note(outside=text)
        expect(SYNTAX not in said and "make lint" in said, f"{label}: want only make lint in the note, got {said!r}")
        expect(said.endswith(ADVICE), f"{label}: the note does not end '{ADVICE.strip()}': {said!r}")
    said = note(outside=f"`{SYNTAX}` and `make lint` are left out: Check 1 covers both.")
    expect(said == "", f"both named: want no note, got {said!r}")


def case_unnamed_command():
    """Something else on the card does not name it, and the note says what does."""
    land("11-first", f"- green: {SYNTAX}")
    for label, text in [
        ("a longer command", f"`{SYNTAX} scripts/more.sh` is left out."),
        ("a part of it", "`bash -n` is left out."),
        ("prose", f"{SYNTAX} is left out."),
        ("backticks in two paragraphs", "See `bash -n\n\nscripts/tool.sh` for more."),
    ]:
        said = note(outside=text)
        expect(SYNTAX in said, f"{label}: the command left the note: {said!r}")
        expect(said.endswith(ADVICE), f"{label}: the note does not end '{ADVICE.strip()}': {said!r}")


def case_test_file_note():
    """A note that lists only test files reads as it did."""
    Path("scripts/near-smoke.sh").write_text("true\n")
    land("11-first", "- green: bash scripts/near-smoke.sh")
    said = note()
    expect(said == f"{TOOL}: scripts/near-smoke.sh (11). Rehearse these once before queueing. Add one to Checks only if it guards something this change could break.",
           f"the note moved: {said!r}")
    expect(note(outside="near-smoke.sh takes an hour.") == "", "a test named in prose is listed")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: 453-lint-reader-follow-ups: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        os.chdir(tmp)
        os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                          GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
        for folder in ("scripts", "stage-cards", "src"):
            Path(folder).mkdir()
        Path(TOOL).write_text("true\n")
        Path("src/present.txt").write_text("one\n")
        subprocess.run([*GIT, "init", "-q", "-b", "dev"], check=True)
        subprocess.run([*GIT, "add", "-A"], check=True)
        subprocess.run([*GIT, "commit", "-qm", "base"], check=True)
        try:
            cases[name]()
        except Failed as reason:
            print(f"FAIL: 453-lint-reader-follow-ups: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
        os.chdir("/")
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 453-lint-reader-follow-ups\n'
