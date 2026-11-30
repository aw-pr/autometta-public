#!/usr/bin/env bash
# Frozen contract for stage card 203. The recovery policy, the negative list,
# the card template and five orchestration skills describe the fix loop, and a
# chat may resolve a landing conflict that then needs a fresh PASS. Prose
# only: each case reads one named surface with grep over whitespace-flattened
# text. The regression cases keep the ten-attempt default and the closed-list
# rule of card-review item 10 reading as landed.
#
# Usage: loop-policy-docs-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$root"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 203-loop-policy-docs: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/203-loop-policy-docs.md
flat() { [[ -s "$1" ]] || { echo "unreadable: $1" >&2; return 1; }; tr '\n' ' ' <"$1" | tr -s ' \t'; }
# need <file> <label> <ERE...>: every pattern must match the flattened file.
need() {
  local file="$1" label="$2" text pattern
  shift 2
  text="$(flat "$file")" || return 1
  for pattern in "$@"; do
    printf '%s' "$text" | grep -Eiq -- "$pattern" || { echo "$file: $label: no match for /$pattern/" >&2; return 1; }
  done
}
# lack <file> <label> <ERE...>: no pattern may match.
lack() {
  local file="$1" label="$2" text pattern
  shift 2
  text="$(flat "$file")" || return 1
  for pattern in "$@"; do
    if printf '%s' "$text" | grep -Eiq -- "$pattern"; then echo "$file: $label: still matches /$pattern/" >&2; return 1; fi
  done
}
# The conflict rule, read in one sentence: a chat resolves a landing conflict
# only where the run's start prompt allows it, and the result needs a fresh PASS.
# The conflict rule, by key terms and in any order, case-insensitively: conflict,
# resolve or resolution, fresh PASS or fresh verdict, the tick never resolves
# one, and the run's start prompt.
conflict_rule_terms() {
  local file="$1" label="$2"
  need "$file" "$label" 'conflict' 'resolv|resolution' 'fresh (verifier )?(PASS|verdict)' 'start prompt|run.s prompt|start-prompt' 'tick[^.]*never[^.]*(resolv|resolution)|never[^.]*tick[^.]*resolv|(resolv|resolution)[^.]*tick[^.]*never'
}
bare_ban='spend caps; resolving a merge conflict\.|requeue, resolve a merge conflict, force-push'

case_policy_claude() {
  need CLAUDE.md "fix loop" 'fix loop' 'fixer' 'referee' 'Fix rounds' 'Loop allowance'
}
case_policy_contract() {
  need docs/dispatch-contract.md "recovery policy" 'fix loop' 'fixer' 'ten total worker attempts' 'Fix rounds'
  lack docs/dispatch-contract.md "stale default" 'three total worker' 'or a fourth attempt need explicit'
}
case_policy_tick_loop() {
  need docs/tick-loop.md "recovery policy" 'fix loop' 'Fix rounds' 'Loop allowance' 'ten total worker attempts'
  lack docs/tick-loop.md "stale default" 'records three total worker attempts'
}
case_negative_list() {
  local file
  for file in docs/dispatch-contract.md docs/tick-loop.md; do
    conflict_rule_terms "$file" "negative list"
    need "$file" "negative list" 'referee' 'Amendment authority|frozen'
    lack "$file" "bare conflict ban" "$bare_ban"
  done
}
case_template() {
  need templates/stage-card.md "template" 'Fix rounds[^.]*10' 'Loop allowance' 'Amendment authority' 'decide-and-flag' 'ten total worker attempts'
  lack templates/stage-card.md "stale default" 'Three total worker attempts'
}
case_skill_escalations() {
  need skills/autometta-escalations/SKILL.md "escalations skill" 'fix loop' 'fixer' 'referee' 'Fix rounds'
}
case_skill_yolo() {
  need skills/yolo/SKILL.md "yolo skill" 'fix loop' 'referee'
  conflict_rule_terms skills/yolo/SKILL.md "yolo skill"
  lack skills/yolo/SKILL.md "bare conflict ban" "$bare_ban"
}
case_skill_watchers() {
  conflict_rule_terms skills/watch-the-watchers/SKILL.md "watch-the-watchers skill"
  lack skills/watch-the-watchers/SKILL.md "bare conflict ban" "$bare_ban"
}
case_skill_requeue() {
  need skills/autometta-requeue/SKILL.md "requeue skill" 'fix loop' 'fixer' 'Fix rounds'
}
case_skill_run_design() {
  need skills/autometta-run-design/SKILL.md "run-design skill" 'fix loop' 'Fix rounds' 'Loop allowance' 'Amendment authority'
}
case_skill_card_review() {
  need skills/autometta-card-review/SKILL.md "card-review skill" 'fix loop' 'Amendment authority' 'decide-and-flag'
}
case_regress_ten_attempts() {
  need CLAUDE.md "ten attempts" 'ten total worker attempts per stage'
  need skills/autometta-escalations/SKILL.md "ten attempts" 'ten total implementation attempts per stage'
  need skills/autometta-requeue/SKILL.md "ten attempts" 'ten total implementation attempts per stage'
  need skills/autometta-run-design/SKILL.md "ten attempts" 'ten total worker attempts per stage' 'Recovery attempts: 10'
  need templates/stage-card.md "ten attempts" 'Recovery attempts:\*\* 10'
}
case_regress_item_ten() {
  need skills/autometta-card-review/SKILL.md "item 10" 'A finish line for verifier judgement' 'closed list of named cases' 'additional_findings' 'P-20261130-b587'
  need templates/verifier-prompt.md "rule 11" 'FOLLOW-UP'
}

all_cases=(policy-claude policy-contract policy-tick-loop negative-list template skill-escalations skill-yolo skill-watchers skill-requeue skill-run-design skill-card-review regress-ten-attempts regress-item-ten)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  set +e
  ( set -e; "case_${name//-/_}" ) 2>"$scratch/err" >/dev/null
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/err" | tail -n 1 || true)"); fi
done
if (( ${#reasons[@]} > 0 )); then fail "$(IFS=';'; printf '%s' "${reasons[*]}")"; fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 203-loop-policy-docs: the policy, the negative list, the template and the skills describe the fix loop (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases): 203-loop-policy-docs\n' "$ran" "${#all_cases[@]}"
fi
