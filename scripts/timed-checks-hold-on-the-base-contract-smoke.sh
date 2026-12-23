#!/usr/bin/env bash
# Usage: timed-checks-hold-on-the-base-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/430-timed-checks-hold-on-the-base.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import ast
import re
import sys
from pathlib import Path
from types import SimpleNamespace

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
REVIEW = root / "skills/autometta-card-review/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Clock:
    now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


def quit_after(seconds):
    """Call the smoke's own RunningApp.quit on a clock that only its waiting moves. None if it passes, else its message."""
    source = re.search(r"^class RunningApp:\n(?:[ ].*\n|\n)+", (root / "scripts/tui-smoke.sh").read_text(), re.M)
    require(source, "tui-smoke.sh lost its RunningApp class")
    clock = Clock()
    names = dict(time=clock, termios=SimpleNamespace(ECHO=8, ICANON=2, tcgetattr=lambda terminal: [10] * 7),
                 os=SimpleNamespace(write=lambda *_: 1, close=lambda *_: None, waitstatus_to_exitcode=lambda status: status))
    exec(source[0], names)

    class App(names["RunningApp"]):
        def __init__(self):
            self.status, self.terminal, self.before = None, 0, [10] * 7

        def pump(self):
            if clock.now >= seconds:
                self.status = 0

    try:
        App().quit()
    except AssertionError as error:
        return str(error)
    return None


def case_limit():
    for seconds in (0.5, 2.5, 2.9):
        message = quit_after(seconds)
        require(message is None, f"a quit that takes {seconds} seconds fails tui-smoke.sh: {message}")
    for seconds in (3.1, 4, 30):
        message = quit_after(seconds)
        require(message is not None, f"a quit that takes {seconds} seconds passes tui-smoke.sh")
        require(re.search(r"\b(?:three|3) seconds\b", message), f"the failure does not name the limit: {message}")


def case_poll_outlasts_the_limit():
    plan = re.search(r"^primary = RunningApp\((\[.*?^\]), ", (root / "scripts/tui-smoke.sh").read_text(), re.M | re.S)
    require(plan, "tui-smoke.sh lost the plan of its primary app")
    delays = {row["marker"]: row["delay"] for row in ast.literal_eval(plan[1])}
    require(delays.get("mid-poll", 0) >= 10, f"the poll that q interrupts takes {delays.get('mid-poll')} seconds, too close to the limit")


def case_skill():
    text = re.sub(r"<!--.*?-->", "", REVIEW.read_text(encoding="utf-8"), flags=re.S)
    step = re.search(r"^3\. \*\*Baseline\.\*\*(.*?)(?=^4\. )", text, re.M | re.S)
    require(step, "card-review lost its Baseline step")
    sentences = re.split(r"(?<=\.)\s+", " ".join(re.sub(r"[*`]", "", step[1]).split()))
    windows = [" ".join(sentences[n:n + 3]) for n in range(len(sentences))]
    want = (r"time limit", r"ten times (?:in a row|running|consecutively)|ten consecutive", r"on the base", r"record", r"uptime", r"\bmiss",
            r"leave the Check out|do not list", r"limit (?:\w+ )?repaired|repair (?:its|the) limit")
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
    except (AssertionError, AttributeError, KeyError, OSError, SyntaxError, TypeError, ValueError) as error:
        sys.exit(f"FAIL: 430-timed-checks-hold-on-the-base: {name}: {' '.join(str(error).split())}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 430-timed-checks-hold-on-the-base\n'
