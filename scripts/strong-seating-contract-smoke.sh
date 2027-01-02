#!/usr/bin/env bash
# Frozen contract for stage card 478. One host setting lets frontier workers
# and xhigh effort through strict lint. Without it lint behaves as before.
# Offline: controller homes, cards and repositories are temporary.
#
# Usage: strong-seating-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/478-strong-seating.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "478-strong-seating"
ASTRA = "GPT-6.3 Astra <gpt-6-3-astra@local>"
SOL = "GPT-6.2 Sol <gpt-6-2-sol@local>"
OPUS = "Claude Opus 5.6 <claude-opus-5-6@local>"
FABLE = "Claude Fable 5.2 <claude-fable-5-2@local>"
ROLES = ("Worker", "Verifier", "Fixer", "Referee")

CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-27
- **Worker:** {worker}
- **Verifier:** {verifier}
{meta}
- **Pairing rationale:** {why}
- **Open decisions:** none

## Objective

Count fixtures.

## Deliverables

1. Count.

## Checks

- green: {check}

## Acceptance criteria

1. Verifier: the count is right.

## Contract test

- **Test file:** {test}

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes

## Dispatch envelope

{envelope}
"""


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def seating(line, home="controller"):
    """Write the controller config. None leaves no file."""
    config = Path(home, "config.yaml")
    config.parent.mkdir(exist_ok=True)
    config.unlink(missing_ok=True)
    if line is not None:
        config.write_text("autometta_root: /nowhere\n" + line + "\nexpected_subscribers: 1\n")


def write(worker=SOL, verifier=OPUS, meta="", why="the other family", check="true", test="None", envelope="Return the counts."):
    body = "\n".join(filter(None, ["- **Dispatch:** serial" if "Path claims" not in meta else "", meta]))
    Path("stage-cards/90-example.md").write_text(
        CARD.format(worker=worker, verifier=verifier, meta=body, why=why, check=check, test=test, envelope=envelope))


def lint(label, **fields):
    write(**fields)
    proc = subprocess.run([root / "scripts/card-lint.sh", "--strict", "--json", "stage-cards/90-example.md"],
                          text=True, capture_output=True)
    expect(proc.stdout.strip(), f"{label}: card-lint printed no plan: {proc.stderr.strip()[-300:]}")
    plan = json.loads(proc.stdout)
    expect(proc.returncode == (1 if plan["findings"] else 0), f"{label}: exit {proc.returncode} with {plan['findings']}")
    return [key for key, _ in plan["findings"]], [key for key, _ in plan["notes"]], plan


def is_strong(label, **fields):
    found, notes, _ = lint(label, worker=ASTRA, meta="- **Worker effort:** xhigh", **fields)
    expect((found, notes) == ([], []), f"{label}: expected a silent pass, got {found} and {notes}")


def is_default(label, **fields):
    found, notes, _ = lint(label, worker=ASTRA, meta="- **Worker effort:** xhigh", **fields)
    expect((found, notes) == (["effort"], ["frontier-tier"]),
           f"{label}: expected the effort finding and the frontier-tier note, got {found} and {notes}")


def case_strong():
    """While the setting is on, xhigh in any role and a frontier pin pass in silence."""
    seating("seating: strong")
    for role in ROLES:
        found, notes, _ = lint(role, meta=f"- **{role} effort:** xhigh")
        expect((found, notes) == ([], []), f"{role} effort: expected a silent pass, got {found} and {notes}")
    for label, fields in [("worker", dict(worker=ASTRA)), ("Fable worker", dict(worker=FABLE, verifier="GPT-6.1 Sol <gpt-6-1-sol@local>")),
                          ("verifier", dict(verifier=FABLE)), ("fixer", dict(meta=f"- **Fixer:** {ASTRA}"))]:
        found, notes, _ = lint(label, **fields)
        expect((found, notes) == ([], []), f"frontier {label}: expected a silent pass, got {found} and {notes}")


def case_off():
    """No file, no line, an unreadable file and standard all behave as before."""
    seating(None)
    is_default("no file")
    seating("cost_tolerance: high")
    is_default("no line")
    seating(None)
    Path("controller/config.yaml").mkdir()
    is_default("a config that cannot be read")
    Path("controller/config.yaml").rmdir()
    seating("seating: standard")
    is_default("standard")
    for role in ROLES:
        found, _, _ = lint(role, meta=f"- **{role} effort:** xhigh")
        expect(found == ["effort"], f"standard, {role} effort: expected the effort finding, got {found}")


def case_values():
    """Each row of the card's table of values."""
    for line in ("seating: strong", "seating:strong", 'seating: "strong"', "seating: 'strong'", "seating: strong  # until March",
                 "seating: strong\nseating: standard"):
        seating(line)
        is_strong(line)
    for line in ("seating: standard", 'seating: "standard" # small plan', "  seating: strong", "# seating: strong"):
        seating(line)
        is_default(line)


