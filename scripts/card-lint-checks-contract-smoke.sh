#!/usr/bin/env bash
# Frozen contract for stage card 375. Strict lint reports a scope criterion that
# reads commits only, a bare Input path that does not exist and a Deliverable
# that changes the Git index, and notes a Node tool in a Codex sandbox without
# a private dependency copy. Offline: every card is written to a temporary repo.
#
# Usage: card-lint-checks-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/375-card-lint-checks.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
wanted = sys.argv[2:]
CARD = "stage-cards/90-example.md"
SOL = "GPT-6.2 Sol <gpt-6-2-sol@local>"
SOL_VERIFIER = "GPT-6.1 Sol <gpt-6-1-sol@local>"
OPUS = "Claude Opus 5.6 <claude-opus-5-6@local>"
SONNET = "Claude Sonnet 5.6 <claude-sonnet-5-6@local>"
STATUS = "git status --short --untracked-files=all"
TREE = "git diff --name-only HEAD"
LOCAL = "- **Worktree dependencies:** local-copy"

BASE = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-23
- **Worker:** {worker}
- **Verifier:** {verifier}
- **Pairing rationale:** same-family where the fixture needs it
- **Open decisions:** none
- **Dispatch:** serial
{meta}

## Objective

Count fixtures.

## Inputs

{inputs}

## Deliverables

{deliverables}

## Constraints

{constraints}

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


def write(worker=SOL, verifier=OPUS, meta="", inputs="- `src/present.txt`", deliverables="1. `src/present.txt`: count.",
          constraints="None.", checks="- green: true", criteria="1. Verifier: the count is right."):
    Path(CARD).write_text(BASE.format(worker=worker, verifier=verifier, meta=meta, inputs=inputs,
                                      deliverables=deliverables, constraints=constraints, checks=checks,
                                      criteria=criteria))


def strict(*args):
    return subprocess.run([root / "scripts/card-lint.sh", "--strict", *args, CARD], text=True, capture_output=True)


def lint(**fields):
    write(**fields)
    proc = strict("--json")
    expect(proc.stdout.strip(), f"card-lint printed no plan: {proc.stderr.strip()[-300:]}")
    plan = json.loads(proc.stdout)
    expect(proc.returncode == (1 if plan["findings"] else 0), f"exit {proc.returncode} with {plan['findings']}")
    return plan


def clean(label, **fields):
    plan = lint(**fields)
    expect(plan["findings"] == [] and plan["notes"] == [],
           f"{label}: a good card is reported: {plan['findings'] + plan['notes']}")


def one_finding(label, key, *terms, **fields):
    plan = lint(**fields)
    found = plan["findings"]
    expect(plan["notes"] == [] and [name for name, _ in found] == [key],
           f"{label}: expected one {key} finding, got {found + plan['notes']}")
    for term in terms:
        expect(term in found[0][1], f"{label}: the {key} message does not say '{term}': {found[0][1]}")
    return found[0][1]


# P-20261223-2350. The first criterion is the reported card's own text.
REPORTED_SCOPE = ("""Worker and verifier: Checks 2, 3 and 4, with no new failure or warning. """
                  """`git diff --name-only "$dispatch_base" HEAD` lists only the four claimed files, """
                  """plus stage evidence if the harness commits it.""")


