#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: 296-verifier-dry-run: $1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/296-verifier-dry-run.md
export HOME="$tmp/home" AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_DRY_RUN=1 AUTOMETTA_CLAUDE_TRANSPORT=cli AUTOMETTA_CLAUDE_MODE=subscription
export PROPOSALS_LEDGER_PATH="$tmp/proposals.jsonl" AUTOMETTA_NOTIFY=0
unset AUTOMETTA_VERIFIER_PANEL
repo="$tmp/repo"
card="$repo/stage-cards/01-preview.md"
mkdir -p "$HOME" "$repo/stage-cards" "$tmp/bin"
printf '#!/bin/sh\ntouch "%s/launched"\nexit 97\n' "$tmp" >"$tmp/bin/op-fetch"
chmod +x "$tmp/bin/op-fetch"
export PATH="$tmp/bin:$PATH"
cat >"$card" <<'CARD'
# Stage card 01: Preview

## Metadata

- **Worker:** GPT Worker <gpt-worker@local>
- **Verifier:** Claude Verifier <claude-verifier@local>
- **Verifier panel:** false

## Acceptance criteria

1. Preview fixture.
CARD
preview() {
  local out
  out="$("$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null)" || fail "preview refused"
  [[ "$out" == *'## This dispatch'* && "$out" == *'state/verifiers/01-preview.json'* ]] || fail "missing dispatch prompt"
  [[ ! -e "$tmp/launched" ]] || fail "preview launched a route"
}
preview
[[ ! -e "$repo/state/mcp-config-empty.json" ]] || fail "preview created the empty MCP config"
[[ ! -e "$repo/state" ]] || fail "preview created state directories"

mkdir -p "$repo/state"
printf '{"mcpServers":{},"fixture":true}\n' >"$repo/state/mcp-config-empty.json"
cp -R "$repo/state" "$tmp/before"
preview
diff -qr "$tmp/before" "$repo/state" >/dev/null || fail "preview changed existing state"
# AUTOMETTA-CONTRACT-END
echo "PASS: 296-verifier-dry-run"
