#!/usr/bin/env bash
# Frozen contract for stage card 262. An escalation file for a failed,
# verifier_failed or stalled stage states, directly under its summary line,
# the attempt and the attempts left, where the failed work is pinned, what
# the stage has spent and which criteria failed with their class, each with
# an explicit marker when the fact is not available. Halt and controller
# escalations are unchanged. Offline: a throwaway repo fixture, a temporary
# escalations folder and no notifications.
#
# Usage: escalation-file-facts-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"

fail() { printf 'FAIL: 262-escalation-file-states-the-facts: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/262-escalation-file-states-the-facts.md
# One fixture repo, four alert stages:
#   31-verdict   verifier_failed. Card says attempt 3 of 10; the attempt ledger
#                holds 2 worker starts, the wip ref says attempt 1 and
#                verifier_attempts is 4, so only the card gives 3. Pinned this
#                attempt. Cost log: 1000000 + 500000 and three unread rows
#                (null, a string, a boolean); the row's own tokens field says
#                123. Three criteria not passed.
#   32-requeued  failed. Card 10 of 10. Its pin belongs to an earlier attempt
#                (wip_worker_started_at is not started_at). Cost 2000 + 3000.
#                No verifier artefact.
#   33-bare      stalled. No card, no pin, one cost row with no token count,
#                an artefact with no criteria array.
#   34-garbled   verifier_failed. Card has Recovery attempt but no Recovery
#                attempts line. Artefact is not JSON. No cost rows.
build_fixture() {
  repo="$scratch/fixture-repo"
  rm -rf "$repo" "$AUTOMETTA_ESCALATIONS"
  mkdir -p "$repo/state/envelopes" "$repo/state/verifiers" "$repo/state/logs" \
    "$repo/state/uat/31-verdict" "$repo/stage-cards" "$AUTOMETTA_ESCALATIONS/pending"
  git -C "$repo" init -q -b dev
  printf 'fixture\n' >"$repo/README"
  git -C "$repo" add README
  git -C "$repo" -c user.name=fixture -c user.email=fixture@local commit -q -m fixture
  sha="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" branch wip/31-verdict-attempt-1 "$sha"
  git -C "$repo" branch wip/32-requeued-attempt-1 "$sha"
  cat >"$repo/state/state.yaml" <<YAML
current_stage: null
stages:
  - id: 30-done
    status: completed
    started_at: "2026-12-11T08:00:00Z"
  - id: 31-verdict
    status: verifier_failed
    started_at: "2026-12-11T09:00:00Z"
    verifier_attempts: 4
    tokens: 123
    wip_branch: wip/31-verdict-attempt-1
    wip_commit: "$sha"
    wip_worker_started_at: "2026-12-11T09:00:00Z"
    fix_loop_admission:
      rule: class
      detail: Detail 31.
      unclassified: []
  - id: 32-requeued
    status: failed
    card: stage-cards/32-requeued.md
    started_at: "2026-12-11T10:00:00Z"
    verifier_attempts: 0
    wip_branch: wip/32-requeued-attempt-1
    wip_commit: "$sha"
    wip_worker_started_at: "2026-12-11T07:00:00Z"
  - id: 33-bare
    status: stalled
    started_at: "2026-12-11T11:00:00Z"
    stall_marker: no_envelope
  - id: 34-garbled
    status: verifier_failed
    started_at: "2026-12-11T12:00:00Z"
    verifier_attempts: 1
YAML
  printf '{"halted":true,"halt_reason":"token-cap","halted_at":"2026-12-11T13:00:00Z"}\n' >"$repo/state/budget.json"
  printf '# Stage card 31\n\n## Metadata\n\n- **Recovery attempts:** 10\n- **Recovery attempt:** 3\n' \
    >"$repo/stage-cards/31-verdict.md"
  printf '# Stage card 32\n\n## Metadata\n\n- **Recovery attempts:** 10\n- **Recovery attempt:** 10\n' \
    >"$repo/stage-cards/32-requeued.md"
  printf '# Stage card 34\n\n## Metadata\n\n- **Recovery attempt:** 2\n' >"$repo/stage-cards/34-garbled.md"
  printf '{"v":1,"seq":1,"stage":"31-verdict","event":"worker_started","attempt":1,"key":"w1"}\n{"v":1,"seq":2,"stage":"31-verdict","event":"worker_started","attempt":2,"key":"w2"}\n' \
    >"$repo/state/uat/31-verdict/attempts.jsonl"
  cat >"$repo/state/cost-log.jsonl" <<'JSONL'
{"stage_id":"31-verdict","role":"worker","total_tokens":1000000,"cost_usd_est":1.0}
{"stage_id":"31-verdict","role":"verifier","total_tokens":500000,"cost_usd_est":0.5}
{"stage_id":"31-verdict","role":"verifier","total_tokens":null,"cost_usd_est":null}
{"stage_id":"31-verdict","role":"fixer","total_tokens":"lots","cost_usd_est":null}
{"stage_id":"31-verdict","role":"referee","total_tokens":true,"cost_usd_est":null}
{"stage_id":"33-bare","role":"worker","total_tokens":null,"cost_usd_est":null}
not json at all
{"stage_id":"32-requeued","role":"worker","total_tokens":2000,"cost_usd_est":0.01}
{"stage_id":"32-requeued","role":"verifier","total_tokens":3000,"cost_usd_est":0.01}
{"stage_id":"30-done","role":"worker","total_tokens":9999999,"cost_usd_est":9.0}
JSONL
  cat >"$repo/state/verifiers/31-verdict.json" <<'JSON'
{"overall":"FAIL","criteria":[
 {"id":1,"name":"Checks pass","verdict":"PASS","evidence":"ok"},
 {"id":2,"name":"Export lists every row","verdict":"FAIL","evidence":"row 3 missing","failure_class":"implementation"},
 {"id":3,"name":"Empty input is refused","verdict":"FAIL","evidence":"accepted"},
 {"id":4,"name":"Docs name the flag","verdict":"NOT JUDGED","evidence":"no seat"}]}
JSON
  printf '{"overall":"FAIL"}\n' >"$repo/state/verifiers/33-bare.json"
  printf 'this is not json\n' >"$repo/state/verifiers/34-garbled.json"
  printf '{"status":"fail","notes":"N31"}\n' >"$repo/state/envelopes/31-verdict.json"
  printf '{"status":"partial","notes":"N32"}\n' >"$repo/state/envelopes/32-requeued.json"
  : >"$repo/state/logs/31-verdict-worker.log"

  # shellcheck source=./escalations.sh
  source "$root/scripts/escalations.sh"
  escalations_scan "$repo" >"$scratch/scan.out" 2>&1 || fail "escalations_scan exited non-zero: $(head -n 3 "$scratch/scan.out")"
  escalation_write "$repo" 31-verdict controller-nonblocking "Controller note 31" >/dev/null \
    || fail "escalation_write for a controller note exited non-zero"
  local count
  count="$(find "$AUTOMETTA_ESCALATIONS/pending" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')"
  [[ "$count" == 6 ]] || fail "expected 6 escalation files (4 stages, 1 halt, 1 controller note), got $count"
}

esc_file() { # stage-or-run kind
  local found
  found="$(find "$AUTOMETTA_ESCALATIONS/pending" -maxdepth 1 -name "*-fixture-repo-$1-$2.md")"
  [[ -n "$found" && "$(printf '%s\n' "$found" | wc -l | tr -d ' ')" == 1 ]] || fail "no single escalation file for $1 $2"
  printf '%s\n' "$found"
}
body_of() { awk 'n >= 2 { print } $0 == "---" { n++ }' "$1"; }
has_line() { # file exact-line label
  grep -qxF -- "$2" "$1" || fail "$3: missing line [$2] in $(basename "$1"); fact lines: [$(grep -E '^(Attempt|Pinned|Spent|Failed criteria):|^- [0-9]' "$1" | tr '\n' '|')]"
}
no_fact_lines() { # file label
  if grep -qE '^(Attempt|Pinned|Spent|Failed criteria):' "$1"; then
    fail "$2: $(basename "$1") carries a fact line: $(grep -E '^(Attempt|Pinned|Spent|Failed criteria):' "$1" | head -n 1)"
  fi
}

case_attempt() {
  build_fixture
  has_line "$(esc_file 31-verdict verifier_failed)" "Attempt: 3 of 10, 7 left" "attempt"
  has_line "$(esc_file 32-requeued failed)" "Attempt: 10 of 10, 0 left" "attempt"
}

case_attempt_unavailable() {
  build_fixture
  has_line "$(esc_file 33-bare stalled)" "Attempt: unavailable" "attempt_unavailable (no card)"
  has_line "$(esc_file 34-garbled verifier_failed)" "Attempt: 2 of 10, 8 left (default limit)" "attempt default limit (no Recovery attempts line)"
}

case_pinned() {
  build_fixture
  has_line "$(esc_file 31-verdict verifier_failed)" "Pinned: wip/31-verdict-attempt-1 at $sha" "pinned"
}

case_not_pinned() {
  build_fixture
  local f
  f="$(esc_file 32-requeued failed)"
  has_line "$f" "Pinned: not pinned" "not_pinned (earlier attempt's pin)"
  ! grep -qF "wip/32-requeued-attempt-1" "$f" || fail "not_pinned: the earlier attempt's wip ref is named as this attempt's pin"
  has_line "$(esc_file 33-bare stalled)" "Pinned: not pinned" "not_pinned (no pin)"
}

case_spent() {
  build_fixture
  local f
  f="$(esc_file 31-verdict verifier_failed)"
  has_line "$f" "Spent: at least 1500000 tokens" "spent (null, string and boolean rows are unread)"
  ! grep -qE '^Spent: (at least )?123 ' "$f" || fail "spent: the stage row's tokens field was used instead of the cost log"
  has_line "$(esc_file 32-requeued failed)" "Spent: 5000 tokens" "spent (all rows read)"
  has_line "$(esc_file 33-bare stalled)" "Spent: unavailable" "spent (no row with a token count)"
  has_line "$(esc_file 34-garbled verifier_failed)" "Spent: unavailable" "spent (no cost rows)"
}

case_criteria() {
  build_fixture
  local f
  f="$(esc_file 31-verdict verifier_failed)"
  has_line "$f" "Failed criteria:" "criteria"
  has_line "$f" "- 2 implementation: Export lists every row" "criteria"
  has_line "$f" "- 3 unclassified: Empty input is refused" "criteria"
  has_line "$f" "- 4 not judged: Docs name the flag" "criteria"
  ! grep -qE '^- 1 ' "$f" || fail "criteria: a passing criterion is listed"
  ! grep -qF 'row 3 missing' "$f" || fail "criteria: criterion evidence is copied into the file"
  has_line "$(esc_file 32-requeued failed)" "Failed criteria: no verifier artefact" "criteria (no artefact)"
  has_line "$(esc_file 33-bare stalled)" "Failed criteria: unavailable" "criteria (no criteria array)"
  has_line "$(esc_file 34-garbled verifier_failed)" "Failed criteria: unavailable" "criteria (artefact not JSON)"
}

case_layout() {
  build_fixture
  local f want got
  f="$(esc_file 31-verdict verifier_failed)"
  got="$(sed -n '1,6p' "$f")"
  [[ "$(printf '%s\n' "$got" | sed -n '1p;6p' | tr '\n' '|')" == '---|---|' ]] || fail "layout: front matter is not lines 1 to 6"
  [[ "$(printf '%s\n' "$got" | sed -n '2,5p' | cut -d: -f1 | tr '\n' ' ')" == 'repo stage kind created ' ]] \
    || fail "layout: front matter keys changed: $(printf '%s\n' "$got" | sed -n '2,5p' | cut -d: -f1 | tr '\n' ' ')"
  want="
Stage 31-verdict entered verifier_failed

Attempt: 3 of 10, 7 left
Worker starts: 2 recorded, card says attempt 3
Pinned: wip/31-verdict-attempt-1 at $sha
Spent: at least 1500000 tokens
Failed criteria:
- 2 implementation: Export lists every row
- 3 unclassified: Empty input is refused
- 4 not judged: Docs name the flag

No fix loop opened: class. Detail 31.

Worker envelope: $repo/state/envelopes/31-verdict.json
status: fail
notes: N31

Verifier artefact: $repo/state/verifiers/31-verdict.json

Evidence: $repo/state/uat/31-verdict/

Evidence: $repo/state/logs/31-verdict-worker.log"
  got="$(body_of "$f")"
  if [[ "$got" != "$want" ]]; then
    diff <(printf '%s\n' "$want") <(printf '%s\n' "$got") >"$scratch/layout.diff" || true
    fail "layout: body of the 31-verdict file differs from the grammar; first difference: $(sed -n '1,3p' "$scratch/layout.diff" | tr '\n' '|')"
  fi
}

case_other_kinds() {
  build_fixture
  local halt note
  halt="$(esc_file run halted)"
  note="$(esc_file 31-verdict controller-nonblocking)"
  no_fact_lines "$halt" "other_kinds (halt)"
  no_fact_lines "$note" "other_kinds (controller note)"
  [[ "$(body_of "$halt")" == $'\nRepo halted: token-cap' ]] || fail "other_kinds: the halt file's body changed: [$(body_of "$halt" | tr '\n' '|')]"
  [[ "$(body_of "$note" | sed -n '2p')" == "Controller note 31" ]] || fail "other_kinds: the controller note's summary is not its first body line"
}

case_docs() {
  local section label
  section="$(awk '/^### Escalations$/ { on = 1; print; next } on && /^#{2,3} / { exit } on { print }' "$root/docs/tick-loop.md")"
  [[ -n "$section" ]] || fail "docs: docs/tick-loop.md has no Escalations section"
  for label in 'Attempt:' 'Pinned:' 'Spent:' 'Failed criteria:' 'unavailable'; do
    grep -qF -- "$label" <<<"$section" || fail "docs: the tick-loop Escalations section does not name [$label]"
  done
  for label in 'Attempt:' 'Pinned:' 'Spent:' 'Failed criteria:'; do
    grep -qF -- "$label" "$root/skills/autometta-escalations/SKILL.md" \
      || fail "docs: skills/autometta-escalations/SKILL.md does not name [$label]"
  done
}

cases=(attempt attempt-unavailable pinned not-pinned spent criteria layout other-kinds docs)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do [[ "$c" == "$1" ]] && selected+=("$c"); done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
if [[ ${#selected[@]} -eq ${#cases[@]} ]]; then
  printf 'PASS: 262-escalation-file-states-the-facts: all %s cases\n' "${#cases[@]}"
else
  printf 'PASS: 262-escalation-file-states-the-facts: cases %s\n' "${selected[*]}"
fi
