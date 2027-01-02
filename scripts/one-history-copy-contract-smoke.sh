#!/usr/bin/env bash
# Frozen contract for stage card 483. Card-test reads the subscriber's history
# once, and every replay still gets its own copy with all of it. Offline: the
# sandbox launcher is a stand-in and every repository is temporary.
#
# Usage: one-history-copy-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/483-one-history-copy.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "483-one-history-copy"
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

## Inputs

- `ok.sh` (`marker`)

## Deliverables

1. Count.

## Checks

{checks}

## Acceptance criteria

1. Verifier: the count is right.

## Contract test

- **Test file:** None
- **Assertions digest:** None

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
"""


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def git(*args, cwd="repo"):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", *args], cwd=cwd,
                          check=True, text=True, capture_output=True).stdout.strip()


def write_card(*checks, repo="repo"):
    Path(repo, "stage-cards").mkdir(exist_ok=True)
    Path(repo, "stage-cards/90-example.md").write_text(CARD.format(checks="\n".join(checks)))
    git("add", "-A", cwd=repo)
    git("commit", "-qm", "card", "--allow-empty", cwd=repo)


def card_test(*checks, repo="repo"):
    write_card(*checks, repo=repo)
    proc = subprocess.run([root / "scripts/card-test.sh", repo, "stage-cards/90-example.md"], text=True, capture_output=True)
    receipt = Path(repo, "state/card-tests/90-example.json")
    expect(receipt.is_file(), f"card-test left no receipt: {proc.stderr.strip()[-300:]}")
    data = json.loads(receipt.read_text())
    left = os.listdir(os.environ["TMPDIR"])
    expect(not left, f"card-test left {left} in the temporary directory")
    return proc.returncode, {row["check"]: row for row in data["results"]}


def passes(result, *greens, reds=()):
    """A green that passes in the seat is not run again on the host. A red runs on both."""
    code, rows = result
    for check in (["lint", "contract-gate", "inputs"] + [f"sandbox-check-{n}" for n in (*greens, *reds)]
                  + [f"check-{n}" for n in reds]):
        expect(rows.get(check, {}).get("status") == "PASS", f"{check}: expected PASS, got {rows.get(check)}")
    for n in greens:
        expect(f"check-{n}" not in rows, f"check-{n} repeats a green that passed in the seat: {rows.get(f'check-{n}')}")
    expect(code == 0, f"exit {code}")


def reads_history(name="history.sh"):
    """A Check that needs an old commit, a commit only another branch reaches, one only a tag reaches, and the first."""
    old, side, lone = (git("rev-parse", name + "^{commit}") for name in ("v1", "side", "lone"))
    Path("repo", name).write_text(
        f'test "$(git show {old}:old.txt)" = before || exit 11\n'
        f'test "$(git merge-base HEAD {side})" = {old} || exit 12\n'
        f'test "$(git show {side}:side.txt)" = aside || exit 13\n'
        f'test "$(git show {lone}:lone.txt)" = alone || exit 17\n'
        'test "$(git log --reverse --format=%s | head -n 1)" = base || exit 14\n'
        'test "$(git for-each-ref --format="%(refname)" | tr "\\n" " ")" = "refs/heads/dev refs/tags/lone refs/tags/v1 " || exit 15\n'
        'test "$(git rev-parse --is-shallow-repository)" = false || exit 16\n')


def case_once():
    """One Git transport reads the subscriber. The first Check then takes its objects away, and no replay needs them."""
    log, caller = Path("transports").absolute(), Path("repo").absolute()
    Path("bin").mkdir()
    Path("bin/git").write_text(f"""#!{sys.executable} -I
import os, sys
arguments, here = sys.argv[1:], os.path.realpath(".")
named = any(os.path.realpath(a.removeprefix("file://")).removesuffix("/.git") == {str(caller)!r} for a in arguments)
if {{"clone", "fetch", "pull"}} & set(arguments) and named or (
        {{"bundle", "pack-objects", "upload-pack", "archive"}} & set(arguments) and (named or here == {str(caller)!r})):
    with open({str(log)!r}, "a") as log:
        log.write(" ".join(arguments) + "\\n")
