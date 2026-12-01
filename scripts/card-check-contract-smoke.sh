#!/usr/bin/env bash
# Frozen contract test for stage card 191: strict lint, queue insertion and
# the installed contract checker agree on a card, and free prose never
# decides admission.
set -euo pipefail
IFS=$'\n\t'
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 191: %s\n' "$1" >&2; exit 1; }
marker_begin="AUTOMETTA-CONTRACT-""BEGIN"
marker_end="AUTOMETTA-CONTRACT-""END"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/191-one-card-check-at-lint-and-queue.md
lint="$root/scripts/card-lint.sh"
insert="$root/scripts/add-stage.sh"
gate="$root/scripts/check-contract-test-gate.sh"
repo="$tmp/repo"
mkdir -p "$repo/stage-cards" "$repo/src" "$repo/tests" "$repo/state"
git -C "$repo" init -q
printf 'echo existing\n' >"$repo/src/existing.sh"
printf '{"current_stage":null,"stages":[]}\n' >"$repo/state/state.yaml"
sentinel="$tmp/oracle-ran"

make_test() { # id owner-card-id
  {
    printf '#!/usr/bin/env bash\n'
    printf '# %s card=stage-cards/%s.md\n' "$marker_begin" "$2"
    printf 'touch %s\nexit 99\n' "$sentinel"
    printf '# %s\n' "$marker_end"
  } >"$repo/tests/$1-smoke.sh"
}
digest_of() { "$gate" print "$repo/tests/$1-smoke.sh"; }

# card <id> <extra-metadata> <contract-section> <acceptance> <concern> <deliverable-2>
card() {
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$1"
    printf '%s\n' '- **Authored:** 2026-11-26' \
      '- **Orchestrator:** Claude Smoke <claude-smoke@local>' \
      '- **Worker:** Codex GPT-6.2 Sol <gpt-6-2-sol@local>' \
      '- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>' \
      '- **Base branch:** dev' "- **Run branch:** autometta/$1" \
      '- **Dispatch:** serial' '- **Pairing rationale:** cross-family fixture.' \
      '- **Open decisions:** none'
    [ -z "$2" ] || printf '%s\n' "$2"
    printf '\n## Surfacing concern\n\n%s\n' "${5:-Fixture.}"
    printf '\n## Objective\n\nPrint a greeting.\n\n## Inputs\n\n- `src/existing.sh`\n'
    printf '\n## Deliverables\n\n1. Print the greeting.\n'
    [ -z "${6:-}" ] || printf '2. %s\n' "$6"
    printf '\n## Acceptance criteria\n\n1. %s\n' "${4:-The greeting prints.}"
    printf '\n## Contract test\n\n%s\n' "$3"
    printf '\n## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n'
  } >"$repo/stage-cards/$1.md"
}
oracle_section() { # test-id digest-line
  printf -- '- **Test file:** tests/%s-smoke.sh\n%s' "$1" "$2"
}

admitted() { # id
  local c="$repo/stage-cards/$1.md" out
  out="$("$lint" --strict "$c" 2>&1)" || fail "$1: strict lint refused an admissible card: $out"
  out="$("$insert" "$repo" "$c" 2>&1)" || fail "$1: queue insertion refused an admissible card: $out"
  yq -e ".stages[] | select(.id == \"$1\")" "$repo/state/state.yaml" >/dev/null \
    || fail "$1: insertion exited 0 without queueing the card"
}
refused() { # id check [contract]
  local c="$repo/stage-cards/$1.md" out rc before after
  before="$(shasum -a 256 "$repo/state/state.yaml")"
  set +e; out="$("$lint" --strict "$c" 2>&1)"; rc=$?; set -e
  [ "$rc" = 1 ] || fail "$1: strict lint exit $rc, want 1: $out"
  printf '%s\n' "$out" | grep -Eq "^card-lint: ERROR .*/$1\.md: $2: " \
    || fail "$1: strict lint does not report '$2': $out"
  [ "$(printf '%s\n' "$out" | grep -c '^card-lint: ERROR ')" = 1 ] \
    || fail "$1: strict lint reports more than the one '$2' finding: $out"
  set +e; out="$("$insert" "$repo" "$c" 2>&1)"; rc=$?; set -e
  [ "$rc" != 0 ] || fail "$1: queue insertion admitted a card strict lint refuses"
  after="$(shasum -a 256 "$repo/state/state.yaml")"
  [ "$before" = "$after" ] || fail "$1: a refused insertion changed the queue"
  if [ "${3:-}" = contract ]; then
    git -C "$repo" add -A
    git -C "$repo" -c user.name=smoke -c user.email=smoke@local commit -qm "fixture $1"
    set +e; (cd "$repo" && "$gate" --verify-card "$c" >/dev/null 2>&1); rc=$?; set -e
    [ "$rc" != 0 ] || fail "$1: the installed checker accepted a card lint and insertion refuse"
  fi
}

