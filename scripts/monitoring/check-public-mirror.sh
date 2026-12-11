#!/usr/bin/env bash
set -euo pipefail

# Compares origin/publish HEAD to public/main HEAD.
# Exit 0: mirror in sync; public/main is an ancestor (normal lag); or the only
#         commits on public/main outside origin/publish are clean PR merges,
#         each a merge whose tree equals its second parent's and whose second
#         parent is on origin/publish. Those are absorbed by fast-forwarding
#         publish to public/main (docs/PUBLISH-WORKFLOW.md, After the PR merges).
# Exit 1: divergence: public/main carries content origin/publish does not.
#
# Usage: ./check-public-mirror.sh [--repo-root <path>] [--no-fetch]
# Tested by scripts/check-public-mirror-smoke.sh on a throwaway fixture repo.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
no_fetch=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo-root) shift; repo_root="$1" ;;
    --no-fetch)  no_fetch=true ;;
    *) echo "Usage: $0 [--repo-root <path>] [--no-fetch]" >&2; exit 1 ;;
  esac
  shift
done

cd "$repo_root"

if [[ "$no_fetch" == false ]]; then
  git fetch origin publish 2>/dev/null || { echo "ERROR: cannot fetch origin publish"; exit 1; }
  git fetch public main 2>/dev/null || { echo "ERROR: cannot fetch public main"; exit 1; }
fi

publish_sha=$(git rev-parse refs/remotes/origin/publish 2>/dev/null || true)
public_sha=$(git rev-parse refs/remotes/public/main 2>/dev/null || true)

if [[ -z "$publish_sha" ]]; then
  echo "NOTICE: origin/publish does not exist yet — nothing to compare"
  exit 0
fi

if [[ -z "$public_sha" ]]; then
  echo "NOTICE: public/main does not exist yet — nothing to compare"
  exit 0
fi

if [[ "$publish_sha" == "$public_sha" ]]; then
  echo "OK: mirror in sync (${publish_sha:0:8})"
  exit 0
fi

if git merge-base --is-ancestor "$public_sha" "$publish_sha" 2>/dev/null; then
  behind=$(git rev-list --count "${public_sha}..${publish_sha}")
  echo "OK: public/main (${public_sha:0:8}) is ${behind} commits behind origin/publish (${publish_sha:0:8}) — publish pending"
  exit 0
fi

foreign=""
merges=0
while read -r sha parent_count; do
  if [[ "$parent_count" -ne 2 ]]; then
    foreign="$foreign $sha"
    continue
  fi
  second="$(git rev-parse "$sha^2")"
  if [[ "$(git rev-parse "$sha^{tree}")" == "$(git rev-parse "$second^{tree}")" ]] \
     && git merge-base --is-ancestor "$second" "$publish_sha"; then
    merges=$((merges + 1))
  else
    foreign="$foreign $sha"
  fi
done < <(git rev-list --format='%H %P' --no-commit-header "${publish_sha}..${public_sha}" 2>/dev/null \
           | awk '{print $1, NF-1}')

if [[ -z "$foreign" && "$merges" -gt 0 ]]; then
  echo "OK: public/main (${public_sha:0:8}) is ${merges} PR merge commit(s) ahead of origin/publish (${publish_sha:0:8}), no other content"
  if git merge-base --is-ancestor "$publish_sha" "$public_sha"; then
    echo "  absorb them: git fetch public main && git push . public/main:publish && git push origin publish"
  else
    echo "  publish has moved on since; the next PR merge descends from publish and is absorbed then"
  fi
  exit 0
fi

echo "ERROR: divergence detected"
echo "  origin/publish: ${publish_sha}"
echo "  public/main:    ${public_sha}"
echo "  public/main is not an ancestor of origin/publish — the public mirror may contain commits not in private history"
for sha in $foreign; do
  echo "  not a clean PR merge: $(git log -1 --format='%h %s' "$sha")"
done
exit 1
