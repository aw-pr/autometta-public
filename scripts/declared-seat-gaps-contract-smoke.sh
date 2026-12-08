#!/usr/bin/env bash
# Usage: declared-seat-gaps-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/248-declared-seat-gaps.md
python3 -IB - "$root" "${1:-}" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
only = sys.argv[2]
CAUSE = "no tmux socket in the Codex sandbox"
SEAT_ONLY_FAIL = 'test -z "$SEAT"'
HOST_ONLY_FAIL = 'test -n "$SEAT"'


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Subscriber:
    def __init__(self, work):
        self.work = work
        self.repo = work / "subscriber"
        self.repo.mkdir()
        (self.repo / "stage-cards").mkdir()
        (self.repo / "state").mkdir()
        (self.repo / "AGENTS.md").write_text("# Agents\n")
        (self.repo / "state/state.yaml").write_text("current_stage: null\nstages: []\n")
        (self.repo / ".gitignore").write_text("state/\n")
        stub = work / "codex-seat"
        stub.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\n'
                        'SEAT=sandbox; export SEAT\nexec "$@"\n')
        stub.chmod(0o700)
        home = work / "home"
        home.mkdir()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(home), AUTOMETTA_HOME=str(home),
                        PHAT_CONTROLLER_HOME=str(home), AUTOMETTA_CODEX_BIN=str(stub),
                        PROPOSALS_LEDGER_PATH=str(home / "empty.jsonl"), TMPDIR=str(work),
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        AUTOMETTA_CLAUDE_LIVE_READ="0", AUTOMETTA_CODEX_LIVE_READ="0")
        (home / "empty.jsonl").touch()
        self.git("init", "-q", "-b", "dev")
        self.git("add", "-A")
        self.git("commit", "-qm", "base")

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=fixture", "-c", "user.email=fixture@local",
                        "-c", "core.hooksPath=/dev/null", *args],
                       cwd=self.repo, env=self.env, check=True, capture_output=True)

    def card(self, stage, checks, gaps=()):
        path = self.repo / f"stage-cards/{stage}.md"
        metadata = "".join(f"- **Seat gap:** {gap}\n" for gap in gaps)
        path.write_text(
            f"# Stage card {stage.split('-')[0]}: fixture\n\n## Metadata\n\n"
            "- **Authored:** 2026-12-08\n"
            "- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>\n"
            "- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
            "- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n"
            f"- **Base branch:** dev\n- **Run branch:** autometta/{stage}\n"
            "- **Path claims:** docs/a.md\n"
            f"{metadata}"
            "- **Dispatch:** serial\n- **Pairing rationale:** cross-family fixture.\n"
            "- **Open decisions:** none\n\n"
            "## Surfacing concern\n\nFixture.\n\n## Objective\n\nChange one file.\n\n"
            "## Inputs (read these in your own context)\n\n- `AGENTS.md`\n\n"
            "## Deliverables\n\n1. `docs/a.md`: change it.\n\n## Constraints\n\n- None.\n\n"
            "## Checks\n\n" + "".join(f"- green: {c}\n" for c in checks) + "\n"
            "## Acceptance criteria\n\n1. Prose only.\n\n"
            "## Contract test\n\n- **Test file:** None\n- **Assertions digest:** None\n\n"
            "## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n\n"
            f"## Dispatch envelope\n\nWrite `state/envelopes/{stage}.json`.\n")
        self.git("add", "-A")
        self.git("commit", "-qm", stage)
        return path

    def run(self, argv):
        return subprocess.run([str(a) for a in argv], cwd=self.repo, env=self.env,
                              capture_output=True, text=True, timeout=180)

    def card_test(self, card):
        result = self.run([root / "scripts/card-test.sh", self.repo, card, "--timeout", "30"])
        stage = card.stem
        receipt = json.loads((self.repo / f"state/card-tests/{stage}.json").read_text())
        rows = {row["check"]: row for row in receipt["results"]}
        return result.returncode, rows

    def lint(self, card):
        result = self.run([root / "scripts/card-lint.sh", "--strict", card])
        return result.returncode, result.stdout + result.stderr

    def add_stage(self, card):
        result = self.run([root / "scripts/add-stage.sh", self.repo, card])
        require(result.returncode == 0, f"add-stage refused {card.name}: {result.stderr or result.stdout}")
        return result.stdout + result.stderr


def status(rows, check):
    require(check in rows, f"receipt has no {check} row: {sorted(rows)}")
    return rows[check]["status"]


