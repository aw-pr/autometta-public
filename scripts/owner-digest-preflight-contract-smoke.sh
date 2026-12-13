#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/301-owner-digest-preflight.md
python3 -I - "$(dirname "$0")/.." "${1:-faults}" <<'PY'
import json, os, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1]).resolve()
mode = sys.argv[2]
gate = root / "scripts/check-contract-test-gate.sh"
lint = root / "scripts/card-lint.sh"
owner = "stage-cards/101-the-verifier-passes-its-flags-the-way-the-worker-does.md"
smoke = "scripts/effort-flags-smoke.sh"
digest = "sha256:93f1c60e3add4883e7f0c9ef5d3454988d3864f7324a78370a21e54894933ee7"

def require(ok, reason):
    if not ok:
        sys.exit("FAIL: 301-owner-digest-preflight: " + reason)

def read(path):
    return (root / path).read_text()

if mode == "owner":
    pair = json.loads(subprocess.check_output([gate, "--read-declaration", root / owner]))
    actual = subprocess.check_output([gate, "print", root / smoke], text=True).strip()
    require(actual == digest, "effort assertions changed")
    require(pair == [smoke, digest], "101 declaration must contain the bare effort digest")
    note = " ".join(read(owner).split())
    require("2026-09-19 by card 137" in note and "dispatched-argv assertions" in note,
            "missing effort history")
    sys.exit(0)

require(mode in ("faults", "controls"), "unknown case")
card = "stage-cards/90-change.md"
owner = "stage-cards/80-owner.md"
smoke = "scripts/claimed-smoke.sh"
digest = "sha256:696aa0fb7c00e0abfdb30676ad97e3ebf5e53f27d29cc6182e4980eade2bc947"
field = f"- **Assertions digest:** `{digest}`"
clean = f"## Contract test\n\n- **Test file:** {smoke}\n{field}\n"
marker = "# AUTOMETTA-CONTRACT-" + "BEGIN card=" + owner
end = "# AUTOMETTA-CONTRACT-" + "END"
body = f'#!/bin/sh\ntouch "$HOME/executed"\n{marker}\ntest 1 = 1\n{end}\n'
plan = f"""# Stage card 90: fixture

## Metadata

- **Worker:** Claude Fixture
- **Verifier:** Codex Fixture
- **Base branch:** dev
- **Run branch:** autometta/90-change
- **Dispatch:** serial
- **Path claims:** scripts/plain-smoke.sh, scripts/regression-smoke.sh, scripts/helper.sh, {smoke}
- **Open decisions:** none

## Surfacing concern

Owner digest.

## Objective

Edit the wrapper.

## Inputs

- `scripts/helper.sh`

## Deliverables

1. `{smoke}` changes outside the block.

## Constraints

Keep the block.

## Checks

- green: true

## Acceptance criteria

1. Wrapper changed.

## Contract test

- **Test file:** scripts/named-smoke.sh
{field}

## Budget

- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 10 minutes
"""
with tempfile.TemporaryDirectory() as tmp:
    repo = Path(tmp).resolve() / "repo"
    env = dict(PATH=os.environ["PATH"], HOME=str(repo), GIT_CONFIG_NOSYSTEM="1",
               GIT_CEILING_DIRECTORIES=str(repo.parent), AUTOMETTA_HOME=str(repo/"home"),
               PHAT_CONTROLLER_HOME=str(repo/"home"))
    def put(path, text):
        target = repo / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)

    put(card, plan)
    put("scripts/named-smoke.sh", body.replace(owner, card))
    put("scripts/regression-smoke.sh", "# AUTOMETTA-CONTRACT-" + "NONE reason=regression\n")
    put("scripts/plain-smoke.sh", "#!/bin/sh\nexit 0\n")
    put("scripts/helper.sh", body.replace(owner, "stage-cards/absent.md"))

    def check(label, declaration=clean, content=body, bad=True, escape=None):
        for path in (smoke, owner):
            (repo / path).unlink(missing_ok=True)
        put(smoke, content)
        (repo / smoke).chmod(0o755)
        if declaration is not None:
            put(owner, declaration)
        if escape:
            target = repo / escape
            outside = repo.parent / target.name
            target.rename(outside)
            target.symlink_to(outside)
        result = subprocess.run([lint, "--strict", "--json", card], cwd=repo, env=env,
                                capture_output=True, text=True)
        require(not (repo / "executed").exists(), label + " executed a claimed smoke")
        data = json.loads(result.stdout)
        require(data["test_file"] == "scripts/named-smoke.sh", "named oracle lost")
        findings = data["findings"]
        paths = (smoke,) if escape == smoke else (owner, smoke)
        ok = (result.returncode == 1 and len(findings) == 1 and
              all(path in findings[0][1] for path in paths)) if bad else (
              result.returncode == 0 and findings == [])
        require(ok, f"{label} expected {'one owner finding' if bad else 'clean lint'}, got {result.returncode} {findings}")

    if mode == "controls":
        check("separate note", clean + "Frozen by card 137.\n", bad=False)
        check("outside edit", content=body + "\n# harmless\n", bad=False)
        put(card, plan.replace(smoke, "scripts/future-smoke.sh"))
        check("unclaimed annotation", clean.rstrip() + " (legacy)\n", bad=False)
    else:
        check("inline annotation", clean.rstrip() + " (effort-flags-smoke.sh, frozen\n  by card 137)\n")
        check("claimed symlink escape", escape=smoke)
        check("owner symlink escape", escape=owner)
        check("prefix", clean.replace(digest, "old " + digest))
        check("mismatch", clean.replace(digest, "sha256:" + "0"*64))
        check("duplicate", clean + field + "\n")
        check("missing digest", clean.replace(field, ""))
        check("wrong path", clean.replace(smoke, "scripts/named-smoke.sh"))
        check("missing owner", None)
        check("ambiguous owner", content=body.replace(marker, marker + " card=" + card))
        check("altered block", content=body.replace(marker, marker + "\nexit 1"))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 301-owner-digest-preflight %s\n' "${1:-faults}"
