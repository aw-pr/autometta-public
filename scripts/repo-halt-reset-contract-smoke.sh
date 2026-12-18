#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 282-repo-halt-reset: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/282-repo-halt-reset.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
unset AUTOMETTA_HOST_TOKEN_CAP
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log"
for name in tick failure spend disabled unknown; do
  dir="$scratch/$name"
  mkdir -p "$dir/state"
  reason=tick-cap spent=8 enabled=true
  case "$name" in
    failure) reason=failure-cap ;;
    spend) reason=token-cap; spent=110 ;;
    disabled) enabled=false ;;
  esac
  jq -n --arg reason "$reason" --argjson spent "$spent" '{
    version:1, halted:true,halted_at:"2026-12-11T01:00:00Z",halt_reason:$reason,
    token_cap_total:100,tokens_spent:$spent,lifetime_tokens_spent:120,
    clock_ticks_used:10,clock_tick_cap:10,idle_ticks_used:4,
    consecutive_failures:3,consecutive_failure_cap:3,
    breaches:[{cleared_by:"halt",reasons:["tick-cap"],tokens_spent:7}]}' >"$dir/state/budget.json"
  cp "$dir/state/budget.json" "$scratch/$name.before"
  if [[ "$name" != unknown ]]; then
    printf 'repo_path: "%s"\nenabled: %s\n' "$dir" "$enabled" >"$AUTOMETTA_HOME/subscribers/$name.yaml"
  fi
done
reset() { bash "$root/scripts/tick.sh" --reset-halt "$@" >"$scratch/result" 2>&1; }
untouched() { cmp -s "$scratch/$1.before" "$scratch/$1/state/budget.json" || fail "$1 changed"; }
check_reset() {
  jq -e --argjson halted "$2" --argjson spend "$3" '
    .halted == $halted and .clock_ticks_used == 0 and .idle_ticks_used == 0 and
    .consecutive_failures == 0 and .tokens_spent == $spend and .lifetime_tokens_spent == 120 and
    .breaches[0] == {cleared_by:"halt",reasons:["tick-cap"],tokens_spent:7} and
    (if $halted then .halt_reason == "token-cap" else .halt_reason == null end) and
    any(.breaches[]?; .cleared_by == "reset-halt")' "$scratch/$1/state/budget.json" >/dev/null ||
    fail "$1 counters, spend latch or breach history wrong"
}
reset "$scratch/tick" || fail "scoped CLI refused registered repo: $(tail -n 1 "$scratch/result")"
check_reset tick false 8
mkdir "$scratch/failure/state/.tick.lock"
printf '%s\n' "$$" > "$scratch/failure/state/.tick.lock/pid"
if reset "$scratch/failure"; then fail "reset while another live process holds lock"; fi
untouched failure
rm "$scratch/failure/state/.tick.lock/pid"
rmdir "$scratch/failure/state/.tick.lock"
for name in failure spend disabled unknown; do untouched "$name"; done
reset "$scratch/spend" || fail "scoped spend reset refused"
check_reset spend true 110
untouched failure
for name in disabled unknown missing; do
  if reset "$scratch/$name"; then fail "$name target accepted"; fi
  untouched failure
done
cp "$scratch/spend/state/budget.json" "$scratch/spend.before"
if reset "$scratch/spend" --reset-tokens; then fail "scoped reset accepted token clearing"; fi
untouched spend
if bash "$root/scripts/tick.sh" --reset-tokens --reset-halt "$scratch/spend" >"$scratch/reverse.log" 2>&1; then
  fail "reverse option order cleared tokens"
fi
untouched spend
reset || fail "legacy fleet reset unavailable"
check_reset failure false 8
check_reset spend true 110
untouched disabled
untouched unknown
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 282 scoped halt reset'
