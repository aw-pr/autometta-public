#!/usr/bin/env bash
# Frozen contract for stage card 444: the reader traps card 400 left in files
# it did not claim. Each case reads one instruction where a reader meets it.
# The cases name required elements, not sentences.
#
# Usage: reader-traps-follow-on-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/444-reader-traps-follow-on.md
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "444-reader-traps-follow-on"
DOC = "docs/setup.md"
GRAPH = "docs/dependency-graph.md"
SKILL = "skills/autometta-setup/SKILL.md"
HOST_SCRIPTS = ("init-host.sh", "subscribe-repo.sh", "attach.sh")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)


def flat(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def line_with(rel, marker):
    found = [line for line in read(rel).splitlines() if marker in line]
    require(len(found) == 1, f"{rel}: expected one line with '{marker}', found {len(found)}")
    return found[0]


def scoped(rel, text):
    """Every reset command in `text` names one repo."""
    resets = re.findall(r"`(autometta tick --reset-halt[^`]*)`", text)
    require(resets, f"{rel}: the reset command is gone: {text[:120]}")
    for command in resets:
        require(re.fullmatch(r"autometta tick --reset-halt <[a-z-]+>", command), f"{rel}: resets every subscriber: {command}")


def case_claude_launch():
    blocks = re.findall(r"(?ms)^```sh\n(.*?)^```", read(DOC))
    launches = [line for block in blocks for line in block.replace("\\\n", " ").splitlines()
                if "op-fetch" in line and re.search(r"\bclaude -p\b", line)]
    require(len(launches) == 1, f"{DOC}: expected one Claude launch, found {len(launches)}")
    line = launches[0]
    require("claude -p --dangerously-skip-permissions " in line, f"{DOC}: the Claude launch cannot act without a person: {line}")
    require('op-fetch $auth_pairs -- ' in line and '"$prompt" </dev/null >log 2>&1 &' in line and "bypassPermissions" not in line,
            f"{DOC}: the Claude launch lost its form: {line}")


def case_each_family_resolves_its_own_pairs():
    """Each launch in the manual block uses pairs resolved for its own family."""
    blocks = [block for block in re.findall(r"(?ms)^```sh\n(.*?)^```", read(DOC)) if "op-fetch" in block and re.search(r"\bclaude -p\b", block)]
    require(len(blocks) == 1, f"{DOC}: expected one block with the manual launches, found {len(blocks)}")
    resolved, launched = None, []
    for line in blocks[0].replace("\\\n", " ").splitlines():
        if line.lstrip().startswith("#"):
            continue
        pairs = re.match(r'\s*auth_pairs="\$\(REPO_ROOT="?\$repo"? scripts/auth-route\.sh (codex|claude)\)"', line)
        if pairs:
            resolved = pairs[1]
        launch = re.search(r"\bop-fetch \$auth_pairs\b.*?-- +(codex exec|claude -p)\b", line)
        if launch:
            launched.append(launch[1])
            require(resolved == launch[1].split()[0], f"{DOC}: the {launch[1]} launch uses auth pairs resolved for {resolved}")
    require(launched == ["codex exec", "claude -p"], f"{DOC}: the manual block launches {launched}")


def case_graph_reset():
    row = line_with(GRAPH, "| Nothing dispatches at all |")
    scoped(GRAPH, row)
    for kept in ("by a person", "once it is safe", "never cleared automatically"):
        require(kept in flat(row), f"{GRAPH}: the row lost '{kept}'")


def case_skill_halt():
    text = line_with(SKILL, "halts mid-run")
    scoped(SKILL, text)
    words = flat(text)
    require(re.search(r"\b(?:unless|while|until|except|if|when)\b[^.]*\bcaps?\b|\bcaps?\b[^.]*\b(?:keeps?|stays?|remains?)\b", words)
            and re.search(r"\bspen(?:d|t|ding)\b|\btokens?\b", words) and re.search(r"\b(?:keeps?|stays?|remains?|unless)\b", words),
            f"{SKILL}: does not say that an exhausted spend cap keeps the halt: {text}")
    require("autometta add-stage <repo-root> <stage-card-path>" in text, f"{SKILL}: the add-stage helper is gone")


def case_skill_drain():
    text = line_with(SKILL, "It is host-level and per run")
    scoped(SKILL, text)
    require("does not unlatch a halt already taken" in flat(text), f"{SKILL}: the drain paragraph lost its limit")


def init(*args):
    """The real bin/autometta over stubs of the three scripts that touch the host."""
    tree = scratch / "root"
    shutil.rmtree(tree, ignore_errors=True)
    for folder in ("bin", "scripts", "schemas"):
        shutil.copytree(root / folder, tree / folder, symlinks=True)
    log = scratch / "calls"
    log.write_text("")
    for name in HOST_SCRIPTS:
        stub = tree / "scripts" / name
        stub.unlink()
        stub.write_text(f'#!/bin/sh\necho "{name} $*" >> "{log}"\n')
        stub.chmod(0o755)
    proc = subprocess.run([tree / "bin/autometta", "init", *args], env=dict(os.environ, AUTOMETTA_ROOT=str(tree)),
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, cwd=scratch)
    return proc, [line.strip() for line in log.read_text().splitlines()]


def case_init_list():
    proc, _ = init("some-repo")
    require(proc.returncode == 0, f"autometta init exits {proc.returncode}: {proc.stderr.strip()[-200:]}")
    words = flat(proc.stdout)
    require("state/state.yaml" not in words and "state/budget.json" not in words, f"autometta init still offers runtime state for commit: {proc.stdout.strip()}")
    require(re.search(r"\badd state/ to \.gitignore\b", words), f"autometta init does not say to ignore state/: {proc.stdout.strip()}")
    require(re.search(r"\bcommit\b[^.]*\.gitignore\b", words), f"autometta init does not say to commit .gitignore: {proc.stdout.strip()}")
    require(re.search(r"\bbefore\b[^.]*\bautometta tick\b", words), f"autometta init lost 'before running autometta tick': {proc.stdout.strip()}")
    require(re.search(r"\.autometta\.local\.yaml stays gitignored\b", words), f"autometta init lost the manifest's rule: {proc.stdout.strip()}")


def case_skill_matches_init():
    """Pass 2 step 5 does not describe a list that init no longer prints."""
    text = flat(line_with(SKILL, "5. Add `state/` to `.gitignore`"))
    require(not re.search(r"\binit (?:lists|names|prints|suggests|calls)\b", text) and "typical files" not in text,
            f"{SKILL}: still says that init lists the state files for commit")
    require(re.search(r"\bstate/state\.yaml\b[^.]*\bstate/budget\.json\b", text) and re.search(r"\b(?:untracked|uncommitted|not commit|never commit)\b", text),
            f"{SKILL}: step 5 no longer says that the state files stay untracked")


def case_init_still_runs():
    proc, calls = init("some-repo")
    require(proc.returncode == 0 and calls == ["init-host.sh", "subscribe-repo.sh some-repo", "attach.sh --ensure some-repo"], f"autometta init runs {calls}")
    proc, calls = init("one", "two")
    require(proc.returncode == 1 and not calls and "usage: autometta init [repo-path]" in proc.stderr, f"two paths: exit {proc.returncode}, ran {calls}")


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
printf 'PASS: 444-reader-traps-follow-on\n'
