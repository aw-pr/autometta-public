#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=Regression coverage for card replay environment and frozen test handling.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(mktemp -d "${TMPDIR:-/tmp}/card-replay.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
export HOME="$work/home" AUTOMETTA_HOME="$work/controller" PHAT_CONTROLLER_HOME="$work/controller"
export AI_QUOTA_DIR="$work/caller-quota" AUTOMETTA_ROOT="$root" GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_LIVE_READ=1 AUTOMETTA_CLAUDE_LIVE_READ=1
export PROVIDER_LOG="$work/provider.log" PATH="$work/bin:$PATH"
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AI_QUOTA_DIR" "$work/bin" "$work/repo/stage-cards"
for provider in claude codex; do
  printf '#!/bin/sh\necho called >> "$PROVIDER_LOG"\nexit 1\n' >"$work/bin/$provider"
  chmod +x "$work/bin/$provider"
done
cd "$work/repo"
git init -q
card=stage-cards/99-replay.md
begin=AUTOMETTA-CONTRACT-
begin+=BEGIN
end=AUTOMETTA-CONTRACT-
end+=END
cat >test.py <<PY
# $begin card=stage-cards/99-replay.md
assert False
# $end
PY
cat >quota.sh <<'SH'
set -eu
for provider in claude codex; do
  case "$provider" in
    claude) live=${AUTOMETTA_CLAUDE_LIVE_READ:-1} ;;
    codex) live=${AUTOMETTA_CODEX_LIVE_READ:-1} ;;
  esac
  if [ "$live" != 0 ]; then "$provider"; fi
done
[[ "$AI_QUOTA_DIR" == "$HOME/"* && -d "$AI_QUOTA_DIR" && ! -e "$AI_QUOTA_DIR/seen" ]]
touch "$AI_QUOTA_DIR/seen"
SH
for variant in bold plain malformed; do
  if [[ "$variant" == malformed ]]; then echo 'if :' >> test.py; fi
  digest="$("$root/scripts/check-contract-test-gate.sh" print test.py)"
  test_line="Test file: test.py"
  digest_line="Assertions digest: $digest"
  if [[ "$variant" == bold ]]; then
    test_line='- **Test file:** `test.py`'
    digest_line="- **Assertions digest:** $digest"
  fi
  cat >"$card" <<CARD
# Stage card 99: replay

## Metadata

- **Orchestrator:** Fixture Orchestrator <fixture@local>
- **Worker:** Claude Fixture <claude-fixture@local>
- **Verifier:** Gemini Fixture <gemini-fixture@local>
- **Dispatch:** serial
- **Open decisions:** none

## Objective

Replay fixture.

## Inputs

- \`test.py\`

## Deliverables

1. \`test.py\`: fixture.

## Acceptance criteria

1. Fixture.

## Contract test

$test_line
$digest_line

## Checks

- green: bash quota.sh
- green: bash quota.sh

## Budget

- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 10 minutes
CARD
  git add "$card" test.py quota.sh
  git -c user.name=fixture -c user.email=test@local commit -qm fixture
  rc=0
  "$root/bin/autometta" card-test "$PWD" "$card" > "$work/result" || rc=$?
  cat "$work/result"
  if [[ "$variant" == malformed ]]; then
    [[ "$rc" == 1 ]] || { printf 'FAIL malformed frozen test should exit 1\n' >&2; exit 1; }
    grep -q '^FAIL frozen-test invalid frozen Python test:' "$work/result"
  else
    [[ "$rc" == 0 ]] || { printf 'FAIL replay with a valid frozen test should exit 0\n' >&2; exit 1; }
    grep -q '^PASS frozen-test expected red, exit 1$' "$work/result"
  fi
  [[ ! -e "$PROVIDER_LOG" && ! -e "$AI_QUOTA_DIR/seen" ]] || { printf 'FAIL replay should leave providers uncalled and caller quota untouched\n' >&2; exit 1; }
done
