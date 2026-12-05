#!/usr/bin/env bash
# Frozen contract for stage card 218. Follow-ups to the fixer role (cards 200,
# 200a and 207): a fixer round that has already been reassessed cannot carry a
# chat's own repair past the implementation attempt cap, and a fixer decision
# never arms a candidate the fixer did not author; a fixer that wrote no
# envelope is reported as failed (exit 1) whatever else is wrong; a card
# commit refused by a hook leaves the primary index as fix-collect found it;
# the attempt ledger's fixer_round line carries no candidate for a dispute or
# a blocked round, and its summary reports a malformed cost row instead of
# failing; card-lint names a Fixer as the Fixer and flags an optional
# Metadata line left as its template placeholder; and a fixer's spawn logs
# itself as a fixer.
#
# Every case builds its own throwaway subscriber: real git repositories, run
# worktrees, the real verbs and the tick's own fire function. Only the agents
# (a stub op-fetch on PATH), the quota gate inside `fix` and the network
# preflight are stood in for.
#
# Usage: fixer-role-follow-ups-contract-smoke.sh [case]
#   case: one case name, or a prefix (s, c, a, l, w) to run every case that
#         starts with it.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
cleanup() {
  local p
  if [[ -f "$scratch/pids" ]]; then
    while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$scratch/pids"
  fi
  rm -rf "$scratch"
}
trap cleanup EXIT
only="${1:-}"
fail() { printf 'FAIL: 218-fixer-role-follow-ups: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/218-fixer-role-follow-ups.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 CODEX_SANDBOX_NETWORK_DISABLED=1
unset AUTOMETTA_QUOTA_TICK_JSON AUTOMETTA_CONTROLLER_MANDATE AI_QUOTA_NOW_EPOCH XDG_CONFIG_HOME XDG_STATE_HOME
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_REPAIR_SESSION=alice FIXER_CAPTURE_DIR="$scratch/capture"
export AI_QUOTA_DIR="$scratch/quota" AUTOMETTA_CODEX_SESSIONS="$scratch/sessions"
export AUTOMETTA_CODEX_BIN="$scratch/bin/no-agent" AUTOMETTA_CLAUDE_BIN="$scratch/bin/no-agent"
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$AUTOMETTA_ESCALATIONS" "$HOME" "$TMPDIR" "$FIXER_CAPTURE_DIR" "$scratch/bin" \
  "$AI_QUOTA_DIR" "$AUTOMETTA_CODEX_SESSIONS"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
printf '#!/usr/bin/env bash\nexit 2\n' >"$scratch/bin/no-agent"
chmod +x "$scratch/bin/no-agent"
# The stub fixer edits the deliverable in the directory it is given and
# writes a fixed envelope for the round the test names.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$FIXER_CAPTURE_DIR/../pids"
dir="" previous=""
for a in "$@"; do [[ "$previous" == "-C" ]] && dir="$a"; previous="$a"; done
sleep 1
printf 'fix round %s\n' "$FIX_ROUND" >>"$dir/output"
printf 'tokens used\n2,000\n'
jq -n --arg id "$FIX_STAGE" --argjson r "$FIX_ROUND" --arg w "$FIX_WORKER" --arg c "$(git -C "$dir" rev-parse HEAD)" \
  '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"fixed",criteria:[{criterion:"1",
    red:{command:"cat output",observed:"wrong"},defect_class:"stale output",swept:[],sweep_note:"one member",
    green:{command:"cat output",observed:"right"}}]}' >"$FIX_REPO/state/fixers/$FIX_STAGE.json"
STUB
chmod +x "$scratch/bin/op-fetch"
export PATH="$scratch/bin:$PATH"
# shellcheck source=./phat-controller.sh
source "$root/scripts/phat-controller.sh"
set -euo pipefail
IFS=$'\n\t'
quota_gate_role_dispatch() { return 0; }
network_preflight_ok() { return 0; }

die() { printf '%s\n' "$1" >&2; exit 1; }
ctl() { "$root/bin/autometta" phat-controller "$@"; }
stage=99-fixer
worker_id='GPT-6.2 Astra <gpt-6-2-astra@local>'
marker=AUTOMETTA-CONTRACT-

