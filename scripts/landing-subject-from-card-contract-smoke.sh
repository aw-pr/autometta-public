#!/usr/bin/env bash
# Frozen contract for stage card 388. A landing takes its commit subject from
# the stage card. A verifier report that carries a `headline`, which
# schemas/verifier.json refuses, does not choose the subject.
#
# The real verdict path (_process_verifier_artefact) lands each PASS in a
# throwaway repository under a temporary HOME. No agent, network or provider.
#
# Usage: landing-subject-from-card-contract-smoke.sh [case ...]
#   cases: subject shapes report docs owners
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 388-landing-subject-from-card: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/388-landing-subject-from-card.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_NOTIFY=0 AUTOMETTA_ROOT="$root"
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_ESCALATIONS="$scratch/escalations"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME/log" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_ESCALATIONS"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }

# land TITLE-LINE REPORT-FIELDS: one PASS landed by the tick. Sets $subject.
land() {
  local id=20-pass repo="$scratch/$case_name-$RANDOM" work
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/logs"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\n' >"$repo/.gitignore"
  printf '%s\n\n## Metadata\n\n- **Orchestrator:** Fixture <fixture@local>\n' "$1" >"$repo/stage-cards/$id.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  cat >"$repo/state/state.yaml" <<YAML
version: 1
current_stage: $id
last_tick_at: "2026-08-23T00:00:00Z"
tick_count: 1
clock_tick_budget_remaining: 399
stages:
  - id: $id
    status: in_progress
    started_at: "2026-08-23T00:00:00Z"
    worker: "Worker <worker@local>"
    verifier: "Verifier <verifier@local>"
    base_branch: dev
    verifier_artefact: state/verifiers/$id.json
YAML
  printf '%s\n' '{"version":1,"token_cap_total":1000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,"clock_tick_cap":400,"clock_ticks_used":1,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false}' >"$repo/state/budget.json"
  jq -n --arg id "$id" "{stage_id:\$id,verifier_identity:\"Verifier <verifier@local>\",verifier_invocation:\"fixture\",ran_at:\"2026-08-23T00:00:00Z\",
    criteria:[{id:1,name:\"work\",verdict:\"PASS\",evidence:\"ok\"}],additional_findings:\"\",overall:\"PASS\"} + $2" >"$repo/state/verifiers/$id.json"
  work="$(ensure_run_worktree "$repo" "$id" dev)"
  printf 'work\n' >"$work/out.txt"
  _process_verifier_artefact "$repo" "$repo/state/state.yaml" "$id" "state/verifiers/$id.json" "" >"$scratch/tick.log" 2>&1 || true
  [[ "$(git -C "$repo" show dev:out.txt 2>/dev/null)" == work ]] || die "setup: the PASS did not land: $(tail -n 1 "$scratch/tick.log")"
  subject="$(git -C "$repo" log -1 --format=%s dev)"
}
expect() { [[ "$subject" == "20-pass: $1" ]] || die "$2 landed as '$subject', not '20-pass: $1'"; }

case_subject() {
  land '# Stage card 20-pass: The gate counts once' '{headline:"what the verifier says"}'
  expect 'The gate counts once' 'a report with a headline'
  land 'No title line here' '{headline:"what the verifier says"}'
  expect 'worker output accepted' 'a report with a headline and a card with no title line'
}

# Controls: the subjects that every live landing gets today.
case_shapes() {
  land '# Stage card 20-pass: The gate counts once: again' '{}'
  expect 'The gate counts once: again' 'a stage card title'
  land '# The gate counts once' '{}'
  expect 'The gate counts once' 'a plain title'
  land 'No title line here' '{}'
  expect 'worker output accepted' 'a card with no title line'
}

# Control: the report schema stays closed, and nothing asks a verifier for the field.
case_report() {
  local file
  for file in verifier verifier-panel; do
    jq -e '.additionalProperties == false and (.properties | length > 5) and (.properties | has("headline") | not)' \
      "$root/schemas/$file.json" >/dev/null || die "schemas/$file.json admits a headline"
  done
  for file in templates/verifier-prompt.md scripts/verify-sdk.py scripts/verify-sdk-agent.py scripts/verify-sdk-openai.py; do
    [[ -s "$root/$file" ]] || die "$file is missing"
    ! grep -qi headline "$root/$file" || die "$file asks for a headline"
  done
}

# Each file has one passage on the landing subject, found by the words around it.
case_docs() {
  local file anchor passage
  while IFS='|' read -r file anchor; do
    passage="$(grep -F -- "$anchor" "$root/$file")" || die "$file lost its passage on the landing ('$anchor')"
    ! grep -qi headline <<<"$passage" || die "$file still speaks of a headline"
    [[ "$passage" == *"card's title line"* ]] || die "$file does not say that the subject comes from the card's title line"
  done <<'FILES'
docs/dispatch-contract.md|orchestrator stages the non-state working-tree changes and commits with
docs/verification.md|the orchestrator commits the worker's changes in the run worktree with
templates/orchestrator-checklist.md|This is the shape `scripts/tick.sh` emits on the autonomous path
FILES
  grep -F 'orchestrator stages the non-state' "$root/docs/dispatch-contract.md" | grep -qF 'worker output accepted' ||
    die "docs/dispatch-contract.md lost the subject used when a card has no title line"
}

# Cards 216 and 349 froze a subject taken from their fixture's headline. The
# digest covers the whole block, so one value proves that only the listed
# lines changed.
owner() {
  local smoke="$root/scripts/$1" card="$root/stage-cards/$2" before="$3" after="$4" printed declared note want
  local gate="$root/scripts/check-contract-test-gate.sh"
  shift 4
  printed="$("$gate" print "$smoke")" || die "cannot digest ${smoke##*/}"
  [[ "$printed" != "$before" ]] || die "${smoke##*/} is not amended"
  [[ "$printed" == "$after" ]] || die "${smoke##*/} changed beyond the lines on card 388: $printed"
  declared="$("$gate" --read-declaration "$card" | jq -r '.[1]')" || die "cannot read the digest on ${card##*/}"
  [[ "$declared" == "$after" ]] || die "${card##*/} declares $declared and its smoke is $printed"
  note="$(awk '/^##+ / {on=0} /^##+ Amendment, [0-9]+ [A-Z][a-z]+ [0-9]+$/ {on=1} on' "$card")"
  for want in 'ard 388' P-20261211-6c30 "$before" "$after" "$@"; do
    [[ "$note" == *"$want"* ]] || die "${card##*/} has no dated Amendment section naming $want"
  done
}
case_owners() {
  owner landing-hygiene-contract-smoke.sh 216-landing-hygiene.md \
    sha256:65accd84d0c2fa9e105c136176b2bbd831691a4ab9d31ccf86351b0adcd36692 \
    sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f \
    reassessed_landing first_attempt_landing paths_subject
  owner failed-add-does-not-complete-a-stage-contract-smoke.sh 349-failed-add-does-not-complete-a-stage.md \
    sha256:3621f139a3aa5a15f6eaf8eeeaafcccdf50e4f4e825f51abd01f6130d118a968 \
    sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9 \
    ordinary-pass-lands
}

selected=("$@"); (( $# )) || selected=(subject shapes report docs owners)
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.log" 2>&1
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$(tail -n 1 "$scratch/$case_name.log")")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 388-landing-subject-from-card (%s cases)\n' "${#selected[@]}"
