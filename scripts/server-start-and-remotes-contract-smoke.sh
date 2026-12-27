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
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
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

1. Verifier: the count is right.

## Contract test

- **Test file:** {test}
- **Assertions digest:** {digest}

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
                          check=True, text=True, capture_output=True).stdout


def says(name, host, seat):
    """A script that fails with `host` outside the sandbox stand-in and with `seat` inside it."""
    for part, text in (("host", host), ("seat", seat)):
        Path(f"repo/{name}.{part}").write_text(text + "\n")
    Path(f"repo/{name}.sh").write_text(f'cat "{name}.${{SEAT:-host}}"\nexit 1\n')


def card_test(*checks, test="None", digest="None"):
    Path("repo/stage-cards/90-example.md").write_text(CARD.format(checks="\n".join(checks), test=test, digest=digest))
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


def case_seat_gap():
    """The host reached the assertion and the seat's server never started."""
    seats = [("timeout", TIMED_OUT), ("reported", REPORTED), ("early", EXITED), ("used", IN_USE),
             ("npm", NO_START + "\nnpm error code 1\nnpm error command failed")]
    for name, text in seats:
        says(name, ASSERTION, text)
    code, rows, outputs = card_test(*(f"- red: bash {name}.sh" for name, _ in seats))
    expect(code == 0, f"a seat gap fails card-test: exit {code}")
    for number, (name, text) in enumerate(seats, 1):
        line = next(line for line in text.splitlines() if "config.webServer" in line)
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


def case_other_reds():
    """Any other output keeps its row, and so does a green Check."""
    for name, text in [("plain", ASSERTION), ("quoted", f"AssertionError: expected '{TIMED_OUT}' to be shown"),
                       ("passing_log", "[WebServer] ready\nError: config.webServer is documented here"), ("green", ASSERTION)]:
        says(name, ASSERTION, text)
    says("green", NO_START, NO_START)
    code, rows, _ = card_test("- red: bash plain.sh", "- red: bash quoted.sh", "- red: bash passing_log.sh", "- green: bash green.sh")
    for number in (1, 2, 3):
        for prefix in ("check-", "sandbox-check-"):
            row(rows, f"{prefix}{number}", "PASS", "expected red, exit 1")
    row(rows, "check-4", "FAIL", "expected green, exit 1")
    row(rows, "sandbox-check-4", "FAIL", "expected green, exit 1")
    expect(code == 1, f"a failed green Check exits {code}")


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
    row(rows, "check-1", "PASS")
    row(rows, "sandbox-check-1", "PASS")


def case_no_remotes():
    """A checkout without a remote still replays without one."""
    Path("repo/none.sh").write_text('test -z "$(git remote)"\n')
    _, rows, _ = card_test("- green: bash none.sh")
    row(rows, "check-1", "PASS")


def case_nothing_leaves():
    """Nothing is fetched into the copy, and a push from it is refused."""
    git("init", "-q", "--bare", "away.git", cwd=".")
    away = os.getcwd() + "/away.git"
    git("remote", "add", "origin", away)
    git("config", "remote.origin.pushurl", away)
    git("push", "-q", "origin", "HEAD:refs/heads/dev")
    git("update-ref", "-d", "refs/remotes/origin/dev")
    Path("repo/push.sh").write_text(
        'test "$(git remote get-url origin)" = "$1" || exit 1\n'
        'test -z "$(git for-each-ref refs/remotes)" || exit 2\n'
        'test ! -e .git/FETCH_HEAD || exit 3\n'
        '! git push origin HEAD:refs/heads/leak 2>/dev/null || exit 4\n')
    _, rows, _ = card_test(f"- green: bash push.sh {away}")
    leaked = git("for-each-ref", "refs/heads/leak", cwd="away.git")
    expect(not leaked, f"a replayed push reached the remote: {leaked}")
    row(rows, "check-1", "PASS")
    row(rows, "sandbox-check-1", "PASS")
    expect(git("config", "remote.origin.pushurl").strip() == away, "the checkout's own remote changed")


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
