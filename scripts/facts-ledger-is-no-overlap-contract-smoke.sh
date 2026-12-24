#!/usr/bin/env bash
# Frozen contract for stage card 442. Every landing appends to
# memory/facts.jsonl and Git union-merges it, so that file alone does not hold
# a landing back when both sides only added lines.
#
# Landings run through the tick's own functions over throwaway repositories with
# real commits, run worktrees and rebases. No agent starts.
#
# Usage: facts-ledger-is-no-overlap-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 442-facts-ledger-is-no-overlap: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/442-facts-ledger-is-no-overlap.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home" HOME="$scratch/user"
export XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }
stage=02-stage
head=01-head
ledger=memory/facts.jsonl
one='{"subject":"seed","predicate":"note","object":"one"}'
two='{"subject":"seed","predicate":"note","object":"two"}'
theirs='{"subject":"other","predicate":"note","object":"another landing"}'
g() { git -C "$repo" "$@"; }
s() { state_json "$state" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
save() { g add -A && g commit -qm "$1"; }

# A verified stage whose worker added work.txt. Its landing appends its own fact.
new_repo() {
  repo="$scratch/$1"
  state="$repo/state/state.yaml"
  out="$scratch/$1.log"
  export AUTOMETTA_ESCALATIONS="$scratch/escalations-$1"
  mkdir -p "$repo/stage-cards" "$repo/memory" "$repo/state/verifiers" "$repo/state/logs" "$AUTOMETTA_ESCALATIONS"
  git -C "$repo" init -qb dev
  g config user.name Fixture
  g config user.email fixture@local
  g config commit.gpgsign false
  printf '/state\n' >"$repo/.gitignore"
  printf '*.jsonl merge=union\n' >"$repo/.gitattributes"
  [[ "${2:-}" != no-driver ]] || rm "$repo/.gitattributes"
  printf '%s\n' "$one" "$two" | tee "$repo/notes.jsonl" >"$repo/$ledger"
  [[ "${2:-}" != executable ]] || chmod +x "$repo/$ledger"
  seq 1 20 >"$repo/shared.txt"
  printf -- '- **Orchestrator:** Fixture <fixture@local>\n' >"$repo/stage-cards/$stage.md"
  save seed
  base="$(g rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$repo/stage-cards/$stage.md" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  printf 'work\n' >"$work/work.txt"
  jq -n --arg id "$stage" --arg base "$base" '{version:1,current_stage:$id,stages:[{id:$id,run_id:"run-20260101-000000",status:"in_progress",
    worker:"Codex Fixture <worker@local>",verifier:"Claude Fixture <verifier@local>",base_branch:"dev",dispatch_base_tip:$base,verifier_attempts:1}]}' >"$state"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$stage.json"
  printf '{"tokens_spent":0,"token_cap_total":100000,"consecutive_failures":0,"consecutive_failure_cap":3}\n' >"$repo/state/budget.json"
}
# What another landing leaves on the base: its own work and one more fact.
base_moves() {
  printf 'other\n' >"$repo/other.txt"
  printf '%s\n' "$theirs" >>"$repo/$ledger"
  save "another landing"
}
land() { _process_verifier_artefact "$repo" "$state" "$stage" "state/verifiers/$stage.json" "" >>"$out" 2>&1 || true; }
landed() {
  local facts line
  [[ "$(s "$stage" .integration.state)" == merged ]] || die "$1: the landing was parked: $(grep 'left standing' "$out" | tail -n 1 | cut -d' ' -f2-)"
  [[ "$(g show dev:work.txt)" == work && "$(g show dev:other.txt)" == other ]] || die "$1: work is missing from the base"
  facts="$(g show "dev:$ledger")"
  for line in "$one" "$two" "$theirs"; do
    [[ "$(grep -cFx -- "$line" <<<"$facts")" == 1 ]] || die "$1: the ledger does not hold this line once: $line"
  done
  [[ "$(jq -s --arg id "$stage" '[.[] | select(.subject == $id and .predicate == "verified-by")] | length' <<<"$facts")" == 1 ]] ||
    die "$1: the ledger does not hold this landing's own fact once"
  [[ -z "$(g status --porcelain)" ]] || die "$1: the base checkout is dirty"
}
parked() {
  [[ "$(s "$stage" .status)" == completed && "$(s "$stage" .integration.state)" == awaiting ]] || die "$1: the landing did not wait for a person"
  [[ "$(g rev-parse dev)" == "$2" ]] || die "$1: the base moved"
  grep -Eq "(overlapping path|it changes) $3" "$out" || die "$1: the tick does not name $3 as the overlap: $(grep 'left standing' "$out" | tail -n 1 | cut -d' ' -f2-)"
}

