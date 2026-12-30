#!/usr/bin/env bash
# Frozen contract test for stage card 437: the bare [[ ]] assertions that bash
# 3.2 ignores in the two reassessment smokes can fail. Offline. Needs
# ShellCheck. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/437-reassessment-bare-tests-can-fail.md
python3 -I - "$root" "$@" <<'PY'
import hashlib, json, os, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

root = Path(sys.argv[1])
case = ""
SMOKES = {"landing": "reassessment-landing-smoke.sh", "main": "reassessment-smoke.sh"}
# SHA-256 of each smoke at the base.
BASE = {"landing": "47ab2b564faa3e448d51bad20cd49ebae193a2d701728aacf46670d8650f417f",
        "main": "429892172418f02597190f8402f413a816965e17265520b614972f917acaf965"}
OLD_CARD = "printf '# Successor fixture\\n' >"
NEW_CARD = ("printf '# Successor fixture\\n\\n- **Worker:** Claude Opus 5 <claude-opus-5@local>"
            "\\n- **Verifier:** Claude Opus 5 <claude-opus-5@local>\\n' >")
TAIL = r' \|\| \{ echo "FAIL: [^"\n]+" >&2; exit 1; \}'

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 437-reassessment-bare-tests-can-fail: {case}: {reason}")

# Every assertion that is dead at the base: smoke, the fault whose turn of the
# landing loop reaches it, which of the lines holding that condition, condition.
DEAD = [row.split(" ", 3) for row in r"""
landing checkout 1 [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]]
landing checkout 1 [[ "$spent" == 17 ]]
landing reject 1 [[ "$(yq -r '.stages[0].status' "$yaml")" == verifier_failed ]]
landing reject 1 [[ "$(git hash-object "$repo/$artefact")" == "$digest" && -s "$(facts_pending_path "$repo")" ]]
landing reject 1 [[ "$(yq -r '.stages[0].status' "$yaml")" == pending ]]
landing reject 1 [[ "$(git hash-object "$repo/$archive/landing-pass.json")" == "$digest" ]]
landing reject 1 [[ "$(jq -r '.consecutive_failures' "$repo/state/budget.json")" == 1 ]]
landing reject 1 [[ "$(git -C "$repo" rev-parse "wip/$stage")" == "$candidate" ]]
landing checkout 1 [[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 600 ]]
landing conflict 1 [[ "$(git -C "$work" ls-files --stage)" == "$before" ]]
landing conflict 1 [[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" && "$(git -C "$repo" rev-parse HEAD)" == "$base" ]]
landing conflict 1 [[ "$(yq -r '.stages[0].status' "$yaml")" == stalled ]]
landing chmod 1 [[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 700 ]]
landing unrelated 1 [[ "$(cat "$work/operator")" == operator ]]
landing conflict 2 [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]]
landing checkout 1 [[ "$(jq -r '.tokens_spent' "$repo/state/budget.json")" == "$spent" ]]
landing checkout 1 [[ "$(git -C "$repo" show -s --format=%P)" == "$landing_parent" ]]
landing checkout 2 [[ "$(git -C "$repo" rev-parse "wip/$stage")" == "$candidate" ]]
landing checkout 1 [[ "$(git hash-object "$repo/$artefact")" == "$digest" && ! -s "$(facts_pending_path "$repo")" ]]
landing checkout 1 [[ -z "$(git -C "$repo" status --porcelain)" ]]
landing rebase 1 [[ "$(yq -r '.stages[0].integration.rebased_tip' "$yaml")" == "$(git -C "$repo" rev-parse HEAD)" ]]
landing rebase 1 [[ "$(yq -r '.stages[0].integration.rebased_tip' "$yaml")" == "$(yq -r '.stages[0].commit' "$yaml")" ]]
landing checkout 3 [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]]
landing checkout 1 [[ "$(git -C "$repo" worktree list --porcelain | grep -c '^worktree ')" == 1 ]]
main - 1 [[ "$(git -C "$repo" rev-parse dev)" != "$candidate" ]]
main - 1 [[ "$(git -C "$repo" show -s --format=%P dev)" == "$base" ]]
main - 1 [[ "$(git -C "$repo" rev-parse "wip/$stage-attempt-1")" == "$wip" ]]
main - 1 [[ ! -e "$claim" ]]
main - 1 [[ ! -e "$queue/pending" ]]
main - 1 [[ -f "$work/output" ]]
main - 1 [[ ! -e "$claim" && -f "$AUTOMETTA_HOME/escalations/pending/episode.md" ]]
main - 1 [[ "$(shasum "$yaml" "$report" "$repo/state/budget.json")" == "$before" ]]
main - 2 [[ ! -e "$queue/pending" ]]
main - 1 [[ -d "$queue/pending" ]]
main - 3 [[ ! -e "$queue/pending" ]]
main - 2 [[ ! -e "$claim" ]]
main - 1 [[ ! -e "$report" && -L "$work/state" && "$(git -C "$work" rev-parse HEAD)" == "$wip" ]]
main - 1 [[ "$(yq -r '.stages[0].verifier_attempts' "$yaml")" == 1 ]]
main - 1 [[ "$(jq -r '.consecutive_failures' "$repo/state/budget.json")" == 1 ]]
main - 1 [[ "$(cat "$tmp/spawns")" == verifier && "$(yq '.stages[0].verifier_attempts' "$yaml")" == 2 ]]
main - 1 [[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]]
main - 1 [[ "$(yq -r '.stages[1].status' "$yaml")" == pending ]]
main - 1 [[ "$(yq -r '.stages[0].status' "$yaml")" == completed && "$(yq -r '.stages[0].integration.state' "$yaml")" == merged ]]
main - 1 [[ "$(tail -n1 "$tmp/spawns")" == successor && "$(yq -r '.stages[1].status' "$yaml")" == in_progress ]]
main - 1 [[ -f "$queue/pending" ]]
main - 1 [[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 2 ]]
main - 1 [[ "$(yq '.stages[0].integration.state' "$yaml")" == merged ]]
main - 1 [[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 1 ]]
main - 1 [[ "$(yq '.stages[0].status' "$yaml")" == stalled ]]
main - 1 [[ "$(git -C "$repo" rev-parse dev)" == "$base" ]]
main - 1 [[ -f "$report" && "$(yq '.stages[0].status' "$yaml")" == verifier_failed ]]
main - 2 [[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 1 ]]
main - 2 [[ "$(yq '.stages[0].status' "$yaml")" == stalled ]]
main - 1 [[ ! -e "$claim" && "$(yq '.stages[0].status' "$yaml")" == pending ]]
main - 1 [[ -d "$queue/pending" && "$(shasum "$yaml" "$report" "$repo/state/budget.json")" == "$before" ]]
main - 1 [[ ! -s "$tmp/spawns" && "$(yq -r '.stages[1].status' "$yaml")" == pending ]]
main - 1 [[ "$(yq -r '.stages[0].integration.state' "$yaml")" == awaiting ]]
main - 1 [[ "$(yq -r '.stages[0].status' "$yaml")" == verifier_failed ]]
""".strip().split("\n")]

