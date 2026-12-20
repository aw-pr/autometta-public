#!/usr/bin/env bash
# Frozen contract for stage card 217. Follow-ups to the fix loop (card 201)
# and the referee (card 202), in two groups.
#
# Referee, collection and validation (cases r, p, q, f, d): a chat cannot
# start a referee on a stage whose loop is open; a referee that wrote no
# ruling is reported failed (exit 1) whatever else is wrong; a tighten that
# changes a line outside the frozen block is refused; the referee prompt
# spells every ruling key and points at no repo-relative schema; a chat's
# `fix` and `referee` read the quota before their gate; reassessment compares
# frozen blocks only in contract tests and names the revision a broken block
# came from; the no-envelope stop reason documents the verifier side.
#
# The tick's fire path (cases t): an opening FAIL with a classed criterion
# outside implementation reaches the referee from the tick, and a fire that
# drives an open loop still enforces the wall clock of a stacked dependant's
# worker.
#
# Every case builds its own throwaway subscriber: real git repositories, run
# worktrees, the real verbs and the tick's own fire function. A stub op-fetch
# on PATH stands in for every agent (a `claude` call is the referee, any
# other call the fixer); quota readings are fixture snapshots, and the real
# Codex and Claude binaries are replaced by stubs that fail.
#
# Usage: fix-loop-follow-ups-contract-smoke.sh [case]
#   case: one case name, or a prefix (r, p, q, f, d, t) to run every case
#         that starts with it.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
: >"$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do [[ -n "$p" ]] && kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  rm -rf "$scratch"
}
trap cleanup EXIT
only="${1:-}"
fail() { printf 'FAIL: 217-fix-loop-follow-ups: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/217-fix-loop-follow-ups.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_SILENCE_KILL_SECONDS=0
export AUTOMETTA_NOTIFY=0 HOME="$scratch/home" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 CODEX_SANDBOX_NETWORK_DISABLED=1
unset AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_CONTROLLER_MANDATE AI_QUOTA_NOW_EPOCH XDG_CONFIG_HOME XDG_STATE_HOME
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
export AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_REPAIR_SESSION=alice STUB_PIDS="$scratch/pids" REF_CAPTURE="$scratch/capture"
export AI_QUOTA_DIR="$scratch/quota" AUTOMETTA_CODEX_SESSIONS="$scratch/sessions"
export AUTOMETTA_CODEX_BIN="$scratch/bin/no-agent" AUTOMETTA_CLAUDE_BIN="$scratch/bin/no-agent"
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$HOME" "$TMPDIR" "$REF_CAPTURE" "$scratch/bin" "$AI_QUOTA_DIR" "$AUTOMETTA_CODEX_SESSIONS"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
printf '#!/usr/bin/env bash\nexit 2\n' >"$scratch/bin/no-agent"
chmod +x "$scratch/bin/no-agent"
# One stub for every agent. A call that runs `claude` is the referee of a
# Codex fixer: it records its argv, waits while the case holds it (STUB_HOLD),
# may append to a file (STUB_TAMPER) and copies the ruling the case prepared.
# Any other call is the fixer: its Nth start follows line N of the case's
# fixer plan (default `fixed`) and writes the fix envelope for its round.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$STUB_PIDS"
referee=false dir="" previous=""
for a in "$@"; do
  [[ "$a" == claude ]] && referee=true
  [[ "$previous" == "-C" ]] && dir="$a"
  previous="$a"
done
if [[ "$referee" == true ]]; then
  n="$(find "$REF_CAPTURE" -name 'argv-*' | wc -l | tr -d ' ')"
  printf '%s\n' "$@" >"$REF_CAPTURE/argv-$n"
  while [[ -n "${STUB_HOLD:-}" && ! -e "$STUB_HOLD" ]]; do sleep 0.1; done
  if [[ -n "${STUB_TAMPER:-}" ]]; then printf 'tampered\n' >>"$STUB_TAMPER"; fi
  if [[ -n "${RULING_SRC:-}" && -f "$RULING_SRC" ]]; then
    mkdir -p "$(dirname "$RULING_DST")"
    [[ ! -f "$(dirname "$RULING_SRC")/test-file" ]] || cp "$(dirname "$RULING_SRC")/test-file" "$(dirname "$RULING_DST")/test-file"
    cp "$RULING_SRC" "$RULING_DST"
  fi
  printf 'Total tokens: 2000\n'
  exit 0
fi
n=$(( $(cat "$FIX_CASE_DIR/fixer-calls" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$FIX_CASE_DIR/fixer-calls"
round=$(( ${FIX_ROUND_BASE:-0} + n ))
sleep 1
printf 'fix round %s\n' "$round" >>"$dir/output"
printf 'tokens used\n2,000\n'
jq -n --arg id "$FIX_STAGE" --argjson r "$round" --arg w "$FIX_WORKER" --arg c "$(git -C "$dir" rev-parse HEAD)" \
  '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"fixed",criteria:([1,2] | map(tostring) | map({criterion:.,
    red:{command:"cat output",observed:"wrong"},defect_class:"stale output",swept:[],sweep_note:"one member",
    green:{command:"cat output",observed:"right"}}))}' >"$FIX_REPO/state/fixers/$FIX_STAGE.json"
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
network_preflight_ok() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
ctl() { "$root/bin/autometta" phat-controller "$@"; }
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
astra='GPT-6.2 Astra <gpt-6-2-astra@local>'
fable='Claude Fable 5.2 <claude-fable-5-2@local>'
opus='Claude Opus 5.5 <claude-opus-5-5@local>'
marker=AUTOMETTA-CONTRACT-
field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
set_field() { STAGE="$stage" yq -i "(.stages[] | select(.id == strenv(STAGE))) |= ($1)" "$yaml"; }
row_without() { yq -o=json -I=0 ".stages[] | select(.id == \"$stage\") | with_entries(select(.key | test(\"$1\") | not))" "$yaml"; }
gates() { jq -c '[.token_cap_total, .clock_tick_cap, .wall_clock_cap_seconds, .consecutive_failure_cap, .consecutive_failures, .halted]' "$repo/state/budget.json"; }
readings() {
  local codex="$1" claude="$2" now reset
  now="$(date -u +%FT%TZ)"
  reset="$(date -u -v+3d +%FT%TZ 2>/dev/null || date -u -d '+3 days' +%FT%TZ)"
  jq -n --arg n "$now" --arg r "$reset" --argjson u "$codex" \
    '{fetched_at:$n,source:"fixture",windows:[{key:"weekly",label:"Weekly",utilization:$u,resets_at:$r}]}' >"$AI_QUOTA_DIR/codex.json"
  jq -n --arg n "$now" --arg r "$reset" --argjson u "$claude" \
    '{fetched_at:$n,source:"fixture",windows:[{key:"5-hour",label:"5-hour",utilization:$u,resets_at:$r},{key:"weekly",label:"Weekly",utilization:$u,resets_at:$r}]}' >"$AI_QUOTA_DIR/claude.json"
}

