#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 345-corrected-contract-base: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/345-corrected-contract-base.md
git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/referee-contract-smoke.sh |
  sed -n '/^export AUTOMETTA_ROOT=/,/^all_cases=/{ /^all_cases=/!p; }' >"$scratch/fixture"
source "$scratch/fixture"
context() (
  cd "$work"
  python3 -B "$root/scripts/verify-sdk.py" --contract-context "stage-cards/$stage.md" --reassessment-base-tip "$base"
)
receipt="$scratch/receipt"
read_context() {
  rc=0
  context >"$receipt" 2>&1 || rc=$?
}
has() { grep -Fq -- "$1" "$receipt"; }
ordinary_scope() {
  [[ "$rc" == 0 ]] && has 'combined card and worktree check PASS' &&
    has "--base $base\`" && has "git diff $base $applied_candidate." &&
    has "Referee ruling: $1." && has "Previous digest: $old_digest. Current digest: $applied_digest." &&
    has "EVIDENCE-text" || { cat "$receipt" >&2; fail "$1: incomplete reassessment or changed dispatch scope"; }
}
no_baseline() {
  if has 'Corrected contract baseline:'; then fail "$1: unbound baseline"; fi
}

case_name=c-tighten
case_c_tighten
read_context
ordinary_scope tighten
no_baseline tighten

case_name=c-correct
case_c_correct
git -C "$work" diff --name-only "$base" HEAD | grep -Fxq output || fail 'missing implementation diff'
git -C "$work" diff --name-only "$base" HEAD | grep -Fxq check.sh || fail 'missing test diff'
read_context
ordinary_scope correct
notice="Corrected contract baseline: $applied_candidate for check.sh only ($applied_digest)."
policy="Review the full scope against $base. Report the authorised correction separately. Explicit frozen criteria still apply. If a frozen criterion conflicts with the correction, report the conflict and withhold PASS."
missing=0
[[ "$(grep -c '^Corrected contract baseline:' "$receipt")" == 1 ]] &&
  grep -Fxq "$notice" "$receipt" && grep -Fxq "$policy" "$receipt" || missing=1
[[ "$(field .dispatch_base_tip)" == "$base" ]] || fail 'dispatch base moved'

# A matching assertion digest alone cannot identify the corrected file.
printf '\n# later change\n' >>"$work/check.sh"
read_context
has "actual=$applied_digest" || fail 'outside-block edit missed the named test'
no_baseline dirty
git -C "$work" restore check.sh
set_field ".reassessment.candidate = \"$wip\""
read_context
has 'combined card and worktree check PASS' || fail 'candidate mismatch missed checker'
no_baseline stale
set_field ".reassessment.candidate = \"$applied_candidate\""

set_field ".dispatch_base_tip = \"$wip\""
read_context
has "--base $base" || fail 'dispatch mismatch missed checker'
no_baseline dispatch
set_field ".dispatch_base_tip = \"$base\""

# Even identical test bytes on a later commit do not bind that HEAD.
git -C "$work" commit --allow-empty -qm later
read_context
has 'combined card and worktree check PASS' || fail 'later HEAD missed checker'
no_baseline later
git -C "$work" checkout -q --detach "$applied_candidate"

mkdir -p "$work/scripts"
echo 'echo unmarked' >"$work/scripts/other-smoke.sh"
read_context
[[ "$rc" != 0 ]] && has 'other-smoke.sh' && has 'Contract check: FAIL' ||
  { cat "$receipt" >&2; fail 'unrelated smoke escaped change gate'; }
rm "$work/scripts/other-smoke.sh"
printf '\n' >>"$repo/$(field .reassessment.archive)/decision.json"
read_context
[[ "$rc" != 0 ]] && has 'reassessment handoff has changed' || fail 'archive tamper accepted'
no_baseline tamper
(( missing == 0 )) || fail 'correct: missing exact test baseline or frozen-criteria guidance'
# AUTOMETTA-CONTRACT-END
echo 'PASS: 345-corrected-contract-base'
