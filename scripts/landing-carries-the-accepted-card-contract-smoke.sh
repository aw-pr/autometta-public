#!/usr/bin/env bash
# Frozen contract for stage card 448. A reassessed run whose card a referee
# corrected lands by itself when the base's card is the accepted one and adds
# only recovery metadata. Every other difference still waits for a person.
#
# Landings run through the tick's own functions over throwaway repositories with
# real commits, run worktrees and rebases. No agent starts.
#
# Usage: landing-carries-the-accepted-card-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 448-landing-carries-the-accepted-card: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/448-landing-carries-the-accepted-card.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home" HOME="$scratch/user"
export XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }
stage=02-stage
card="stage-cards/$stage.md"
old_digest="sha256:$(printf '%064d' 1)"
new_digest="sha256:$(printf '%064d' 2)"
g() { git -C "$repo" "$@"; }
s() { state_json "$state" | jq -r --arg id "$stage" "[.stages[] | select(.id == \$id)][0]$1 // empty"; }
save() { g add -A && g commit -qm "$1"; }
parking_line() { grep 'left standing' "$out" | tail -n 1 | cut -d' ' -f2-; }

# print_card <attempt> <digest>: the card as it was dispatched.
print_card() {
  cat <<CARD
# Stage card $stage: Give phones the full list

## Metadata

- **Orchestrator:** Fixture <fixture@local>
- **Recovery attempts:** 10
- **Recovery attempt:** $1

## Acceptance criteria

1. The phone shows the full list.

## Contract test

- **Test file:** tests/list.sh
- **Assertions digest:** $2

## Recovery log

No worker attempts.
CARD
}
ruling() { printf '\n## Referee ruling\n\nRound 1 (correct).\nReason: the key press left the page.\nPrevious digest: %s\nCurrent digest: %s\n' "$old_digest" "$new_digest"; }
fixer_log() { printf '\n## Recovery log\n\n- Fixer round 1, dispatched 2026-12-23T23:32:22Z. Fixed the entrance.\n'; }
repair_log() { printf '\n## Recovery log\n\n- Attempt 1 failed criterion 1. Attempt 2 is the direct repair.\n'; }

