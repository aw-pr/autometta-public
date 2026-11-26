#!/usr/bin/env bash
# lesson-receipts-panel-smoke.sh - the real spawn-verifier-panel.sh against
# stubbed providers: a panel launch, a read-only panel and a dry run through
# spawn-verifier.sh each leave state/lesson-receipts/ unchanged. No network, no
# agent, no spend.
set -euo pipefail
# AUTOMETTA-CONTRACT-NONE reason=panel integration regression smoke; the frozen outcomes contract is scripts/lesson-outcomes-contract-smoke.sh
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

stub="$tmp/bin"; mkdir -p "$stub" "$tmp/codex-home" "$tmp/controller"
printf '{"auth_mode":"apikey"}\n' >"$tmp/codex-home/auth.json"
: >"$tmp/no-refs.sh"
cat >"$stub/op-fetch" <<'STUB'
#!/usr/bin/env bash
while [[ $# -gt 0 && "$1" != "--" ]]; do shift; done
shift
cmd="${1:-}"; shift
out="" model=""
if [[ "$cmd" == python3 ]]; then
  while [[ $# -gt 0 ]]; do case "$1" in --out) out="$2"; shift ;; --model) model="$2"; shift ;; esac; shift; done
  case "$model" in
    *opus*) exit 1 ;;   # refused before reading the prompt
    *) printf '{"overall":"PASS","criteria":[],"additional_findings":"USED-LESSON: %s"}\n' "$LESSON_ID" >"$out" ;;
  esac
fi
# codex member: no verdict; exits with CODEX_RC (an ordinary missing vote, or a failure after delivery)
exit "${CODEX_RC:-0}"
STUB
printf '#!/bin/sh\necho "GPT-6.1 Sol <gpt-6-1-sol@local>"\n' >"$stub/agent-whoami"
printf '#!/bin/sh\necho 192.0.2.1\n' >"$stub/dig"
chmod +x "$stub"/*
export PATH="$stub:$PATH" AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_LOCAL_REFS="$tmp/no-refs.sh" OP_REF_ANTHROPIC_API_KEY="op://smoke/a/c" OP_REF_OPENAI_API_KEY="op://smoke/o/c"
export AUTOMETTA_CODEX_HOME="$tmp/codex-home" AUTOMETTA_PANEL_POLL_INTERVAL=1
export PROPOSALS_LEDGER_PATH="$tmp/proposals.jsonl"
unset AUTOMETTA_CLAUDE_MODE_VERIFIER AUTOMETTA_CODEX_MODE_VERIFIER
export AUTOMETTA_CLAUDE_MODE=api AUTOMETTA_CODEX_MODE=api

repo="$tmp/sub"
mkdir -p "$repo/state/verifiers" "$repo/state/logs" "$repo/stage-cards" "$repo/src"
git -C "$repo" init -q -b dev
git -C "$repo" config user.name smoke; git -C "$repo" config user.email smoke@local
printf 'state/**\n' >"$repo/.gitignore"; touch "$repo/src/a.js"
card="$repo/stage-cards/01-panel.md"
cat >"$card" <<'CARD'
# Stage card 01-panel: panel receipts

## Metadata

- **Orchestrator:** Smoke <smoke@local>
- **Worker:** Smoke Worker <smoke-worker@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Verifier panel:** true

## Inputs

- `src/a.js`

## Deliverables

1. `src/a.js`

## Budget

- **Worker wall-clock:** 10 minutes
- **Verifier wall-clock:** 1 minutes
CARD
mkdir -p "$tmp/controller/subscribers"
printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$tmp/controller/subscribers/sub.yaml"
git -C "$repo" add .gitignore src stage-cards; git -C "$repo" commit -qm base
export AUTOMETTA_AGENT='Fixture <fixture@local>'
LESSON_ID="$("$root/scripts/proposals.sh" add --title 'Check the first input' --kind skill --target templates/verifier-prompt.md --applies-to src/a.js --change 'Scoped fixture details here' --evidence 'fixture-note#1' --repo sub --advice 'Check the first input before judging.')"
export LESSON_ID
printf '{"current_stage":"01-panel","stages":[{"id":"01-panel","status":"in_progress","run_id":"run-20261126-100000","started_at":"2026-11-26T10:00:00Z","worker_pid":null,"worker_dispatch_id":"worker:2026-11-26T10:00:00Z:111","verifier_attempts":1,"verifier_started_at":"2026-11-26T10:30:00Z"}]}\n' >"$repo/state/state.yaml"
ev="$repo/state/lesson-receipts/events.jsonl"
L="$root/scripts/lesson-receipts.sh"

snapshot() { (cd "$repo/state" && find lesson-receipts -type f 2>/dev/null | sort | xargs shasum 2>/dev/null; true); }
before="$(snapshot)"

ro="$("$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" --work-dir "$repo" --read-only 2>/dev/null)" || true
jq -e '.panellists' <<<"$ro" >/dev/null || fail "read-only panel did not run"
[[ "$(snapshot)" == "$before" ]] || fail "read-only panel wrote receipts"

"$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" --work-dir "$repo" >/dev/null 2>"$tmp/panel.err" || { cat "$tmp/panel.err" >&2; fail "panel dispatch"; }
for _ in $(seq 1 90); do [[ -f "$repo/state/verifiers/01-panel.json" ]] && break; sleep 1; done
[[ -f "$repo/state/verifiers/01-panel.json" ]] || fail "no synthesis"
"$L" consume "$repo" 01-panel state/verifiers/01-panel.json
[[ "$(snapshot)" == "$before" ]] || fail "panel dispatch or consumption wrote receipts"
"$root/bin/autometta" lessons outcomes "$repo" --json | jq -e '.==[]' >/dev/null || fail "panel produced exposure rows"

AUTOMETTA_DRY_RUN=1 "$root/scripts/spawn-verifier.sh" "$card" "$repo" "$repo" >/dev/null 2>&1 || true
for _ in $(seq 1 6); do sleep 1; done
[[ "$(snapshot)" == "$before" ]] || fail "dry-run panel wrote receipts"
echo 'PASS: panels write no lesson receipts'
