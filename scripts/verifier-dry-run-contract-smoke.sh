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
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_CODEX_MODE_VERIFIER
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
export AUTOMETTA_CODEX_SUBSCRIPTION_HOME="$tmp/codex" AUTOMETTA_LOCAL_REFS="$tmp/refs"
: >"$AUTOMETTA_LOCAL_REFS"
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
case "${1:-preview}" in
  launch)
    # The real PID update needs a ledger. Neither launch directory exists.
    mkdir -p "$repo/state"
    printf 'stages:\n  - id: 01-preview\n    status: in_progress\n' >"$repo/state/state.yaml"
    sed 's/Claude Verifier <claude-verifier@local>/GPT-6.1 Sol <gpt-6-1-sol@local>/' "$card" >"$tmp/codex.md"
    mv "$tmp/codex.md" "$card"
    cat >"$tmp/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\0' "$@" >"$CAPTURE.tmp"
mv "$CAPTURE.tmp" "$CAPTURE"
STUB
    export CAPTURE="$tmp/argv"
    AUTOMETTA_DRY_RUN=0 "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" </dev/null >"$tmp/pid" ||
      fail "stubbed Codex launch failed"
    [[ -f "$repo/state/logs/01-preview-verifier.log" && -d "$repo/state/verifiers" ]] ||
      fail "missing launch log or verifier directory"
    for ((i=0; i<50; i++)); do [[ ! -s "$CAPTURE" ]] || break; sleep 0.1; done
    [[ -s "$CAPTURE" ]] || fail "Codex stub was not reached"
    python3 - "$CAPTURE" "$repo/state" <<'PYTHON' || fail "missing Codex state grant"
from pathlib import Path
import os, sys
args = Path(sys.argv[1]).read_bytes().split(b"\0")
pairs = list(zip(args, args[1:]))
sys.exit(int((b"codex", b"exec") not in pairs or
             (b"--add-dir", os.fsencode(Path(sys.argv[2]).resolve())) not in pairs))
PYTHON
    ;;
  preview|seeded)
    if [[ "${1:-preview}" == preview ]]; then
      preview
      [[ ! -e "$repo/state/mcp-config-empty.json" ]] || fail "preview created the empty MCP config"
      [[ ! -e "$repo/state" ]] || fail "preview created state directories"
    fi
    mkdir -p "$repo/state"
    printf '{"mcpServers":{},"fixture":true}\n' >"$repo/state/mcp-config-empty.json"
    cp -R "$repo/state" "$tmp/before"
    preview
    diff -qr "$tmp/before" "$repo/state" >/dev/null || fail "preview changed existing state"
    ;;
  *) fail "unknown case" ;;
esac
# AUTOMETTA-CONTRACT-END
echo "PASS: 296-verifier-dry-run"
