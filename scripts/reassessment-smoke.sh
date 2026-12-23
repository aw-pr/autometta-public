#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=regression for verifier reassessment
set -euo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_HOME="$tmp/controller" AUTOMETTA_ROOT="$(dirname "$dir")"
export HOME="$tmp/home"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"
source "$dir/phat-controller.sh"
set -euo pipefail
repo="$tmp/subscriber"
stage=99-reassessment
next=100-next
card="$repo/stage-cards/$stage.md"
report="$repo/state/verifiers/$stage.json"
decision="$tmp/decision.json"
work="$(worktree_path_for_stage "$repo" "$stage")"
yaml="$repo/state/state.yaml"
ctl() { "$AUTOMETTA_ROOT/bin/autometta" phat-controller "$@"; }
refuse() {
  if "$@" >"$tmp/refusal" 2>&1; then echo "unexpected acceptance: $*" >&2; exit 1; fi
}
fixture() {
  rm -rf "$repo" "$work"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  mkdir -p "$repo"/{stage-cards,state/{verifiers,envelopes,logs}} "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# Successor fixture\n\n- **Worker:** Claude Opus 5 <claude-opus-5@local>\n- **Verifier:** Claude Opus 5 <claude-opus-5@local>\n' >"$repo/stage-cards/$next.md"
  printf '# Stage card 99\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Recovery attempt:** 1\n- **Recovery attempts:** 3\n\n## Acceptance criteria\n\n1. Show the result.\n' >"$card"
  if [[ "${1:-}" == oracle ]]; then
    local marker=AUTOMETTA-CONTRACT-
    printf '# %sBEGIN card=stage-cards/%s.md\nvalue=short\n[[ ${#value} -ge 6 && "$1" == valid ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
    local digest
    digest="$("$dir/check-contract-test-gate.sh" print "$repo/check.sh")"
    printf '\n## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n' "$digest" >>"$card"
  fi
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  echo implementation >"$work/output"
  git -C "$work" add output
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" branch "wip/$stage-attempt-1" "$wip"
  jq -n --arg id "$stage" --arg base "$base" --arg wip "$wip" \
    '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261128-120000",worker:"Fixture <worker@local>",
    verifier:"Fixture <verifier@local>",status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
    wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"missing evidence"}]}' >"$report"
  echo 'Original evidence at sample A. Repeat the measurement.' >"$repo/state/uat/$stage/index.md"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:10000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:3,halted:false}' >"$repo/state/budget.json"
}
assert_landing() {
  local candidate="$1"
  [[ "$(git -C "$repo" rev-parse dev)" != "$candidate" ]] || { echo "FAIL: the candidate itself became dev's head" >&2; exit 1; }
  [[ "$(git -C "$repo" show -s --format=%P dev)" == "$base" ]] || { echo "FAIL: the landing is not one commit on the base" >&2; exit 1; }
  [[ "$(git -C "$repo" rev-parse "wip/$stage-attempt-1")" == "$wip" ]] || { echo "FAIL: the landing moved the preserved branch" >&2; exit 1; }
  git -C "$repo" diff --exit-code "$candidate" dev -- . ':(exclude)memory/facts.jsonl'
}
plan() {
  ctl recovery-plan "$repo" "$stage" | jq --arg e "state/uat/$stage/index.md" \
    '.route="evidence" | .diagnosis="Evidence handoff repaired" | .evidence=$e' >"$decision"
}
arm() { ctl reassess "$repo" "$stage" "$decision"; }
add_successor() {
  state_apply_json "$yaml" '.stages += [{id:$next,status:"pending",depends_on:[$stage]}]' \
    --arg next "$next" --arg stage "$stage"
}
fixture
queue="$AUTOMETTA_HOME/tick-requests"
mkdir -m 0700 "$queue"
mkdir -p "$AUTOMETTA_HOME/subscribers"
printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/subscriber.yaml"
stamp_verifier_completion "$repo" "$yaml" "$stage" "state/verifiers/$stage.json"
python3 "$dir/lib/recovery_report.py" observe "$repo" "$stage" "$report"
plan
jq -e --arg report "state/verifiers/$stage.json" '
  .verifier_report == $report and .failed_criteria[0].evidence == "missing evidence"
