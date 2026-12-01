#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/186-worktree-readiness.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
repo="$tmp/app"
mkdir -p "$repo/stage-cards" "$repo/state" "$tmp/controller"
git -C "$repo" init -qb dev
card="$repo/stage-cards/01-build.md"
printf '%s\n' '# Fixture' '- **Worker:** Codex Fixture' '- **Verifier:** Claude Fixture' '- **Dispatch:** serial' '- **Worktree dependencies:** local-copy' >"$card"
git -C "$repo" add stage-cards
git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm seed
printf '{"stages":[]}\n' >"$repo/state/state.yaml"
"$root/scripts/add-stage.sh" "$repo" "$card" >/dev/null
if "$root/scripts/worktree-readiness.sh" "$repo" "$card" 2>"$tmp/missing"; then
  echo 'FAIL: missing dependencies reported ready' >&2; exit 1
fi
grep -Fq node_modules "$tmp/missing" || { echo 'FAIL: no actionable dependency diagnostic' >&2; exit 1; }
mkdir -p "$repo/node_modules/example"
printf 'example dependency\n' >"$repo/node_modules/example/value"
"$root/scripts/worktree-readiness.sh" "$repo" "$card"
source "$root/scripts/tick.sh"
work="$(ensure_run_worktree "$repo" 01-build dev)"
test -d "$work/node_modules" && test ! -L "$work/node_modules"
cmp "$repo/node_modules/example/value" "$work/node_modules/example/value"
printf 'local edit\n' >"$work/node_modules/example/value"
grep -Fxq 'example dependency' "$repo/node_modules/example/value"
test -z "$(git -C "$work" ls-files --others --exclude-standard -- node_modules)"
# AUTOMETTA-CONTRACT-END
echo 'PASS: worktree readiness and private dependency copy'
