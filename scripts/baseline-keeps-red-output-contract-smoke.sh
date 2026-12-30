#!/usr/bin/env bash
# Usage: baseline-keeps-red-output-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/487-baseline-keeps-red-output.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "$@" <<'PY'
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

root, scratch, wanted = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
NAME = "487-baseline-keeps-red-output"
BASELINE = root / "scripts/batch-baseline.sh"
# Each smoke and the digest of its frozen block, which this card does not move.
REPAIRED = {
    "scripts/agent-activity-smoke.sh": "sha256:601bda4aab0720eb69a7596a470af5d30fdaaa8e948c4e5e51d8112151abafcd",
    "scripts/agent-burn-smoke.sh": "sha256:a6f38bb09cde9cffcb9cea3a36cc79da1ad87f3564f4ad776a0bd2e27113fb50",
    "scripts/session-ancestry-contract-smoke.sh": "sha256:5e9bb8b918d8c4db8084db5cbdcf135dda74fceeab0f3a91836f8a7ed82352d7",
}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          text=True, capture_output=True, check=True, timeout=120).stdout


def commit(repo):
    git(repo, "init", "-q")
    git(repo, "add", "-A", "-f")
    git(repo, "commit", "-qm", "base")
    return repo


def fixture(name, smokes):
    repo = scratch / name
    (repo / "scripts").mkdir(parents=True)
    for smoke, body in smokes.items():
        (repo / f"scripts/{smoke}-smoke.sh").write_text(
            "#!/bin/bash\n# AUTOMETTA-CONTRACT-" f"BEGIN card=stage-cards/01-x.md\n{body}\n")
    return commit(repo)


def temporary(name, length=0):
    """A TMPDIR of its own for one baseline, so that what stays behind can be seen."""
    path = scratch / (name + "-tmp")
    path = path.with_name(path.name + "x" * max(0, length - len(str(path))))
    path.mkdir()
    return path


def left_in(tmp):
    return sorted(path for path in tmp.iterdir() if not path.name.startswith("xcrun_db"))


def baseline(repo, tmp, *args, **env):
    return subprocess.run(["bash", str(BASELINE), str(repo), *args], cwd=scratch, stdin=subprocess.DEVNULL,
                          capture_output=True, timeout=500, env={**os.environ, "TMPDIR": str(tmp), **env})


def rows(result):
    require(result.returncode == 0, f"the baseline exits {result.returncode}: {result.stderr[-300:]!r}")
    return dict(re.findall(r"^\| `scripts/(\S+)` \| (\d+) \|$", result.stdout.decode(), re.M))


def case_three_smokes_pass():
    """The real tree, cut down to the three smokes, in the homes and the long TMPDIR that a baseline gives them."""
    repo = scratch / "real"
    for name in git(root, "ls-files", "-z", "--cached", "--others", "--exclude-standard").split("\0"):
        source = root / name
        if not name or name.split("/")[0] == "state" or not os.path.lexists(source):
            continue
        if name == "scripts/known-red-smokes.tsv" or name.endswith("-smoke.sh") and name not in REPAIRED:
            continue
        (repo / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, repo / name, follow_symlinks=False)
    result = baseline(commit(repo), temporary("real", 80), "--timeout", "120")
    require(rows(result) == {Path(name).name: "0" for name in REPAIRED}, f"exits {rows(result)}, expected three times 0")


def case_red_output_kept():
    """Each kind of red leaves its whole output, byte for byte, and a green one leaves nothing."""
    repo = fixture("kinds", {
        "fails": "printf 'one\\n'; printf 'two\\377\\n' >&2; printf 'three\\n'; exit 3",
        "green": "echo quiet; exit 0",
        "killed": "echo before the signal; kill -KILL $$",
        "silent": "exit 1",
        "slow": "echo before the limit; sleep 60",
    })
    tmp = temporary("kinds")
    result = baseline(repo, tmp, "--timeout", "8")
    require(rows(result) == {"fails-smoke.sh": "3", "green-smoke.sh": "0", "killed-smoke.sh": "137",
                             "silent-smoke.sh": "1", "slow-smoke.sh": "124"}, f"exits {rows(result)}")
    left = left_in(tmp)
    require(len(left) == 1 and left[0].is_dir(), f"the baseline left {[path.name for path in left]}, expected one directory")
    said = result.stderr.decode().splitlines()
    require(len(said) == 1 and said[0].endswith(str(left[0])), f"standard error does not name {left[0].name} in one line: {said}")
    require(left[0].stat().st_mode & 0o077 == 0, "others can read the kept output")
    kept = {path.name: path.read_bytes() for path in left[0].iterdir()}
    require(sorted(kept) == ["fails-smoke.log", "killed-smoke.log", "silent-smoke.log", "slow-smoke.log"], f"kept {sorted(kept)}")
    require(kept["fails-smoke.log"] == b"one\ntwo\377\nthree\n", f"fails: {kept['fails-smoke.log']!r}")
    require(kept["silent-smoke.log"] == b"", f"silent: {kept['silent-smoke.log']!r}")
    require(kept["slow-smoke.log"] == b"before the limit\n", f"slow: {kept['slow-smoke.log']!r}")
    require(kept["killed-smoke.log"] == b"before the signal\n", f"killed: {kept['killed-smoke.log']!r}")
    require(str(left[0]) not in result.stdout.decode() and result.stdout.decode().rstrip().endswith("| 124 |"),
            "the report on standard output changed")