def case_scope_commits_only():
    for label, text in [
        ("reported card", REPORTED_SCOPE),
        ("placeholder", "Verifier: `git diff --name-only <dispatch-base-sha> HEAD` lists only claimed paths."),
        ("two dots", "Verifier: `git diff --name-only <base>..HEAD` lists only claimed paths."),
        ("three dots", "Verifier: `git diff --name-only dev...HEAD` lists only claimed paths."),
        ("open range", "Verifier: `git diff --name-only <base>..` lists only claimed paths."),
        ("name-status", "Verifier: `git diff --name-status $dispatch_base HEAD` lists only claimed paths."),
        ("option order", "Verifier: `git diff $dispatch_base HEAD --name-only` lists only claimed paths."),
        ("pathspec", 'Verifier: `git diff --name-only "$dispatch_base" HEAD -- src` lists one file.'),
        ("second line", "Verifier: only claimed paths changed, by\n   `git diff --name-only\n   $dispatch_base HEAD`."),
        ("index reading", "Verifier: `git diff --name-only $base HEAD` and `git diff --cached --name-only` list claimed paths."),
        ("staged reading", "Verifier: `git diff --name-only $base HEAD` and `git diff --staged --name-only` list claimed paths."),
        ("two committed diffs", "Verifier: `git diff $base HEAD -- src` is right and `git diff --name-only $base HEAD` lists src."),
    ]:
        criteria = f"1. Verifier: the count is right.\n2. {text}\n3. Verifier: `{STATUS}` is read here only."
        one_finding(label, "scope-base", "criterion 2", TREE, STATUS, criteria=criteria)
    plan = lint(criteria="\n".join(f"{n}. Verifier: `git diff --name-only $base HEAD` lists src." for n in (1, 2)))
    expect([name for name, _ in plan["findings"]] == ["scope-base"] * 2
           and all(f"criterion {n}" in plan["findings"][n - 1][1] for n in (1, 2)),
           f"two criteria: expected one finding each, got {plan['findings']}")


def case_scope_accepted():
    committed = "`git diff --name-only <dispatch-base-sha> HEAD`"
    for label, text in [
        ("diff with status", f"Verifier: {committed} with the recorded base, and `git status --short` for uncommitted work."),
        ("tree against HEAD", f"Verifier: `{TREE}` and `{STATUS}` list only claimed paths."),
        ("tree against a base", "Verifier: `git diff --name-only <dispatch-base-sha>` lists only claimed paths."),
        ("committed and tree", f"Verifier: {committed} for a replay and `{TREE}` for a live candidate."),
        ("content diff", "Verifier: `git diff $dispatch_base HEAD -- src/present.txt` is read for the wording."),
        ("path named HEAD", "Verifier: `git diff --name-only HEAD -- HEAD` lists nothing."),
    ]:
        clean(label, criteria=f"1. {text}")
    clean("HTML comment", criteria=f"1. Verifier: the count is right.\n<!-- {committed} -->")
    clean("fenced example", criteria=f"1. Verifier: the count is right.\n\n```\n{committed}\n```")
    clean("outside the criteria", constraints=f"Do not judge scope with {committed}.")
    clean("operator criterion", meta="- **Operator criteria:** 2",
          criteria=f"1. Verifier: the count is right.\n2. Operator, after landing: {committed} is short.")
    clean("Checks keep card 241's rule", checks='- green: git diff --name-only "$dispatch_base" HEAD')


# P-20261219-be81 and P-20261214-8dc9: the older finding on a Checks row.
def case_scope_message():
    message = one_finding("moving dev", "scope-base", TREE, STATUS, checks="- green: git diff --name-only dev HEAD")
    expect("dispatch SHA" not in message, f"moving dev: the message still recommends the dispatch SHA: {message}")


# P-20261219-48af. The rows follow the bare lists of the subscriber that reported it.
def case_bare_inputs():
    for label, inputs, missing in [
        ("one path", "- src/absent.css", ["src/absent.css"]),
        ("joined by and", "- src/present.txt and src/gone.tsx", ["src/gone.tsx"]),
        ("comma list", "- src/a.ts, src/b.ts and src/present.txt.", ["src/a.ts", "src/b.ts"]),
        ("joined by or", "- src/present.txt or src/gone.tsx", ["src/gone.tsx"]),
        ("described", "- src/a.ts: the parser", ["src/a.ts"]),
        ("backticks after prose, as before", "- See `src/gone.tsx` for the parser", ["src/gone.tsx"]),
        ("backticks outside a list, as before", "The parser is `src/gone.tsx`.", ["src/gone.tsx"]),
        ("line numbers", "* src/a.ts:12-20", ["src/a.ts"]),
        ("numbered", "1. vendor/kernel/ (the copied library)", ["vendor/kernel/"]),
        ("both forms once", "- src/a.ts\n- `src/a.ts`", ["src/a.ts"]),
    ]:
        plan = lint(inputs=inputs)
        want = [["inputs", f"add the input '{name}' under the repository root or correct its path"] for name in missing]
        expect(plan["findings"] == want and plan["notes"] == [], f"{label}: expected {missing}, got {plan['findings']}")
    for label, inputs in [
        ("present", "- src/present.txt and src/present.txt:3."),
        ("prose first", "- Optional reference via git show 8744fbd3:src/gone/Reverse.tsx. Do not merge src/gone.tsx."),
        ("the same prose with a bare path", "- See src/gone.tsx for the parser"),
        ("prose after a path", "- src/present.txt replaces src/gone.tsx, src/older.tsx"),
        ("not a list item", "The worker may later want src/gone.tsx."),
        ("web address", "- https://example.org/guide/page.html"),
        ("no extension", "- src/components/shelf"),
        ("outside the repository", "- /absent/a.md\n- ~/a.md"),
        ("fenced", "```\n- src/gone.tsx\n```"),
        ("HTML comment", "<!--\n- src/gone.tsx\n-->"),
    ]:
        clean(label, inputs=inputs)


