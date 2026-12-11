#!/usr/bin/env bash
# Usage: card-time-check-updates-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/246-card-time-check-updates.md
fail() { printf 'FAIL: 246-card-time-check-updates: %s\n' "$1" >&2; exit 1; }
lint="$root/scripts/card-lint.sh"
oracle_skill="$root/skills/autometta-oracle/SKILL.md"
review_skill="$root/skills/autometta-card-review/SKILL.md"
design_skill="$root/skills/autometta-run-design/SKILL.md"
repo="$scratch/repo"
mkdir -p "$repo/stage-cards" "$repo/docs"
git -C "$repo" init -q
printf '# Agents\n' >"$repo/AGENTS.md"

card() {
  local id="$1" worker="$2" verifier="$3" file="$repo/stage-cards/$1.md"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf -- '- **Authored:** 2026-12-08\n- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker" "$verifier"
    printf -- '- **Base branch:** dev\n- **Run branch:** autometta/%s\n' "$id"
    printf -- '- **Path claims:** docs/a.md\n'
    printf -- '- **Dispatch:** serial\n- **Pairing rationale:** cross-family fixture.\n- **Open decisions:** none\n\n'
    printf '## Surfacing concern\n\nFixture.\n\n## Objective\n\nChange one file.\n\n## Inputs (read these in your own context)\n\n- `AGENTS.md`\n\n'
    printf '## Deliverables\n\n1. `docs/a.md`: change it.\n\n## Constraints\n\n- None.\n\n## Acceptance criteria\n\n1. Prose only.\n\n'
    printf '## Contract test\n\n- **Test file:** None\n- **Assertions digest:** None\n\n'
    printf '## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n\n## Dispatch envelope\n\nWrite `state/envelopes/%s.json`.\n' "$id"
  } >"$file"
  printf '%s' "$file"
}

# paragraph_with <file> <pattern>...: print every blank-line-separated
# paragraph of <file> that matches every pattern (case-insensitive ERE).
paragraph_with() {
  local file="$1"; shift
  python3 - "$file" "$@" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
for block in re.split(r"\n\s*\n", text):
    if all(re.search(p, block, re.IGNORECASE) for p in sys.argv[2:]):
        print(block.replace("\n", " "))
PY
}

case_lint_note_retired() {
  local sol62 sol61 out
  sol62="$(card 40-sol62-verifier 'Claude Opus 5.5 <claude-opus-5-5@local>' 'GPT-6.2 Sol <gpt-6-2-sol@local>')"
  out="$("$lint" --strict "$sol62" 2>&1)" || fail "lint-note-retired: a GPT-6.2 Sol verifier card fails --strict: $out"
  [[ "$out" == *"card-lint: OK"* ]] || fail "lint-note-retired: no OK line: $out"
  [[ "$out" != *verifier-model* ]] || fail "lint-note-retired: card-lint still prints the verifier-model note: $out"
  [[ "$out" != *"prefer GPT-6.1 Sol"* ]] || fail "lint-note-retired: card-lint still advises GPT-6.1 Sol: $out"
  sol61="$(card 41-sol61-verifier 'Claude Opus 5.5 <claude-opus-5-5@local>' 'GPT-6.1 Sol <gpt-6-1-sol@local>')"
  out="$("$lint" --strict "$sol61" 2>&1)" || fail "lint-note-retired: a GPT-6.1 Sol verifier card fails --strict: $out"
  [[ "$out" == *"card-lint: OK"* ]] || fail "lint-note-retired: control card lost its OK line: $out"
}

case_skills_rule_retired() {
  [[ -s "$design_skill" && -s "$review_skill" ]] || fail "skills-rule-retired: skill files missing"
  ! grep -q -i 'prefer GPT-6.1 Sol' "$design_skill" || fail "skills-rule-retired: run-design still prefers GPT-6.1 Sol as verifier"
  ! grep -q 'verifier-model' "$design_skill" || fail "skills-rule-retired: run-design still names the verifier-model note"
  ! grep -q '4abc' "$design_skill" || fail "skills-rule-retired: run-design still waits on P-20261130-4abc"
  ! grep -q -i 'verifier seat choose GPT-6.1 Sol' "$review_skill" || fail "skills-rule-retired: card-review still chooses GPT-6.1 Sol for a Codex verifier seat"
  ! grep -q '4abc' "$review_skill" || fail "skills-rule-retired: card-review still cites P-20261130-4abc"
  grep -q 'Place Fable and Astra by role' "$design_skill" || fail "skills-rule-retired: run-design lost the frontier-tier guidance beside the retired rule"
}

case_oracle_negative_crosscheck() {
  [[ -s "$oracle_skill" ]] || fail "oracle-negative-crosscheck: oracle skill missing"
  local procedure found
  procedure="$scratch/procedure.md"
  awk '/^## Procedure/{on=1; next} /^## /{on=0} on' "$oracle_skill" >"$procedure"
  [[ -s "$procedure" ]] || fail "oracle-negative-crosscheck: oracle skill has no Procedure section"
  found="$(paragraph_with "$procedure" 'negative|does not contain|never contain|must not contain' 'later|positive' 'same row|same rows|same set')"
  [[ -n "$found" ]] || fail "oracle-negative-crosscheck: Procedure has no step cross-checking a negative case against later positive cases on the same rows"
  [[ "$found" == *[Rr]eachab* || "$found" == *[Rr]eason* ]] \
    || fail "oracle-negative-crosscheck: the cross-check step does not say to prove the later case reachable or reason it through: $found"
}

case_review_live_terminal_seeding() {
  [[ -s "$review_skill" ]] || fail "review-live-terminal-seeding: card-review skill missing"
  local interview found
  interview="$scratch/interview.md"
  awk '/^## 1\. Interview/{on=1; next} /^## /{on=0} on' "$review_skill" >"$interview"
  [[ -s "$interview" ]] || fail "review-live-terminal-seeding: card-review has no '## 1. Interview' section"
  found="$(paragraph_with "$interview" 'live terminal|live-terminal|tmux|populated' 'seed')"
  [[ -n "$found" ]] || fail "review-live-terminal-seeding: interview does not require a live-terminal criterion to name how the verifier seeds rows"
  [[ "$found" == *[Vv]erifier* ]] || fail "review-live-terminal-seeding: the seeding rule does not name the verifier: $found"
  [[ "$found" == *[Ff]ixture* || "$found" == *[Rr]eplay* || "$found" == *[Ss]cript* || "$found" == *[Hh]arness* ]] \
    || fail "review-live-terminal-seeding: the seeding rule names no fixture, harness, script or replay seam: $found"
}

cases=(lint_note_retired skills_rule_retired oracle_negative_crosscheck review_live_terminal_seeding)
for c in "${cases[@]}"; do
  [[ -z "$only" || "$only" == "$c" ]] || continue
  "case_$c"
  printf 'PASS %s\n' "$c"
done
# AUTOMETTA-CONTRACT-END

printf 'PASS: 246-card-time-check-updates\n'
