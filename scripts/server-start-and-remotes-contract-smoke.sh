#!/usr/bin/env bash
# Frozen contract for stage card 471. Card-test does not take a server that
# never started for an expected red, and its replay copy knows the checkout's
# remotes without contacting them. Offline: the sandbox launcher is a stand-in
# and every repository is temporary.
#
# Usage: server-start-and-remotes-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/471-server-start-and-remotes.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "471-server-start-and-remotes"

# What Playwright prints when its server does not start. No test has run then.
TIMED_OUT = "Error: Timed out waiting 300000ms from config.webServer."
NO_START = "Error: Process from config.webServer was not able to start. Exit code: 1"
EXITED = "Error: Process from config.webServer exited early."
IN_USE = ("Error: http://127.0.0.1:5426 is already used, make sure that nothing is running on the port/url "
          "or set reuseExistingServer:true in config.webServer.")
# The end of emergence-lab 226's receipt, colour codes included.
REPORTED = ("\x1b[2m[WebServer] \x1b[22m\x1b[31merror when starting dev server:\n"
            "\x1b[2m[WebServer] \x1b[22mError: listen EPERM: operation not permitted 127.0.0.1:5426\n"
            "\x1b[2m[WebServer] \x1b[22m    at node:net:2728:7\x1b[39m\n" + NO_START)
ASSERTION = "  71 failed\nError: expect(received).toBe(expected)"

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-27
- **Worker:** {worker}
- **Verifier:** {verifier}
- **Pairing rationale:** the other family
- **Open decisions:** none
- **Dispatch:** serial

## Objective

Count fixtures.

## Deliverables

1. Count.

## Checks

{checks}

## Acceptance criteria

1. Verifier: {criterion}

## Contract test

- **Test file:** {test}
- **Assertions digest:** {digest}

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
"""


SOL_WORKER = ("GPT-6.2 Sol <gpt-6-2-sol@local>", "Claude Opus 5.6 <claude-opus-5-6@local>")
CODEX_VERIFIER = (SOL_WORKER[1], "GPT-6.1 Sol <gpt-6-1-sol@local>")


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def git(*args, cwd="repo"):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", *args], cwd=cwd,
                          check=True, text=True, capture_output=True).stdout


def says(name, host, seat):
    """A script that fails with `host` outside the sandbox stand-in and with `seat` inside it."""
    for part, text in (("host", host), ("seat", seat)):
        Path(f"repo/{name}.{part}").write_text(text + "\n")
    Path(f"repo/{name}.sh").write_text(f'cat "{name}.${{SEAT:-host}}"\nexit 1\n')


def card_test(*checks, test="None", digest="None", seats=SOL_WORKER, criterion="the count is right."):
    Path("repo/stage-cards/90-example.md").write_text(CARD.format(
        checks="\n".join(checks), test=test, digest=digest, worker=seats[0], verifier=seats[1], criterion=criterion))
    git("add", "-A")
    git("commit", "-qm", "card", "--allow-empty")
    proc = subprocess.run([root / "scripts/card-test.sh", "repo", "stage-cards/90-example.md"], text=True, capture_output=True)
    receipt = Path("repo/state/card-tests/90-example.json")
    expect(receipt.is_file(), f"card-test left no receipt: {proc.stderr.strip()[-300:]}")
    data = json.loads(receipt.read_text())
    rows = {row["check"]: row for row in data["results"]}
    expect(rows["lint"]["status"] == "PASS", f"control: the fixture card fails lint: {rows['lint']}")
    return proc.returncode, rows, data["outputs"]


def row(rows, check, status, *terms):
    got = rows[check]
    expect(got["status"] == status, f"{check}: expected {status}, got {got}")
    for term in terms:
        expect(term in got["reason"], f"{check}: the reason does not say {term!r}: {got['reason']}")


def seat_only(rows, number):
    """A green that passes in the seat is not run again on the host."""
    row(rows, f"sandbox-check-{number}", "PASS")
    expect(f"check-{number}" not in rows, f"check-{number} repeats a green that passed in the seat: {rows.get(f'check-{number}')}")


def case_seat_gap():
    """The host reached the assertion and the seat's server never started."""
    seats = [("timeout", TIMED_OUT), ("reported", REPORTED), ("early", EXITED), ("used", IN_USE),
             ("npm", NO_START + "\nnpm error code 1\nnpm error command failed"),
             ("coloured", f"\x1b[31m{TIMED_OUT}\x1b[39m"), ("inner_colour", TIMED_OUT.replace("Error:", "\x1b[1;31mError\x1b[0m:")),
             ("mixed_before", NO_START + "\n" + ASSERTION), ("mixed_after", ASSERTION + "\n" + NO_START)]
    for name, text in seats:
        says(name, ASSERTION, text)
    code, rows, outputs = card_test(*(f"- red: bash {name}.sh" for name, _ in seats))
    expect(code == 0, f"a seat gap fails card-test: exit {code}")
    for number, (name, text) in enumerate(seats, 1):
        line = next(line for line in (TIMED_OUT, NO_START, EXITED, IN_USE) if line in re.sub(r"\x1b\[[0-9;]*m", "", text))
        row(rows, f"check-{number}", "PASS", "expected red, exit 1")
        row(rows, f"sandbox-check-{number}", "GAP", "server", line)
        expect("71 failed" in outputs[f"check-{number}"] and "config.webServer" in outputs[f"sandbox-check-{number}"],
               f"{name}: the receipt lost one of the two outputs: {outputs}")


