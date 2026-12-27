#!/usr/bin/env bash
# Usage: run-checks-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/424-run-checks.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import json
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
TOOL = root / "scripts/run-checks.sh"
DESIGN = root / "skills/autometta-run-design/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          text=True, capture_output=True, check=True, timeout=30).stdout.strip()


def card(repo, stage, checks):
    path = repo / f"stage-cards/{stage}.md"
    path.write_text(f"# Stage card {stage}\n\n## Metadata\n\n- **Depends on:** 01-first\n\n## Checks\n\n{checks}\n\n## Budget\n")
    return path


def fixture(name, checks):
    repo = scratch / name
    (repo / "stage-cards").mkdir(parents=True)
    git(repo, "init", "-q")
    (repo / "source.txt").write_text("one\n")
    path = card(repo, "50-subject", checks)
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", "base")
    return repo, path


def call(repo, out, *args, timeout=60):
    require(TOOL.is_file(), "scripts/run-checks.sh is missing")
    return subprocess.run(["bash", str(TOOL), *(["--out", str(out)] if out else []), *map(str, args)], cwd=repo,
                          stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=timeout)


def expect(result, code, label):
    require(result.returncode == code and "Traceback" not in result.stderr,
            f"{label}: exit {result.returncode}, expected {code}: {' '.join((result.stderr or result.stdout).split())[-200:]}")


def rows(out):
    return [row for row in map(json.loads, out.read_text().splitlines()) if "exit" in row]


def step(log, name, body="true"):
    return f'echo "+{name}" >>"{log}"; sleep 0.5; echo "-{name}" >>"{log}"; {body}'


def ran(log):
    return [line[1:] for line in log.read_text().splitlines() if line[0] == "+"] if log.exists() else []


def case_one_file():
    log, out = scratch / "one.log", scratch / "one.jsonl"
    commands = [step(log, "a", "echo seen-a"), step(log, "b", 'echo seen-b >&2; pwd; exit 7'), step(log, "c")]
    repo, path = fixture("one", f"- red: {commands[0]}\n- green: {commands[1]}\n- red/green after 01-first: {commands[2]}")
    result = call(repo, out, path)
    expect(result, 1, "one Check of three is not 0")
    require(log.read_text().split() == ["+a", "-a", "+b", "-b", "+c", "-c"],
            f"the Checks did not run once each, one at a time, in card order: {log.read_text().split()}")
    got = rows(out)
    require([(r["card"], r["check"], r["command"], r["exit"]) for r in got]
            == [("50-subject", n, c, e) for n, c, e in zip((1, 2, 3), commands, (0, 7, 0))], f"result rows: {got}")
    for row in got:
        require(0.4 <= row["seconds"] < 30, f"seconds: {row['seconds']}")
        require(all(type(row[k]) in (int, float) and row[k] >= 0 for k in ("load_before", "load_after")), f"load: {row}")
    require("seen-a" in got[0]["output"] and "seen-b" in got[1]["output"], "a row does not hold its Check's output")
    require(str(repo) in got[1]["output"].split(), "a Check did not run in the checkout root")
    printed = [line.strip() for line in result.stdout.splitlines()]
    require("seen-b" in printed and "seen-a" not in printed, "print the output of a failed Check, and only that")
    require("3 of 3" in result.stdout, "the summary does not count the Checks")
    require(git(repo, "status", "--porcelain") == "", "the command left something in the checkout")


def case_all_pass():
    repo, path = fixture("pass", "- red: true\n- green: test ! -t 0")
    expect(call(repo, scratch / "pass.jsonl", path), 0, "every Check exits 0")


def case_output():
    out = scratch / "output.jsonl"
    require(TOOL.is_file() and os.access(TOOL, os.X_OK), "scripts/run-checks.sh is missing or not executable")
    repo, path = fixture("output", "- green: printf '%04d.' $(seq 1 2000); printf %s \"$RUN_CHECKS_FIXTURE\"")
    os.environ["RUN_CHECKS_FIXTURE"] = "from-the-caller"
    expect(call(repo, out, path), 0, "a Check with 10,000 bytes of output")
    want = ("".join(f"{n:04d}." for n in range(1, 2001)) + "from-the-caller")[-1000:]
    require(rows(out)[0]["output"].endswith(want), "the row does not hold the last 1,000 bytes, or the Check lost the caller's environment")


