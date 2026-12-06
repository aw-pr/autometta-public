#!/usr/bin/env bash
# Frozen contract for stage card 212. The contract-test gate must not read a
# marker that is there as a marker that is missing, whatever the size of the
# file: under `set -o pipefail` a reader that dies of SIGPIPE after `grep -q`
# has matched early turned a match into a miss. The tick must also repeat a
# refusal before it records it against the candidate, and the verifier's
# required-check command must carry the stage's dispatch base.
#
# Every case runs the real scripts/check-contract-test-gate.sh (and the real
# verify-sdk.py and spawn-verifier.sh) in a temporary repository. The SIGPIPE
# is made deterministic with a file far larger than any pipe buffer whose
# marker sits near the top, so the writer is always still writing when the
# reader leaves.
#
# Usage: contract-gate-reliable-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 212-contract-gate-reliable: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/212-contract-gate-reliable.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
gate="$root/scripts/check-contract-test-gate.sh"
tag='AUTOMETTA-CONTRACT'
unset AUTOMETTA_DRY_RUN AI_QUOTA_NOW_EPOCH
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
mkdir -p "$AUTOMETTA_HOME"

git_q() { git -c user.name=fixture -c user.email=fixture@local -c core.hooksPath=/dev/null "$@"; }

# pad FILE: append about one megabyte of comment lines, far past any pipe buffer
pad() {
  python3 - "$1" <<'PY'
import sys
with open(sys.argv[1], "a") as out:
    for index in range(16000):
        out.write("# padding line %05d padding padding padding padding padding\n" % index)
PY
}

repo=""
card="stage-cards/90-fixture.md"
# fixture NAME: a repository whose one committed card names scripts/fixture-contract-smoke.sh
fixture() {
  repo="$scratch/$1"
  mkdir -p "$repo/scripts" "$repo/stage-cards"
  git_q -C "$repo" init -q -b dev
  printf '#!/usr/bin/env bash\n# %s-BEGIN card=%s\necho frozen\n# %s-END\n' "$tag" "$card" "$tag" > "$repo/scripts/fixture-contract-smoke.sh"
  local digest
  digest="$(bash "$gate" print "$repo/scripts/fixture-contract-smoke.sh")"
  printf '# Stage card 90: fixture\n\n## Acceptance criteria\n\n1. Fixture.\n\n## Contract test\n\n- **Test file:** `scripts/fixture-contract-smoke.sh`\n- **Assertions digest:** `%s`\n' "$digest" > "$repo/$card"
  git_q -C "$repo" add -A
  git_q -C "$repo" commit -q -m base
}
# frozen_large: the named test with its block near the top and a megabyte after it
frozen_large() {
  printf '#!/usr/bin/env bash\n# %s-BEGIN card=%s\necho frozen\n# %s-END\n' "$tag" "$card" "$tag" > "$repo/scripts/fixture-contract-smoke.sh"
  pad "$repo/scripts/fixture-contract-smoke.sh"
}
# none_large [reason]: a regression smoke whose NONE marker is on line 2
none_large() {
  printf '#!/usr/bin/env bash\n# %s-NONE %s\necho regression\n' "$tag" "${1-reason=regression suite; no stage card freezes it}" > "$repo/scripts/fixture-regression-smoke.sh"
  pad "$repo/scripts/fixture-regression-smoke.sh"
}
run_gate() {  # run_gate ARGS...: status in $rc, stderr in $err
  err="$scratch/err"
  ( cd "$repo" && bash "$gate" "$@" ) >"$scratch/out" 2>"$err" && rc=0 || rc=$?
  err="$(cat "$scratch/err")"
}

if run_case none-marker-large-file; then
  fixture none-marker
  none_large
  for attempt in 1 2 3 4 5; do
    run_gate --worktree
    [[ "$rc" == 0 ]] || fail "none-marker-large-file: run $attempt exited $rc for a regression smoke that carries its marker on line 2: $err"
  done
  git_q -C "$repo" add scripts/fixture-regression-smoke.sh
  run_gate
  [[ "$rc" == 0 ]] || fail "none-marker-large-file: the staged gate exited $rc for the same file: $err"
  printf 'PASS none-marker-large-file\n'
fi

if run_case begin-marker-large-file; then
  fixture begin-marker
  frozen_large
  for attempt in 1 2 3 4 5; do
    run_gate --worktree
    [[ "$rc" == 0 ]] || fail "begin-marker-large-file: run $attempt exited $rc for a named oracle whose block is on lines 2 to 4: $err"
  done
  git_q -C "$repo" add scripts/fixture-contract-smoke.sh
  run_gate
  [[ "$rc" == 0 ]] || fail "begin-marker-large-file: the staged gate exited $rc for the same file: $err"
  printf 'PASS begin-marker-large-file\n'
