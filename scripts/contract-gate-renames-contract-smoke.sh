#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 275-contract-gate-renames: %s %s: %s\n' "$case_name" "$mode" "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/275-contract-gate-renames.md
checker="$root/scripts/check-contract-test-gate.sh"
begin="AUTOMETTA-CONTRACT-""BEGIN"
end="AUTOMETTA-CONTRACT-""END"
none="AUTOMETTA-CONTRACT-""NONE"
old=scripts/old-contract-smoke.sh
new=scripts/new-contract-smoke.sh
owner=stage-cards/01-original.md
other=stage-cards/02-other.md
other_smoke=scripts/other-contract-smoke.sh
cases=(clean modified committed stale_path pure missing_owner edited amended rebound missing_end opt_out stripped split_view)
modes=(--staged --worktree)

# Ignore hooks, templates, and Git settings from the caller.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@local
export GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@local
export LC_ALL=C

write_card() {
  printf '## Contract test\n\n- **Test file:** `%s`\n- **Assertions digest:** `%s`\n' "$2" "$3" >"$1"
}

write_smoke() {
  local line
  {
    printf '#!/usr/bin/env bash\n'
    for ((line=1; line<=32; line++)); do
      printf '# Shared fixture line %02d preserves Git similarity after small edits.\n' "$line"
    done
    printf '# %s card=%s\n[[ 7 -eq %s ]]\n# %s\n' "$begin" "$2" "$3" "$end"
  } >"$1"
}

fixture() {
  local original_digest other_digest
  mkdir -p scripts stage-cards
  git init -q --template=
  git config diff.renames true
  write_smoke "$old" "$owner" 7
  write_smoke "$other_smoke" "$other" 8
  original_digest="$(bash "$checker" print "$old")"
  other_digest="$(bash "$checker" print "$other_smoke")"
  [[ "$original_digest" != "$other_digest" ]] || fail "fixture assertions hash identically"
  write_card "$owner" "$old" "$original_digest"
  write_card "$other" "$other_smoke" "$other_digest"
  git add -- scripts stage-cards
  git commit -qm fixture
}

expect_gate() {
  local expected="$1" fragment="${2:-}" status=0 output violations path="$new"
  output="$(bash "$checker" "$mode" 2>&1)" || status=$?
  [[ "$status" == "$expected" ]] || fail "expected exit $expected, got $status: $output"
  if [[ "$expected" == 0 ]]; then
    [[ -z "$output" ]] || fail "unexpected diagnostics: $output"
  elif [[ "$expected" == 1 ]]; then
    violations="$(printf '%s\n' "$output" | awk '/^contract-gate: / { count++ } END { print count+0 }')"
    if [[ "$case_name" == modified ]]; then path="$old"; fi
    [[ "$violations" == 2 && "$output" == *"$path:"* && "$output" == *"$fragment"* &&
       "$output" == *"1 contract-test freeze violation(s)"* ]] ||
      fail "expected one violation containing [$fragment]: $output"
  else
    [[ "$output" == *"$fragment"* ]] || fail "expected no-op diagnostic: $output"
  fi
}

check_rename() {
  local kind="$1" diff
  if [[ "$mode" == --staged ]]; then
    diff="$(git diff --cached --name-status -M --diff-filter=R)"
  else
    diff="$(git diff HEAD --name-status -M --diff-filter=R)"
  fi
  [[ "$diff" == R*$'\t'"$old"$'\t'"$new" ]] || fail "Git did not detect the expected rename: $diff"
  case "$kind" in
    pure) [[ "$diff" == R100$'\t'* ]] || fail "expected R100: $diff" ;;
    edited) [[ "$diff" != R100$'\t'* ]] || fail "expected a content edit: $diff" ;;
  esac
}

run_case() (
  local expected=1 fragment="$new:" rename=edited
  mkdir "$scratch/$case_name-${mode#--}"
  cd "$scratch/$case_name-${mode#--}"
  fixture
  case "$case_name" in
    clean)
      if [[ "$mode" == --staged ]]; then
        expect_gate 2 'no staged files to inspect'
      else
        expect_gate 2 'no relevant changed files to inspect'
      fi
      return
      ;;
    committed)
      [[ "$mode" == --worktree ]] || return 0
      base="$(git rev-parse HEAD)"
      git mv -- "$old" "$new"
      write_smoke "$new" "$owner" 8
      git add -- "$new"
      check_rename edited
      git commit -qm move
      local rc=0 output
      output="$(bash "$checker" --verify-card "$other" --base "$base" 2>&1)" || rc=$?
      [[ "$rc" == 1 && "$output" == *"named oracle $other_smoke PASS"* &&
         "$output" == *"$new:"* && "$output" == *"1 contract-test freeze violation(s)"* ]] ||
        fail "committed rename must fail apart from the named oracle: $rc $output"
      return
      ;;
    modified)
      write_smoke "$old" "$owner" 8
      git add -- "$old"
      expect_gate 1 "$old: frozen assertions changed"
      return
      ;;
  esac

  git mv -- "$old" "$new"
  case "$case_name" in
    stale_path) rename=pure ;;
    pure)
      write_card "$owner" "$new" "$(bash "$checker" print "$new")"
      git add -- "$owner"
      expected=0
      rename=pure
      ;;
    missing_owner)
      git rm -q -- "$owner"
      rename=pure
      fragment="$new: card $owner does not exist"
      ;;
    edited)
      write_smoke "$new" "$owner" 8
      fragment="assertions changed"
      ;;
    amended)
      write_smoke "$new" "$owner" 8
      write_card "$owner" "$new" "$(bash "$checker" print "$new")"
      expected=0
      ;;
    rebound)
      write_smoke "$new" "$other" 8
      write_card "$other" "$new" "$(bash "$checker" print "$new")"
      git add -- "$other"
      ;;
    missing_end)
      sed '$d' "$new" > truncated
      mv truncated "$new"
      fragment="$new: no $end marker"
      ;;
    opt_out)
      printf '# %s reason=fixture\n' "$none" >>"$new"
      fragment="$new: cannot carry both"
      ;;
    stripped)
      awk -v marker="$begin" 'index($0, marker) { exit } { print }' "$new" > stripped-smoke
      printf '# %s reason=fixture\n' "$none" >>stripped-smoke
      mv stripped-smoke "$new"
      ;;
    split_view)
      write_card "$owner" "$new" "$(bash "$checker" print "$new")"
      git add -- "$owner"
      write_smoke "$new" "$owner" 8
      if [[ "$mode" == --staged ]]; then
        expected=0
        rename=pure
      fi
      ;;
  esac
  case "$case_name" in
    amended) git add -- "$new" "$owner" ;;
    split_view) ;;
    *) git add -- "$new" ;;
  esac
  check_rename "$rename"
  expect_gate "$expected" "$fragment"
)

selected=0
for case_name in "${cases[@]}"; do
  [[ -z "${1:-}" || "$1" == "$case_name" ]] || continue
  for mode in "${modes[@]}"; do
    [[ -z "${2:-}" || "$2" == "$mode" ]] || continue
    selected=1
    run_case
  done
done
[[ "$selected" == 1 ]] || fail 'unknown case or mode'
# AUTOMETTA-CONTRACT-END

printf 'PASS: 275-contract-gate-renames\n'
