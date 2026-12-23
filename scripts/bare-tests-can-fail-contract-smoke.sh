#!/usr/bin/env bash
# Frozen contract test for stage card 402: the bare [[ ]] assertions that bash
# 3.2 ignores in seven unfrozen smokes can fail. Offline. Needs ShellCheck.
# Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/402-bare-tests-can-fail.md
python3 -I - "$root" "$@" <<'PY'
import json, os, re, shutil, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1])
case = ""

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 402-bare-tests-can-fail: {case}: {reason}")

# Every assertion that is dead at the base, as `smoke condition`.
DEAD = r"""
card-test-replay [[ "$rc" == 1 ]]
card-test-replay [[ "$rc" == 0 ]]
card-test-replay [[ ! -e "$PROVIDER_LOG" && ! -e "$AI_QUOTA_DIR/seen" ]]
fleet-lights [[ "$(jq -r '.repos[] | select(.name=="halted") | [.light,.light_reason] | @tsv' "$controller/dashboard/data.json")" == $'red\tbudget halted' ]]
fleet-lights [[ "$(jq -r '.repos[] | select(.name=="cap") | [.light,.light_reason] | @tsv' "$controller/dashboard/data.json")" == $'amber\t85% of token cap' ]]
fleet-lights [[ "$(jq -r '.repos[] | select(.name=="historic") | [.light,.light_reason] | @tsv' "$controller/dashboard/data.json")" == $'amber\thistoric terminal failure' ]]
fleet-lights [[ "$(jq -r '.repos[] | select(.name=="clean") | [.light,.light_reason] | @tsv' "$controller/dashboard/data.json")" == $'green\tno dashboard rule fired' ]]
fleet-lights [[ "$(jq -r '.repos[] | select(.name=="broken") | [.light,.light_reason] | @tsv' "$controller/dashboard/data.json")" == $'red\tstate unreadable' ]]
fleet-lights [[ "$(grep -c '^TOTALS$' "$ascii120")" -eq 1 ]]
fleet-lights [[ "$json_compact" == "$js_compact" ]]
merge-awaiting-recovery [[ "$rc" == 1 && "$(git -C "$repo" rev-parse HEAD)" == "$before" ]]
merge-awaiting-recovery [[ "$(git -C "$work" rev-parse HEAD)" == "$replay" ]]
merge-awaiting-recovery [[ "$(git -C "$repo" rev-parse HEAD)" == "$replay" && ! -e "$work" ]]
merge-awaiting-recovery [[ "$rc" != 0 && "$(git -C "$repo" rev-parse HEAD)" == "$before" ]]
merge-awaiting-recovery [[ "$rc" == 0 ]]
merge-awaiting-recovery [[ "$(git -C "$repo" rev-parse HEAD)" == "$before" ]]
run-history [[ ! -e "$repo/.git/autometta-run-history" ]]
run-history [[ -s "$repo/.git/autometta-run-history/cursor.json" ]]
run-history [[ "$(g rev-list --count "$ref")" == 1 ]]
run-history [[ "$(g rev-list --count "$ref")" == 2 && "$(g rev-list --parents --max-parents=0 "$ref" | wc -w | tr -d ' ')" == 1 ]]
run-history [[ "$(g rev-parse dev)" == "$base" && "$(g rev-parse publish)" == "$base" && "$(g symbolic-ref HEAD)" == refs/heads/publish ]]
run-history [[ "$(cksum "$repo/.git/index")" == "$index" && "$(g show :mine)" == staged && "$(tail -1 "$repo/mine")" == unstaged ]]
run-history [[ -L "$repo/runs" && -z "$(ls -A "$tmp/outside")" ]]
run-history [[ "$(g rev-list --count "$ref")" == 2 ]]
run-history [[ "$(git -C "$tmp/reader" rev-parse "$ref")" == "$(g rev-parse "$ref")" ]]
usage-error [[ "$(yq -r '.stages[0].verifier_attempts' "$tmp_dir/state/state.yaml")" == "0" ]]
usage-error [[ "$(yq -r '.stages[0].status' "$tmp_dir/state/state.yaml")" == "stalled" ]]
usage-error [[ "$(yq -r '.stages[0].stall_marker' "$tmp_dir/state/state.yaml")" == "dispatch_configuration_fault:verifier" ]]
usage-error [[ "$(yq -r '.current_stage' "$tmp_dir/state/state.yaml")" == "null" ]]
usage-error [[ "$(jq -r '.halted' "$tmp_dir/state/budget.json")" == "true" ]]
usage-error [[ "$(jq -r '.halt_reason' "$tmp_dir/state/budget.json")" == "dispatch-configuration-fault" ]]
usage-error [[ "$(yq -r '.stages[0].verifier_attempts' "$tmp_dir/state/state.yaml")" == "1" ]]
usage-error [[ "$(yq -r '.stages[0].stall_marker' "$tmp_dir/state/state.yaml")" == "dispatch_configuration_fault:worker" ]]
usage-error [[ "$(yq -r '.stages[0].verifier_attempts' "$tmp_dir/state/state.yaml")" == "1" ]]
usage-error [[ "$past_reset" == "$past_now" ]]
usage-error [[ "$ahead_reset" == "$ahead_expected" ]]
usage-error [[ "$midnight_reset" == "$midnight_now" ]]
usage-error [[ "$incident_reset" == "$incident_now" ]]
usage-error [[ "$(( capped_reset - capped_now ))" == "$USAGE_LIMIT_MAX_PAUSE_SECONDS" ]]
usage-error [[ "$(jq -r '.paused_until // empty' "$tmp_dir/state/budget.json")" == "" ]]
verifier-attempt-cap [[ "$(verifier_attempt_cap_for_stage "$state_file" ordinary)" == 3 ]]
verifier-attempt-cap [[ "$(verifier_attempt_cap_for_stage "$state_file" approved)" == 4 ]]
verifier-attempt-cap [[ "$(shasum -a 256 "$state_file")" == "$before" ]]
verifier-tick-wake [[ "$(yq -r '.stages[0].verifier_pid' "$repo/state/state.yaml")" == "$pid" ]]
""".strip().split("\n")
WANTED = {}
for row in DEAD:
    name, condition = row.split(" ", 1)
    WANTED.setdefault(name, []).append(condition)

