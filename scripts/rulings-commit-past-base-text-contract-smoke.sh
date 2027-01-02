#!/usr/bin/env bash
# Frozen contract for stage card 502. A referee's ruling, an approval, a
# proposal and a fixer's note are committed to the card in the primary
# checkout. Text the base already holds no longer refuses that commit; text
# the commit adds still does, and the refusal is named in plain words.
#
# The fixtures are historical and run the candidate's controller and tick on
# throwaway repos with a stub referee, fixer and verifier. The guard is this
# repo's pre-commit hook and strict scanner with synthetic patterns.
#
# Usage: rulings-commit-past-base-text-contract-smoke.sh [case|controls]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT
wanted="${1:-}"
set --
fail() { printf 'FAIL: 502-rulings-commit-past-base-text: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/502-rulings-commit-past-base-text.md
git -C "$root" show bd5202ad265d580755ceeb9cdc64997d4b9ae4c1:scripts/referee-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$outer/referee.sh"
git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/fix-loop-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$outer/fix-loop.sh"
# Synthetic, and assembled so that no guard reading this file can match them.
old="zq-planted""-canary-7193" new="zq-planted""-heron-4410" strict="zq-planted""-[a-z]+-[0-9]{4}"
old_name="qv-private""-otter" new_name="qv-private""-lynx" personal="qv-private""-[a-z]+"
amendment='{"evidence":"EVIDENCE-text","amendment":{"criterion":"1","reads_now":"Show the result.","reads_after":"READS-AFTER show the result or its prefix"}}'
correction='{"evidence":"EVIDENCE-text","test_file":"test-file","proofs":{"requirement":"criterion 1 asks that the output show the result","valid_rejected_before":"old test rejects impl: exit 1","valid_accepted_after":"new test accepts impl: exit 0","invalid_rejected_after":"new test rejects wrong: exit 1"}}'

# begin NAME FIXTURE: source the fixture and seed what the base will hold.
begin() {
  # shellcheck source=/dev/null
  source "$outer/$2.sh"
  case_name="$1"
  mkdir -p "$scratch/$case_name/repo/scripts"
  cp "$root/scripts/publish-guard-strict-scan.sh" "$scratch/$case_name/repo/scripts/"
  chmod +x "$scratch/$case_name/repo/scripts/publish-guard-strict-scan.sh"
  printf 'an old fixture: %s\n' "${base_text-$old}" >"$scratch/$case_name/repo/old.txt"
}
# arm: the hook, both pattern files, and unrelated work in the checkout.
arm() {
  hook="$repo/.git/hooks/pre-commit"
  cp "$root/scripts/git-hooks/pre-commit" "$hook"
  chmod +x "$hook"
  printf '#!/bin/sh\nprintf "\\nHook-Receipt: seen\\n" >>"$1"\n' >"$repo/.git/hooks/commit-msg"
  chmod +x "$repo/.git/hooks/commit-msg"
  printf '*.local\n' >>"$repo/.git/info/exclude"
  if [[ "${1:-}" != unguarded ]]; then
    printf '%s\n' "$strict" >"$repo/.publish-guard-strict.local"
    printf '%s\n' "$personal" >"$repo/.publish-guard.local"
  fi
  printf 'unsaved\n' >>"$repo/check.sh"
  printf 'staged\n' >"$repo/staged.txt"
  git -C "$repo" add staged.txt
  unrelated="$(git -C "$repo" status --porcelain)"
  trees="$(git -C "$repo" worktree list | wc -l)"
  held="$(contents)"
}
# The staged and the unsaved content in the checkout, the card's own aside.
contents() {
  { git -C "$repo" diff --cached --binary -- . ":(exclude)stage-cards/$stage.md"
    printf 'unsaved\n'
    git -C "$repo" diff --binary -- . ":(exclude)stage-cards/$stage.md"; } | shasum -a 256
}
kept() { [[ "$(contents)" == "$held" ]] || die "$1: staged or unsaved work in the checkout changed"; }
# The branch, its index and its files agree about the card, and nothing else moved.
settled() {
  [[ "$(git -C "$repo" symbolic-ref --short HEAD)" == dev ]] && git -C "$repo" show "dev:stage-cards/$stage.md" | cmp -s - "$card" || die "$1: the card on disk is not the card on dev"
  [[ "$(git -C "$repo" status --porcelain)" == "$unrelated" ]] || die "$1: the primary checkout reads $(git -C "$repo" status --porcelain | tr '\n' ',')"
  kept "$1"
  (( $(git -C "$repo" worktree list | wc -l) <= trees )) || die "$1: a scratch worktree is left"
}
# landed LABEL COMMITS AUTHOR TEXT: COMMITS new commits on dev that change only the card.
landed() {
  [[ "$(git -C "$repo" rev-list --count "$base..dev")" == "$2" ]] || die "$1: $(git -C "$repo" rev-list --count "$base..dev") commits reached dev, not $2"
  [[ "$(git -C "$repo" diff --name-only "$base" dev)" == "stage-cards/$stage.md" ]] || die "$1: the commit changes more than the card"
  [[ "$(git -C "$repo" show -s --format='%an <%ae>' dev)" == "$3" ]] || die "$1: the author is $(git -C "$repo" show -s --format='%an <%ae>' dev)"
  git -C "$repo" show -s --format=%B dev | grep -qx 'Hook-Receipt: seen' || die "$1: the operator's hooks did not run"
  grep -qF "$4" "$card" || die "$1: the card lacks '$4'"
  settled "$1"
}
stayed() {
  [[ "$(git -C "$repo" rev-parse dev)" == "${3:-$base}" ]] || die "$1: a refused commit moved dev"
  ! grep -qF "$2" "$card" || die "$1: the refused text is still on the card"
  settled "$1"
}
# plain LABEL TEXT: names the guard or hook and its log, on one line.
plain() {
  local log="state/logs/$stage-leak-guard.log"
  # The log's own name does not count as saying what refused.
  [[ -n "$2" && "$2" != *$'\n'* && "$2" == *"$log"* ]] && grep -qiE 'guard|hook' <<<"${2//"$log"/}" ||
    die "$1: the refusal does not say in one line what refused and where to look: '$2'"
}
# No phrase and no pattern outside the guard's log and what the roles wrote.
confined() {
  local hits
  hits="$(grep -rlF -e "$old" -e "$new" -e "$old_name" -e "$new_name" -e "$strict" -e "$personal" -e 'forbidden phrase' \
    "$repo/state/uat/$stage/attempts.jsonl" "$yaml" "$AUTOMETTA_ESCALATIONS" "$AUTOMETTA_HOME/lifecycle-events" "$scratch/$case_name"/*.log "$scratch/$case_name"/*.out* 2>/dev/null || true)"
  [[ -z "$hits" ]] || die "$1: a phrase or a pattern is quoted in ${hits//$'\n'/ }"
  ! git -C "$repo" log --format=%B dev | grep -qF -e "$new" -e "$new_name" || die "$1: a commit message quotes the phrase"
}
found() { grep -qF "$2" "$repo/state/logs/$stage-leak-guard.log" 2>/dev/null || die "$1: the guard's log does not hold the finding"; }

# ---- the referee's ruling ------------------------------------------------
# ruled NAME KIND EXTRA [AUTHORITY] [unguarded]: rule through the verb.
ruled() {
  begin "$1" referee
  fixture "$sol" "- **Amendment authority:** ${4:-decide-and-flag}"
  arm "${5:-}"
  [[ "$2" != correct ]] || replacement '[[ "$(head -n 1 output)" == impl* ]]'
  ruling "$2" "$3"
}
ruling_lands() {
  [[ "$collected_rc" == 0 && "$(result | jq -r '.status + " " + .next')" == 'ruled reassess' ]] || die "$1: the ruling was refused: $(result | jq -r .reason | cut -c1-90)"
  [[ -f "$repo/$(result | jq -r .decision)" ]] || die "$1: no decision was written"
  landed "$1" 1 "$fable" '## Referee ruling'
  [[ "$(git -C "$repo" show -s --format=%s dev)" == "$stage: referee round 1 ("*")" ]] && git -C "$repo" show -s --format=%b dev | grep -qxF "Autometta-Referee: $fable" || die "$1: the message or trailer changed"
  confined "$1"
}
# Either pattern file alone makes the repo a guarded one.
case_ruling_lands_over_strict_text() {
  ruled strict amend "$amendment"
  rm "$repo/.publish-guard.local"
  rule; ruling_lands strict
}
case_ruling_lands_over_personal_text() {
  # The personal scan reads the card itself, so the old name is on it.
  local base_text=plain
  begin personal referee
  fixture "$sol" "- **Amendment authority:** decide-and-flag"$'\n'"- **Note:** $old_name"
  arm; ruling amend "$amendment"
  rm "$repo/.publish-guard-strict.local"
  rule; ruling_lands personal
}
case_corrected_test_lands() {
  ruled correct correct "$correction"; rule
  ruling_lands correct
  [[ "$(git -C "$repo" show "dev:stage-cards/$stage.md")" == "$(git -C "$work" show "HEAD:stage-cards/$stage.md")" && "$(git -C "$work" rev-parse HEAD^)" == "$wip" ]] ||
    die "correct: the run branch and dev hold different cards"
}
ruling_refused() {
  local label="$1" reason
  refused "$label"
  reason="$(result | jq -r .reason)"
  plain "$label" "$reason"
  stayed "$label" '## Referee ruling'
  unmoved_run "$label"
  confined "$label"
}
unmoved_run() { [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" && -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" ]] || die "$1: the run branch kept a refused ruling"; }
case_ruling_that_adds_text_is_refused() {
  ruled adds-strict amend "$(jq -c --arg t "about $new" '. + {reason:$t}' <<<"$amendment")"; rule
  ruling_refused adds-strict; found adds-strict "$new"
  ruled adds-personal amend "$(jq -c --arg t "about $new_name" '. + {reason:$t}' <<<"$amendment")"; rule
  ruling_refused adds-personal; found adds-personal "$personal"
  ruled adds-correct correct "$(jq -c --arg t "about $new" '. + {reason:$t}' <<<"$correction")"; rule
  ruling_refused adds-correct
}
case_another_hook_refusal_is_plain() {
  local mode
  for mode in guarded unguarded; do
    ruled "hook-$mode" amend "$amendment" decide-and-flag "$mode"
    printf '#!/bin/sh\necho "forbidden phrase %s" >&2\nexit 1\n' "$new" >"$repo/.git/hooks/commit-msg"
    rule
    ruling_refused "hook-$mode"; found "hook-$mode" "$new"
  done
}
case_protected_branch_still_refuses() {
  ruled protected amend "$amendment"
  git -C "$repo" config releasetrain.protectedbranch dev
  rule
  ruling_refused protected
}
case_guard_that_cannot_judge_refuses() {
  ruled bad-pattern amend "$amendment"
  printf '%s[\n' "$strict" >>"$repo/.publish-guard-strict.local"
  rule
  ruling_refused bad-pattern
  result | jq -e '.reason | test("could not judge")' >/dev/null || die "bad-pattern: the refusal does not say the guard could not judge: $(result | jq -r .reason)"
}
# The hook itself moves dev: when it judges the added lines, then in the
# commit, where no pattern file is present.
case_moved_branch_refuses() {
  local other when
  for when in 'true' '[ ! -e .publish-guard-strict.local ]'; do
    rm -f "$outer/moved"
    ruled "moved-${#when}" amend "$amendment"
    other="$(git -C "$repo" commit-tree "$base^{tree}" -p "$base" -m 'operator work')"
    mv "$hook" "$hook.guard"
    printf '#!/bin/sh\nif [ ! -e "%s" ] && %s; then : >"%s"; env -u GIT_INDEX_FILE -u GIT_DIR git -C "%s" update-ref refs/heads/dev %s; fi\nexec "%s"\n' \
      "$outer/moved" "$when" "$outer/moved" "$repo" "$other" "$hook.guard" >"$hook"
    chmod +x "$hook"
    rule
    [[ -e "$outer/moved" ]] || die "setup: the hook was not asked ($when)"
    refused moved
    stayed moved '## Referee ruling' "$other"
    confined moved
  done
}
# The decision cannot be written after the commit, so the commit is undone.
case_failed_decision_undoes_the_commit() {
  ruled undo correct "$correction"
  referee class || die "setup: no dispatch"
  wait_referee
  chmod 555 "$repo/state/uat/$stage/referee/1"
  collected_rc=0; referee || collected_rc=$?
  chmod 755 "$repo/state/uat/$stage/referee/1"
  refused undo
  stayed undo '## Referee ruling'
  unmoved_run undo
}

