#!/usr/bin/env bash
# Frozen contract for stage card 334. The Attempt fact in a stage escalation
# file shows the effective recovery default when card metadata is absent,
# names malformed metadata, and flags a card attempt counter that differs
# from the worker starts in the attempt ledger, on its own line, without
# changing any file it reads. The tick-loop guide's Automatic retry
# paragraph names every terminal stall marker the tick skips and states the
# default for absent metadata. Offline: throwaway repo fixtures, a temporary
# escalations folder and no notifications.
#
# Usage: escalation-recovery-display-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"

fail() { printf 'FAIL: 334-escalation-recovery-display: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/334-escalation-recovery-display.md
# Fixture stages, all verifier_failed. Card metadata lines and ledger rows:
#   41-default-limit    Recovery attempt 2, no Recovery attempts.
#   42-default-both     neither line.
#   43-default-attempt  Recovery attempts 5, no Recovery attempt.
#   44-bad-limit        Recovery attempts "ten", Recovery attempt 1.
#   45-bad-attempt      Recovery attempt 0, Recovery attempts 10.
#   46-duplicate        Recovery attempts twice, Recovery attempt 1.
#   47-explicit         3 of 10; ledger 3 worker starts (equal).
#   48-no-card          no card; ledger 2 worker starts.
#   49-starts-ahead     1 of 10; ledger 2 worker starts and 1 verdict row.
#   50-starts-default   neither line; ledger 3 worker starts.
#   51-no-ledger        1 of 10; no ledger file.
#   52-no-starts        1 of 10; ledger with verdict and landed rows only.
#   53-starts-behind    3 of 10; ledger 2 worker starts.
#   54-empty-limit      Recovery attempts present with an empty value, Recovery attempt 2.
#   55-both-bad         Recovery attempts "x" and Recovery attempt "y".
#   56-dup-attempt      Recovery attempt twice, Recovery attempts 10.
card_line() { printf -- '- **%s:** %s\n' "$1" "$2"; }
ledger_rows() { # stage starts extra-events...
  local stage="$1" starts="$2" n seq=0 event
  shift 2
  mkdir -p "$repo/state/uat/$stage"
  : >"$repo/state/uat/$stage/attempts.jsonl"
  for ((n = 1; n <= starts; n++)); do
    seq=$((seq + 1))
    printf '{"v":1,"seq":%s,"stage":"%s","event":"worker_started","attempt":%s,"key":"w%s"}\n' \
      "$seq" "$stage" "$n" "$n" >>"$repo/state/uat/$stage/attempts.jsonl"
  done
  for event in "$@"; do
    seq=$((seq + 1))
    printf '{"v":1,"seq":%s,"stage":"%s","event":"%s","attempt":%s,"key":"e%s"}\n' \
      "$seq" "$stage" "$event" "$starts" "$seq" >>"$repo/state/uat/$stage/attempts.jsonl"
  done
}
build_fixture() { # scripts-root
  local scripts_root="$1" stage
  repo="$scratch/fixture-repo"
  rm -rf "$repo" "$AUTOMETTA_ESCALATIONS"
  mkdir -p "$repo/state" "$repo/stage-cards" "$AUTOMETTA_ESCALATIONS/pending"
  {
    printf 'current_stage: null\nstages:\n'
    for stage in 41-default-limit 42-default-both 43-default-attempt 44-bad-limit \
      45-bad-attempt 46-duplicate 47-explicit 48-no-card 49-starts-ahead \
      50-starts-default 51-no-ledger 52-no-starts 53-starts-behind 54-empty-limit \
      55-both-bad 56-dup-attempt; do
      printf '  - id: %s\n    status: verifier_failed\n    started_at: "2026-12-18T09:00:00Z"\n    verifier_attempts: 1\n' "$stage"
    done
  } >"$repo/state/state.yaml"
  c="$repo/stage-cards"
  { printf '# 41\n\n## Metadata\n\n'; card_line 'Recovery attempt' 2; } >"$c/41-default-limit.md"
  { printf '# 42\n\n## Metadata\n\n'; card_line 'Verifier panel' false; } >"$c/42-default-both.md"
  { printf '# 43\n\n## Metadata\n\n'; card_line 'Recovery attempts' 5; } >"$c/43-default-attempt.md"
  { printf '# 44\n\n## Metadata\n\n'; card_line 'Recovery attempts' ten; card_line 'Recovery attempt' 1; } >"$c/44-bad-limit.md"
  { printf '# 45\n\n## Metadata\n\n'; card_line 'Recovery attempts' 10; card_line 'Recovery attempt' 0; } >"$c/45-bad-attempt.md"
  { printf '# 46\n\n## Metadata\n\n'; card_line 'Recovery attempts' 10; card_line 'Recovery attempts' 10; card_line 'Recovery attempt' 1; } >"$c/46-duplicate.md"
  { printf '# 47\n\n## Metadata\n\n'; card_line 'Recovery attempts' 10; card_line 'Recovery attempt' 3; } >"$c/47-explicit.md"
  for stage in 49-starts-ahead 51-no-ledger 52-no-starts; do
    { printf '# %s\n\n## Metadata\n\n' "$stage"; card_line 'Recovery attempts' 10; card_line 'Recovery attempt' 1; } >"$c/$stage.md"
  done
  { printf '# 50\n\n## Metadata\n\n'; card_line 'Verifier panel' false; } >"$c/50-starts-default.md"
  { printf '# 53\n\n## Metadata\n\n'; card_line 'Recovery attempts' 10; card_line 'Recovery attempt' 3; } >"$c/53-starts-behind.md"
  { printf '# 54\n\n## Metadata\n\n'; card_line 'Recovery attempts' ''; card_line 'Recovery attempt' 2; } >"$c/54-empty-limit.md"
  { printf '# 55\n\n## Metadata\n\n'; card_line 'Recovery attempts' x; card_line 'Recovery attempt' y; } >"$c/55-both-bad.md"
  { printf '# 56\n\n## Metadata\n\n'; card_line 'Recovery attempts' 10; card_line 'Recovery attempt' 1; card_line 'Recovery attempt' 1; } >"$c/56-dup-attempt.md"
  ledger_rows 47-explicit 3
  ledger_rows 48-no-card 2
  ledger_rows 49-starts-ahead 2 verdict
  ledger_rows 50-starts-default 3
  ledger_rows 52-no-starts 0 verdict landed
  ledger_rows 53-starts-behind 2
  (
    # shellcheck source=./escalations.sh
    source "$scripts_root/escalations.sh"
    escalations_scan "$repo"
  ) >"$scratch/scan.out" 2>&1 || fail "escalations_scan exited non-zero: $(head -n 3 "$scratch/scan.out")"
}

esc_file() { # stage
  local found
  found="$(find "$AUTOMETTA_ESCALATIONS/pending" -maxdepth 1 -name "*-fixture-repo-$1-verifier_failed.md")"
  [[ -n "$found" && "$(printf '%s\n' "$found" | wc -l | tr -d ' ')" == 1 ]] || fail "no single escalation file for $1"
  printf '%s\n' "$found"
}
fact_lines() { grep -E '^(Attempt|Worker starts|Pinned):' "$1" | tr '\n' '|'; }
has_line() { # stage exact-line label
  local f
  f="$(esc_file "$1")"
  grep -qxF -- "$2" "$f" || fail "$3: missing line [$2] for $1; fact lines: [$(fact_lines "$f")]"
}
no_starts_line() { # stage label
  local f
  f="$(esc_file "$1")"
  if grep -q '^Worker starts' "$f"; then
    fail "$2: $1 carries [$(grep '^Worker starts' "$f")]"
  fi
}
starts_follows_attempt() { # stage label
  local f
  f="$(esc_file "$1")"
  [[ "$(grep -A1 '^Attempt: ' "$f" | sed -n '2p')" == "Worker starts:"* ]] \
    || fail "$2: the Worker starts line for $1 does not directly follow its Attempt line: [$(fact_lines "$f")]"
}

case_default_limit() {
  build_fixture "$root/scripts"
  has_line 41-default-limit "Attempt: 2 of 10, 8 left (default limit)" "default_limit"
}

case_default_both() {
  build_fixture "$root/scripts"
  has_line 42-default-both "Attempt: 1 of 10, 9 left (default attempt and limit)" "default_both"
}

case_default_attempt() {
  build_fixture "$root/scripts"
  has_line 43-default-attempt "Attempt: 1 of 5, 4 left (default attempt)" "default_attempt"
}

case_shared_default() {
  local copy="$scratch/copy"
  rm -rf "$copy"
  mkdir -p "$copy"
  cp -R "$root/scripts" "$copy/scripts"
  grep -q '^RECOVERY_ATTEMPTS_DEFAULT = 10$' "$copy/scripts/lib/reassessment.py" \
    || fail "shared_default: scripts/lib/reassessment.py no longer defines RECOVERY_ATTEMPTS_DEFAULT = 10"
  sed -i.orig 's/^RECOVERY_ATTEMPTS_DEFAULT = 10$/RECOVERY_ATTEMPTS_DEFAULT = 7/' "$copy/scripts/lib/reassessment.py"
  [[ "$(python3 -B "$copy/scripts/lib/reassessment.py" recovery-default)" == 7 ]] \
    || fail "shared_default: the patched copy does not report a default of 7"
  build_fixture "$copy/scripts"
  has_line 42-default-both "Attempt: 1 of 7, 6 left (default attempt and limit)" "shared_default (limit not read from RECOVERY_ATTEMPTS_DEFAULT)"
  has_line 47-explicit "Attempt: 3 of 10, 7 left" "shared_default (explicit limit replaced by the default)"
}

case_malformed() {
  build_fixture "$root/scripts"
  has_line 44-bad-limit "Attempt: malformed Recovery attempts" "malformed (non-numeric limit)"
  has_line 45-bad-attempt "Attempt: malformed Recovery attempt" "malformed (zero attempt)"
  has_line 46-duplicate "Attempt: malformed Recovery attempts" "malformed (duplicate limit line)"
  has_line 55-both-bad "Attempt: malformed Recovery attempt" "malformed (both lines malformed names Recovery attempt)"
  has_line 56-dup-attempt "Attempt: malformed Recovery attempt" "malformed (duplicate attempt line)"
}

case_empty_value() {
  build_fixture "$root/scripts"
  grep -qxF -- '- **Recovery attempts:** ' "$c/54-empty-limit.md" || fail "empty_value: fixture lost its empty Recovery attempts line"
  has_line 54-empty-limit "Attempt: 2 of 10, 8 left (default limit)" "empty_value (an empty value counts as absent)"
}

case_explicit() {
  build_fixture "$root/scripts"
  has_line 47-explicit "Attempt: 3 of 10, 7 left" "explicit"
  no_starts_line 47-explicit "explicit (equal counts are not flagged)"
}

case_no_card() {
  build_fixture "$root/scripts"
  has_line 48-no-card "Attempt: unavailable" "no_card"
  no_starts_line 48-no-card "no_card (no card figure to compare)"
}

case_starts_differ() {
  build_fixture "$root/scripts"
  has_line 49-starts-ahead "Attempt: 1 of 10, 9 left" "starts_differ (card figure kept)"
  has_line 49-starts-ahead "Worker starts: 2 recorded, card says attempt 1" "starts_differ (ahead)"
  starts_follows_attempt 49-starts-ahead "starts_differ (ahead)"
  has_line 50-starts-default "Attempt: 1 of 10, 9 left (default attempt and limit)" "starts_differ (default card figure kept)"
  has_line 50-starts-default "Worker starts: 3 recorded, card says attempt 1" "starts_differ (default attempt)"
  starts_follows_attempt 50-starts-default "starts_differ (default attempt)"
  has_line 53-starts-behind "Attempt: 3 of 10, 7 left" "starts_differ (card figure kept, behind)"
  has_line 53-starts-behind "Worker starts: 2 recorded, card says attempt 3" "starts_differ (behind)"
  starts_follows_attempt 53-starts-behind "starts_differ (behind)"
}

case_starts_quiet() {
  build_fixture "$root/scripts"
  has_line 51-no-ledger "Attempt: 1 of 10, 9 left" "starts_quiet (no ledger)"
  no_starts_line 51-no-ledger "starts_quiet (no ledger file)"
  has_line 52-no-starts "Attempt: 1 of 10, 9 left" "starts_quiet (no worker starts)"
  no_starts_line 52-no-starts "starts_quiet (ledger without worker starts)"
}

case_display_only() {
  build_fixture "$root/scripts"
  local before after
  rm -rf "$AUTOMETTA_ESCALATIONS" "$repo/state/escalated-episodes.json"
  mkdir -p "$AUTOMETTA_ESCALATIONS/pending"
  before="$(cd "$repo" && find stage-cards state/uat state/state.yaml -type f | LC_ALL=C sort | xargs shasum -a 256)"
  [[ -n "$before" ]] || fail "display_only: nothing to fingerprint"
  (
    source "$root/scripts/escalations.sh"
    escalations_scan "$repo"
  ) >"$scratch/scan2.out" 2>&1 || fail "display_only: escalations_scan exited non-zero"
  [[ -n "$(find "$AUTOMETTA_ESCALATIONS/pending" -maxdepth 1 -name '*-49-starts-ahead-*.md')" ]] \
    || fail "display_only: the second scan wrote no escalation for 49-starts-ahead"
  after="$(cd "$repo" && find stage-cards state/uat state/state.yaml -type f | LC_ALL=C sort | xargs shasum -a 256)"
  [[ "$before" == "$after" ]] || fail "display_only: a card, attempt ledger or state.yaml changed while writing escalations"
}

retry_paragraph() {
  awk '/^\*\*Automatic retry\.\*\*/ { print; exit }' "$root/docs/tick-loop.md"
}
case_docs_retry() {
  local paragraph pattern markers marker
  paragraph="$(retry_paragraph)"
  [[ -n "$paragraph" ]] || fail "docs_retry: docs/tick-loop.md has no Automatic retry paragraph"
  pattern="$(awk '/^is_terminal_stall_marker\(\) \{/ { on = 1; next } on && /\) return 0 ;;/ { print; exit }' "$root/scripts/tick.sh")"
  pattern="${pattern%%)*}"
  pattern="$(printf '%s' "$pattern" | tr -d ' ')"
  markers="$(printf '%s' "$pattern" | tr '|' '\n')"
  [[ "$(printf '%s\n' "$markers" | wc -l | tr -d ' ')" -ge 5 ]] \
    || fail "docs_retry: could not read the terminal markers from is_terminal_stall_marker in scripts/tick.sh: [$pattern]"
  grep -qxF verifier_content_refusal <<<"$markers" \
    || fail "docs_retry: scripts/tick.sh is_terminal_stall_marker no longer lists verifier_content_refusal"
  while IFS= read -r marker; do
    [[ -n "$marker" ]] || continue
    grep -qF -- "\`$marker\`" <<<"$paragraph" \
      || fail "docs_retry: the Automatic retry paragraph does not name terminal marker \`$marker\`"
  done <<<"$markers"
}

case_docs_default() {
  local paragraph section
  paragraph="$(retry_paragraph)"
  [[ -n "$paragraph" ]] || fail "docs_default: docs/tick-loop.md has no Automatic retry paragraph"
  ! grep -qF 'defaults 1 and 3' <<<"$paragraph" || fail "docs_default: the Automatic retry paragraph still says defaults 1 and 3"
  grep -qF 'attempt 1 of 10' <<<"$paragraph" \
    || fail "docs_default: the Automatic retry paragraph does not state attempt 1 of 10 for absent metadata"
  section="$(awk '/^### Escalations$/ { on = 1; print; next } on && /^#{2,3} / { exit } on { print }' "$root/docs/tick-loop.md")"
  [[ -n "$section" ]] || fail "docs_default: docs/tick-loop.md has no Escalations section"
  for label in 'Worker starts:' 'malformed' 'default'; do
    grep -qF -- "$label" <<<"$section" || fail "docs_default: the tick-loop Escalations section does not name [$label]"
  done
}

cases=(default-limit default-both default-attempt shared-default malformed empty-value explicit no-card
  starts-differ starts-quiet display-only docs-retry docs-default)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do [[ "$c" == "$1" ]] && selected+=("$c"); done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
if [[ ${#selected[@]} -eq ${#cases[@]} ]]; then
  printf 'PASS: 334-escalation-recovery-display: all %s cases\n' "${#cases[@]}"
else
  printf 'PASS: 334-escalation-recovery-display: cases %s\n' "${selected[*]}"
fi
