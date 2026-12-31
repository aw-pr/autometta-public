#!/usr/bin/env bash
# Frozen contract for stage card 484. Card-test replays a Codex worker's Checks
# with the access dispatch gives that worker. Offline: the sandbox launcher is a
# stand-in that refuses under :workspace, and every repository is temporary.
#
# Usage: gui-worker-replay-access-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/484-gui-worker-replay-access.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "484-gui-worker-replay-access"
CARD = """# Stage card 90: fixture

## Metadata

- **Authored:** 2026-12-28
- **Worker:** {worker}
- **Verifier:** {verifier}
- **Pairing rationale:** the other family, or same-family by choice
- **Open decisions:** none
- **Dispatch:** serial
{metadata}
## Objective

Count fixtures.

## Deliverables

1. Count.

## Checks

- green: bash compile.sh
- red: bash assertion.sh

## Acceptance criteria

1. Verifier: the count is right.

## Contract test

- **Test file:** None
- **Assertions digest:** None

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
"""


SOL, OPUS, SOL_VERIFIER = ("GPT-6.2 Sol <gpt-6-2-sol@local>", "Claude Opus 5.6 <claude-opus-5-6@local>",
                           "GPT-6.1 Sol <gpt-6-1-sol@local>")
FULL, WORKSPACE = ":danger-full-access", ":workspace"
GUI = "- **Requires GUI:** {}\n"


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def git(*args):
    subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", *args], cwd="repo",
                   check=True, capture_output=True)


def replay(metadata="", worker=SOL, verifier=OPUS, scripts=root / "scripts", **settings):
    """The exit, the rows and the profile of each sandbox run."""
    Path("repo/stage-cards/90-example.md").write_text(CARD.format(metadata=metadata, worker=worker, verifier=verifier))
    git("add", "-A")
    git("commit", "-qm", "card", "--allow-empty")
    Path("profiles").write_text("")
    proc = subprocess.run([scripts / "card-test.sh", "repo", "stage-cards/90-example.md"], text=True, capture_output=True,
                          env=dict(os.environ, **settings))
    receipt = Path("repo/state/card-tests/90-example.json")
    expect(receipt.is_file(), f"card-test left no receipt: {proc.stderr.strip()[-300:]}")
    rows = {row["check"]: row for row in json.loads(receipt.read_text())["results"]}
    receipt.unlink()
    expect("check-2" in rows and rows["check-2"]["status"] == "PASS", f"control: the red's host row is not PASS: {rows}")
    return proc.returncode, rows, Path("profiles").read_text().split()


def full(label, result):
    code, rows, used = result
    expect(used == [FULL] * 2, f"{label}: the worker's Checks ran under {used}")
    for check in ("sandbox-check-1", "sandbox-check-2"):
        expect(rows[check]["status"] == "PASS" and "danger-full-access" in rows[check]["reason"], f"{label}: {check}: {rows[check]}")
    expect("check-1" not in rows, f"{label}: a green that passed in the seat ran again on the host: {rows.get('check-1')}")
    expect(code == 0, f"{label}: exit {code}")


def narrow(label, result):
    code, rows, used = result
    # The green fails in the seat, passes on the host and fails in the seat again. The red runs once on each.
    expect(used == [WORKSPACE] * 3, f"{label}: the worker's Checks ran under {used}")
    expect(rows.get("check-1", {}).get("status") == "PASS", f"{label}: the green's host row is not PASS: {rows}")
    expect(rows["sandbox-check-1"]["status"] == "FAIL" and "danger-full-access" not in rows["sandbox-check-1"]["reason"],
           f"{label}: {rows['sandbox-check-1']}")
    expect(code == 1, f"{label}: exit {code}")


def case_gui():
    """Every value dispatch takes for true lifts the sandbox from the worker's Checks."""
    for value in ("true", "True", "TRUE", "yes", "1"):
        full(value, replay(GUI.format(value)))
    full("first line wins", replay(GUI.format("true") + GUI.format("false")))
    full("a narrower setting", replay(GUI.format("true"), AUTOMETTA_CODEX_SANDBOX="read-only"))
    full("a Codex verifier too", replay(GUI.format("true"), verifier=SOL_VERIFIER))