def case_declared_gap(s):
    card = s.card("10-declared", ["true", SEAT_ONLY_FAIL], [f"check 2: {CAUSE}"])
    code, out = s.lint(card)
    require(code == 0 and "seat-gap" not in out, f"lint rejected a valid seat gap: {out}")
    rc, rows = s.card_test(card)
    require(status(rows, "check-2") == "PASS", f"host check-2 not PASS: {rows['check-2']}")
    require(status(rows, "sandbox-check-1") == "PASS", f"undeclared passing sandbox check changed: {rows['sandbox-check-1']}")
    require(status(rows, "sandbox-check-2") == "GAP", f"declared gap not recorded as GAP: {rows['sandbox-check-2']}")
    require(CAUSE in rows["sandbox-check-2"]["reason"], f"GAP reason does not carry the cause: {rows['sandbox-check-2']}")
    require(not [r for r in rows.values() if r["status"] == "FAIL"], f"receipt has a FAIL: {rows}")
    require(rc == 0, f"card-test exit {rc} with only a declared gap")
    out = s.add_stage(card)
    require("WARN card-test" not in out, f"add-stage warned on a declared gap: {out}")


def case_undeclared_fail(s):
    card = s.card("11-undeclared", ["true", SEAT_ONLY_FAIL])
    rc, rows = s.card_test(card)
    require(status(rows, "sandbox-check-2") == "FAIL", f"undeclared sandbox failure not FAIL: {rows['sandbox-check-2']}")
    require(rc != 0, "card-test exit 0 with an undeclared FAIL")
    out = s.add_stage(card)
    require("WARN card-test: 11-undeclared" in out, f"add-stage did not warn on an undeclared FAIL: {out}")


def case_gap_passes(s):
    card = s.card("12-gap-passes", ["true", "true"], [f"check 2: {CAUSE}"])
    rc, rows = s.card_test(card)
    require(status(rows, "sandbox-check-2") == "PASS", f"a declared gap that passes is not PASS: {rows['sandbox-check-2']}")
    require(rc == 0, f"card-test exit {rc}")
    out = s.add_stage(card)
    require("WARN card-test" not in out, f"add-stage warned on an all-passing receipt: {out}")


def case_host_not_covered(s):
    card = s.card("13-host", ["true", HOST_ONLY_FAIL], [f"check 2: {CAUSE}"])
    rc, rows = s.card_test(card)
    require(status(rows, "check-2") == "FAIL", f"a seat gap excused a host check: {rows['check-2']}")
    require(status(rows, "sandbox-check-2") == "PASS", f"sandbox check-2 not PASS: {rows['sandbox-check-2']}")
    require(rc != 0, "card-test exit 0 with a host FAIL")
    out = s.add_stage(card)
    require("WARN card-test: 13-host" in out, f"add-stage did not warn on a host FAIL beside a declared gap: {out}")


def case_two_gaps(s):
    card = s.card("14-two", [SEAT_ONLY_FAIL, "true", SEAT_ONLY_FAIL],
                  [f"check 1: {CAUSE}", "check 3: no PyPI access"])
    rc, rows = s.card_test(card)
    require(status(rows, "sandbox-check-1") == "GAP" and status(rows, "sandbox-check-3") == "GAP",
            f"two declared gaps not both GAP: {rows}")
    require("no PyPI access" in rows["sandbox-check-3"]["reason"], "second gap's cause not in its reason")
    require(rc == 0, f"card-test exit {rc}")


def case_lint_grammar(s):
    good = [("spaces", ["  check   2 :   " + CAUSE])]
    bad = [("range", ["check 9: " + CAUSE]),
           ("zero", ["check 0: " + CAUSE]),
           ("word", ["check two: " + CAUSE]),
           ("no-cause", ["check 2:"]),
           ("blank-cause", ["check 2:    "]),
           ("no-check", ["2: " + CAUSE]),
           ("duplicate", ["check 2: " + CAUSE, "check 2: no PyPI access"])]
    for n, (name, gaps) in enumerate(good + bad, 20):
        card = s.card(f"{n}-lint-{name}", ["true", SEAT_ONLY_FAIL], gaps)
        code, out = s.lint(card)
        errors = [line for line in out.splitlines() if line.startswith("card-lint: ERROR")]
        gap_errors = [line for line in errors if ": seat-gap: " in line]
        if name == "spaces":
            require(code == 0 and not errors, f"lint rejected a seat gap with extra spaces: {out}")
        else:
            require(code != 0 and len(gap_errors) == 1 and len(errors) == 1,
                    f"lint {name}: want exactly one seat-gap ERROR and no other, got: {out}")


def case_template(s):
    text = (root / "templates/stage-card.md").read_text()
    require("**Seat gap:**" in text, "template does not document the Seat gap line")
    require("GAP" in text, "template does not say card-test records GAP")


cases = dict(declared_gap=case_declared_gap, undeclared_fail=case_undeclared_fail,
             gap_passes=case_gap_passes, host_not_covered=case_host_not_covered,
             two_gaps=case_two_gaps, lint_grammar=case_lint_grammar, template=case_template)
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as temp:
            run_case(Subscriber(Path(temp).resolve()))
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: 248-declared-seat-gaps: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 248-declared-seat-gaps\n'