# Group 1. A subscriber whose stage failed verification: the preserved commit
# on a wip branch, the run worktree standing on it, a FAIL verdict classed
# oracle and a budget. No repair claim is held and no fixer or referee has
# run. EXTRA_PRESERVED names a function that adds files to the preserved
# commit.
ref_fixture() {
  local worker="${1:-$sol}" extra="${2:-}"
  stage=99-ruled
  worker_id="$worker"
  repo="$scratch/$case_name/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  verdict="$repo/state/verifiers/$stage.json"
  src="$scratch/$case_name/src"
  out="$scratch/$case_name/verb.out"
  form="$scratch/$case_name/form.json"
  mkdir -p "$repo" "$src"
  export FIX_CASE_DIR="$scratch/$case_name" FIX_REPO="$repo" FIX_STAGE="$stage" FIX_WORKER="$worker"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/fixers" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  old_digest="$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")"
  printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** %s\n- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n%s\n## Objective\n\nThe output shows the result.\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
    "$worker" "$opus" "$extra" "$old_digest" >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  git -C "$work" add output
  if [[ -n "${EXTRA_PRESERVED:-}" ]]; then "$EXTRA_PRESERVED"; fi
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" branch "wip/$stage-attempt-1" "$wip"
  jq -n --arg id "$stage" --arg base "$base" --arg wip "$wip" --arg w "$worker" --arg v "$opus" \
    '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261201-120000",worker:$w,
    verifier:$v,status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
    wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"output reads impl",
    failure_class:"oracle",defect_class:"exact match on a prefix",breaks:"criterion 1"}]}' >"$verdict"
  verdict_sha="$(shasum -a 256 <"$verdict" | awk '{print $1}')"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  readings 10 10
  gates_before="$(gates)"
  cp "$card" "$scratch/$case_name/card.before"
  export RULING_DST="$repo/state/uat/$stage/referee/1/ruling.json"
  unset RULING_SRC STUB_TAMPER STUB_HOLD
}
captures() { find "$REF_CAPTURE" -name 'argv-*' | wc -l | tr -d ' '; }
result() { grep '^{' "$out" | tail -n 1; }
referee() {
  local status=0
  set +e
  ( main referee "$repo" "$stage" "$@" ) >"$out" 2>"$out.err"
  status=$?
  set -e
  return "$status"
}
wait_referee() {
  local p i
  p="$(field '.referee_pid // ""')"
  [[ "$p" =~ ^[0-9]+$ ]] || die "no referee_pid recorded after dispatch: $(tail -n 1 "$out.err")"
  for i in $(seq 1 75); do kill -0 "$p" 2>/dev/null || return 0; sleep 0.2; done
  die "the stub referee did not exit"
}
ruling() {
  local kind="$1" extra="${2:-}"
  [[ -n "$extra" ]] || extra='{}'
  jq -n --arg id "$stage" --arg who "$fable" --arg c "$wip" --arg v "$verdict_sha" --arg k "$kind" --argjson x "$extra" \
    '{stage_id:$id,round:1,referee_identity:$who,candidate:$c,verdict_sha256:$v,kind:$k,criteria:["1"],reason:("REASON-"+$k)} + $x' >"$src/ruling.json"
  export RULING_SRC="$src/ruling.json"
}
tighten_proofs='{"evidence":"EVIDENCE-text","test_file":"test-file","proofs":{"requirement":"criterion 1 asks that the output show the result and nothing else","invalid_accepted_before":"printf implementation\\nstray\\n >output: old test exit 0","invalid_rejected_after":"same output: new test exit 1","valid_accepted_after":"printf implementation\\n >output: new test exit 0"}}'
rule() {
  local rc=0
  referee "${1:-class}" || rc=$?
  [[ "$rc" == 0 ]] || die "referee dispatch exited $rc on an eligible stage: $(tail -n 1 "$out.err")"
  [[ -z "${STUB_HOLD:-}" ]] || touch "$STUB_HOLD"
  wait_referee
  rc=0
  referee || rc=$?
  collected_rc="$rc"
}
unmoved() {
  local label="$1"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] || die "$label: the run worktree is not on the preserved commit"
  cmp -s "$work/check.sh" "$repo/check.sh" && [[ "$(git -C "$repo" show dev:check.sh)" == "$(git -C "$repo" show "$base:check.sh")" ]] || die "$label: the frozen test changed"
  [[ "$(field .status)" == verifier_failed ]] || die "$label: the stage left verifier_failed"
}
claim_fixing() {
  ctl recovery-plan "$repo" "$stage" >"$form"
  ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
  ctl repair-activity "$repo" "$stage" fixing "$form" >/dev/null
}
# A chat's own repair: one child commit of the preserved commit made by
# CHANGE (a function run in the worktree), Recovery attempt 2 on the card, and
# a repair decision that reassess is asked to arm.
chat_repair() {
  local change="$1" rc=0
  ctl recovery-plan "$repo" "$stage" >"$form"
  ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
  "$change"
  git -C "$work" commit -qam 'chat repair'
  sed -i.bak 's/^- \*\*Recovery attempt:\*\* 1$/- **Recovery attempt:** 2/' "$card"; rm -f "$card.bak"
  echo evidence >"$repo/state/uat/$stage/index.md"
  candidate="$(git -C "$work" rev-parse HEAD)"
  jq --arg c "$candidate" --arg e "state/uat/$stage/index.md" '.route="repair" | .candidate=$c | .diagnosis="chat repair" | .evidence=$e' \
    "$form" >"$scratch/$case_name/decision.json"
  ctl reassess "$repo" "$stage" "$scratch/$case_name/decision.json" >"$out" 2>&1 || rc=$?
  reassess_rc="$rc"
}
open_loop='{"state":"open","opened_at":"2026-12-01T00:00:00Z","rounds_limit":10,"allowance_tokens":3000000,"cost_offset":0,"spend_tokens":0,"reason":null,"failure_streaks":{"1":1}}'

