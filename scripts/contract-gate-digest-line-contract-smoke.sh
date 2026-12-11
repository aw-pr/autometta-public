#!/usr/bin/env bash
# Frozen contract for stage card 267. The contract-test gate reads a card's
# declared digest from its Contract test metadata line only, never from a
# prose example elsewhere in the card; the staged gate does not judge a
# change that only flips a file's mode; and --verify-card reports the named
# oracle's own result apart from other files' freeze violations while its
# exit status still binds the whole tree.
#
# Every case drives the real scripts/check-contract-test-gate.sh in a
# throwaway git repository. Nothing is stood in.
#
# Usage: contract-gate-digest-line-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap '[[ -n "${KEEP_SCRATCH:-}" ]] || rm -rf "$scratch"' EXIT
only="${1:-}"
case_name=setup
fail() { printf 'FAIL: 267-contract-gate-reads-the-right-digest: %s: %s\n' "$case_name" "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/267-contract-gate-reads-the-right-digest.md
case "$only" in
  ""|prose_example_passes|prose_only_refused|duplicate_field_refused|prefixed_value_refused|prose_in_section_ignored|no_section_card|mode_only_skipped|mode_and_content_judged|frozen_block_refused|no_digest_line_refused|staged_card_content|none_marker_reads_metadata|verify_card_labels_others|verify_card_oracle_fails|landing_with_base) ;;
  *) fail "unknown case: $only" ;;
esac
export HOME="$scratch/user" GIT_CEILING_DIRECTORIES="$scratch"
export AUTOMETTA_HOME="$scratch/controller-home" PHAT_CONTROLLER_HOME="$scratch/controller-home"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@local GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@local
mkdir -p "$HOME" "$AUTOMETTA_HOME"
run_case() { [[ -z "$only" || "$only" == "$1" ]] && { case_name="$1"; return 0; } || return 1; }

checker="$root/scripts/check-contract-test-gate.sh"
mark_begin="AUTOMETTA-CONTRACT-""BEGIN"
mark_end="AUTOMETTA-CONTRACT-""END"
mark_none="AUTOMETTA-CONTRACT-""NONE"
zero_digest="sha256:$(printf '0%.0s' $(seq 1 64))"
card_rel=stage-cards/70-fixture.md
test_rel=scripts/fixture-contract-smoke.sh

new_repo() {
  repo="$scratch/$case_name"
  mkdir -p "$repo/stage-cards" "$repo/scripts"
  git -C "$repo" init -q
  git -C "$repo" config core.fileMode true
  printf 'fixture\n' >"$repo/README"
  git -C "$repo" add README && git -C "$repo" commit -qm root
}
commit_all() { git -C "$repo" add -A && git -C "$repo" commit -qm "${1:-fixture}"; }

# write_smoke <path> <owner-card> <assertion line>
write_smoke() {
  printf '#!/usr/bin/env bash\n# %s card=%s\n%s\n# %s\n' "$mark_begin" "$2" "$3" "$mark_end" >"$repo/$1"
}
digest_of() { (cd "$repo" && bash "$checker" print "$1"); }

# write_card <path> <test> <digest line or empty> <deliverable prose>
# The prose line in Deliverables is card 249's shape: it quotes an example
# digest form ahead of the Contract test section.
write_card() {
  {
    printf '# Stage card 70: fixture\n\n## Deliverables\n\n'
    printf '1. %s\n' "$4"
    printf '\n## Contract test\n\n- **Test file:** `%s`\n' "$2"
    [[ -z "$3" ]] || printf '%s\n' "$3"
    printf '\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n'
  } >"$repo/$1"
}
example_prose='Also add `queued_assertions_digest`, the card'"'"'s declared `sha256:<hex>` Assertions digest, or `null` when Test file is `None`.'

# gate <args...>: run the real checker in the fixture repo.
gate() {
  out="$scratch/$case_name.out"; err="$scratch/$case_name.err"; rc=0
  (cd "$repo" && bash "$checker" "$@") >"$out" 2>"$err" </dev/null || rc=$?
}
expect_rc() { # label want
  [[ "$rc" == "$2" ]] || fail "$1: exit $rc, want $2: $(tr '\n' ' ' <"$err")"
}
expect_refused() { # label path
  [[ "$rc" != 0 && "$rc" != 2 ]] || fail "$1: exit $rc, want a refusal: $(tr '\n' ' ' <"$err")"
  grep -F -- "$2" "$err" | grep -q '^contract-gate: ' || fail "$1: no contract-gate line names $2: $(tr '\n' ' ' <"$err")"
}
no_line_names() { # label path
  if grep -F -- "$2" "$err" >/dev/null; then fail "$1: a line names $2: $(grep -F -- "$2" "$err" | tr '\n' ' ')"; fi
}