' "$decision" >/dev/null
claim="$repo/state/repair-claims/$stage.json"
[[ ! -e "$claim" ]] || { echo "FAIL: a claim exists before anyone made one" >&2; exit 1; }
activity() {
  local action="$1"
  shift
  ctl repair-activity "$repo" "$stage" "$action" "$decision" "$@"
}
before="$(shasum "$yaml" "$report" "$repo/state/budget.json")"
(AUTOMETTA_REPAIR_SESSION=alice activity claim Alice) >"$tmp/alice" 2>&1 & a=$!
(AUTOMETTA_REPAIR_SESSION=bob activity claim Bob) >"$tmp/bob" 2>&1 & b=$!
won=0
if wait "$a"; then winner=alice; other=bob; won=$((won+1)); fi
if wait "$b"; then winner=bob; other=alice; won=$((won+1)); fi
if [[ "$won" != 1 || ! -s "$claim" ]]; then
  cat "$tmp/alice" "$tmp/bob" >&2
  exit 1
fi
export AUTOMETTA_REPAIR_SESSION="$other"
ctl recovery-plan "$repo" "$stage" | jq -e '.repair_activity.phase=="investigating"' >/dev/null
refuse activity claim Other
refuse activity fixing
refuse activity release
refuse activity takeover Other
refuse arm
refuse "$dir/requeue-stage.sh" --keep-budget "$repo" "$stage"
refuse "$dir/requeue-stage.sh" --worktree-only "$repo" "$stage"
export AUTOMETTA_REPAIR_SESSION="$winner"
activity fixing
mkdir -p "$AUTOMETTA_HOME/escalations/pending"
[[ ! -e "$queue/pending" ]] || { echo "FAIL: a repair activity asked for a tick" >&2; exit 1; }
printf 'repo: "%s"\nstage: "%s"\nkind: "verifier_failed"\ncreated: "2026-01-01T00:01:01Z"\n' "$repo" "$stage" >"$AUTOMETTA_HOME/escalations/pending/episode.md"
printf '{"families":{}}\n' >"$tmp/quota.json"
fleet() { "$dir/fleet-watch.sh" --json --quota-json "$tmp/quota.json"; }
"$dir/status.sh" --repo "$repo" >"$tmp/status"
grep -F "$stage · verifier_failed · Fixing failure" "$tmp/status"
fleet | jq -e --arg id "$stage" '.repos[0].repair_activity[$id].phase=="fixing" and
  .repos[0].blocked==1 and .repos[0].escalations==1 and all(.signals[]; .signal!="escalation-waiting")' >/dev/null
"$dir/aggregate-dashboard.sh" --only "$repo" --out-dir "$tmp/dash" >/dev/null
jq -e '.repos[0].stages[0] | .status=="verifier_failed" and .repair_activity.phase=="fixing"' "$tmp/dash/data.json" >/dev/null
"$dir/reap-worktrees.sh" "$repo" >/dev/null
[[ -f "$work/output" ]] || { echo "FAIL: the reaper removed a worktree under repair" >&2; exit 1; }
yq -i -o=json '.expires_at=1' "$claim"
fleet | jq -e 'any(.signals[]; .signal=="repair-unattended")' >/dev/null
refuse activity fixing
export AUTOMETTA_REPAIR_SESSION="$other"
activity takeover Successor
AUTOMETTA_REPAIR_SESSION="$winner" refuse activity release
activity release
[[ ! -e "$claim" && -f "$AUTOMETTA_HOME/escalations/pending/episode.md" ]] || { echo "FAIL: releasing a claim left it, or removed the escalation" >&2; exit 1; }
[[ "$(shasum "$yaml" "$report" "$repo/state/budget.json")" == "$before" ]] || { echo "FAIL: claiming and releasing changed state, report or budget" >&2; exit 1; }
activity claim Successor
activity fixing
yq -i '.stages[0].verifier_attempts=3' "$yaml"
refuse activity fixing
refuse arm
yq -i '.stages[0].verifier_attempts=1' "$yaml"
yq -i '.halted=true' -o=json "$repo/state/budget.json"
refuse arm
yq -i '.halted=false' -o=json "$repo/state/budget.json"
printf 'drift\n' >>"$work/output"
refuse arm
git -C "$work" restore output
jq '.criteria=[]' "$report" >"$tmp/other"
cp "$report" "$tmp/original"
cp "$tmp/other" "$report"
refuse arm
cp "$tmp/original" "$report"
git -C "$repo" worktree remove "$work"
git -C "$repo" branch -D "autometta/$stage" >/dev/null
[[ ! -e "$queue/pending" ]] || { echo "FAIL: a refused arm asked for a tick" >&2; exit 1; }
mkdir "$tmp/bin"
cat >"$tmp/bin/mkdir" <<'STUB'
#!/usr/bin/env bash
if [[ "${*: -1}" == "$AUTOMETTA_HOME/tick-requests/pending" ]]; then
  [[ ! -e "$REASSESSMENT_REPO/state/.tick.lock" ]] || exit 1
  [[ "$(yq -r '.stages[0].status' "$REASSESSMENT_REPO/state/state.yaml")" == in_progress ]] || exit 1