# A subscriber whose stage failed verification, with the preserved commit on a
# wip branch, the run worktree standing on it, a FAIL verdict, a budget and
# the caller's repair claim in phase fixing.
fixture() {
  local attempt="${1:-1}" limit="${2:-10}"
  repo="$scratch/$case_name/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  form="$scratch/$case_name/form.json"
  out="$scratch/$case_name/collect.out"
  ledger="$repo/state/uat/$stage/attempts.jsonl"
  round_dir="$repo/state/uat/$stage/fix/1"
  mkdir -p "$repo"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/fixers" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** %s\n- **Recovery attempts:** %s\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
    "$worker_id" "$attempt" "$limit" "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")" >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  git -C "$work" add output
  git -C "$work" commit -qm preserved
  wip="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" branch "wip/$stage-attempt-1" "$wip"
  jq -n --arg id "$stage" --arg base "$base" --arg wip "$wip" --arg w "$worker_id" \
    '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261201-120000",worker:$w,
    verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
    wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"output is wrong",failure_class:"implementation"}]}' \
    >"$repo/state/verifiers/$stage.json"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  claim_fixing
}
claim_fixing() {
  ctl recovery-plan "$repo" "$stage" >"$form"
  ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
  ctl repair-activity "$repo" "$stage" fixing "$form" >/dev/null
}
# The state `fix` leaves for round 1 once its fixer has exited.
fixer_ran() {
  local status="${1:-fixed}" dead
  true & dead=$!; wait "$dead" || true
  set_field ".fixer_pid = $dead | .fixer_round = 1 | .fixer_identity = \"$worker_id\" | .fixer_started_at = \"2026-01-01T00:02:00Z\""
  printf 'fixer log\ntokens used\n2,000\n' >"$repo/state/logs/$stage-fixer.log"
  mkdir -p "$round_dir"
  case "$status" in
    fixed) jq -n --arg id "$stage" --arg w "$worker_id" --arg c "$wip" \
      '{stage_id:$id,round:1,fixer_identity:$w,started_from:$c,status:"fixed",criteria:[{criterion:"1",
        red:{command:"cat output",observed:"wrong"},defect_class:"stale output",swept:[],sweep_note:"one member",
        green:{command:"cat output",observed:"right"}}]}' ;;
    dispute) jq -n --arg id "$stage" --arg w "$worker_id" --arg c "$wip" \
      '{stage_id:$id,round:1,fixer_identity:$w,started_from:$c,status:"dispute",
        disputes:[{criterion:"1",claim:"the test reads line one",evidence:"head -n 1 output"}]}' ;;
    blocked) jq -n --arg id "$stage" --arg w "$worker_id" --arg c "$wip" \
      '{stage_id:$id,round:1,fixer_identity:$w,started_from:$c,status:"blocked",blocked_reason:"no tool"}' ;;
    none) return 0 ;;
  esac >"$repo/state/fixers/$stage.json"
}
field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
set_field() { STAGE="$stage" yq -i "(.stages[] | select(.id == strenv(STAGE))) |= ($1)" "$yaml"; }
collect() {
  local status=0
  set +e
  ( main fix-collect "$repo" "$stage" ) >"$out" 2>&1
  status=$?
  set -e
  return "$status"
}
reassess() { ctl reassess "$repo" "$stage" "$1" >"$scratch/$case_name/reassess.out" 2>&1; }
journal_has() { jq -se --arg r "$1" 'any(.[]; .phase == "outcome" and .result == $r)' "$(pc_journal_path "$repo")" >/dev/null 2>&1; }
# The stand-in verifier writes a FAIL for the armed candidate and exits.
spawn_verifier_for_stage() {
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"still wrong",failure_class:"implementation"}]}' \
    >"$repo/state/verifiers/$stage.json"
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$stage"
}
# Round 1 collected and reassessed, then its verifier FAIL read by the tick.
case_s_decision_records() {
  python3 - "$root/scripts/lib" <<'RECORDS' || die "(s-decision-records) the fixer decision policy disagrees with a synthetic record"
import sys
sys.path.insert(0, sys.argv[1])
from reassessment import fixer_round_refusal

old = dict(stage_id="stage-a", run_id="run-a", worker_started_at="start-a", fixer_round=1,
           decision_digest="decision-a")
fresh = dict(old, worker_started_at="start-b", decision_digest="decision-b")
cases = [
    ("first decision", old, [], "fixer", "fixer", None),
    ("retry same decision", old, [old], "fixer", "fixer", None),
    ("spent in this dispatch", dict(old, decision_digest="decision-b"), [old], "fixer", "fixer", "spent"),
    ("unexpected candidate author", old, [], "fixer", "other", "author"),
    ("fresh worker dispatch", fresh, [old], "fixer", "fixer", None),
]
for label, current, history, expected, actual, reason in cases:
    result = fixer_round_refusal(current, history, expected, actual)
    assert result == reason, (label, result, reason)
RECORDS
}
case_s_fresh() {
  local rc=0
  fixture 3 3; fixer_ran fixed; echo 'right' >>"$work/output"
  collect || rc=$?
  [[ "$rc" == 0 ]] || die "(s-fresh) fix-collect refused round 1 at Recovery attempt 3 of 3: $(tail -n 1 "$out")"
  jq -se --arg c "$(git -C "$work" rev-parse HEAD)" '[.[] | select(.event == "fixer_round")] | length == 1 and .[0].candidate == $c' "$ledger" >/dev/null || die "(s-fresh) fixed round lacks its candidate"
  reassess "$round_dir/decision.json" || die "(s-fresh) reassess refused the fixer's own uncollected round: $(tail -n 1 "$scratch/$case_name/reassess.out")"
  [[ "$(field .status)" == in_progress ]] || die "(s-fresh) reassess did not arm the fixer's candidate"
}

