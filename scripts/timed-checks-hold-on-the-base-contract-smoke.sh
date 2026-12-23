#!/usr/bin/env bash
# Usage: timed-checks-hold-on-the-base-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/430-timed-checks-hold-on-the-base.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export PYTHONDONTWRITEBYTECODE=1
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import re
import shutil
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
REVIEW = root / "skills/autometta-card-review/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def tui_smoke(seconds):
    """Run tui-smoke.sh on a copy whose TUI needs this many more seconds to end after q."""
    tree = scratch / "tree"
    shutil.rmtree(tree, ignore_errors=True)
    tree.mkdir()
    subprocess.run(["git", "init", "-q", str(tree)], check=True)
    for part in ("scripts", "bin", "schemas", "templates", "dashboard", "docs", "stage-cards"):
        if (root / part).is_dir():
            shutil.copytree(root / part, tree / part, symlinks=True, ignore=shutil.ignore_patterns("__pycache__"))
    app = tree / "scripts/lib/tui/app.py"
    text = app.read_text()
    main = 'if __name__ == "__main__":\n'
    require(text.count(main) == 1, "the TUI has no single entry point to slow down")
    app.write_text(text.replace(main, main + f"    import atexit\n    atexit.register(time.sleep, {seconds})\n"))
    require(re.search(r"^import time$", text, re.M), "the TUI no longer imports time")
    return subprocess.run(["bash", str(tree / "scripts/tui-smoke.sh")], cwd=tree, stdin=subprocess.DEVNULL, text=True,
                          capture_output=True, timeout=400)


def tail(result):
    return " ".join((result.stdout + result.stderr).split())[-200:]


def verdict_on_quit(seconds):
    """Repeat a run that fails at another step, at most twice: it says nothing about the quit."""
    for _ in range(3):
        result = tui_smoke(seconds)
        if result.returncode == 0:
            return "passes"
        if "q did not exit" in result.stdout + result.stderr:
            return "fails"
    raise AssertionError(f"three runs failed before the quit was judged: {tail(result)}")


def case_slow_host_passes():
    require(verdict_on_quit(1.2) == "passes", "a quit that takes 1.2 seconds longer fails tui-smoke.sh")


def case_waiting_quit_fails():
    require(verdict_on_quit(4) == "fails", "a quit that takes four seconds longer passes tui-smoke.sh")


def case_skill():
    text = re.sub(r"<!--.*?-->", "", REVIEW.read_text(encoding="utf-8"), flags=re.S)
    step = re.search(r"^3\. \*\*Baseline\.\*\*(.*?)(?=^4\. )", text, re.M | re.S)
    require(step, "card-review lost its Baseline step")
    sentences = re.split(r"(?<=\.)\s+", " ".join(re.sub(r"[*`]", "", step[1]).split()))
    windows = [" ".join(sentences[n:n + 3]) for n in range(len(sentences))]
    want = (r"time limit", r"ten times", r"on the base", r"uptime", r"\bmiss", r"leave the Check out|do not list")
    require(any(all(re.search(p, w) for p in want) for w in windows),
            "card-review step 3 does not run a timed Check ten times on the base before a card lists it")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, OSError, subprocess.SubprocessError) as error:
        sys.exit(f"FAIL: 430-timed-checks-hold-on-the-base: {name}: {' '.join(str(error).split())}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 430-timed-checks-hold-on-the-base\n'
