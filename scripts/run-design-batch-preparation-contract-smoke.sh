#!/usr/bin/env bash
# Usage: run-design-batch-preparation-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/374-run-design-batch-preparation.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import os
import re
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "374-run-design-batch-preparation"
DESIGN = "skills/autometta-run-design/SKILL.md"
REVIEW = "skills/autometta-weekly-review/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return (root / rel).read_text(encoding="utf-8")


def section(text, heading):
    """The body under the first heading matching the pattern, to the next heading as high."""
    body, level, fence = [], None, False
    for line in text.splitlines():
        if line.lstrip().startswith("```"):
            fence = not fence
        match = None if fence else re.match(r"(#{2,3}) (.*)", line)
        if level is None:
            if match and re.search(heading, match[2], re.I):
                level = len(match[1])
            continue
        if match and len(match[1]) <= level:
            break
        body.append(line)
    require(level is not None, f"missing section {heading}")
    return "\n".join(body)


def blocks(text):
    """Paragraphs and list items, each with its wrapped lines joined."""
    out, current = [], []
    for line in text.splitlines():
        if not line.strip() or re.match(r"\s*(?:[-*]|\d+\.)\s", line):
            out.append(current)
            current = []
        current.append(line)
    out.append(current)
    joined = [" ".join(re.sub(r"[*`]", "", " ".join(b)).lower().split()) for b in out]
    return [b for b in joined if b]


def one_block(text, label, *patterns):
    for block in blocks(text):
        if all(re.search(pattern, block) for pattern in patterns):
            return block
    raise AssertionError(f"{label}: no single paragraph or list item carries all of {list(patterns)}")


def case_seat_inputs():
    one_block(section(read(DESIGN), r"^1\. "), "section 1, per-seat inputs",
              r"private|gitignored|untracked", r"interpreter",
              r"(?:fresh|clean|new) (?:run )?worktree",
              r"(?:each|every|both) (?:\w+ )?seats?|worker and (?:the )?verifier",
              r"before [^.]*queu|(?:not|never) [^.]*queu")


def case_fresh_chat_design():
    one_block(section(read(DESIGN), r"^1\. "), "section 1, fresh parent chat",
              r"(?:fresh|new) chat", r"handover", r"\bshort\b")


def case_fresh_chat_review():
    text = section(read(REVIEW), r"^Procedure")
    step = re.search(r"^7\. .*?(?=^8\. )", text, re.M | re.S)
    require(step, "weekly review lost step 7")
    one_block(step[0], "weekly review step 7",
              r"(?:fresh|new) chat", r"written handover|handover (?:note|file)",
              r"decision", r"approved (?:proposal )?ids?", r"autometta-run-design")


def case_measured_basis():
    spend = section(read(DESIGN), r"^5\. Spend plan")
    one_block(spend, "section 5, measured spend basis",
              r"spend basis", r"measured", r"comparable", r"landed",
              r"cost[- ]log", r"stage id|name (?:that|the) (?:card|stage)")
    one_block(spend, "section 5, headroom rule", r"p95", r"headroom rule")


def case_backup_design():
    one_block(section(read(DESIGN), r"^1\. "), "section 1, backing up preparation",
              r"back\w* up|backup", r"private", r"lane branch", r"own names?", r"docs/setup\.md",
              r"git-push-check", r"\bpush\b", r"\bask\b", r"\bhold\b", r"report")


def git(*args, cwd, ok=True):
    result = subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args],
                            cwd=cwd, env=ENV, text=True, capture_output=True, timeout=30)
    if ok:
        require(result.returncode == 0, f"fixture git {args[0]}: {result.stderr.strip()[:200]}")
        return result.stdout.strip()
    return result


ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "TMPDIR": str(scratch),
       "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_TERMINAL_PROMPT": "0"}