fi

if run_case verify-card-with-base; then
  fixture verify-base
  base="$(git_q -C "$repo" rev-parse HEAD)"
  frozen_large
  none_large
  git_q -C "$repo" add -A
  git_q -C "$repo" commit -q -m candidate
  for attempt in 1 2 3; do
    run_gate --verify-card "$repo/$card" --base "$base"
    [[ "$rc" == 0 ]] || fail "verify-card-with-base: run $attempt exited $rc on a committed candidate with large marked files: $err"
  done
  printf 'PASS verify-card-with-base\n'
fi

if run_case refusals-keep-their-reasons; then
  fixture refusals
  printf '#!/usr/bin/env bash\necho plain\n' > "$repo/scripts/fixture-plain-smoke.sh"
  pad "$repo/scripts/fixture-plain-smoke.sh"
  run_gate --worktree
  want "refusals unmarked exit" "$rc" 1
  [[ "$err" == *"fixture-plain-smoke.sh: no ${tag}-BEGIN marker found"* ]] || fail "refusals: an unmarked large smoke is refused for another reason: $err"
  rm "$repo/scripts/fixture-plain-smoke.sh"

  none_large 'oops'
  run_gate --worktree
  want "refusals no-reason exit" "$rc" 1
  [[ "$err" == *"marker needs a reason="* ]] || fail "refusals: a NONE marker without a reason is refused for another reason: $err"
  rm "$repo/scripts/fixture-regression-smoke.sh"

  printf '#!/usr/bin/env bash\n# %s-NONE reason=both\n# %s-BEGIN card=%s\necho x\n# %s-END\n' "$tag" "$tag" "$card" "$tag" > "$repo/scripts/fixture-both-smoke.sh"
  pad "$repo/scripts/fixture-both-smoke.sh"
  run_gate --worktree
  want "refusals both-markers exit" "$rc" 1
  [[ "$err" == *"cannot carry both"* ]] || fail "refusals: a file with both markers is refused for another reason: $err"
  rm "$repo/scripts/fixture-both-smoke.sh"

  frozen_large
  sed -i.bak 's/echo frozen/echo moved/' "$repo/scripts/fixture-contract-smoke.sh"
  rm -f "$repo/scripts/fixture-contract-smoke.sh.bak"
  run_gate --worktree
  want "refusals moved-block exit" "$rc" 1
  [[ "$err" == *"frozen assertions changed"* || "$err" == *"assertions changed"* ]] || fail "refusals: a moved block is refused for another reason: $err"
  printf 'PASS refusals-keep-their-reasons\n'
fi

# A stand-in checker beside a copy of the real verify-sdk.py, so the tick's
# classification can be driven by a checker that flakes on a chosen run.
classify_root=""
classify_fixture() {  # classify_fixture NAME
  classify_root="$scratch/$1-root"
  mkdir -p "$classify_root/scripts"
  cp "$root/scripts/verify-sdk.py" "$classify_root/scripts/"
  cp -R "$root/scripts/lib" "$classify_root/scripts/lib"
  cp -R "$root/schemas" "$classify_root/schemas"
  cp -R "$root/templates" "$classify_root/templates"
  cat > "$classify_root/scripts/check-contract-test-gate.sh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case "$PWD" in
  *autometta-contract-base-*) printf 'BASE\n' >> "${STUB_LOG:?}"; printf 'contract-gate: base ok\n' >&2; exit 0 ;;
esac
printf 'CANDIDATE %s\n' "$*" >> "${STUB_LOG:?}"
runs="$(grep -c '^CANDIDATE' "$STUB_LOG")"
refusing="$(cat "${STUB_REFUSE_RUNS:?}")"
if (( runs <= refusing )); then
  printf 'contract-gate: refused on run %s\n' "$runs" >&2
  exit 1
fi
printf 'contract-gate: combined card and worktree check PASS\n'
exit 0
STUB
  chmod +x "$classify_root/scripts/check-contract-test-gate.sh"
}
# classify REFUSING-RUNS: run the context builder with a base tip; status in $rc, receipt in $receipt
classify() {
  printf '%s\n' "$1" > "$scratch/refuse"
  : > "$scratch/stub.log"
  receipt="$( cd "$repo" && STUB_LOG="$scratch/stub.log" STUB_REFUSE_RUNS="$scratch/refuse" \
    python3 "$classify_root/scripts/verify-sdk.py" --contract-context "$repo/$card" --base-tip "$base" 2>&1 )" && rc=0 || rc=$?
  candidate_runs="$(grep -c '^CANDIDATE' "$scratch/stub.log" || true)"
}

