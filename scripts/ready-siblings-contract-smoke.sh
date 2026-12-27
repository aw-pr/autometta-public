#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/187-ready-sibling-overlap.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
mkdir -p "$tmp/controller"
source "$root/scripts/tick.sh"
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
network_preflight_ok() { return 0; }
ensure_run_worktree() { printf '%s\n' "$1"; }
spawn_worker_for_stage() { touch "$repo/spawned"; }
for scenario in ready awaiting intersect serial; do
  repo="$tmp/$scenario"
  state="$repo/state/state.yaml"
  mkdir -p "$repo/state" "$repo/stage-cards"
  git -C "$repo" init -qb dev
  for id in 01-parent 02-head 03-tail; do
    card="$repo/stage-cards/$id.md"
    if [[ "$id" == 02-head ]]; then worker=Codex; verifier=Claude; else worker=Claude; verifier=Codex; fi
    printf '# Fixture\n- **Worker:** %s Fixture\n- **Verifier:** %s Fixture\n' "$worker" "$verifier" >"$card"
    if [[ "$id" == 01-parent ]]; then
      printf '%s\n' '- **Dispatch:** serial' >>"$card"
    else
      claim="$id.txt"
      if [[ "$scenario" == intersect ]]; then claim=shared.txt; fi
      if [[ "$scenario" == serial && "$id" == 03-tail ]]; then
        printf '%s\n' '- **Dispatch:** serial' >>"$card"
      else
        printf '%s\n' '- **Dispatch:** pipeline' "- **Path claims:** $claim" >>"$card"
      fi
      printf '%s\n' '- **Depends on:** 01-parent' >>"$card"
    fi
  done
  git -C "$repo" add stage-cards
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm seed
  tip="$(git -C "$repo" rev-parse HEAD)"
  printf '{"stages":[],"current_stage":null}\n' >"$state"
  printf '{"total_tokens":100}\n' >"$repo/state/cost-log.jsonl"
  printf '{"token_cap_total":4000,"tokens_spent":0}\n' >"$repo/state/budget.json"
  for id in 01-parent 02-head 03-tail; do
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$id.md" >/dev/null
  done
  stage_landing=merged
  if [[ "$scenario" == awaiting ]]; then stage_landing=awaiting; fi
  TIP="$tip" LANDING="$stage_landing" yq -i '.stages[0].status="completed" | .stages[0].commit=strenv(TIP) | .stages[0].integration={"state":strenv(LANDING),"head":strenv(TIP)} | .current_stage="02-head" | .stages[1].status="in_progress" | .stages[1].dispatch_base_tip=strenv(TIP)' "$state"
  if pipeline_try_dispatch_tail "$repo" "$state" 02-head ""; then paired=yes; else paired=no; fi
  if [[ "$scenario" == ready ]]; then
    [[ "$paired" == yes && -e "$repo/spawned" ]] || { echo "FAIL: 187: the ready sibling was not paired and started" >&2; exit 1; }
    state_json "$state" | jq -e '.current_stage=="02-head" and .pipeline_pair.head=="02-head" and .pipeline_pair.tail=="03-tail"' >/dev/null
  else
    [[ "$paired" == no && ! -e "$repo/spawned" ]] || { echo "FAIL: 187: a pair was formed or a tail started in the $scenario case" >&2; exit 1; }
    state_json "$state" | jq -e '.stages[2].status=="pending" and .pipeline_pair==null' >/dev/null
  fi
done
# AUTOMETTA-CONTRACT-END
echo 'PASS: ready sibling overlap and refusals'