# P-20261115-0221. The first item is the reported card's own text.
def case_index_step():
    for label, item, quoted in [
        ("reported card", "Untrack the 30 staged files without deleting them: `git ls-files explainers-new explainer-new-html"
         r" | grep -v '/\.gitkeep$' | xargs git rm --cached --quiet --`.", "xargs git rm --cached"),
        ("move", "`git mv src/present.txt src/count.txt`.", "git mv src/present.txt"),
        ("remove", "Run `git rm --cached src/present.txt`.", "git rm --cached src/present.txt"),
        ("mode", "`git update-index --chmod=+x src/present.txt`.", "git update-index"),
        ("fenced", "Untrack the file:\n\n```sh\ngit rm --cached src/present.txt\n```", "git rm --cached src/present.txt"),
    ]:
        one_finding(label, "index-step", quoted, "orchestrator", deliverables=f"1. {item}")
    one_finding("two steps, one finding", "index-step", deliverables="1. `git mv a b`.\n2. `git mv c d`.")
    for label, item in [
        ("a rule that names the commands", "`src/present.txt`: say that `git rm --cached`, `git mv` and `git update-index` are refused."),
        ("another repository", '`src/present.txt`: add `git -C "$repo" rm -rq memory` to the fixture.'),
        ("reading commands", "`src/present.txt`: record `git ls-files src` and `git remote -v`."),
        ("HTML comment", "`src/present.txt`: count.\n<!-- `git mv a b` -->"),
    ]:
        clean(label, deliverables=f"1. {item}")
    clean("another section", constraints="The orchestrator ran `git mv src/old.txt src/present.txt` before queueing.")


# P-20261218-1b76. The seats and command are those of the reported card.
VITEST = "npx vitest run tests/contract/04-preregistration.test.ts"


def noted(label, command, **fields):
    plan = lint(**fields)
    expect(plan["findings"] == [], f"{label}: findings {plan['findings']}")
    expect([name for name, _ in plan["notes"]] == ["local-copy"], f"{label}: expected one local-copy note, got {plan['notes']}")
    for term in (command, LOCAL, "EPERM"):
        expect(term in plan["notes"][0][1], f"{label}: the note does not say '{term}': {plan['notes'][0][1]}")


def case_local_copy():
    reported = dict(worker=SONNET, verifier=SOL_VERIFIER)
    noted("reported card", VITEST, checks=f"- red: {VITEST}\n- green: npx tsc --noEmit", **reported)
    for command in ("vitest run", "vite build", "tsc --noEmit", "node_modules/.bin/vitest run",
                    "CI=1 npx vitest run", "cd web && npx vitest run"):
        noted(f"Check: {command}", command, checks=f"- green: {command}")
    noted("criterion", VITEST, criteria=f"1. Verifier: `{VITEST}` exits 0.", **reported)
    noted("host access frees the verifier only", VITEST, checks=f"- red: {VITEST}", verifier=SOL_VERIFIER,
          meta="- **Requires host access:** verifier\n- **Host access reason:** reads the process table")
    write(checks=f"- red: {VITEST}", **reported)
    proc = strict()
    lines = proc.stdout.splitlines()
    expect(proc.returncode == 0 and f"card-lint: OK {CARD}" in lines
           and sum(line.startswith(f"card-lint: NOTE {CARD}: local-copy: ") for line in lines) == 1,
           f"strict lint must exit 0 with one NOTE and one OK line, got {proc.returncode}: {lines}")


