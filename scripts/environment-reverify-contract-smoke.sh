#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT
fail() { printf 'FAIL: 346-environment-reverify: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/346-environment-reverify.md
# Use the original subscriber and role stubs against the candidate tick.
git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/fix-loop-follow-ups-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^run_case()/,$d' >"$outer/setup"

exercise() (
  source "$outer/setup"
  case_name="$1"
  mkdir -p "$REF_CAPTURE"
  verdicts "$2" P
  loop_fixture
  fire
  [[ "$(loop_phase)" == open && "$(captures)" == 1 ]] || trace_fail "opening FAIL missed referee"
  candidate="$(field .referee_candidate)"
  folder="state/uat/$stage/referee/1"
  dir="$repo/$folder"
  report="$repo/state/verifiers/$stage.json"
  cp "$report" "$case_dir/original"
  jq -n --arg id "$stage" --arg who "$(field .referee_identity)" --arg c "$candidate" \
    --arg digest "$(field .referee_verdict_sha256)" \
    '{stage_id:$id,round:1,referee_identity:$who,candidate:$c,verdict_sha256:$digest,
      kind:"reverify",criteria:["1"],reason:"interpreter unavailable",evidence:"bin/python missing"}' >"$dir/ruling.json"
  cp "$dir/ruling.json" "$case_dir/ruling"
  drive 6
  calls="$(cat "$case_dir/verifier-calls")"
  echo "$case_name: status=$(field .status) close=$(closed_reason) verifier-calls=$calls"
  events | jq -se 'any(.[]; .event=="referee_ruling" and .kind=="reverify" and .next=="reassess")' >/dev/null ||
    die "missing collected reverify ruling"
  if [[ "$case_name" != environment ]]; then
    [[ "$(field .status)" == completed && "$(closed_reason)" == passed && "$calls" == 2 &&
       "$(failures)" == 0 && "$(escalations)" == 0 ]] || trace_fail "automatic reassessment lost"
    exit 0
  fi
  [[ "$calls" == 1 ]] || die "automatic verifier after environment-only reverify ($calls calls including opening FAIL)"
  [[ "$(field .status)" == verifier_failed && "$(field .fix_loop.state)" == closed &&
     "$(field .fix_loop.reason)" == environment-reverify && "$(closed_reason)" == environment-reverify &&
     "$(count_event fix_loop_closed)" == 1 && "$(failures)" == 1 && "$(escalations)" == 1 &&
     "$(captures)" == 1 && ! -e "$case_dir/fixer-calls" ]] || trace_fail "expected one attendance stop"
  yq -o=json '.' "$yaml" | jq -e '.current_stage == null and (.stages[0] |
    .verifier_attempts == 1 and .reassessment == null and .fix_loop.referee_next == null)' >/dev/null ||
    die "reassessment still armed or attempt consumed"
  cmp -s "$report" "$case_dir/original" && cmp -s "$dir/ruling.json" "$case_dir/ruling" ||
    die "verdict or ruling changed"
  notice="$(find "$AUTOMETTA_ESCALATIONS/pending" -type f -name "*-repo-$stage-*")"
  for cue in environment-reverify prerequisite reassess "$folder/ruling.json" "$folder/evidence.md" "$folder/decision.json"; do
    grep -Fiq "$cue" "$notice" || die "attendance notice missing $cue"
  done
  grep -Fxq 'bin/python missing' "$dir/evidence.md" || die "missing evidence"
  jq -e --arg c "$candidate" --arg e "$folder/evidence.md" '
    .route=="evidence" and .candidate==$c and .diagnosis=="interpreter unavailable" and .evidence==$e' \
    "$dir/decision.json" >/dev/null || die "lost bound decision"
  ctl reassess "$repo" "$stage" "$dir/decision.json" || die "explicit reassessment refused"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$candidate" ]] ||
    die "manual reassessment did not arm the preserved candidate"
)

errors=()
for spec in environment:E1 'mixed:E1 I2' other:O1; do
  name="${spec%%:*}"
  set +e
  ( set -e; exercise "$name" "${spec#*:}" ) >"$outer/$name.out" 2>"$outer/$name.err"
  rc=$?
  set -e
  cat "$outer/$name.out"
  if (( rc )); then errors+=("$name ($rc): $(tail -1 "$outer/$name.err")"); fi
done
(( ${#errors[@]} == 0 )) || fail "${errors[*]}"
# AUTOMETTA-CONTRACT-END
echo 'PASS: 346-environment-reverify'
