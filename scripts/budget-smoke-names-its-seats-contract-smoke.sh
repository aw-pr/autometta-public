#!/usr/bin/env bash
# Frozen contract test for stage card 465: card 167's smoke names the families
# the dispatch preflight reads, and its amendment is on record. Offline: no agent
# starts and no credential is looked up. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/465-budget-smoke-names-its-seats.md
python3 -I - "$root" "$scratch" "${@:-all}" <<'PY'
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
smoke = "scripts/budget-fail-closed-smoke.sh"
owner = root / "stage-cards/167-budget-reads-fail-closed.md"
ours = root / "stage-cards/465-budget-smoke-names-its-seats.md"
BEFORE = "e2806e4639dd2ba564242bcebf9cb1940be9fb3e45429c33d28af9d9859979dd"
AFTER = "1834d9ceeb6eb5ca494f0752f8fe09c72d7718f1d89c7b9b3ebd07ade7727605"
# Card 167 at the base, less its closing newlines.
HISTORY = "0792853d28786a95e114a2549c0ecfbc09fc98aaea90bccdb516b3e0466e7450"
OLD = r"""    printf '# stage 01-work\n' > stage-cards/01-work.md"""
NEW = (r"""    printf '# stage 01-work\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"""
       r"""- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n' > stage-cards/01-work.md""")


def fail(case, evidence):
    sys.exit(f"FAIL: 465-budget-smoke-names-its-seats: {case}: {evidence}")


# every variable scripts/auth-route.sh takes a route from
ROUTES = tuple(f"AUTOMETTA_{family}_MODE{role}" for family in ("CODEX", "CLAUDE") for role in ("", "_WORKER", "_VERIFIER"))


