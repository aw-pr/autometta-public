#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=operator-approved tuning change; no stage card freezes it
# Usage: merged-checks-reuses-sweep-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AI_QUOTA_DIR="$scratch/quota" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AI_QUOTA_DIR"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import re
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
MARK = "AUTOMETTA-" + "CONTRACT-"  # in halves, or the gate reads a block here


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                   text=True, capture_output=True, check=True, timeout=60)


def commit(repo, subject, files, landed=False):
    for name, text in files.items():
        (repo / name).parent.mkdir(exist_ok=True)
        (repo / name).write_text(text)
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", subject, *(["-m", "Autometta-Worker: Fixture <fixture@local>"] if landed else []))


class World:
    """LIVE and one build clone. Every smoke records each of its runs in one log."""

    def __init__(self, name, smokes, cards, unfrozen=(), files=None):
        self.base, self.log = scratch / name, scratch / f"{name}.log"
        live, clone = self.base / "live", self.base / "clone"
        live.mkdir(parents=True)
        git(live, "init", "-q")
        scripts = {}
        for smoke, body in smokes.items():
            mark = "NONE reason=fixture" if smoke in unfrozen else "BEGIN card=stage-cards/01-x.md"
            scripts[f"scripts/{smoke}-smoke.sh"] = (
                f'#!/bin/bash\n# {MARK}{mark}\necho "{smoke}:${{MODE:-}}:$*" >>"{self.log}"\n{body}\n')
        commit(live, "base", {"tick.txt": "old\n", **scripts, **(files or {})})
        git(self.base, "clone", "-q", "--no-hardlinks", str(live), str(clone))
        for stage, checks in cards.items():
            text = f"# Stage card {stage}\n\n## Metadata\n\n## Checks\n\n" + "".join(f"- {check}\n" for check in checks)
            commit(clone, f"{stage}: a landing", {"tick.txt": "new\n", f"stage-cards/{stage}.md": text + "\n## Budget\n"}, landed=True)

    def run(self):
        result = subprocess.run(["bash", str(root / "scripts/merged-checks.sh"), "--out", str(self.base / "out"),
                                 str(self.base / "live"), str(self.base / "clone")], cwd=self.base,
                                stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=400)
        require("Traceback" not in result.stderr, " ".join(result.stderr.split())[-300:])
        return result

    def done(self):
        result = self.run()
        require(result.returncode == 0, f"a complete pass exits {result.returncode}: {result.stderr.strip()[-300:]}")
        return result.stdout

    def runs(self):
        return self.log.read_text().splitlines() if self.log.exists() else []


def table(text, first):
    """The rows under the table whose first heading is FIRST, by their first cell."""
    rows, inside = {}, False
    for line in text.splitlines():
        cells = [cell.strip() for cell in line.split("|")[1:-1]]
        inside = bool(cells) and (inside or cells[0] == first)
        if inside and cells[0] not in (first, "---"):
            rows[cells[0]] = cells[1:]
    return rows


def swept(text):
    return table(text, "Check taken from the sweep")


def case_run_once():
    world = World("once", {"whole": "sleep 2", "other": ":"}, {
        "50-first": ["red: bash scripts/whole-smoke.sh", "green: true"],
        "51-second": ["green: bash scripts/whole-smoke.sh"]})
    text = world.done()
    require(world.runs().count("whole::") == 1, f"the smoke ran {world.runs().count('whole::')} times, expected once")
    rows = swept(text)
    require(list(rows) == ["bash scripts/whole-smoke.sh"], f"rows taken from the sweep: {rows}")
    cards, code, seconds = rows["bash scripts/whole-smoke.sh"]
    require(cards == "50-first, 51-second", f"the row names {cards!r}, expected both cards")
    require(code == "0" and 2 <= float(seconds) < 60, f"the row says exit {code} after {seconds} seconds")
    require("2 Checks, 0 red." in text, "a Check taken from the sweep left the count")
    said = re.search(r"1 of 2 Checks taken from .* saved (\d+) seconds\.", text)
    require(said and abs(int(said[1]) - float(seconds)) <= 1, f"the saving is not reported: {said and said[0]!r}")
    require((world.base / "out/report.md").read_text() == text, "report.md is not the printed report")


def case_other_commands_run():
    """An argument, an environment prefix, another spelling and a listed red are each a Check of their own."""
    listed = "scripts/listed-smoke.sh\tnone\toperator\tfixture\n"
    checks = ["bash scripts/whole-smoke.sh one", "MODE=set bash scripts/whole-smoke.sh", "bash ./scripts/whole-smoke.sh",
              "bash scripts/listed-smoke.sh"]
    world = World("others", {"whole": ":", "listed": ":"}, {"50-first": [f"green: {check}" for check in checks]},
                  files={"scripts/known-red-smokes.tsv": listed})
    text = world.done()
    require(sorted(world.runs()) == ["listed::", "listed::", "whole::", "whole::", "whole::one", "whole:set:"],
            f"runs: {sorted(world.runs())}")
    require("4 Checks, 0 red." in text and not swept(text) and "taken from" not in text, f"the report: {text[-400:]!r}")


def case_red_from_the_sweep():
    """A red one is placed as any other red Check, and its cards are named."""
    world = World("red", {"broken": "grep -q old tick.txt || exit 4"}, {
        "50-first": ["green: bash scripts/broken-smoke.sh"], "51-second": ["green: bash scripts/broken-smoke.sh"]})
    text = world.done()
    command = "bash scripts/broken-smoke.sh"
    require("1 Checks, 1 red." in text, f"the count: {text[:400]!r}")
    require(swept(text).get(command, [])[:2] == ["50-first, 51-second", "4"], f"taken from the sweep: {swept(text)}")
    red = table(text, "Check").get(command)
    require(red == ["50-first, 51-second", "4", "4", "0", "4"], f"the red row: {red}")
    require("1 contract smokes, 1 newly red against live" in text, "the sweep's own report changed")


def case_no_sweep_result():
    world = World("unswept", {"swept": ":", "unfrozen": "exit 6"},
                  {"50-first": ["green: bash scripts/unfrozen-smoke.sh"]}, unfrozen=("unfrozen",))
    text = world.done()
    require(world.runs()[:2] == ["swept::", "unfrozen::"], f"the sweep did not come first: {world.runs()}")
    require(table(text, "Check")["bash scripts/unfrozen-smoke.sh"][:3] == ["50-first", "6", "6"] and not swept(text),
            f"a smoke with no result from the sweep: {text[-500:]!r}")
    world = World("skipped", {"unfrozen": ":"}, {"50-first": ["green: bash scripts/unfrozen-smoke.sh"]}, unfrozen=("unfrozen",))
    text = world.done()
    require(world.runs() == ["unfrozen::"] and "1 Checks, 0 red." in text, f"no sweep at all: {world.runs()}")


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
    except (AssertionError, ValueError, KeyError, OSError, subprocess.SubprocessError) as error:
        failed = True
        print(f"FAIL: merged-checks-reuses-sweep: {name}: {' '.join(str(error).split())}", file=sys.stderr)
sys.exit(failed)
PY

printf 'PASS: merged-checks-reuses-sweep\n'