def lines_of(name):
    return (root / f"scripts/{name}-smoke.sh").read_text().split("\n")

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
    require(shutil.which("shellcheck"), "this seat has no ShellCheck")
    require(dead_lines(["set -e", "[[ 1 == 2 ]]", "echo on"]) == {2: "[[ 1 == 2 ]]"}, "ShellCheck does not report a dead test")
    for name in WANTED:
        for number, line in sorted(dead_lines(lines_of(name)).items()):
            require(False, f"scripts/{name}-smoke.sh:{number} cannot fail: {line}")

def kept():
    """Every assertion is still there, word for word, and stops the smoke when it is false."""
    for name, conditions in WANTED.items():
        starts = [line.strip() for line in lines_of(name)]
        for condition in sorted(set(conditions)):
            tails = [line[len(condition):] for line in starts if line.startswith(condition)]
            sound = [t for t in tails if re.match(r" \|\| (fail\s+\S|\{ .*\bexit 1; \})", t)]
            require(len(sound) >= conditions.count(condition), f"scripts/{name}-smoke.sh does not stop when this is false: {condition}")

def bites():
    """Each of the 44, made false in a copy, is reached, stops its smoke and prints a FAIL line of its own."""
    with tempfile.TemporaryDirectory() as tmp:
        tree = Path(tmp).resolve() / "tree"
        reached = tree.parent / "reached"
        shutil.copytree(root, tree, symlinks=True, ignore=shutil.ignore_patterns(".git", "state", "node_modules"))
        env = dict(os.environ, AUTOMETTA_HOME=str(tree.parent / "home"), PHAT_CONTROLLER_HOME=str(tree.parent / "home"))
        for name, conditions in WANTED.items():
            smoke, lines, said = tree / f"scripts/{name}-smoke.sh", lines_of(name), {}
            for condition in sorted(set(conditions)):
                places = [n for n, line in enumerate(lines) if line.strip().startswith(condition)]
                require(len(places) >= conditions.count(condition), f"{name}: missing: {condition}")
                for place in places:
                    planted = list(lines)
                    planted[place] = lines[place].replace(condition, f'{{ echo reached >"{reached}"; [[ falsified == yes ]]; }}', 1)
                    smoke.write_text("\n".join(planted))
                    reached.unlink(missing_ok=True)
                    where = f"scripts/{name}-smoke.sh:{place + 1}"
                    done = subprocess.run(["bash", str(smoke)], cwd=tree, env=env, stdin=subprocess.DEVNULL,
                                          capture_output=True, text=True, timeout=300)
                    require(reached.exists(), f"{where} was never reached: {(done.stdout + done.stderr).strip()[-200:]}")
                    require(done.returncode != 0, f"{where} is false and the smoke passes")
                    last = ([line for line in (done.stdout + done.stderr).splitlines() if "FAIL" in line] or [""])[-1].strip()
                    require(last, f"{where} is false and the smoke prints no FAIL line")
                    require(last not in said, f"{where} and line {said.get(last)} print the same line: {last}")
                    said[last] = place + 1

cases = [alive, kept, bites]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    match[0]()
print(f"PASS: 402-bare-tests-can-fail ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
