#!/usr/bin/env bash
# Frozen contract for stage card 462. The scope-base and index-step readers of
# strict lint see a command inside a command substitution or a quoted sh -c
# script, and the Inputs reader follows a bare list onto its next lines.
# Offline: every card is written to a temporary repository.
#
# Usage: lint-nested-commands-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/462-lint-nested-commands.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
ME = "stage-cards/90-example.md"
LISTING = "git diff --name-only $base HEAD"

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-23
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** none
- **Dispatch:** serial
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

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
"""


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def lint(label, inputs="- `src/present.txt`", deliverables="1. Count.", checks="- green: true",
         criteria="1. Verifier: the count is right.", meta=""):
    Path(ME).write_text(CARD.format(inputs=inputs, deliverables=deliverables, checks=checks, criteria=criteria, meta=meta))
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", ME], text=True, capture_output=True)
    expect(proc.stdout.strip(), f"{label}: card-lint printed no plan: {proc.stderr.strip()[-300:]}")
    plan = json.loads(proc.stdout)
    expect(proc.returncode == (1 if plan["findings"] else 0), f"{label}: exit {proc.returncode} with {plan['findings']}")
    return plan["findings"], plan["notes"]


def findings(label, **fields):
    found, notes = lint(label, **fields)
    expect(notes == [], f"{label}: unexpected notes {notes}")
    return found


def scope(label, want, *commands):
    """`want` findings on a criterion that holds these commands."""
    # Double backticks, so that a command may hold a single one.
    text = " and ".join(f"`` {command} ``" for command in commands)
    found = findings(label, criteria=f"1. Verifier: {text} cover only claimed paths.")
    expect([key for key, _ in found] == ["scope-base"] * want, f"{label}: expected {want} scope-base, got {found}")


def index(label, want, command, fenced=False):
    text = f"1. Run this:\n\n```sh\n{command}\n```" if fenced else f"1. Run `` {command} ``."
    found = findings(label, deliverables=text)
    expect([key for key, _ in found] == ["index-step"] * want, f"{label}: expected {want} index-step, got {found}")
    if want:
        expect(command in found[0][1], f"{label}: the finding does not quote the whole command: {found[0][1]}")


def missing(label, want, inputs):
    found = findings(label, inputs=inputs)
    expect(found == [["inputs", f"add the input '{name}' under the repository root or correct its path"] for name in want],
           f"{label}: expected {want}, got {found}")


def case_tree_reading_inside():
    """A working-tree reading counts where the shell would run it."""
    for label, reading in [
        ("reported form", 'test -z "$(git status --short)"'),
        ("unquoted", "test -z $(git status --short)"),
        ("backticks", 'test -z "`git status --short`"'),
        ("a tree diff", '[ "$(git diff --name-only HEAD)" = src/present.txt ]'),
        ("piped inside", 'test "$(git status --short | wc -l)" -eq 1'),
        ("a bracket in quotes inside", """test -z "$(grep ')' notes.txt; git status --short)" """.strip()),
        ("nested", 'echo "$(basename "$(git status --short)")"'),
        ("nested, no quotes", "echo $(basename $(true); git status --short)"),
        ("assigned", 'changed="$(git status --short)"'),
        ("quoted script", "sh -c 'git status --short'"),
        ("substitution in a script", """bash -c 'test -z "$(git status --short)"'"""),
    ]:
        scope(label, 0, LISTING, reading)


def case_commits_only_inside():
    """So does a listing that reads commits only."""
    for label, listing in [
        ("quoted substitution", f'test -z "$({LISTING})"'),
        ("unquoted substitution", f"shellcheck $({LISTING})"),
        ("placeholder", 'test -z "$(git diff --name-only <dispatch base> HEAD)"'),
        ("backticks", f'test -z "`{LISTING}`"'),
        ("quoted script", f"sh -c '{LISTING}'"),
        ("login shell", f"bash -lc '{LISTING} | wc -l'"),
    ]:
        scope(label, 1, listing)
        scope(f"{label}, with a tree reading", 0, listing, "git status --short")


def case_index_step_inside():
    """A Deliverable cannot hide an index step in either form."""
    for label, command in [
        ("reported form", "sh -c 'git rm --cached src/present.txt'"),
        ("double quotes", 'bash -c "git mv src/a.txt src/b.txt"'),
        ("joined options", "bash -euc 'git mv src/a.txt src/b.txt'"),
        ("an option with a value", "bash -o pipefail -c 'git ls-files | xargs git rm --cached'"),
        ("a shell option with a value", "bash -O extglob -c 'git mv src/a.txt src/b.txt'"),
        ("dash", "dash -c 'git mv src/a.txt src/b.txt'"),
        ("ksh", "ksh -c 'git mv src/a.txt src/b.txt'"),
        ("by path", "/bin/sh -c 'git mv src/a.txt src/b.txt'"),
        ("behind another command", "find src -name '*.txt' | xargs -n1 zsh -c 'git rm --cached \"$1\"' _"),
        ("xargs with a value", "git ls-files | xargs -n 1 -I % sh -c 'git rm --cached %'"),
        ("env", "env -i LANG=C sh -c 'git mv src/a.txt src/b.txt'"),
        ("nice", "nice -n 10 sh -c 'git mv src/a.txt src/b.txt'"),
        ("nohup", "nohup sh -c 'git mv src/a.txt src/b.txt'"),
        ("time", "time -p sh -c 'git mv src/a.txt src/b.txt'"),
        ("timeout", "timeout 10s sh -c 'git mv src/a.txt src/b.txt'"),
        ("command", "command sh -c 'git mv src/a.txt src/b.txt'"),
        ("exec", "exec sh -c 'git mv src/a.txt src/b.txt'"),
        ("sudo", "sudo -n sh -c 'git mv src/a.txt src/b.txt'"),
        ("find -exec", "find src -name '*.txt' -exec sh -c 'git rm --cached \"$1\"' _ {} +"),
        ("find -execdir", "find src -execdir sh -c 'git rm --cached \"$1\"' _ {} +"),
        ("two wrappers", "LANG=C nice -n 10 timeout 5 sh -c 'git mv src/a.txt src/b.txt'"),
        ("second command", "sh -c 'cd src && git mv a.txt b.txt'"),
        ("a script in a script", """sh -c 'bash -c "git mv a.txt b.txt"'"""),
        ("substitution", 'moved="$(git mv -v src/a.txt src/b.txt)"'),
        ("backticks", "moved=`git mv -v src/a.txt src/b.txt`"),
    ]:
        index(label, 1, command)
        index(f"{label}, fenced", 1, command, fenced=True)


def case_not_run():
    """Text that this shell would not run is not a command."""
    for label, command in [
        ("single quotes", "grep '$(git mv a.txt b.txt)' notes.txt"),
        ("single quotes, backticks", "grep '`git mv a.txt b.txt`' notes.txt"),
        ("escaped", r'echo "\$(git mv a.txt b.txt)"'),
        ("a quoted argument", "echo 'git mv a.txt b.txt'"),
        ("a shell name as an argument", "echo sh -c 'git mv a.txt b.txt'"),
        ("the same behind a wrapper", "nice -n 10 echo sh -c 'git mv a.txt b.txt'"),
        ("a wrapper name as an argument", "echo xargs sh -c 'git mv a.txt b.txt'"),
        ("find without -exec", "find sh -c 'git mv a.txt b.txt'"),
        ("a script file", "sh tool.sh 'git mv a.txt b.txt'"),
        ("the script file's own option", "bash tool.sh -c 'git mv a.txt b.txt'"),
        ("another tool's option", "grep -c 'git mv a.txt b.txt' notes.txt"),
        ("another repository", """sh -c 'git -C "$repo" rm -q notes.txt'"""),
        ("no script", "bash -c"),
    ]:
        index(label, 0, command)
        index(f"{label}, fenced", 0, command, fenced=True)
    scope("a quoted listing", 0, f"grep '$({LISTING})' notes.txt")
    scope("a quoted tree reading", 1, LISTING, "grep '$(git status --short)' notes.txt")


def case_wrapped_inputs():
    """A bare list goes on over the item's next indented lines."""
    for label, inputs in [
        ("reported form", "- src/present.txt and\n  src/gone.ts"),
        ("after a comma", "- src/present.txt,\n  src/gone.ts"),
        ("before and", "- src/present.txt\n  and src/gone.ts"),
        ("third line", "- src/present.txt,\n  src/present.txt,\n  src/gone.ts: the parser"),
        ("tab", "- src/present.txt and\n\tsrc/gone.ts"),
        ("numbered", "1. src/present.txt or\n   src/gone.ts"),
        ("nested item", "- src/present.txt\n  - src/present.txt,\n    src/gone.ts"),
        ("nested number", "- src/present.txt\n  1. src/gone.ts"),
    ]:
        missing(label, ["src/gone.ts"], inputs)


