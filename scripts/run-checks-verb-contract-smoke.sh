#!/usr/bin/env bash
# Frozen contract for stage card 506. `autometta run-checks` runs a card's
# Checks from any subscriber checkout, and the guidance names that command.
#
# Usage: run-checks-verb-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/506-run-checks-verb.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
CARD = "stage-cards/50-subject.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def last(text):
    return (text.strip().splitlines() or ["nothing"])[-1][:200]


class Subscriber:
    """A subscriber with no scripts/, its run worktree one commit ahead, and an installed launcher on PATH."""

    def __init__(self, work, checks, configured=True):
        self.work = Path(work)
        self.base, self.run = self.work / "subscriber", self.work / "subscriber-run-50"
        self.log = self.work / "ran.log"
        home, bin_dir = self.work / "home", self.work / "bin"
        keg = self.work / "Cellar/autometta/1/libexec"
        for path in (self.base / "stage-cards", home / ".autometta", bin_dir, keg):
            path.mkdir(parents=True)
        # The package ships bin/ and scripts/; its wrapper is what a seat finds on PATH. The configured
        # root is another copy, and each copy's runner writes down which one it is.
        self.runners, elsewhere = self.work / "runners.log", self.work / "configured-root"
        for name, tree in (("package", keg), ("configured", elsewhere)):
            shutil.copytree(root / "bin", tree / "bin")
            shutil.copytree(root / "scripts", tree / "scripts", ignore=shutil.ignore_patterns("*-smoke.sh", "__pycache__"))
            runner = tree / "scripts/run-checks.sh"
            first, rest = runner.read_text().split("\n", 1)
            runner.write_text(f'{first}\necho {name} >>"{self.runners}"\n{rest}')
        (bin_dir / "autometta").write_text(f'#!/bin/bash\nexec "{keg}/bin/autometta" "$@"\n')
        (bin_dir / "autometta").chmod(0o755)
        if configured:
            (home / ".autometta/config.yaml").write_text(f'version: 1\nautometta_root: "{elsewhere}"\n')
        # What a dispatched seat gets: a cleaned environment with PATH and HOME, and no AUTOMETTA_* names.
        self.env = dict(PATH=f"{bin_dir}:{os.environ['PATH']}", HOME=str(home), TMPDIR=str(self.work),
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null")
        (self.base / CARD).write_text("# Stage card 50\n\n## Metadata\n\n## Checks\n\n"
                                      + "".join(f"- green: {check}\n" for check in checks) + "\n## Budget\n")
        self.git(self.base, "init", "-q")
        self.git(self.base, "add", "-A")
        self.git(self.base, "commit", "-qm", "base")
        self.git(self.base, "worktree", "add", "-q", "-b", "run", str(self.run))
        self.git(self.run, "commit", "-q", "--allow-empty", "-m", "ahead")

    def git(self, repo, *args):
        done = subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo, env=self.env,
                              text=True, capture_output=True, timeout=30)
        require(done.returncode == 0, f"fixture: git {args[0]}: {last(done.stderr)}")
        return done.stdout.strip()

    def used(self, name, what):
        ran = self.runners.read_text().split() if self.runners.exists() else []
        require(ran and set(ran) == {name}, f"{what}: the runner used was {ran}, not the {name} root's")

    def call(self, *args, cwd=None):
        return subprocess.run(["autometta", "run-checks", *map(str, args)], cwd=cwd or self.run, env=self.env, text=True,
                              stdin=subprocess.DEVNULL, capture_output=True, timeout=120)


def expect(done, code, what):
    require(done.returncode == code, f"{what}: exit {done.returncode}, expected {code}: {last(done.stderr or done.stdout)}")


def from_a_subscriber(work):
    sub = Subscriber(work, [f'pwd >>"{work}/ran.log"'])
    require(not (sub.run / "scripts").exists(), "fixture: the subscriber has a scripts directory")
    out = sub.work / "an evidence folder/checks.jsonl"
    out.parent.mkdir()
    done = sub.call("--out", out, sub.run / CARD)
    expect(done, 0, "a green card in the run worktree")
    require(sub.log.read_text().split() == [str(sub.run)], f"the Check ran in {sub.log.read_text().split()}, not the run worktree")
    head = sub.git(sub.run, "rev-parse", "HEAD")
    require(done.stdout.splitlines()[0] == f"checkout {sub.run} at {head}", f"the first line is {done.stdout.splitlines()[0]!r}")
    require(json.loads(out.read_text().splitlines()[0])["checkout"] == str(sub.run), "no result file for the run worktree")
    # A relative card and result file are read from where the caller stands.
    expect(sub.call("--out", "../relative.jsonl", CARD), 0, "relative paths")
    require((sub.work / "relative.jsonl").is_file(), "a relative --out was not read from the caller's directory")
    sub.used("configured", "an installed launcher with a configured root")


