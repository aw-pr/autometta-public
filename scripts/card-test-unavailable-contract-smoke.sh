#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/287-card-test-unavailable.md
python3 -IB - "$root" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

scripts = Path(sys.argv[1]) / "scripts"


def expect(case, condition, detail):
    if not condition:
        sys.exit(f"FAIL: 287-card-test-unavailable: {case}: {detail}")

with tempfile.TemporaryDirectory() as directory:
    fixture = Path(directory).resolve()
    repo = fixture / "subscriber"
    repo.mkdir()
    card = Path("stage-cards/90-replay.md")
    (repo / card.parent).mkdir()
    seat = fixture / "seat"
    seat.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n')
    seat.chmod(0o700)
    env = dict(os.environ, AUTOMETTA_CODEX_BIN=str(seat), GIT_CONFIG_NOSYSTEM="1",
               GIT_CONFIG_GLOBAL=os.devnull, HOME=str(fixture/"home"),
               AUTOMETTA_HOME=str(fixture/"control"), PHAT_CONTROLLER_HOME=str(fixture/"control"),
               AUTOMETTA_NOTIFY="0", AUTOMETTA_WAKEUPS="0")

    def git(*args):
        return subprocess.check_output(
            ["git", "-c", "user.name=fixture", "-c", "user.email=fixture@local",
             "-c", "core.hooksPath=/dev/null", *args], cwd=repo, env=env, text=True).strip()

    git("init", "-q", "-b", "dev")
    oracle = repo / "red.sh"
    oracle.write_text("#!/bin/sh\n# AUTOMETTA-CONTRACT-" + "BEGIN card=" + str(card) +
                      "\nexit 1\n# AUTOMETTA-CONTRACT-" + "END\n")
    digest = subprocess.check_output([scripts/"check-contract-test-gate.sh","print",oracle],
                                     text=True).strip()

    def write_card(checks, seat_gap):
        (repo/card).write_text(f"""# Stage card 90: replay

## Metadata

- **Worker:** Codex Fixture <codex-fixture@local>
- **Verifier:** Claude Fixture <claude-fixture@local>
- **Dispatch:** serial
- **Base branch:** dev
- **Open decisions:** none
{seat_gap}
## Objective

Replay fixture checks.

## Deliverables

1. Observe fixture commands.

## Checks

{checks}

## Acceptance criteria

1. Inspect the replay receipt.

## Contract test

- **Test file:** `red.sh`
- **Assertions digest:** `{digest}`

## Budget

- **Spend basis:** 10000 tokens for an offline fixture.
- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
""")
        git("add", "--", card, "red.sh")
        git("commit", "-qm", "prepare fixture")

    def replay():
        run = subprocess.run([scripts/"card-test.sh",repo,card,"--timeout","20"],
                             env=env, text=True, capture_output=True)
        receipt = json.loads((repo/"state/card-tests/90-replay.json").read_text())
        expect("receipt HEAD", receipt.get("base_commit") == git("rev-parse","HEAD"), receipt)
        expect("fixture lint", any(row["check"]=="lint" and row["status"]=="PASS" for row in receipt["results"]), receipt)
        return run.returncode, {row["check"]:row for row in receipt["results"]}

    def rows(result, number, status, evidence):
        prefixes = ("check-", "sandbox-check-")
        if (status, evidence) == ("PASS", "expected green, exit 0"):
            # A green that passes in the seat is not run again on the host.
            expect(f"check-{number} not repeated", f"check-{number}" not in result, result.get(f"check-{number}"))
            prefixes = ("sandbox-check-",)
        for prefix in prefixes:
            row = result.get(prefix+str(number), {})
            expect(prefix+str(number), row.get("status") == status and evidence in row.get("reason",""), row or result.get("lint"))

    checks = """- green: .venv/bin/python --version
- red: .venv/bin/other --version
- green: bash -c 'exit 127'
- green: false
- green: true
- red: false"""
    gaps = ("- **Seat gap:** check 1: fixture subscriber interpreter absent\n"
            "- **Seat gap:** check 3: fake availability claim")
    write_card(checks, gaps)
    status, result = replay()
    rows(result, 1, "GAP", "fixture subscriber interpreter absent")
    rows(result, 2, "FAIL", "127")
    rows(result, 3, "FAIL", "127")
    rows(result, 4, "FAIL", "expected green, exit 1")
    rows(result, 5, "PASS", "expected green, exit 0")
    rows(result, 6, "PASS", "expected red, exit 1")
    expect("non-passing replay", status != 0, result)

    write_card("- green: test -n \"$AUTOMETTA_HOME\"\n- red: false", "")
    status, result = replay()
    rows(result, 1, "PASS", "expected green, exit 0")
    expect("clean replay", status == 0, result)
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 287 card-test unavailable dependencies'
