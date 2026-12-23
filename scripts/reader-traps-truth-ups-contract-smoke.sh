#!/usr/bin/env bash
# Frozen contract for stage card 400. Each case reads one instruction where a
# reader follows it and checks that it no longer leads them wrong. The cases
# name required elements, not sentences.
#
# Usage: reader-traps-truth-ups-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/400-reader-traps-truth-ups.md
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "400-reader-traps-truth-ups"
RUNBOOK = "docs/runbook.md"
SETUP = "skills/autometta-setup/SKILL.md"
REFERENCE = "skills/autometta-setup/REFERENCE.md"
DEPS = "scripts/check-deps.sh"
PATTERN = "Manual orchestrator dispatch pattern"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)


def section(rel, start):
    """Body of the one heading, level 2 or 3, that starts with `start`."""
    lines, fence, heads = read(rel).splitlines(), False, []
    for number, line in enumerate(lines):
        if line.lstrip().startswith("```"):
            fence = not fence
        match = None if fence else re.match(r"(#{2,3}) (.*)", line)
        if match:
            heads.append((number, len(match[1]), match[2]))
    found = [head for head in heads if head[2].startswith(start)]
    require(len(found) == 1, f"{rel}: expected one section headed '{start}', found {len(found)}")
    number, level, _ = found[0]
    end = next((n for n, depth, _ in heads if n > number and depth <= level), len(lines))
    return "\n".join(lines[number + 1:end])


def step(text, where, number):
    """One top-level numbered item, up to the next one."""
    found = [part for part in re.split(r"(?m)^(?=\d+\. )", text) if part.startswith(f"{number}. ")]
    require(len(found) == 1, f"{where}: expected one step {number}, found {len(found)}")
    return found[0]


