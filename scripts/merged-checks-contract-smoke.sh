#!/usr/bin/env bash
# Usage: merged-checks-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/422-merged-checks.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AI_QUOTA_DIR="$scratch/quota" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export AUTOMETTA_CODEX_LIVE_READ=1 AUTOMETTA_CLAUDE_LIVE_READ=1
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AI_QUOTA_DIR"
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
TOOL = root / "scripts/merged-checks.sh"
DESIGN = root / "skills/autometta-run-design/SKILL.md"
WORKER = "Autometta-Worker: GPT-6.2 Sol <gpt-6-2-sol@local>"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          text=True, capture_output=True, check=True, timeout=30).stdout.strip()


def commit(repo, subject, files, landed=True):
    for name, text in files.items():
        (repo / name).parent.mkdir(exist_ok=True)
        (repo / name).write_text(text)
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", subject, *(["-m", WORKER] if landed else []))


def card(stage, *checks):
    return {f"stage-cards/{stage}.md": f"# Stage card {stage}\n\n## Metadata\n\n## Checks\n\n"
            + "".join(f"- green: {check}\n" for check in checks) + "\n## Budget\n"}


class World:
    """A live checkout and two build clones, in the shape of the 23 December cutover."""

    def __init__(self, name, conflict=False, slow=None):
        self.base = scratch / name
        self.base.mkdir()
        self.log = self.base / "ran.log"
        self.live, self.a, self.b = (self.base / n for n in ("live", "clone-a", "clone-b"))
        self.live.mkdir()
        git(self.live, "init", "-q")
        commit(self.live, "49-old: landed before the batch",
               {"tick.txt": "call=plain\n", "panel.txt": "launch=free\n", **card("49-old", self.script("old", "exit 9"))})
        for clone in (self.a, self.b):
            git(self.base, "clone", "-q", "--no-hardlinks", str(self.live), str(clone))
        # 50 lands green; 51 breaks it in the same clone and does not list its Check.
        commit(self.a, "50-landing: a landing", self.smoke("landing", "grep -q call=plain tick.txt")
               | card("50-landing", "bash scripts/landing.sh"))
        commit(self.a, "51-option: an option goes first", {"tick.txt": "call=option\n"}
               | card("51-option", self.script("common", "true"), self.script("home", self.homes())))
        # 52 relies on the panel as it is; 60 changes the panel in the other clone.
        commit(self.a, "52-access: host access", self.smoke("access", "grep -q launch=free panel.txt")
               | card("52-access", "bash scripts/access.sh"))
        commit(self.a, "53-queued: a card that waits", card("53-queued", self.script("queued", "false")), landed=False)
        commit(self.b, "60-panel: the panel records first", {"panel.txt": "launch=recorded\n"}
               | card("60-panel", self.script("common", "true"), self.script("flaky", self.flaky()))
               | ({"tick.txt": "call=other\n"} if conflict else {}))
        commit(self.b, "61-bare: a landed card without Checks", card("61-bare"))
        if slow:
            commit(self.b, "62-slow: slow", card("62-slow", slow))
        (self.a / "tick.txt").write_text("call=plain\nuncommitted\n")
        (self.live / "loose.txt").write_text("keep\n")
        self.before = [self.state(repo) for repo in (self.live, self.a, self.b)]

    def script(self, name, body):
        return f'echo "+{name}" >>"{self.log}"; {body}; code=$?; echo "-{name}" >>"{self.log}"; (exit $code)'

    def smoke(self, name, body):
        return {f"scripts/{name}.sh": self.script(name, body) + "\n"}

    def flaky(self):
        return f'test -e "{self.base}/seen" || {{ touch "{self.base}/seen"; false; }}'

    def homes(self):
        return (f'printf "%s\\n" "$HOME" "$AUTOMETTA_HOME" "$PHAT_CONTROLLER_HOME" "$AI_QUOTA_DIR" "$TMPDIR" "$PWD" '
                f'"$AUTOMETTA_CODEX_LIVE_READ$AUTOMETTA_CLAUDE_LIVE_READ" >"{self.base}/homes"; test -d "$HOME"')

    @staticmethod
    def state(repo):
        return {str(path.relative_to(repo)): (path.stat().st_mode, path.read_bytes() if path.is_file() else None)
                for path in repo.rglob("*")}

    def untouched(self):
        for repo, before in zip((self.live, self.a, self.b), self.before):
            after = self.state(repo)
            changed = sorted(name for name in before.keys() | after.keys() if before.get(name) != after.get(name))
            require(not changed, f"{repo.name} was changed: {changed[:5]}")

    def args(self, *extra):
        require(TOOL.is_file(), "scripts/merged-checks.sh is missing")
        return ["bash", str(TOOL), "--out", str(self.base / "out"), *extra, str(self.live), str(self.a), str(self.b)]

    def run(self, *extra):
        result = subprocess.run(self.args(*extra), cwd=self.base, stdin=subprocess.DEVNULL, text=True,
                                capture_output=True, timeout=200)
        require("Traceback" not in result.stderr, " ".join(result.stderr.split())[-200:])
        return result

    def ran(self):
        return self.log.read_text().split() if self.log.exists() else []


