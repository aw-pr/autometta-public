#!/usr/bin/env bash
# Usage: merged-checks-keeps-red-output-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/497-merged-checks-keeps-red-output.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AI_QUOTA_DIR="$scratch/quota" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AI_QUOTA_DIR"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
MARK = "AUTOMETTA-" + "CONTRACT-"  # in halves, or the gate counts a second block here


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


def smoke(name, body):
    return {f"scripts/{name}-smoke.sh": f"#!/bin/bash\n# {MARK}BEGIN card=stage-cards/01-x.md\n{body}\n"}


def world(name, live_files, clone_files, live_name="live"):
    base = scratch / name
    live, clone = base / live_name, base / "clone"
    live.mkdir(parents=True)
    git(live, "init", "-q")
    commit(live, "base", {"tick.txt": "old\n", **live_files})
    git(base, "clone", "-q", "--no-hardlinks", str(live), str(clone))
    card = "# Stage card 50\n\n## Metadata\n\n## Checks\n\n- green: true\n\n## Budget\n"
    commit(clone, "50-landing: a landing", {**clone_files, "stage-cards/50-landing.md": card}, landed=True)
    return base


def args(base, scripts=root / "scripts", live_name="live"):
    return ["bash", str(scripts / "merged-checks.sh"), "--out", str(base / "out"), str(base / live_name), str(base / "clone")]


def run(base, scripts=root / "scripts", live_name="live"):
    result = subprocess.run(args(base, scripts, live_name), cwd=base, stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=400)
    require("Traceback" not in result.stderr, " ".join(result.stderr.split())[-300:])
    return result


def kept(base):
    """Every file under the report directory, by its path there."""
    out = base / "out"
    return {path.relative_to(out).as_posix(): path.read_bytes() for path in out.rglob("*") if not path.is_dir()}


def named(result, group):
    lines = [line for line in result.stdout.splitlines() if line.startswith(f"- {group}: ")]
    require(len(lines) < 2, f"{group}: named on {len(lines)} lines")
    return re.findall(r"`([^`]+)`", lines[0]) if lines else []


def reds(name):
    seen = scratch / f"{name}-seen"
    return world(name, {
        **smoke("earlier", r"printf 'earlier says \377\n'; echo 'and on stderr' >&2; grep -q old tick.txt"),
        **smoke("always", "echo always; exit 3"), **smoke("green", "echo green"),
        **smoke("flaky", f'test -e "{seen}" || {{ touch "{seen}"; echo "only the first time"; exit 1; }}; echo again')},
        {"tick.txt": "new\n", **smoke("added", "exit 5")})


def case_kept():
    base = reds("kept")
    before = [git(base / name, "status", "--porcelain", "--ignored") + git(base / name, "rev-parse", "HEAD") for name in ("live", "clone")]
    result = run(base)
    require(result.returncode == 0, f"exit {result.returncode}: {result.stderr.strip()[-200:]}")
    files = kept(base)
    require(files.pop("report.md", b"").decode().strip() == result.stdout.strip(), "report.md is not the printed report")
    require(files == {"smoke-logs/earlier-smoke.log": b"earlier says \377\nand on stderr\n", "smoke-logs/always-smoke.log": b"always\n",
                      "smoke-logs/flaky-smoke.log": b"only the first time\n", "smoke-logs/added-smoke.log": b""},
            f"the report directory holds {files}")
    for group, names in (("newly red", ["added", "earlier"]), ("also red on live", ["always"]), ("passed when run again alone", ["flaky"])):
        require(named(result, group) == [f"smoke-logs/{name}-smoke.log" for name in names], f"{group}: names {named(result, group)}")
    require("not kept" not in result.stdout, "a log that was kept is reported as lost")
    require("5 contract smokes, 2 newly red" in result.stdout, "the counts moved")
    require(result.stdout.rindex("smoke-logs/") < result.stdout.index("The operator decides"), "the names come after the closing sentence")
    require(not re.search(r"(?<![\w.])/(?:tmp|private|Users|home|var)\b", result.stdout) and str(scratch) not in result.stdout,
            "the report holds an absolute path")
    after = [git(base / name, "status", "--porcelain", "--ignored") + git(base / name, "rev-parse", "HEAD") for name in ("live", "clone")]
    require(before == after, "a source checkout changed")


