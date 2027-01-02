#!/usr/bin/env bash
# Frozen contract for stage card 503. Card-test replays a Claude worker's Checks
# with the access dispatch gives the Codex verifier. Offline: the sandbox launcher
# is a stand-in that refuses under :workspace, and every repository is temporary.
#
# Usage: gui-verifier-replay-access-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/503-card-test-gui-verifier-access.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "503-card-test-gui-verifier-access"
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
HOST = "- **Requires host access:** verifier\n- **Host access reason:** reads the process table\n"
PANEL = "- **Verifier panel:** true\n"
OWNER, SMOKE = "stage-cards/484-gui-worker-replay-access.md", "scripts/gui-worker-replay-access-contract-smoke.sh"
APPROVED = "yes to all as recommended, card the trigger and standing yes"  # 29 December 2026
BEFORE = "76b949f92e026fd010964eafe124111db3a98f003abc8a91bf15e5e560b4d07e"
AFTER = "4870f676deb2fe6074a2fc52b13a819023bc034c27f838129604818ac348fe63"
HISTORY = "fff73b17ee4749d6bf4309970bb38e6e28df6ff95cf84b76e6ca29474178b8bf"


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def git(*args):
    subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@local", *args], cwd="repo",
                   check=True, capture_output=True)


def replay(metadata="", worker=OPUS, verifier=SOL_VERIFIER, scripts=root / "scripts", **settings):
    """The rows and the profile of each sandbox run."""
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
    return rows, Path("profiles").read_text().split()


def ran(label, want, result):
    """WANT is the profile of both Checks in the sandbox, or None for no sandbox run."""
    rows, used = result
    # Under WORKSPACE the green fails in the seat, passes on the host and fails in the seat again.
    runs = {FULL: 2, WORKSPACE: 3, None: 0}[want]
    expect(used == [want] * runs, f"{label}: the Checks ran under {used}, not {runs} times under {want}")
    if want == FULL:
        expect("check-1" not in rows, f"{label}: a green that passed in the seat ran again on the host: {rows.get('check-1')}")
    else:
        expect(rows.get("check-1", {}).get("status") == "PASS", f"{label}: the green's host row is not PASS: {rows}")
    seen = rows.get("sandbox-check-1")
    if want is None:
        expect(seen is None, f"{label}: {seen}")
    else:
        expect(seen["status"] == ("PASS" if want == FULL else "FAIL") and ("danger-full-access" in seen["reason"]) == (want == FULL),
               f"{label}: {seen}")


def case_gui():
    """Every value dispatch takes for true reaches a Codex verifier's replay."""
    for value in ("true", "True", "TRUE", "yes", "1"):
        ran(value, FULL, replay(GUI.format(value)))
    ran("first line wins", FULL, replay(GUI.format("true") + GUI.format("false")))
    ran("a narrower setting", FULL, replay(GUI.format("true"), AUTOMETTA_CODEX_SANDBOX="read-only"))
    ran("a wider setting", FULL, replay(GUI.format("true"), AUTOMETTA_CODEX_SANDBOX="danger-full-access"))
    ran("beside the host access line", FULL, replay(GUI.format("true") + HOST))
    ran("a panel", FULL, replay(GUI.format("true") + PANEL))
    ran("a panel under the SDK", FULL, replay(GUI.format("true") + PANEL, AUTOMETTA_CODEX_TRANSPORT="sdk"))
    ran("a panel by environment, under the SDK", FULL,
        replay(GUI.format("true"), AUTOMETTA_VERIFIER_PANEL="1", AUTOMETTA_CODEX_TRANSPORT="sdk"))
    Path("repo/.autometta.local.yaml").write_text("codex:\n  sandbox: read-only\n")
    ran("a narrower manifest", FULL, replay(GUI.format("true")))
    Path("repo/.autometta.local.yaml").write_text("codex:\n  sandbox: danger-full-access\n")
    ran("a wider manifest", FULL, replay(GUI.format("true")))
    Path("repo/.autometta.local.yaml").unlink()
    ran("the CLI by name", FULL, replay(GUI.format("true"), AUTOMETTA_CODEX_TRANSPORT="cli"))


def case_pairings():
    """What holds today for every other pairing and line."""
    for label, worker, verifier, plain, gui, host in (
            ("Codex and Claude", SOL, OPUS, WORKSPACE, FULL, WORKSPACE),
            ("Codex and Codex", SOL, SOL_VERIFIER, WORKSPACE, FULL, WORKSPACE),
            ("Claude and Claude", OPUS, OPUS, None, None, None)):
        ran(f"{label}, no line", plain, replay(worker=worker, verifier=verifier))
        ran(f"{label}, GUI", gui, replay(GUI.format("true"), worker=worker, verifier=verifier))
        ran(f"{label}, host access", host, replay(HOST, worker=worker, verifier=verifier))
        ran(f"{label}, both", gui, replay(GUI.format("true") + HOST, worker=worker, verifier=verifier))
    ran("Claude and Codex, no line", WORKSPACE, replay())
    ran("Claude and Codex, host access", FULL, replay(HOST))


