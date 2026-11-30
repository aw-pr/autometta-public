#!/usr/bin/env bash
# Frozen contract for stage card 205. card-lint notes a worker below the
# frontier-reasoning tier on a harness-core card, beside and not instead of the
# verifier-model note; the verifier panel's labels name the models it
# dispatches; models.sh keeps the registry's tier defaults and says where they
# come from; and the requeue skill says which record selects the model.
#
# Each lint case builds throwaway cards in a temporary repository and runs the
# real scripts/card-lint.sh over them. Only text is read from the skills and
# the panel script; nothing is dispatched.
#
# Usage: tier-checks-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 205-tier-checks: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/205-tier-checks.md
lint="$root/scripts/card-lint.sh"
repo="$scratch/repo"
mkdir -p "$repo/stage-cards" "$repo/docs"
git -C "$repo" init -q
printf '# Agents\n' >"$repo/AGENTS.md"

# card <id> <worker> <verifier> <claims|-> <deliverable-path>
# A card that is clean under --strict apart from what the case varies.
card() {
  local id="$1" worker="$2" verifier="$3" claims="$4" deliverable="$5" file="$repo/stage-cards/$1.md"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Authored:** 2026-11-30\n- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>\n'
    if [[ "$verifier" == auto ]]; then
      case "$worker" in *Claude*) verifier='GPT-6.1 Sol <gpt-6-1-sol@local>' ;; *) verifier="$opus" ;; esac
    fi
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker" "$verifier"
    printf -- '- **Base branch:** dev\n- **Run branch:** autometta/%s\n' "$id"
    [[ "$claims" == "-" ]] || printf -- '- **Path claims:** %s\n' "$claims"
    printf -- '- **Dispatch:** serial\n- **Pairing rationale:** cross-family fixture.\n- **Open decisions:** none\n\n'
    printf '## Surfacing concern\n\nFixture.\n\n## Objective\n\nChange one file.\n\n## Inputs (read these in your own context)\n\n- `AGENTS.md`\n\n'
    printf '## Deliverables\n\n1. `%s`: change it.\n\n## Constraints\n\n- None.\n\n## Acceptance criteria\n\n1. Prose only.\n\n' "$deliverable"
    printf '## Contract test\n\n- **Test file:** None\n- **Assertions digest:** None\n\n'
    printf '## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n\n## Dispatch envelope\n\nWrite `state/envelopes/%s.json`.\n' "$id"
  } >"$file"
  printf '%s' "$file"
}
sonnet='Claude Sonnet 5.5 <claude-sonnet-5-5@local>'
opus='Claude Opus 5.5 <claude-opus-5-5@local>'
sol62='GPT-6.2 Sol <gpt-6-2-sol@local>'
verifier_ok=auto
# notes_of <card> <check>: the NOTE lines of one check, strict mode, any exit status.
notes_of() { "$lint" --strict "$1" 2>&1 | grep -E "^card-lint: NOTE .*: $2: " || true; }
count_of() { local out; out="$(notes_of "$1" "$2")"; if [[ -z "$out" ]]; then echo 0; else printf '%s\n' "$out" | wc -l | tr -d ' '; fi; }
expect_tier_notes() { # <expected-count> <card-file> <label>
  local got; got="$(count_of "$2" worker-tier)"
  [[ "$got" == "$1" ]] || { echo "$3: worker-tier notes $got, want $1: $("$lint" --strict "$2" 2>&1 | tr '\n' '|')" >&2; return 1; }
}

