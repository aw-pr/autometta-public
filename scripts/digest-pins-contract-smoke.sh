#!/usr/bin/env bash
# Frozen contract test for stage card 418: strict lint finds every test that
# pins the digest of a frozen test the card amends. Offline, synthetic repo.
# Run one case with: $0 <case>.
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/418-digest-pins.md
python3 -I - "$(dirname "$0")/.." "$@" <<'PY'
import json, os, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1]).resolve()
gate, lint = root / "scripts/check-contract-test-gate.sh", root / "scripts/card-lint.sh"
case = ""

def fail(reason):
    sys.exit(f"FAIL: 418-digest-pins: {case}: {reason}")

BEGIN, END = "# AUTOMETTA-CONTRACT-" + "BEGIN card=", "# AUTOMETTA-CONTRACT-" + "END"
CARD, OWN = "stage-cards/90-change.md", "scripts/own-contract-smoke.sh"
AMENDED, AMENDED_CARD = "scripts/amended-contract-smoke.sh", "stage-cards/50-amended.md"
PIN, PIN_CARD = "scripts/pin-contract-smoke.sh", "stage-cards/60-pin.md"
FAR, FAR_CARD = "scripts/far-contract-smoke.sh", "stage-cards/70-far.md"
HELPER = "scripts/lib/pins.txt"

class Repo:
    def __init__(self, tmp):
        self.path = Path(tmp).resolve() / "repo"
        self.path.mkdir()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.path.parent), GIT_CONFIG_NOSYSTEM="1",
                        AUTOMETTA_HOME=str(self.path.parent / "home"), PHAT_CONTROLLER_HOME=str(self.path.parent / "home"))
        subprocess.run(["git", "init", "-q", str(self.path)], check=True, env=self.env)
        self.digest = {}
        self.frozen(AMENDED, AMENDED_CARD, "test 1 = 1")
        self.frozen(PIN, PIN_CARD, f'expected={self.digest[AMENDED]}')
        self.put("scripts/helper.sh", "exit 0\n")

    def put(self, path, text):
        target = self.path / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)

    def frozen(self, path, owner, body, outside=""):
        self.put(path, f'#!/bin/sh\n{outside}\ntouch "$HOME/executed"\n{BEGIN}{owner}\n{body}\n{END}\n')
        printed = subprocess.run([gate, "print", self.path / path], capture_output=True, text=True, env=self.env)
        if printed.returncode:
            fail(f"fixture {path}: {printed.stderr.strip()}")
        self.digest[path] = printed.stdout.strip()
        if owner != CARD:
            self.put(owner, f"## Contract test\n\n- **Test file:** {path}\n- **Assertions digest:** `{self.digest[path]}`\n")

    def lint(self, claims, checks, field="Path claims", own="test 2 = 2", plain=False):
        self.frozen(OWN, CARD, own)
        depends = "- **Depends on:** 40-before\n" if field == "Scope" else ""
        rows = "".join(f"- green: {check}\n" for check in checks)
        self.put(CARD, f"""# Stage card 90: fixture

## Metadata

- **Worker:** Claude Fixture
- **Verifier:** Codex Fixture
- **Base branch:** dev
- **Run branch:** autometta/90-change
- **Dispatch:** serial
{depends}- **{field}:** {", ".join([OWN, *claims])}
- **Open decisions:** none

## Surfacing concern

A digest moves.

## Objective

Amend a frozen test.

## Inputs

- `scripts/helper.sh`

## Deliverables

1. `{OWN}` passes.

## Constraints

None.

## Checks

- red: bash {OWN}
{rows}
## Acceptance criteria

1. The test passes.

## Contract test

- **Test file:** {OWN}
- **Assertions digest:** `{self.digest[OWN]}`

## Budget

- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 10 minutes
""")
        if plain:
            return subprocess.run([lint, CARD], cwd=self.path, env=self.env, capture_output=True, text=True)
        result = subprocess.run([lint, "--strict", "--json", CARD], cwd=self.path, env=self.env,
                                capture_output=True, text=True)
        if (self.path.parent / "executed").exists():
            fail("lint ran a test it was reading")
        try:
            self.plan = json.loads(result.stdout)
            findings = self.plan["findings"]
        except (ValueError, KeyError):
            fail(f"no plan from lint: {result.stderr.strip()[:200]}")
        if (result.returncode == 0) != (not findings):
            fail(f"exit {result.returncode} with findings {findings}")
        return findings

def clean(label, findings):
    if findings:
        fail(f"{label}: want no finding, got {findings}")

def refused(label, findings, *wanted):
    """One digest-pins finding per wanted tuple of words, and nothing else."""
    if len(findings) != len(wanted) or any(check != "digest-pins" for check, _ in findings):
        fail(f"{label}: want {len(wanted)} digest-pins finding(s), got {findings}")
    for words in wanted:
        if sum(all(word in message for word in words) for _, message in findings) != 1:
            fail(f"{label}: no single finding names {', '.join(words)}: {findings}")

AMEND = [AMENDED, AMENDED_CARD]
RUN = [f"bash {AMENDED}"]

def missed(repo):
    # Card 364: neither its author, its cold reader nor its verifier looked.
    refused("a pin the card does not mention", repo.lint(AMEND, RUN), (PIN, AMENDED, PIN_CARD, "Checks"))
    clean("the complete card", repo.lint(AMEND + [PIN, PIN_CARD], RUN + [f"bash {PIN}"]))

