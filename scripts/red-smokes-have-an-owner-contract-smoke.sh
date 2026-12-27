#!/usr/bin/env bash
# Usage: red-smokes-have-an-owner-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/474-red-smokes-have-an-owner.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset GAP_FIXTURE_ABSENT
export GAP_FIXTURE_SET=yes
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import re
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
BASELINE = root / "scripts/batch-baseline.sh"
LIST = "scripts/known-red-smokes.tsv"
WORDS = "yes you can change any frozen tests as you see fir in this run."
LISTED = [
    ("scripts/cwd-independence-smoke.sh", "ledger", "card 122",
     "Its dry run reads state/state.yaml, which is never committed. It passes in a subscriber checkout and in a run worktree."),
    ("scripts/dependency-graph-smoke.sh", "python:jsonschema", "operator",
     "One schema case imports jsonschema. Install scripts/requirements-core.txt for the python3 on PATH."),
    ("scripts/sdk-cache-smoke.sh", "env:ANTHROPIC_API_KEY", "operator",
     "It makes two paid API calls, so it runs only by hand with a key."),
    ("scripts/sdk-pin-smoke.sh", "python:claude_agent_sdk", "operator",
     "It checks that this host has the pinned SDK. Install scripts/requirements-sdk.txt for the python3 on PATH."),
    ("scripts/superseded-status-smoke.sh", "none", "operator",
     "It allows no script but alert-statuses.sh to name the failed statuses, and later state logic does. "
     "Whether to narrow that check is undecided. It also imports jsonschema."),
]
# Smoke, the commit that overtook it, digest before, digest after, the cards that declare it.
AMENDED = (
    ("scripts/run-totals-smoke.sh", "158d2af0",
     "sha256:3813413029943ee682629e2ce52716b253a73c701c987469562f2014246aa203",
     "sha256:5f0db75b47b729298072c119f259231d5060bb1b5b6a155e9586b7bbee8dbd11",
     ("151-the-run-totals-tick-above-the-table",)),
    ("scripts/dependency-graph-smoke.sh", "b3aa7424",
     "sha256:f540c3557c277689089b7ee01e2baada0731df83fe88fb906b241a4588209098",
     "sha256:5d9494165a26ef4948d7279a9202fb7fb34e2fb505ab472e48e8da901027d14b",
     ("142-dependency-readiness-has-evidence", "143-stage-cards-declare-all-their-prerequisites",
      "144-the-operator-can-inspect-the-dependency-graph")),
)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          text=True, capture_output=True, check=True, timeout=60).stdout.strip()


def fixture(name, smokes, listed):
    """SMOKES maps a short name to its exit; a None exit is a smoke the baseline does not select."""
    repo = scratch / name
    (repo / "scripts").mkdir(parents=True)
    for smoke, code in smokes.items():
        mark = "NONE reason=fixture" if code is None else "BEGIN card=stage-cards/01-x.md"
        (repo / f"scripts/{smoke}-smoke.sh").write_text(
            f'#!/bin/bash\n# AUTOMETTA-CONTRACT-{mark}\necho ran >>"{scratch / name}.ran"\nexit {code or 0}\n')
    if listed is not None:
        (repo / LIST).write_text(listed)
    git(repo, "init", "-q")
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", "base")
    return repo


def row(smoke, need="none", owner="card 12", reason="A fixture reason."):
    return "\t".join((f"scripts/{smoke}-smoke.sh", need, owner, reason)) + "\n"


def baseline(repo):
    return subprocess.run(["bash", str(BASELINE), str(repo)], cwd=scratch, stdin=subprocess.DEVNULL,
                          text=True, capture_output=True, timeout=300)


def lines_for(result, smoke):
    return [line for line in result.stdout.splitlines() if line.startswith("- ") and f"`scripts/{smoke}-smoke.sh`" in line]


def says(result, smoke, *words):
    found = lines_for(result, smoke)
    require(len(found) == 1 and all(word in found[0] for word in words), f"{smoke}: {found}, expected one line with {words}")
    if "NOT RECORDED" not in words:
        require("NOT RECORDED" not in found[0], f"{smoke}: {found[0]}")


def case_accounts_for_reds():
    smokes = {"unlisted": 1, "owed": 3, "ledger": 1, "nomodule": 1, "hasmodule": 1, "nokey": 1, "haskey": 1,
              "repaired": 0, "green": 0, "byhand": None}
    listed = "# a comment\n\n" + (row("owed", reason="Waits for a repair.") + row("ledger", "ledger") + row("nomodule", "python:gap_fixture_absent", "operator")
              + row("hasmodule", "python:json", "operator") + row("nokey", "env:GAP_FIXTURE_ABSENT", "operator")
              + row("haskey", "env:GAP_FIXTURE_SET", "operator") + row("repaired") + row("byhand"))
    result = baseline(fixture("accounts", smokes, listed))
    require(result.returncode == 0, f"a complete baseline exits {result.returncode}: {result.stderr.strip()[-200:]}")
    says(result, "unlisted", "NOT RECORDED")
    says(result, "owed", "recorded", "card 12", "Waits for a repair.")
    for smoke in ("ledger", "nomodule", "nokey"):
        says(result, smoke, "recorded")
    says(result, "hasmodule", "NOT RECORDED", "python:json")
    says(result, "haskey", "NOT RECORDED", "env:GAP_FIXTURE_SET")
    says(result, "repaired", "ready to remove")
    says(result, "byhand", "not run", "card 12")
    require(not lines_for(result, "green"), "a green smoke that is not listed is reported")