def case_bound():
    log, out = scratch / "bound.log", scratch / "bound.jsonl"
    one, two = step(log, "a"), step(log, "b")
    repo, path = fixture("bound", f"- green: {one}\n- green: {two}")
    same = card(repo, "51-same", f"- green: {one}\n- green: {two}")
    turned = card(repo, "52-turned", f"- green: {two}\n- green: {one}")
    other = scratch / "bound-two"
    git(scratch, "clone", "-q", str(repo), str(other))
    for name in ("51-same", "52-turned"):
        card(other, name, (repo / f"stage-cards/{name}.md").read_text().split("## Checks\n\n")[1].split("\n\n")[0])
    for label, where, args, want in (("the first run", repo, (path,), "ab"), ("another card with the same Checks", repo, (same,), "ab"),
                                     ("another order", repo, (turned,), "ba"), ("another limit", repo, ("--timeout", 500, turned), ""),
                                     ("another checkout", other, (other / "stage-cards/52-turned.md",), "ba")):
        log.unlink(missing_ok=True)
        expect(call(where, out, *args), 0, label)
        require(ran(log) == list(want), f"{label}: ran {ran(log)}, expected {list(want)}")
        require({r["card"] for r in rows(out)} == {args[-1].stem} and len(rows(out)) == 2, f"{label}: rows {rows(out)}")


def case_goes_on():
    log, out = scratch / "on.log", scratch / "on.jsonl"
    repo, path = fixture("on", "\n".join("- green: " + step(log, name, f"sleep 1; exit {code}")
                                         for name, code in (("a", 5), ("b", 0), ("c", 0))))
    for number in (1, 2, 3):
        result = call(repo, out, "--stop-after", 1, path)
        expect(result, 3 if number < 3 else 1, f"call {number} of 3")
        require(ran(log) == list("abc")[:number], f"call {number}: ran {ran(log)}")
        require(f"{number} of 3" in result.stdout, f"call {number}: the summary does not say how many have run")
    require([r["exit"] for r in rows(out)] == [5, 0, 0], "the file does not hold every call's rows")
    result = call(repo, out, path)
    expect(result, 1, "a finished file")
    require(len(ran(log)) == 3, "a finished file was run again")


def case_changed_tree():
    log, out = scratch / "changed.log", scratch / "changed.jsonl"
    repo, path = fixture("changed", "\n".join("- green: " + step(log, name, "sleep 1") for name in "ab"))
    def edit():
        (repo / "source.txt").write_text("two\n")
    def add():
        (repo / "new.txt").write_text("new\n")
    def change_new():
        (repo / "new.txt").write_text("newer\n")
    def mode():
        (repo / "source.txt").chmod(0o755)
    def commit():
        git(repo, "commit", "-q", "--allow-empty", "-m", "moved")
    def link():
        (repo / "link").symlink_to("source.txt")
    def relink():
        (repo / "link").unlink()
        (repo / "link").symlink_to("new.txt")
    def delete():
        (repo / "source.txt").unlink()
    def ignored():
        (repo / "cache.tmp").write_text("x\n")
    (repo / ".git/info/exclude").write_text("*.tmp\n")
    expect(call(repo, out, "--stop-after", 1, path), 3, "ignored: before")
    ignored()
    expect(call(repo, out, path), 0, "ignored: after")
    require(ran(log) == ["a", "b"], f"an ignored file restarted the run: {ran(log)}")
    out.unlink()
    for change in (edit, add, change_new, mode, commit, link, relink, delete):
        log.unlink(missing_ok=True)
        expect(call(repo, out, "--stop-after", 1, path), 3, f"{change.__name__}: before")
        change()
        expect(call(repo, out, path), 0, f"{change.__name__}: after")
        require(ran(log) == ["a", "a", "b"] and len(rows(out)) == 2,
                f"{change.__name__}: a result from before the change was kept: ran {ran(log)}, {len(rows(out))} rows")
        out.unlink()