def flat(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def commands(text, name):
    """Lines of code blocks, and inline code spans, that run `name`."""
    blocks = re.findall(r"(?ms)^\s*```\w*\n(.*?)^\s*```", text)
    prose = re.sub(r"(?ms)^\s*```\w*\n.*?^\s*```", "", text)
    code = [line for block in blocks for line in block.replace("\\\n", " ").splitlines()]
    code += [" ".join(span.split()) for span in re.findall(r"`([^`]+)`", prose)]
    return [line for line in code if re.search(name, line)]


def says(text, where, *patterns):
    for pattern in patterns:
        require(re.search(pattern, flat(text)), f"{where}: nothing says {pattern}")


def case_claude_dispatch():
    where = f"CLAUDE.md, {PATTERN}"
    launches = [c for c in commands(section("CLAUDE.md", PATTERN), r"\bclaude -p\b") if "op-fetch" in c]
    require(launches, f"{where}: the Claude launch line is gone")
    for line in launches:
        require(re.search(r"claude -p --dangerously-skip-permissions\b", line),
                f"{where}: the Claude launch cannot act without a person: {line}")
        require("</dev/null" in line and "bypassPermissions" not in line, f"{where}: the Claude launch lost its form: {line}")


def runbook(marker):
    """The one runbook step whose commands run `marker`."""
    found = [part for part in re.split(r"(?m)^(?=\d+\. |## )", read(RUNBOOK)) if re.match(r"\d+\. ", part) and commands(part, marker)]
    require(len(found) == 1, f"{RUNBOOK}: {len(found)} steps run {marker}, want 1")
    return found[0]


def case_one_repo_halt():
    text = runbook(r"--reset-halt")
    require("autometta status" in text, f"{RUNBOOK}: the halt step lost its status read")
    for line in commands(text, r"tick --reset-halt"):
        require(re.search(r"--reset-halt <repo-path>", line), f"{RUNBOOK}: the halt step resets every subscriber: {line.strip()}")
    says(text, f"{RUNBOOK}, the halt step", r"\b(?:no|without|omit\w*|leav\w+ out)\b[^.]*\b(?:every|all)\b[^.]*\b(?:subscribers?|repos?)\b")


def case_requeue_keeps_budget():
    text = runbook(r"requeue-stage\.sh")
    for line in commands(text, r"requeue-stage\.sh"):
        require(re.search(r"requeue-stage\.sh --keep-budget <repo-path> <stage-id>", line),
                f"{RUNBOOK}: the requeue step clears the halt unasked: {line.strip()}")
    says(text, f"{RUNBOOK}, the requeue step", r"\b(?:without|omit\w*|leav\w+ out|plain)\b[^.]*\bclears?\b[^.]*\bhalt\b[^.]*\bconsecutive[- ]failure",
         r"\bautometta-requeue\b")
    parts = re.split(r"(?<=[.])\s+", flat(text))
    for number, part in enumerate(parts):
        if re.search(r"\bclears?\b[^.]*\bhalt\b", part):
            near = " ".join(parts[number:number + 2])
            require(re.search(r"\bcaps?\b", near) and re.search(r"\b(?:unless|except|only|while|if|when)\b", near) and re.search(r"\bexit(?:s|ing)? 3\b|\b(?:keeps?|stays?|remains?|leaves?)\b", near),
                    f"{RUNBOOK}, the requeue step: says the halt always clears, but an exhausted spend cap keeps it: {part}")


def pass_two(number):
    return step(section(SETUP, "Pass 2 adoption"), f"{SETUP}, Pass 2", number)


def case_state_stays_ignored():
    where = f"{SETUP}, Pass 2 step 5"
    text = flat(pass_two(5))
    require(not re.search(r"\bcommit \.gitignore, state/", text), f"{where}: still commits runtime state")
    for sentence in re.split(r"(?<=[.])\s+", text):
        told = "state/state.yaml" in sentence and re.search(r"\b(?:commit|track|add)\b", sentence)
        spared = re.search(r"\b(?:not|never|leave|uncommitted|untracked)\b|\binit (?:lists|names|prints|suggests|calls)\b", sentence)
        require(not told or spared, f"{where}: still commits runtime state: {sentence}")
    says(pass_two(5), where, r"\bstate/ [^.]*\.gitignore|\.gitignore[^.]*\bstate/", r"\bcommit\b[^.]*\.gitignore",
         r"\binit\b[^.]*\bstate/state\.yaml", r"token_cap_total")
    adopt = section(REFERENCE, "When to adopt pass 2")
    adds = commands(adopt, r"\bgit\b.*\badd\b.*\.gitignore")
    require(adds, f"{REFERENCE}: the commit after init is gone")
    for line in adds:
        require("state/" not in line.split("#")[0], f"{REFERENCE}: still commits runtime state: {line.strip()}")
    before = adopt.split(adds[0])[0]
    told = [part for line in before.splitlines() for part in re.split(r"(?<=[.])\s+", line)] + re.split(r"(?<=[.])\s+", " ".join(before.split()))
    require(any(re.search(r"(?:\b|\\n)state/(?![\w.])", part) and ".gitignore" in part and re.search(r">>|\b(?:add|append|put|list)\b", part) for part in told),
            f"{REFERENCE}: nothing before the commit adds state/ to .gitignore, and init ignores only state/logs/")
    require(not re.search(r"\bshould track state/", flat(read(REFERENCE))), f"{REFERENCE}: still says the repo should track runtime state")


def case_schedule_already_installed():
    body = section(SETUP, "Pass 2 adoption")
    require(not re.search(r"\binstall a cron entry\b", flat(body)), f"{SETUP}, Pass 2: the opening still tells every host to install cron")
    where = f"{SETUP}, Pass 2 step 6"
    says(pass_two(6), where, r"\bmacos\b[^.]*\binit\b[^.]*\b(?:already|has)\b[^.]*\blaunchagent\b|\binit\b[^.]*\b(?:already|has)\b[^.]*\blaunchagent\b[^.]*\bmacos\b",
         r"\b(?:not|no|never)\b[^.]*\bcron\b", r"\b(?:other hosts?|elsewhere|non-macos|linux)\b[^.]*\bcron\b", r"docs/setup\.md section 4")
    require("cron" not in flat(pass_two(7)), f"{SETUP}, Pass 2 step 7: still hands the loop to cron")
    says(pass_two(7), f"{SETUP}, Pass 2 step 7", r"autometta tick once")


def through_op_fetch(rel, text, family, least):
    lines = [c for c in commands(text, family) if "<prompt>" in c or "$prompt" in c]
    require(len(lines) >= least, f"{rel}: the {family} fallback is gone")
    for line in lines:
        require(re.search(r"\bop-fetch\b[^|;]*? -- " + family, line), f"{rel}: a dispatch runs outside op-fetch: {line.strip()}")
        require("</dev/null" in line, f"{rel}: a dispatch lost its stdin redirect: {line.strip()}")


def case_fallback_through_op_fetch():
    text = step(section(SETUP, "Step 4."), f"{SETUP}, Step 4", 4)
    through_op_fetch(SETUP, text, "codex exec", 1)
    through_op_fetch(SETUP, text, "claude -p", 1)
    require(any("claude -p --dangerously-skip-permissions" in c for c in commands(text, "claude -p")), f"{SETUP}: the Claude fallback lost its autonomy flag")
    says(text, f"{SETUP}, Step 4", PATTERN.lower(), r"\bapi\b", r"\bsubscription\b")
    through_op_fetch(REFERENCE, read(REFERENCE), "codex exec", 1)


def case_deps_comment():
    lines = (root / DEPS).read_text(encoding="utf-8").splitlines()
    at = next((n for n, line in enumerate(lines) if line.startswith("if command -v agent-whoami")), None)
    require(at is not None, f"{DEPS}: the agent-whoami check is gone")
    start = at
    while start and lines[start - 1].startswith("#"):
        start -= 1
    comment = " ".join(line.lstrip("# ") for line in lines[start:at])
    named = sorted(set(re.findall(r"[\w-]+\.(?:sh|py)", comment)) - {"mcp-hub-dev-rules.md"})
    require(named, f"{DEPS}: the comment names no script that needs agent-whoami")
    for name in named:
        path = root / "scripts" / name
        code = [l for l in path.read_text(encoding="utf-8").splitlines() if not l.lstrip().startswith("#")] if path.is_file() else []
        require(any("agent-whoami" in l for l in code), f"{DEPS}: the comment says {name} needs agent-whoami, and it never calls it")


def case_deps_still_required():
    """The check itself is unchanged: present passes, absent is named and fails."""
    tree, tools = scratch / "tree", scratch / "tools"
    for name in ("scripts", "templates", "bin"):
        (tree / name).mkdir(parents=True)
    for name in ("check-deps.sh", "resolve-root.sh"):
        shutil.copy(root / "scripts" / name, tree / "scripts" / name)
    (tree / "bin/autometta").symlink_to("/usr/bin/false")
    tools.mkdir()
    for name in ("bash", "cut", "dirname", "find", "readlink", "grep", "awk", "sed"):
        (tools / name).symlink_to(shutil.which(name))
    for name in ("jq", "git", "codex", "claude", "python3", "yq", "op-fetch", "op", "tmux", "agent-whoami"):
        (tools / name).symlink_to("/usr/bin/false")
    env = {"HOME": str(scratch), "PATH": str(tools)}

    def probe():
        result = subprocess.run([str(tools / "bash"), str(tree / "scripts/check-deps.sh")], env=env, text=True, capture_output=True, timeout=60)
        return result.returncode, [line for line in result.stdout.splitlines() if line.split()[1:2] == ["agent-whoami"]]

    code, rows = probe()
    require(code == 0 and rows == ["PASS agent-whoami"], f"{DEPS}: with agent-whoami present: exit {code}, {rows}")
    os.unlink(tools / "agent-whoami")
    code, rows = probe()
    require(code == 1 and len(rows) == 1 and rows[0].startswith("MISSING agent-whoami "), f"{DEPS}: without agent-whoami: exit {code}, {rows}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run in cases.items():
    if only and only != name:
        continue
    try:
        run()
    except AssertionError as error:
        print(f"FAIL: {CARD}: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 400-reader-traps-truth-ups\n'
