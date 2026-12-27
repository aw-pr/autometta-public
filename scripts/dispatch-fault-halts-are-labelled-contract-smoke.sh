#!/usr/bin/env bash
# Frozen contract for stage card 440. When a worker or verifier dies at once on
# a dispatch fault, the halt reason and the tick log carry card 328's fixed
# label with at most an environment variable name and an op exit code, never the
# matched line of the role's log.
#
# Each row is one of the tick's own fires (_process_repo_locked) over a
# throwaway subscriber with a real run worktree. The role is a dead PID and a
# short log. The provider-window, spend and network gates and the state-branch
# snapshot are stood in for.
#
# Usage: dispatch-fault-halts-are-labelled-contract-smoke.sh [case ...]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 440-dispatch-fault-halts-are-labelled: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/440-dispatch-fault-halts-are-labelled.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" AUTOMETTA_NOTIFY=0
export AUTOMETTA_ESCALATIONS="$scratch/escalations" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME" "$AUTOMETTA_ESCALATIONS"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
set -euo pipefail
IFS=$'\n\t'

die() { printf '%s\n' "$1" >&2; exit 1; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }
spawn_worker_for_stage() { die "a worker was started"; }
spawn_verifier_for_stage() { die "a verifier was started"; }

stage=01-a
new_repo() {
  repo="$scratch/$1"
  state="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  card="$repo/stage-cards/$stage.md"
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  printf '# Stage card 01: fixture\n\n## Metadata\n\n- **Worker:** Codex Fixture <worker-fixture@local>\n- **Verifier:** Claude Fixture <verifier-fixture@local>\n- **Dispatch:** serial\n\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n' >"$card"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
}
# fire ROLE TEXT [SECONDS]: the role started a minute ago, wrote TEXT that many
# seconds later (one by default) and died. Leaves the tick's log in $tick_log.
fire() {
  local role="$1" text="$2" after="${3:-1}" began log
  log="$repo/state/logs/$stage-$role.log"
  tick_log="$repo.tick.log"
  rm -f "$repo/state/logs/"* "$repo/state/envelopes/"* "$repo/state/verifiers/"* "$tick_log"
  printf '%b\n' "$text" >"$log"
  began="$(python3 - "$log" "$after" <<'PY'
import datetime, os, sys, time
began = int(time.time()) - 60
os.utime(sys.argv[1], (began + int(sys.argv[2]),) * 2)
print(datetime.datetime.fromtimestamp(began, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
PY
)"
  jq -n --arg id "$stage" --arg began "$began" --arg role "$role" --arg base "$(git -C "$repo" rev-parse dev)" \
    '{version:1,current_stage:$id,last_tick_at:$began,tick_count:0,clock_tick_budget_remaining:100,
      stages:[{id:$id,status:"in_progress",worker:"Codex Fixture <worker-fixture@local>",
        verifier:"Claude Fixture <verifier-fixture@local>",base_branch:"dev",dispatch_base_tip:$base,
        started_at:$began,worker_pid:99999999,verifier_attempts:0}
        + (if $role == "verifier" then {worker_pid:null,verifier_pid:99999999,verifier_attempts:1,
            verifier_started_at:$began,verifier_artefact:("state/verifiers/" + $id + ".json")} else {} end)]}' >"$state"
  [[ "$role" == worker ]] ||
    jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["fixture"],notes:"fixture"}' >"$repo/state/envelopes/$stage.json"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$budget"
  ( set -e; _process_repo_locked "$repo" "" ) >"$tick_log" 2>&1 || true
}
b() { jq -r "$1 // empty" "$budget"; }
s() { state_json "$state" | jq -r ".stages[0]$1 // empty"; }
# labelled ROLE LABEL TEXT [SECONDS]
labelled() {
  local role="$1" label="$2" text="$3"
  fire "$role" "$text" "${4:-1}"
  [[ "$(b .halt_reason)" == "dispatch-configuration-fault: $label" ]] ||
    die "$role: want the halt reason to end '$label', found '$(b .halt_reason)'"
  [[ "$(b '.halt_reasons | join(",")')" == dispatch-configuration-fault && "$(s .status)" == stalled &&
     "$(s .stall_marker)" == "dispatch_configuration_fault:$role" && "$(b .consecutive_failures)" == 0 ]] ||
    die "$role: the halt itself changed: $(b '.halt_reasons | join(",")'), $(s .status), $(s .stall_marker), $(b .consecutive_failures) failure(s)"
  [[ "$(s .verifier_attempts)" == 0 ]] || die "$role: $(s .verifier_attempts) verifier attempt(s) charged"
  grep -Fq "(dispatch-configuration-fault: $label)" "$tick_log" || die "$role: the tick log does not carry '$label': $(tail -n 2 "$tick_log" | tr '\n' ' ')"
  ! grep -rFq PLANTED "$tick_log" "$budget" "$state" "$AUTOMETTA_ESCALATIONS" "$AUTOMETTA_HOME" ||
    die "$role: text of the role's log was copied out: $(grep -rFl PLANTED "$tick_log" "$budget" "$state" "$AUTOMETTA_ESCALATIONS" "$AUTOMETTA_HOME" | head -n 1 | xargs basename)"
}
rows() {
  local role="$1"
  labelled "$role" 'credential lookup failed for FIXTURE_NAME (op exit 1)' 'PLANTED: error: failed to resolve FIXTURE_NAME (op exit 1) PLANTED'
  labelled "$role" 'credential lookup failed (op exit 124)' 'PLANTED: read timed out, op exit 124 PLANTED'
  labelled "$role" 'credential lookup failed' 'PLANTED: failed to resolve planted_name PLANTED'
  labelled "$role" 'credential lookup failed' 'PLANTED: op exit 1234 PLANTED'
  labelled "$role" 'CLI not logged in' 'PLANTED: Not logged in. PLANTED'
  labelled "$role" 'auth route resolver failed' 'PLANTED: auth-route resolver failed PLANTED'
  labelled "$role" 'op-fetch not on PATH' 'PLANTED: op-fetch not on PATH PLANTED'
  labelled "$role" 'auth mode mismatch' 'PLANTED: requires a PLANTED auth_mode'
  labelled "$role" 'command not found' 'PLANTED: command not found'
  labelled "$role" 'file not found' 'PLANTED: No such file or directory'
  labelled "$role" 'CLI usage error' "error: unknown option '--PLANTED'"
}
case_worker() { new_repo worker; rows worker; }
case_verifier() { new_repo verifier; rows verifier; }
# The label is read from the whole matched line, whatever its length or bytes.
case_long_line() {
  local pad role
  pad="$(printf 'x%.0s' $(seq 1 300))"
  new_repo long
  for role in worker verifier; do
    labelled "$role" 'credential lookup failed for FIXTURE_NAME (op exit 7)' "PLANTED $pad failed to resolve FIXTURE_NAME (op exit 7)"
    labelled "$role" 'credential lookup failed for FIXTURE_NAME (op exit 7)' 'PLANTED \0377\0376 failed to resolve FIXTURE_NAME (op exit 7)'
  done
}
no_fault() {
  [[ "$(b '.halt_reasons // [] | join(",")')" != *dispatch-configuration-fault* && "$(s .stall_marker)" != dispatch_configuration_fault:* ]] ||
    die "$1 halted as a dispatch fault"
}
# Control: a log that matches no fault shape does not halt as a dispatch fault.
case_ordinary() {
  local role
  new_repo ordinary
  for role in worker verifier; do
    fire "$role" 'error: three of the six frames did not render'
    no_fault "$role: an ordinary error"
  done
}
# A fault is a log of at most 512 bytes, last written within two seconds.
case_limits() {
  local role fault='failed to resolve FIXTURE_NAME (op exit 7)' label='credential lookup failed for FIXTURE_NAME (op exit 7)' pad
  # With the line end, this pad makes a log of exactly 512 bytes.
  pad="$(printf 'x%.0s' $(seq 1 $(( 511 - ${#fault} ))))"
  new_repo limits
  for role in worker verifier; do
    labelled "$role" "$label" "$pad$fault"
    fire "$role" "x$pad$fault"
    no_fault "$role: a log of 513 bytes"
    labelled "$role" "$label" "$fault" 2
    fire "$role" "$fault" 3
    no_fault "$role: a log written three seconds after the start"
  done
}
case_docs() {
  local loop contract
  loop="$(tr '\n' ' ' <"$root/docs/tick-loop.md" | tr -s ' ')"
  contract="$(tr '\n' ' ' <"$root/docs/dispatch-contract.md" | tr -s ' ')"
  [[ "$loop" != *'halts once with that line in `halt_reason`'* ]] || die "tick-loop.md still says halt_reason carries the log line"
  [[ "$contract" != *'carries the offending log line'* && "$contract" != *'without the log line `halt_reason` carries'* ]] ||
    die "dispatch-contract.md still says halt_reason carries the log line"
  [[ "$loop" == *'`credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)`'* ]] || die "tick-loop.md does not give the labelled reason"
}
# Card 108's block changes in the one assertion card 440 names, and its card
# carries the new digest and the note. The rest of that card stays as written.
note108() {
  cat <<'NOTE'
Card 440 (P-20261219-e5b0), which quotes the operator's approval of this amendment, makes the halt reason of a worker or verifier dispatch fault carry a fixed label in place of the matched log line, as card 328 did for the referee. The check `the halt reason carries the op-fetch line` wanted the raw op-fetch line inside `halt_reason`. It is now `the halt reason carries the op-fetch label` and wants the whole reason to be `dispatch-configuration-fault: credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)`. It still proves that the operator is told which lookup failed and with what exit. Nothing else in the block changes. Criterion 2 describes the reason as it was.

Digest before: `sha256:5f404402b1158533adc698c8538fe5c544a22ce42275e5afa56758945c9352fe`. Digest after: `sha256:60e35fc70e68a2846d41642aa06f97e2f9d80eef3fb195d86a4aa602e46cda5f`.
NOTE
}
case_owners() {
  local gate="$root/scripts/check-contract-test-gate.sh" smoke="$root/scripts/network-fault-smoke.sh"
  local card="$root/stage-cards/108-a-dead-network-does-not-spend-a-dispatch.md" printed declared note kept
  printed="$("$gate" print "$smoke")" || die "cannot digest card 108's smoke"
  [[ "$printed" != sha256:5f404402b1158533adc698c8538fe5c544a22ce42275e5afa56758945c9352fe ]] || die "card 108's smoke is not amended"
  [[ "$printed" == sha256:60e35fc70e68a2846d41642aa06f97e2f9d80eef3fb195d86a4aa602e46cda5f ]] || die "card 108's smoke changed beyond the one assertion: $printed"
  declared="$("$gate" --read-declaration "$card" | jq -r '.[1]')" || die "cannot read card 108's digest"
  [[ "$declared" == "$printed" ]] || die "card 108 declares $declared"
  note="$(awk '/^## Amendment, / {on=1} on' "$card")"
  [[ "${note%%$'\n'*}" =~ ^##\ Amendment,\ [0-9]+\ [A-Z][a-z]+\ [0-9]{4}$ ]] || die "card 108 has no dated Amendment section"
  [[ "${note#*$'\n'}" == $'\n'"$(note108)" ]] || die "card 108's note is not the text on card 440"
  kept="$(awk '/^## Amendment, / {exit} {sub(/^- \*\*Assertions digest:\*\* `sha256:[0-9a-f]+`/, "- **Assertions digest:** `-`"); print}' "$card")"
  kept="$(printf '%s\n' "$kept" | shasum -a 256 | cut -d' ' -f1)"
  [[ "$kept" == a38b73f1d16ffb8ff5ad74c593b1c0b0349c3d256fa227290f5682bd0c7a1c84 ]] || die "the rest of card 108 changed: $kept"
}
all_cases=(worker verifier long_line limits ordinary docs owners)
selected=("$@")
(( $# )) || selected=("${all_cases[@]}")
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.out" 2>"$scratch/$case_name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_name: $(grep -v '^[[:space:]]*$' "$scratch/$case_name.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_name"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 440-dispatch-fault-halts-are-labelled: %s case(s)\n' "${#selected[@]}"
