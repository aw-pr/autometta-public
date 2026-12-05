#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/224-contract-gate-end-marker.md
python3 -I - "$root" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
gate = root / "scripts/check-contract-test-gate.sh"
lint = root / "scripts/card-lint.sh"
card = Path("stage-cards/90-example.md")
test = Path("scripts/example-smoke.sh")
tag = "AUTOMETTA-CONTRACT"
begin = f"# {tag}-BEGIN card={card}\n"
end = f"# {tag}-END"
body = "echo frozen"
digest = "sha256:" + hashlib.sha256(body.encode()).hexdigest()
closed = begin + body + "\n" + end
opened = begin + body + "\n"
missing = f"contract-gate: no {tag}-BEGIN marker found\n"
multiple = "contract-gate: more than one frozen block in file; one block per test\n"
failures = []

def run(*args):
    return subprocess.run(args, capture_output=True, text=True)

def expect(case, ok, evidence):
    if not ok:
        failures.append(case)
        print(f"FAIL: 224: {case}: {evidence}", file=sys.stderr)

with tempfile.TemporaryDirectory() as temp:
    os.chdir(temp)
    test.parent.mkdir()
    card.parent.mkdir()
    for label, source, rc, out, err in [
        ("g1", body, 1, "", missing),
        ("g2", closed + "\n", 0, digest + "\n", ""),
        ("g3", opened, 1, "", None),
        ("g4", end + "\n" + opened, 1, "", None),
        ("g5-unclosed", opened * 2, 1, "", multiple),
        ("g5-closed", (closed + "\n") * 2, 1, "", multiple),
        ("g6", closed + "\n" + end, 0, digest + "\n", ""),
        ("g7-no-newline", closed, 0, digest + "\n", ""),
        ("g7-newline", closed + "\n", 0, digest + "\n", ""),
    ]:
        test.write_text(source)
        result = run(gate, "print", test)
        stderr_ok = result.stderr == err if err is not None else (
            f"{tag}-END" in result.stderr and
            all(s.startswith("contract-gate:") for s in result.stderr.splitlines()))
        expect(label, result.returncode == rc and result.stdout == out and stderr_ok,
               (result.returncode, result.stdout, result.stderr))

    def git(*args):
        subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-c", "user.name=fixture",
                        "-c", "user.email=fixture@local", *args], check=True, capture_output=True)

    git("init", "-q")
    git("commit", "--allow-empty", "-qm", "baseline")
    card.write_text(f"# Fixture\n\n## Contract test\n\n- **Test file:** `{test}`\n"
                    f"- **Assertions digest:** `{digest}`\n")
    for complete in (False, True):
        test.write_text(closed if complete else opened)
        git("add", "--", str(card), str(test))
        for label, args in (("gate-staged", []), ("gate-worktree", ["--worktree"]),
                            ("verify-card", ["--verify-card", card])):
            result = run(gate, *args)
            ok = result.returncode == (0 if complete else 1)
            if not complete and label != "verify-card":
                ok = ok and any(str(test) in s and end[2:] in s for s in result.stderr.splitlines())
                ok = ok and "1 contract-test freeze violation(s)" in result.stderr
            expect(f"{label}-{'complete' if complete else 'open'}", ok, result.stderr)
        result = run(lint, "--json", card)
        findings = [s for key, s in json.loads(result.stdout)["findings"] if key == "contract-test"]
        if complete:
            expect("lint-control", findings == [], findings)
        else:
            expect("lint-message", len(findings) == 1 and "contract-gate:" in findings[0] and
                   end[2:] in findings[0] and "replace Assertions digest" not in findings[0], findings)
    other = Path("scripts/other-smoke.sh")
    for complete in (False, True):
        other.write_text(closed if complete else opened)
        git("add", "--", str(other))
        for mode in ([], ["--worktree"], ["--verify-card", card]):
            result = run(gate, *mode)
            ok = result.returncode == (0 if complete else 1)
            if not complete:
                ok = ok and any(str(other) in line and end[2:] in line for line in result.stderr.splitlines())
            expect(f"other-candidate-{mode}-{'closed' if complete else 'open'}", ok, result.stderr)
    base_gate = Path(temp) / "base-gate.sh"
    base_gate.write_bytes(subprocess.check_output(
        ["git", "-C", root, "show", "c5364911c4adde283ae22c3ebe8599ea050aa95e:scripts/check-contract-test-gate.sh"]))
    test.write_text(closed)
    reference = run("bash", base_gate, "print", test)
    actual = run(gate, "print", test)
    expect("digest-stable", reference.returncode == actual.returncode == 0 and
           reference.stdout == actual.stdout == digest + "\n", (actual.stdout, reference.stdout))
sys.exit(bool(failures))
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 224 contract gate end marker'
