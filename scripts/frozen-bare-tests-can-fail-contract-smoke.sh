#!/usr/bin/env bash
# Frozen contract test for stage card 436: the bare [[ ]] assertions that bash
# 3.2 ignores inside nine earlier frozen blocks can fail, and each amendment is
# on record. Offline. Needs ShellCheck. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/436-frozen-bare-tests-can-fail.md
python3 -I - "$root" "$@" <<'PY'
import hashlib, json, os, re, shutil, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1])
gate = root / "scripts/check-contract-test-gate.sh"
case = ""

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 436-frozen-bare-tests-can-fail: {case}: {reason}")

# Owner card, its smoke, the digest before and after, and the SHA-256 of the
# card at the base, less its closing newlines.
OWNERS = [row.split() for row in """
109-a-worker-retrying-a-dead-api-is-not-working.md stall-kill-smoke.sh de40674491978f7a5882e41b90ef374193d89d3f2277fb6191299f67411a4123 cbe1ab4b19e7269ceeaacc179af4eae81d38f402b660e3f568ba9345594b3e54 2e54db1941ee869df42005a4524f4581e5f1496857a1317465e73a407af1d910
176-interrupted-dispatch-spend.md interrupted-spend-smoke.sh c670af3a3e62440f508a83bce424473b1aaeb2bae4207eeed1d5349a2f76ceec 539bc78a518a2e13da6f76df95347d5f65a5823cf2b4e563384d101a17aaa404 68577696cdb449af716b50e6354c51259cd7e73b26c72f8af60b4904c212bc86
178-readiness-headroom.md readiness-headroom-contract-smoke.sh cd5c2ecf8d5b5d197d21d98f357e478413a1568bd43ab95f03ce77c8458b9519 be2d6c9afe7ba26fe2365a92035db18393d81e20c0e95a34e48ce2893bd3a0c6 43f4b9b2b0307a10f0563676f506237e460e57c4610b4536c9ca327d6dfb0cac
180-verifier-clock.md verifier-clock-contract-smoke.sh eb95160b1fdcd2ae6e561bfaf42bc6a52a758faee0b63d0568df9979964285b8 4e22de885cbd48567ff235456b8154c4ae7a862b3bab961f1227fe2e8e75331e 0f505fa23599a29c2f9213a6592ae547e8552b86fa67226f63b1138c5c36b6ed
181-scoped-headroom.md scoped-headroom-contract-smoke.sh 0fde50ba7b6dedca16de13f23b389a2dd9d50dd909367b8339943c235a89ef9e caad2c18b0b310e4d85a122d522477bb3abfcce765f78ceba03cde3463667724 462f4387a4ab92825cae4fd4f45e62752a1ffc03989436147a1335960d0741d7
182-portable-run-summary.md portable-run-summary-contract-smoke.sh 01d187b1d1193c8ab6eecdefee1d6741baca6a37da77d72560060a34f2989a74 c0446cfe3fa48f03c512e829e03bfc8ca8a23fa657b638a95dda9ffb5a69f311 f3c4814005fb0706849748005082b8c52d32a35345e04203008615f7c1a6c2df
187-ready-sibling-overlap.md ready-siblings-contract-smoke.sh a88347abeccbbf50b5d76c56789369a1f2a996821e733b0d3e83826a23c5196c 33e3548a9b0286dae1088307d007fe03be3397d26ac2eab26fe2433962aa7410 747caca34c6549960649807e986192d42aada6361e9299f2ff1643cfe23411b5
228-fix-round-ceiling.md fix-round-ceiling-contract-smoke.sh 54a824c02e74acab1918a99305dd6328bf79eb6e69e2c0fc068ebd19ba3f503e 5fa1de6c6ba5879f9b6feff227b4cc5fc59b78c0b636715487d253047c3d4985 40f41a2e73a5884ec60d646580a1ef2ff65e70294a820aeae449f34e9d2db27b
229-tick-loop-signals.md tick-loop-signals-contract-smoke.sh 419ff5a1885c623d9f7938e7481d767ec30d5acee190b31eaa7da68907fcc007 e882dcfd3c386418fdabc9f5d9479e863ef18f5a7bccb3fb724d012b70b41ac5 e06b651cb9e7b20e09de77bc0404400d1dcc47d91dc8ef81747966b3cc75b048
364-requeue-keeps-unpinned-work.md requeue-keeps-unpinned-work-contract-smoke.sh a965abab4b8d64dc0534e24915839228cc2e4910c5f8d5c386f0c116fffd84e6 9d3c050185a243cbd50a35acb0e2a6e7d4eda5d7f69d4f0b63a7ecd1de320e45 17f9ab2411c5fed859836042f515817f2e8baca8510c2d1b6f7f30f5870728db
""".strip().split("\n")]

