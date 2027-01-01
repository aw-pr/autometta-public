#!/usr/bin/env bash
# The Preparation field and the size of the neighbour-checks note in card-lint.
# Offline: every card and history is written to a temporary repository.
#
# Usage: card-preparation-field-contract-smoke.sh [case...]
# AUTOMETTA-CONTRACT-NONE reason=made in chat on the operator's word of 31 December 2026, with no stage card
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
ME = "90-example"
TOOL = "scripts/tool.sh"
GIT = ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false"]
ADVICE = "Rehearse these once before queueing. Add one to Checks only if it guards something this change could break."

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-31
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Pairing rationale:** the other family
- **Open decisions:** none
{meta}

## Objective

Count fixtures.

## Deliverables

Count the fixtures.

## Checks

- green: true

## Acceptance criteria

1. Verifier: the count is right.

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


def git(*args):
    subprocess.run([*GIT, *args], check=True, capture_output=True)


def land(stage, *names):
    for name in names:
        Path("scripts", name).write_text("true\n")
    rows = "\n".join(f"- green: bash scripts/{name}" for name in names)
    Path(f"stage-cards/{stage}.md").write_text(f"# Stage card\n\n## Checks\n\n{rows}\n\n## Budget\n")
    with open(TOOL, "a") as handle:
        handle.write(f"# {stage}\n")
    git("add", "-A")
    git("commit", "-qm", f"{stage}: a change")


def lint(preparation=None, claims=TOOL, field="Path claims"):
    meta = f"- **{field}:** {claims}"
    if field == "Scope":
        meta += "\n- **Dispatch:** serial"
    if preparation is not None:
        meta += f"\n- **Preparation:** {preparation}"
    Path(f"stage-cards/{ME}.md").write_text(CARD.format(meta=meta))
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", f"stage-cards/{ME}.md"], text=True, capture_output=True)
    expect(proc.stdout, f"lint printed no plan: {proc.stderr}")
    plan = json.loads(proc.stdout)
    expect(proc.returncode == int(bool(plan["findings"])), f"lint exits {proc.returncode} with findings {plan['findings']}")
    return plan


def neighbour_notes(plan):
    return [message for key, message in plan["notes"] if key == "neighbour-checks"]


def case_allowed_values():
    plan = lint()
    expect(plan["findings"] == [] and plan.get("preparation") is None, f"absent: {plan}")
    for value in ("small", "standard", "full"):
        plan = lint(value)
        expect(plan["findings"] == [] and plan["preparation"] == value, f"{value}: {plan}")


def case_wrong_value():
    for value in ("tiny", "Small", "small, full", ""):
        plan = lint(value)
        expect(plan["findings"] == [["preparation", "choose small, standard or full for Preparation"]], f"{value!r}: {plan['findings']}")
        expect(plan.get("preparation") is None, f"{value!r}: the plan carries it: {plan}")


def case_unfilled_template_line():
    line = next(line for line in (root / "templates/stage-card.md").read_text().splitlines() if line.startswith("- **Preparation:** "))
    findings = lint(line.removeprefix("- **Preparation:** "))["findings"]
    expect([key for key, _ in findings] == ["placeholder"], f"unfilled: {findings}")


def case_never_small():
    for path in ("scripts/tick.sh", "scripts/add-stage.sh", "scripts/budget.sh", "scripts/check-contract-test-gate.sh",
                 "scripts/auth-route.sh", "op-refs.sh", "scripts/install-guards.sh", "scripts/publish-guard-strict-scan.sh",
                 "schemas/budget.json", "schemas",
                 "scripts/hooks/escalation-context.py", "scripts/git-hooks/pre-push", "scripts"):
        for field in ("Path claims", "Scope"):
            findings = lint("small", f"{TOOL}, {path}", field)["findings"]
            want = f"'{os.path.normpath(path)}' is never a small change; choose standard or full for Preparation"
            expect(findings == [["preparation", want]], f"{field} {path}: {findings}")
    for value in (None, "standard", "full"):
        expect(lint(value, "scripts/tick.sh")["findings"] == [], f"{value}: the tick is refused")
    for path in ("scripts/tick.sh.md", "scripts/tick-profile.sh", "scripts/publish-guard-strict-smoke.sh", "schemas-old/a.json", "docs/tick-loop.md"):
        expect(lint("small", path)["findings"] == [], f"{path}: an ordinary claim is refused")


def case_neighbour_note():
    land("11-first", *(f"{letter}-smoke.sh" for letter in "abcdef"))
    for value in (None, "standard", "full"):
        found = neighbour_notes(lint(value))
        expect(len(found) == 1 and "f-smoke.sh (11). " + ADVICE in found[0] and " more" not in found[0], f"six, {value}: {found}")
        expect("Add to Checks, or name" not in found[0], f"six, {value}: the old instruction is there: {found}")
    land("12-second", "h-smoke.sh", "g-smoke.sh")
    land("13-third", "h-smoke.sh")
    found = neighbour_notes(lint())
    want = ", ".join(["scripts/h-smoke.sh (13, 12)", *(f"scripts/{letter}-smoke.sh (11)" for letter in "abcde")])
    expect(found == [f"{TOOL}: {want} and 2 more. {ADVICE}"], f"eight: {found}")
    expect(neighbour_notes(lint("small")) == [], "a small card gets the note")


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
            print(f"FAIL: card-preparation-field: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
        os.chdir("/")
sys.exit(int(failed))
PY
printf 'PASS: card-preparation-field\n'
