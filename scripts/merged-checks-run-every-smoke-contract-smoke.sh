#!/usr/bin/env bash
# Usage: merged-checks-run-every-smoke-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/475-merged-checks-run-every-smoke.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AI_QUOTA_DIR="$scratch/quota" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AI_QUOTA_DIR"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
TOOL = root / "scripts/merged-checks.sh"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          text=True, capture_output=True, check=True, timeout=60).stdout.strip()


def commit(repo, subject, files, landed=False):
    for name, text in files.items():
        (repo / name).parent.mkdir(exist_ok=True)
        (repo / name).write_text(text)
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", subject, *(["-m", "Autometta-Worker: Fixture <fixture@local>"] if landed else []))


def smoke(name, body, mark="BEGIN card=stage-cards/01-x.md"):
    return {f"scripts/{name}-smoke.sh": f"#!/bin/bash\n# AUTOMETTA-CONTRACT-{mark}\n{body}\n"}


def world(name, live_files, clone_files, clone_card=None):
    """LIVE, and one build clone in which one card has landed."""
    base = scratch / name
    live, clone = base / "live", base / "clone"
    live.mkdir(parents=True)
    git(live, "init", "-q")
    commit(live, "base", {"tick.txt": "old\n", **live_files})
    git(base, "clone", "-q", "--no-hardlinks", str(live), str(clone))
    card = "# Stage card 50\n\n## Metadata\n\n## Checks\n\n- green: " + (clone_card or "true") + "\n\n## Budget\n"
    commit(clone, "50-landing: a landing", {**clone_files, "stage-cards/50-landing.md": card}, landed=True)
    return base, live, clone


def args(base, live, clone, *extra):
    return ["bash", str(TOOL), "--out", str(base / "out"), *extra, str(live), str(clone)]


def run(base, live, clone, *extra):
    result = subprocess.run(args(base, live, clone, *extra), cwd=base, stdin=subprocess.DEVNULL, text=True,
                            capture_output=True, timeout=400)
    require("Traceback" not in result.stderr, " ".join(result.stderr.split())[-300:])
    return result


def smoke_rows(result):
    lines = [line for line in result.stdout.splitlines() if re.match(r"\| (?:bash )?`?(?:bash )?scripts/\S+-smoke\.sh", line)]
    return {re.search(r"scripts/(\S+?)-smoke\.sh", line)[1]: [c.strip() for c in line.split("|")[2:-1]] for line in lines}


def expect_done(result):
    require(result.returncode == 0, f"a complete pass exits {result.returncode}, expected 0: {result.stderr.strip()[-300:]}")


def case_only_new_reds():
    seen = scratch / "flaky-seen"
    base, live, clone = world("reds", {
        **smoke("earlier", "grep -q old tick.txt"), **smoke("always", "exit 3"), **smoke("mended", "grep -q new tick.txt"),
        **smoke("green", "exit 0"), **smoke("flaky", f'test -e "{seen}" || {{ touch "{seen}"; exit 1; }}'),
        **smoke("nocommand", "no-such-command-here"), **smoke("unfrozen", "exit 1", "NONE reason=fixture")},
        {"tick.txt": "new\n", **smoke("added", "exit 5")})
    result = run(base, live, clone)
    expect_done(result)
    rows = smoke_rows(result)
    require(set(rows) == {"earlier", "added"}, f"smoke rows {sorted(rows)}, expected only the two that are newly red")
    require(rows["earlier"] == ["1", "1", "0"], f"merged, merged again, live: {rows['earlier']}, expected 1, 1, 0")
    require(rows["added"] == ["5", "5", "absent"], f"a smoke LIVE does not have: {rows['added']}, expected 5, 5, absent")
    said = re.search(r"7 contract smokes.*", result.stdout)
    require(said and re.search(r"\b2 newly red\b", said[0]) and re.search(r"\b2 also red on live\b", said[0])
            and re.search(r"\b1 that passed when run again\b", said[0]), f"the counts: {said and said[0]!r}")
    require((base / "out/report.md").read_text().strip() == result.stdout.strip(), "report.md is not the printed report")
    require(result.stdout.count("operator decides") == 1, "the report does not leave the reds to the operator")


def case_no_new_red():
    base, live, clone = world("quiet", smoke("always", "exit 3"), {"tick.txt": "new\n"})
    result = run(base, live, clone)
    expect_done(result)
    require(not smoke_rows(result) and re.search(r"1 contract smokes?, 0 newly red", result.stdout),
            f"a pass with no new red: {result.stdout[-300:]!r}")


