#!/usr/bin/env bash
# Usage: preparation-trial-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/247-preparation-trial.md
fail() { printf 'FAIL: 247-preparation-trial: %s\n' "$1" >&2; exit 1; }
review="$root/skills/autometta-card-review/SKILL.md"
oracle="$root/skills/autometta-oracle/SKILL.md"
design="$root/skills/autometta-run-design/SKILL.md"

# section <file> <heading-regex>: the body of the first ## or ### heading
# matching the regex, up to the next heading of the same or higher level,
# one paragraph per output line so wrapped sentences match as one.
section() {
  python3 - "$1" "$2" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().splitlines()
out, level = [], None
for line in lines:
    m = re.match(r"^(#{2,3}) (.*)", line)
    if level is None:
        if m and re.search(sys.argv[2], m.group(2), re.IGNORECASE):
            level = len(m.group(1))
        continue
    if m and len(m.group(1)) <= level:
        break
    out.append(line)
paragraphs = re.split(r"\n\s*\n", "\n".join(out))
print("\n".join(" ".join(p.split()) for p in paragraphs if p.strip()))
PY
}

has() { grep -q -i -E -- "$2" <<<"$1"; }
need() { has "$1" "$2" || fail "$3"; }

trial_section() {
  local body
  body="$(section "$review" 'trial')"
  [[ -n "${body//[[:space:]]/}" ]] || fail "card-review has no section whose heading names the preparation trial"
  printf '%s' "$body"
}

case_tiers_defined() {
  local t; t="$(trial_section)"
  need "$t" 'harness card' "trial section does not define a harness card"
  for p in 'scripts/' 'skills/' 'schemas/' 'templates/'; do
    need "$t" "$p" "harness card definition omits $p"
  done
  need "$t" 'autometta repo' "harness card definition omits cards in the autometta repo"
  need "$t" 'UI card' "trial section does not define a UI card"
  need "$t" 'pixel|screenshot|browser' "UI card definition names no rendered-pixel or browser judgement"
  need "$t" 'native window|AppKit' "UI card definition omits native windows"
  need "$t" 'live terminal' "UI card definition omits the live-terminal-render rule"
  need "$t" 'ordinary card' "trial section does not define an ordinary card"
}

case_optional_steps() {
  local t; t="$(trial_section)"
  local line
  for step in 'cold read' 'regression rehearsal' 'claims closure'; do
    line="$(grep -i -E -- "$step" <<<"$t" | grep -i -E 'optional' || true)"
    [[ -n "$line" ]] || fail "trial section does not mark the $step optional"
    grep -q -i 'ordinary' <<<"$line" || fail "the $step is not optional specifically on ordinary cards: $line"
  done
  need "$t" '(required|keep|mandatory)[^.]*(harness|UI)|(harness|UI)[^.]*(required|keep|mandatory)' \
    "trial section does not keep the optional steps required on harness and UI cards"
}

case_deterministic_gates() {
  local t; t="$(trial_section)"
  need "$t" 'every card' "trial section does not say which gates stay on every card"
  need "$t" 'card-lint[^ ]* --strict|strict lint' "every-card gates omit strict lint"
  need "$t" 'card-test' "every-card gates omit card-test"
  need "$t" 'base[- ]red|red on the base' "every-card gates omit base-red proof"
  need "$t" 'cross-check|negative case' "every-card gates omit the oracle negative-case cross-check"
}

case_batch_rules() {
  local t; t="$(trial_section)"
  need "$t" 'fresh[^.]*chat' "trial section does not require each batch prepared in a fresh chat"
  need "$t" 'receipt' "trial section does not require a preparation receipt"
  need "$t" 'receipt[^.]*(step|ran)|(step|ran)[^.]*receipt' "the receipt is not said to name the steps that ran"
  need "$t" 'no new card-time check' "trial section does not freeze new card-time checks"
}

case_dates_and_thresholds() {
  local t; t="$(trial_section)"
  need "$t" 'two weeks|14 days' "trial section does not say the trial runs two weeks"
  need "$t" 'cutover' "trial section does not tie the start to the cutover"
  local start
  start="$(grep -i -E 'trial start' <<<"$t" || true)"
  [[ -n "$start" ]] || fail "trial section has no 'Trial start' line"
  grep -q -E '20[0-9]{2}-[01][0-9]-[0-3][0-9]|pending cutover' <<<"$start" \
    || fail "the 'Trial start' line carries neither a date nor 'pending cutover': $start"
  need "$t" '20 ?(%|per ?cent)' "trial section omits the 20 per cent card or oracle defect threshold"
  need "$t" '65 ?(%|per ?cent)' "trial section omits the 65 per cent first-attempt threshold"
  need "$t" 'roll ?back' "trial section does not say what crossing a threshold does"
  need "$t" 'first-attempt' "trial section does not name first-attempt pass as a measure"
}

case_other_skills_follow() {
  local step8
  step8="$(awk '/^8\. \*\*Lint and queue/{on=1} /^## /{on=0} on' "$oracle" | tr '\n' ' ')"
  [[ -n "$step8" ]] || fail "oracle skill lost step 8"
  need "$step8" 'ordinary' "oracle step 8 still asks for a cold read on every card"
  need "$step8" 'trial' "oracle step 8 does not point at the preparation trial"
  local spend
  spend="$(section "$design" '^5\. Spend plan')"
  [[ -n "${spend//[[:space:]]/}" ]] || fail "run-design lost section 5"
  need "$spend" 'ordinary' "run-design spend plan does not size preparation by tier"
  need "$spend" 'trial' "run-design spend plan does not point at the preparation trial"
}

case_kept_rules() {
  grep -q -E '^## 1\. Interview' "$review" || fail "card-review lost its interview heading"
  grep -q -E '^## 3\. Cold read' "$review" || fail "card-review lost its cold-read heading"
  grep -q -E '^### Snapshot preparation usage' "$review" || fail "card-review lost the preparation meter section"
  grep -q -E '^## Procedure' "$oracle" || fail "oracle skill lost its Procedure heading"
  grep -q 'card-lint.sh --strict' "$review" || fail "card-review no longer requires strict lint"
}

cases=(tiers_defined optional_steps deterministic_gates batch_rules dates_and_thresholds other_skills_follow kept_rules)
for c in "${cases[@]}"; do
  [[ -z "$only" || "$only" == "$c" ]] || continue
  "case_$c"
  printf 'PASS %s\n' "$c"
done
# AUTOMETTA-CONTRACT-END

printf 'PASS: 247-preparation-trial\n'