# ---- the parked proposal and the operator's approval ---------------------
approve() { rc=0; ctl approve-amendment "$repo" "$stage" 1 --note "$1" >"$scratch/$case_name/approve.out" 2>&1 || rc=$?; }
case_parked_and_approved_lands() {
  export AUTOMETTA_CONTROLLER_IDENTITY='Claude Opus 5.6 <claude-opus-5-6@local>'
  ruled approved amend "$amendment" park; rule
  [[ "$(result | jq -r .status)" == ruled ]] || die "approved: the proposal was refused: $(result | jq -r .reason)"
  landed proposal 1 "$AUTOMETTA_CONTROLLER_IDENTITY" PROPOSED-AMENDMENT
  local proposed; proposed="$(git -C "$repo" rev-parse dev)"
  approve "about $new"
  [[ "$rc" != 0 ]] || die "approved: a note that adds a phrase was committed"
  stayed refused-note "$new" "$proposed"
  confined refused-note
  approve 'NOTE yes'
  [[ "$rc" == 0 ]] || die "approved: approve-amendment exited $rc: $(tail -n 1 "$scratch/$case_name/approve.out" | cut -c1-90)"
  landed approved 2 "$AUTOMETTA_CONTROLLER_IDENTITY" 'NOTE yes'
}
case_proposal_that_adds_text_is_refused() {
  ruled proposal-adds amend "$(jq -c --arg t "about $new" '. + {reason:$t}' <<<"$amendment")" park; rule
  refused proposal-adds
  plain proposal-adds "$(result | jq -r .reason)"
  stayed proposal-adds PROPOSED-AMENDMENT
  confined proposal-adds
}

