#!/usr/bin/env bash
# Frozen contract test for stage card 455: card-test refuses a card that claims
# a smoke whose opt-out marker another card contradicts, until it claims that
# card too. Offline: temporary repositories, no Codex. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$scratch/config" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export AUTOMETTA_ROOT="$root" AUTOMETTA_CODEX_BIN="$scratch/absent-codex"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$XDG_CONFIG_HOME"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/455-claimed-optout-conflict.md
python3 -I - "$root" "$scratch" "${@:-all}" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
gate = root / "scripts/check-contract-test-gate.sh"
tag = "AUTOMETTA-" + "CONTRACT"
smoke, other = "scripts/shared-smoke.sh", "scripts/second-smoke.sh"
owner, second = "stage-cards/40-owner.md", "stage-cards/41-second.md"
ours = "stage-cards/90-ours.md"
NONE = f"#!/usr/bin/env bash\n# {tag}-NONE reason=fixture\necho ok\n"
PROSE = "agent-sdk permitted on both credentials; api-sdk\n  still refused on a subscription token"
SHA = "sha256:" + "a" * 64
count = 0


def fail(case, evidence):
    sys.exit(f"FAIL: 455-claimed-optout-conflict: {case}: {evidence}")


def git(*args):
    subprocess.run(["git", *args], check=True, capture_output=True)


def names(test, digest):
    """An earlier card whose Contract test names test and declares digest."""
    return f"# Earlier card\n\n## Contract test\n\n- **Test file:** `{test}`\n- **Assertions digest:** {digest}\n"


def card(claims, field="Path claims"):
    route = "" if field == "Path claims" else "- **Dispatch:** serial\n- **Depends on:** 40-owner\n"
    return f"""# Stage card 90: fixture

## Metadata

- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>
- **Worker:** Claude Fixture Worker <claude-fixture-worker@local>
- **Verifier:** Gemini Fixture Verifier <gemini-fixture-verifier@local>
{route}- **{field}:** {claims}
- **Open decisions:** none

## Objective

Fixture.

## Inputs

- `README.md`

## Deliverables

1. `README.md`: fixture.

## Acceptance criteria

1. Fixture.

## Contract test

- **Test file:** None
- **Assertions digest:** None
- **Oracle proof:** fixture

## Budget

- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 10 minutes
"""


def fresh(files):
    global count
    count += 1
    repo = scratch / f"repo-{count}"
    repo.mkdir()
    os.chdir(repo)
    git("init", "-q")
    git("config", "user.name", "fixture")
    git("config", "user.email", "fixture@local")
    for name, text in {"README.md": "fixture\n", ".gitignore": "state/\n", **files}.items():
        Path(name).parent.mkdir(parents=True, exist_ok=True)
        Path(name).write_text(text)
        if name.endswith(".sh"):
            Path(name).chmod(0o755)
    git("add", "-A")
    git("commit", "-qm", "base")


def admit():
    """Exit status, output and the receipt's rows for the conflict."""
    done = subprocess.run([root / "bin/autometta", "card-test", ".", ours],
                          capture_output=True, text=True, stdin=subprocess.DEVNULL)
    rows = json.loads(Path("state/card-tests/90-ours.json").read_text())["results"]
    broken = [r for r in rows if r["status"] == "FAIL" and r["check"] != "contract-claims"]
    if broken:
        fail("setup", f"the fixture card fails for another reason: {broken}")
    return done.returncode, done.stdout, [r for r in rows if r["check"] == "contract-claims"]


def refused(case, files, pairs):
    """Refused, and the row names each smoke, its contradicting card and what to do."""
    fresh(files)
    status, output, rows = admit()
    if status != 1 or [r["status"] for r in rows] != ["FAIL"] or "FAIL contract-claims " not in output:
        fail(case, f"wanted one FAIL contract-claims row and exit 1, got exit {status} and {rows}")
    for path, naming, declared in pairs:
        for want in (f"{path}: {tag}-NONE contradicts {naming}, which declares {declared}", f"claim {naming}"):
            if want not in rows[0]["reason"]:
                fail(case, f"the row does not say {want!r}: {rows[0]['reason']}")
    return rows[0]["reason"]


def accepted(case, files):
    fresh(files)
    status, _, rows = admit()
    if status != 0 or any(r["status"] != "PASS" for r in rows):
        fail(case, f"wanted no refusal, got exit {status} and {rows}")


def conflict():
    """Every shape of digest line the change gate reads as a contradiction."""
    for case, digest, declared in [
        ("prose, as card 99 had", PROSE, "agent-sdk permitted on both credentials; api-sdk"),
        ("a placeholder, as card 32 had", "<<fill at dispatch>>", "<<fill at dispatch>>"),
        ("a digest", f"`{SHA}`", SHA),
        ("two digest lines", f"None\n- **Assertions digest:** `{SHA}`", "duplicate Assertions digest declaration"),
    ]:
        refused(f"conflict: {case}", {smoke: NONE, owner: names(smoke, digest), ours: card(f"README.md, {smoke}")},
                [(smoke, owner, declared)])
        # The gate says the same of a candidate that touches the smoke.
        with open(smoke, "a") as handle:
            handle.write("echo more\n")
        touched = subprocess.run(["bash", str(gate), "--worktree"], capture_output=True, text=True)
        if touched.returncode != 1 or f"contradicts {owner}, which declares {declared}" not in touched.stderr:
            fail("setup", f"{case}: the change gate accepts the candidate: {touched.stderr!r}")