case_r_chat_open() {
  ref_fixture
  set_field ".fix_loop = $open_loop"
  local rc=0 before; before="$(row_without '^$')"
  referee chat || rc=$?
  [[ "$rc" == 3 ]] || die "(r-chat-open) a chat referee on a stage whose loop is open exited $rc, not 3"
  [[ "$(result | jq -r .status)" == refused ]] || die "(r-chat-open) the printed status is not refused: $(result)"
  [[ "$(captures)" == 0 && "$(row_without '^$')" == "$before" && ! -e "$repo/state/uat/$stage/referee/1" ]] \
    || die "(r-chat-open) a referee was started or the stage changed"
}
case_r_chat_closed() {
  ref_fixture
  set_field ".fix_loop = ($open_loop | .state = \"closed\" | .reason = \"class\")"
  local rc=0
  referee chat || rc=$?
  [[ "$rc" == 0 && "$(result | jq -r .status)" == dispatched ]] || die "(r-chat-closed) a chat referee after the loop closed was not dispatched (exit $rc): $(tail -n 1 "$out.err")"
  wait_referee
}
case_r_missing_first() {
  ref_fixture
  export STUB_HOLD="$scratch/$case_name/release" STUB_TAMPER="$work/output"
  rule
  [[ "$collected_rc" == 1 ]] || die "(r-missing-first) a referee with no ruling that also touched the worktree collected with exit $collected_rc, not 1: $(result)"
  [[ "$(result | jq -r .status)" == failed ]] || die "(r-missing-first) the printed status is not failed: $(result)"
  [[ "$(field '.referee_pid // "null"')" == null && "$(field .status)" == verifier_failed ]] || die "(r-missing-first) referee_pid left set or status changed"
  jq -se 'any(.[]; .role == "referee")' "$repo/state/cost-log.jsonl" >/dev/null 2>&1 || die "(r-missing-first) the referee's spend was not accounted"
}
case_r_tighten_outside() {
  ref_fixture
  printf 'exit 0\n# %sBEGIN card=stage-cards/%s.md\n%s\n%s\n# %sEND\n' "$marker" "$stage" \
    '[[ "$(head -n 1 output)" == implementation ]]' '[[ "$(wc -l <output)" -eq 1 ]]' "$marker" >"$src/test-file"
  ruling tighten "$tighten_proofs"; rule
  [[ "$collected_rc" == 3 && "$(result | jq -r .status)" == refused ]] || die "(r-tighten-outside) a tighten that adds a line outside the frozen block was not refused (exit $collected_rc): $(result)"
  unmoved "(r-tighten-outside)"
  cmp -s "$card" "$scratch/$case_name/card.before" || die "(r-tighten-outside) the card changed"
  [[ ! -s "$repo/state/referee-flags.jsonl" ]] || die "(r-tighten-outside) a flag was written for a refused ruling"
}