def case_wrap_ends():
    """And ends where the item or its leading paths end."""
    for label, inputs in [
        ("all present", "- src/present.txt and\n  src/present.txt"),
        ("prose first", "- See the parser in\n  src/gone.ts"),
        ("prose on the first line", "- src/present.txt replaces\n  src/gone.ts"),
        ("prose on the next line", "- src/present.txt\n  replaces src/gone.ts"),
        ("a code span between", "- src/present.txt, `the parser` and\n  src/gone.ts"),
        ("a blank line", "- src/present.txt\n\n  src/gone.ts is written later."),
        ("not indented", "- src/present.txt\nsrc/gone.ts is written later."),
        ("a nested item", "- src/present.txt\n  - The worker writes src/gone.ts."),
        ("a nested number", "- src/present.txt\n  1. The worker writes src/gone.ts."),
    ]:
        missing(label, [], inputs)


def case_local_copy_kept():
    """The local-copy note reads commands as it did."""
    found = findings("local copy", checks="- green: sh -c 'npx vitest run'\n- green: test -n \"$(npx vitest run)\"")
    expect(found == [], f"local copy: got {found}")
    found, notes = lint("local copy, direct", checks="- green: npx vitest run")
    expect(found == [] and [key for key, _ in notes] == ["local-copy"], f"local copy, direct: got {found + notes}")


