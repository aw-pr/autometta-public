#!/usr/bin/env bash
# Frozen contract for stage card 222. A card declares its own checks under
# `## Checks`, one `- red: <command>` or `- green: <command>` line each;
# card-lint --strict refuses a malformed line there; `autometta card-test`
# replays the card's lint, contract gate, frozen test and checks on the
# base in throwaway clones (and again under the Codex sandbox when a role is
# Codex), checks Inputs symbols, and writes a receipt that add-stage reads
# to print one advisory WARN line.
#
# Every fixture is a temporary Git repository. The Codex binary is always a
# stand-in named by AUTOMETTA_CODEX_BIN, so no case reaches the real CLI and
# the test runs in any seat, sandboxed or not.
#
# Usage: card-test-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 222-card-test: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/222-card-test.md
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/config" GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$AUTOMETTA_HOME"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE FIXTURE_SANDBOXED
begin_marker="AUTOMETTA-CONTRACT-""BEGIN"
end_marker="AUTOMETTA-CONTRACT-""END"

matched=false
run_case() {
  [[ -z "$only" || "$only" == "$1" ]] || return 1
  matched=true
}
export AUTOMETTA_ROOT="$root"
lint="$root/scripts/card-lint.sh"
claude_worker='Claude Fixture Worker <claude-fixture-worker@local>'
gemini_verifier='Gemini Fixture Verifier <gemini-fixture-verifier@local>'
codex_worker='GPT Fixture Worker <gpt-fixture-worker@local>'
claude_verifier='Claude Fixture Verifier <claude-fixture-verifier@local>'

repo=""
setup() {
  local base="$scratch/$1"
  export AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home"
  export FIXTURE_CODEX_LOG="$base/codex.log"
  export AUTOMETTA_CODEX_BIN="$base/absent-codex"
  repo="$base/repo"
  mkdir -p "$AUTOMETTA_HOME" "$repo/stage-cards" "$repo/scripts" "$repo/state"
  printf 'fixture\n' >"$repo/README.md"
  printf 'alpha() { :; }\nbeta() { :; }\n' >"$repo/scripts/lib.sh"
  printf 'state/\n' >"$repo/.gitignore"
  printf '{"current_stage":null,"stages":[]}\n' >"$repo/state/state.yaml"
  git -C "$repo" init -q
  commit base
}
commit() {
  git -C "$repo" add -A
  git -C "$repo" -c user.name=f -c user.email=f@local commit -q --allow-empty -m "$1"
}
# frozen_test ID EXIT: a fixture frozen test owned by stage-cards/ID.md that exits EXIT
frozen_test() {
  local path="$repo/scripts/fixture-$1-contract-smoke.sh"
  printf '#!/usr/bin/env bash\n# %s card=stage-cards/%s.md\nexit %s\n# %s\n' \
    "$begin_marker" "$1" "$2" "$end_marker" >"$path"
  chmod +x "$path"
}
# card ID WORKER VERIFIER CONTRACT CHECKS [INPUTS]; CONTRACT is "none" or "own"
card() {
  local id="$1" worker="$2" verifier="$3" contract="$4" checks="$5" inputs="${6:-- \`README.md\`}"
  local test_line digest_line
  if [[ "$contract" == own ]]; then
    test_line="- **Test file:** \`scripts/fixture-$id-contract-smoke.sh\`"
    digest_line="- **Assertions digest:** \`$(bash "$root/scripts/check-contract-test-gate.sh" print "$repo/scripts/fixture-$id-contract-smoke.sh")\`"
  else
    test_line='- **Test file:** None'
    digest_line='- **Assertions digest:** None'
  fi
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>' \
      "- **Worker:** $worker" "- **Verifier:** $verifier" '- **Dispatch:** serial' '- **Open decisions:** none'
    printf '\n## Objective\n\nFixture.\n\n## Inputs\n\n%s\n\n## Deliverables\n\n1. `README.md`: fixture.\n' "$inputs"
    printf '\n## Acceptance criteria\n\n1. Fixture.\n\n## Contract test\n\n%s\n%s\n- **Oracle proof:** fixture\n' "$test_line" "$digest_line"
    if [[ "$checks" != NONE ]]; then printf '\n## Checks\n\n%s\n' "$checks"; fi
    printf '\n## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n'
  } >"$repo/stage-cards/$id.md"
}
stub_codex() { # stub_codex ok|broken
  local path="$scratch/codex-stub-$1"
  if [[ "$1" == ok ]]; then
    cat >"$path" <<'STUB'
#!/usr/bin/env bash
{ printf 'call'; printf ' [%s]' "$@"; printf '\n'; } >>"$FIXTURE_CODEX_LOG"
[[ "${1:-}" == sandbox ]] || exit 2
shift
dir=""; profile=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -P) profile="$2"; shift 2 ;;
    -C) dir="$2"; shift 2 ;;
    --help|-h) printf 'Run commands within a Codex-provided sandbox\n'; exit 0 ;;
    --) shift; break ;;
    *) shift ;;
  esac