# new_repo <name> [no-ledger]: a stage dispatched from the seed commit.
new_repo() {
  repo="$scratch/$1"
  state="$repo/state/state.yaml"
  out="$scratch/$1.log"
  export AUTOMETTA_ESCALATIONS="$scratch/escalations-$1"
  mkdir -p "$repo/stage-cards" "$repo/tests" "$repo/state/verifiers" "$repo/state/logs" "$AUTOMETTA_ESCALATIONS"
  git -C "$repo" init -qb dev
  g config user.name Fixture
  g config user.email fixture@local
  g config commit.gpgsign false
  printf '/state\n' >"$repo/.gitignore"
  if [[ "${2:-}" != no-ledger ]]; then
    mkdir "$repo/memory"
    printf 'memory/facts.jsonl merge=union\n' >"$repo/.gitattributes"
    printf '{"subject":"seed","predicate":"note","object":"one"}\n' >"$repo/memory/facts.jsonl"
  fi
  seq 1 20 >"$repo/shared.txt"
  printf 'old test\n' >"$repo/tests/list.sh"
  print_card 1 "$old_digest" >"$repo/$card"
  save seed
  base="$(g rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$repo/$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  jq -n --arg id "$stage" --arg base "$base" '{version:1,current_stage:$id,stages:[{id:$id,run_id:"run-20260101-000000",status:"in_progress",
    worker:"Codex Fixture <worker@local>",verifier:"Claude Fixture <verifier@local>",base_branch:"dev",dispatch_base_tip:$base,verifier_attempts:2}]}' >"$state"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$stage.json"
  printf '{"tokens_spent":0,"token_cap_total":100000,"consecutive_failures":0,"consecutive_failure_cap":3}\n' >"$repo/state/budget.json"
}
# The referee commits the corrected card and test on the run branch and the same
# card on the base. A repair follows on the run branch.
referee_and_repair() {
  { print_card 1 "$new_digest"; ruling; } >"$scratch/corrected"
  cp "$scratch/corrected" "$work/$card"
  printf 'corrected test\n' >"$work/tests/list.sh"
  git -C "$work" add -A
  git -C "$work" commit -qm 'referee round 1 (correct)'
  cp "$scratch/corrected" "$repo/$card"
  save 'referee round 1 (correct)'
  printf 'repair\n' >"$work/work.txt"
  git -C "$work" add work.txt
  git -C "$work" commit -qm repair
}
# The base records the fixer round and then the operator's repair, one commit each.
base_records_recovery() {
  { cat "$scratch/corrected"; fixer_log; } >"$repo/$card"
  save 'record fixer round 1'
  { print_card 2 "$new_digest"; ruling; fixer_log; repair_log; } >"$repo/$card"
  save 'record the repair'
}
# accept: bind the reassessment to the primary card as it now stands.
accept() {
  local archive="state/uat/$stage/reassessments/1" handoff card_sha
  candidate="$(git -C "$work" rev-parse HEAD)"
  g branch -f "wip/$stage" "$candidate"
  mkdir -p "$repo/$archive"
  cp "$repo/$card" "$repo/$archive/card.md"
  printf '{"episode":{"report_sha256":null}}\n' >"$repo/$archive/decision.json"
  printf 'evidence\n' >"$repo/$archive/evidence.md"
  printf '{}\n' >"$repo/$archive/worker.json"
  handoff="$(PYTHONPATH="$root/scripts/lib" python3 -B -c 'from reassessment import *; print(handoff_digest(Path(sys.argv[1])))' "$repo/$archive")"
  card_sha="$(shasum -a 256 <"$repo/$card")"
  state_apply_json "$state" '.stages[0].reassessment = {candidate:$c,archive:$archive,card_sha256:$card,handoff_sha256:$handoff,verifier_floor:1}' \
    --arg c "$candidate" --arg archive "$archive" --arg card "${card_sha%% *}" --arg handoff "$handoff"
}
land() { consume_verifier_artefact "$repo" "$state" "$stage" "state/verifiers/$stage.json" "" >>"$out" 2>&1 || true; }
# landed <label> <accepted card file>
landed() {
  [[ "$(s .integration.state)" == merged ]] || die "$1: the landing did not happen: $(parking_line)"
  g show "dev:$card" | cmp -s - "$2" || die "$1: the base no longer holds the accepted card"
  [[ "$(g show dev:work.txt)" == repair && "$(g show dev:tests/list.sh)" == 'corrected test' ]] || die "$1: verified work is missing from the base"
  [[ "$(g log --format=%an -1 dev)" == 'Codex Fixture' ]] || die "$1: the landing is not one commit by the worker"
  [[ -z "$(g status --porcelain)" ]] || die "$1: the base checkout is dirty"
}
# parked <label> <base tip> <path>
parked() {
  [[ "$(s .status)" == completed && "$(s .integration.state)" == awaiting ]] || die "$1: the landing did not wait for a person"
  [[ "$(g rev-parse dev)" == "$2" ]] || die "$1: the base moved"
  grep -Fq "overlapping path $3" "$out" || die "$1: the tick does not name $3 as the overlap: $(parking_line)"
}

