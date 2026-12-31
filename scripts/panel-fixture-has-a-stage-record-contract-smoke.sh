#!/usr/bin/env bash
# Frozen contract for stage card 413. Card 354's panel case sent a panel at a
# stage that its state file does not hold. Card 394 refuses such a panel, so
# the fixture gains the stage record that a dispatched stage always has.
#
# Usage: panel-fixture-has-a-stage-record-contract-smoke.sh [panel | owners | records | unqueued ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 413-panel-fixture-has-a-stage-record: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/413-panel-fixture-has-a-stage-record.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME"
gate="$root/scripts/check-contract-test-gate.sh"
smoke=scripts/verifier-host-access-contract-smoke.sh
card354="$root/stage-cards/354-verifier-host-access.md"
before=sha256:eb40025ed74fce125671ffb21d91c920989faf04e12fd05d617d14e0ce860d85
after=sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195
# Card 354's block moved again when card-test came to run a Check once.
current=sha256:491aeabd4324474407e4fd98f831230ee0c31e5148794e864f7b56d0e118cec6
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }
panel_case() { rc=0; bash "$1/$smoke" panel >"$scratch/out" 2>&1 </dev/null || rc=$?; }

# Card 354's own case passes on this tree, and still refuses a panel whose
# Codex member gets the grant.
case_panel() {
  panel_case "$root"
  [[ "$rc" == 0 ]] || die "card 354's panel case exits $rc: $(grep -m1 -o 'started [0-9]* agents, not 3' "$scratch/out" || tail -n 1 "$scratch/out" | cut -c1-300)"
  mkdir "$scratch/tree"
  cp -R "$root/scripts" "$root/schemas" "$root/templates" "$scratch/tree/"
  local script="$scratch/tree/scripts/spawn-verifier-panel.sh"
  sed 's/^  PANEL_CODEX_SANDBOX=.*/  PANEL_CODEX_SANDBOX=danger-full-access/' "$script" >"$scratch/leak"
  ! cmp -s "$scratch/leak" "$script" || die "fixture: the panel script no longer sets PANEL_CODEX_SANDBOX there"
  cat "$scratch/leak" >"$script"
  panel_case "$scratch/tree"
  [[ "$rc" != 0 ]] && grep -qF 'the grant reached the Codex panel member' "$scratch/out" ||
    die "card 354's panel case accepts a panel member with the grant (exit $rc)"
}

note_text() {
  cat <<'NOTE'
Card 413 (P-20261223-c0c0), which records the operator's approval. In `case_panel` the fixture now writes `17-panel` into its `state/state.yaml` before it calls `spawn-verifier.sh`. The case used to send a panel at a stage the state file did not hold. Card 394 landed beside this card and starts no panellist until the stage record names the panel, so the case found 0 agents, not 3. Nothing else in the block changes. The case still proves that a panel starts three agents and that its Codex member stays in `workspace-write` when the card has the host access lines.

Digest before: `sha256:eb40025ed74fce125671ffb21d91c920989faf04e12fd05d617d14e0ce860d85`. Digest after: `sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195`.
NOTE
}