done
[[ "$profile" == :workspace && -d "$dir" ]] || { printf 'Error: unknown built-in profile\n' >&2; exit 2; }
cd "$dir" || exit 2
FIXTURE_SANDBOXED=1 exec "$@"
STUB
  else
    cat >"$path" <<'STUB'
#!/usr/bin/env bash
{ printf 'call'; printf ' [%s]' "$@"; printf '\n'; } >>"$FIXTURE_CODEX_LOG"
printf 'Error: default_permissions refers to unknown built-in profile\n' >&2
exit 2
STUB
  fi
  chmod +x "$path"
  printf '%s\n' "$path"
}
out=""; rc=0
card_test() { rc=0; out="$("$root/bin/autometta" card-test "$@" 2>&1)" || rc=$?; }
line() { grep -E "^$1 $2( |$)" <<<"$out" >/dev/null || fail "$3: no '$1 $2' line in: $(tr '\n' '|' <<<"$out")"; }
no_line() { ! grep -E "^[A-Z]+ $1( |$)" <<<"$out" >/dev/null || fail "$2: unexpected '$1' line in: $(tr '\n' '|' <<<"$out")"; }
receipt_of() { printf '%s/state/card-tests/%s.json' "$repo" "$1"; }

# ---- Group A: the Checks section and card-lint -----------------------------

if run_case lint-checks-format; then
  setup lint-checks-format
  good=$'- red: test -f missing-file\n\n- green: test -f README.md'
  card 10-good "$claude_worker" "$gemini_verifier" none "$good"
  lint_out="$("$lint" --strict "$repo/stage-cards/10-good.md" 2>&1)" || fail "lint-checks-format: a valid Checks section fails --strict: $lint_out"
  ! grep -q ': checks: ' <<<"$lint_out" || fail "lint-checks-format: a valid Checks section is reported: $lint_out"
  n=0
  for bad in $'```\n- red: false\n```' '- red: `bash scripts/lib.sh`' '- Red: false' '- red:false' '- red:' \
             'Run the smoke first.' '<!-- note -->' '  - red: false' '- amber: false' $'- red: false\n\n## Checks\n\n- green: true'; do
    n=$((n + 1))
    card "2$n-bad" "$claude_worker" "$gemini_verifier" none "$bad"
    set +e; lint_out="$("$lint" --strict "$repo/stage-cards/2$n-bad.md" 2>&1)"; lint_rc=$?; set -e
    [[ "$lint_rc" == 1 ]] || fail "lint-checks-format: malformed line [$bad] exits $lint_rc under --strict, want 1"
    grep -Eq '^card-lint: ERROR .*: checks: ' <<<"$lint_out" || fail "lint-checks-format: malformed line [$bad] has no checks ERROR: $lint_out"
    [[ "$(grep -c '^card-lint: ERROR ' <<<"$lint_out")" == 1 ]] || fail "lint-checks-format: malformed line [$bad] gives more than one ERROR: $lint_out"
  done
  lint_out="$("$lint" "$repo/stage-cards/21-bad.md" 2>&1)" || fail "lint-checks-format: default mode must not fail on a malformed Checks line"
  grep -Eq '^card-lint: WARN .*: checks: ' <<<"$lint_out" || fail "lint-checks-format: default mode does not warn: $lint_out"
  card 30-absent "$claude_worker" "$gemini_verifier" none NONE
  card 31-empty "$claude_worker" "$gemini_verifier" none ''
  for id in 30-absent 31-empty; do
    lint_out="$("$lint" --strict "$repo/stage-cards/$id.md" 2>&1)" || fail "lint-checks-format: $id must pass --strict: $lint_out"
    grep -Eq "^card-lint: NOTE .*$id\.md: checks: " <<<"$lint_out" || fail "lint-checks-format: $id carries no checks NOTE: $lint_out"
  done
  printf 'PASS lint-checks-format\n'