# Every assertion that is dead at the base, one of them on a case arm where
# ShellCheck does not see it: card, smoke, the part of the smoke
# that reaches it, condition. For card 229 the part is `admission kinds/stack kinds`.
DEAD = [row.split(" ", 3) for row in r"""
109 stall-kill-smoke.sh - [[ "$(claude_api_error_stall_count "$errors_only" 10 "$now_epoch")" == "6" ]]
109 stall-kill-smoke.sh - [[ "$(claude_api_error_stall_count "$errors_and_tool" 10 "$now_epoch")" == "0" ]]
109 stall-kill-smoke.sh - [[ "$(claude_api_error_stall_count "$missing" 10 "$now_epoch")" == "0" ]]
176 interrupted-spend-smoke.sh - [[ "$(yq -r '.stages[0].status' state/state.yaml)" == pending ]]
178 readiness-headroom-contract-smoke.sh - [[ "$(cksum < "$budget")" == "$unchanged" ]]
180 verifier-clock-contract-smoke.sh - [[ "$(stamp)" == "$first" ]]
181 scoped-headroom-contract-smoke.sh - [[ "$(cksum "$drain" */state/budget.json)" == "$before" ]]
181 scoped-headroom-contract-smoke.sh - [[ ! -e ./absent ]]
182 portable-run-summary-contract-smoke.sh - [[ ! -s "$tmp/missing" && ! -e "$repo/runs" ]]
182 portable-run-summary-contract-smoke.sh - [[ ! -s "$tmp/invalid" ]]
182 portable-run-summary-contract-smoke.sh - [[ "$(cksum "$repo"/state/{state.yaml,budget.json,cost-log.jsonl} "$repo"/state/verifiers/01-good.json)" == "$before" ]]
187 ready-siblings-contract-smoke.sh - [[ "$paired" == yes && -e "$repo/spawned" ]]
187 ready-siblings-contract-smoke.sh - [[ "$paired" == no && ! -e "$repo/spawned" ]]
228 fix-round-ceiling-contract-smoke.sh zero_and_one [[ "$(field '.referee_pid // "none"')" == none && "$(count_event referee_started)" == 0 ]]
228 fix-round-ceiling-contract-smoke.sh requeue_and_rounds [[ "$(field .fixer_round)" == 3 && "$(yq -o=json ' .stages[0]' "$yaml" | jq '[.fixer_pid,.fix_loop,.reassessment] | all(. == null)')" == true ]]
228 fix-round-ceiling-contract-smoke.sh archive_cases [[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]]
228 fix-round-ceiling-contract-smoke.sh none [[ "$ran" == true ]]
229 tick-loop-signals-contract-smoke.sh opens/ [[ "$(loop_phase)" == open && "$(field .fix_loop_admission)" == null ]]
229 tick-loop-signals-contract-smoke.sh opens/ [[ "$(field .status)" == completed && "$(field .fix_loop_admission)" == null ]]
229 tick-loop-signals-contract-smoke.sh unclassified/ [[ "$(failures)" == 1 && "$(escalations)" == 1 && "$(count_event fix_loop_opened)" == 0 ]]
229 tick-loop-signals-contract-smoke.sh settings/ [[ "$detail" == *'invalid Loop allowance'* ]]
229 tick-loop-signals-contract-smoke.sh unclassified/ [[ "$(escalations)" == 1 && "$(failures)" == 1 && "$(yq -o=json '.stages[0].fix_loop_admission' "$yaml")" == "$record" ]]
229 tick-loop-signals-contract-smoke.sh /budget [[ "$(verifier_starts 03-tail)" == 0 && "$(st 03-tail .status)" == in_progress ]]
229 tick-loop-signals-contract-smoke.sh /ready [[ "$(st 03-tail .dispatch_base_tip)" == "$(dev_tip)" ]]
""".strip().split("\n")]

WORDS = "yes to the ten frozen blocks and 391 and approced all you list"

def dead_lines(lines):
    """Card 355's rule: a bare test counts where ShellCheck finds that errexit ignores `! :`."""
    bare, text = {}, []
    for number, line in enumerate(lines, 1):
        if re.fullmatch(r"\s*\[\[ .* \]\]\s*;?\s*(?:#.*)?", line):
            bare[number] = line.strip()
            text.append(re.match(r"\s*", line)[0] + "! :")
        else:
            text.append("#" if "# shellcheck" in line else line)
    done = subprocess.run(["shellcheck", "--norc", "-s", "bash", "-i", "SC2251", "-f", "json", "-"],
                          input="\n".join(text), capture_output=True, text=True)
    require(done.returncode in (0, 1), f"shellcheck exits {done.returncode}: {done.stderr.strip()[:200]}")
    return {number: bare[number] for number in {hit["line"] for hit in json.loads(done.stdout)} & set(bare)}

def lines_of(smoke):
    return (root / "scripts" / smoke).read_text().split("\n")