case_p_ruling_keys() {
  python3 - "$root/schemas/referee-ruling.json" "$root/templates/referee-prompt.md" <<'PY' 2>"$scratch/$case_name/p.err" || die "(p-ruling-keys) $(tail -n 1 "$scratch/$case_name/p.err")"
import json, re, sys
schema, template = json.load(open(sys.argv[1])), open(sys.argv[2]).read()
keys = set()
def walk(node):
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "properties" and isinstance(value, dict):
                keys.update(value)
            walk(value)
    elif isinstance(node, list):
        for item in node:
            walk(item)
walk(schema)
missing = sorted(k for k in keys if not re.search(r"(?<![A-Za-z0-9_])" + re.escape(k) + r"(?![A-Za-z0-9_])", template))
if missing:
    sys.exit("the referee prompt does not spell these ruling keys: " + ", ".join(missing))
if "schemas/referee-ruling.json" in template:
    sys.exit("the referee prompt still sends the referee to the repo-relative schema path")
PY
}

case_q_fix_quota() {
  ref_fixture "$astra"; claim_fixing; readings 10 10
  local rc=0
  ( main fix "$repo" "$stage" ) >"$out" 2>&1 || rc=$?
  [[ "$rc" == 0 ]] || die "(q-fix-quota) a chat's fix was refused with known readings under every limit: $(grep -i quota "$out" | tail -n 1)"
  [[ "$(field '.fixer_pid // "null"')" =~ ^[0-9]+$ ]] || die "(q-fix-quota) no fixer was started"
}
case_q_fix_quota_full() {
  ref_fixture "$astra"; claim_fixing; readings 100 10
  local rc=0
  ( main fix "$repo" "$stage" ) >"$out" 2>&1 || rc=$?
  [[ "$rc" == 3 && "$(field '.fixer_pid // "null"')" == null ]] || die "(q-fix-quota-full) a chat's fix past the Codex weekly window was not refused (exit $rc)"
  grep -Eiq 'weekly.*(exhausted|ceiling|100%)' "$out" || die "(q-fix-quota-full) the refusal is for a missing reading, not the spent window: $(grep -i unavailable "$out" | tail -n 1)"
}
case_q_referee_quota() {
  ref_fixture; readings 10 10
  local rc=0
  referee chat || rc=$?
  [[ "$rc" == 0 && "$(result | jq -r .status)" == dispatched ]] || die "(q-referee-quota) a chat's referee was refused with known readings under every limit (exit $rc): $(tail -n 1 "$out.err")"
  wait_referee
}

case_q_referee_full() {
  ref_fixture "$opus"; readings 100 10
  local rc=0
  referee chat || rc=$?
  [[ "$rc" == 3 && "$(result | jq -r .status)" == refused && "$(field '.referee_pid // "null"')" == null ]] ||
    die "(q-referee-full) referee not held at the Codex weekly limit"
  grep -Eiq 'weekly.*(exhausted|ceiling|100%)' "$out.err" ||
    die "(q-referee-full) refusal did not use the fresh weekly reading: $(tail -1 "$out.err")"
}

