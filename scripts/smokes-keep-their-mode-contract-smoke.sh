#!/usr/bin/env bash
# Usage: smokes-keep-their-mode-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/429-smokes-keep-their-mode.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
LINT = root / "scripts/card-lint.sh"
GATE = root / "scripts/check-contract-test-gate.sh"
# Card 413 owns this one.
LEFT_ALONE = "scripts/verifier-host-access-contract-smoke.sh"
PREFIX = "AUTOMETTA-" + "CONTRACT-"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def case_bits():
    tracked = subprocess.run(["git", "ls-files", "-z", "--", "scripts/*smoke*.sh"], cwd=root, check=True, text=True,
                             capture_output=True).stdout.split("\0")
    smokes = [name for name in tracked if name and name != LEFT_ALONE]
    require(len(smokes) > 100, f"only {len(smokes)} smokes are tracked here")
    plain = [Path(name).name for name in smokes if (root / name).is_file() and not os.access(root / name, os.X_OK)]
    require(not plain, f"{len(plain)} smokes are not executable: {', '.join(plain)}")


def stub(path, body):
    path.write_text("#!/bin/sh\n" + body)
    path.chmod(0o755)


def case_installer_leaves_modes():
    tree, lab = scratch / "tree", scratch / "lab"
    (tree / "dashboard/vendor").mkdir(parents=True)
    (lab / "bin").mkdir(parents=True)
    for part in ("scripts", "packaging"):
        shutil.copytree(root / part, tree / part, symlinks=True)
    (tree / "dashboard/vendor/chart.min.js").write_text("")
    plain = tree / "scripts/plain-smoke.sh"
    plain.write_text("#!/bin/sh\n")
    plain.chmod(0o644)
    installer = (tree / "scripts/install-homebrew-local.sh").read_text()
    digest = re.search(r'^chartjs_sha256="(.*)"$', installer, re.M)
    require(digest, "no pinned Chart.js digest in the installer")
    real = shutil.which("shasum")
    stub(lab / "bin/shasum", f'case "$*" in *chart.min.js) echo "{digest[1]}  chart" ;; *) exec "{real}" "$@" ;; esac\n')
    stub(lab / "bin/curl", "exit 1\n")
    stub(lab / "bin/brew", f'case "$1" in --repository) echo "{lab}/brew" ;; list) exit 0 ;; reinstall) echo "$1" >>"{lab}/calls" ;; '
                           "*) exit 64 ;; esac\n")
    before = {path: path.stat().st_mode for path in tree.rglob("*")}
    result = subprocess.run(["bash", str(tree / "scripts/install-homebrew-local.sh")], stdin=subprocess.DEVNULL, text=True,
                            capture_output=True, timeout=120, env={**os.environ, "PATH": f"{lab}/bin:{os.environ['PATH']}"})
    require(result.returncode == 0 and (lab / "calls").read_text() == "reinstall\n",
            f"the install exited {result.returncode}: {result.stderr.strip()[-160:]}")
    changed = [path.name for path, mode in before.items() if path.stat().st_mode != mode]
    require(not changed, f"the installer changed the mode of {', '.join(changed)}")


def lint(test, mode, authored="2026-12-24", staged=None):
    repo = scratch / "lint"
    shutil.rmtree(repo, ignore_errors=True)
    (repo / "stage-cards").mkdir(parents=True)
    subprocess.run(["git", "init", "-q", str(repo)], check=True)
    card = repo / "stage-cards/90-subject.md"
    digest = "None"
    if test:
        path = repo / test
        path.parent.mkdir(exist_ok=True)
        path.write_text(f"#!/bin/sh\n# {PREFIX}BEGIN card=stage-cards/90-subject.md\nexit 1\n# {PREFIX}END\n")
        if staged is not None:
            path.chmod(staged)
            subprocess.run(["git", "-c", "core.fileMode=true", "add", "--", test], cwd=repo, check=True)
        path.chmod(mode)
        digest = subprocess.run([str(GATE), "print", str(path)], text=True, capture_output=True, check=True).stdout.strip()
    card.write_text(f"""# Stage card 90-subject: fixture

## Metadata

{f"- **Authored:** {authored}" if authored else ""}
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Path claims:** docs/a.md
- **Pairing rationale:** Cross-family.
- **Open decisions:** none

## Objective

One outcome.

## Deliverables

1. `docs/a.md`: a line.

## Checks

- red: false

## Acceptance criteria

1. The line is there.

## Contract test

- **Test file:** {f"`{test}`" if test else "None"}
- **Assertions digest:** {digest}

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
""")
    result = subprocess.run([str(LINT), "--strict", "--json", str(card)], cwd=repo, stdin=subprocess.DEVNULL, text=True,
                            capture_output=True, timeout=60)
    return result.returncode, json.loads(result.stdout)["findings"]


def case_lint_refuses():
    for mode, staged in ((0o644, None), (0o644, 0o644), (0o755, 0o644)):
        code, findings = lint("scripts/subject-contract-smoke.sh", mode, staged=staged)
        label = f"file mode {mode:o}, in Git {staged and oct(staged)[2:]}"
        require(code == 1 and [key for key, _ in findings] == ["contract-test"], f"{label}: exit {code}, findings {findings}")
        require("chmod +x scripts/subject-contract-smoke.sh" in findings[0][1] and "commit" in findings[0][1],
                f"{label}: the finding does not give the repair: {findings[0][1]}")


def case_lint_silent():
    smoke = "scripts/subject-contract-smoke.sh"
    code, findings = lint(smoke, 0o755, staged=0o755)
    require(code == 0 and not findings, f"executable in Git too: exit {code}, findings {findings}")
    for test, mode, authored in ((smoke, 0o755, "2026-12-24"), ("scripts/subject.sh", 0o644, "2026-12-24"), ("tests/subject.py", 0o644, "2026-12-24"),
                                 ("tests/subject-smoke.sh", 0o644, "2026-12-24"), (None, 0, "2026-12-24"),
                                 (smoke, 0o644, "2026-12-23"), (smoke, 0o644, None)):
        code, findings = lint(test, mode, authored)
        require(code == 0 and not findings, f"{test} with mode {mode:o}, authored {authored}: exit {code}, findings {findings}")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, ValueError, OSError, subprocess.SubprocessError) as error:
        sys.exit(f"FAIL: 429-smokes-keep-their-mode: {name}: {' '.join(str(error).split())}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 429-smokes-keep-their-mode\n'