def case_wrong_value():
    """Any other value is a finding, and lint then uses the default."""
    for line in ("seating: stong", "seating: Strong", "seating:", "seating: high", "seating: strong standard"):
        seating(line)
        found, notes, plan = lint(line, worker=ASTRA, meta="- **Worker effort:** xhigh")
        expect(sorted(found) == ["effort", "seating"] and notes == ["frontier-tier"],
               f"{line}: expected the seating and effort findings, got {found} and {notes}")
        message = dict(plan["findings"])["seating"]
        expect("strong" in message and "standard" in message, f"{line}: the finding does not name both values: {message}")


def case_homes():
    """The setting is read from the controller home that every other tool uses."""
    seating(None)
    seating("seating: strong", home="older")
    os.environ.pop("AUTOMETTA_HOME")
    os.environ["PHAT_CONTROLLER_HOME"] = os.getcwd() + "/older"
    is_strong("PHAT_CONTROLLER_HOME")
    os.environ.pop("PHAT_CONTROLLER_HOME")
    is_default("an empty HOME")
    seating("seating: strong", home=".autometta")
    is_strong("HOME")


def case_kept():
    """Strong seating relaxes nothing else."""
    seating("seating: strong")
    for role in ROLES:
        found, _, _ = lint(role, meta=f"- **{role} effort:** max")
        expect(found == ["effort"], f"{role} effort max: expected the effort finding, got {found}")
    found, _, _ = lint("approved max", meta='- **Worker effort:** max\n- **Effort approved:** operator: "max here"')
    expect(found == [], f"approved max: got {found}")
    for label, fields, want in [
        ("same family", dict(verifier=SOL.replace("6.2", "6.1").replace("6-2", "6-1")), (["pairing"], [])),
        ("fixer in the other family", dict(meta=f"- **Fixer:** {FABLE}"), (["pairing"], [])),
        ("Sol 6.2 verifier", dict(worker=OPUS, verifier=SOL), (["sol-verifier"], [])),
        ("older Astra", dict(worker="GPT-6.2 Astra <gpt-6-2-astra@local>"), ([], ["astra-version"])),
        ("older Fable", dict(verifier="Claude Fable 5.1 <claude-fable-5-1@local>"), ([], ["fable-version"])),
        ("a small worker on the harness core", dict(worker="GPT-6.2 Luna <gpt-6-2-luna@local>", meta="- **Path claims:** scripts/tick.sh"),
         ([], ["worker-tier"])),
        ("a card that tells the worker to commit", dict(envelope="Commit the code before the envelope."), (["worker-commit"], [])),
    ]:
        found, notes, _ = lint(label, **fields)
        expect((found, notes) == want, f"{label}: expected {want}, got {found} and {notes}")