case_lands() {
  local kind
  for kind in ledger no-ledger; do
    new_repo "lands-$kind" "$kind"
    referee_and_repair
    base_records_recovery
    accept
    cp "$repo/$card" "$scratch/accepted"
    land
    landed "$kind: the base added only recovery metadata" "$scratch/accepted"
    [[ "$(g log --format=%s -2 dev | tail -n 1)" == 'record the repair' ]] || die "$kind: the landing is not one commit on the recorded repair"
  done
}
# Landings that already went through still do, and keep the base's card.
case_controls() {
  new_repo identical
  referee_and_repair
  accept
  cp "$repo/$card" "$scratch/accepted"
  land
  landed "the same card on both sides" "$scratch/accepted"
  new_repo base-only
  printf 'repair\n' >"$work/work.txt"
  printf 'corrected test\n' >"$work/tests/list.sh"
  git -C "$work" add work.txt tests && git -C "$work" commit -qm repair
  { print_card 2 "$old_digest"; repair_log; } >"$repo/$card"
  save 'record the repair'
  accept
  cp "$repo/$card" "$scratch/accepted"
  land
  landed "a card only the base changed" "$scratch/accepted"
}
# Each difference below is one the reassessment does not prove to be recovery
# metadata, or a base card that is not the accepted one.
case_parks() {
  local how tip path
  for how in base-moved-on criterion digest ruling ceiling other-heading loose-text log-in-the-middle ruling-dropped link run-link executable run-executable second-file; do
    new_repo "parks-$how"
    [[ "$how" != second-file ]] || { sed 's/^19$/ours/' "$repo/shared.txt" >"$work/shared.txt"; }
    referee_and_repair
    if [[ "$how" == run-executable ]]; then
      chmod +x "$work/$card"
      git -C "$work" commit -qam 'make the card executable'
    fi
    if [[ "$how" == run-link ]]; then
      mv "$work/$card" "$work/stage-cards/linked.md"
      ln -s linked.md "$work/$card"
      git -C "$work" add stage-cards && git -C "$work" commit -qm 'link the card'
    fi
    base_records_recovery
    path="$card"
    case "$how" in
      criterion) sed 's/shows the full list/shows a list/' "$repo/$card" >"$scratch/next" ;;
      digest) sed "s/^- \*\*Assertions digest:.*/- **Assertions digest:** $old_digest/" "$repo/$card" >"$scratch/next" ;;
      ruling) sed 's/^Reason: the key press.*/Reason: something else./' "$repo/$card" >"$scratch/next" ;;
      ceiling) sed 's/^- \*\*Recovery attempts:\*\* 10/- **Recovery attempts:** 12/' "$repo/$card" >"$scratch/next" ;;
      other-heading) { cat "$repo/$card"; printf '\n## Out of scope\n\nCriterion 1.\n'; } >"$scratch/next" ;;
      loose-text) { print_card 2 "$new_digest"; ruling; printf 'Criterion 1 no longer applies.\n'; repair_log; } >"$scratch/next" ;;
      log-in-the-middle) { print_card 2 "$new_digest"; repair_log; ruling; } >"$scratch/next" ;;
      ruling-dropped) { print_card 2 "$new_digest"; repair_log; } >"$scratch/next" ;;
      second-file) sed 's/^2$/theirs/' "$repo/shared.txt" >"$scratch/next"; path=shared.txt ;;
      *) cp "$repo/$card" "$scratch/next" ;;
    esac
    cmp -s "$scratch/next" "$repo/$path" && [[ "$how" != base-moved-on && "$how" != *executable && "$how" != *link ]] && die "setup: $how changed nothing"
    cat "$scratch/next" >"$repo/$path"
    [[ "$how" != executable ]] || chmod +x "$repo/$card"
    if [[ "$how" == link ]]; then
      # The link leads to the very bytes the reassessment accepts.
      mv "$repo/$card" "$repo/stage-cards/linked.md"
      ln -s linked.md "$repo/$card"
    fi
    [[ -z "$(g status --porcelain)" ]] || save "the base side of $how"
    accept
    if [[ "$how" == base-moved-on ]]; then
      # One more log line is committed after the reassessment accepted the card.
      cp "$repo/$card" "$scratch/accepted"
      printf -- '- A later note.\n' >>"$repo/$card"
      save 'a later note'
      cp "$scratch/accepted" "$repo/$card"
    fi
    tip="$(g rev-parse dev)"
    land
    parked "$how" "$tip" "$path"
  done
  # Without a reassessment nothing accepted the base's card.
  new_repo parks-ordinary
  referee_and_repair
  base_records_recovery
  git -C "$work" reset -q --soft "$base"
  tip="$(g rev-parse dev)"
  land
  parked "a landing with no reassessment" "$tip" "$card"
}