case_s_retry() {
  fixture 3 3; fixer_ran fixed; echo right >>"$work/output"
  collect || die "(s-retry) could not collect fixture round"
  local decision="$round_dir/decision.json" cap
  cap="$(verifier_attempt_cap_for_stage "$yaml" "$stage")"
  python3 "$root/scripts/lib/reassessment.py" archive "$repo" "$stage" "$card" \
    "$repo/state/envelopes/$stage.json" "$cap" "$decision" >/dev/null
  reassess "$decision" || die "(s-retry) could not resume the archived episode: $(tail -1 "$scratch/$case_name/reassess.out")"
  [[ "$(field .status)" == in_progress ]] || die "(s-retry) candidate not armed"
}

case_c_missing_differs() {
  local rc=0 moved
  fixture; fixer_ran none; cp "$card" "$scratch/$case_name/card.before"
  git -C "$work" commit -q --allow-empty -m 'moved'
  moved="$(git -C "$work" rev-parse HEAD)"
  collect || rc=$?
  [[ "$rc" == 1 ]] || die "(c-missing-differs) fix-collect exited $rc, not 1, for a fixer with no envelope: $(tail -n 1 "$out")"
  grep -qF "state/logs/$stage-fixer.log" "$out" || die "(c-missing-differs) fix-collect did not name the log"
  jq -se 'length == 1 and .[0].role == "fixer" and .[0].total_tokens == 2000' "$repo/state/cost-log.jsonl" >/dev/null || die "(c-missing-differs) fixer spend not recorded once"
  [[ -z "$(git -C "$repo" for-each-ref "refs/autometta/fixes/$stage")" ]] || die "(c-missing-differs) unexpected candidate pin"
  journal_has failed || die "(c-missing-differs) no failed outcome in the journal"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$moved" ]] || die "(c-missing-differs) fix-collect moved a run worktree it found diverged"
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] && cmp -s "$card" "$scratch/$case_name/card.before" || die "(c-missing-differs) the card or the base branch changed"
  [[ "$(field '.fixer_pid // "null"')" == null ]] || die "(c-missing-differs) fixer_pid left set"
}
case_c_tick_missing() {
  fixture; fixer_ran none
  set_field '.fix_loop = {"state":"open"}'
  git -C "$work" commit -q --allow-empty -m moved
  pc_tick_repair=true pc_fix_collect_locked "$repo" "$stage" >"$out" 2>&1
  [[ "$(field .fix_loop.collection.outcome)" == none ]] || die "(c-tick-missing) tick recorded $(field .fix_loop.collection.outcome)"
}

case_c_index() {
  local rc=0
  fixture; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  printf '\nIndex-only operator note.\n' >>"$card"
  git -C "$repo" add -- "$card"
  cp "$scratch/$case_name/card.before" "$card"
  git -C "$repo" ls-files -s >"$scratch/$case_name/index.before"
  mkdir -p "$repo/.git/hooks"
  printf '#!/bin/sh\nif git diff --cached --name-only | grep -q "^stage-cards/"; then exit 1; fi\nexit 0\n' >"$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  collect || rc=$?
  [[ "$rc" == 3 ]] || die "(c-index) fix-collect exited $rc, not 3, when the card commit was refused: $(tail -n 1 "$out")"
  git -C "$repo" rev-parse -q --verify "refs/autometta/fixes/$stage/refused-1" >/dev/null || die "(c-index) the candidate was not committed and pinned before the card commit"
  local refused
  refused="$(git -C "$repo" rev-parse "refs/autometta/fixes/$stage/refused-1")"
  jq -se --arg c "$refused" '[.[] | select(.event == "fixer_round")] | length == 1 and .[0].candidate == $c' "$ledger" >/dev/null || die "(c-index) refused round lost its candidate"
  cmp -s "$card" "$scratch/$case_name/card.before" || die "(c-index) the card bytes were not restored"
  git -C "$repo" ls-files -s >"$scratch/$case_name/index.after"
  cmp -s "$scratch/$case_name/index.before" "$scratch/$case_name/index.after" || die "(c-index) pre-existing index entry was changed"
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] || die "(c-index) the base branch moved"
}