marker_tool() {
  printf 'import re\nPATTERN = re.compile(r"# %sBEGIN card=(\\S+)")\n' "$marker" >"$work/tool.py"
  git -C "$work" add tool.py
}
guarded_test() {
  mkdir -p "$work/scripts"
  printf '#!/usr/bin/env bash\n# %sBEGIN card=stage-cards/%s.md\n[[ -s output ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$work/scripts/guard-smoke.sh"
  git -C "$work" add scripts/guard-smoke.sh
}
drop_marker_tool() { git -C "$work" rm -q tool.py; echo 'repaired' >>"$work/output"; }
edit_guarded_block() { sed -i.bak 's/\[\[ -s output \]\]/true/' "$work/scripts/guard-smoke.sh"; rm -f "$work/scripts/guard-smoke.sh.bak"; }
cut_guarded_end() { sed -i.bak '$d' "$work/scripts/guard-smoke.sh"; rm -f "$work/scripts/guard-smoke.sh.bak"; }
case_f_marker_literal() {
  EXTRA_PRESERVED=marker_tool ref_fixture
  chat_repair drop_marker_tool
  [[ "$reassess_rc" == 0 ]] || die "(f-marker-literal) a repair was refused for a marker literal outside any contract test: $(tail -n 1 "$out")"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$candidate" ]] || die "(f-marker-literal) reassess did not arm the repair"
}
case_f_test_guarded() {
  EXTRA_PRESERVED=guarded_test ref_fixture
  chat_repair edit_guarded_block
  [[ "$reassess_rc" != 0 ]] || die "(f-test-guarded) a repair that edits a contract test's frozen block was armed"
  grep -qF 'scripts/guard-smoke.sh' "$out" || die "(f-test-guarded) the refusal does not name the test: $(tail -n 1 "$out")"
  [[ "$(field .status)" == verifier_failed ]] || die "(f-test-guarded) the stage left verifier_failed"
}
declared_sibling() {
  mkdir -p "$work/checks"
  printf '# %sBEGIN card=stage-cards/98-sibling.md\n# reviewed assertion\ntrue\n# %sEND\n' "$marker" "$marker" > "$work/checks/sibling.sh"
  local digest
  digest="$("$root/scripts/check-contract-test-gate.sh" print "$work/checks/sibling.sh")"
  printf '# Stage card 98: sibling\n\n## Contract test\n\n- **Test file:** `checks/sibling.sh`\n- **Assertions digest:** `%s`\n' "$digest" > "$work/stage-cards/98-sibling.md"
  git -C "$work" add checks/sibling.sh stage-cards/98-sibling.md
}
sibling_comment_change() {
  sed -i.bak 's/reviewed assertion/revised comment/' "$work/checks/sibling.sh"
  rm "$work/checks/sibling.sh.bak"
}
case_f_sibling_declared() {
  EXTRA_PRESERVED=declared_sibling ref_fixture
  chat_repair sibling_comment_change
  [[ "$reassess_rc" != 0 && "$(field .status)" == verifier_failed ]] || die "(f-sibling-declared) a sibling's frozen comments changed"
  grep -qF 'checks/sibling.sh' "$out" || die "(f-sibling-declared) the diagnostic omits the declared file"
}
case_f_names_revision() {
  EXTRA_PRESERVED=guarded_test ref_fixture
  chat_repair cut_guarded_end
  [[ "$reassess_rc" != 0 ]] || die "(f-names-revision) a repair that leaves a contract test's frozen block unterminated was armed"
  grep -F 'scripts/guard-smoke.sh' "$out" | grep -qF "${candidate:0:7}" \
    || die "(f-names-revision) the refusal does not name the test and the revision that broke it: $(tail -n 1 "$out")"
}

case_d_no_envelope_doc() {
  python3 - "$root/docs/tick-loop.md" <<'PY' || die "(d-no-envelope-doc) docs/tick-loop.md does not say which verifier-side stops close a loop as no-envelope"
import re, sys
text = open(sys.argv[1]).read()
match = re.search(r"^\d+\. `no-envelope`(.*?)(?=^\d+\. `|^\S|\Z)", text, re.M | re.S)
if not match:
    sys.exit(1)
item = " ".join(match.group(1).split()).lower()
needed = [("silen",), ("wall clock", "wall-clock"), ("attempt cap",)]
sys.exit(0 if all(any(word in item for word in group) for group in needed) else 1)
PY
}