# cut_off <name> <kind> <point>: the tick dies during the landing.
#   checkout: the landing commit is recorded, the run worktree is not yet on it
#   publish:  the run worktree is on it, the run branch is not
#   rebase:   the run branch is rebased, the base is not moved
cut_off() {
  local cut_point="$3" cut_mark="$scratch/$1.cut" cut_pid tip
  new_repo "$1" "$2"
  referee_and_repair
  base_records_recovery
  accept
  cp "$repo/$card" "$scratch/accepted"
  tip="$(g rev-parse dev)"
  (
    cut_pid="$(sh -c 'echo "$PPID"')"
    die_here() { printf 'cut\n' >"$cut_mark"; kill -KILL "$cut_pid"; sh -c 'kill -KILL "$PPID"'; }
    git() {
      case "$cut_point: $* " in
        checkout:*' read-tree -m -u '*|publish:*' update-ref HEAD '*) die_here ;;
      esac
      command git "$@" || return $?
      case "$cut_point: $* " in rebase:*' rebase '*) die_here ;; esac
    }
    IFS=' '
    consume_verifier_artefact "$repo" "$state" "$stage" "state/verifiers/$stage.json" ""
  ) >>"$out" 2>&1 &
  wait $! 2>/dev/null || true
  [[ "$(s .integration.state)" != awaiting ]] || die "$1: the landing was parked: $(parking_line)"
  [[ -s "$cut_mark" && -d "$work" && "$(s .status)" == in_progress && "$(g rev-parse dev)" == "$tip" ]] ||
    die "setup: $1 was not cut off at $3"
}
# restore: the repository and its run worktree as they were when the tick died.
restore() {
  rm -rf "$repo" "$work"
  cp -Rp "$scratch/saved/repo" "$repo"
  cp -Rp "$scratch/saved/work" "$work"
  # The copies have new inodes; a refresh keeps them from reading as edits.
  g update-index -q --refresh || true
  git -C "$work" update-index -q --refresh || true
}
case_cut_off() {
  local kind point how tip path label
  for kind in ledger no-ledger; do
    for point in checkout publish rebase; do
      cut_off "cut-$kind-$point" "$kind" "$point"
      rm -rf "$scratch/saved"
      mkdir "$scratch/saved"
      cp -Rp "$repo" "$scratch/saved/repo"
      cp -Rp "$work" "$scratch/saved/work"
      land
      landed "$kind: a landing cut off at $point" "$scratch/accepted"
      # An edit made in between is neither landed nor discarded.
      for how in card-edited card-staged file-edited file-staged untracked; do
        restore
        label="$kind, $point, $how"
        tip="$(g rev-parse dev)"
        case "$how" in card-*) path="$card" ;; file-*) path=shared.txt ;; *) path=note.txt ;; esac
        printf 'operator\n' >>"$work/$path"
        [[ "$how" != *-staged ]] || git -C "$work" add "$path"
        land
        [[ "$(g rev-parse dev)" == "$tip" && "$(s .integration.state)" != merged ]] || die "$label: a run worktree someone changed was landed"
        grep -Fqx operator "$work/$path" || die "$label: the change was discarded"
        [[ "$how" != *-staged ]] || git -C "$work" show ":$path" | grep -Fqx operator || die "$label: the staged change is no longer staged"
      done
    done
  done
}
# A hook refuses the run branch's move: the candidate is left as it was verified.
case_ref_refused() {
  new_repo ref-refused no-ledger
  referee_and_repair
  base_records_recovery
  accept
  printf '%s\n' '#!/bin/sh' '[ "$1" = prepared ] && grep -q "refs/heads/autometta/" && exit 1' 'exit 0' >"$repo/.git/hooks/reference-transaction"
  chmod +x "$repo/.git/hooks/reference-transaction"
  land
  [[ "$(s .status)" == verifier_failed ]] || die "a refused landing did not end at verifier_failed"
  reassessment_tree_matches "$repo" "$stage" "$candidate" || die "a refused landing did not put the verified candidate back"
}
case_docs() {
  local text
  text="$(awk 'BEGIN { RS = "" } /counts as an overlap/' "$root/docs/tick-loop.md" | tr '\n' ' ')"
  [[ "$text" == *card_sha256* && "$text" == *'Recovery attempt'* && "$text" == *'Recovery log'* ]] || die "tick-loop.md does not say when the base's card is carried into the landing"
}
all_cases=(lands controls parks cut_off ref_refused docs)
selected=("$@")
(( $# )) || selected=("${all_cases[@]}")
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.stdout" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 448-landing-carries-the-accepted-card: %s case(s)\n' "${#selected[@]}"