def lines_of(name):
    return (root / "scripts" / SMOKES[name]).read_text().split("\n")

def place_of(name, nth, condition):
    places = [n for n, line in enumerate(lines_of(name)) if condition in line]
    require(len(places) >= int(nth), f"{SMOKES[name]} lost an assertion: {condition}")
    return places[int(nth) - 1]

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

def alive():
    """ShellCheck finds no dead line, and each listed one ends its smoke, on a case arm too."""
    require(shutil.which("shellcheck"), "this seat has no ShellCheck")
    require(dead_lines(["set -e", "[[ 1 == 2 ]]", "echo on"]) == {2: "[[ 1 == 2 ]]"}, "ShellCheck does not report a dead test")
    for name in SMOKES:
        for number, line in sorted(dead_lines(lines_of(name)).items()):
            require(False, f"scripts/{SMOKES[name]}:{number} cannot fail: {line}")
    for name, _, nth, condition in DEAD:
        place = place_of(name, nth, condition)
        require(re.search(re.escape(condition) + TAIL, lines_of(name)[place]), f"scripts/{SMOKES[name]}:{place + 1} cannot fail: {condition}")

def kept():
    """Without the new endings and the successor's two seats, each smoke is the file at the base."""
    for name, smoke in SMOKES.items():
        text, endings = re.subn(TAIL, "", "\n".join(lines_of(name)))
        listed = sum(row[0] == name for row in DEAD)
        require(endings == listed, f"{smoke} has {endings} such endings and card 437 lists {listed}")
        if name == "main":
            require(text.count(NEW_CARD) == 1, f"{smoke}: the successor's card names no worker and verifier")
            text = text.replace(NEW_CARD, OLD_CARD)
        require(hashlib.sha256(text.encode()).hexdigest() == BASE[name], f"{smoke} changed beyond what card 437 lists")

def bites():
    """Each of the 58, made false in a copy, is reached, stops its smoke and prints a FAIL line of its own."""
    with tempfile.TemporaryDirectory() as tmp:
        top = Path(tmp).resolve()
        tree = top / "tree"
        shutil.copytree(root, tree, symlinks=True, ignore=shutil.ignore_patterns(".git", "state", "node_modules"))

        def plant(job):
            number, (name, fault, nth, condition) = job
            lines, place, reached = lines_of(name), place_of(name, nth, condition), top / f"reached-{number}"
            lines[place] = lines[place].replace(condition, f'{{ echo reached >"{reached}"; [[ falsified == yes ]]; }}', 1)
            text = "\n".join(lines)
            if fault != "-":
                text, turns = re.subn(r"(?m)^for fault in [a-z -]+;", f"for fault in {fault};", text)
                require(turns == 1, "the landing smoke lost its loop over faults")
            copy = tree / "scripts" / f"planted-{number}-smoke.sh"
            copy.write_text(text)
            done = subprocess.run(["bash", str(copy)], cwd=tree, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=1200)
            output = done.stdout + done.stderr
            said = [line.strip() for line in output.splitlines() if "FAIL: " in line]
            return f"scripts/{SMOKES[name]}:{place + 1}", reached.exists(), done.returncode, (said or [""])[-1], output.strip()[-200:]

        seen = {}
        with ThreadPoolExecutor(4) as pool:
            try:
                for where, reached, code, last, tail in pool.map(plant, enumerate(DEAD)):
                    require(reached, f"{where} was never reached: {tail}")
                    require(code != 0, f"{where} is false and the smoke passes")
                    require(last.startswith("FAIL: "), f"{where} is false and the smoke prints no FAIL line")
                    require((where.split(":")[0], last) not in seen, f"{where} and {seen.get((where.split(':')[0], last))} print the same line: {last}")
                    seen[where.split(":")[0], last] = where
            finally:
                pool.shutdown(wait=True, cancel_futures=True)

cases = [alive, kept, bites]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    match[0]()
print(f"PASS: 437-reassessment-bare-tests-can-fail ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