fi
exec /bin/mkdir "$@"
STUB
chmod +x "$tmp/bin/mkdir"
PATH="$tmp/bin:$PATH" REASSESSMENT_REPO="$repo" arm
[[ -d "$queue/pending" ]] || { echo "FAIL: arming did not ask for a tick" >&2; exit 1; }
rmdir "$queue/pending"
refuse arm
[[ ! -e "$queue/pending" ]] || { echo "FAIL: a second arm asked for a tick" >&2; exit 1; }
[[ ! -e "$claim" ]] || { echo "FAIL: arming left the repair claim" >&2; exit 1; }
"$dir/status.sh" --repo "$repo" >"$tmp/status"
grep -F 'Waiting for verifier' "$tmp/status"
archive="$(yq -r '.stages[0].reassessment.archive' "$yaml")"
cmp "$tmp/original" "$repo/$archive/verifier.json"
[[ ! -e "$report" && -L "$work/state" && "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] || { echo "FAIL: arming left the report, or did not restore the preserved worktree" >&2; exit 1; }
[[ "$(yq -r '.stages[0].verifier_attempts' "$yaml")" == 1 ]] || { echo "FAIL: arming changed the verifier attempts" >&2; exit 1; }
[[ "$(jq -r '.consecutive_failures' "$repo/state/budget.json")" == 1 ]] || { echo "FAIL: arming changed the failure count" >&2; exit 1; }
(cd "$work" && python3 "$dir/verify-sdk.py" --contract-context "$card") >"$tmp/prompt"
grep -F 'independently execute the prescribed fallback' "$tmp/prompt"
grep -F 'Repeat the measurement' "$tmp/prompt"
# Only external processes and network are stubbed. Let the reactor reserve and
# consume the new verifier attempt and integrate the preserved tree.
network_preflight_ok() { return 0; }
quota_gate_role_dispatch() { return 0; }
spawn_worker_for_stage() {
  [[ "$1" == "$repo/stage-cards/$next.md" ]] || { echo "unexpected worker dispatch" >&2; return 1; }
  echo successor >>"$tmp/spawns"
}
spawn_verifier_for_stage() {
  echo verifier >>"$tmp/spawns"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"PASS",criteria:[{id:1,verdict:"PASS",evidence:"measured"}]}' >"$report"
  state_apply_json "$yaml" '.stages[0] |= (.verifier_artefact=$p | .verifier_pid=99999999)' --arg p "state/verifiers/$stage.json"
}
_process_repo_locked "$repo" ""
[[ "$(cat "$tmp/spawns")" == verifier && "$(yq '.stages[0].verifier_attempts' "$yaml")" == 2 ]] || { echo "FAIL: the first tick did not dispatch one verifier as attempt 2" >&2; exit 1; }
"$dir/status.sh" --repo "$repo" >"$tmp/status"
grep -F 'Verifying' "$tmp/status"
add_successor
sleep 30 &
live_verifier=$!
state_apply_json "$yaml" '.stages[0].verifier_pid = $pid' --argjson pid "$live_verifier"
_process_repo_locked "$repo" ""
kill "$live_verifier"
wait "$live_verifier" 2>/dev/null || true
[[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]] || { echo "FAIL: a live verifier's stage left in_progress" >&2; exit 1; }
[[ "$(yq -r '.stages[1].status' "$yaml")" == pending ]] || { echo "FAIL: a successor started before its dependency landed" >&2; exit 1; }
_process_repo_locked "$repo" ""
[[ "$(yq -r '.stages[0].status' "$yaml")" == completed && "$(yq -r '.stages[0].integration.state' "$yaml")" == merged ]] || { echo "FAIL: the PASS did not complete and merge the stage" >&2; exit 1; }
assert_landing "$wip"
[[ "$(tail -n1 "$tmp/spawns")" == successor && "$(yq -r '.stages[1].status' "$yaml")" == in_progress ]] || { echo "FAIL: the landing did not start the successor" >&2; exit 1; }
ctl recovery-report "$repo" --since 2026-01-01 | jq -e '
  length == 1 and .[0].route == "evidence" and .[0].next_verdict == "PASS" and
  .[0].acceptance_integration == "merged" and .[0].role_receipts.worker == 0 and
  .[0].role_receipts.verifier == 1 and .[0].unknown_usage == 1' >/dev/null
fixture
plan
echo fix >>"$work/output"
git -C "$work" commit -qam repair
candidate="$(git -C "$work" rev-parse HEAD)"
jq --arg c "$candidate" '.route="repair"|.candidate=$c' "$decision" >"$tmp/repair"
mv "$tmp/repair" "$decision"
refuse arm
sed -i.bak 's/Recovery attempt:\*\* 1/Recovery attempt:** 2/' "$card"
: >"$queue/pending"
arm
[[ -f "$queue/pending" ]] || { echo "FAIL: arming lost a tick request already waiting" >&2; exit 1; }
rm "$queue/pending"
[[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 2 ]] || { echo "FAIL: a repair on attempt 2 was not recorded as attempt 2" >&2; exit 1; }
_process_repo_locked "$repo" ""
_process_repo_locked "$repo" ""
[[ "$(yq '.stages[0].integration.state' "$yaml")" == merged ]] || { echo "FAIL: the repaired candidate did not merge" >&2; exit 1; }
assert_landing "$candidate"
fixture
git -C "$repo" worktree remove "$work"
rm "$report"
yq -i '.stages[0].status="stalled"' "$yaml"
plan
jq '.dispatch_before="2000-01-01T00:00:00Z"' "$decision" >"$tmp/expired"
refuse ctl reassess "$repo" "$stage" "$tmp/expired"
arm
[[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 1 ]] || { echo "FAIL: evidence with no report was not recorded as attempt 1" >&2; exit 1; }
_process_repo_locked "$repo" ""
echo drift >>"$work/output"
_process_repo_locked "$repo" ""
[[ "$(yq '.stages[0].status' "$yaml")" == stalled ]] || { echo "FAIL: drift after dispatch did not stall the stage" >&2; exit 1; }
[[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] || { echo "FAIL: drift after dispatch moved dev" >&2; exit 1; }
fixture
mkdir -p "$work/scripts"
echo 'echo missing-contract' >"$work/scripts/other-smoke.sh"
git -C "$work" add scripts/other-smoke.sh
git -C "$work" commit -qm 'preserve an invalid sibling contract'
bad="$(git -C "$work" rev-parse HEAD)"
git -C "$repo" branch "wip/$stage-attempt-2" "$bad"
WIP="$bad" BRANCH="wip/$stage-attempt-2" yq -i '.stages[0].wip_commit=strenv(WIP) | .stages[0].wip_branch=strenv(BRANCH)' "$yaml"
plan
refuse arm
[[ -f "$report" && "$(yq '.stages[0].status' "$yaml")" == verifier_failed ]] || { echo "FAIL: a refused candidate lost the report or changed the status" >&2; exit 1; }
fixture oracle
plan
refuse bash "$work/check.sh" valid
sed -i.bak 's/value=short/value=longer/' "$work/check.sh"
rm "$work/check.sh.bak"
bash "$work/check.sh" valid
refuse bash "$work/check.sh" invalid
old="$("$dir/check-contract-test-gate.sh" print "$repo/check.sh")"
new="$("$dir/check-contract-test-gate.sh" print "$work/check.sh")"
sed -i.bak "s/$old/$new/" "$card"
cp "$card" "$work/stage-cards/$stage.md"
git -C "$work" commit -qam 'correct fixture and its digest'
candidate="$(git -C "$work" rev-parse HEAD)"
jq --arg c "$candidate" '.route="oracle" | .candidate=$c' "$decision" >"$tmp/oracle"
refuse ctl reassess "$repo" "$stage" "$tmp/oracle"
jq '.requirement="valid accepted" | .valid_rejected_before="old check valid exited 1" |
 .valid_accepted_after="new check valid exited 0" | .invalid_rejected_after="new check invalid exited 1"' "$tmp/oracle" >"$decision"
cp "$card" "$tmp/right-card"
sed -i.bak 's/Show the result./Skip this requirement./' "$card"
refuse arm
cp "$tmp/right-card" "$card"
arm
[[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 1 ]] || { echo "FAIL: an oracle correction was not recorded as attempt 1" >&2; exit 1; }
archive="$(yq -r '.stages[0].reassessment.archive' "$yaml")"
echo tampered >>"$repo/$archive/evidence.md"
refuse guard_reassessment "$repo" "$yaml" "$stage" "$card" dispatch
[[ "$(yq '.stages[0].status' "$yaml")" == stalled ]] || { echo "FAIL: tampered evidence did not stall the stage" >&2; exit 1; }
fixture
plan
activity claim Successor
"$dir/requeue-stage.sh" --keep-budget "$repo" "$stage" >/dev/null
[[ ! -e "$claim" && "$(yq '.stages[0].status' "$yaml")" == pending ]] || { echo "FAIL: a requeue left the claim, or did not return the stage to pending" >&2; exit 1; }

for verdict in PASS FAIL; do
  fixture
  add_successor
  : >"$tmp/spawns"
  state_apply_json "$yaml" '.current_stage = $stage | .stages[0] |= (.status = "in_progress" | .verifier_pid = 99999999)' --arg stage "$stage"
  jq -n --arg id "$stage" --arg verdict "$verdict" '{stage_id:$id,overall:$verdict,criteria:[]}' >"$report"
  if [[ "$verdict" == PASS ]]; then
    echo overlap >"$repo/output"
    git -C "$repo" add output
    git -C "$repo" commit -qm 'overlapping operator change'
  fi
  before="$(shasum "$yaml" "$report" "$repo/state/budget.json")"
  consume_fleet_tick_request
  request_fleet_tick "$repo"
  [[ -d "$queue/pending" && "$(shasum "$yaml" "$report" "$repo/state/budget.json")" == "$before" ]] || { echo "FAIL: $verdict: the tick request is missing, or making it changed state" >&2; exit 1; }
  consume_fleet_tick_request
  _process_repo_locked "$repo" ""
  [[ ! -s "$tmp/spawns" && "$(yq -r '.stages[1].status' "$yaml")" == pending ]] || { echo "FAIL: $verdict: a successor started without its dependency landing" >&2; exit 1; }
  if [[ "$verdict" == PASS ]]; then
    [[ "$(yq -r '.stages[0].integration.state' "$yaml")" == awaiting ]] || { echo "FAIL: $verdict: a conflicted landing is not awaiting integration" >&2; exit 1; }
  else
    [[ "$(yq -r '.stages[0].status' "$yaml")" == verifier_failed ]] || { echo "FAIL: $verdict: a failed verdict did not end at verifier_failed" >&2; exit 1; }
  fi
done
printf 'PASS reassessment: repair ownership, after-unlock wake, refusal, dispatch, landing, dependency gates, caps and drift\n'