def table(text):
    rows = [[cell.strip() for cell in re.split(r"(?<!\\)\|", line)[1:-1]] for line in text.splitlines() if line.startswith("|")]
    return rows[0] if rows else [], {row[1]: row[2:] for row in rows[2:]}


main = None


def report():
    global main
    if main is None:
        world = World("main")
        main = world, world.run()
    return main


def case_finds_both():
    world, result = report()
    require(result.returncode == 0, f"a pass with reds exits {result.returncode}, expected 0: {result.stderr.strip()[-200:]}")
    head, reds = table(result.stdout)
    require(head == ["Check", "Card", "merged", "merged again", "live", "clone-a", "clone-b"], f"table head: {head}")
    require(reds.get("50-landing") == ["1", "1", "127", "1", "127"], f"a red that one clone holds: {reds.get('50-landing')}")
    require(reds.get("52-access") == ["1", "1", "127", "0", "127"], f"a red that only the merge shows: {reds.get('52-access')}")
    require(reds.get("60-panel", [])[:2] == ["1", "0"], f"a red that does not repeat: {reds.get('60-panel')}")
    require(len(reds) == 3, f"red rows: {sorted(reds)}")
    tips = [git(repo, "rev-parse", "HEAD") for repo in (world.live, world.a, world.b)]
    require(all(tip in result.stdout for tip in tips), "the report does not name the three commits")
    require((world.base / "out/report.md").read_text().strip() == result.stdout.strip(), "report.md is not the printed report")
    require(re.search(r"operator", result.stdout), "the report does not leave a red to the operator")


def case_landed_only():
    world, result = report()
    ran = [entry[1:] for entry in world.ran() if entry[0] == "+"]
    require("queued" not in ran, "a card that has not landed was run")
    require("old" not in ran, "a card that landed before LIVE was run")
    require(re.search(r"5 (?:Checks|commands)", result.stdout, re.I), "the report does not count the five distinct Checks")
    require("61-bare" in result.stdout, "a landed card without Checks is not named")
    require(ran.count("common") == 1, "a Check that two cards share ran more than once")


def case_serial():
    world, _ = report()
    ran = world.ran()
    require(len(ran) > 8 and all(a[0] == "+" and b == "-" + a[1:] for a, b in zip(ran[::2], ran[1::2])),
            f"Checks overlapped: {ran}")


def case_isolated():
    world, _ = report()
    seen = (world.base / "homes").read_text().split("\n")
    require(len(set(seen[:4])) == 4 and all(value and not value.startswith(str(scratch)) for value in seen[:6]),
            f"a Check saw the caller's homes or checkout: {seen}")
    require(len(seen[4]) <= 40, f"TMPDIR is too long for a socket: {seen[4]}")
    require(seen[6] == "00", "live quota reads are not switched off")
    require(not any(Path(value).exists() for value in seen[:6]), "temporary directories were left behind")


def case_sources_untouched():
    world, _ = report()
    world.untouched()
    head, reds = table((world.base / "out/report.md").read_text())
    require(reds["50-landing"][3] == "1", "an uncommitted edit was tested")


def case_conflict():
    world = World("conflict", conflict=True)
    result = world.run()
    require(result.returncode == 1 and "tick.txt" in result.stderr and "clone-b" in result.stderr,
            f"a conflict: exit {result.returncode}, expected 1 with the clone and the file: {result.stderr.strip()[-200:]}")
    require(not world.ran() and "|" not in result.stdout, "Checks ran on a tree that did not merge")
    world.untouched()


def case_all_green():
    world = World("green")
    for repo in (world.a, world.b):
        git(repo, "reset", "-q", "--hard", git(world.live, "rev-parse", "HEAD"))
    commit(world.a, "70-good: good", card("70-good", world.script("good", "true")))
    result = world.run()
    require(result.returncode == 0 and "0 red" in result.stdout and "|" not in result.stdout,
            f"a pass with no red: exit {result.returncode}: {result.stdout.strip()[-200:]}")


