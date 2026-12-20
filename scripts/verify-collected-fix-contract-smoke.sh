#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
fail() { printf 'FAIL: 343-verify-collected-fix: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/343-verify-collected-fix.md
# Pin the subscriber, agent doubles and tick driver. The loaded driver sources
# production code from this checkout. No sibling checkout is needed for replay.
setup="$(git -C "$root" show 2d83f47eb07ee5491d923c0cd7f9cd5f3c4237e9:scripts/fix-loop-contract-smoke.sh |
  sed '/^root=/d; /^fail()/d; /^all_cases=/,$d')"
source /dev/stdin <<<"$setup"

check_round() (
  case_name="$1"
  verdicts I1 "$2"
  if [[ "$case_name" == pass ]]; then
    meta=$'- **Recovery attempts:** 10\n- **Fix rounds:** 1' fixture
  else
    fixture
  fi
  fire
  fire
  [[ "$(loop_phase)" == open && "$(cat "$case_dir/fixer-calls")" == 1 ]] || die "no first fixer"
  if [[ "$case_name" == pass && "$(field .fix_loop.rounds_limit)" != 1 ]]; then
    die "fixture did not exhaust the one-round ceiling"
  fi
  # The fixture's default launcher treats every role as a fixer. Let any
  # referee exit without a ruling so the original trigger stays observable.
  mkdir "$case_dir/referee-bin"
  cat >"$case_dir/referee-bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
for arg in "$@"; do
  if [[ "$arg" == claude ]]; then
    printf 'Total tokens: 2000\n'
    exit 0
  fi
done
touch "$FIX_CASE_DIR/unexpected-dispatch"
exit 1
STUB
  chmod +x "$case_dir/referee-bin/op-fetch"
  export PATH="$case_dir/referee-bin:$PATH"
  # Recreate the state just before collection of a referee-directed fix.
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fix_loop |=
    (.failure_streaks = {"1":3} | .allowance_tokens = $limit)' \
    --arg id "$stage" --argjson limit "$3"
  fire
  ev_is fix_collected 'length == 1 and .[0].outcome == "fixed" and (.[0].candidate | test("^[a-f0-9]{40}$"))' ||
    die "fixture did not collect a fixed candidate"
  if [[ "$case_name" == allowance ]]; then
    [[ "$(closed_reason)" == allowance && "$(count_event reassessed)" == 0 &&
       "$(cat "$case_dir/verifier-calls")" == 1 ]] || die "spent allowance failed to stop reassessment"
    exit 0
  fi
  candidate="$(loop_events fix_collected | jq -r '.[0].candidate')"
  loop_events reassessed | jq -e --arg c "$candidate" 'length == 1 and .[0].candidate == $c and .[0].route == "repair"' >/dev/null ||
    die "fixed candidate did not reach reassessment (close=$(closed_reason), referee starts=$(count_event referee_dispatched))"
  for i in {1..10}; do
    [[ "$(loop_phase)" != closed ]] || break
    fire
  done
  [[ "$(cat "$case_dir/verifier-calls")" == 2 && "$(cat "$case_dir/fixer-calls")" == 1 &&
     "$(count_event reassessed)" == 1 && ! -e "$case_dir/unexpected-dispatch" ]] || die "expected one repair and one fresh verifier"
  if [[ "$case_name" == pass ]]; then
    [[ "$(field .status)" == completed && "$(closed_reason)" == passed &&
       "$(count_event referee_dispatched)" == 0 ]] || die "fresh PASS did not land cleanly"
    git -C "$repo" show dev:output | grep -qx 'fix round 1' || die "landed output omits the fix"
  else
    [[ "$(closed_reason)" == no-progress && "$(field .status)" == verifier_failed ]] ||
      die "fresh FAIL lost the earlier failure streak"
    ev_is referee_dispatched 'length == 1 and .[0].trigger == "no-progress"' || die "missing no-progress hand-off"
  fi
)

check_docs() {
  awk '
    /^[0-9]+[.] / { active = ($2 == "`no-progress`") }
    active && /`fixed`/ { found=1 }
    END { exit !found }
  ' "$root/docs/tick-loop.md" || die "no-progress entry omits the fixed exception"
}

failed=0
for label in pass fail allowance docs; do
  [[ -z "$only" || "$only" == "$label" ]] || continue
  set +e
  (
    set -e
    case "$label" in
      pass) check_round pass P 3000000 ;;
      fail) check_round fail I1 3000000 ;;
      allowance) check_round allowance P 1 ;;
      docs) check_docs ;;
    esac
  ) >"$scratch/$label.log" 2>&1
  rc=$?
  set -e
  if (( rc )); then
    printf 'FAIL: 343-verify-collected-fix: %s: %s\n' "$label" "$(tail -1 "$scratch/$label.log")" >&2
    failed=1
  fi
done
case "$only" in ''|pass|fail|allowance|docs) ;; *) fail "unknown case" ;; esac
(( failed == 0 )) || exit 1
# AUTOMETTA-CONTRACT-END
echo "PASS: 343-verify-collected-fix ${only:-all cases}"