def case_no_frozen_smoke():
    base, live, clone = world("none", smoke("unfrozen", "exit 1", "NONE reason=fixture"), {"tick.txt": "new\n"})
    result = run(base, live, clone)
    expect_done(result)
    require("1 Checks, 0 red" in result.stdout and "contract smoke" not in result.stdout,
            f"a merged tree with no frozen smoke: {result.stdout[-300:]!r}")


def case_fresh_each_time():
    seen = scratch / "homes"
    body = (f'dirty=new; if [ -e "$HOME/dirt" ] || [ -e dirt ]; then dirty=used; fi\n'
            f'echo "$HOME $PWD $dirty" >>"{seen}"; touch "$HOME/dirt" dirt; exit 1')
    base, live, clone = world("fresh", smoke("homes", body), {"tick.txt": "new\n"})
    expect_done(run(base, live, clone))
    runs = [line.split() for line in seen.read_text().splitlines()]
    require(len(runs) == 3 and all(entry[2] == "new" for entry in runs), f"merged, merged again and live: {runs}")
    require(all(len({entry[place] for entry in runs}) == 3 for place in (0, 1)), f"two runs shared a home or a checkout: {runs}")
    require(not any(entry[0].startswith(str(scratch)) for entry in runs), "a smoke ran with the caller's home")


def case_in_parallel():
    marks = scratch / "marks"
    body = f'echo + >>"{marks}"; sleep 3; echo - >>"{marks}"'
    smokes = {}
    for number in range(4):
        smokes.update(smoke(f"slow{number}", body))
    base, live, clone = world("jobs", smokes, {"tick.txt": "new\n"})
    for extra, want in ((("--jobs", "1"), 1), ((), 4)):
        marks.write_text("")
        expect_done(run(base, live, clone, *extra))
        now = peak = 0
        for line in marks.read_text().split():
            now += 1 if line == "+" else -1
            peak = max(peak, now)
        require(peak == want, f"{extra or 'default'}: {peak} smokes at once, expected {want}")
        (base / "out/report.md").unlink()
        (base / "out").rmdir()
    refused = run(base, live, clone, "--jobs", "0")
    require(refused.returncode == 2 and not (base / "out").exists(), f"--jobs 0: exit {refused.returncode}, expected 2")


def case_limit():
    base, live, clone = world("limit", smoke("long", "grep -q old tick.txt || sleep 12"), {"tick.txt": "new\n"})
    result = run(base, live, clone, "--timeout", "3")
    expect_done(result)
    require(smoke_rows(result).get("long") == ["124", "124", "0"], f"a smoke past --timeout: {smoke_rows(result)}")


def case_a_failed_sweep_is_no_pass():
    # The merged tree's own list of known reds is bad, so batch-baseline refuses it.
    base, live, clone = world("failed", smoke("green", "exit 0"), {"scripts/known-red-smokes.tsv": "nonsense\n"})
    result = run(base, live, clone)
    require(result.returncode == 1 and "known-red-smokes.tsv" in result.stderr and not result.stdout,
            f"a sweep that did not run: exit {result.returncode}, expected 1 with the reason: {result.stderr.strip()[-200:]}")


def case_interrupted():
    hang = '(trap "" TERM INT HUP; sleep 9; echo late >"{late}") & wait'
    stopped("sweep", signal.SIGTERM, 'pwd >"{started}"; ' + hang)
    stopped("again", signal.SIGINT, 'test -e "{seen}" || {{ touch "{seen}"; exit 1; }}; pwd >"{started}"; ' + hang)


def stopped(name, number, body):
    late, started = scratch / f"{name}-late", scratch / f"{name}-started"
    body = body.format(late=late, started=started, seen=scratch / f"{name}-seen")
    base, live, clone = world(name, smoke("slow", body), {"tick.txt": "new\n"})
    process = subprocess.Popen(args(base, live, clone), cwd=base, stdin=subprocess.DEVNULL, text=True, start_new_session=True,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    deadline = time.monotonic() + 120
    while not (started.exists() and started.read_text().strip()) and time.monotonic() < deadline and process.poll() is None:
        time.sleep(0.1)
    require(started.exists(), f"{name}: the slow smoke never started")
    began = time.monotonic()
    os.kill(process.pid, number)
    try:
        out, _ = process.communicate(timeout=8)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        raise AssertionError(f"{name}: it did not stop") from None
    require(process.returncode in (128 + number, -number) and not out, f"{name}: stopped with exit {process.returncode}")
    require(not Path(started.read_text().strip()).exists(), f"{name}: the smoke's checkout was left behind")
    time.sleep(max(0.0, 12 - (time.monotonic() - began)))
    require(not late.exists(), f"{name}: the running smoke's child survived")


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
        print(f"FAIL: 475-merged-checks-run-every-smoke: {name}: {' '.join(str(error).split())}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 475-merged-checks-run-every-smoke\n'