fi

if run_case template; then
  tpl="$root/templates/stage-card.md"
  [[ "$(grep -c '^## Checks$' "$tpl")" == 1 ]] || fail "template: templates/stage-card.md needs exactly one '## Checks' heading"
  body="$(awk '$0 == "## Checks" { on = 1; next } on && /^## / { exit } on { print }' "$tpl")"
  check_re='^- (red|green): [^`[:space:]]'
  while IFS= read -r l; do
    [[ -z "${l//[[:space:]]/}" || "$l" =~ $check_re ]] \
      || fail "template: a line under the template's ## Checks is not a check line: [$l]"
  done <<<"$body"
  grep -Eq '^- red: ' <<<"$body" || fail "template: the template's ## Checks has no '- red: ' line"
  grep -Eq '^- green: ' <<<"$body" || fail "template: the template's ## Checks has no '- green: ' line"
  printf 'PASS template\n'
fi

# ---- Group B: card-test replays and its receipt -----------------------------

if run_case usage; then
  setup usage
  card 10-ok "$claude_worker" "$gemini_verifier" none '- green: true'
  printf '# not a stage id\n' >"$repo/stage-cards/notes.md"
  commit cards
  mkdir -p "$scratch/usage/plain"; printf 'x\n' >"$scratch/usage/outside-10-x.md"
  for args in "" "$repo" "$repo|$repo/stage-cards/10-ok.md|--timeout|0" "$repo|$repo/stage-cards/10-ok.md|--timeout|soon" \
              "$repo|$repo/stage-cards/10-ok.md|--bogus" "$scratch/usage/plain|$repo/stage-cards/10-ok.md" \
              "$repo|$scratch/usage/outside-10-x.md" "$repo|$repo/stage-cards/missing-10.md" "$repo|$repo/stage-cards/notes.md"; do
    IFS='|' read -r -a argv <<<"$args"
    card_test ${argv[@]+"${argv[@]}"}
    [[ "$rc" == 2 ]] || fail "usage: [$args] exits $rc, want 2: $out"
  done
  [[ ! -e "$repo/state/card-tests" ]] || fail "usage: a usage error wrote a receipt"
  usage_text="$("$root/bin/autometta" 2>&1 || true)"
  grep -q 'card-test' <<<"$usage_text" || fail "usage: autometta usage does not name card-test"
  printf 'PASS usage\n'
fi