# Valid card with a real oracle and declared worker evidence capture: both
# admit it, the checker agrees, and nothing executes the test body.
make_test 10-valid 10-valid
card 10-valid '- **Evidence capture:** worker' \
  "$(oracle_section 10-valid "- **Assertions digest:** \`$(digest_of 10-valid)\`")"
git -C "$repo" add -A
git -C "$repo" -c user.name=smoke -c user.email=smoke@local commit -qm fixture
(cd "$repo" && "$gate" --verify-card "$repo/stage-cards/10-valid.md" >/dev/null 2>&1) \
  || fail "10-valid: the installed checker refused the valid fixture"
admitted 10-valid
before="$(shasum -a 256 "$repo/state/state.yaml")"
"$insert" "$repo" "$repo/stage-cards/10-valid.md" >/dev/null 2>&1 || fail "10-valid: repeat insertion exited non-zero"
[ "$before" = "$(shasum -a 256 "$repo/state/state.yaml")" ] || fail "10-valid: repeat insertion changed the queue"
[ ! -e "$sentinel" ] || fail "admission or lint executed a contract test body"

# Contract declarations: the three entry points refuse the same cards.
make_test 11-prefixed 11-prefixed
card 11-prefixed '' "$(oracle_section 11-prefixed "- **Assertions digest:** see \`$(digest_of 11-prefixed)\`")"
refused 11-prefixed contract-test contract
make_test 12-twice 12-twice
card 12-twice '' "$(oracle_section 12-twice "- **Assertions digest:** \`$(digest_of 12-twice)\`
- **Assertions digest:** \`sha256:$(printf '0%.0s' $(seq 1 64))\`")"
refused 12-twice contract-test contract
make_test 13-stale 13-stale
card 13-stale '' "$(oracle_section 13-stale "- **Assertions digest:** \`sha256:$(printf '0%.0s' $(seq 1 64))\`")"
refused 13-stale contract-test contract
make_test 14-owner 99-someone-else
card 14-owner '' "$(oracle_section 14-owner "- **Assertions digest:** \`$(digest_of 14-owner)\`")"
refused 14-owner contract-test contract
card 15-missing '' "$(oracle_section 15-missing "- **Assertions digest:** \`sha256:$(printf '0%.0s' $(seq 1 64))\`")"
refused 15-missing contract-test contract

# Dependency metadata and the evidence-capture line.
card 16-mixed '- **Gate:** queue-empty
- **Depends on:** 10-valid' '- **Test file:** None'
refused 16-mixed dependency-metadata
card 17-capture '- **Evidence capture:** verifier' '- **Test file:** None'
refused 17-capture evidence-capture

# Prose never decides admission, at either entry point.
card 20-must-save '' '- **Test file:** None' \
  'The verifier must save a screenshot to the stage UAT directory and describe it in the report.'
out="$("$lint" --strict "$repo/stage-cards/20-must-save.md" 2>&1)" || fail "20-must-save: prose refused by lint: $out"
printf '%s\n' "$out" | grep -Eq '^card-lint: NOTE .*/20-must-save\.md: evidence-capture: ' \
  || fail "20-must-save: no advisory evidence-capture NOTE: $out"
admitted 20-must-save
card 21-quoted '' '- **Test file:** None' '' \
  'The old card said: the verifier opens the page. It saves screenshots under `state/uat/71/`.'
admitted 21-quoted
card 22-unused '' '- **Test file:** None' '' '' 'Remove the stale reference to `tests/unused.sh` from the notes.'
admitted 22-unused

# Legacy contract forms stay admissible.
card 30-none-line '' '- **Test file:** None'
admitted 30-none-line
card 31-none-word '' 'None'
admitted 31-none-word
card 32-no-section '' ''
python3 -I - "$repo/stage-cards/32-no-section.md" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r"\n## Contract test\n\n\n", "\n", s)
open(p, "w").write(s)
PY
! grep -q '## Contract test' "$repo/stage-cards/32-no-section.md" || fail "32-no-section fixture still has the section"
out="$("$insert" "$repo" "$repo/stage-cards/32-no-section.md" 2>&1)" || fail "32-no-section: insertion refused a legacy card with no Contract test section: $out"
yq -e '.stages[] | select(.id == "32-no-section")' "$repo/state/state.yaml" >/dev/null \
  || fail "32-no-section: insertion exited 0 without queueing the card"
set +e; out="$("$lint" --strict "$repo/stage-cards/32-no-section.md" 2>&1)"; rc=$?; set -e
[ "$rc" = 1 ] && printf '%s\n' "$out" | grep -Eq '^card-lint: ERROR .*/32-no-section\.md: headings: ' \
  || fail "32-no-section: strict lint no longer reports the missing Contract test heading: $out"
# AUTOMETTA-CONTRACT-END
echo 'PASS: 191 one card check at lint and queue'