held_line() {
  local label="$1" status="$2" rc=0
  fixture; fixer_ran "$status"; echo 'partial' >>"$work/output"
  collect || rc=$?
  [[ "$rc" == "${3:-3}" ]] || die "$label: fix-collect exited $rc, not 3: $(tail -n 1 "$out")"
  git -C "$repo" rev-parse -q --verify "refs/autometta/fixes/$stage/held-1" >/dev/null || die "$label: the leftover change is not pinned on the held ref"
  jq -se --arg s "$status" '[.[] | select(.event == "fixer_round")] | length == 1 and .[0].outcome == $s and (.[0] | has("candidate") and .candidate == null)' "$ledger" >/dev/null 2>&1 \
    || die "$label: the fixer_round line is not one $status line with candidate null: $(jq -c 'select(.event == "fixer_round")' "$ledger" 2>/dev/null)"
}
case_a_dispute_null() { held_line "(a-dispute-null)" dispute; }
case_a_blocked_null() { held_line "(a-blocked-null)" blocked; }
case_a_missing_null() { held_line "(a-missing-null)" none 1; }
case_a_summarise() {
  local repo="$scratch/$case_name/repo" sout="$scratch/$case_name/summary.out" serr="$scratch/$case_name/summary.err" rc=0
  mkdir -p "$repo/state"
  {
    printf '%s\n' '{"stage_id":"01-good","role":"worker","total_tokens":100,"cost_usd_est":0.5}'
    printf '%s\n' '{"stage_id":[1],"role":"worker","total_tokens":7}'
    printf '%s\n' '{"stage_id":"01-good","role":"verifier","total_tokens":"lots"}'
    printf '%s\n' '{"stage_id":"01-good","role":["fixer"],"total_tokens":9}'
    printf '%s\n' '{"stage_id":"01-good","role":"fixer","total_tokens":20,"cost_usd_est":"cheap"}'
    printf '%s\n' '{"stage_id":"01-good","total_tokens":true}' '{"stage_id":"01-good","cost_usd_est":-3}' '{"stage_id":"01-good","cost_usd_est":1e999}' '[]' 'not json'
    printf '%s\n' '{"stage_id":"01-good","role":"verifier","total_tokens":40,"cost_usd_est":0.25}'
  } >"$repo/state/cost-log.jsonl"
  python3 "$root/scripts/lib/attempt_ledger.py" summarise "$repo" 01-good >"$sout" 2>"$serr" || rc=$?
  [[ "$rc" == 0 ]] || die "(a-summarise) summarise exited $rc on malformed cost rows: $(tail -n 1 "$serr")"
  jq -e '."01-good".stage_totals | .tokens == 140 and .by_role == {"worker":100,"verifier":40} and .cost_usd_est == 0.75' "$sout" >/dev/null 2>&1 \
    || die "(a-summarise) the well-formed rows were not summarised alone: $(cat "$sout")"
  python3 - "$serr" <<'CHECK' || die "(a-summarise) expected one diagnostic with seven malformed rows and first line 2"
import pathlib, re, sys
lines = pathlib.Path(sys.argv[1]).read_text().splitlines()
sys.exit(0 if len(lines) == 1 and "malformed" in lines[0].lower() and
         all(re.search(r"\b" + n + r"\b", lines[0]) for n in ("7", "2")) else 1)
CHECK
}