def case_card_test():
    """Card-test lints by the host's setting. Its Checks, on either seat, and the frozen test still see an empty controller home."""
    git = ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local"]
    launcher = Path("launcher")
    launcher.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n')
    launcher.chmod(0o700)
    os.environ["AUTOMETTA_CODEX_BIN"] = str(launcher.absolute())
    Path("frozen.sh").write_text("#!/usr/bin/env bash\n# AUTOMETTA-CONTRACT-""BEGIN card=stage-cards/90-example.md\n"
                                 'test -e "$AUTOMETTA_HOME/config.yaml" || test -e "$PHAT_CONTROLLER_HOME/config.yaml"\n'
                                 "# AUTOMETTA-CONTRACT-""END\n")
    digest = subprocess.run([root / "scripts/check-contract-test-gate.sh", "print", "frozen.sh"], check=True, text=True,
                            capture_output=True).stdout.strip()
    for line, want in (("seating: strong", "PASS"), ("seating: standard", "FAIL"), (None, "FAIL")):
        seating(line)
        write(meta="- **Worker effort:** xhigh", test=f"`frozen.sh`\n- **Assertions digest:** `{digest}`",
              check='test ! -e "$AUTOMETTA_HOME/config.yaml" && test ! -e "$PHAT_CONTROLLER_HOME/config.yaml"')
        subprocess.run([*git, "add", "stage-cards", "frozen.sh"], check=True)
        subprocess.run([*git, "commit", "-qm", "card", "--allow-empty"], check=True)
        subprocess.run([root / "scripts/card-test.sh", ".", "stage-cards/90-example.md"], capture_output=True)
        rows = {row["check"]: row for row in json.loads(Path("state/card-tests/90-example.json").read_text())["results"]}
        expect(rows["lint"]["status"] == want, f"{line}: expected {want}, got {rows['lint']}")
        for check in ("sandbox-check-1", "frozen-test"):
            expect(rows[check]["status"] == "PASS", f"{line}: {check} sees the host's config: {rows[check]}")
        expect("check-1" not in rows, f"{line}: a green that passed in the seat ran again on the host: {rows.get('check-1')}")


def case_isolated():
    """The two smokes that assert the default ignore the host's own setting."""
    seating("seating: strong")
    for name in ("card-lint-smoke.sh", "tier-checks-contract-smoke.sh"):
        proc = subprocess.run(["bash", root / "scripts" / name], capture_output=True, text=True)
        expect(proc.returncode == 0, f"{name} exits {proc.returncode} on a host with strong seating: {proc.stderr.strip()[-200:]}")


def case_guidance():
    """The definition is in one place, and both skills send the author there at the step it changes."""
    def passage(path, start, end):
        text = (root / path).read_text()
        expect(text.count(start) == 1, f"{path}: {start.strip()!r} is not there once")
        return " ".join(text.split(start, 1)[1].split(end, 1)[0].split())

    text = passage("docs/dispatch-contract.md", "\n### Strong seating\n", "\n## ")
    for term in ("`seating: strong`", "`seating: standard`", "`config.yaml`", "`max`", "operator"):
        expect(term in text, f"docs/dispatch-contract.md: the section does not say {term}")
    row = passage("docs/dispatch-contract.md", "\n| `Effort approved` |", "\n")
    expect("(#strong-seating)" in row, "docs/dispatch-contract.md: the Effort approved row does not name the exception")
    link = "(../../docs/dispatch-contract.md#strong-seating)"
    text = passage("skills/autometta-run-design/SKILL.md", "\n## 2. Pairing\n", "\n## 3. ")
    for term in (link, "`seating: strong`", "`max`", "cross-family"):
        expect(term in text.split("**Strong seating.**", 1)[-1] and "**Strong seating.**" in text,
               f"run-design section 2: the strong seating passage does not say {term}")
    for start in ("**Effort tops out at `high`", "**Place Fable and Astra by role"):
        expect(text.count(start) == 1, f"run-design section 2: {start!r} is not there once")
        rule = text.split(start, 1)[1].split(" **", 1)[0]
        expect("standard seating" in rule, f"run-design section 2: the rule {start!r} does not say that it is for standard seating")
    skill = "skills/autometta-card-review/SKILL.md"
    expect(link in passage(skill, "\n## Preparation must earn its cost\n", "\n### "), f"{skill}: the readiness model bullet has no link")
    text = passage(skill, "\n## 4. Lint, then queue\n", "\n## ")
    expect("strong seating" in text.lower(), f"{skill}: section 4 does not name strong seating")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: {NAME}: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for key in [key for key in os.environ if key.startswith("GIT_")]:
    del os.environ[key]
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                          GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
        os.chdir(tmp)
        Path("stage-cards").mkdir()
        subprocess.run(["git", "init", "-q", "-b", "dev"], check=True)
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
printf 'PASS: 478-strong-seating\n'
