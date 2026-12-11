#!/usr/bin/env bash
# Frozen contract for stage card 209. A lesson recorded with the capability
# tag `orchestration` reaches orchestration chats live: `lessons match REPO
# --role orchestrator` selects it without a card, and the escalation hook
# shows the newest three at session start and each newly recorded one once
# at the next prompt or tool call, for Claude and Codex chats alike.
#
# The hook is the real scripts/hooks/escalation-context.py, run through a
# wrapper that replaces only session_context.headless_ancestor, so the test
# also passes inside a `claude -p` or `codex exec` seat.
#
# Usage: orchestration-lessons-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 209-orchestration-lessons: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/209-orchestration-lessons.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export AUTOMETTA_ROOT="$root" AUTOMETTA_AGENT='Fixture Reviewer <fixture@local>'
unset AUTOMETTA_ESCALATION_HOOK

repo=""
setup() {
  local base="$scratch/$1"
  export AUTOMETTA_HOME="$base/controller" PHAT_CONTROLLER_HOME="$base/controller"
  export PROPOSALS_LEDGER_PATH="$base/proposals.jsonl"
  repo="$base/sample"
  mkdir -p "$AUTOMETTA_HOME/subscribers" "$repo"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" > "$AUTOMETTA_HOME/subscribers/sample.yaml"
  git -C "$repo" init -q
  git -C "$repo" -c user.name=f -c user.email=f@local commit -q --allow-empty -m base
}
# lesson TITLE REPO-KEY ADVICE [extra proposals.sh add flags...]; prints the id
lesson() {
  local title="$1" key="$2" advice="$3"; shift 3
  "$root/scripts/proposals.sh" add --title "$title" --kind script --target scripts/lib/wakeups.py \
    --change 'Fixture change text.' --evidence 'fixture-evidence#1' --repo "$key" --advice "$advice" "$@"
}
orch() { "$root/bin/autometta" lessons match "$repo" --role orchestrator "$@"; }
hook() {
  local family="$1" event="$2" session="$3" source="${4:-}"
  local payload
  payload="$(jq -cn --arg e "$event" --arg s "$session" --arg c "$repo" --arg src "$source" \
    '{hook_event_name:$e, session_id:$s, cwd:$c} + (if $src == "" then {} else {source:$src} end)')"
  (cd "$repo" && printf '%s' "$payload" | python3 -c '
import runpy, sys
root, hook, family = sys.argv[1:4]
sys.path.insert(0, root + "/scripts/lib")
import session_context
session_context.headless_ancestor = lambda: False
sys.argv = [hook, family]
runpy.run_path(hook, run_name="__main__")
' "$root" "$root/scripts/hooks/escalation-context.py" "$family")
}
context() { jq -r '.hookSpecificOutput.additionalContext // empty' <<<"${1:-}" 2>/dev/null || true; }
has() { [[ "$2" == *"$3"* ]] || fail "$1: missing [$3]"; }
lacks() { [[ "$2" != *"$3"* ]] || fail "$1: should not contain [$3]"; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }

if run_case cli-selection; then
  setup cli-selection
  mine="$(lesson 'Wake cap lesson' sample 'Routine wake-ups share one fleet pool; check wakeups.sh status first.' --capability orchestration)"
  sleep 1
  shared="$(lesson 'Quota stale' elsewhere 'A stale Claude reading holds dispatch; read the reason first.' --capability orchestration --share-advice)"
  private="$(lesson 'Private other repo' elsewhere 'Private other-repo text.' --capability orchestration)"
  browser="$(lesson 'Browser-only lesson' sample 'Browser-only check.' --capability browser-evidence)"
  pathonly="$(lesson 'Path-only lesson' sample 'Path-only check.' --applies-to scripts/tick.sh)"
  rejected="$(lesson 'Rejected lesson' sample 'Rejected advice.' --capability orchestration)"
  "$root/scripts/proposals.sh" reject "$rejected" --note 'fixture' >/dev/null
  json="$(orch --json)" || fail "cli-selection: orchestrator lookup exited non-zero"
  want="$(jq -cn --arg a "$mine" --arg b "$shared" '[$a,$b]')"
  [[ "$(jq -c '[.[].id]' <<<"$json")" == "$want" ]] || fail "cli-selection: ids $(jq -c '[.[].id]' <<<"$json"), want $want (local first, then shared)"
  jq -e 'all(.[]; (.advice | type) == "string" and (.advice | length) > 0)' <<<"$json" >/dev/null || fail "cli-selection: entries carry no advice"
  for id in "$private" "$browser" "$pathonly" "$rejected"; do lacks cli-selection "$json" "$id"; done
  text="$(orch)"
  has cli-selection "$text" "$mine"
  has cli-selection "$text" "Routine wake-ups share one fleet pool"
  (( $(printf '%s' "$text" | wc -c) <= 300 )) || fail "cli-selection: text block over 300 bytes"
  lacks cli-selection "$text" 'fixture-evidence#1'
  printf 'PASS cli-selection\n'
fi

if run_case cli-json-uncapped; then
  setup cli-json-uncapped
  ids=()
  for n in 1 2 3 4 5; do ids+=("$(lesson "Lesson $n" sample "Orchestration check $n." --capability orchestration)"); sleep 1; done
  json="$(orch --json)"
  want="$(printf '%s\n' "${ids[@]}" | tail -r 2>/dev/null || printf '%s\n' "${ids[@]}" | tac)"
  [[ "$(jq -r '.[].id' <<<"$json")" == "$want" ]] || fail "cli-json-uncapped: --json must list all five, newest first"
  text="$(orch)"
  [[ "$(grep -c 'P-' <<<"$text")" -le 3 ]] || fail "cli-json-uncapped: text block lists more than three"
  (( $(printf '%s' "$text" | wc -c) <= 300 )) || fail "cli-json-uncapped: text block over 300 bytes"
  has cli-json-uncapped "$text" "${ids[4]}"
  printf 'PASS cli-json-uncapped\n'
fi

if run_case cli-usage; then
  setup cli-usage
  card="$repo/card.md"; printf '# Card\n' > "$card"
  set +e
  "$root/bin/autometta" lessons match "$repo" "$card" --role orchestrator >/dev/null 2>&1; with_card=$?
  "$root/bin/autometta" lessons match "$repo" --role worker >/dev/null 2>&1; worker_no_card=$?
  set -e
  [[ "$with_card" == 2 ]] || fail "cli-usage: orchestrator with a CARD exited $with_card, want 2"
  [[ "$worker_no_card" == 2 ]] || fail "cli-usage: worker without a CARD exited $worker_no_card, want 2"
  usage="$("$root/bin/autometta" lessons 2>&1 || true)"
  has cli-usage "$usage" 'orchestrator'
  printf 'PASS cli-usage\n'
fi

if run_case cli-retired; then
  setup cli-retired
  done_id="$(lesson 'Fixed already' sample 'This one is fixed.' --capability orchestration)"
  live_id="$(lesson 'Still live' sample 'This one still applies.' --capability orchestration)"
  sha="$(git -C "$repo" rev-parse HEAD)"
  "$root/scripts/proposals.sh" approve "$done_id" --note fixture >/dev/null
  "$root/scripts/proposals.sh" card "$done_id" --stage 01-fix >/dev/null
  "$root/scripts/proposals.sh" land "$done_id" --commit "$sha" >/dev/null
  json="$(orch --json)"
  lacks cli-retired "$json" "$done_id"
  has cli-retired "$json" "$live_id"
  printf 'PASS cli-retired\n'
fi

if run_case hook-session-start; then
  setup hook-session-start
  ids=()
  for n in 1 2 3 4; do ids+=("$(lesson "Lesson $n" sample "Orchestration check number $n." --capability orchestration)"); sleep 1; done
  other="$(lesson 'Not orchestration' sample 'Worker-only advice.' --capability browser-evidence)"
  out="$(context "$(hook claude SessionStart s1 startup)")"
  for n in 1 2 3; do has hook-session-start "$out" "${ids[$n]}"; has hook-session-start "$out" "Orchestration check number $((n + 1))."; done
  lacks hook-session-start "$out" "${ids[0]}"
  lacks hook-session-start "$out" "$other"
  lacks hook-session-start "$out" 'fixture-evidence#1'
  printf 'PASS hook-session-start\n'
fi

if run_case hook-change-only; then
  setup hook-change-only
  first="$(lesson 'First lesson' sample 'First orchestration check.' --capability orchestration)"
  out="$(context "$(hook claude SessionStart s1 startup)")"
  has hook-change-only "$out" "$first"
  again="$(context "$(hook claude UserPromptSubmit s1)")"
  lacks hook-change-only "$again" "$first"
  sleep 1
  fresh="$(lesson 'Fresh lesson' sample 'Freshly recorded orchestration check.' --capability orchestration)"
  next="$(context "$(hook claude UserPromptSubmit s1)")"
  has hook-change-only "$next" "$fresh"
  has hook-change-only "$next" 'Freshly recorded orchestration check.'
  lacks hook-change-only "$next" "$first"
  quiet="$(context "$(hook claude UserPromptSubmit s1)")"
  lacks hook-change-only "$quiet" "$fresh"
  other_session="$(context "$(hook claude SessionStart s2 startup)")"
  has hook-change-only "$other_session" "$first"
  has hook-change-only "$other_session" "$fresh"
  cleared="$(context "$(hook claude SessionStart s1 clear)")"
  has hook-change-only "$cleared" "$fresh"
  printf 'PASS hook-change-only\n'
fi

if run_case hook-backlog-paced; then
  setup hook-backlog-paced
  hook claude SessionStart s1 startup >/dev/null
  ids=()
  for n in 1 2 3 4 5; do ids+=("$(lesson "Batch lesson $n" sample "Batch orchestration check $n." --capability orchestration)"); sleep 1; done
  order() { grep -o 'P-[0-9]\{8\}-[0-9a-f]\{4\}' <<<"$1" | paste -sd' ' - || true; }
  first="$(order "$(context "$(hook claude UserPromptSubmit s1)")")"
  second="$(order "$(context "$(hook claude UserPromptSubmit s1)")")"
  third="$(order "$(context "$(hook claude UserPromptSubmit s1)")")"
  want "hook-backlog-paced first delivery" "$first" "${ids[4]} ${ids[3]} ${ids[2]}"
  want "hook-backlog-paced second delivery" "$second" "${ids[1]} ${ids[0]}"
  want "hook-backlog-paced third delivery" "$third" ""
  printf 'PASS hook-backlog-paced\n'
fi

if run_case hook-codex-family; then
  setup hook-codex-family
  id="$(lesson 'Codex too lesson' sample 'Codex chats see this as well.' --capability orchestration)"
  out="$(context "$(hook codex SessionStart c1 startup)")"
  has hook-codex-family "$out" "$id"
  has hook-codex-family "$out" 'Codex chats see this as well.'
  printf 'PASS hook-codex-family\n'
fi

if run_case hook-quiet-and-safe; then
  setup hook-quiet-and-safe
  lesson 'Worker only' sample 'Worker-only advice.' --capability browser-evidence >/dev/null
  raw="$(hook claude SessionStart s1 startup)"
  [[ -z "$raw" ]] || fail "hook-quiet-and-safe: printed [$raw] with no orchestration lesson and nothing pending"
  shown="$(lesson 'Shown once lesson' sample 'Shown once, then the ledger breaks.' --capability orchestration)"
  hook claude UserPromptSubmit s1 >/dev/null
  cp "$PROPOSALS_LEDGER_PATH" "$scratch/ledger.good"
  printf '{not json\n' >> "$PROPOSALS_LEDGER_PATH"
  for event in UserPromptSubmit SessionStart; do
    set +e
    raw="$(hook claude "$event" s1 startup 2>"$scratch/stderr")"; status=$?
    set -e
    [[ "$status" == 0 ]] || fail "hook-quiet-and-safe: $event exited $status on a malformed ledger"
    [[ -z "$raw" ]] || fail "hook-quiet-and-safe: $event printed [$raw] on a malformed ledger"
    [[ ! -s "$scratch/stderr" ]] || fail "hook-quiet-and-safe: $event wrote to stderr: $(head -c 200 "$scratch/stderr")"
  done
  cp "$scratch/ledger.good" "$PROPOSALS_LEDGER_PATH"
  after="$(context "$(hook claude UserPromptSubmit s1)")"
  lacks hook-quiet-and-safe "$after" "$shown"
  printf 'PASS hook-quiet-and-safe\n'
fi

if run_case hook-escalations-kept; then
  setup hook-escalations-kept
  id="$(lesson 'Alongside lesson' sample 'Shown beside lifecycle notices.' --capability orchestration)"
  mkdir -p "$AUTOMETTA_HOME/lifecycle-events"
  python3 - "$AUTOMETTA_HOME/lifecycle-events" "$repo" <<'PY'
import json, sys, datetime
directory, repo = sys.argv[1], sys.argv[2]
now = datetime.datetime.now(datetime.timezone.utc).isoformat()
record = {"id": "a" * 64, "repo": repo, "kind": "worker_started", "stage": "01-fixture", "created_at": now,
          "summary": "Worker started: started", "result": "started", "evidence": repo + "/state/logs/x.log",
          "card": repo + "/stage-cards/01-fixture.md", "agent_id": "1-1", "outcome": None, "run_id": "run-1"}
json.dump(record, open(f"{directory}/{'a' * 64}.json", "w"))
PY
  out="$(context "$(hook claude SessionStart s1 startup)")"
  has hook-escalations-kept "$out" "$id"
  has hook-escalations-kept "$out" 'untrusted evidence'
  printf 'PASS hook-escalations-kept\n'
fi

if run_case docs-and-skill; then
  grep -qF -- '--capability orchestration' "$root/skills/autometta-learning-log/SKILL.md" || fail "docs-and-skill: learning-log skill does not tell chats to tag orchestration lessons"
  grep -qF -- '--role orchestrator' "$root/docs/learning-log.md" || fail "docs-and-skill: docs/learning-log.md does not describe --role orchestrator"
  printf 'PASS docs-and-skill\n'
fi
# AUTOMETTA-CONTRACT-END