# Group 2. A subscriber whose stage has just been verified through the tick's
# own fire function, as card 201's frozen test builds it, with the gates the
# loop does not decide stood in for.
loop_stubs() {
  quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
  budget_gate_dispatch() { return 0; }
  budget_ensure_window() { return 0; }
  budget_check_caps() { return 0; }
  commit_state_branch() { return 0; }
  quota_write_repo_state() { return 0; }
  spawn_verifier_for_stage() {
    local n code
    n=$(( $(cat "$case_dir/verifier-calls") + 1 ))
    echo "$n" >"$case_dir/verifier-calls"
    code="$(sed -n "${n}p" "$case_dir/verdicts")"
    write_verdict "${code:-P}"
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$stage"
  }
}
# A verdict code is `P` or failed criteria such as `I1 O2`: I implementation,
# O oracle, E environment, C card, U no class at all.
write_verdict() {
  jq -n --arg id "$stage" --arg code "$1" --arg ran "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    def crit($n): ($code | split(" ")) as $t
      | ([$t[] | select(length > 1 and .[1:] == ($n | tostring))] | .[0]) as $f
      | {id:$n, name:("criterion " + ($n | tostring)), verdict:(if $f then "FAIL" else "PASS" end),
         evidence:(if $f then "fixture finding " + $f else "fixture pass" end)}
        + (if $f == null or $f[0:1] == "U" then {} else
            {failure_class:({"I":"implementation","O":"oracle","E":"environment","C":"card"}[$f[0:1]]),
             defect_class:"fixture defect", breaks:("criterion " + ($n | tostring))} end);
    {stage_id:$id, verifier_identity:"Claude Opus 5.5 <claude-opus-5-5@local>", verifier_invocation:"fixture",
     ran_at:$ran, criteria:[crit(1), crit(2)], additional_findings:"", overall:(if $code == "P" then "PASS" else "FAIL" end)}' \
    >"$repo/state/verifiers/$stage.json"
}
loop_fixture() {
  loop_stubs
  stage=99-fixer
  worker_id="$astra"
  case_dir="$scratch/$case_name"
  repo="$case_dir/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  ledger="$repo/state/uat/$stage/attempts.jsonl"
  export FIX_CASE_DIR="$case_dir" FIX_REPO="$repo" FIX_STAGE="$stage" FIX_WORKER="$worker_id" FIX_ROUND_BASE=0
  export AUTOMETTA_ESCALATIONS="$case_dir/escalations"
  mkdir -p "$repo" "$AUTOMETTA_ESCALATIONS"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/fixers" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  {
    printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n' "$worker_id"
    printf -- '- **Verifier:** %s\n- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n' "$opus"
    printf -- '- **Dispatch:** serial\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n2. Show it twice.\n\n'
    printf '## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n' "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")"
    printf '## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n- **Spend basis:** 1M cache-inclusive tokens for one worker and verifier attempt\n'
  } >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  jq -n --arg id "$stage" --arg base "$base" --arg w "$worker_id" --arg v "$opus" \
    '{version:1,current_stage:$id,stages:[{id:$id,run_id:"run-20261201-120000",worker:$w,
    verifier:$v,status:"in_progress",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-12-01T12:00:00Z",verifier_started_at:"2026-12-01T12:10:00Z",verifier_attempts:1,
    verifier_pid:99999999,verifier_artefact:("state/verifiers/" + $id + ".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  write_verdict "$(head -n 1 "$case_dir/verdicts")"
  echo 1 >"$case_dir/verifier-calls"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:2000000000,tokens_spent:0,
    clock_tick_cap:1000,clock_ticks_used:0,wall_clock_cap_seconds:600000,wall_clock_elapsed_seconds:0,
    consecutive_failures:0,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
}
verdicts() { mkdir -p "$scratch/$case_name"; printf '%s\n' "$@" >"$scratch/$case_name/verdicts"; }
failures() { jq -r '.consecutive_failures' "$repo/state/budget.json"; }
escalations() { find "$AUTOMETTA_ESCALATIONS/pending" -type f -name "*-repo-$stage-*" 2>/dev/null | wc -l | tr -d ' '; }
events() { [[ -f "$ledger" ]] || return 0; jq -cR 'fromjson? | select(type == "object")' "$ledger"; }
count_event() { events | jq -s --arg e "$1" '[.[] | select(.event == $e)] | length'; }
loop_phase() {
  events | jq -rs '[.[] | .event] as $e
    | if ($e | index("fix_loop_closed")) != null then "closed" elif ($e | index("fix_loop_opened")) != null then "open" else "none" end'
}
closed_reason() { events | jq -rs '[.[] | select(.event == "fix_loop_closed")] | if length == 0 then "none" else .[-1].reason end'; }
fire() {
  local p rc=0
  set +e
  ( set -e; _process_repo_locked "$repo" "" ) >>"$case_dir/tick.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc with errexit live: $(tail -n 1 "$case_dir/tick.log")"
  escalations_scan "$repo" >>"$case_dir/tick.log" 2>&1 || true
  for p in "$(field '.fixer_pid // ""')" "$(field '.referee_pid // ""')"; do
    if [[ -n "$p" && "$p" != null ]]; then
      for _ in $(seq 1 150); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    fi
  done
  printf '%s\t%s\t%s\t%s\n' "$(failures)" "$(escalations)" "$(loop_phase)" "$(field .status)" >>"$case_dir/trace"
}
drive() {
  local i
  for ((i = 1; i <= $1; i++)); do
    fire
    [[ "$(loop_phase)" == closed || "$(field .status)" == completed ]] && break
  done
  fire; fire
}
trace_fail() { die "$1 (trace: $(tr '\t\n' ' ;' <"$case_dir/trace"))"; }

