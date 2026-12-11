#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/241-reviewed-card-baselines.md
python3 -IB - "$root" <<'PY'
import json
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
with tempfile.TemporaryDirectory() as directory:
    repo = Path(directory)
    subprocess.run(["git", "init", "-q", "-b", "dev", repo], check=True)
    card = repo / "90-scope.md"

    def lint(command, prose=""):
        card.write_text(f"""# Stage card 90: scope

## Metadata

- **Worker:** Codex Fixture <codex-fixture@local>
- **Verifier:** Claude Fixture <claude-fixture@local>
- **Open decisions:** none
- **Dispatch:** serial

## Objective

Check the candidate scope. {prose}

## Deliverables

1. Check fixture scope.

## Checks

- green: {command}

## Acceptance criteria

1. Review the candidate scope.

## Contract test

None

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
""")
        run = subprocess.run([root/"scripts/card-lint.sh", "--strict", "--json", card],
                             cwd=repo, text=True, capture_output=True)
        return run.returncode, json.loads(run.stdout)["findings"]

    controls = [
        ('git diff --name-only "$dispatch_base" HEAD', ""),
        ("git diff --name-only $(git merge-base dev HEAD) HEAD", ""),
        ("printf '%s\\n' 'git diff --name-only dev'", "Example only: `git diff --name-only dev`."),
        ("git diff --name-only HEAD -- dev", ""),
    ]
    for command, prose in controls:
        result = lint(command, prose)
        if result != (0, []):
            sys.exit(f"FAIL: 241: valid scope control rejected: {command}: {result}")
    for command in ("git diff --name-only dev", "git diff --name-only dev HEAD"):
        status, findings = lint(command)
        if status != 1 or len(findings) != 1 or findings[0][0] != "scope-base":
            sys.exit(f"FAIL: 241: strict lint accepted or misdiagnosed moving dev scope: "
                     f"{command}: {(status, findings)}")
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 241 scope baseline lint'
