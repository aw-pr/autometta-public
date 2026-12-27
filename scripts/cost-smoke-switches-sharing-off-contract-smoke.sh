#!/usr/bin/env bash
# Frozen contract test for stage card 466: the tick cost smoke switches sharing
# off where the tick still shares, one subscriber at a time, and card 357's
# amendment is on record. Offline: no agent starts. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/466-cost-smoke-switches-sharing-off.md
python3 -I - "$root" "$scratch" "${@:-all}" <<'PY'
import collections
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
smoke = "scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh"
owner = root / "stage-cards/357-smoke-timing-is-a-same-run-ratio.md"
ours = root / "stage-cards/466-cost-smoke-switches-sharing-off.md"
BEFORE = "20f0891b7be4825f26f8a053fb05a06ff4ed698dc599969f62e3a2ca088ec4f2"
AFTER = "b8a2c15f2012f422783a12e8c8eb7790bd199f6827d107dfd3c7de88bea87451"
# Card 357 at the base, less its closing newlines, and its block without the sharing-lost section.
HISTORY = "2ba1e2344f49c023882f275f2045ed770620ed4680c2967cc0126f9e56c62856"
REST = "f9e47ec9aee3285f7c9d2243e2179349c500427a83f35bdf8929e7d8a8959825"


def fail(case, evidence):
    sys.exit(f"FAIL: 466-cost-smoke-switches-sharing-off: {case}: {evidence}")


def record(**env):
    """Run the cost smoke in a copy whose heartbeat.sh notes every call: arm, kind, whether it was handed a check, width."""
    tree = scratch / "tree"
    shutil.rmtree(tree, ignore_errors=True)
    tree.mkdir()
    for name in ("scripts", "templates", "bin"):
        shutil.copytree(root / name, tree / name, symlinks=True)
    log = scratch / "calls.log"
    log.unlink(missing_ok=True)
    heartbeat = tree / "scripts/heartbeat.sh"
    heartbeat.rename(tree / "scripts/heartbeat-real.sh")
    heartbeat.write_text(f"""#!/usr/bin/env bash
arm="${{AUTOMETTA_TICK_COST_BUILD_CHECK_COUNT##*/}}"
kind=visit; [[ "${{1:-}}" != --build-check-json ]] || kind=check
handed=bare; [[ -z "${{AUTOMETTA_BUILD_CHECK_JSON:-}}" ]] || handed=handed
echo "${{arm%.count}} $kind $handed ${{AUTOMETTA_FIRE_PARALLEL:-unset}}" >>"{log}"
exec "$(dirname "$0")/heartbeat-real.sh" "$@"
""")
    heartbeat.chmod(0o755)
    done = subprocess.run(["bash", str(tree / "scripts/tick-cost-smoke.sh")], capture_output=True, text=True,
                          stdin=subprocess.DEVNULL,
                          env={"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "TMPDIR": str(scratch), **env})
    calls = [line.split() for line in (log.read_text().splitlines() if log.exists() else [])]
    if {call[0] for call in calls} != {"legacy", "candidate"}:
        fail("setup", f"both arms were not run: {(done.stdout + done.stderr).strip()[-300:]}")
    return calls


def width():
    """Both arms visit one subscriber at a time, whatever width the caller holds."""
    seen = sorted({(arm, value) for arm, _, _, value in record(AUTOMETTA_FIRE_PARALLEL="6")})
    if seen != [("candidate", "1"), ("legacy", "1")]:
        fail("width", f"widths seen: {seen}")


def visits():
    """The reference computes a check for every visit and hands it on, as the tick hands on its one."""
    seen = collections.Counter(" ".join(call[:3]) for call in record())
    wanted = {"legacy check bare": 6, "legacy visit handed": 6, "candidate check bare": 1, "candidate visit handed": 6}
    if seen != wanted:
        fail("visits", f"calls seen: {dict(sorted(seen.items()))}")


def owners():
    """Card 357's block differs in sharing-lost alone, and card 357 says so, on whose word, and keeps its history."""
    done = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", str(root / smoke)],
                          capture_output=True, text=True)
    printed = done.stdout.strip()
    if printed != f"sha256:{AFTER}":
        fail("owners", f"{smoke} is not amended as card 466 lists: {printed or done.stderr.strip()}")
    mark = "# AUTOMETTA-" + "CONTRACT-"  # in halves, or the gate counts a second block here
    block = re.search(rf"(?ms)^{mark}BEGIN [^\n]*\n(.*?)^{mark}END", (root / smoke).read_text())[1]
    rest = re.sub(r"(?ms)^# The tick [^\n]*\n.*?(?=^# One build check, but every)", "", block)
    if hashlib.sha256(rest.encode()).hexdigest() != REST:
        fail("owners", "card 357's block changed outside its sharing-lost section")
    text = owner.read_text()
    line = "- **Assertions digest:** `sha256:{}`"
    if re.findall(r"(?m)^- \*\*Assertions digest:\*\*.*$", text) != [line.format(AFTER)]:
        fail("owners", "card 357 does not declare the new digest")
    body, heading, note = text.partition("\n## Amendment, ")
    if not heading or not re.match(r"\d{1,2} [A-Z][a-z]+ \d{4}\n", note) or re.search(r"(?m)^#", note):
        fail("owners", "card 357 does not end with one dated Amendment section")
    if hashlib.sha256(body.replace(line.format(AFTER), line.format(BEFORE)).rstrip("\n").encode()).hexdigest() != HISTORY:
        fail("owners", "card 357 changed outside its digest line and the new Amendment")
    approval = re.search(r'(?m)^- \*\*Approval:\*\* .*?"([^"\n]{2,})"', ours.read_text())
    if not approval:
        fail("owners", "card 466 quotes no approval from the operator")
    for want in ("ard 466", approval[1], smoke, "sharing-lost", "card 391", "one subscriber at a time", BEFORE, AFTER,
                 "supersedes", "mktemp", "autometta-build-check.", "Inputs", "Deliverable 1", "criterion 1", "criterion 4",
                 "Residual risk"):
        if want not in note:
            fail("owners", f"the Amendment does not name {want}")


cases = {entry.__name__: entry for entry in (width, visits, owners)}
chosen = list(cases) if sys.argv[3:] == ["all"] else sys.argv[3:]
for name in chosen:
    if name not in cases:
        fail("setup", f"no such case: {name}")
    cases[name]()
print(f"PASS: 466-cost-smoke-switches-sharing-off ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