case_t_opening_class() {
  verdicts 'I1 O2' P; loop_fixture
  fire
  events | jq -se 'any(.[]; .event == "referee_dispatched" and .trigger == "class")' >/dev/null 2>&1 \
    || trace_fail "(t-opening-class) the first fire did not send an opening FAIL with an oracle criterion to the referee"
  [[ "$(loop_phase)" == open && "$(failures)" == 0 && "$(escalations)" == 0 ]] \
    || trace_fail "(t-opening-class) while the referee runs the loop is not open, or a failure or an escalation was recorded"
  drive 6
  [[ "$(closed_reason)" == class && "$(count_event fix_loop_closed)" == 1 ]] || trace_fail "(t-opening-class) the loop did not close once with reason class after a referee that wrote no ruling"
  [[ "$(failures)" == 1 && "$(escalations)" == 1 ]] || trace_fail "(t-opening-class) the stop did not count once and escalate once"
  [[ "$(count_event fixer_round)" == 0 && "$(cat "$case_dir/fixer-calls" 2>/dev/null || echo 0)" == 0 ]] || die "(t-opening-class) a fixer was started"
  [[ "$(field .status)" == verifier_failed ]] || die "(t-opening-class) the stage is $(field .status), not verifier_failed"
}
case_t_opening_refused() {
  verdicts C1 P; loop_fixture
  quota_gate_role_dispatch() { touch "$case_dir/gate-seen"; return 1; }
  drive 3
  [[ -f "$case_dir/gate-seen" ]] || die "(t-opening-refused) opening class FAIL never reached referee admission"
  [[ "$(field '.fix_loop // "absent"')" == absent && "$(loop_phase)" == none &&
     "$(count_event referee_dispatched)" == 0 && "$(field .status)" == verifier_failed &&
     "$(failures)" == 1 && "$(escalations)" == 1 ]] || trace_fail "(t-opening-refused) referee refusal changed ordinary failure handling"
}
case_t_opening_reverify() {
  # The ruling cites only the environmental finding. The other failed
  # criterion keeps the complete verdict eligible for automatic reverify.
  verdicts 'E1 I2' P; loop_fixture; fire
  [[ "$(loop_phase)" == open && "$(captures)" == 1 ]] || trace_fail "(t-opening-reverify) no referee for opening mixed FAIL"
  local candidate
  candidate="$(field .referee_candidate)"
  jq -n --arg id "$stage" --arg who "$(field .referee_identity)" --arg c "$candidate" \
    --arg digest "$(field .referee_verdict_sha256)" \
    '{stage_id:$id,round:1,referee_identity:$who,candidate:$c,verdict_sha256:$digest,kind:"reverify",
      criteria:["1"],reason:"fixture evidence",evidence:"cat output shows implementation"}' >"$repo/state/uat/$stage/referee/1/ruling.json"
  drive 8
  [[ "$(cat "$case_dir/verifier-calls")" == 2 && "$(field .status)" == completed && "$(closed_reason)" == passed && "$(failures)" == 0 && "$(escalations)" == 0 ]] ||
    trace_fail "(t-opening-reverify) expected one fresh verifier and a landing for the mixed FAIL"
  jq -e --arg c "$candidate" '.candidate == $c and .route == "evidence"' "$repo/state/uat/$stage/referee/1/decision.json" >/dev/null
}
case_t_opening_unclassified() {
  verdicts U1 P; loop_fixture; drive 4
  [[ "$(count_event fix_loop_opened)" == 0 && "$(count_event referee_dispatched)" == 0 ]] || die "(t-opening-unclassified) an unclassified FAIL opened a loop or reached the referee"
  [[ "$(field .status)" == verifier_failed ]] || die "(t-opening-unclassified) the stage is $(field .status), not verifier_failed"
  awk -F'\t' '$1 != 1 || $2 != 1 { bad = 1 } END { exit bad }' "$case_dir/trace" || trace_fail "(t-opening-unclassified) the FAIL did not count once and escalate once"
}