def case_descendant_does_not_delay():
    """A child in a session of its own keeps the output open after the smoke has exited."""
    late, pid = scratch / "late", scratch / "late.pid"
    child = f"echo $$ >'{pid}'; echo started; sleep 90; touch '{late}'"
    repo = fixture("descendant", {"a": f"""python3 -I - <<'IN'
import subprocess, time
from pathlib import Path
subprocess.Popen(["sh", "-c", {child!r}], start_new_session=True)
while not Path({str(pid)!r}).exists():
    time.sleep(0.1)
time.sleep(1)
IN
echo gone; exit 1"""})
    tmp = temporary("descendant")
    try:
        result = baseline(repo, tmp)
        require(not late.exists(), "the baseline waited for a child that outlived its smoke")
    finally:
        if pid.exists():
            try:
                os.killpg(int(pid.read_text()), signal.SIGKILL)
            except ProcessLookupError:
                pass
    require(rows(result) == {"a-smoke.sh": "1"}, f"exits {rows(result)}")
    logs = [path.read_bytes() for path in tmp.glob("*/a-smoke.log")]
    require(logs == [b"started\ngone\n"], f"kept {logs}")


def case_green_keeps_nothing():
    tmp = temporary("green")
    result = baseline(fixture("green", {"a": "echo noise; echo noise >&2"}), tmp)
    require(rows(result) == {"a-smoke.sh": "0"}, f"exits {rows(result)}")
    require(not result.stderr and not left_in(tmp), f"a green baseline says {result.stderr!r} and leaves {left_in(tmp)}")


def case_no_report_keeps_nothing():
    """A baseline that stops after a red one, by a failed clone or a signal, leaves nothing behind."""
    mark = scratch / "mark"
    first = f"echo red; touch '{mark}'; exit 1"
    repo = fixture("stops", {"a": first, "b": "exit 0"})
    real, stub, tmp = shutil.which("git"), scratch / "stub", temporary("clone")
    stub.mkdir()
    (stub / "git").write_text(f'#!/bin/bash\n[ "$1" != clone ] || [ ! -e "{mark}" ] || {{ echo "no space" >&2; exit 128; }}\nexec "{real}" "$@"\n')
    (stub / "git").chmod(0o755)
    result = baseline(repo, tmp, "--jobs", "1", PATH=f"{stub}:{os.environ['PATH']}")
    require(mark.exists() and result.returncode == 1 and b"no space" in result.stderr and not result.stdout,
            f"a failed clone: exit {result.returncode}, {result.stderr[-200:]!r}")
    require(not left_in(tmp), f"a failed clone left {left_in(tmp)}")

    second = scratch / "second"
    repo, tmp = fixture("signal", {"a": first, "b": f"touch '{second}'; sleep 60"}), temporary("signal")
    run = subprocess.Popen(["bash", str(BASELINE), str(repo), "--jobs", "1"], cwd=scratch, stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True,
                           env={**os.environ, "TMPDIR": str(tmp)})
    deadline = time.monotonic() + 60
    while not second.exists() and run.poll() is None and time.monotonic() < deadline:
        time.sleep(0.1)
    os.killpg(run.pid, signal.SIGTERM)
    out, _ = run.communicate(timeout=60)
    require(second.exists() and not out, f"the second smoke never ran, or a stopped baseline reported: {out!r}")
    require(not left_in(tmp), f"a stopped baseline left {left_in(tmp)}")


def case_frozen_blocks_stay():
    for smoke, digest in REPAIRED.items():
        found = subprocess.run(["bash", "scripts/check-contract-test-gate.sh", "print", smoke], cwd=root,
                               text=True, capture_output=True, timeout=60).stdout.strip()
        require(found == digest, f"{smoke} has digest {found}, expected {digest}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for name in wanted or cases:
    try:
        cases[name]()
        print("PASS", name)
    except (AssertionError, OSError, subprocess.SubprocessError) as error:
        failed = True
        print(f"FAIL: {NAME}: {name}: {error}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 487-baseline-keeps-red-output\n'