def case_not_gui():
    """Every other card replays as today."""
    narrow("no line", replay())
    for value in ("false", "YES", "tRUE", "true "):
        narrow(repr(value), replay(GUI.format(value)))
    narrow("first line wins", replay(GUI.format("false") + GUI.format("true")))
    narrow("network only", replay("- **Requires network:** true\n"))
    narrow("a wider setting", replay(AUTOMETTA_CODEX_SANDBOX="danger-full-access"))
    Path("repo/.autometta.local.yaml").write_text("codex:\n  sandbox: danger-full-access\n")
    narrow("a wider manifest", replay())


def case_claude_worker():
    """A Claude worker has no Codex sandbox to lift, so its Checks run with the Codex verifier's access."""
    narrow("no line", replay(worker=OPUS, verifier=SOL_VERIFIER))
    full("with the line", replay(GUI.format("true"), worker=OPUS, verifier=SOL_VERIFIER))


def case_same_rule():
    """The replay follows dispatch's own rule: a value added to it there counts here."""
    scripts = Path("tree/scripts").absolute()
    shutil.copytree(root / "scripts", scripts, symlinks=True)
    for name in ("templates", "schemas"):
        shutil.copytree(root / name, scripts.parent / name, symlinks=True)
    narrow("control", replay(GUI.format("granted"), scripts=scripts))
    with (scripts / "models.sh").open("a") as models:
        models.write("""
eval "shipped_$(declare -f resolve_codex_sandbox_decision)"
resolve_codex_sandbox_decision() {
  if [[ "$2" == granted ]]; then printf 'danger-full-access gui\\n'; else shipped_resolve_codex_sandbox_decision "$@"; fi
}
""")
    full("a value added to dispatch", replay(GUI.format("granted"), scripts=scripts))
    narrow("no line", replay(scripts=scripts))


def case_docs():
    """The replay's reference section says so."""
    text = (root / "docs/dispatch-contract.md").read_text()
    text = " ".join(text.split("\nCommit the card and test on the intended dispatch base", 1)[1]
                    .split("Read the results in order.", 1)[0].split())
    expect("Checks for a Codex worker still use `:workspace`." not in text, "docs/dispatch-contract.md: the old rule stands")
    expect(any(all(term in sentence for term in ("Codex worker", "Requires GUI", "`:danger-full-access`"))
               for sentence in text.replace(". ", ".\n").splitlines()),
           "docs/dispatch-contract.md: no sentence of the card-test section gives the worker's access under Requires GUI")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: {NAME}: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for key in [key for key in os.environ if key.startswith(("GIT_", "AUTOMETTA_", "PHAT_CONTROLLER_"))]:
    del os.environ[key]
os.environ.pop("SEAT", None)
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        os.chdir(tmp)
        launcher = Path("launcher")
        launcher.write_text('#!/bin/sh\nwhile [ "$1" != -- ]; do [ "$1" != -P ] || SEAT=$2; shift; done\nshift\n'
                            f'echo "$SEAT" >>{tmp}/profiles\nexport SEAT\nexec "$@"\n')
        launcher.chmod(0o700)
        os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                          AUTOMETTA_CODEX_BIN=tmp + "/launcher", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
        Path("repo/stage-cards").mkdir(parents=True)
        for file, text in ((".gitignore", "state/\n.autometta.local.yaml\n"),
                           ("compile.sh", 'test "${SEAT:-}" != :workspace || { echo "module cache: Operation not permitted"; exit 1; }\n'),
                           ("assertion.sh", "echo 'the count is wrong'\nexit 1\n")):
            Path("repo", file).write_text(text)
        git("init", "-q", "-b", "dev")
        git("add", "-A")
        git("commit", "-qm", "base")
        try:
            cases[name]()
        except Failed as reason:
            print(f"FAIL: {NAME}: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
        os.chdir("/")
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 484-gui-worker-replay-access\n'