case_lands() {
  new_repo lands
  base_moves
  land
  landed "both sides added facts"
}
# The file is set aside only while a union keeps every line of both sides.
case_parks() {
  local how tip file side line='"one"'
  for how in shared notes dispatch-executable {base,run}-{edits,removes,chmod,links}; do
    if [[ "$how" == dispatch-executable ]]; then new_repo "$how" executable; else new_repo "$how"; fi
    base_moves
    side="$repo"
    [[ "$how" != run-* ]] || side="$work"
    file="$side/$ledger"
    case "$how" in
      shared)
        sed 's/^2$/theirs/' "$repo/shared.txt" >"$scratch/next" && cp "$scratch/next" "$repo/shared.txt"
        sed 's/^19$/ours/' "$work/shared.txt" >"$scratch/next" && cp "$scratch/next" "$work/shared.txt" ;;
      # Another file with the same driver is an overlap like any other.
      notes) printf '{"base":1}\n' >>"$repo/notes.jsonl"; printf '{"run":1}\n' >>"$work/notes.jsonl" ;;
      *-edits) sed "s/$line/\"rewritten\"/" "$file" >"$scratch/next" && cp "$scratch/next" "$file" ;;
      *-removes) grep -Fv -- "$line" "$file" >"$scratch/next" && cp "$scratch/next" "$file" ;;
      *-chmod) chmod +x "$file" ;;
      *-links) mv "$file" "$side/memory/moved.jsonl" && ln -s moved.jsonl "$file" ;;
    esac
    [[ -z "$(g status --porcelain)" ]] || save "the base side of $how"
    tip="$(g rev-parse dev)"
    land
    case "$how" in
      shared) parked "$how" "$tip" shared.txt ;;
      notes) parked "$how" "$tip" notes.jsonl ;;
      *) parked "$how" "$tip" "$ledger" ;;
    esac
  done
}
case_no_driver() {
  local tip
  new_repo no-driver no-driver
  base_moves
  tip="$(g rev-parse dev)"
  land
  parked "a ledger with no union driver" "$tip" "$ledger"
  # The base drops the driver after the dispatch: no union is possible.
  new_repo driver-dropped
  rm "$repo/.gitattributes"
  base_moves
  tip="$(g rev-parse dev)"
  land
  [[ "$(s "$stage" .integration.state)" == awaiting && "$(g rev-parse dev)" == "$tip" ]] || die "a ledger whose driver the base dropped was landed"
  [[ -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" ]] || die "a parked landing left its run worktree dirty"
}
# A tail that lands behind its head meets the head's fact in the same file.
behind_head() {
  base_moves
  tip="$(g rev-parse HEAD)"
  state_apply_json "$state" '.stages |= [{id:$head,run_id:"run-20260101-000000",status:"completed",worker:"Codex Fixture <worker@local>",verifier:"Claude Fixture <verifier@local>",
    base_branch:"dev",dispatch_base_tip:$base,commit:$tip,integration:{state:"merged",base_branch:"dev",run_branch:("autometta/" + $head),head:$tip}}] + .
    | .stages[1].lands_after = $head' --arg head "$head" --arg base "$base" --arg tip "$tip"
}
case_order_link() {
  local tip
  new_repo tail
  behind_head
  land
  landed "a tail behind its landed head"
  new_repo tail-edits
  sed 's/"two"/"rewritten"/' "$repo/$ledger" >"$work/$ledger"
  behind_head
  land
  parked "a tail that rewrote a fact" "$tip" "$ledger"
}
# A reassessed stage whose landing dies just after the rebase finishes at the
# next fire. The ledger it finds is the union, not the one it prepared.
cut_off() {
  local candidate archive card_sha handoff pid
  new_repo "$1"
  git -C "$work" add work.txt
  git -C "$work" commit -qm candidate
  candidate="$(git -C "$work" rev-parse HEAD)"
  g branch "wip/$stage" "$candidate"
  base_moves
  archive="state/uat/$stage/reassessments/1"
  mkdir -p "$repo/$archive"
  cp "$repo/stage-cards/$stage.md" "$repo/$archive/card.md"
  printf '{"episode":{"report_sha256":null}}\n' >"$repo/$archive/decision.json"
  printf 'evidence\n' >"$repo/$archive/evidence.md"
  printf '{}\n' >"$repo/$archive/worker.json"
  handoff="$(PYTHONPATH="$root/scripts/lib" python3 -B -c 'from reassessment import *; print(handoff_digest(Path(sys.argv[1])))' "$repo/$archive")"
  card_sha="$(shasum -a 256 <"$repo/$archive/card.md")"
  state_apply_json "$state" '.stages[0] |= (.verifier_attempts = 2 | .reassessment = {candidate:$c,archive:$archive,card_sha256:$card,handoff_sha256:$handoff,verifier_floor:1})' \
    --arg c "$candidate" --arg archive "$archive" --arg card "${card_sha%% *}" --arg handoff "$handoff"
  (
    pid="$(sh -c 'echo "$PPID"')"
    git() {
      command git "$@" || return $?
      # The first rebase of the landing is its last act.
      if [[ " $* " == *' rebase '* ]]; then kill -KILL "$pid"; sh -c 'kill -KILL "$PPID"'; fi
    }
    IFS=' '
    consume_verifier_artefact "$repo" "$state" "$stage" "state/verifiers/$stage.json" ""
  ) >>"$out" 2>&1 &
  wait $! 2>/dev/null || true
  [[ "$(s "$stage" .integration.state)" != awaiting ]] || die "the reassessed landing was parked: $(grep 'left standing' "$out" | tail -n 1 | cut -d' ' -f2-)"
  [[ -d "$work" && "$(s "$stage" .integration.state)" == "" ]] || die "setup: the landing was not cut off after its rebase"
  g merge-base --is-ancestor dev "autometta/$stage" || die "setup: the landing died before its rebase"
}
case_reassessed() {
  local how tip
  cut_off reassessed
  consume_verifier_artefact "$repo" "$state" "$stage" "state/verifiers/$stage.json" "" >>"$out" 2>&1 || true
  landed "a reassessed landing cut off after its rebase"
  # An edit made in between is not ours to discard or to land.
  for how in edited staged hidden chmod; do
    cut_off "$how"
    tip="$(g rev-parse dev)"
    case "$how" in
      # Git reports neither a hidden edit nor a mode of 600.
      hidden) git -C "$work" update-index --assume-unchanged "$ledger" ;;
      chmod) chmod 600 "$work/$ledger" ;;
    esac
    [[ "$how" == chmod ]] || printf '{"operator":1}\n' >>"$work/$ledger"
    [[ "$how" != staged ]] || git -C "$work" add "$ledger"
    consume_verifier_artefact "$repo" "$state" "$stage" "state/verifiers/$stage.json" "" >>"$out" 2>&1 || true
    [[ "$(g rev-parse dev)" == "$tip" && "$(s "$stage" .integration.state)" != merged ]] || die "$how: a ledger changed after the rebase was landed"
    case "$how" in
      chmod) [[ "$(reassessment_file_mode "$work/$ledger")" == 600 ]] ;;
      *) grep -Fq operator "$work/$ledger" ;;
    esac || die "$how: the change made after the rebase was discarded"
  done
}
case_docs() {
  local text
  text="$(awk 'BEGIN { RS = "" } /counts as an overlap/' "$root/docs/tick-loop.md" | tr '\n' ' ')"
  [[ "$text" == *"$ledger"* && "$text" == *union* && "$text" == *'added lines'* ]] || die "tick-loop.md does not say when the fact ledger is set aside"
}
all_cases=(lands parks no_driver order_link reassessed docs)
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
printf 'PASS: 442-facts-ledger-is-no-overlap: %s case(s)\n' "${#selected[@]}"