def case_fresh_again():
    world = World("fresh")
    for repo in (world.a, world.b):
        git(repo, "reset", "-q", "--hard", git(world.live, "rev-parse", "HEAD"))
    commit(world.a, "70-dirt: leaves files", card("70-dirt", 'touch dirt.txt "$HOME/dirt.txt"', "sleep 30"))
    commit(world.a, "71-tree: wants a clean tree", card("71-tree", "test ! -e dirt.txt"))
    commit(world.a, "72-home: wants a clean home", card("72-home", 'test ! -e "$HOME/dirt.txt"'))
    commit(world.a, "73-edited: a card corrected later", card("73-edited", world.script("before", "false")))
    commit(world.a, "card(73): correct a Check", card("73-edited", world.script("after", "false")), landed=False)
    result = world.run("--timeout", "2")
    require(result.returncode == 0, f"exit {result.returncode}: {result.stderr.strip()[-200:]}")
    _, reds = table(result.stdout)
    require(reds.get("70-dirt", [])[:2] == ["124", "124"], f"a Check past --timeout: {reds.get('70-dirt')}")
    require(reds.get("71-tree") == ["1", "0", "0", "0", "0"], f"the second run is not in a new checkout: {reds.get('71-tree')}")
    require(reds.get("72-home") == ["1", "0", "0", "0", "0"], f"the second run does not have new homes: {reds.get('72-home')}")
    require("+before" not in world.ran() and "+after" in world.ran(), f"the Checks are not those of the card as merged: {world.ran()}")


def case_interrupted():
    for number in (signal.SIGTERM, signal.SIGINT):
        interrupt(number)


def interrupt(number):
    name = number.name.lower()
    late, started = scratch / f"{name}.late", scratch / f"{name}.started"
    world = World(name, slow=f'pwd >"{started}"; (trap "" TERM INT HUP; sleep 8; echo late >"{late}") & wait')
    run = subprocess.Popen(world.args(), cwd=world.base, stdin=subprocess.DEVNULL, text=True, start_new_session=True,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    deadline = time.monotonic() + 90
    while not (started.exists() and started.read_text().strip()) and time.monotonic() < deadline and run.poll() is None:
        time.sleep(0.1)
    require(started.exists(), "the slow Check never started")
    began = time.monotonic()
    os.kill(run.pid, number)
    try:
        out, _ = run.communicate(timeout=7)
    except subprocess.TimeoutExpired:
        os.killpg(run.pid, signal.SIGKILL)
        raise AssertionError("it did not stop") from None
    require(run.returncode in (128 + number, -number) and "|" not in out, f"stopped with exit {run.returncode}")
    require(not Path(started.read_text().strip()).exists(), "the merged tree was left behind")
    time.sleep(max(0.0, 11 - (time.monotonic() - began)))
    require(not late.exists(), "the running Check's child survived")
    world.untouched()


def case_refuses():
    world = World("refuse")
    def attempt(label, args):
        require(TOOL.is_file(), "scripts/merged-checks.sh is missing")
        result = subprocess.run(["bash", str(TOOL), *map(str, args)], cwd=world.base, stdin=subprocess.DEVNULL, text=True,
                                capture_output=True, timeout=60)
        require(result.returncode == 2 and result.stderr.strip() and "Traceback" not in result.stderr and not world.ran(),
                f"{label}: exit {result.returncode}, expected 2 with a reason and no Check run")
    out = world.base / "fresh"
    attempt("no --out", (world.live, world.a))
    attempt("no clone", ("--out", out, world.live))
    attempt("absent clone", ("--out", out, world.live, world.base / "absent"))
    attempt("a directory inside a checkout", ("--out", out, world.live, world.a / "scripts"))
    attempt("text limit", ("--out", out, "--timeout", "soon", world.live, world.a))
    require(not out.exists(), "a refusal made the output directory")
    out.mkdir()
    (out / "report.md").write_text("earlier\n")
    attempt("an output directory in use", ("--out", out, world.live, world.a))
    require((out / "report.md").read_text() == "earlier\n", "an earlier report was overwritten")


def case_skill():
    text = re.sub(r"<!--.*?-->", "", DESIGN.read_text(encoding="utf-8"), flags=re.S)
    section = re.search(r"^## 4\. .*?(?=^## )", text, re.M | re.S)
    require(section, "run-design lost section 4")
    blocks = [" ".join(re.sub(r"[*`]", "", b).split()) for b in re.split(r"\n\s*\n", section[0])]
    want = (r"scripts/merged-checks\.sh --out", r"both clones are idle", r"before (?:a|any|every) cutover",
            r"[Rr]eport[^.]* operator", r"blocks nothing")
    require(any(all(re.search(p, b) for p in want) for b in blocks),
            "run-design section 4 does not say when to run scripts/merged-checks.sh and that a red blocks nothing")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, ValueError, KeyError, IndexError, OSError, subprocess.SubprocessError) as error:
        sys.exit(f"FAIL: 422-merged-checks: {name}: {' '.join(str(error).split())}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 422-merged-checks\n'
