#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=regression suite; no stage card freezes it
#
# scripts/monitoring/check-public-mirror.sh on a throwaway fixture repo: a lag
# or a clean forge PR merge is OK, anything carrying content is divergence.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check="$root/scripts/monitoring/check-public-mirror.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@example.invalid
export GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@example.invalid

repo="$tmp/repo"
git init -q -b dev "$repo"
cd "$repo"
commit() { printf '%s\n' "$1" > "$1.txt"; git add "$1.txt"; git commit -q -m "$1"; git rev-parse HEAD; }

base="$(commit one)"
two="$(commit two)"
three="$(commit three)"

forge_merge() {
  # A forge PR merge: first parent the old main, second the PR head, tree = head's.
  git commit-tree "$2^{tree}" -p "$1" -p "$2" -m "Merge pull request #$3 from org/publish"
}

fails=0
expect() {
  local want="$1" label="$2" publish="$3" main="$4" out rc
  git update-ref refs/remotes/origin/publish "$publish"
  git update-ref refs/remotes/public/main "$main"
  set +e
  out="$(bash "$check" --repo-root "$repo" --no-fetch 2>&1)"
  rc=$?
  set -e
  if [[ "$rc" == "$want" ]]; then
    printf '  PASS: %s (exit %s)\n' "$label" "$rc"
  else
    printf '  FAIL: %s (expected exit %s, got %s)\n%s\n' "$label" "$want" "$rc" "$out"
    fails=$((fails + 1))
  fi
}

merge1="$(forge_merge "$base" "$two" 1)"
expect 0 "in sync" "$three" "$three"
expect 0 "public/main behind publish" "$three" "$base"
expect 0 "one clean PR merge not yet absorbed" "$two" "$merge1"

git checkout -q -b later "$merge1"
four="$(commit four)"
merge2="$(forge_merge "$merge1" "$four" 2)"
expect 0 "an absorbed merge with new publish work on top" "$four" "$merge1"
expect 0 "two clean PR merges, none absorbed" "$four" "$merge2"
git update-ref refs/remotes/origin/publish "$four"
git update-ref refs/remotes/public/main "$merge2"
hint="$(bash "$check" --repo-root "$repo" --no-fetch 2>&1 || true)"
if [[ "$hint" == *"absorb them:"* ]]; then
  echo "  PASS: a merge that descends from publish is offered for absorbing"
else
  echo "  FAIL: no absorb hint for a merge that descends from publish"; fails=$((fails + 1))
fi

git checkout -q dev
extra_tree="$(git -C "$repo" mktree < <(git ls-tree "$two"; printf '100644 blob %s\textra.txt\n' "$(printf 'x\n' | git hash-object -w --stdin)"))"
dirty="$(git commit-tree "$extra_tree" -p "$base" -p "$two" -m "Merge pull request #3 with an edit")"
expect 1 "a merge that changes content" "$two" "$dirty"

direct="$(git commit-tree "$two^{tree}" -p "$merge1" -m "direct commit on main")"
expect 1 "a non-merge commit on public/main" "$two" "$direct"

git checkout -q --orphan stray
git rm -rqf . >/dev/null
stray="$(commit stray)"
git checkout -q dev
foreign_head="$(git commit-tree "$stray^{tree}" -p "$base" -p "$stray" -m "Merge pull request #4 from elsewhere")"
expect 1 "a merge of a head that is not on publish" "$two" "$foreign_head"

if [[ "$fails" -gt 0 ]]; then
  echo "check-public-mirror-smoke: $fails failure(s)"
  exit 1
fi
echo "check-public-mirror-smoke: all assertions passed"