def case_digest_pins_kept():
    """A pin that only a nested command names is still not named in Checks."""
    mark, owner = "# AUTOMETTA-CONTRACT-", "stage-cards/11-owner.md"
    Path("scripts/a-smoke.sh").write_text(f"{mark}BEGIN card={owner}\ntrue\n{mark}END\n")
    digest = subprocess.check_output(["bash", root / "scripts/check-contract-test-gate.sh", "print", "scripts/a-smoke.sh"],
                                     text=True).strip()
    Path(owner).write_text(f"## Contract test\n\n- **Test file:** `scripts/a-smoke.sh`\n- **Assertions digest:** `{digest}`\n")
    Path("scripts/b-smoke.sh").write_text(f"echo {digest}\n")
    meta = f"- **Path claims:** scripts/a-smoke.sh, scripts/b-smoke.sh, {owner}"
    for row in ("sh -c 'bash scripts/b-smoke.sh'", 'test -z "$(bash scripts/b-smoke.sh)"'):
        found = findings(f"digest pins, {row}", meta=meta, checks=f"- green: {row}")
        expect(found == [["digest-pins", "'scripts/b-smoke.sh' pins scripts/a-smoke.sh: name the pin in Checks"]],
               f"digest pins, {row}: got {found}")
    found = findings("digest pins, direct", meta=meta, checks="- green: bash scripts/b-smoke.sh")
    expect(found == [], f"digest pins, direct: got {found}")


def case_neighbour_checks_kept():
    """A neighbour's nested command is listed whole or left out, as it was."""
    Path("scripts/near-smoke.sh").write_text("true\n")
    Path("scripts/tool.sh").write_text("true\n")
    Path("stage-cards/12-near.md").write_text("# Stage card\n\n## Checks\n\n- green: sh -c 'bash scripts/near-smoke.sh'\n"
                                              '- green: test -z "$(bash scripts/near-smoke.sh)"\n')
    git = ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", "-c", "core.hooksPath=/dev/null",
           "-c", "commit.gpgsign=false"]
    subprocess.run([*git, "add", "scripts/tool.sh"], check=True)
    subprocess.run([*git, "commit", "-qm", "12-near: a change"], check=True)
    found, notes = lint("neighbour checks", meta="- **Path claims:** scripts/tool.sh")
    expect(found == [] and len(notes) == 1 and notes[0][0] == "neighbour-checks", f"neighbour checks: got {found + notes}")
    listed = 'scripts/tool.sh: test -z "$(bash scripts/near-smoke.sh)" (12). '
    expect(notes[0][1].startswith(listed), f"neighbour checks: the note does not start {listed!r}: {notes[0][1]!r}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: 462-lint-nested-commands: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
with tempfile.TemporaryDirectory() as tmp:
    os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                      GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
    os.chdir(tmp)
    for folder in ("stage-cards", "src", "scripts"):
        Path(folder).mkdir()
    Path("src/present.txt").write_text("one\n")
    subprocess.run(["git", "init", "-q", "-b", "dev"], check=True)
    for name in wanted or cases:
        try:
            cases[name]()
        except Failed as reason:
            print(f"FAIL: 462-lint-nested-commands: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
    os.chdir("/")
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 462-lint-nested-commands\n'