case_rebrief_follows_the_same_rules() {
  begin rebrief referee
  fixture "$sol"
  arm
  printf 'REBRIEF-text from %s\n' "$wip" >"$src/text"
  ctl rebrief "$repo" "$stage" "$src/text" "$wip" >"$scratch/$case_name/rebrief.out" 2>&1 || die "rebrief was refused: $(tail -n 1 "$scratch/$case_name/rebrief.out" | cut -c1-120)"
  [[ "$(git -C "$repo" rev-list --count "$base..dev")" == 1 ]] || die "rebrief: no commit on dev"
  grep -qF REBRIEF-text "$card" || die "rebrief: the card lacks the text"
  settled rebrief
  printf 'about %s from %s\n' "$new" "$wip" >"$src/text"
  ! ctl rebrief "$repo" "$stage" "$src/text" "$wip" >"$scratch/$case_name/rebrief.out" 2>&1 || die "rebrief: text that adds a phrase was committed"
  [[ "$(git -C "$repo" rev-list --count "$base..dev")" == 1 ]] || die "rebrief: a refused re-brief moved dev"
  { git -C "$repo" show "dev:stage-cards/$stage.md"; printf '\n%s\n' "$(cat "$src/text")"; } | cmp -s - "$card" || die "rebrief: the card is not its committed text and the refused text left for review"
  kept rebrief
  plain rebrief "$(grep card-append "$scratch/$case_name/rebrief.out" | head -n 1)"
  confined rebrief
}

