#!/usr/bin/env bash
# Usage: checks-name-their-checkout-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/468-checks-name-their-checkout.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import json
import re
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
TOOL = root / "scripts/run-checks.sh"
PROMPT = root / "templates/verifier-prompt.md"
CARD = "stage-cards/50-subject.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          text=True, capture_output=True, check=True, timeout=30).stdout.strip()


def fixture(name):
    """A base checkout and a run worktree one commit ahead. The Check logs where it ran and exits 1."""
    log, base, run = scratch / f"{name}.log", scratch / f"{name}-base", scratch / f"{name}-run"
    (base / "stage-cards").mkdir(parents=True)
    (base / "sub").mkdir()
    (base / "sub/file.txt").write_text("x\n")
    (base / CARD).write_text(f'# Stage card 50\n\n## Metadata\n\n## Checks\n\n- red: pwd >>"{log}"; exit 1\n\n## Budget\n')
    git(base, "init", "-q")
    git(base, "add", "-A")
    git(base, "commit", "-qm", "base")
    git(base, "worktree", "add", "-q", "-b", "run", str(run))
    git(run, "commit", "-q", "--allow-empty", "-m", "ahead")
    return base, run, log


def call(cwd, out, *args):
    return subprocess.run(["bash", str(TOOL), "--out", str(out), *map(str, args)], cwd=cwd,
                          stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=60)


def ran(log):
    return log.read_text().split() if log.exists() else []


def tested(result, checkout, log, label):
    require(result.returncode == 1, f"{label}: exit {result.returncode}, expected the Check's 1: {result.stderr.strip()[-200:]}")
    require(ran(log) == [str(checkout)], f"{label}: the Check ran in {ran(log)}, expected {checkout}")
    header(result, checkout, git(checkout, "rev-parse", "HEAD"), label)


def header(result, checkout, head, label):
    first = (result.stdout.splitlines() or [""])[0]
    require(first == f"checkout {checkout} at {head}",
            f"{label}: the first line does not give the checkout and its HEAD: {first!r}")


def refused(result, card_checkout, here, log, label):
    require(result.returncode == 2, f"{label}: exit {result.returncode}, expected a refusal, 2")
    require(not ran(log), f"{label}: a refused call ran a Check")
    require(result.stdout == "", f"{label}: a refusal printed results")
    require(str(card_checkout) in result.stderr and str(here) in result.stderr,
            f"{label}: the refusal does not name both checkouts: {result.stderr.strip()[-300:]}")
    require(str(here / CARD) in result.stderr, f"{label}: the refusal does not name the copy to pass, {here / CARD}")


def case_names_checkout():
    base, run, log = fixture("names")
    out = scratch / "names.jsonl"
    tested(call(run, out, run / CARD), run, log, "the run worktree's card")
    again = call(run, out, run / CARD)
    tested(again, run, log, "a finished file, reported again")


def case_every_exit():
    base, run, log = fixture("exits")
    (run / CARD).write_text("# Stage card 50\n\n## Metadata\n\n## Checks\n\n- green: sleep 2\n- green: true\n\n## Budget\n")
    out, head = scratch / "exits.jsonl", git(run, "rev-parse", "HEAD")
    for code, extra in ((3, ("--stop-after", "1")), (0, ())):
        result = call(run, out, *extra, run / CARD)
        require(result.returncode == code, f"exit {result.returncode}, expected {code}: {result.stderr.strip()[-200:]}")
        header(result, run, head, f"exit {code}")


def case_no_commit():
    repo = scratch / "unborn"
    (repo / "stage-cards").mkdir(parents=True)
    git(repo, "init", "-q")
    (repo / CARD).write_text("# Stage card 50\n\n## Metadata\n\n## Checks\n\n- green: true\n\n## Budget\n")
    result = call(repo, scratch / "unborn.jsonl", repo / CARD)
    require(result.returncode == 0, f"a checkout with no commit: exit {result.returncode}: {result.stderr.strip()[-200:]}")
    header(result, repo, "no commit", "a checkout with no commit")


def case_refuses_base():
    base, run, log = fixture("base")
    out = scratch / "base.jsonl"
    refused(call(run, out, base / CARD), base, run, log, "the base's card from the run worktree")
    require(not out.exists(), "a refusal wrote a result file")
    refused(call(run / "sub", out, base / CARD), base, run, log, "the base's card from a directory in the run worktree")
    tested(call(base, out, base / CARD), base, log, "the base's card from the base")
    held = out.read_bytes()
    log.unlink()
    refused(call(run, out, base / CARD), base, run, log, "the base's finished results, asked for from the run worktree")
    require(out.read_bytes() == held, "a refusal changed the result file")


def case_refuses_other_way():
    base, run, log = fixture("other")
    refused(call(base, scratch / "other.jsonl", run / CARD), run, base, log, "the run worktree's card from the base")


def case_allows():
    base, run, log = fixture("allow")
    plain, clone = scratch / "plain", scratch / "allow-clone"
    plain.mkdir()
    git(scratch, "clone", "-q", str(base), str(clone))
    for number, (label, cwd, card) in enumerate((("a directory in the same worktree", run / "sub", "../" + CARD),
                                                 ("a directory outside any repository", plain, run / CARD),
                                                 ("a separate clone", clone, run / CARD))):
        log.unlink(missing_ok=True)
        tested(call(cwd, scratch / f"allow-{number}.jsonl", card), run, log, label)


def case_plan():
    base, run, log = fixture("plan")
    plan = scratch / "plan.json"
    result = call(base, plan, "--collect", "--checkout", run, CARD)
    require(result.returncode == 0 and [c["path"] for c in json.loads(plan.read_text())["cards"]] == [CARD],
            f"--collect with an explicit checkout: exit {result.returncode}: {result.stderr.strip()[-200:]}")
    tested(call(base, scratch / "plan.jsonl", "--plan", plan, "--checkout", run), run, log, "--plan with an explicit checkout")


def case_prompt():
    text = re.sub(r"<!--.*?-->", "", PROMPT.read_text(encoding="utf-8"), flags=re.S)
    method = re.search(r"^## Required method\n(.*?)(?=^## )", text, re.M | re.S)
    require(method, "the verifier prompt lost its Required method section")
    sentences = re.split(r"(?<=[.:])\s+(?=[A-Z])", " ".join(method[1].split()))
    found = [s for s in sentences if "scripts/run-checks.sh" in s]
    require(any(re.search(r"\bpass\b.*\brun worktree's copy of the card\b", s) and re.search(r"\bbase\b", s)
                and not re.search(r"\b(?:not|never)\b[^,;]*run worktree's copy", s) for s in found),
            f"no sentence of the method says to pass scripts/run-checks.sh the run worktree's copy of the card, and why: {found}")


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
        print(f"FAIL: 468-checks-name-their-checkout: {name}: {error}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 468-checks-name-their-checkout\n'