def case_check_writes():
    log = scratch / "writes.log"
    repo, path = fixture("writes", f"- green: {step(log, 'a', 'date +%s%N >left.txt; sleep 1')}\n- green: {step(log, 'b')}")
    out = repo / "inside.jsonl"
    expect(call(repo, out, "--stop-after", 1, path), 3, "first call")
    result = call(repo, out, path)
    expect(result, 0, "second call")
    require(ran(log) == ["a", "b"], f"a file left by a Check, or the result file itself, restarted the run: {ran(log)}")
    require([r["changed_tree"] for r in rows(out)] == [True, False], "the Check that changed the checkout is not marked")


def case_times_out():
    late = scratch / "late"
    out = scratch / "slow.jsonl"
    slow = f"(trap '' TERM INT HUP; sleep 6; echo late >\"{late}\") & wait"
    repo, path = fixture("slow", f"- green: {slow}\n- green: true")
    started = time.monotonic()
    expect(call(repo, out, "--timeout", 2, path), 1, "a Check past its limit")
    require([r["exit"] for r in rows(out)] == [124, 0], f"exits {[r['exit'] for r in rows(out)]}, expected 124 then 0")
    time.sleep(max(0.0, 9 - (time.monotonic() - started)))
    require(not late.exists(), "a timed-out Check's child survived")


def start(repo, out, path):
    require(TOOL.is_file(), "scripts/run-checks.sh is missing")
    return subprocess.Popen(["bash", str(TOOL), "--out", str(out), str(path)], cwd=repo, stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)


def wait_for(path):
    deadline = time.monotonic() + 30
    while not path.exists() and time.monotonic() < deadline:
        time.sleep(0.05)
    require(path.exists(), "the Check never started")


def case_one_at_a_time():
    log, first, second = scratch / "lock.log", scratch / "lock-1.jsonl", scratch / "lock-2.jsonl"
    repo, path = fixture("lock", f"- green: {step(log, 'a', 'sleep 4')}")
    run = start(repo, first, path)
    try:
        wait_for(log)
        result = call(repo, second, path)
        expect(result, 2, "a second run in the same checkout")
        require("another" in result.stderr.lower(), "the refusal does not say that another run is live")
    finally:
        run.communicate(timeout=30)
    require(ran(log) == ["a"] and run.returncode == 0, "the second run started a Check, or broke the first")
    expect(call(repo, second, path), 0, "after the first has ended")


def case_interrupted():
    for number in (signal.SIGTERM, signal.SIGINT):
        name = number.name.lower()
        log, late, out = scratch / f"{name}.log", scratch / f"{name}.late", scratch / f"{name}.jsonl"
        hang = f'test -e "{late}.again" || {{ touch "{late}.again"; (trap "" TERM INT HUP; sleep 5; echo late >"{late}") & wait; }}'
        repo, path = fixture(name, f"- green: true\n- green: {step(log, 'b', hang)}")
        run = start(repo, out, path)
        wait_for(Path(f"{late}.again"))
        began = time.monotonic()
        os.killpg(run.pid, number)
        try:
            run.communicate(timeout=4)
        except subprocess.TimeoutExpired:
            os.killpg(run.pid, signal.SIGKILL)
            raise AssertionError(f"{name}: the command did not stop") from None
        require(run.returncode in (-number, 128 + number), f"{name}: exit {run.returncode}")
        require([r["check"] for r in rows(out)] == [1], f"{name}: a Check that was cut off has a result")
        with open(out, "a") as stream:
            stream.write('{"card": "50-sub')
        expect(call(repo, out, path), 0, f"{name}: the next call")
        require([(r["check"], r["exit"]) for r in rows(out)] == [(1, 0), (2, 0)], f"{name}: rows after the next call")
        time.sleep(max(0.0, 8 - (time.monotonic() - began)))
        require(not late.exists(), f"{name}: the Check's child survived")


