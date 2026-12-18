#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=Integration coverage for the fleet wake after verifier registration.
set -euo pipefail
# Reuse the offline tick, real Git worktrees and long-lived provider doubles.
# shellcheck source=scripts/stacked-start-contract-smoke.sh
source "$(dirname "$0")/stacked-start-contract-smoke.sh" adm-ok

requests="$(tick_request_dir)"
mkdir -m 700 "$requests"
mkdir -p "$AUTOMETTA_HOME/subscribers"
export AUTOMETTA_PIPELINE_PAIR_ON=off

for mode in pipeline stacked serial; do
  if [[ "$mode" == stacked ]]; then
    stacked_pair "wake-$mode"
  else
    new_repo "wake-$mode"
    card 02-head Codex '- **Path claims:** head.txt, head-new.txt, head-staged.txt'
    if [[ "$mode" == serial ]]; then
      card 03-tail Codex '- **Path claims:** tail.txt' '- **Dispatch:** serial'
    else
      card 03-tail Codex '- **Path claims:** tail.txt, tail-new.txt'
    fi
    seed
    queue 02-head 03-tail
    head_plan
    tail_plan
  fi
  : "${repo:?}" "${name:?}" "${scratch:?}"
  printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$AUTOMETTA_HOME/subscribers/test.yaml"
  head_dispatched
  consume_fleet_tick_request
  head_reaped
  [[ "$(worker_starts 03-tail)" == 0 ]] || fail "tail started in the verifier launch tick"
  if [[ "$mode" == serial ]]; then
    [[ ! -e "$requests/pending" ]] || fail "serial tail requested another scan"
    continue
  fi
  [[ -d "$requests/pending" ]] || fail "$mode verifier launch omitted the follow-up scan"
  consume_fleet_tick_request
  fire
  t_in_flight || { tail -n 10 "$scratch/$name.tick.log" >&2; fail "$mode did not overlap"; }
  kill -0 "$(st 02-head .verifier_pid)"
  [[ ! -f "$repo/state/verifiers/02-head.json" && "$(top .current_stage)" == 02-head ]] ||
    fail "$mode did not preserve the live head"
  [[ ! -e "$requests/pending" ]] || fail "$mode repeated the wake"
  echo "PASS: $mode worker started before verifier output"
done
echo 'PASS: serial tail left the request directory empty'