def alive():
    require(shutil.which("shellcheck"), "this seat has no ShellCheck")
    require(dead_lines(["set -e", "[[ 1 == 2 ]]", "echo on"]) == {2: "[[ 1 == 2 ]]"}, "ShellCheck does not report a dead test")
    for smoke in dict.fromkeys(row[1] for row in DEAD):
        for number, line in sorted(dead_lines(lines_of(smoke)).items()):
            require(False, f"scripts/{smoke}:{number} cannot fail: {line}")

def owners():
    """Each block is the one card 436 records, and its card says what moved and keeps its history."""
    for name, smoke, before, after, _ in OWNERS:
        done = subprocess.run([gate, "print", root / "scripts" / smoke], capture_output=True, text=True)
        require(done.returncode == 0, f"cannot digest {smoke}: {done.stderr.strip()[:200]}")
        printed = done.stdout.strip().removeprefix("sha256:")
        require(printed != before, f"{smoke} is not amended")
        require(printed == after, f"{smoke} is not amended as card 436 lists: {printed}")
        text = (root / "stage-cards" / name).read_text()
        declared = re.findall(r"(?m)^- \*\*Assertions digest:\*\* `sha256:([0-9a-f]{64})`$", text)
        require(declared == [after], f"{name} declares {declared}")
        note = re.search(r"\n#{2,3} Amendment, \d{1,2} [A-Z][a-z]+ \d{4}\n(?:(?!\n#).)*\Z", text, flags=re.S)
        require(note, f"{name} does not end with a dated Amendment section")
        moved = [condition for card, _, _, condition in DEAD if card == name.split("-")[0]]
        extra = {"187": ["dispatch base tip", "red by design"], "364": ["card 228", "`owners`"]}.get(name.split("-")[0], [])
        for want in ("ard 436", "P-20261222-782d", WORDS, smoke, before, after, *moved, *extra):
            require(want in note[0], f"the Amendment on {name} does not name {want}")

def history():
    """Above the new note a card changes in its digest line alone."""
    for name, _, before, after, whole in OWNERS:
        text = (root / "stage-cards" / name).read_text()
        parts = re.split(r"\n(?=#{2,3} Amendment, )", text)
        if "ard 436" in parts[-1]:
            text = "\n".join(parts[:-1])
        text = text.replace(f"- **Assertions digest:** `sha256:{after}`", f"- **Assertions digest:** `sha256:{before}`")
        require(hashlib.sha256(text.rstrip("\n").encode()).hexdigest() == whole, f"{name} changed outside its digest line and new Amendment")

def bites():
    """Each of the 24, made false in a copy, is reached, stops its smoke and prints a FAIL line of its own."""
    with tempfile.TemporaryDirectory() as tmp:
        tree, reached = Path(tmp).resolve() / "tree", Path(tmp).resolve() / "reached"
        # Two of the smokes read an old commit, so the copy needs the history.
        subprocess.run(["git", "clone", "-q", "--shared", str(root), str(tree)], check=True)
        shutil.copytree(root / "scripts", tree / "scripts", symlinks=True, dirs_exist_ok=True)
        home = str(tree.parent / "home")
        env = dict(os.environ, HOME=home, AUTOMETTA_HOME=home, PHAT_CONTROLLER_HOME=home)
        os.mkdir(home)
        said = {}
        for card, name, part, condition in DEAD:
            smoke, lines = tree / "scripts" / name, lines_of(name)
            places = [n for n, line in enumerate(lines) if condition in line]
            require(len(places) == 1, f"{name} holds {len(places)} of: {condition}")
            place, where = places[0], f"scripts/{name}:{places[0] + 1}"
            lines[place] = lines[place].replace(condition, f'{{ echo reached >"{reached}"; [[ falsified == yes ]]; }}', 1)
            text, argv = "\n".join(lines), []
            if "/" in part:
                for loop, kinds in zip(("unclassified mixed ceiling settings opens", "ready budget hold failed solo"), part.split("/")):
                    require(text.count(f"for kind in {loop};") == 1, f"{name} lost its loop over {loop}")
                    text = text.replace(f"for kind in {loop};", f"for kind in {kinds};")
            elif part != "-":
                argv = [part]
            smoke.write_text(text)
            reached.unlink(missing_ok=True)
            done = subprocess.run(["bash", str(smoke), *argv], cwd=tree, env=env, stdin=subprocess.DEVNULL,
                                  capture_output=True, text=True, timeout=600)
            output = done.stdout + done.stderr
            require(reached.exists(), f"{where} was never reached: {output.strip()[-200:]}")
            require(done.returncode != 0, f"{where} is false and the smoke passes")
            last = ([line.strip() for line in output.splitlines() if "FAIL: " in line] or [""])[-1]
            require(last.startswith(f"FAIL: {card}: "), f"{where} is false and the smoke prints no FAIL line for card {card}: {last}")
            require(last not in said, f"{where} and {said.get(last)} print the same line: {last}")
            said[last] = where
            smoke.write_text("\n".join(lines_of(name)))

cases = [alive, owners, history, bites]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    match[0]()
print(f"PASS: 436-frozen-bare-tests-can-fail ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