# ---- the loop ------------------------------------------------------------
# closed_with LABEL REASON: the loop is closed, and says why, everywhere.
closed_with() {
  local label="$1" said
  said="$(yq -r '.stages[0].fix_loop.refusal // ""' "$yaml")"
  [[ "$(yq -r '.stages[0].fix_loop | .state + " " + .reason' "$yaml")" == "closed $2" ]] || die "$label: the loop is $(yq -r '.stages[0].fix_loop | .state + " " + (.reason // "")' "$yaml"), not closed $2"
  [[ "${3:-}" == any ]] && [[ -n "$said" ]] || plain "$label" "$said"
  jq -se --arg s "$said" --arg r "$2" '[.[] | select(.event == "fix_loop_closed")] | length == 1 and .[0].reason == $r and .[0].refusal == $s' \
    "$repo/state/uat/$stage/attempts.jsonl" >/dev/null || die "$label: the closing event does not carry the refusal"
  escalations_scan "$repo" >/dev/null 2>&1
  grep -F "closed its fix loop" "$scratch/$case_name/tick.log" | grep -qF -- "$said" || die "$label: the closing log line does not carry the refusal"
  grep -rqF -- "$said" "$AUTOMETTA_ESCALATIONS/pending" || die "$label: the escalation does not carry the refusal"
  confined "$label"
}
in_loop() {
  begin "$1" referee
  fixture "$sol" $'- **Amendment authority:** decide-and-flag\n- **Loop allowance:** 9000000'
  arm
  jq '.criteria[0].failure_class="card"' "$verdict" >"$src/report"
  cp "$src/report" "$verdict"
  verdict_sha="$(shasum -a 256 <"$verdict" | awk '{print $1}')"
  ruling amend "$2"
  fix_loop_on_fail "$repo" "$yaml" "$stage" "$verdict" "" >"$scratch/$case_name/tick.log" 2>&1
  wait_referee
  [[ "${3:-}" != edit-card ]] || printf 'operator edit\n' >>"$card"
  fix_loop_drive "$repo" "$yaml" "$stage" "$(fix_loop_row "$yaml" "$stage")" "" >>"$scratch/$case_name/tick.log" 2>&1
}
case_loop_goes_on_after_a_ruling() {
  in_loop loop-lands "$amendment"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$wip" && "$(field .fix_loop.state)" == open ]] ||
    die "the ruling did not send the candidate to a fresh verifier: $(field .status), loop $(field .fix_loop.state), $(field .fix_loop.reason)"
  [[ "$(field '.fix_loop.refusal // "none"')" == none ]] || die "an accepted ruling left a refusal"
  confined loop-lands
}
case_loop_names_a_refused_ruling() {
  in_loop loop-refused "$(jq -c --arg t "about $new" '. + {reason:$t}' <<<"$amendment")"
  closed_with loop-refused class
  stayed loop-refused '## Referee ruling'
}
# Any other refusal of a ruling is named in the same places.
case_loop_names_a_ruling_refused_for_another_cause() {
  in_loop loop-other "$amendment" edit-card
  closed_with loop-other class any
  [[ "$(field .fix_loop.refusal)" == "$(jq -rs 'map(select(.event == "referee_ruling"))[-1].reason' "$loop")" ]] || die "loop-other: the refusal is not the ruling's reason"
}