def case_not_granted():
    """No other card gains access."""
    for value in ("false", "YES", "tRUE", "true "):
        ran(repr(value), WORKSPACE, replay(GUI.format(value)))
    ran("first line wins", WORKSPACE, replay(GUI.format("false") + GUI.format("true")))
    ran("network only", WORKSPACE, replay("- **Requires network:** true\n"))
    ran("a wider setting", WORKSPACE, replay(AUTOMETTA_CODEX_SANDBOX="danger-full-access"))
    ran("a narrower setting", WORKSPACE, replay(AUTOMETTA_CODEX_SANDBOX="read-only"))
    ran("a panel, no line", WORKSPACE, replay(PANEL))
    ran("the SDK verifier", WORKSPACE, replay(GUI.format("true"), AUTOMETTA_CODEX_TRANSPORT="sdk"))
    manifest = Path("repo/.autometta.local.yaml")
    manifest.write_text("verifier:\n  codex:\n    transport: sdk\n")
    ran("the SDK by manifest", WORKSPACE, replay(GUI.format("true")))
    manifest.write_text("codex:\n  sandbox: danger-full-access\n")
    ran("a wider manifest", WORKSPACE, replay())
    manifest.write_text("codex:\n  sandbox: read-only\n")
    ran("a narrower manifest", WORKSPACE, replay())


def case_option():
    """The option prints one line or nothing. It starts nothing and writes nothing."""
    def tree():
        return {str(path): path.read_bytes() for path in Path("repo").rglob("*") if path.is_file() and path.name != "index"}

    card = Path("repo/stage-cards/90-example.md")
    for label, metadata, verifier, want in (("the line", GUI.format("true"), SOL_VERIFIER, "danger-full-access\n"), ("no line", "", SOL_VERIFIER, ""),
                                            ("host access only", HOST, SOL_VERIFIER, ""), ("a Claude verifier", GUI.format("true"), OPUS, "")):
        card.write_text(CARD.format(metadata=metadata, worker=OPUS, verifier=verifier))
        Path("profiles").write_text("")
        before = tree()
        proc = subprocess.run([root / "scripts/spawn-verifier.sh", "--print-gui-access", card.absolute(), Path("repo").absolute()],
                              text=True, capture_output=True, timeout=60)
        expect(proc.returncode == 0 and proc.stdout == want, f"{label}: exit {proc.returncode}, printed {proc.stdout!r}: {proc.stderr[-200:]}")
        expect(tree() == before, f"{label}: the option changed the repository")
        expect(Path("profiles").read_text() == "", f"{label}: the option started Codex")


def case_same_rule():
    """The replay follows dispatch's own rule: a value added to it there counts here."""
    scripts = Path("tree/scripts").absolute()
    shutil.copytree(root / "scripts", scripts, symlinks=True)
    for name in ("templates", "schemas"):
        shutil.copytree(root / name, scripts.parent / name, symlinks=True)
    ran("control", WORKSPACE, replay(GUI.format("granted"), scripts=scripts))
    with (scripts / "models.sh").open("a") as models:
        models.write("""
eval "shipped_$(declare -f resolve_codex_sandbox_decision)"
resolve_codex_sandbox_decision() {
  if [[ "$2" == granted ]]; then printf 'danger-full-access gui\\n'; else shipped_resolve_codex_sandbox_decision "$@"; fi
}
""")
    ran("a value added to dispatch", FULL, replay(GUI.format("granted"), scripts=scripts))
    ran("no line", WORKSPACE, replay(scripts=scripts))


def case_docs():
    """The replay's reference section says so."""
    text = (root / "docs/dispatch-contract.md").read_text()
    text = " ".join(text.split("\nCommit the card and test on the intended dispatch base", 1)[1]
                    .split("Read the results in order.", 1)[0].split())
    expect(any(all(term in sentence for term in ("worker is Claude", "Codex verifier", "Requires GUI", "`:danger-full-access`"))
               for sentence in text.replace(". ", ".\n").splitlines()),
           "docs/dispatch-contract.md: no sentence of the card-test section gives a Claude worker's Checks the verifier's GUI access")


def case_owners():
    """Card 484 carries the listed digest, says why and on whose word, and keeps its history."""
    done = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", str(root / SMOKE)],
                          capture_output=True, text=True)
    expect(done.stdout.strip() == f"sha256:{AFTER}", f"{SMOKE} is not amended as card 503 lists: {done.stdout.strip()}")
    text = (root / OWNER).read_text()
    expect(re.findall(r"(?m)^- \*\*Assertions digest:\*\*.*$", text) == [f"- **Assertions digest:** `sha256:{AFTER}`"],
           "card 484 does not declare the new digest")
    body, heading, note = text.partition("\n## Amendment, ")
    expect(heading and re.match(r"\d{1,2} [A-Z][a-z]+ \d{4}\n", note) and not re.search(r"(?m)^#", note),
           "card 484 does not end with one dated Amendment section")
    expect(hashlib.sha256(body.replace(AFTER, BEFORE).rstrip("\n").encode()).hexdigest() == HISTORY,
           "card 484 changed outside its digest line and the new Amendment")
    approval = re.search(r'(?m)^- \*\*Approval:\*\* .*?"([^"\n]{2,})"', (root / f"stage-cards/{NAME}.md").read_text())
    expect(approval and approval[1] == APPROVED, "card 503 does not quote the approval of P-20261229-9972")
    for want in ("ard 503", "P-20261229-9972", APPROVED, SMOKE, BEFORE, AFTER):
        expect(want in note, f"the Amendment does not name {want}")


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
printf 'PASS: 503-card-test-gui-verifier-access\n'