def scope():
    """A dependent card lists its files on a Scope line."""
    refused("scope", {smoke: NONE, owner: names(smoke, PROSE), ours: card(f"README.md, {smoke}", "Scope")},
            [(smoke, owner, "agent-sdk permitted")])


def union():
    """One card may carry both lines. A conflict on either is found, and a claim on either lifts one."""
    both = lambda paths, scope: card(f"README.md, {paths}\n- **Scope:** {scope}")
    refused("union: a conflict on each line",
            {smoke: NONE, other: NONE, owner: names(smoke, PROSE), second: names(other, "to follow"), ours: both(smoke, other)},
            [(smoke, owner, "agent-sdk permitted"), (other, second, "to follow")])
    accepted("union: the card on the Scope line", {smoke: NONE, owner: names(smoke, PROSE), ours: both(smoke, owner)})
    accepted("union: the smoke on the Scope line", {smoke: NONE, owner: names(smoke, PROSE), ours: both(owner, smoke)})


def every():
    """Every conflict is named at once: two smokes, one of them with two cards, one card in another directory."""
    far = "docs/stages/07-far.md"
    refused("every", {smoke: NONE, other: NONE, owner: names(smoke, PROSE), second: names(other, f"`{SHA}`"),
                      far: names(f"{smoke}, {other}", "to follow"), ours: card(f"README.md, {smoke}, {other}")},
            [(smoke, owner, "agent-sdk permitted"), (other, second, SHA),
             (smoke, far, "to follow"), (other, far, "to follow")])


def amended():
    """Claiming the contradicting card lifts the refusal, for that card alone."""
    files = {smoke: NONE, owner: names(smoke, PROSE), ours: card(f"README.md, {smoke}, {owner}")}
    accepted("amended: Path claims", files)
    accepted("amended: Scope", {**files, ours: card(f"README.md, {smoke}, {owner}", "Scope")})
    accepted("amended: the directory of cards", {**files, ours: card(f"README.md, {smoke}, stage-cards")})
    reason = refused("amended: one of two",
                     {**files, second: names(smoke, "to follow")}, [(smoke, second, "to follow")])
    if owner in reason:
        fail("amended: one of two", f"the claimed card is still named: {reason}")


def quiet():
    """No refusal where the change gate would have none, or the card does not claim the smoke."""
    ordinary = card(f"README.md, {smoke}")
    accepted("quiet: None", {smoke: NONE, owner: names(smoke, "None"), ours: ordinary})
    accepted("quiet: None with a reason", {smoke: NONE, owner: names(smoke, "None (never frozen)"), ours: ordinary})
    accepted("quiet: no card names it", {smoke: NONE, owner: names(other, PROSE), ours: ordinary})
    accepted("quiet: not claimed", {smoke: NONE, owner: names(smoke, PROSE), ours: card("README.md")})
    accepted("quiet: a directory", {smoke: NONE, owner: names(smoke, PROSE), ours: card("README.md, scripts")})
    accepted("quiet: not there yet", {owner: names(smoke, PROSE), ours: ordinary})
    accepted("quiet: no opt-out marker", {smoke: NONE.replace(tag, "FIXTURE"), owner: names(smoke, PROSE), ours: ordinary})


def in_flight():
    """The verbs a seat and a commit use do not judge claims, though this card's claims conflict."""
    oracle, block = "scripts/oracle-smoke.sh", "echo frozen"
    digest = "sha256:" + hashlib.sha256(block.encode()).hexdigest()
    fresh({smoke: NONE, owner: names(smoke, PROSE), ours: card(f"README.md, {smoke}, {other}"), other: NONE,
           "stage-cards/42-oracle.md": names(oracle, f"`{digest}`"),
           oracle: f"#!/usr/bin/env bash\n# {tag}-BEGIN card=stage-cards/42-oracle.md\n{block}\n# {tag}-END\n"})
    base = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    # Two candidates the change gate accepts: the claimed smoke without a conflict, and the claiming card itself.
    for path in (other, ours):
        with open(path, "a") as handle:
            handle.write("# touched\n")
    git("add", "-A")
    for args, want in ((["--verify-card", ours, "--base", base], None), (["--worktree"], ""), ([], ""),
                       (["print", oracle], digest + "\n")):
        done = subprocess.run(["bash", str(gate), *args], capture_output=True, text=True)
        if done.returncode or "contradicts" in done.stdout + done.stderr or want is not None and (done.stdout, done.stderr) != (want, ""):
            fail(f"in_flight: {args[0] if args else 'staged'}", f"exit {done.returncode}: {(done.stdout + done.stderr).strip()!r}")


cases = {entry.__name__: entry for entry in (conflict, scope, union, every, amended, quiet, in_flight)}
chosen = list(cases) if sys.argv[3:] == ["all"] else sys.argv[3:]
for name in chosen:
    if name not in cases:
        fail("setup", f"no such case: {name}")
    cases[name]()
print(f"PASS: 455-claimed-optout-conflict ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
