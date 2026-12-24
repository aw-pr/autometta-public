#!/usr/bin/env bash
# Frozen contract test for stage card 463: card 212's smoke reads the verifier's
# command line from a prompt of any size, and its amendment is on record.
# Offline: no agent starts. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/463-command-line-read-survives-load.md
python3 -I - "$root" "$scratch" "${@:-all}" <<'PY'
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
smoke = "scripts/contract-gate-reliable-contract-smoke.sh"
owner = root / "stage-cards/212-contract-gate-reliable.md"
ours = root / "stage-cards/463-command-line-read-survives-load.md"
BEFORE = "f605c39d00387a15b168b7e31847e8b742c86beacce00cbab19d126404f547e1"
AFTER = "2628916e52d605c6284ef9b06daaf3e5ac17ff724faae19c2c7508d8264262db"
# Card 212 at the base, less its closing newlines.
HISTORY = "778365fb630c1dd77a6031e4f2e463b0b6cff6699ee9c95665b081fc713f50b9"


def fail(case, evidence):
    sys.exit(f"FAIL: 463-command-line-read-survives-load: {case}: {evidence}")


def base_tip_case(filtered):
    """Card 212's base-tip-in-command, in a copy whose spawn-verifier.sh output goes through a filter."""
    tree = scratch / "tree"
    shutil.rmtree(tree, ignore_errors=True)
    tree.mkdir()
    for name in ("scripts", "schemas", "templates"):
        shutil.copytree(root / name, tree / name, symlinks=True)
    spawner = tree / "scripts/spawn-verifier.sh"
    # Only the render is filtered: the refusal runs of the same case keep the real output.
    text = spawner.read_text()
    first, rest = text.split("\n", 1)
    spawner.write_text(f"""{first}
if [[ -z "${{FILTERED:-}}" && -z "${{STUB_LOG:-}}" ]]; then
  rc=0
  FILTERED=1 bash "$0" "$@" >"$0.out" 2>&1 || rc=$?
  echo rendered >>"{scratch}/rendered"
  {filtered} "$0.out"
  exit "$rc"
fi
{rest}""")
    (scratch / "rendered").unlink(missing_ok=True)
    done = subprocess.run(["bash", str(tree / smoke), "base-tip-in-command"], capture_output=True, text=True,
                          stdin=subprocess.DEVNULL)
    if not (scratch / "rendered").exists():
        fail("setup", f"the render was never reached: {(done.stdout + done.stderr).strip()[-300:]}")
    return done.returncode, (done.stdout + done.stderr).strip()


def large():
    """The command line is found with a megabyte of prompt after it."""
    status, output = base_tip_case("""awk '{ print } END { for (i = 0; i < 20000; i++) print "padding padding padding padding padding padding" }'""")
    if status or "PASS base-tip-in-command" not in output:
        fail("large", f"exit {status}: {output[-300:]}")


def bites():
    """The case still fails when the command line, or the base on it, is missing."""
    for filtered, reason in (("sed '/^- Command: /d'", "plain stage: the prompt carries no required-check command"),
                             ("sed '/^- Command: /s/ --base [0-9a-f]*//'", "plain stage: the command carries no --base")):
        status, output = base_tip_case(filtered)
        if status == 0 or f"FAIL: 212-contract-gate-reliable: base-tip-in-command: {reason}" not in output:
            fail("bites", f"wanted {reason!r}, got exit {status}: {output[-300:]}")


def owners():
    """Card 212's block is the one card 463 records, and card 212 says what moved, on whose word, and keeps its history."""
    done = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", str(root / smoke)],
                          capture_output=True, text=True)
    printed = done.stdout.strip()
    if printed != f"sha256:{AFTER}":
        fail("owners", f"{smoke} is not amended as card 463 lists: {printed or done.stderr.strip()}")
    text = owner.read_text()
    line = "- **Assertions digest:** `sha256:{}`"
    if re.findall(r"(?m)^- \*\*Assertions digest:\*\*.*$", text) != [line.format(AFTER)]:
        fail("owners", "card 212 does not declare the new digest")
    body, mark, note = text.partition("\n## Amendment, ")
    if not mark or not re.match(r"\d{1,2} [A-Z][a-z]+ \d{4}\n", note) or re.search(r"(?m)^#", note):
        fail("owners", "card 212 does not end with one dated Amendment section")
    if hashlib.sha256(body.replace(line.format(AFTER), line.format(BEFORE)).rstrip("\n").encode()).hexdigest() != HISTORY:
        fail("owners", "card 212 changed outside its digest line and the new Amendment")
    approval = re.search(r'(?m)^- \*\*Approval:\*\* .*?"([^"\n]{2,})"', ours.read_text())
    if not approval:
        fail("owners", "card 463 quotes no approval from the operator")
    for want in ("ard 463", approval[1], smoke, "base-tip-in-command", BEFORE, AFTER):
        if want not in note:
            fail("owners", f"the Amendment does not name {want}")


cases = {entry.__name__: entry for entry in (large, bites, owners)}
chosen = list(cases) if sys.argv[3:] == ["all"] else sys.argv[3:]
for name in chosen:
    if name not in cases:
        fail("setup", f"no such case: {name}")
    cases[name]()
print(f"PASS: 463-command-line-read-survives-load ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
