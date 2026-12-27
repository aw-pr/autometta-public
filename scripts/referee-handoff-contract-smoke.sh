#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/344-referee-handoff.md
load_fixture() {
  git -C "$root" show "2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/$1-contract-smoke.sh" |
    sed '/^root=/d; /^all_cases=/,$d' >"$outer/setup"
  source "$outer/setup"
}
exercise() {
  local case_name="$1" authority=decide-and-flag rc=0 needle=CLAIM-the-test-reads-line-one
  if [[ "$case_name" == dispute || "$case_name" == blocked ]]; then
    load_fixture fix-collect
    [[ "$case_name" != blocked ]] || needle=REASON-no-tool
    held "$case_name" "$case_name" "$needle"
    grep -Fq "refs/autometta/fixes/$stage/held-1" "$out" || die "missing held ref: $(tail -1 "$out")"
    return
  fi
  load_fixture referee
  [[ "$case_name" != park ]] || authority=park
  fixture "$sol" "- **Amendment authority:** $authority"$'\n- **Loop allowance:** 9000000'
  local prior decision="state/uat/$stage/referee/1/decision.json"
  prior="$(git -C "$repo" commit-tree "$base^{tree}" -p "$base" -m predecessor)"
  git -C "$repo" merge --ff-only "$prior" >/dev/null
  git -C "$work" rebase --onto "$prior" "$base" >/dev/null
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" update-ref "refs/heads/wip/$stage-attempt-1" "$wip"
  state_apply_json "$yaml" '.stages[0] |= (.lands_after="98-head" | .wip_commit=$wip)
    | .stages += [{id:"98-head",status:"completed",integration:{state:"merged"},commit:$prior}]' \
    --arg prior "$prior" --arg wip "$wip"
  jq '.criteria[0].failure_class="card" | .criteria += [(.criteria[0] | .id=2 | .failure_class="implementation")]' "$verdict" >"$src/report"
  cp "$src/report" "$verdict"
  verdict_sha="$(shasum -a 256 <"$verdict" | awk '{print $1}')"
  ruling amend "$(jq -c '. + {evidence:"Only the reading changes"}' <<<"$amend")"
  fix_loop_on_fail "$repo" "$yaml" "$stage" "$verdict" ""
  wait_referee
  if [[ "$case_name" != park && "$case_name" != allowed ]]; then
    state_apply_json "$yaml" '.stages[1].integration.state="awaiting"'
  fi
  fix_loop_drive "$repo" "$yaml" "$stage" "$(fix_loop_row "$yaml" "$stage")" ""
  jq -se 'map(select(.event=="referee_ruling")) | length==1 and .[0].kind=="amend" and .[0].status=="ruled"' "$loop" >/dev/null || die "missing amendment ruling"
  if [[ "$case_name" == park ]]; then
    jq -se 'any(.[]; .event=="referee_ruling" and .next=="park" and .flagged==false) and
      any(.[]; .event=="fix_loop_closed" and .reason=="class" and (has("reassessment_refused")|not)) and
      all(.[]; .event!="reassessed")' "$loop" >/dev/null || die "wrong parked outcome"
    [[ ! -e "$repo/$decision" && "$(field .status)" == verifier_failed && "$(field .reassessment)" == null ]] || die "park applied"
    no_flag park
    grep -Fq PROPOSED-AMENDMENT "$card" || die "missing proposal"
    return
  fi
  jq -e --arg w "$wip" '.referee.kind=="amend" and .route=="evidence" and .candidate==$w and
    .referee.reads_after=="READS-AFTER show the result or its prefix" and .referee.old_digest==.referee.new_digest' "$repo/$decision" >/dev/null || die "lost decision"
  jq -se --arg d "$decision" 'any(.[]; .event=="referee_ruling" and .next=="reassess" and .flagged and .decision==$d)' "$loop" >/dev/null || die "not routed to reassess"
  if [[ "$case_name" == allowed ]]; then
    [[ "$(field .fix_loop.state)" == open ]] || die "eligible loop closed"
    armed
    return
  fi
  [[ "$(field .status)" == verifier_failed && "$(field .fix_loop.state)" == closed && "$(field .reassessment)" == null ]] || die "bypassed predecessor"
  jq -se 'all(.[]; .event!="reassessed") and (map(select(.event=="fix_loop_closed")) | length==1 and .[0].reason=="class")' "$loop" >/dev/null || die "wrong closure"
  if [[ "$case_name" == refused ]]; then
    jq -se --arg d "$decision" 'any(.[]; .event=="fix_loop_closed" and .reassessment_refused.decision==$d and
      (.reassessment_refused.reason | strings | contains("predecessor has not landed")))' "$loop" >/dev/null ||
      die "class close lacks reassessment refusal and decision path"
    return
  fi
  state_apply_json "$yaml" '.stages[1].integration.state="merged"'
  if [[ "$case_name" == retry ]]; then
    ctl reassess "$repo" "$stage" "$repo/$decision"
    armed
    return
  fi
  [[ "$case_name" != stale ]] || set_field '.verifier_started_at="2026-01-01T00:15:00Z" | .verifier_attempts=2'
  unset RULING_SRC
  ctl recovery-plan "$repo" "$stage" >"$src/form"
  ctl repair-activity "$repo" "$stage" claim "$src/form" Alice >/dev/null
  ctl repair-activity "$repo" "$stage" fixing "$src/form" >/dev/null
  local before
  before="$(git -C "$work" status --porcelain)"
  cp "$repo/$decision" "$src/before"
  ( main fix "$repo" "$stage" ) >"$out" 2>&1 || rc=$?
  if [[ "$case_name" == stale ]]; then
    [[ "$rc" == 0 && "$(field .fixer_round)" == 1 && "$(field .fixer_pid)" =~ ^[0-9]+$ ]] || die "prior episode blocked fix: $(tail -1 "$out")"
    return
  fi
  [[ "$rc" == 3 && "$(field .fixer_round)" == null && "$(field .fixer_pid)" == null && ! -e "$repo/state/uat/$stage/fix/1" && "$(captures)" == 1 ]] ||
    die "pending amendment: fix returned $rc, round $(field .fixer_round)"
  grep -Fq "$decision" "$out" && grep -iq reassess "$out" || die "no recovery direction"
  cmp "$repo/$decision" "$src/before"
  [[ "$(git -C "$work" status --porcelain)" == "$before" && "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] || die "checkout moved"
}
armed() {
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$wip" && "$(yq -r .current_stage "$yaml")" == "$stage" ]] || die "not armed"
  jq -se --arg w "$wip" 'map(select(.event=="reassessed")) | length==1 and .[0].candidate==$w and .[0].route=="evidence"' "$loop" >/dev/null || die "wrong reassessment"
  jq -e --slurpfile original "$repo/$decision" '.==$original[0]' "$repo/$(field .reassessment.archive)/decision.json" >/dev/null || die "wrong archived decision"
}
export PYTHONDONTWRITEBYTECODE=1
cases=(refused chat allowed park retry stale dispute blocked)
failed=0
ran=0
for name in "${cases[@]}"; do
  [[ $# == 0 || "$1" == "$name" ]] || continue
  ran=1
  set +e
  (set -e; exercise "$name") >"$outer/log" 2>&1
  code=$?
  set -e
  if ((code)); then
    printf 'FAIL: 344-referee-handoff: %s: %s\n' "$name" "$(tail -1 "$outer/log")" >&2
    failed=1
  else
    echo "ok $name"
  fi
done
((ran && failed == 0)) || exit 1
# AUTOMETTA-CONTRACT-END
echo "PASS: 344-referee-handoff"