os.execv({shutil.which("git")!r}, ["git", *arguments])
""")
    Path("bin/git").chmod(0o700)
    os.environ["PATH"] = os.getcwd() + "/bin:" + os.environ["PATH"]
    git("clone", "-q", "--no-checkout", caller, "witness", cwd=".")
    expect(log.is_file() and len(log.read_text().splitlines()) == 1, "control: the witness missed a transport")
    log.unlink()
    objects, away = Path("repo/.git/objects").absolute(), Path("away").absolute()
    Path("repo/take.sh").write_text(f'mv "{objects}" "{away}" && mkdir "{objects}"\n')
    reads_history()
    result = card_test("- green: bash take.sh", "- green: bash history.sh")
    expect(away.is_dir(), "control: the first Check did not take the objects away")
    objects.rmdir()
    away.rename(objects)
    seen = log.read_text().splitlines() if log.exists() else []
    expect(len(seen) == 1, f"Git read the subscriber's history {len(seen)} times: {seen[:3]}")
    passes(result, 1, 2)


def case_history():
    """A replay reads the same history as today, and the subscriber's own repository does not change."""
    reads_history()
    Path("repo/late.sh").write_text('git show "$(git log --reverse --format=%H | sed -n 1p)":old.txt | grep -q after\n')
    checks = ("- green: bash history.sh", "- red: bash late.sh")
    write_card(*checks)

    def state():
        return {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in Path("repo/.git").rglob("*") if p.is_file()}

    git("commit", "--allow-empty", "-qm", "settled")
    git("fetch", "-q", ".", "side")
    expect(Path("repo/.git/FETCH_HEAD").is_file(), "control: the subscriber has no FETCH_HEAD to keep")
    head = git("rev-parse", "HEAD")
    before = state()
    proc = subprocess.run([root / "scripts/card-test.sh", "repo", "stage-cards/90-example.md"], text=True, capture_output=True)
    data = json.loads(Path("repo/state/card-tests/90-example.json").read_text())
    passes((proc.returncode, {row["check"]: row for row in data["results"]}), 1, reds=(2,))
    expect(data["base_commit"] == head, f"the receipt names {data['base_commit']}, not {head}")
    expect(state() == before, "card-test changed the subscriber's repository")


def case_separate():
    """A Check that wrecks its copy reaches neither the next replay nor the subscriber."""
    reads_history()
    Path("repo/wreck.sh").write_text(
        'test ! -e .git/objects/info/alternates || exit 21\n'
        'test -d .git || exit 22\n'
        'find .git/objects -type f >files\n'
        'test -s files || exit 23\n'
        'while IFS= read -r file; do chmod u+w "$file" && echo wrecked >"$file"; done <files\n'
        '! git cat-file -p HEAD >/dev/null 2>&1 || exit 24\n'
        'rm -rf .git/refs .git/packed-refs\n')
    result = card_test("- green: bash wreck.sh", "- green: bash history.sh")
    git("fsck", "--strict")
    passes(result, 1, 2)


def case_sources():
    """A linked worktree on a commit of no branch, a repository with alternates and a shallow one all replay."""
    git("worktree", "add", "-q", "--detach", "../linked")
    Path("linked/detached.sh").write_text('! git symbolic-ref -q HEAD || exit 31\ntest -z "$(git for-each-ref --contains HEAD refs/heads)" || exit 32\n'
                                          'test "$(git log -1 --format=%s)" = card || exit 33\n')
    git("clone", "-q", "--shared", "repo", "borrower", cwd=".")
    expect(Path("borrower/.git/objects/info/alternates").is_file(), "control: the borrower has no alternates")
    Path("borrower/borrower.sh").write_text('test ! -e .git/objects/info/alternates && test "$(git show HEAD~1:old.txt)" = after\n')
    git("clone", "-q", "--depth", "1", Path("repo").absolute().as_uri(), "shallow", cwd=".")
    expect(Path("shallow/.git/shallow").is_file(), "control: the shallow repository is complete")
    Path("shallow/shallow.sh").write_text(
        'test "$(git show HEAD~1:old.txt)" = after || exit 41\n'
        'test "$(git for-each-ref --format="%(refname)")" = refs/heads/dev || exit 42\n'
        'test "$(git log --format=%s dev | tr "\\n" " ")" = "card after " || exit 43\n')
    for repo, script in (("linked", "detached.sh"), ("borrower", "borrower.sh"), ("shallow", "shallow.sh")):
        try:
            passes(card_test(f"- green: bash {script}", repo=repo), 1)
        except Failed as reason:
            raise Failed(f"{repo}: {reason}")