def case_interrupted_alone():
    log, out, seen = scratch / "alone.log", scratch / "alone.jsonl", scratch / "alone.seen"
    late = scratch / "alone.late"
    hang = f'test -e "{seen}" || {{ echo x >left.txt; touch "{seen}"; (sleep 5; echo late >"{late}") & wait; }}'
    repo, path = fixture("alone", f"- green: {step(log, 'a')}\n- green: {step(log, 'b', hang)}")
    run = start(repo, out, path)
    wait_for(seen)
    began = time.monotonic()
    os.kill(run.pid, signal.SIGTERM)
    try:
        run.communicate(timeout=4)
    except subprocess.TimeoutExpired:
        os.killpg(run.pid, signal.SIGKILL)
        raise AssertionError("a signal to the command alone did not stop it") from None
    expect(call(repo, out, path), 0, "the next call")
    require(ran(log) == ["a", "b", "a", "b"], f"a Check that was cut off after it changed the checkout: ran {ran(log)}")
    time.sleep(max(0.0, 7 - (time.monotonic() - began)))
    require(not late.exists(), "a signal to the command alone left the Check's child running")


def case_several_cards():
    log, out = scratch / "many.log", scratch / "many.jsonl"
    shared, extra = step(log, "a"), step(log, "b")
    repo, path = fixture("many", f"- green: {shared}")
    other = card(repo, "51-other", f"- green: {shared}\n- green: {extra}")
    expect(call(repo, out, path, other), 0, "two cards")
    require([(r["card"], r["check"]) for r in rows(out)] == [("50-subject", 1), ("51-other", 2)] and ran(log) == ["a", "b"],
            f"a Check that two cards share runs once, under the first: {rows(out)}")


def case_refuses():
    log, out = scratch / "refuse.log", scratch / "refuse.jsonl"
    repo, path = fixture("refuse", "- green: " + step(log, "a"))
    none = card(repo, "52-none", "")
    bad = card(repo, "53-bad", "- green: " + step(log, "x") + "\n- maybe: true")
    for label, args in (("no card", ()), ("absent card", (repo / "stage-cards/60-absent.md",)), ("no Checks", (none,)),
                        ("malformed Checks", (bad,)), ("a good card beside a bad one", (path, bad)),
                        ("zero limit", ("--timeout", 0, path)), ("text limit", ("--stop-after", "soon", path)),
                        ("unknown option", ("--force", path))):
        result = call(repo, out, *args)
        expect(result, 2, label)
        require(result.stderr.strip() and not ran(log), f"{label}: a refusal gives its reason and runs nothing")
        require(not out.exists(), f"{label}: a refusal wrote a result file")
    expect(call(repo, None, path), 2, "no --out")
    elsewhere, _ = fixture("refuse-two", "- green: true")
    expect(call(repo, out, path, elsewhere / "stage-cards/50-subject.md"), 2, "cards in two checkouts")
    require(not out.exists() and not ran(log), "cards in two checkouts: something ran")
    foreign = scratch / "notes.txt"
    for text in ("my notes\n", '{"exit": 0}\n', '["a"]\n', "no newline"):
        foreign.write_text(text)
        expect(call(repo, foreign, path), 2, "a file that is not a result file")
        require(foreign.read_text() == text and not ran(log), "a file that is not a result file was changed")


def case_skill():
    text = DESIGN.read_text(encoding="utf-8")
    section = re.search(r"^### Card scope\n(.*?)(?=^##)", text, re.M | re.S)
    require(section, "run-design lost its Card scope section")
    blocks = [" ".join(re.sub(r"[*`]", "", b).split()) for b in re.split(r"\n\s*\n", re.sub(r"<!--.*?-->", "", section[1], flags=re.S))]
    want = (r"scripts/run-checks\.sh --out", r"Dispatch envelope", r"worker and (?:the )?verifier|both roles", r"one at a time", r"exits? 3",
            r"evidence directory")
    require(any(all(re.search(p, b) for p in want) for b in blocks),
            "run-design does not have each card tell both roles to run its Checks with scripts/run-checks.sh")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        sys.exit(f"FAIL: 424-run-checks: {name}: {error}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 424-run-checks\n'