# A card that lints apart from the lines a case adds.
lint_card() {
  local dir="$scratch/$case_name/lint" extra="$1"
  mkdir -p "$dir/stage-cards"
  git init -q "$dir"
  printf '# Stage card 98: lint fixture\n\n## Metadata\n\n- **Authored:** 2026-12-01\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n%s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Dispatch:** serial\n- **Pairing rationale:** fixture\n- **Open decisions:** none\n\n## Objective\n\nFixture.\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Fixture.\n\n## Contract test\n\n- **Test file:** None\n- **Assertions digest:** None\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
    "$extra" >"$dir/stage-cards/98-lint.md"
  lint_out="$scratch/$case_name/lint.out"
  "$root/scripts/card-lint.sh" "$dir/stage-cards/98-lint.md" >"$lint_out" 2>&1 || true
}
case_l_fixer_label() {
  lint_card '- **Fixer:** GPT-6.2 Astra <gpt-6-2-astra@local>'
  grep 'frontier-tier' "$lint_out" | grep -qF 'GPT-6.2 Astra <gpt-6-2-astra@local> is the Fixer' \
    || die "(l-fixer-label) the frontier-tier note does not name the Fixer: $(grep frontier-tier "$lint_out" | sed 's/.*frontier-tier: //' | tr '\n' ' ')"
  ! grep -qF 'GPT-6.2 Astra <gpt-6-2-astra@local> is the Verifier' "$lint_out" || die "(l-fixer-label) the Fixer is still labelled the Verifier"
}
case_l_placeholder() {
  local line
  for line in Fixer Referee 'Referee effort' 'Fixer effort' 'Amendment authority'; do
    lint_card "- **$line:** <<optional>>"
    local findings
    findings="$(grep -E 'card-lint: (WARN|ERROR)' "$lint_out" || true)"
    [[ "$(printf '%s\n' "$findings" | wc -l)" -eq 1 ]] &&
      grep -Fi "$line" <<<"$findings" | grep -Eqi 'delete|remove' ||
      die "(l-placeholder) expected a single actionable $line finding: $findings"
  done
}

case_w_fixer_log() {
  local rc=0 pid
  fixture
  export FIX_REPO="$repo" FIX_STAGE="$stage" FIX_WORKER="$worker_id" FIX_ROUND=1
  ( main fix "$repo" "$stage" ) >"$out" 2>&1 || rc=$?
  [[ "$rc" == 0 ]] || die "(w-fixer-log) fix refused round 1: $(tail -n 1 "$out")"
  pid="$(field .fixer_pid)"
  for _ in $(seq 1 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  grep -qF "fixer effort: medium ($stage)" "$out" || die "(w-fixer-log) the fixer spawn did not log its effort as the fixer's: $(grep -i effort "$out" || true)"
  ! grep -q '^worker ' "$out" || die "(w-fixer-log) the fixer spawn logged a line as the worker: $(grep '^worker ' "$out" | head -n 1)"
}

quota_label() {
  local role="$1"
  fixture
  export AUTOMETTA_REFEREE_IDENTITY="$worker_id"
  local -a flags=()
  if [[ "$role" != worker ]]; then flags=(--role "$role"); fi
  local now reset serr="$scratch/$case_name/spawn.err"
  now="$(date -u +%FT%TZ)"; reset="$(date -u -v+3d +%FT%TZ 2>/dev/null || date -u -d '+3 days' +%FT%TZ)"
  jq -n --arg n "$now" --arg r "$reset" '{fetched_at:$n,source:"fixture",windows:[{key:"weekly",label:"Weekly",utilization:100,resets_at:$r}]}' >"$AI_QUOTA_DIR/codex.json"
  jq -n --arg n "$now" --arg r "$reset" '{fetched_at:$n,source:"fixture",windows:[{key:"5-hour",label:"5-hour",utilization:1,resets_at:$r},{key:"weekly",label:"Weekly",utilization:1,resets_at:$r}]}' >"$AI_QUOTA_DIR/claude.json"
  local rc=0
  AUTOMETTA_RESERVE_GATED='' "$root/scripts/spawn-worker.sh" ${flags[@]+"${flags[@]}"} "$card" "$repo" "$work" >/dev/null 2>"$serr" || rc=$?
  [[ "$rc" == 4 ]] || die "($case_name) a $role spawn past the Codex quota exited $rc, not 4: $(tail -n 1 "$serr")"
  grep -qF "$role $stage (codex) not started" "$serr" || die "($case_name) the quota refusal does not name the $role: $(head -n 1 "$serr")"
}

case_w_fixer_quota() { quota_label fixer; }
case_w_referee_quota() { quota_label referee; }
case_w_worker_quota() { quota_label worker; }

run_case() { [[ -z "$only" || "$1" == "$only" || "${1%%-*}" == "$only" ]]; }
all_cases=(s-decision-records s-fresh s-retry c-missing-differs c-tick-missing c-index a-dispute-null a-blocked-null a-missing-null a-summarise l-fixer-label l-placeholder w-fixer-log w-fixer-quota w-referee-quota w-worker-quota)
reasons=()
ran=0
for name in "${all_cases[@]}"; do
  run_case "$name" || continue
  rm -rf "$FIXER_CAPTURE_DIR"; mkdir -p "$FIXER_CAPTURE_DIR" "$scratch/$name"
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
  printf 'PASS: 218-fixer-role-follow-ups: spent rounds, fix-collect reporting and the fixer labels hold (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s cases): 218-fixer-role-follow-ups\n' "$ran"
fi