def case_table_stays():
    smokes = {"a": 0, "b": 1}
    plain = baseline(fixture("plain", smokes, None))
    listed = baseline(fixture("listed", smokes, row("b")))
    table = re.compile(r"^\| `(\S+)` \| (\d+) \|$", re.M)
    want = [("scripts/a-smoke.sh", "0"), ("scripts/b-smoke.sh", "1")]
    require(table.findall(plain.stdout) == want and table.findall(listed.stdout) == want, "the table of exits changed")
    require(plain.returncode == 0 and not lines_for(plain, "b") and plain.stdout.rstrip().endswith("| 1 |"),
            f"a repository without the list gets something after its table: {plain.stdout[-200:]!r}")


def case_refuses_a_bad_list():
    for number, (label, listed, word) in enumerate((
            ("no reason", row("a", reason=""), "line 1"), ("three fields", "scripts/a-smoke.sh\tnone\tcard 12\n", "line 1"),
            ("five fields", row("a").rstrip("\n") + "\tmore\n", "line 1"), ("no owner", row("a", owner=""), "line 1"),
            ("no module name", row("a", "python:"), "python:"), ("a bad module name", row("a", "python:json; x"), "json; x"),
            ("no variable name", row("a", "env:"), "env:"), ("a bad variable name", row("a", "env:1-KEY"), "1-KEY"), ("a vague owner", row("a", owner="somebody"), "somebody"),
            ("an unknown need", row("a", "weather"), "weather"), ("an absent smoke", "# x\n" + row("gone"), "line 2"),
            ("a smoke listed twice", row("a") + row("a"), "line 2"))):
        repo = fixture(f"bad-{number}", {"a": 1}, listed)
        result = baseline(repo)
        require(result.returncode == 2 and LIST in result.stderr and word in result.stderr and not result.stdout,
                f"{label}: exit {result.returncode}, expected 2 naming the list and {word!r}: {result.stderr.strip()[-200:]}")
        require(not Path(f"{repo}.ran").exists(), f"{label}: smokes ran before the list was refused")


def case_committed_list():
    repo = fixture("committed", {"a": 1}, "")
    (repo / LIST).write_text(row("a"))
    says(baseline(repo), "a", "NOT RECORDED")


def case_real_list():
    path = root / LIST
    require(path.is_file(), f"{LIST} is missing")
    listed = path.read_text(encoding="utf-8")
    rows = [tuple(line.split("\t")) for line in listed.splitlines() if line.strip() and not line.startswith("#")]
    require(rows == LISTED, f"{LIST} holds other rows than the card's: {sorted(set(rows) ^ set(LISTED))[:2]}")
    names = [row[0] for row in rows]
    for name in names:
        require((root / name).is_file(), f"{LIST} names {name}, which does not exist")
    smokes = {Path(name).name.removesuffix("-smoke.sh"): 1 for name in names}
    result = baseline(fixture("real", {**smokes, "zz-fixture": 0}, listed))
    require(result.returncode == 0, f"batch-baseline refuses the real list: {result.stderr.strip()[-200:]}")


def case_owners():
    for smoke, cause, old, new, cards in AMENDED:
        gate = subprocess.run(["bash", "scripts/check-contract-test-gate.sh", "print", smoke], cwd=root,
                              text=True, capture_output=True, timeout=60)
        require(gate.stdout.strip() == new, f"{smoke} digest {gate.stdout.strip()}, expected {new}")
        for card in cards:
            text = (root / f"stage-cards/{card}.md").read_text(encoding="utf-8")
            declared = re.findall(r"^- \*\*Assertions digest:\*\* `?(sha256:[0-9a-f]{64})`?$", text, re.M)
            require(declared == [new], f"{card} declares {declared}, expected {new}")
            note = re.search(r"^## Amendment, \d{1,2} \w+ \d{4}\n\n((?:(?!^## ).)+)\Z", text, re.M | re.S)
            require(note and all(word in note[1] for word in ("474", cause, old, new, WORDS)),
                    f"{card} does not end with a dated amendment naming card 474, {cause}, the operator's words and both digests")



cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
        print("PASS", name)
    except (AssertionError, ValueError, OSError, subprocess.SubprocessError) as error:
        failed = True
        print(f"FAIL: 474-red-smokes-have-an-owner: {name}: {error}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 474-red-smokes-have-an-owner\n'