def case_backup_commands():
    """Run the documented commands where the clone's own guard refuses the push."""
    text = section(read("docs/setup.md"), r"\bpreparation\b")
    require("--no-verify" not in text, "docs/setup.md backup section names --no-verify")
    fences = re.findall(r"^```(?:sh|bash)\n(.*?)^```", text, re.M | re.S)
    require(len(fences) == 1, f"docs/setup.md backup section has {len(fences)} shell blocks, expected 1")
    work = scratch / "backup"
    remote, main, clone, stub = work / "private.git", work / "main", work / "clone", work / "bin"
    stub.mkdir(parents=True)
    checker = stub / "git-push-check"
    checker.write_text("#!/bin/sh\nprintf '%s\\n' \"$*\" >>\"$CHECK_LOG\"\n[ -n \"$VERDICT\" ] || exit 127\nprintf '%b\\n' \"$VERDICT\"\n")
    checker.chmod(0o755)
    git("init", "-q", "--bare", str(remote), cwd=work)
    git("init", "-q", "-b", "dev", str(main), cwd=work)
    git("commit", "-q", "--allow-empty", "-m", "base", cwd=main)
    git("remote", "add", "origin", str(remote), cwd=main)
    git("push", "-q", "origin", "dev", cwd=main)
    git("clone", "-q", str(remote), str(clone), cwd=work)
    hook = clone / ".git/hooks/pre-push"
    hook.parent.mkdir(exist_ok=True)
    hook.write_text("#!/bin/sh\necho 'one dated branch only' >&2\nexit 1\n")
    hook.chmod(0o755)
    branch = "cards/demo-lane"
    git("checkout", "-q", "-b", branch, cwd=clone)
    base = git("rev-parse", "dev", cwd=main)
    expected = {"refs/heads/dev": base}
    rounds = (("ASK\\tnot a plain PUSH", False), ("HOLD\\tPUSH refused here", False), ("", False),
              ("PUSH\\torigin", True), ("PUSH\\torigin", True))
    for number, (verdict, pushes) in enumerate(rounds, 1):
        git("commit", "-q", "--allow-empty", "-m", f"card {number}", cwd=clone)
        tip = git("rev-parse", "HEAD", cwd=clone)
        refused = git("push", "origin", branch, cwd=clone, ok=False)
        require(refused.returncode != 0 and "one dated branch only" in refused.stderr,
                "fixture clone accepted the push")
        log = work / f"check-{number}"
        run = subprocess.run(["bash", "-uc", fences[0]], cwd=main, text=True, capture_output=True, timeout=30,
                             env=dict(ENV, CLONE=str(clone), BRANCH=branch, VERDICT=verdict, CHECK_LOG=str(log),
                                      PATH=f"{stub}:{ENV['PATH']}"))
        label = verdict.split("\\t")[0] or "no verdict"
        require(log.exists() and "origin" in log.read_text() and branch in log.read_text(),
                f"{label}: git-push-check was not asked about this push")
        if pushes:
            require(run.returncode == 0, f"{label}: the commands exit {run.returncode}: {run.stderr.strip()[:200]}")
            expected[f"refs/heads/{branch}"] = tip
        elif verdict:
            require(label in run.stdout + run.stderr, f"{label}: the verdict is not shown")
        refs = dict(reversed(line.split()) for line in
                    git("for-each-ref", "--format=%(objectname) %(refname)", cwd=remote).splitlines())
        require(refs == expected, f"round {number} ({label}): the private remote holds {sorted(refs)}, expected {sorted(expected)}")
    require(git("symbolic-ref", "--short", "HEAD", cwd=main) == "dev"
            and git("rev-parse", "HEAD", cwd=main) == base
            and not git("status", "--porcelain", cwd=main), "backup commands moved the main checkout")


def case_combined_rehearsal():
    one_block(section(read(DESIGN), r"^1\. "), "section 1, combined stand-in rehearsal",
              r"stand-ins?", r"merge|combin", r"queue order", r"\bchecks\b",
              r"one at a time|serially|in turn", r"before [^.]*(?:admission|admit|queu)", r"scratch|disposable|throwaway",
              r"authorised amendment", r"amended", r"\blist\b")


def case_quiet_timing():
    one_block(section(read(DESIGN), r"^1\. "), "section 1, timing pass",
              r"timing", r"quiet", r"serial|one at a time", r"after [^.]*drafts?\b[^.]*cold reads?|after [^.]*cold reads?[^.]*drafts?")


def case_reseated_worker():
    one_block(section(read(DESIGN), r"^2\. Pairing"), "section 2, reseated worker",
              r"reseat", r"prob", r"worker", r"hardware", r"network", r"packages?", r"\brequires\b")


def case_repair_routes():
    one_block(section(read(DESIGN), r"^2\. Pairing"), "section 2, single-provider run",
              r"referee", r"fixer", r"route", r"worker and (?:the )?verifier", r"before [^.]*single-provider|single-provider [^.]*before")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except AssertionError as error:
        sys.exit(f"FAIL: {CARD}: {name}: {error}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 374-run-design-batch-preparation\n'