# A stacked dependant of the loop's head, on its snapshot, whose worker is a
# live process started at STARTED.
dependant() {
  local started="$1" tree
  dep=97-dependant
  printf '# Stage card 97: dependant\n\n## Metadata\n\n- **Worker:** %s\n- **Verifier:** %s\n- **Depends on:** %s\n- **Dispatch:** stacked\n\n## Deliverables\n\n1. `other`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
    "$worker_id" "$opus" "$stage" >"$repo/stage-cards/$dep.md"
  sleep 600 >/dev/null 2>&1 & dep_pid=$!
  printf '%s\n' "$dep_pid" >>"$scratch/pids"
  tree="$(git -C "$repo" rev-parse "$base^{tree}")"
  state_apply_json "$yaml" '.stages += [{id:$t,run_id:"run-20261201-120000",worker:$w,verifier:$v,status:"in_progress",
    base_branch:"dev",dispatch:"stacked",depends_on:[$h],dispatch_base_tip:$cut,
    stacked:{head:$h,cut_commit:$cut,cut_tree:$tree},started_at:$started,worker_pid:$pid}]' \
    --arg t "$dep" --arg w "$worker_id" --arg v "$opus" --arg h "$stage" --arg cut "$base" --arg tree "$tree" \
    --arg started "$started" --argjson pid "$dep_pid"
}
dep_field() { yq -r ".stages[] | select(.id == \"$dep\") | $1" "$yaml"; }
loop_with_dependant() {
  verdicts I1 P; loop_fixture
  fire
  [[ "$(loop_phase)" == open && "$(field .status)" == verifier_failed ]] || trace_fail "$1: the fixture's loop did not open on its first fire"
  dependant "$2"
  fire
}
case_t_dependant_wallclock() {
  loop_with_dependant "(t-dependant-wallclock)" 2026-01-01T00:00:00Z
  ! kill -0 "$dep_pid" 2>/dev/null || die "(t-dependant-wallclock) a fire that drove the loop left a dependant's worker running far past its wall clock"
  [[ "$(dep_field .status)" == stalled ]] || die "(t-dependant-wallclock) the dependant is $(dep_field .status), not stalled"
}
case_t_dependant_silent() {
  verdicts I1 P; loop_fixture; fire
  dependant "$(date -u +%FT%TZ)"
  local log="$repo/state/logs/$dep-worker.log"
  mkdir -p "$repo/state/active-agents"; touch -t 202001010000 "$log"
  jq -n --arg log "$log" '{log_streams:true,log_path:$log}' >"$repo/state/active-agents/$dep_pid.json"
  system_wake_epoch() { echo 0; }
  export AUTOMETTA_SILENCE_KILL_SECONDS=5
  fire
  ! kill -0 "$dep_pid" 2>/dev/null && [[ "$(dep_field .status)" == stalled ]] ||
    die "(t-dependant-silent) silent streaming dependant still active inside its wall clock"
}
case_t_dependant_within() {
  loop_with_dependant "(t-dependant-within)" "$(date -u +%FT%TZ)"
  kill -0 "$dep_pid" 2>/dev/null || die "(t-dependant-within) a dependant's worker inside its wall clock was ended"
  [[ "$(dep_field .status)" == in_progress ]] || die "(t-dependant-within) the dependant is $(dep_field .status), not in_progress"
}

run_case() { [[ -z "$only" || "$1" == "$only" || "${1%%-*}" == "$only" ]]; }
all_cases=(r-chat-open r-chat-closed r-missing-first r-tighten-outside p-ruling-keys q-fix-quota q-fix-quota-full q-referee-quota q-referee-full
  f-marker-literal f-test-guarded f-sibling-declared f-names-revision d-no-envelope-doc t-opening-class t-opening-unclassified
  t-opening-reverify t-opening-refused t-dependant-wallclock t-dependant-silent t-dependant-within)
reasons=()
ran=0
for name in "${all_cases[@]}"; do
  run_case "$name" || continue
  rm -rf "$REF_CAPTURE"; mkdir -p "$REF_CAPTURE" "$scratch/$name"
  rm -f "$AI_QUOTA_DIR"/*.json
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
(( ran > 0 )) || fail "no such case: $only"
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 217-fix-loop-follow-ups: the referee, collection and fire-path follow-ups hold (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s cases): 217-fix-loop-follow-ups\n' "$ran"
fi