# ---- the fixer's note ----------------------------------------------------
# fix_rounds NAME PHRASE [PLAN]: the fixer's defect class carries PHRASE, in
# every round or, for the plan `once`, in the first.
fix_rounds() {
  begin "$1" fix-loop
  verdicts I1 P
  [[ "${3:-}" != frozen ]] || fixer_plan frozen frozen
  # The stub fixer's envelope takes its defect class from FIX_CLASS.
  export FIX_CLASS="${2:+about $2}" FIX_CLASS_ROUNDS=99
  [[ "${3:-}" != once ]] || FIX_CLASS_ROUNDS=1
  python3 - "$scratch/bin/op-fetch" <<'PY'
import sys
text = open(sys.argv[1]).read()
for old, new in (('"stale output"', '$ENV.FIX_CLASS'), ('\nsleep 1\n', '\nsleep 1\n[[ -n "$FIX_CLASS" && "$n" -le "$FIX_CLASS_ROUNDS" ]] || export FIX_CLASS="stale output"\n')):
    assert text.count(old) == 1
    text = text.replace(old, new)
open(sys.argv[1], "w").write(text)
PY
  fixture
  arm
  drive 14
}
case_fixer_note_lands() {
  fix_rounds note ''
  ev_is fix_collected 'length == 1 and .[0].outcome == "fixed"' || die "the round was not collected as fixed: $(loop_events fix_collected | jq -r '.[].reason' | head -n 1 | cut -c1-200)"
  [[ "$(field .status)" == completed && "$(cat "$case_dir/fixer-calls")" == 1 && "$(closed_reason)" == passed ]] || die "the stage did not land after one fixer: $(field .status), $(closed_reason)"
  git -C "$repo" show "dev:stage-cards/$stage.md" | grep -qF 'Fixer round 1' || die "dev lacks the fixer's note"
  settled note
  confined note
}
case_fixer_note_that_adds_text_is_refused() {
  fix_rounds note-adds "$new"
  ev_is fix_collected 'length == 2 and all(.[]; .outcome == "refused")' || die "the notes were not refused: $(loop_events fix_collected | jq -c 'map(.outcome)')"
  plain note-adds "$(loop_events fix_collected | jq -r '.[0].reason')"
  closed_with note-adds repeated-refusals
  stayed note-adds 'Fixer round'
}
case_loop_that_passes_keeps_no_refusal() {
  fix_rounds note-once "$new" once
  ev_is fix_collected 'map(.outcome) == ["refused","fixed"]' || die "the rounds were $(loop_events fix_collected | jq -c 'map(.outcome)')"
  [[ "$(field .status)" == completed && "$(closed_reason)" == passed ]] || die "the second round did not land: $(field .status), $(closed_reason)"
  [[ "$(field '.fix_loop.refusal // "none"')" == none ]] && ev_is fix_loop_closed 'all(.[]; has("refusal") | not)' || die "a loop that passed keeps a refusal"
  confined note-once
}
case_refused_round_of_another_cause_is_named() {
  fix_rounds note-other '' frozen
  closed_with note-other repeated-refusals any
  [[ "$(field .fix_loop.refusal)" == "$(loop_events fix_collected | jq -r '.[-1].reason')" ]] || die "note-other: the refusal is not the last round's reason"
}