def case_host():
    """A server that does not start on the host leaves the red unproved on either seat."""
    says("both", NO_START, NO_START)
    says("host_only", TIMED_OUT, ASSERTION)
    Path("repo/frozen.sh").write_text("#!/usr/bin/env bash\n# AUTOMETTA-CONTRACT-""BEGIN card=stage-cards/90-example.md\n"
                                      f"echo '{TIMED_OUT}'\nexit 1\n# AUTOMETTA-CONTRACT-""END\n")
    digest = subprocess.run([root / "scripts/check-contract-test-gate.sh", "print", "repo/frozen.sh"], check=True, text=True,
                            capture_output=True).stdout.strip()
    code, rows, _ = card_test("- red: bash both.sh", "- red: bash host_only.sh", test="`frozen.sh`", digest=f"`{digest}`")
    expect(code == 0, f"the warning fails card-test: exit {code}")
    for check in ("frozen-test", "check-1", "sandbox-check-1", "check-2"):
        row(rows, check, "WARN", "server", "config.webServer")
    row(rows, "sandbox-check-2", "PASS")
    says("mixed", ASSERTION + "\n" + NO_START, ASSERTION)
    Path("repo/host_green.seat").write_text(NO_START + "\n")
    Path("repo/host_green.sh").write_text('[ -n "${SEAT:-}" ] || exit 0\ncat host_green.seat\nexit 1\n')
    code, rows, _ = card_test("- red: bash mixed.sh", "- red: bash host_green.sh")
    row(rows, "check-1", "WARN", "config.webServer")
    row(rows, "check-2", "FAIL", "expected red, exit 0")
    row(rows, "sandbox-check-2", "WARN", "config.webServer")
    expect(code == 1, f"a red Check that passes on the host exits {code}")


def case_other_reds():
    """Any other output keeps its row, and so does a green Check or a criterion command."""
    for name, text in [("plain", ASSERTION), ("quoted", f"AssertionError: expected '{TIMED_OUT}' to be shown"),
                       ("prefixed", f"Received: {TIMED_OUT}"),
                       ("passing_log", "[WebServer] ready\nError: config.webServer is documented here"), ("green", ASSERTION)]:
        says(name, ASSERTION, text)
    says("green", NO_START, NO_START)
    code, rows, _ = card_test("- red: bash plain.sh", "- red: bash quoted.sh", "- red: bash passing_log.sh",
                           "- red: bash prefixed.sh", "- green: bash green.sh")
    for number in (1, 2, 3, 4):
        for prefix in ("check-", "sandbox-check-"):
            row(rows, f"{prefix}{number}", "PASS", "expected red, exit 1")
    row(rows, "check-5", "FAIL", "expected green, exit 1")
    row(rows, "sandbox-check-5", "FAIL", "expected green, exit 1")
    expect(code == 1, f"a failed green Check exits {code}")
    says("criterion", NO_START, NO_START)
    Path("repo/noisy.sh").write_text(f"echo '{NO_START}'\n")
    _, rows, _ = card_test("- green: true", seats=CODEX_VERIFIER, criterion="`bash criterion.sh` and `bash noisy.sh` exit 0.")
    row(rows, "criterion-1-command-1", "FAIL", "exit 1")
    row(rows, "criterion-1-command-2", "PASS", "exit 0")


