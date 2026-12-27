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
# lines changed. Each note is compared word for word; its date is the worker's.
note_216() {
  cat <<'NOTE'
Card 388 (P-20261211-6c30, approved on 22 December 2026 in the operator's words "Approve non-policy, report after (Recommended)"). This note supersedes the subject in this card's definition of the landing commit: a landing takes its subject from the card's title line, or `worker output accepted` when the card has none, and a `headline` in the verifier report is not read. Three cases took their expected subject from a fixture headline and now take it from the fixture card's title. `reassessed_landing` still proves that a reassessed candidate lands as one commit with the stage's subject, author and role trailers. `first_attempt_landing` still proves the same of a first-attempt PASS. `paths_subject` still proves that an absolute path in the subject is written repo-relative; the path now stands in the card's title. The `card` helper takes that title, and one comment is reworded. Nothing else in the block changes.

Digest before: `sha256:65accd84d0c2fa9e105c136176b2bbd831691a4ab9d31ccf86351b0adcd36692`. Digest after: `sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f`.
NOTE
}
note_349() {
  cat <<'NOTE'
Card 388 (P-20261211-6c30, approved on 22 December 2026 in the operator's words "Approve non-policy, report after (Recommended)"). A landing takes its subject from the card's title line, and a `headline` in the verifier report is not read. `ordinary-pass-lands` expected the fixture's headline as the subject and now expects the fixture card's title. It still proves that an ordinary PASS lands with its subject and its worker as author. Nothing else in the block changes.

Digest before: `sha256:3621f139a3aa5a15f6eaf8eeeaafcccdf50e4f4e825f51abd01f6130d118a968`. Digest after: `sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9`.
NOTE
}
owner() {
  local smoke="$root/scripts/$1" card="$root/stage-cards/$2" before="$3" after="$4" text="$5" printed declared note
  local gate="$root/scripts/check-contract-test-gate.sh"
  printed="$("$gate" print "$smoke")" || die "cannot digest ${smoke##*/}"
  [[ "$printed" != "$before" ]] || die "${smoke##*/} is not amended"
  [[ "$printed" == "$after" ]] || die "${smoke##*/} changed beyond the lines on card 388: $printed"
  declared="$("$gate" --read-declaration "$card" | jq -r '.[1]')" || die "cannot read the digest on ${card##*/}"
  [[ "$declared" == "$after" ]] || die "${card##*/} declares $declared and its smoke is $printed"
  note="$(awk '/^## / {on=0} /^## Amendment, / {on=1} on' "$card")"
  [[ "${note%%$'\n'*}" =~ ^##\ Amendment,\ [0-9]+\ [A-Z][a-z]+\ [0-9]{4}$ ]] || die "${card##*/} has no dated Amendment section"
  [[ "${note#*$'\n'}" == $'\n'"$("$text")" ]] || die "${card##*/}'s note is not the text on card 388"
}
case_owners() {
  owner landing-hygiene-contract-smoke.sh 216-landing-hygiene.md \
    sha256:65accd84d0c2fa9e105c136176b2bbd831691a4ab9d31ccf86351b0adcd36692 \
    sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f \
    note_216
  owner failed-add-does-not-complete-a-stage-contract-smoke.sh 349-failed-add-does-not-complete-a-stage.md \
    sha256:3621f139a3aa5a15f6eaf8eeeaafcccdf50e4f4e825f51abd01f6130d118a968 \
    sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9 \
    note_349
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