def run_smoke(prepare=lambda tree: None, **env):
    """Card 167's smoke in a copy of the tree, which prepare may alter first."""
    tree = scratch / "tree"
    shutil.rmtree(tree, ignore_errors=True)
    tree.mkdir()
    for name in ("scripts", "schemas", "templates"):
        shutil.copytree(root / name, tree / name, symlinks=True)
    shutil.copy(root / "op-refs.sh", tree)
    prepare(tree)
    done = subprocess.run(["bash", str(tree / smoke)], capture_output=True, text=True, stdin=subprocess.DEVNULL,
                          env={"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "TMPDIR": str(scratch), **env})
    said = [line for line in (done.stdout + done.stderr).splitlines() if "PASS" in line or "FAIL" in line]
    return done.returncode, (said or ["no PASS or FAIL line"])[-1]


def passes():
    """Card 167's smoke passes, its healthy repos admitted by the real preflight."""
    status, said = run_smoke()
    if status or said != "PASS budget fail-closed smoke":
        fail("passes", f"exit {status}: {said}")


def declared():
    """The real preflight and resolver admit both seats on subscription, whatever route the caller holds."""
    log = scratch / "preflight.log"
    log.unlink(missing_ok=True)
    seen_routes = " ".join(f"${{{name}:-unset}}" for name in ROUTES)

    def record(tree):
        scripts = tree / "scripts"
        (scripts / "auth.sh").rename(scripts / "auth-real.sh")
        (scripts / "auth.sh").write_text(f"""#!/usr/bin/env bash
rc=0
out="$(bash "$(dirname "${{BASH_SOURCE[0]}}")/auth-real.sh" "$@" 2>&1)" || rc=$?
echo "$*|$rc|${{out%% *}}|{seen_routes}" >>"{log}"
printf '%s\\n' "$out"
exit "$rc"
""")
        (scripts / "auth.sh").chmod(0o755)

    # "caller" is no route at all: the resolver refuses it wherever it wins, so nothing is ever looked up.
    status, said = run_smoke(record, **{name: "caller" for name in ROUTES})
    calls = [line.split("|") for line in (log.read_text().splitlines() if log.exists() else [])]
    seats = {(args, rc, route) for args, rc, route, _ in calls}
    wanted = {(f"check {seat}", "0", "subscription") for seat in ("codex --role worker", "claude --role verifier")}
    held = sorted({f"{name}={value}" for *_, values in calls for name, value in zip(ROUTES, values.split())
                   if value not in ("unset", "subscription")})
    if status or seats != wanted or held:
        fail("declared", f"exit {status}: {said}; preflight {sorted(seats) or 'never ran'}; caller's {held or 'nothing'} reached it")


def gate():
    """Control: with both seats declared, a preflight that refuses only the verifier stops the dispatch."""
    log = scratch / "refusals.log"
    log.unlink(missing_ok=True)

    def refuse_verifier(tree):
        # Declare the seats where the smoke does not yet, so the refusal below is the only one.
        path = tree / smoke
        path.write_text(path.read_text().replace(OLD, NEW))
        (tree / "scripts/auth.sh").write_text(
            f'#!/usr/bin/env bash\necho "$*" >>"{log}"\n[[ "$*" != *"--role verifier"* ]]\n')

    status, said = run_smoke(refuse_verifier)
    asked = set(log.read_text().splitlines()) if log.exists() else set()
    if "check claude --role verifier" not in asked:
        fail("gate", f"the verifier was never put to the preflight: {sorted(asked) or 'nothing was'}; exit {status}: {said}")
    if status == 0 or "the healthy repo after the unreadable budgets was not dispatched" not in said:
        fail("gate", f"exit {status}: {said}")


def owners():
    """Card 167's block differs by the fixture line alone, and card 167 says so, on whose word, and keeps its history."""
    done = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", str(root / smoke)],
                          capture_output=True, text=True)
    printed = done.stdout.strip()
    if printed != f"sha256:{AFTER}":
        fail("owners", f"{smoke} is not amended as card 465 lists: {printed or done.stderr.strip()}")
    mark = "# AUTOMETTA-" + "CONTRACT-"  # in halves, or the gate counts a second block here
    block = re.search(rf"(?ms)^{mark}BEGIN [^\n]*\n(.*?)^{mark}END", (root / smoke).read_text())[1]
    if block.count(NEW) != 1 or hashlib.sha256(block.replace(NEW, OLD).rstrip("\n").encode()).hexdigest() != BEFORE:
        fail("owners", "more than the fixture card's line moved in card 167's block")
    text = owner.read_text()
    line = "- **Assertions digest:** sha256:{}"
    if re.findall(r"(?m)^- \*\*Assertions digest:\*\*.*$", text) != [line.format(AFTER)]:
        fail("owners", "card 167 does not declare the new digest")
    body, heading, note = text.partition("\n## Amendment, ")
    if not heading or not re.match(r"\d{1,2} [A-Z][a-z]+ \d{4}\n", note) or re.search(r"(?m)^#", note):
        fail("owners", "card 167 does not end with one dated Amendment section")
    if hashlib.sha256(body.replace(line.format(AFTER), line.format(BEFORE)).rstrip("\n").encode()).hexdigest() != HISTORY:
        fail("owners", "card 167 changed outside its digest line and the new Amendment")
    approval = re.search(r'(?m)^- \*\*Approval:\*\* .*?"([^"\n]{2,})"', ours.read_text())
    if not approval:
        fail("owners", "card 465 quotes no approval from the operator")
    for want in ("ard 465", approval[1], smoke, "card 236", BEFORE, AFTER):
        if want not in note:
            fail("owners", f"the Amendment does not name {want}")


cases = {entry.__name__: entry for entry in (passes, declared, gate, owners)}
chosen = list(cases) if sys.argv[3:] == ["all"] else sys.argv[3:]
for name in chosen:
    if name not in cases:
        fail("setup", f"no such case: {name}")
    cases[name]()
print(f"PASS: 465-budget-smoke-names-its-seats ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