# A correct card with a matching oracle, committed.
correct_fixture() {
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`$(digest_of "$test_rel")\`" "$example_prose"
  commit_all seed
}

if run_case prose_example_passes; then
  correct_fixture
  printf '# scaffolding outside the frozen block\n' >>"$repo/$test_rel"
  git -C "$repo" add "$test_rel"
  gate --staged
  expect_rc "--staged on a correct card whose prose quotes sha256:<hex>" 0
  no_line_names "--staged on a correct card" "sha256:<hex>"
  gate --worktree
  expect_rc "--worktree on the same tree" 0
  gate --verify-card "$repo/$card_rel"
  expect_rc "--verify-card on the same card" 0
  printf 'PASS prose_example_passes\n'
fi

if run_case prose_only_refused; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  real="$(digest_of "$test_rel")"
  write_card "$card_rel" "$test_rel" "" "Record the Assertions digest as \`$real\` once the test is frozen."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged with the right digest only in prose" "$test_rel"
  gate --worktree
  expect_refused "--worktree with the right digest only in prose" "$test_rel"
  printf 'PASS prose_only_refused\n'
fi

if run_case duplicate_field_refused; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  real="$(digest_of "$test_rel")"
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`$real\`
- **Assertions digest:** \`$zero_digest\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged with two digest lines, the right one first" "$test_rel"
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`$real\`" "Fixture."
  printf '\n## Contract test\n\n- **Test file:** `%s`\n- **Assertions digest:** `%s`\n' "$test_rel" "$zero_digest" >>"$repo/$card_rel"
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged with two Contract test sections, the right digest first" "$test_rel"
  printf 'PASS duplicate_field_refused\n'
fi

if run_case prefixed_value_refused; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  real="$(digest_of "$test_rel")"
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** see \`$real\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged with a prefixed digest value" "$test_rel"
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`sha256:${real:7:8}\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged with a short digest value" "$test_rel"
  printf 'PASS prefixed_value_refused\n'
fi

if run_case prose_in_section_ignored; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  write_card "$card_rel" "$test_rel" "The Assertions digest below replaces \`$zero_digest\`.
- **Assertions digest:** \`$(digest_of "$test_rel")\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_rc "--staged with a prose line above the digest line in the section" 0
  gate --worktree
  expect_rc "--worktree with a prose line above the digest line in the section" 0
  printf 'PASS prose_in_section_ignored\n'
fi

# A card with no Contract test section (card 129's fixture shape) declares
# its digest on a bare metadata line.
if run_case no_section_card; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  real="$(digest_of "$test_rel")"
  printf '# Fixture card\n\n1. %s\n\n- **Test file:** `%s`\n- **Assertions digest:** `%s`\n' "$example_prose" "$test_rel" "$real" >"$repo/$card_rel"
  git -C "$repo" add -A
  gate --staged
  expect_rc "--staged on a card with no Contract test section" 0
  gate --worktree
  expect_rc "--worktree on a card with no Contract test section" 0
  printf '# Fixture card\n\n1. %s\n\n- **Test file:** `%s`\n- **Assertions digest:** `%s`\n' "Fixture." "$test_rel" "$zero_digest" >"$repo/$card_rel"
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged on a stale card with no Contract test section" "$test_rel"
  printf 'PASS no_section_card\n'
fi

if run_case mode_only_skipped; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`$zero_digest\`" "Fixture."
  commit_all "seed with a stale digest"
  git -C "$repo" update-index --chmod=+x "$test_rel"
  [[ "$(git -C "$repo" diff --cached --raw -- "$test_rel" | awk '{print $1 $2}')" == ":100644100755" ]] \
    || fail "setup: the staged change is not a mode-only flip"
  gate --staged
  expect_rc "--staged with a mode-only change as the whole change set" 2
  no_line_names "--staged with a mode-only change" "$test_rel"
  other=scripts/other-contract-smoke.sh other_card=stage-cards/71-other.md
  write_smoke "$other" "$other_card" 'test 1 = 1'
  write_card "$other_card" "$other" "- **Assertions digest:** \`$(digest_of "$other")\`" "Fixture."
  git -C "$repo" add "$other" "$other_card"
  gate --staged
  expect_rc "--staged with a mode-only change beside a correct new oracle" 0
  no_line_names "--staged beside a correct new oracle" "$test_rel"
  printf 'PASS mode_only_skipped\n'
fi

if run_case mode_and_content_judged; then
  correct_fixture
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = changed'
  git -C "$repo" add "$test_rel"
  git -C "$repo" update-index --chmod=+x "$test_rel"
  [[ "$(git -C "$repo" diff --cached --raw -- "$test_rel" | awk '{print $2}')" == 100755 ]] \
    || fail "setup: the staged change does not flip the mode"
  gate --staged
  expect_refused "--staged with a changed frozen block and a mode flip" "$test_rel"
  printf 'PASS mode_and_content_judged\n'
fi

if run_case frozen_block_refused; then
  correct_fixture
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = changed'
  gate --worktree
  expect_refused "--worktree with a changed frozen block" "$test_rel"
  gate --verify-card "$repo/$card_rel"
  [[ "$rc" != 0 ]] || fail "--verify-card with a changed frozen block: exit 0"
  git -C "$repo" add "$test_rel"
  gate --staged
  expect_refused "--staged with a changed frozen block" "$test_rel"
  printf 'PASS frozen_block_refused\n'
fi

if run_case no_digest_line_refused; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  write_card "$card_rel" "$test_rel" "" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged with no digest line on the card" "$test_rel"
  gate --worktree
  expect_refused "--worktree with no digest line on the card" "$test_rel"
  printf 'PASS no_digest_line_refused\n'
fi

if run_case staged_card_content; then
  new_repo
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = ok'
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`$(digest_of "$test_rel")\`" "Fixture."
  git -C "$repo" add -A
  write_card "$card_rel" "$test_rel" "- **Assertions digest:** \`$zero_digest\`" "Fixture."
  gate --staged
  expect_rc "--staged reads the staged card, not the edited working copy" 0
  git -C "$repo" add "$card_rel"
  gate --staged
  expect_refused "--staged once the stale card is staged" "$test_rel"
  printf 'PASS staged_card_content\n'
fi

if run_case none_marker_reads_metadata; then
  new_repo
  none_rel=scripts/optout-smoke.sh
  printf '#!/usr/bin/env bash\n# %s reason=regression-suite\nexit 0\n' "$mark_none" >"$repo/$none_rel"
  write_card "$card_rel" "$none_rel" "- **Assertions digest:** None" "Quote the form \`$zero_digest\` as an Assertions digest example."
  git -C "$repo" add -A
  gate --staged
  expect_rc "--staged on an opt-out smoke whose card declares None and quotes a digest in prose" 0
  write_card "$card_rel" "$none_rel" "- **Assertions digest:** \`$zero_digest\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged on an opt-out smoke whose card declares a digest" "$none_rel"
  write_card "$card_rel" "$none_rel" "- **Assertions digest:** \`sha256:deadbeef\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged on an opt-out smoke whose card declares a malformed digest" "$none_rel"
  write_card "$card_rel" "$none_rel" "- **Assertions digest:** None
- **Assertions digest:** \`$zero_digest\`" "Fixture."
  git -C "$repo" add -A
  gate --staged
  expect_refused "--staged on an opt-out smoke whose card declares None and then a digest" "$none_rel"
  printf 'PASS none_marker_reads_metadata\n'
fi

if run_case verify_card_labels_others; then
  correct_fixture
  draft=scripts/draft-smoke.sh
  printf '#!/usr/bin/env bash\necho another chat draft\n' >"$repo/$draft"
  printf '#!/usr/bin/env bash\n# %s card=stage-cards/72-draft.md\necho open block\n' "$mark_begin" >"$repo/scripts/open-draft-smoke.sh"
  printf '#!/usr/bin/env bash\n# %s card=stage-cards/72-draft.md\n# %s\n# %s card=stage-cards/72-draft.md\n# %s\n' \
    "$mark_begin" "$mark_end" "$mark_begin" "$mark_end" >"$repo/scripts/twice-draft-smoke.sh"
  gate --verify-card "$repo/$card_rel"
  [[ "$rc" != 0 ]] || fail "--verify-card exited 0 with another file in violation"
  cat "$out" "$err" | grep '^contract-gate: ' | grep -F 'named oracle' | grep -F -- "$test_rel" | grep -q 'PASS' \
    || fail "no contract-gate line reports the named oracle $test_rel as PASS: $(cat "$out" "$err" | tr '\n' ' ')"
  grep -F -- "$draft" "$err" >/dev/null || fail "the other file's violation is not printed: $(tr '\n' ' ' <"$err")"
  if grep -F -- "$draft" "$err" | grep -vF 'not the named oracle' >/dev/null; then
    fail "a line about $draft is not labelled 'not the named oracle': $(grep -F -- "$draft" "$err" | tr '\n' ' ')"
  fi
  unlabelled="$(grep -v 'not the named oracle' "$err" | grep -v 'freeze violation(s)' | grep -vE 'named oracle.*PASS' || true)"
  [[ -z "$unlabelled" ]] || fail "a line about another file is not labelled 'not the named oracle': $(tr '\n' ' ' <<<"$unlabelled")"
  grep -F 'more than one frozen block' "$err" | grep -qF 'not the named oracle' \
    || fail "the two-block draft's violation, which names no path, is not printed with the label: $(tr '\n' ' ' <"$err")"
  grep -F 'scripts/open-draft-smoke.sh' "$err" | grep -qF 'not the named oracle' \
    || fail "the unterminated draft's violation is not printed with the label: $(tr '\n' ' ' <"$err")"
  if grep -v '^contract-gate: ' "$err" >/dev/null; then
    fail "a stderr line lacks the contract-gate: prefix: $(grep -v '^contract-gate: ' "$err" | tr '\n' ' ')"
  fi
  if grep -F 'combined card and worktree check PASS' "$out" "$err" >/dev/null; then
    fail "the combined PASS line was printed on a refusal"
  fi
  gate --worktree
  expect_refused "--worktree on the same tree" "$draft"
  printf 'PASS verify_card_labels_others\n'
fi

if run_case verify_card_oracle_fails; then
  correct_fixture
  printf '#!/usr/bin/env bash\necho another chat draft\n' >"$repo/scripts/draft-smoke.sh"
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = changed'
  gate --verify-card "$repo/$card_rel"
  [[ "$rc" != 0 ]] || fail "--verify-card exited 0 with its own oracle changed"
  if cat "$out" "$err" | grep -F 'named oracle' | grep -q 'PASS'; then
    fail "a line reports the named oracle as PASS when its digest does not match: $(cat "$out" "$err" | tr '\n' ' ')"
  fi
  printf 'PASS verify_card_oracle_fails\n'
fi

if run_case landing_with_base; then
  correct_fixture
  other=scripts/other-contract-smoke.sh other_card=stage-cards/71-other.md
  write_smoke "$other" "$other_card" 'test 1 = 1'
  write_card "$other_card" "$other" "- **Assertions digest:** \`$(digest_of "$other")\`" "Fixture."
  commit_all "second card"
  base="$(git -C "$repo" rev-parse HEAD)"
  printf 'unrelated\n' >"$repo/notes.txt"
  commit_all "candidate: unrelated change"
  gate --verify-card "$repo/$card_rel" --base "$base"
  expect_rc "--verify-card --base on a clean candidate" 0
  write_smoke "$other" "$other_card" 'test 1 = 2'
  commit_all "candidate: another card's frozen block"
  gate --verify-card "$repo/$card_rel" --base "$base"
  expect_refused "--verify-card --base with another card's frozen block changed" "$other"
  grep -F -- "$other" "$err" | grep -qF 'not the named oracle' \
    || fail "--verify-card --base: the other card's violation is not labelled: $(tr '\n' ' ' <"$err")"
  git -C "$repo" reset -q --hard "$base"
  write_smoke "$test_rel" "$card_rel" 'test "$(printf ok)" = changed'
  commit_all "candidate: the named oracle's frozen block"
  gate --verify-card "$repo/$card_rel" --base "$base"
  [[ "$rc" != 0 ]] || fail "--verify-card --base with the named oracle's frozen block changed: exit 0"
  printf 'PASS landing_with_base\n'
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 267-contract-gate-reads-the-right-digest\n'