# The digest covers the whole block, so one value proves that only the fixture
# moved. The note is compared word for word; its date is the worker's.
case_owners() {
  local printed declared note
  printed="$("$gate" print "$root/$smoke")" || die "cannot digest card 354's smoke"
  [[ "$printed" != "$before" ]] || die "card 354's smoke is not amended"
  [[ "$printed" == "$current" ]] || die "card 354's smoke changed beyond its two amendments: $printed"
  declared="$("$gate" --read-declaration "$card354" | jq -r '.[1]')" || die "cannot read card 354's digest"
  [[ "$declared" == "$current" ]] || die "card 354 declares $declared and its smoke is $printed"
  note="$(awk '/^## Amendment, / {n++} n == 1' "$card354")"
  [[ "${note%%$'\n'*}" =~ ^##\ Amendment,\ [0-9]+\ [A-Z][a-z]+\ [0-9]{4}$ ]] || die "card 354 has no dated Amendment section"
  [[ "${note#*$'\n'}" == $'\n'"$(note_text)" ]] || die "card 354's note is not the text on card 413"
  note="$(awk '/^## Amendment, / {n++} n > 1' "$card354")"
  [[ "$note" == "## Amendment, 31 December 2026"$'\n'* && "$note" == *"$after"* && "$note" == *"$current"* ]] ||
    die "card 354 has no second Amendment that names both digests"
}

# Control: all that card 354 said before, its digest line apart, is left as written.
case_records() {
  local text now
  text="$(awk '/^## Amendment, / {exit} {sub(/^- \*\*Assertions digest:\*\* `sha256:[0-9a-f]+`/, "- **Assertions digest:** `-`"); print}' "$card354")"
  now="$(printf '%s\n' "$text" | shasum -a 256 | cut -d' ' -f1)"
  [[ "$now" == 7584bcb6f3577bed624db44a6423688f97adaa719aa2f7b748170db4cf1d7825 ]] || die "card 354's earlier text changed: $now"
}

# Control: the rule that the fixture now meets. A panel for a stage the state
# file does not hold starts nothing. The same panel starts once the stage is
# there, and the read-only panel needs no stage record.
case_unqueued() {
  python3 -IB - "$root" <<'PY' || die "$(tail -n 1 "$scratch/reason" 2>/dev/null || echo 'fixture: no reason given')"
import os
from pathlib import Path
import re
import sys
import time

repo_root = sys.argv[1]
os.chdir(repo_root)
sys.argv = ["fixture", repo_root, ""]
# Card 354's subscriber and stand-in agents, without running its cases.
source = Path("scripts/verifier-host-access-contract-smoke.sh").read_text()
exec(compile(source.split("<<'PY'\n", 1)[1].split("\ndef case_verifier(", 1)[0], "354-fixture", "exec"))


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def wait(condition, message):
    deadline = time.monotonic() + 20
    while not condition():
        require(time.monotonic() < deadline, message)
        time.sleep(0.05)


def go(s, *argv):
    for call in s.calls.iterdir():
        call.unlink()
    env = dict(s.env, AUTOMETTA_CLAUDE_MODE_VERIFIER="api", OP_REF_ANTHROPIC_API_KEY="fixture")
    return subprocess.run([str(a) for a in argv], cwd=s.repo, env=env, stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=60)


def background(s, card):
    """Dispatch the panel and wait for its background process to end."""
    result = go(s, root / "scripts/spawn-verifier.sh", card, s.repo)
    pid = re.search(r"in the background as pid (\d+)", result.stderr)
    require(pid, f"fixture: the panel was not reached: {result.stderr[-300:]}")
    wait(lambda: not alive(int(pid[1])), "the background panel is still running")
    return result.returncode, len(list(s.calls.glob("*.argv")))


def check(s):
    card = s.write("17-panel", "- **Verifier panel:** true\n")
    state, verdict = s.repo / "state/state.yaml", s.repo / "state/verifiers/17-panel.json"
    empty = "current_stage: null\nstages: []\n"
    state.write_text(empty)
    code, started = background(s, card)
    require(started == 0, f"a panel started {started} agents for a stage that is not in state.yaml")
    require(code == 1, f"a panel for a stage that is not in state.yaml exited {code}, not 1")
    require(not verdict.exists(), "a panel for a stage that is not in state.yaml wrote a verdict")
    # The hand route: no quorum, because the stand-in agents write no report.
    result = go(s, root / "bin/autometta", "panel", "17-panel", s.repo)
    started = len(list(s.calls.glob("*.argv")))
    require(result.returncode == 2 and started == 3,
            f"autometta panel started {started} agents and exited {result.returncode} without a stage record")
    require(state.read_text() == empty and not verdict.exists(), "autometta panel changed the subscriber's state")
    # Witness: only the stage record was missing.
    state.write_text("current_stage: 17-panel\nstages:\n  - id: 17-panel\n    status: in_progress\n")
    code, started = background(s, card)
    require((code, started) == (0, 3) and verdict.exists(), f"fixture: a recorded panel exited {code} with {started} agents")


try:
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temp:
        check(Fixture(Path(temp).resolve()))
except (AssertionError, OSError, subprocess.SubprocessError) as err:
    Path(os.environ["HOME"], "../reason").write_text(f"{err}\n")
    sys.exit(1)
PY
}

selected=("$@"); (( $# )) || selected=(panel owners records unqueued)
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.log" 2>&1
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$(tail -n 1 "$scratch/$case_name.log")")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 413-panel-fixture-has-a-stage-record (%s cases)\n' "${#selected[@]}"