def case_local_copy_not_needed():
    check = f"- red: {VITEST}"
    clean("declared", checks=check, meta=LOCAL)
    clean("no Codex role", checks=check, worker=SONNET, verifier=OPUS)
    clean("Requires GUI", checks=check, meta="- **Requires GUI:** true")
    clean("host access, Claude worker", checks=check, worker=SONNET, verifier=SOL_VERIFIER,
          meta="- **Requires host access:** verifier\n- **Host access reason:** reads the process table")
    clean("other tools", checks="- green: npm test\n- green: node vite.config.js\n- green: grep vitest package.json")
    clean("HTML comment", criteria=f"1. Verifier: the count is right.\n<!-- `{VITEST}` -->")
    clean("a tool named in prose", criteria="1. Verifier: the `vite` settings and `vitest` stay as they are.")
    clean("another section", constraints=f"Never run `{VITEST}` twice.")


def case_local_copy_reads_the_card_only():
    # The host's own sandbox settings, either way, change nothing: the note is about what the card declares.
    host = dict(checks=f"- red: {VITEST}", worker=SONNET, verifier=SOL_VERIFIER,
                meta="- **Requires host access:** verifier\n- **Host access reason:** reads the process table")
    manifest = Path(".autometta.local.yaml")
    for mode in ("workspace-write", "read-only", "danger-full-access"):
        for source in ("manifest", "environment"):
            if source == "manifest":
                manifest.write_text(f"codex:\n  sandbox: {mode}\n")
            else:
                os.environ["AUTOMETTA_CODEX_SANDBOX"] = mode
            try:
                clean(f"declared host access, {source} says {mode}", **host)
                noted(f"no declaration, {source} says {mode}", VITEST, checks=f"- red: {VITEST}")
            finally:
                manifest.unlink(missing_ok=True)
                os.environ.pop("AUTOMETTA_CODEX_SANDBOX", None)


def case_template():
    text = " ".join((root / "templates/stage-card.md").read_text().split())
    criteria = text.split("## Acceptance criteria", 1)[1].split("## Contract test", 1)[0]
    for term in ("A scope criterion measures the working tree against the run worktree's `HEAD`, new files included", TREE, STATUS):
        expect(term in criteria, f"the Acceptance criteria comment does not say: {term}")
    comment = text.split("<!-- Add `- **Worktree dependencies:** local-copy`", 1)[1].split("-->", 1)[0]
    for term in ("Codex", "npx", "vitest", "vite", "tsc", "EPERM"):
        expect(re.search(rf"\b{term}\b", comment),
               f"the Worktree dependencies comment does not say: {term}")


cases = {name.removeprefix("case_").replace("_", "-"): value for name, value in list(globals().items())
         if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: 375-card-lint-checks: unknown case {unknown[0]}; choose from {' '.join(cases)}")

failed = False
with tempfile.TemporaryDirectory() as temp:
    repo = Path(temp).resolve() / "repo"
    (repo / "stage-cards").mkdir(parents=True)
    (repo / "src").mkdir()
    (repo / "src/present.txt").write_text("one\n")
    os.environ.update(HOME=temp, AUTOMETTA_HOME=temp + "/controller", PHAT_CONTROLLER_HOME=temp + "/controller",
                      GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
    os.environ.pop("AUTOMETTA_CODEX_SANDBOX", None)
    os.chdir(repo)
    subprocess.run(["git", "init", "-q", "-b", "dev"], check=True)
    for name in wanted or cases:
        try:
            cases[name]()
        except Failed as exc:
            print(f"FAIL: 375-card-lint-checks: {name}: {exc}", file=sys.stderr)
            failed = True
        else:
            print(f"ok {name}")
    os.chdir("/")
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 375-card-lint-checks'