def own_tree(work):
    """With no configured root the launcher uses the scripts it was installed with."""
    sub = Subscriber(work, ["true"], configured=False)
    expect(sub.call("--out", sub.work / "own.jsonl", sub.run / CARD), 0, "an installed launcher with no configured root")
    sub.used("package", "an installed launcher with no configured root")


def every_exit(work):
    sub = Subscriber(work, ["sleep 2", f'echo again >>"{work}/ran.log"', "exit 7"])
    out = sub.work / "exits.jsonl"
    first = sub.call("--out", out, "--stop-after", "1", sub.run / CARD)
    expect(first, 3, "a run stopped with Checks left")
    require(first.stdout.splitlines()[-1] == "1 of 3", f"the stopped run ended {first.stdout.splitlines()[-1]!r}")
    second = sub.call("--out", out, sub.run / CARD)
    expect(second, 1, "the same call again, with a Check that fails")
    require(second.stdout.splitlines()[-1] == "3 of 3" and sub.log.read_text() == "again\n", "the second call did not carry on")
    expect(sub.call(sub.run / CARD), 2, "a call with no --out")
    refused = sub.call("--out", sub.work / "base.jsonl", sub.base / CARD)
    expect(refused, 2, "the base's copy of the card from the run worktree")
    require(str(sub.run / CARD) in refused.stderr, "the refusal does not name the copy to pass")


def discoverable(work):
    done = subprocess.run(["bash", str(root / "bin/autometta"), "--help"], text=True, capture_output=True, timeout=60)
    require(re.search(r"^  autometta run-checks --out FILE\b.*\bCARD\b", done.stdout, re.M), "autometta --help does not list run-checks --out FILE CARD")
    rows = [line for line in (root / "MANUAL.md").read_text().splitlines() if line.startswith("| `autometta run-checks ")]
    require(len(rows) == 1, f"MANUAL.md has {len(rows)} rows for autometta run-checks, not 1")
    for what, pattern in (("exit 3", r"\b3\b"), ("the run worktree's copy", r"run worktree|tree under test")):
        require(re.search(pattern, rows[0]), f"the MANUAL.md row does not mention {what}")


def blocks(path):
    """The paragraphs and list items of a Markdown file, each on one line."""
    text = (root / path).read_text()
    return [" ".join(block.split()) for block in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.) )", text)]


def guidance(work):
    design, review = "skills/autometta-run-design/SKILL.md", "skills/autometta-card-review/SKILL.md"
    named = [b for b in blocks(design) if "autometta run-checks --out FILE CARD" in b and "Dispatch envelope" in b]
    require(len(named) == 1, f"{design}: {len(named)} passages on the Dispatch envelope name autometta run-checks --out FILE CARD")
    for what, pattern in (("to repeat the call while it exits 3", r"while it exits 3"),
                          ("that CARD is the copy in the run worktree", r"CARD\b.{0,60}\b(?:run worktree|tree under test)")):
        require(re.search(pattern, named[0]), f"{design}: the passage does not say {what}")
    checked = [b for b in blocks(review) if "autometta run-checks" in b]
    require(any("--help" in b and re.search(r"reinstall|installed", b) for b in checked),
            f"{review}: no passage says to confirm that the installed launcher knows autometta run-checks")
    require("scripts/run-checks.sh --out FILE CARD" in named[0], f"{design}: the passage lost the script, the form for a checkout that holds it")
    for path in (design, review):
        for block in blocks(path):
            for found in re.finditer(r"scripts/run-checks\.sh", block):
                require("autometta run-checks" in block[:found.start()], f"{path}: names scripts/run-checks.sh without naming the verb first")
                sentence = next(part for part in re.split(r"(?<=\.) ", block) if "scripts/run-checks.sh" in part)
                require(re.search(r"\bonly\b", sentence) and re.search(r"\bcheckout\b", sentence) and re.search(r"\binstalled launcher\b", sentence),
                        f"{path}: does not keep scripts/run-checks.sh to a checkout that holds it or an installed launcher without the verb")


cases = [from_a_subscriber, own_tree, every_exit, discoverable, guidance]
chosen = sys.argv[2:] or [case.__name__ for case in cases]
if set(chosen) - {case.__name__ for case in cases}:
    sys.exit(f"FAIL: 506-run-checks-verb: unknown case in {chosen}")
failed = False
for case in cases:
    if case.__name__ not in chosen:
        continue
    with tempfile.TemporaryDirectory() as work:
        try:
            case(os.path.realpath(work))
            print(f"PASS {case.__name__}")
        except (AssertionError, KeyError, IndexError, OSError, ValueError, subprocess.TimeoutExpired) as problem:
            failed = True
            print(f"FAIL: 506-run-checks-verb: {case.__name__}: {problem}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 506 run-checks verb\n'