def shared(repo):
    # One file pins two amended tests: one finding that names both and all it lacks.
    repo.frozen(FAR, FAR_CARD, "test 4 = 4")
    repo.frozen(PIN, PIN_CARD, f"expected={repo.digest[AMENDED]}", outside=f"other={repo.digest[FAR]}")
    both, run = AMEND + [FAR, FAR_CARD], RUN + [f"bash {FAR}"]
    refused("one pin of two amended tests", repo.lint(both, run), (PIN, AMENDED, FAR, PIN_CARD, "Checks"))
    clean("the complete card", repo.lint(both + [PIN, PIN_CARD], run + [f"bash {PIN}"]))

def advisory(repo):
    done = repo.lint(AMEND, RUN, plain=True)
    lines = [line for line in (done.stdout + done.stderr).splitlines() if "digest-pins" in line]
    if done.returncode or len(lines) != 1 or "WARN" not in lines[0] or PIN not in lines[0]:
        fail(f"without --strict: exit {done.returncode}, want 0 and one WARN naming {PIN}: {lines}")

def half(repo):
    pin = [PIN, PIN_CARD]
    refused("claimed, not in Checks", repo.lint(AMEND + pin, RUN), (PIN, AMENDED, "Checks"))
    refused("in Checks, not claimed", repo.lint(AMEND + [PIN_CARD], RUN + [f"bash {PIN}"]), (PIN, AMENDED, "claim"))
    refused("its owner not claimed", repo.lint(AMEND + [PIN], RUN + [f"bash {PIN}"]), (PIN, AMENDED, PIN_CARD))
    clean("claimed, owner claimed and in Checks", repo.lint(AMEND + pin, RUN + [f"bash {PIN} some-case"]))

def scope_line(repo):
    refused("a serial dependant's Scope line", repo.lint(AMEND, RUN, field="Scope"), (PIN, AMENDED))
    clean("a complete Scope line", repo.lint(AMEND + [PIN, PIN_CARD], RUN + [f"bash {PIN}"], field="Scope"))

def in_turn(repo):
    # Following the first pin moves the pin's own digest, which another test holds.
    repo.frozen(FAR, FAR_CARD, f"expected={repo.digest[PIN].split(':')[1]}")
    first = AMEND + [PIN, PIN_CARD]
    refused("the pin of a pin", repo.lint(first, RUN + [f"bash {PIN}"]), (FAR, PIN, FAR_CARD))
    refused("both at once", repo.lint(AMEND, RUN), (PIN, AMENDED), (FAR, PIN))
    clean("the whole chain", repo.lint(first + [FAR, FAR_CARD], RUN + [f"bash {PIN}", f"bash {FAR}"]))

def outside_block(repo):
    # A digest held outside the frozen block moves no digest of its own.
    repo.frozen(PIN, PIN_CARD, "test 3 = 3", outside=f"expected={repo.digest[AMENDED]}")
    refused("a pin outside the block", repo.lint(AMEND, RUN), (PIN, AMENDED))
    clean("its owner may stay unclaimed", repo.lint(AMEND + [PIN], RUN + [f"bash {PIN}"]))

def helper(repo):
    (repo.path / PIN).unlink()
    repo.put(HELPER, repo.digest[AMENDED] + "\n")
    refused("a pin in a file that is no test", repo.lint(AMEND, RUN), (HELPER, AMENDED))
    clean("claimed through its directory", repo.lint(AMEND + ["scripts/lib/"], RUN))
    repo.frozen(PIN, PIN_CARD, f"expected={repo.digest[AMENDED]}")
    (repo.path / HELPER).unlink()
    clean("a test and its owner claimed through theirs",
          repo.lint([AMENDED, "scripts", "stage-cards/"], RUN + [f"bash {PIN}"]))

def not_amending(repo):
    clean("the smoke is claimed, its owner card is not", repo.lint([AMENDED], RUN))
    clean("the owner card is claimed, its smoke is not", repo.lint([AMENDED_CARD], []))

def skipped(repo):
    (repo.path / PIN).unlink()
    repo.put("docs/note.md", repo.digest[AMENDED] + "\n")
    (repo.path / "scripts/link.txt").symlink_to("../docs/note.md")
    repo.put("scripts/locked.txt", repo.digest[AMENDED] + "\n")
    (repo.path / "scripts/locked.txt").chmod(0)
    clean("a symlink and an unreadable file", repo.lint(AMEND, RUN))
    want = {"checks", "criterion_commands", "findings", "host_access", "inputs", "notes", "requires_fields",
            "seat_gaps", "test_file", "verifier", "worker"}
    if not want <= set(repo.plan):
        fail(f"the plan lost a key: {sorted(repo.plan)}")

def records(repo):
    (repo.path / PIN).unlink()
    repo.put("stage-cards/60-pin.md", f"Digest after: `{repo.digest[AMENDED]}`.\n")
    repo.put("docs/note.md", repo.digest[AMENDED] + "\n")
    clean("a card and a document that record the digest", repo.lint(AMEND, RUN))
    clean("the card's own test", repo.lint(AMEND, RUN, own=f"before={repo.digest[AMENDED]}"))

cases = [missed, shared, advisory, half, scope_line, in_turn, outside_block, helper, not_amending, skipped, records]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for name in chosen:
    case = name
    match = [entry for entry in cases if entry.__name__ == name]
    if not match:
        fail("no such case")
    with tempfile.TemporaryDirectory() as tmp:
        match[0](Repo(tmp))
print(f"PASS: 418-digest-pins ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