# ---- controls ------------------------------------------------------------
case_unguarded_repo_commits_as_before() { ruled unguarded amend "$amendment" decide-and-flag unguarded; rule; ruling_lands unguarded; }
case_guard_without_a_hook_commits_as_before() {
  ruled unhooked amend "$amendment"
  chmod -x "$hook"
  rule; ruling_lands unhooked
}
case_clean_base_commits_as_before() { base_text=plain ruled clean amend "$amendment"; rule; ruling_lands clean; }

# Refused before any commit is tried, as today.
case_checkout_that_is_not_ready_refuses() {
  local base_text=plain
  ruled dirty amend "$amendment"
  referee class || die "setup: no dispatch"
  wait_referee
  printf 'operator edit\n' >>"$card"
  collected_rc=0; referee || collected_rc=$?
  refused dirty
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" && "$(tail -n 1 "$card")" == 'operator edit' ]] || die "dirty: the operator's edit was lost or committed"
  ruled elsewhere amend "$amendment"
  git -C "$repo" switch -qc elsewhere
  rule
  refused elsewhere
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" && "$(git -C "$repo" rev-parse elsewhere)" == "$base" ]] || die "elsewhere: a ruling was committed off the base branch"
}

risks=(ruling-lands-over-strict-text ruling-lands-over-personal-text corrected-test-lands ruling-that-adds-text-is-refused another-hook-refusal-is-plain
  protected-branch-still-refuses guard-that-cannot-judge-refuses moved-branch-refuses failed-decision-undoes-the-commit
  parked-and-approved-lands proposal-that-adds-text-is-refused rebrief-follows-the-same-rules loop-goes-on-after-a-ruling loop-names-a-refused-ruling
  loop-names-a-ruling-refused-for-another-cause fixer-note-lands fixer-note-that-adds-text-is-refused loop-that-passes-keeps-no-refusal
  refused-round-of-another-cause-is-named)
controls=(unguarded-repo-commits-as-before guard-without-a-hook-commits-as-before clean-base-commits-as-before checkout-that-is-not-ready-refuses)
selected=()
for name in "${risks[@]}" "${controls[@]}"; do
  if [[ -z "$wanted" || "$name" == "$wanted" ]]; then selected+=("$name"); fi
done
if [[ "$wanted" == controls ]]; then selected=("${controls[@]}"); fi
(( ${#selected[@]} > 0 )) || fail "no such case: $wanted"
reasons=""
for name in "${selected[@]}"; do
  set +e
  ( set -e; "case_${name//-/_}" ) >"$outer/log" 2>"$outer/err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+="${reasons:+; }$name: $(grep -v '^[[:space:]]*$' "$outer/err" | tail -n 1 || true)"
  else
    printf 'PASS %s\n' "$name"
  fi
done
[[ -z "$reasons" ]] || fail "$reasons"
# AUTOMETTA-CONTRACT-END

printf 'PASS: 502-rulings-commit-past-base-text: %s case(s)\n' "${#selected[@]}"
