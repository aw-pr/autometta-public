#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/243-card-test-dependency-baselines.md
python3 -IB - "$root" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

scripts = Path(sys.argv[1]) / "scripts"
errors = []

def expect(case, condition, detail):
    if not condition:
        errors.append(f"FAIL: 243: {case}: {detail}")

with tempfile.TemporaryDirectory() as directory:
    fixture = Path(directory).resolve()
    repo = fixture / "subscriber"
    repo.mkdir()
    card = Path("stage-cards/90-replay.md")
    (repo / card.parent).mkdir()
    predecessor = "89-provider"
    seat = fixture / "seat"
    seat.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n')
    seat.chmod(0o700)
    env = dict(os.environ, AUTOMETTA_CODEX_BIN=str(seat), GIT_CONFIG_NOSYSTEM="1",
               GIT_CONFIG_GLOBAL=os.devnull, HOME=str(fixture/"home"),
               AUTOMETTA_HOME=str(fixture/"control"), PHAT_CONTROLLER_HOME=str(fixture/"control"))

    def git(*args):
        return subprocess.check_output(
            ["git", "-c", "user.name=fixture", "-c", "user.email=fixture@local",
             "-c", "core.hooksPath=/dev/null", *args], cwd=repo, env=env, text=True).strip()

    git("init", "-q", "-b", "dev")
    oracle = repo / "red.sh"
    oracle.write_text("#!/bin/sh\n# AUTOMETTA-CONTRACT-" + "BEGIN card=" + str(card) +
                      "\nexit 1\n# AUTOMETTA-CONTRACT-" + "END\n")
    digest = subprocess.check_output([scripts/"check-contract-test-gate.sh","print",oracle],
                                     text=True).strip()

    def write_card(checks, dependency=False):
        dependency_line = f"- **Depends on:** {predecessor}\n" if dependency else ""
        (repo/card).write_text(f"""# Stage card 90: replay

## Metadata

- **Worker:** Codex Fixture <codex-fixture@local>
- **Verifier:** Claude Fixture <claude-fixture@local>
- **Dispatch:** serial
- **Base branch:** dev
- **Open decisions:** none
{dependency_line}
## Objective

Replay fixture checks.

## Deliverables

1. Observe fixture commands.

## Checks

{checks}

## Acceptance criteria

1. Inspect the replay receipt.

## Contract test

- **Test file:** `red.sh`
- **Assertions digest:** `{digest}`

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
""")
        git("add", "--", card, "red.sh")
        git("commit", "-qm", "prepare fixture")

    def replay():
        run = subprocess.run([scripts/"card-test.sh",repo,card,"--timeout","20"],
                             env=env, text=True, capture_output=True)
        receipt = json.loads((repo/"state/card-tests/90-replay.json").read_text())
        expect("receipt HEAD", receipt.get("base_commit") == git("rev-parse","HEAD"), receipt)
        return run.returncode, {row["check"]:row for row in receipt["results"]}

    def rows(result, number, status, evidence):
        prefixes = ("check-", "sandbox-check-")
        if (status, evidence) == ("PASS", "expected green, exit 0"):
            # A green that passes in the seat is not run again on the host.
            expect(f"check-{number} not repeated", f"check-{number}" not in result, result.get(f"check-{number}"))
            prefixes = ("sandbox-check-",)
        for prefix in prefixes:
            row = result.get(prefix+str(number), {})
            expect(prefix+str(number), row.get("status") == status and evidence in row.get("reason",""), row or result.get("lint"))

    write_card("- green: test ! -e node_modules\n- red: false")
    _, result = replay()
    rows(result, 1, "PASS", "expected green, exit 0")

    dep = repo/"node_modules"
    (dep/"fixture-tool").mkdir(parents=True)
    (dep/".bin").mkdir()
    tool = dep/"fixture-tool/tool"
    tool.write_text('#!/bin/sh\nset -eu\ntest "$(cat node_modules/fixture-tool/value)" = original\nprintf changed >node_modules/fixture-tool/value\n')
    tool.chmod(0o755)
    (dep/"fixture-tool/value").write_text("original")
    (dep/".bin/fixture-tool").symlink_to("../fixture-tool/tool")
    write_card("- green: test ! -L node_modules && node_modules/.bin/fixture-tool\n- red: false")
    # The replay must execute the package from a fresh private tree.
    _, result = replay()
    rows(result, 1, "PASS", "expected green, exit 0")
    rows(result, 2, "PASS", "expected red, exit 1")
    expect("source isolation", (dep/"fixture-tool/value").read_text() == "original", tool)
    (dep/".bin/escape").symlink_to("../../red.sh")
    _, result = replay()
    for prefix in ("check-", "sandbox-check-"):
        row = result.get(prefix+"1", {})
        expect("unsafe implicit dependencies", row.get("status") == "WARN" and
               "Unsafe node_modules symlink" in row.get("reason",""), row)
    (dep/".bin/escape").unlink()

    write_card(f"- red: false\n- red/green after {predecessor}: test -f landed.txt", dependency=True)
    state = repo/"state/state.yaml"
    prep = git("rev-parse", "HEAD")

    def set_state(status, commit=None, integration=None):
        head = dict(id=predecessor, status=status)
        if commit:
            head["commit"] = commit
        if integration:
            head["integration"] = {"state": integration}
        state.write_text(json.dumps({"stages":[head, {"id":"90-replay","status":"pending",
                                               "depends_on":[predecessor]}]}))

    _, result = replay()
    rows(result, 1, "PASS", "expected red, exit 1")
    rows(result, 2, "WARN", predecessor)
    set_state("pending")
    _, result = replay()
    rows(result, 2, "PASS", "expected red, exit 1")

    git("switch", "-qc", "dependency")
    (repo/"landed.txt").write_text("dependency")
    git("add", "landed.txt")
    git("commit", "-qm", "land dependency")
    landed = git("rev-parse", "HEAD")
    git("switch", "-q", "dev")
    set_state("completed", landed, "awaiting")
    _, result = replay()
    rows(result, 2, "PASS", "expected red, exit 1")
    set_state("completed", landed, "merged")
    _, result = replay()
    rows(result, 2, "PASS", "expected red, exit 1")
    git("merge", "--ff-only", landed)
    expect("distinct bases", prep != landed, (prep, landed))
    set_state("completed", landed, "awaiting")
    _, result = replay()
    rows(result, 2, "FAIL", "expected red, exit 0")
    set_state("completed", landed, "merged")
    status, result = replay()
    rows(result, 2, "PASS", "expected green, exit 0")
    expect("landed replay succeeds", status == 0 and result.get("frozen-test",{}).get("reason") ==
           "expected red, exit 1", result.get("lint"))

    original = (repo/card).read_text()
    (repo/card).write_text(original.replace(f"after {predecessor}:", "after 88-other:"))
    lint = subprocess.run([scripts/"card-lint.sh","--strict","--json",card], cwd=repo,
                          env=env, text=True, capture_output=True)
    findings = json.loads(lint.stdout)["findings"]
    expect("undeclared dependency diagnostic", lint.returncode == 1 and len(findings) == 1 and
           "88-other" in findings[0][1], findings)

for error in errors:
    print(error, file=sys.stderr)
sys.exit(bool(errors))
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 243 card-test dependency baselines'
