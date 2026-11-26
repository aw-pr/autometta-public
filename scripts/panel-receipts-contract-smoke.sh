#!/usr/bin/env bash
# Frozen contract test for stage card 193: the real spawn-verifier-panel.sh
# records a lesson exposure for exactly the members that reached hand-over,
# joins the consumed verdict to them and to the verified worker, and keeps
# read-only and dry-run panels write-free. Stub providers; no network, no spend.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 193: %s\n' "$*" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/193-panel-lesson-receipts.md
stub="$tmp/bin"; mkdir -p "$stub" "$tmp/codex-home" "$tmp/controller"
printf '{"auth_mode":"apikey"}\n' >"$tmp/codex-home/auth.json"
: >"$tmp/no-refs.sh"
# op-fetch: refuse the Opus member before anything runs; otherwise run the
# admitted command as given, with the SDK interpreter swapped for a fake.
cat >"$stub/op-fetch" <<'STUB'
#!/usr/bin/env bash
while [[ $# -gt 0 && "$1" != "--" ]]; do shift; done
shift
for a in "$@"; do case "$a" in *opus*) exit 1 ;; esac; done
for a in "$@"; do [[ "$a" == handover ]] && printf 'handover\n' >>"${HANDOVER_LOG:-/dev/null}"; done
args=()
while [[ $# -gt 0 ]]; do
  if [[ "$1" == python3 ]]; then args+=("$FAKE_SDK"); shift 2; continue; fi
  args+=("$1"); shift
done
exec "${args[@]}"
STUB
# The SDK member that reaches its provider votes PASS and reports use.
cat >"$stub/fake-sdk" <<'STUB'
#!/usr/bin/env bash
out=""
while [[ $# -gt 0 ]]; do case "$1" in --out) out="$2"; shift ;; esac; shift; done
printf '{"overall":"PASS","criteria":[],"additional_findings":"USED-LESSON: %s"}\n' "$LESSON_ID" >"$out"
STUB
# The Codex member receives its prompt and exits non-zero without a vote.
printf '#!/bin/sh\nexit 17\n' >"$stub/codex"
printf '#!/bin/sh\necho "GPT-6.1 Sol <gpt-6-1-sol@local>"\n' >"$stub/agent-whoami"
printf '#!/bin/sh\necho 192.0.2.1\n' >"$stub/dig"
chmod +x "$stub"/*
export FAKE_SDK="$stub/fake-sdk"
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
L="$root/scripts/lesson-receipts.sh"
state() { # worker_pid verifier_started_at
  printf '{"current_stage":"01-panel","stages":[{"id":"01-panel","status":"in_progress","run_id":"run-20261126-100000","started_at":"2026-11-26T10:00:00Z","worker_pid":%s,"worker_dispatch_id":"worker:2026-11-26T10:00:00Z:111","verifier_attempts":%s,"verifier_started_at":%s}]}\n' \
    "$1" "$([ "$2" = null ] && echo 0 || echo 1)" "$2" >"$repo/state/state.yaml"
}
# The worker this panel verifies was shown the lesson and bound.
state 111 null
printf -- '- %s: Check the first input before judging.\n' "$LESSON_ID" | "$L" dispatch "$repo" 01-panel worker --pid 111 \
  || fail "worker dispatch receipt exited non-zero"
"$L" bind-worker "$repo" 01-panel 111 || fail "bind-worker exited non-zero"
state null '"2026-11-26T10:30:00Z"'
snapshot() { (cd "$repo/state" && find lesson-receipts -type f 2>/dev/null | sort | xargs shasum 2>/dev/null; true); }

before="$(snapshot)"
ro="$(HANDOVER_LOG="$tmp/ho-readonly" "$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" --work-dir "$repo" --read-only 2>/dev/null)" || true
jq -e '.panellists' <<<"$ro" >/dev/null || fail "read-only panel did not run"
[[ ! -e "$tmp/ho-readonly" ]] || fail "a read-only panel ran hand-over"
[[ "$(snapshot)" == "$before" ]] || fail "a read-only panel wrote receipts"
dry="$tmp/dry"; cp -R "$repo" "$dry"
dsnap() { (cd "$dry/state" && find lesson-receipts -type f 2>/dev/null | sort | xargs shasum 2>/dev/null; true); }
dbefore="$(dsnap)"
HANDOVER_LOG="$tmp/ho-dry" AUTOMETTA_DRY_RUN=1 "$root/scripts/spawn-verifier.sh" "$dry/stage-cards/01-panel.md" "$dry" "$dry" >/dev/null 2>&1 \
  || fail "a dry-run panel exited non-zero"
for _ in $(seq 1 30); do [[ -f "$dry/state/verifiers/01-panel.json" ]] && break; sleep 1; done
sleep 2
[[ ! -e "$tmp/ho-dry" ]] || fail "a dry-run panel ran hand-over"
[[ "$(dsnap)" == "$dbefore" ]] || fail "a dry-run panel wrote receipts"
[[ "$(snapshot)" == "$before" ]] || fail "a dry run touched the live fixture"

"$root/scripts/spawn-verifier-panel.sh" "$card" "$repo" --work-dir "$repo" >/dev/null 2>"$tmp/panel.err" || { cat "$tmp/panel.err" >&2; fail "panel dispatch"; }
for _ in $(seq 1 90); do [[ -f "$repo/state/verifiers/01-panel.json" ]] && break; sleep 1; done
[[ -f "$repo/state/verifiers/01-panel.json" ]] || fail "no panel synthesis"
"$root/bin/autometta" lessons outcomes "$repo" --id "$LESSON_ID" --json >"$tmp/pre.json" || fail "outcomes before consume exited non-zero"
jq -e '[.[] | select(.role=="verifier") | .dispatch_id | capture("#(?<m>[0-9]+)$").m] | sort == ["1","2"]' "$tmp/pre.json" >/dev/null \
  || fail "before consumption, want exposures for members 1 (Sonnet) and 2 (Codex) only: $(cat "$tmp/pre.json")"
jq -e '[.[] | select(.role=="verifier") | .verdict==null] | all' "$tmp/pre.json" >/dev/null \
  || fail "a member exposure had a verdict before consumption"
"$L" consume "$repo" 01-panel state/verifiers/01-panel.json || fail "consume exited non-zero"
"$root/bin/autometta" lessons outcomes "$repo" --id "$LESSON_ID" --json >"$tmp/rows.json" || fail "outcomes exited non-zero"
verdict="$(jq -r '.overall' "$repo/state/verifiers/01-panel.json")"
[[ "$verdict" == FAIL ]] || fail "one vote of three must give a FAIL synthesis, got $verdict"

jq -e '(map(select(.role=="verifier")) | length)==2' "$tmp/rows.json" >/dev/null \
  || fail "want exactly two panel member exposures (the refused member records none): $(cat "$tmp/rows.json")"
jq -e '[.[] | select(.role=="verifier") | .dispatch_id | test("#[0-9]+$")] | all' "$tmp/rows.json" >/dev/null \
  || fail "a panel exposure is not keyed to one member dispatch"
jq -e '(map(select(.role=="verifier" and .application=="applied")) | length)==1 and
  (map(select(.role=="verifier" and .application=="applied" and (.dispatch_id | endswith("#1")))) | length)==1' "$tmp/rows.json" >/dev/null \
  || fail "reported use was not credited to Sonnet (member 1) alone"
jq -e --arg v "$verdict" '[.[] | select(.role=="verifier") | .verdict==$v] | all' "$tmp/rows.json" >/dev/null \
  || fail "member exposures did not take the consumed panel verdict"
jq -e --arg v "$verdict" '(map(select(.role=="worker" and .dispatch_id=="worker:2026-11-26T10:00:00Z:111" and .verdict==$v)) | length)==1' "$tmp/rows.json" >/dev/null \
  || fail "the verified worker exposure did not take the consumed panel verdict"
after="$(snapshot)"
"$L" consume "$repo" 01-panel state/verifiers/01-panel.json || fail "repeat consume exited non-zero"
[[ "$(snapshot)" == "$after" ]] || fail "repeat consumption changed the receipts"
# AUTOMETTA-CONTRACT-END
echo 'PASS: 193 panel lesson receipts'