def case_unreadable():
    """History that cannot be copied fails the replay, and is never replaced by a shorter one."""
    write_card("- green: bash ok.sh")
    middle = git("rev-parse", "HEAD~1")
    expect(middle not in git("for-each-ref"), "control: a branch or tag points at the commit to remove")
    Path("repo/.git/objects", middle[:2], middle[2:]).unlink()
    code, rows = card_test("- green: bash ok.sh")
    expect(code == 1, f"exit {code} with an unreadable history")
    expect(rows["lint"]["status"] == "FAIL" and "could not complete check" in rows["lint"]["reason"], f"lint: {rows['lint']}")
    expect(not [name for name, row in rows.items() if name != "card" and row["status"] == "PASS"], f"a replay passed: {rows}")


def case_receipt():
    """Queueing accepts the receipt."""
    write_card("- green: bash ok.sh")
    Path("repo/state").mkdir()

    def queue():
        Path("repo/state/state.yaml").write_text('{"stages":[]}\n')
        proc = subprocess.run([root / "scripts/add-stage.sh", "repo", "repo/stage-cards/90-example.md"], text=True, capture_output=True)
        expect(proc.returncode == 0, f"add-stage exits {proc.returncode}: {proc.stderr[-300:]}")
        return "no fresh passing receipt" in proc.stderr

    expect(queue(), "control: add-stage did not miss a receipt")
    passes(card_test("- green: bash ok.sh"), 1)
    expect(not queue(), "add-stage does not accept the receipt")


def case_docs():
    """The replay's reference section says how the history is copied."""
    text = (root / "docs/dispatch-contract.md").read_text()
    text = " ".join(text.split("\nCommit the card and test on the intended dispatch base", 1)[1]
                    .split("### When a contract test is not warranted", 1)[0].split())
    expect(any("history" in sentence and re.search(r"\bonce\b", sentence) for sentence in re.split(r"(?<=\.) ", text)),
           "docs/dispatch-contract.md: no sentence of the card-test section says that the history is copied once")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: {NAME}: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for key in [key for key in os.environ if key.startswith(("GIT_", "AUTOMETTA_", "PHAT_CONTROLLER_"))]:
    del os.environ[key]
os.environ.pop("SEAT", None)
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        os.chdir(tmp)
        launcher = Path("launcher")
        launcher.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nSEAT=seat exec "$@"\n')
        launcher.chmod(0o700)
        Path("temporary").mkdir()
        os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                          AUTOMETTA_CODEX_BIN=tmp + "/launcher", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1",
                          TMPDIR=tmp + "/temporary", AUTOMETTA_WAKEUPS="0")
        Path("repo/stage-cards").mkdir(parents=True)
        for file, text in ((".gitignore", "state/\n"), ("ok.sh", "# marker\ntrue\n"), ("old.txt", "before\n")):
            Path("repo", file).write_text(text)
        git("init", "-q", "-b", "dev")
        git("config", "gc.auto", "0")
        git("add", "-A")
        git("commit", "-qm", "base")
        git("tag", "v1")
        git("switch", "-qc", "side")
        Path("repo/side.txt").write_text("aside\n")
        git("add", "-A")
        git("commit", "-qm", "side")
        git("switch", "-q", "--detach", "v1")
        Path("repo/lone.txt").write_text("alone\n")
        git("add", "-A")
        git("commit", "-qm", "lone")
        git("tag", "lone")
        git("switch", "-q", "dev")
        Path("repo/old.txt").write_text("after\n")
        git("commit", "-qam", "after")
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
printf 'PASS: 483-one-history-copy\n'