def case_remotes():
    """The replay copy has each remote's name and URLs as the checkout's config writes them."""
    for args in (("remote", "add", "origin", "git@example.invalid:lab/app.git"),
                 ("config", "--add", "remote.origin.url", "https://example.invalid/lab/app.git"),
                 ("remote", "add", "up.stream", "../sibling")):
        git(*args)
    Path("repo/remotes.sh").write_text(
        'test "$(git remote | sort | tr "\\n" " ")" = "origin up.stream " || exit 1\n'
        'test "$(git config --get-all remote.origin.url | tr "\\n" " ")" = '
        '"git@example.invalid:lab/app.git https://example.invalid/lab/app.git " || exit 2\n'
        'test "$(git remote get-url up.stream)" = ../sibling || exit 3\n')
    _, rows, _ = card_test("- green: bash remotes.sh")
    seat_only(rows, 1)


def case_no_remotes():
    """A checkout without a remote still replays without one."""
    Path("repo/none.sh").write_text('test -z "$(git remote)"\n')
    _, rows, _ = card_test("- green: bash none.sh")
    seat_only(rows, 1)


def case_nothing_leaves():
    """Neither card-test nor a push from the copy contacts a remote. The ssh on PATH records each contact."""
    contacted = Path("contacted")
    Path("bin").mkdir()
    Path("bin/ssh").write_text(f'#!/bin/sh\necho "$*" >>"{contacted.absolute()}"\nexit 1\n')
    Path("bin/ssh").chmod(0o700)
    os.environ["PATH"] = os.getcwd() + "/bin:" + os.environ["PATH"]
    git("remote", "add", "origin", "git@one.invalid:lab/app.git")
    for host in ("two", "three"):
        git("config", "--add", "remote.origin.pushurl", f"git@{host}.invalid:lab/app.git")
    git("remote", "add", "backup", "git@four.invalid:lab/app.git")
    for argv in (["push", "origin", "HEAD:leak"], ["push", "backup", "HEAD:leak"], ["fetch", "origin"]):
        subprocess.run(["git", *argv], cwd="repo", capture_output=True)
    seen = contacted.read_text() if contacted.exists() else ""
    expect(all(f"{host}.invalid" in seen for host in ("one", "two", "four")),
           f"control: the witness missed a contact from the checkout: {seen!r}")
    contacted.unlink()
    config = git("config", "--local", "--list")
    Path("repo/push.sh").write_text(
        'test "$(git remote get-url origin)" = git@one.invalid:lab/app.git || exit 1\n'
        'test "$(git remote get-url backup)" = git@four.invalid:lab/app.git || exit 2\n'
        'test -z "$(git for-each-ref refs/remotes)" || exit 3\n'
        'test ! -e .git/FETCH_HEAD || exit 4\n'
        'for name in origin backup; do ! git push "$name" HEAD:refs/heads/leak 2>/dev/null || exit 5; done\n')
    _, rows, _ = card_test("- green: bash push.sh")
    expect(not contacted.exists(), f"the replay contacted a remote: {contacted.read_text() if contacted.exists() else ''}")
    seat_only(rows, 1)
    expect(git("config", "--local", "--list") == config, "the checkout's own config changed")


def case_docs():
    """The replay's reference section says both."""
    text = (root / "docs/dispatch-contract.md").read_text()
    text = " ".join(text.split("\nCommit the card and test on the intended dispatch base", 1)[1]
                    .split("### When a contract test is not warranted", 1)[0].split())
    for term in ("remote", "never fetches", "refuses a push", "`config.webServer`"):
        expect(term in text, f"docs/dispatch-contract.md: the card-test section does not say {term!r}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: {NAME}: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for key in [key for key in os.environ if key.startswith(("GIT_", "AUTOMETTA_", "PHAT_CONTROLLER_"))]:
    del os.environ[key]
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        os.chdir(tmp)
        launcher = Path("launcher")
        launcher.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nSEAT=seat exec "$@"\n')
        launcher.chmod(0o700)
        os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                          AUTOMETTA_CODEX_BIN=tmp + "/launcher", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
        Path("repo/stage-cards").mkdir(parents=True)
        Path("repo/.gitignore").write_text("state/\n")
        git("init", "-q", "-b", "dev")
        git("add", "-A")
        git("commit", "-qm", "base")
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
printf 'PASS: 471-server-start-and-remotes\n'