def case_groups():
    """Two smokes in each other group, in the order of the sweep, and a LIVE by another name."""
    flaky = 'test -e "{seen}" || {{ touch "{seen}"; exit 1; }}'
    base = world("groups", {**smoke("z-always", "exit 1"), **smoke("a-always", "exit 1"),
                            **smoke("y-flaky", flaky.format(seen=scratch / "y-seen")), **smoke("b-flaky", flaky.format(seen=scratch / "b-seen"))},
                 {"tick.txt": "new\n"}, "canonical")
    result = run(base, live_name="canonical")
    require(result.returncode == 0, f"exit {result.returncode}: {result.stderr.strip()[-200:]}")
    lines = result.stdout.splitlines()
    for line in ("- also red on canonical: `smoke-logs/a-always-smoke.log`, `smoke-logs/z-always-smoke.log`",
                 "- passed when run again alone: `smoke-logs/b-flaky-smoke.log`, `smoke-logs/y-flaky-smoke.log`"):
        require(line in lines, f"no line {line!r} in {lines[-12:]}")
    require(not named(result, "newly red") and "- newly red" not in result.stdout, "a group with nothing to name has a line")


def case_no_frozen_smoke():
    base = world("bare", {}, {"tick.txt": "new\n"})
    result = run(base)
    require(result.returncode == 0, f"exit {result.returncode}: {result.stderr.strip()[-200:]}")
    require([path.name for path in (base / "out").iterdir()] == ["report.md"] and "smoke-logs" not in result.stdout,
            "a tree with no frozen smoke leaves more than its report")


def case_no_red():
    base = world("quiet", smoke("green", "echo green"), {"tick.txt": "new\n"})
    result = run(base)
    require(result.returncode == 0 and "1 contract smokes, 0 newly red" in result.stdout, f"exit {result.returncode}: {result.stdout[-200:]}")
    require([path.name for path in (base / "out").iterdir()] == ["report.md"], "a pass with no red smoke leaves more than its report")
    require("smoke-logs" not in result.stdout, "a pass with no red smoke names a log")


def case_lost_log():
    # The sweep's own copies of two logs have gone by the time they are read.
    base = reds("lost")
    scripts = base / "scripts"
    shutil.copytree(root / "scripts", scripts, symlinks=True)
    (scripts / "batch-baseline.sh").rename(scripts / "batch-baseline-real.sh")
    (scripts / "batch-baseline.sh").write_text(
        '#!/usr/bin/env bash\nrc=0\nbash "$(dirname "${BASH_SOURCE[0]}")/batch-baseline-real.sh" "$@" || rc=$?\n'
        'rm "${TMPDIR:?}"/batch-baseline-logs-*/{earlier,always}-smoke.log || exit 9\nexit "$rc"\n')
    result = run(base, scripts)
    require(result.returncode == 0, f"exit {result.returncode}: {result.stderr.strip()[-200:]}")
    require(named(result, "newly red") == ["smoke-logs/added-smoke.log"], f"newly red: names {named(result, 'newly red')}")
    require(named(result, "not kept") == ["scripts/always-smoke.sh", "scripts/earlier-smoke.sh"], f"not kept: names {named(result, 'not kept')}")
    require("- also red on live" not in result.stdout, "a group whose only log is lost still has a line")
    require(re.search(r"\| bash scripts/earlier-smoke\.sh \| 1 \| 1 \| 0 \|", result.stdout), "the smoke whose log is lost left the table")
    require(not {"smoke-logs/earlier-smoke.log", "smoke-logs/always-smoke.log"} & set(kept(base)), "a log was made up")


def stopped(name, body):
    started = scratch / f"{name}-started"
    base = world(name, smoke("slow", body.format(started=started, seen=scratch / f"{name}-seen")), {"tick.txt": "new\n"})
    process = subprocess.Popen(args(base), cwd=base, stdin=subprocess.DEVNULL, text=True, start_new_session=True,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    deadline = time.monotonic() + 120
    while not started.exists() and time.monotonic() < deadline and process.poll() is None:
        time.sleep(0.1)
    require(started.exists(), f"{name}: the slow smoke never started")
    os.kill(process.pid, signal.SIGTERM)
    try:
        out, _ = process.communicate(timeout=60)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        raise AssertionError(f"{name}: it did not stop") from None
    require(process.returncode in (143, -signal.SIGTERM) and not out, f"{name}: stopped with exit {process.returncode}")
    return kept(base)


def case_stopped_later():
    files = stopped("again", 'test -e "{seen}" || {{ touch "{seen}"; echo first; exit 1; }}; touch "{started}"; sleep 60')
    require(files == {"smoke-logs/slow-smoke.log": b"first\n"}, f"stopped during a second run: the report directory holds {files}")


def case_stopped_in_the_sweep():
    files = stopped("sweep", 'echo first; touch "{started}"; sleep 60')
    require(files == {}, f"stopped during the sweep: the report directory holds {files}")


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
        print(f"FAIL: 497-merged-checks-keeps-red-output: {name}: {' '.join(str(error).split())}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 497-merged-checks-keeps-red-output\n'