if run_case refusal-repeats; then
  fixture classify
  base="$(git_q -C "$repo" rev-parse HEAD)"
  classify_fixture classify
  classify 1
  want "refusal-repeats one flaky refusal exit" "$rc" 0
  classify 2
  want "refusal-repeats two flaky refusals exit" "$rc" 0
  classify 3
  want "refusal-repeats a steady refusal exit" "$rc" 65
  want "refusal-repeats a steady refusal is run three times" "$candidate_runs" 3
  [[ "$receipt" == *"The dispatch base tree passes, so the refusal is the candidate's."* ]] || fail "refusal-repeats: a steady refusal lost the classifier's line: $receipt"
  printf 'PASS refusal-repeats\n'
fi

if run_case base-tip-in-command; then
  fixture tip
  base="$(git_q -C "$repo" rev-parse HEAD)"
  printf 'x\n' > "$repo/note.txt"
  git_q -C "$repo" add -A
  git_q -C "$repo" commit -q -m candidate
  tip="$base"
  mkdir -p "$repo/state"
  for shape in plain reassessed; do
    {
      printf 'stages:\n  - id: 90-fixture\n    status: in_progress\n    dispatch_base_tip: %s\n' "$tip"
      [[ "$shape" == reassessed ]] && printf '    reassessment:\n      round: 1\n'
    } > "$repo/state/state.yaml"
    prompt="$( cd "$repo" && AUTOMETTA_DRY_RUN=1 AUTOMETTA_VERIFIER_PANEL=0 bash "$root/scripts/spawn-verifier.sh" "$repo/$card" "$repo" 2>&1 )" \
      || fail "base-tip-in-command: $shape stage: the dry-run render failed: $(printf '%s' "$prompt" | tail -n 5)"
    command_line="$(printf '%s\n' "$prompt" | grep -m1 '^- Command: ')" || fail "base-tip-in-command: $shape stage: the prompt carries no required-check command"
    [[ "$command_line" == *" --base $tip"* ]] || fail "base-tip-in-command: $shape stage: the command carries no --base $tip: $command_line"
  done
  classify_fixture refusing-reassessment
  for item in "$root"/scripts/*; do
    target="$classify_root/scripts/${item##*/}"
    [[ -e "$target" ]] || ln -s "$item" "$target"
  done
  mkdir -p "$scratch/no-provider"
  for program in op-fetch claude codex; do
    printf '#!/bin/sh\nexit 97\n' > "$scratch/no-provider/$program"
    chmod +x "$scratch/no-provider/$program"
  done
  for panel in 0 1; do
    printf '20\n' > "$scratch/refuse"
    : > "$scratch/stub.log"
    rc=0
    (cd "$repo" && PATH="$scratch/no-provider:$PATH" STUB_LOG="$scratch/stub.log" STUB_REFUSE_RUNS="$scratch/refuse" \
      AUTOMETTA_DRY_RUN=1 AUTOMETTA_VERIFIER_PANEL="$panel" bash "$classify_root/scripts/spawn-verifier.sh" "$repo/$card" "$repo") >"$scratch/refusal.log" 2>&1 || rc=$?
    want "reassessed refusal ordinary exit, panel=$panel" "$rc" 1
    grep -F -- "--base $tip" "$scratch/stub.log" >/dev/null || fail "reassessed candidate check lacks its base (panel=$panel)"
    if grep -qx BASE "$scratch/stub.log"; then fail "reassessed refusal ran the base checker (panel=$panel)"; fi
  done
  printf 'PASS base-tip-in-command\n'
fi
if run_case small-files-hold; then
  fixture small
  printf '#!/usr/bin/env bash\n# %s-NONE reason=regression suite; no stage card freezes it\necho regression\n' "$tag" > "$repo/scripts/fixture-regression-smoke.sh"
  run_gate --worktree
  want "small-files-hold none exit" "$rc" 0
  printf '#!/usr/bin/env bash\necho plain\n' > "$repo/scripts/fixture-plain-smoke.sh"
  run_gate --worktree
  want "small-files-hold unmarked exit" "$rc" 1
  [[ "$err" == *"fixture-plain-smoke.sh: no ${tag}-BEGIN marker found"* ]] || fail "small-files-hold: an unmarked small smoke is refused for another reason: $err"
  rm "$repo/scripts/fixture-plain-smoke.sh"
  printf '#!/usr/bin/env bash\n# %s-BEGIN card=%s\necho moved\n# %s-END\n' "$tag" "$card" "$tag" > "$repo/scripts/fixture-contract-smoke.sh"
  run_gate --worktree
  want "small-files-hold moved-block exit" "$rc" 1
  printf 'PASS small-files-hold\n'
fi

# AUTOMETTA-CONTRACT-END