if run_case replay-pass; then
  setup replay-pass
  export AUTOMETTA_CODEX_BIN="$(stub_codex ok)"
  frozen_test 10-pass 1
  card 10-pass "$claude_worker" "$gemini_verifier" own $'- red: test -f missing-file\n- green: test -f README.md' \
    $'- `scripts/lib.sh` (`alpha`, `beta`)\n- `README.md`'
  commit cards
  card_test "$repo" "$repo/stage-cards/10-pass.md"
  [[ "$rc" == 0 ]] || fail "replay-pass: exit $rc, want 0: $out"
  for want in card lint contract-gate frozen-test check-1 check-2 inputs; do line PASS "$want" replay-pass; done
  no_line sandbox replay-pass; no_line sandbox-check-1 replay-pass
  [[ ! -e "$FIXTURE_CODEX_LOG" ]] || fail "replay-pass: the Codex binary was called for a card with no Codex role"
  ! grep -Evq '^(PASS|FAIL|WARN) [a-z0-9-]+ ' <<<"$out" || fail "replay-pass: a line is not '<STATUS> <check> <reason>': $(tr '\n' '|' <<<"$out")"
  r="$(receipt_of 10-pass)"
  [[ -f "$r" ]] || fail "replay-pass: no receipt at state/card-tests/10-pass.json"
  jq -e --arg sha "$(shasum -a 256 "$repo/stage-cards/10-pass.md" | cut -d' ' -f1)" --arg base "$(git -C "$repo" rev-parse HEAD)" '
    .stage_id == "10-pass" and .card == "stage-cards/10-pass.md" and .card_sha256 == $sha and .base_commit == $base
    and (.checked_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z$"))
    and (.results | length) == 7 and all(.results[]; .status == "PASS" and (.check | type) == "string" and (.reason | type) == "string")
    and ([.results[].check] == ["card","lint","contract-gate","frozen-test","check-1","check-2","inputs"])' "$r" >/dev/null \
    || fail "replay-pass: receipt fields wrong: $(cat "$r")"
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || fail "replay-pass: card-test changed the repository's tracked or unignored files"
  printf 'PASS replay-pass\n'
fi

if run_case replay-mismatch; then
  setup replay-mismatch
  card 10-mismatch "$claude_worker" "$gemini_verifier" none \
    $'- green: test -f missing-file\n- red: test -f README.md\n- red: no-such-command-for-card-test\n- green: bash scripts/timeout-fixture\n- red: false'
  TIMEOUT_PIDFILE="$scratch/timeout-pids"
  printf 'pidfile=%q\n' "$TIMEOUT_PIDFILE" > "$repo/scripts/timeout-fixture"
  cat >> "$repo/scripts/timeout-fixture" <<'CHILD'
exec python3 - "$pidfile" <<'PYFIX'
import fcntl, os, subprocess, sys
from pathlib import Path
pidfile = Path(sys.argv[1])
with open(str(pidfile) + ".active", "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    child = subprocess.Popen(["sleep", "30"], pass_fds=(lock.fileno(),))
    pidfile.write_text(f"{os.getpid()} {child.pid}\n")
    child.wait()
PYFIX
CHILD
  commit cards
  started=$SECONDS
  card_test "$repo" "$repo/stage-cards/10-mismatch.md" --timeout 5
  (( SECONDS - started < 30 )) || fail "replay-mismatch: a 5-second timeout took $((SECONDS - started)) s"
  read -r shell_pid child_pid < "$TIMEOUT_PIDFILE" || fail "replay-mismatch: timed fixture did not start"
  python3 - "$TIMEOUT_PIDFILE.active" <<'PYLOCK' || fail "replay-mismatch: timed fixture process survived"
import fcntl, sys, time
with open(sys.argv[1], "r+") as lock:
    deadline = time.monotonic() + 1
    while True:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            if time.monotonic() >= deadline:
                sys.exit(1)
            time.sleep(0.05)
PYLOCK
  for pid in "$shell_pid" "$child_pid"; do
    if kill -0 "$pid" 2>/dev/null; then fail "replay-mismatch: timed fixture process survived"; fi
  done
  [[ "$rc" == 1 ]] || fail "replay-mismatch: exit $rc, want 1: $out"
  line FAIL check-1 "replay-mismatch (green declared, red observed)"
  line FAIL check-2 "replay-mismatch (red declared, green observed)"
  line FAIL check-3 "replay-mismatch (command not found is not red)"
  line FAIL check-4 "replay-mismatch (timeout)"
  line PASS check-5 replay-mismatch
  line WARN frozen-test "replay-mismatch (no frozen test named)"
  jq -e '[.results[] | select(.status == "FAIL") | .check] == ["check-1","check-2","check-3","check-4"]' "$(receipt_of 10-mismatch)" >/dev/null \
    || fail "replay-mismatch: receipt FAIL set wrong: $(cat "$(receipt_of 10-mismatch)")"
  printf 'PASS replay-mismatch\n'
fi

if run_case frozen-and-gate; then
  setup frozen-and-gate
  frozen_test 10-green 0
  card 10-green "$claude_worker" "$gemini_verifier" own '- green: true'
  frozen_test 11-stale 1
  card 11-stale "$claude_worker" "$gemini_verifier" own '- green: true'
  sed -i.bak 's/^exit 1$/exit 2/' "$repo/scripts/fixture-11-stale-contract-smoke.sh"; rm -f "$repo/scripts/fixture-11-stale-contract-smoke.sh.bak"
  commit cards
  card_test "$repo" "$repo/stage-cards/10-green.md"
  [[ "$rc" == 1 ]] || fail "frozen-and-gate: a frozen test green on the base exits $rc, want 1"
  line FAIL frozen-test "frozen-and-gate (green on the base)"
  line PASS contract-gate frozen-and-gate
  card_test "$repo" "$repo/stage-cards/11-stale.md"
  [[ "$rc" == 1 ]] || fail "frozen-and-gate: a stale digest exits $rc, want 1"
  line FAIL contract-gate "frozen-and-gate (stale digest)"
  printf 'PASS frozen-and-gate\n'
fi

if run_case isolation; then
  setup isolation
  export FIXTURE_REPO="$repo" FIXTURE_OUTER_HOME="$AUTOMETTA_HOME"
  card 10-iso "$claude_worker" "$gemini_verifier" none \
    "$(printf '%s\n' \
      '- green: test "$(pwd -P)" != "$FIXTURE_REPO" && test "$(git rev-parse --git-dir)" = .git && test "$(git rev-parse HEAD)" = "$FIXTURE_BASE"' \
      '- green: test -n "$AUTOMETTA_HOME" && test "$AUTOMETTA_HOME" != "$FIXTURE_OUTER_HOME" && test "$PHAT_CONTROLLER_HOME" = "$AUTOMETTA_HOME" && test -d "$AUTOMETTA_HOME"' \
      '- green: touch made-by-check && git config core.bare true && touch "$AUTOMETTA_HOME/made-in-home"' \
      '- red: test -f made-by-check' \
      '- red: test -f uncommitted-note')"
  commit cards
  export FIXTURE_BASE="$(git -C "$repo" rev-parse HEAD)"
  printf 'operator work in progress\n' >"$repo/uncommitted-note"
  card_test "$repo" "$repo/stage-cards/10-iso.md"
  [[ "$rc" == 0 ]] || fail "isolation: exit $rc, want 0: $out"
  for n in 1 2 3 4 5; do line PASS "check-$n" isolation; done
  [[ ! -e "$repo/made-by-check" ]] || fail "isolation: a check wrote into the operator's checkout"
  [[ "$(git -C "$repo" config --bool core.bare)" == false ]] || fail "isolation: a check changed the operator's Git config"
  [[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" == 1 ]] || fail "isolation: card-test left a linked worktree"
  [[ -z "$(ls -A "$FIXTURE_OUTER_HOME")" ]] || fail "isolation: a replay wrote into the caller's AUTOMETTA_HOME"
  [[ "$(git -C "$repo" rev-parse HEAD)" == "$FIXTURE_BASE" ]] || fail "isolation: the repository HEAD moved"
  printf 'PASS isolation\n'
fi

if run_case card-not-committed; then
  setup card-not-committed
  card 10-edited "$claude_worker" "$gemini_verifier" none '- green: true'
  commit cards
  printf '\nEdited after the commit.\n' >>"$repo/stage-cards/10-edited.md"
  card_test "$repo" "$repo/stage-cards/10-edited.md"
  [[ "$rc" == 1 ]] || fail "card-not-committed: an edited card exits $rc, want 1"
  line FAIL card "card-not-committed (edited)"
  no_line lint card-not-committed
  jq -e '(.results | length) == 1 and .results[0].check == "card" and .results[0].status == "FAIL"' "$(receipt_of 10-edited)" >/dev/null \
    || fail "card-not-committed: the receipt does not hold the one FAIL card result"
  card 11-untracked "$claude_worker" "$gemini_verifier" none '- green: true'
  card_test "$repo" "$repo/stage-cards/11-untracked.md"
  [[ "$rc" == 1 ]] || fail "card-not-committed: an untracked card exits $rc, want 1"
  line FAIL card "card-not-committed (untracked)"
  printf 'PASS card-not-committed\n'
fi

if run_case sandbox; then
  setup sandbox
  export AUTOMETTA_CODEX_BIN="$(stub_codex ok)"
  card 10-codex "$codex_worker" "$claude_verifier" none $'- green: test -z "$FIXTURE_SANDBOXED"\n- red: false'
  commit cards
  card_test "$repo" "$repo/stage-cards/10-codex.md"
  [[ "$rc" == 1 ]] || fail "sandbox: a check that fails only in the sandbox exits $rc, want 1: $out"
  line PASS check-1 sandbox; line PASS check-2 sandbox
  line FAIL sandbox-check-1 "sandbox (red only inside the sandbox)"
  line PASS sandbox-check-2 sandbox
  [[ -s "$FIXTURE_CODEX_LOG" ]] || fail "sandbox: the Codex binary was not called"
  grep -Fq '[sandbox] [-P] [:workspace]' "$FIXTURE_CODEX_LOG" || fail "sandbox: no 'sandbox -P :workspace' call: $(cat "$FIXTURE_CODEX_LOG")"
  grep -Fq ' [--] ' "$FIXTURE_CODEX_LOG" || fail "sandbox: the command is not passed after --"
  ! grep -Fq "[-C] [$repo]" "$FIXTURE_CODEX_LOG" || fail "sandbox: a sandbox replay ran in the operator's checkout"
  while IFS= read -r dir; do
    [[ ! -e "$dir" ]] || fail "sandbox: the sandbox clone $dir was not removed"
  done < <(grep -o '\[-C\] \[[^]]*\]' "$FIXTURE_CODEX_LOG" | sed 's/^\[-C\] \[//; s/\]$//')
  : >"$FIXTURE_CODEX_LOG"
  card 11-codex-verifier "$claude_worker" 'GPT Fixture Verifier <gpt-fixture-verifier@local>' none '- green: true'
  commit verifier-card
  card_test "$repo" "$repo/stage-cards/11-codex-verifier.md"
  line PASS sandbox-check-1 "sandbox (Codex verifier only)"
  printf 'PASS sandbox\n'
fi

if run_case sandbox-unavailable; then
  setup sandbox-unavailable
  card 10-codex "$codex_worker" "$claude_verifier" none '- green: true'
  commit cards
  export AUTOMETTA_CODEX_BIN="$(stub_codex broken)"
  card_test "$repo" "$repo/stage-cards/10-codex.md"
  [[ "$rc" == 0 ]] || fail "sandbox-unavailable: a sandbox that will not start exits $rc, want 0: $out"
  line WARN sandbox "sandbox-unavailable (verb refuses)"
  no_line sandbox-check-1 sandbox-unavailable
  line PASS check-1 sandbox-unavailable
  export AUTOMETTA_CODEX_BIN="$scratch/sandbox-unavailable/no-such-codex"
  card_test "$repo" "$repo/stage-cards/10-codex.md"
  [[ "$rc" == 0 ]] || fail "sandbox-unavailable: no Codex binary exits $rc, want 0: $out"
  line WARN sandbox "sandbox-unavailable (no binary)"
  no_line sandbox-check-1 sandbox-unavailable
  printf 'PASS sandbox-unavailable\n'
fi

if run_case inputs-symbols; then
  setup inputs-symbols
  card 10-inputs "$claude_worker" "$gemini_verifier" none '- green: true' \
    "$(printf '%s\n' '- `scripts/lib.sh` (`alpha`, `gamma`)' '- `absent.txt` (`anything`)' \
      '- `README.md` (`fixture`'"'"'s first line, and the rest)' '- `scripts/lib.sh`')"
  commit cards
  card_test "$repo" "$repo/stage-cards/10-inputs.md"
  [[ "$rc" == 0 ]] || fail "inputs-symbols: Inputs findings must not fail the card: exit $rc: $out"
  grep -Eq '^WARN inputs .*scripts/lib\.sh.*gamma' <<<"$out" || fail "inputs-symbols: a missing symbol is not named: $out"
  ! grep -Eq '^WARN inputs .*scripts/lib\.sh.*alpha' <<<"$out" || fail "inputs-symbols: a present symbol is reported missing: $out"
  grep -Eq '^WARN inputs .*absent\.txt' <<<"$out" || fail "inputs-symbols: a missing Inputs file is not warned: $out"
  ! grep -Eq '^[A-Z]+ inputs .*README\.md' <<<"$out" || fail "inputs-symbols: a line with prose in its parentheses was checked: $out"
  ! grep -q '^FAIL inputs' <<<"$out" || fail "inputs-symbols: an Inputs finding is a FAIL"
  printf 'PASS inputs-symbols\n'
fi

# ---- Group C: queue-time advice, and what must not move ----------------------

if run_case queue-unchanged; then
  setup queue-unchanged
  card 10-plain "$claude_worker" "$gemini_verifier" none NONE
  commit cards
  "$lint" --strict "$repo/stage-cards/10-plain.md" >/dev/null 2>&1 || fail "queue-unchanged: a card without ## Checks fails --strict"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/10-plain.md" >/dev/null 2>&1 || fail "queue-unchanged: add-stage refused a card with no receipt"
  grep -Fq '10-plain' "$repo/state/state.yaml" || fail "queue-unchanged: the card is not in the queue"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/10-plain.md" >/dev/null 2>&1 || fail "queue-unchanged: a repeat insertion is no longer a no-op"
  plain="$scratch/queue-unchanged/plain"; mkdir -p "$plain/state" "$scratch/queue-unchanged/cards"
  printf '{"current_stage":null,"stages":[]}\n' >"$plain/state/state.yaml"
  cp "$repo/stage-cards/10-plain.md" "$scratch/queue-unchanged/cards/11-external.md"
  "$root/scripts/add-stage.sh" "$plain" "$scratch/queue-unchanged/cards/11-external.md" >/dev/null 2>&1 \
    || fail "queue-unchanged: a card outside a non-Git repo is refused"
  grep -Fq '11-external' "$plain/state/state.yaml" || fail "queue-unchanged: the external card is not in the queue"
  printf 'PASS queue-unchanged\n'
fi

if run_case advisory-warn; then
  setup advisory-warn
  for id in 31-fresh 32-edited 33-moved 35-unchecked; do card "$id" "$claude_worker" "$gemini_verifier" none '- green: true'; done
  card 34-failed "$claude_worker" "$gemini_verifier" none '- green: false'
  commit cards
  for id in 31-fresh 32-edited 33-moved 34-failed; do card_test "$repo" "$repo/stage-cards/$id.md"; done
  admit() { # admit ID: queue it, require success and the row, leave stderr in $err
    err="$("$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$1.md" 2>&1 >/dev/null)" || fail "advisory-warn: add-stage refused $1: $err"
    grep -Fq "$1" "$repo/state/state.yaml" || fail "advisory-warn: $1 is not in the queue"
  }
  warned() { [[ "$(grep -c '^WARN card-test: ' <<<"$err")" == 1 ]] && grep -E '^WARN card-test: ' <<<"$err" | grep -Fq "$1"; }
  admit 31-fresh
  ! grep -q 'card-test' <<<"$err" || fail "advisory-warn: a fresh, FAIL-free receipt still warns: $err"
  admit 34-failed; warned 34-failed || fail "advisory-warn: a receipt with a FAIL gives no single WARN line: $err"
  printf '\nEdited after its test.\n' >>"$repo/stage-cards/32-edited.md"
  admit 32-edited; warned 32-edited || fail "advisory-warn: a card changed since its test gives no single WARN line: $err"
  printf 'later\n' >"$repo/later.txt"; commit later
  admit 33-moved; warned 33-moved || fail "advisory-warn: a receipt from an older base gives no single WARN line: $err"
  admit 35-unchecked; warned 35-unchecked || fail "advisory-warn: a card with no receipt gives no single WARN line: $err"
  plain="$scratch/advisory-warn/plain"; mkdir -p "$plain/state" "$scratch/advisory-warn/cards"
  printf '{"current_stage":null,"stages":[]}\n' >"$plain/state/state.yaml"
  cp "$repo/stage-cards/31-fresh.md" "$scratch/advisory-warn/cards/36-external.md"
  err="$("$root/scripts/add-stage.sh" "$plain" "$scratch/advisory-warn/cards/36-external.md" 2>&1 >/dev/null)" \
    || fail "advisory-warn: a card outside a non-Git repo is refused: $err"
  warned 36-external || fail "advisory-warn: a non-Git repo gives no single WARN line: $err"
  printf 'PASS advisory-warn\n'
fi

if run_case docs-and-skills; then
  for f in skills/autometta-card-review/SKILL.md skills/autometta-oracle/SKILL.md skills/autometta-run-design/SKILL.md; do
    grep -q 'card-test' "$root/$f" || fail "docs-and-skills: $f does not name card-test"
    grep -q '## Checks' "$root/$f" || fail "docs-and-skills: $f does not name the ## Checks section"
    grep -qi 'named risk' "$root/$f" || fail "docs-and-skills: $f does not say extra preparation needs a named risk"
  done
  ! grep -q 'green against a throwaway' "$root/skills/autometta-oracle/SKILL.md" \
    || fail "docs-and-skills: the oracle skill's description still requires a throwaway reference"
  for f in docs/dispatch-contract.md docs/runbook.md templates/orchestrator-checklist.md; do
    grep -q 'card-test' "$root/$f" || fail "docs-and-skills: $f does not name card-test"
  done
  grep -q '## Checks' "$root/docs/dispatch-contract.md" || fail "docs-and-skills: docs/dispatch-contract.md does not describe ## Checks"
  ! grep -q 'detached scratch worktree' "$root/templates/orchestrator-checklist.md" \
    || fail "docs-and-skills: the orchestrator checklist still asks for a reference in a scratch worktree"
  grep -Fq -- '- [ ] **Oracle proof.**' "$root/templates/orchestrator-checklist.md" \
    || fail "docs-and-skills: the checklist lost its Oracle proof item"
  printf 'PASS docs-and-skills\n'
fi
[[ "$matched" == true ]] || fail "unknown case: $only"
# AUTOMETTA-CONTRACT-END

printf 'PASS: 222-card-test\n'