case_claims_trip() {
  local path n=0
  for path in scripts/tick.sh scripts/phat-controller.sh scripts/lib/reassessment.py scripts/spawn-worker.sh scripts/spawn-verifier-panel.sh; do
    n=$((n + 1))
    expect_tier_notes 1 "$(card "claim-$n" "$sonnet" "$verifier_ok" "$path, docs/a.md" "$path")" "claim $path"
  done
}
case_deliverable_trips() {
  expect_tier_notes 1 "$(card deliverable-only "$sonnet" "$verifier_ok" - scripts/tick.sh)" "a card with no Path claims and scripts/tick.sh as a deliverable"
}
case_below_tier_workers() {
  local identity n=0
  for identity in "$sonnet" 'Claude Haiku 4.5 <claude-haiku-4-5@local>' 'GPT-6.1 Sol <gpt-6-1-sol@local>' 'GPT-6 Luna <gpt-6-luna@local>'; do
    n=$((n + 1))
    expect_tier_notes 1 "$(card "below-$n" "$identity" "$verifier_ok" scripts/tick.sh scripts/tick.sh)" "worker $identity"
  done
}
case_at_tier_workers() {
  local identity n=0
  for identity in "$opus" 'Claude Fable 5.2 <claude-fable-5-2@local>' "$sol62" 'GPT-6.2 Astra <gpt-6-2-astra@local>'; do
    n=$((n + 1))
    expect_tier_notes 0 "$(card "at-$n" "$identity" auto scripts/tick.sh scripts/tick.sh)" "worker $identity"
  done
}
case_ordinary_card_quiet() {
  expect_tier_notes 0 "$(card ordinary "$sonnet" "$verifier_ok" 'docs/a.md, scripts/other.sh, scripts/lib/other.py, scripts/spawn.sh' docs/a.md)" "an ordinary card"
}
case_composes_with_verifier_note() {
  local both only_worker neither
  both="$(card both "$sonnet" "$sol62" scripts/tick.sh scripts/tick.sh)"
  expect_tier_notes 1 "$both" "sonnet worker, sol 6.2 verifier"
  [[ "$(count_of "$both" verifier-model)" == 1 ]] || { echo "verifier-model note lost or doubled beside worker-tier" >&2; return 1; }
  only_worker="$(card only-worker "$sonnet" "$verifier_ok" scripts/tick.sh scripts/tick.sh)"
  [[ "$(count_of "$only_worker" verifier-model)" == 0 ]] || { echo "worker-tier card carries the verifier note" >&2; return 1; }
  neither="$(card neither "$sol62" "$opus" scripts/tick.sh scripts/tick.sh)"
  expect_tier_notes 0 "$neither" "sol 6.2 worker, opus verifier"
  [[ "$(count_of "$neither" verifier-model)" == 0 ]] || { echo "sol 6.2 worker carries the verifier note" >&2; return 1; }
}
case_advisory_only() {
  local low high
  low="$(card advisory-low "$sonnet" "$verifier_ok" scripts/tick.sh scripts/tick.sh)"
  high="$(card advisory-high "$opus" auto scripts/tick.sh scripts/tick.sh)"
  "$lint" --strict "$high" >/dev/null 2>&1 || { echo "the baseline card is not clean under --strict" >&2; return 1; }
  "$lint" --strict "$low" >/dev/null 2>&1 || { echo "a worker-tier note fails --strict; it must only advise" >&2; return 1; }
  if "$lint" --strict "$low" 2>&1 | grep -E '^card-lint: (ERROR|WARN) ' | grep -q worker-tier; then
    echo "worker-tier is reported as a finding, not a note" >&2; return 1
  fi
}
case_frontier_note_unchanged() {
  local astra
  astra="$(card astra 'GPT-6.2 Astra <gpt-6-2-astra@local>' "$verifier_ok" scripts/tick.sh scripts/tick.sh)"
  [[ "$(count_of "$astra" frontier-tier)" == 1 ]] || { echo "an Astra worker lost its frontier-tier note" >&2; return 1; }
  expect_tier_notes 0 "$astra" "astra worker"
}
case_panel_labels() {
  local script="$root/scripts/spawn-verifier-panel.sh" lines label model slug
  # shellcheck source=./models.sh
  source "$root/scripts/models.sh"
  lines="$(grep -E '^PANELLIST_(OPUS|SONNET|CODEX)=' "$script")"
  [[ "$(printf '%s\n' "$lines" | wc -l | tr -d ' ')" == 3 ]] || { echo "want three single-line PANELLIST_ assignments" >&2; return 1; }
  # The labels are evaluated with a stand-in for agent-whoami, which builds a slug from a model id.
  agent-whoami() { printf 'Stand-in <%s@local>' "$(printf '%s' "${@: -1}" | tr '.' '-')"; }
  eval "$lines"
  for pair in "OPUS:$AUTOMETTA_MODEL_OPUS" "SONNET:$AUTOMETTA_MODEL_SONNET" "CODEX:$AUTOMETTA_MODEL_CODEX"; do
    label="$(eval "printf '%s' \"\$PANELLIST_${pair%%:*}\"")"
    model="${pair#*:}"
    slug="$(printf '%s' "$label" | sed -n 's/.*<\([^@>]*\)@local>.*/\1/p')"
    [[ -n "$slug" && "$slug" == "$(printf '%s' "$model" | tr '.' '-')" ]] \
      || { echo "panel label '$label' does not name the model it dispatches ($model)" >&2; return 1; }
  done
  grep -E 'panel-0:' "$script" | grep -Eq 'Opus 5\.5|claude-opus-5-5' || { echo "the panel header still names an older Opus" >&2; return 1; }
  if grep -Eq -- '--model claude-opus-5\)' "$script"; then echo "the panel header still names claude-opus-5" >&2; return 1; fi
}
case_model_defaults() {
  # shellcheck source=./models.sh
  source "$root/scripts/models.sh"
  [[ "$AUTOMETTA_MODEL_OPUS" == claude-opus-5-5 && "$AUTOMETTA_MODEL_SONNET" == claude-sonnet-5-5 \
    && "$AUTOMETTA_MODEL_HAIKU" == claude-haiku-4-5-20251001 && "$AUTOMETTA_MODEL_FABLE" == claude-fable-5-1 \
    && "$AUTOMETTA_MODEL_CODEX" == gpt-6.1-sol ]] || { echo "a models.sh default moved off the registry values recorded on the card" >&2; return 1; }
  [[ "$(claude_model_for_identity 'Claude Fable')" == claude-fable-5-1 && "$(claude_model_for_identity 'Claude Fable 5.2 <claude-fable-5-2@local>')" == claude-fable-5-2 ]] \
    || { echo "tier word and slug routing changed" >&2; return 1; }
  sed -n '1,12p' "$root/scripts/models.sh" | grep -Eq 'config/models\.json' \
    || { echo "the models.sh header does not name the registry's config/models.json" >&2; return 1; }
}
case_requeue_skill() {
  local text
  text="$(tr '\n' ' ' <"$root/skills/autometta-requeue/SKILL.md" | tr -s ' \t')"
  [[ -n "$text" ]] || return 1
  if printf '%s' "$text" | grep -Eiq "not the card.s Metadata"; then echo "the requeue skill still says the tick ignores the card's Metadata" >&2; return 1; fi
  # Key terms, any order: the card, the spawn scripts, and the model that runs.
  printf '%s' "$text" | grep -Eiq 'spawn' && printf '%s' "$text" | grep -Eiq "card.s (Metadata|Worker|Verifier)|Worker.{0,12}Verifier. lines|reads? the card" \
    && printf '%s' "$text" | grep -Eiq 'model' \
    || { echo "the requeue skill does not say the spawn scripts read the card to pick the model" >&2; return 1; }
  # What the stage or state record still governs: gating, attribution or cost.
  printf '%s' "$text" | grep -Eiq '(stage|state) record' && printf '%s' "$text" | grep -Eiq 'quota|pace|gating|gate' \
    && printf '%s' "$text" | grep -Eiq 'attribution|cost' \
    || { echo "the requeue skill does not say what the stage or state record still governs" >&2; return 1; }
  # The fact the skill must match, held so it cannot drift again.
  grep -Eq "^extract_worker_identity\(\)" "$root/scripts/spawn-worker.sh" && grep -Eq 'extract_worker_identity "\$card_path"' "$root/scripts/spawn-worker.sh" \
    && grep -Eq "^extract_verifier_identity\(\)" "$root/scripts/spawn-verifier.sh" \
    || { echo "the spawn scripts no longer read the identity from the card" >&2; return 1; }
}

all_cases=(claims-trip deliverable-trips below-tier-workers at-tier-workers ordinary-card-quiet composes-with-verifier-note advisory-only frontier-note-unchanged panel-labels model-defaults requeue-skill)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  set +e
  ( set -e; "case_${name//-/_}" ) >/dev/null 2>"$scratch/err"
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
  printf 'PASS: 205-tier-checks: a low-tier worker on a harness-core card is noted, the panel labels and model defaults match what is dispatched, and the requeue skill names the record that selects the model (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases): 205-tier-checks\n' "$ran" "${#all_cases[@]}"
fi
