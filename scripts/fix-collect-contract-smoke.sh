#!/usr/bin/env bash
# Frozen contract for stage card 200a. `phat-controller.sh fix-collect`
# collects a fixer's work: a `fixed` envelope becomes one child commit of the
# preserved commit, authored by the fixer, with a `repair` decision that
# `reassess` accepts and an appended Recovery log on the card; a refused
# candidate, a dispute, a blocked result and a missing envelope leave the run
# branch, the worktree and the card as `fix` found them. A fixer round is
# counted on the stage and never trips the implementation attempt limit.
#
# Every case builds its own throwaway subscriber whose fixer has already run
# and exited: the stage carries the properties `fix` writes, the fixer's
# edits stand in the run worktree and its envelope and log are in place.
# Only `f-two-rounds` starts fixers, through the real `fix` verb and a stub
# op-fetch on PATH, and drives a verifier FAIL through the tick.
#
# Usage: fix-collect-contract-smoke.sh [case]
#   case: one case name, or a prefix (c, d, e, f, g, l, r) to run every case
#         that starts with it.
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
fail() { printf 'FAIL: 200a-fix-collect: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/200a-fix-collect.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_REPAIR_SESSION=alice FIXER_CAPTURE_DIR="$scratch/capture"
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$AUTOMETTA_ESCALATIONS" "$HOME" "$FIXER_CAPTURE_DIR" "$scratch/bin"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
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
  local attempt="${1:-1}" limit="${2:-10}" criteria="${3:-}"
  [[ -n "$criteria" ]] || criteria='[{"id":1,"verdict":"FAIL","evidence":"output is wrong"}]'
  repo="$scratch/$case_name/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  claim="$repo/state/repair-claims/$stage.json"
  form="$scratch/$case_name/form.json"
  out="$scratch/$case_name/collect.out"
  round_dir="$repo/state/uat/$stage/fix/1"
  mkdir -p "$repo"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/fixers" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** %s\n- **Recovery attempts:** %s\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n2. Show it twice.\n\n## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n' \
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
    '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261128-120000",worker:$w,
    verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
    started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
    wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" --argjson c "$criteria" '{stage_id:$id,overall:"FAIL",criteria:$c}' >"$repo/state/verifiers/$stage.json"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  ctl recovery-plan "$repo" "$stage" >"$form"
  ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
  ctl repair-activity "$repo" "$stage" fixing "$form" >/dev/null
}
# The state `fix` leaves for round 1 once its fixer has exited.
fixer_ran() {
  local status="${1:-fixed}" round="${2:-1}" dead
  true & dead=$!; wait "$dead" || true
  set_field ".fixer_pid = $dead | .fixer_round = 1 | .fixer_identity = \"$worker_id\" | .fixer_started_at = \"2026-01-01T00:02:00Z\""
  printf 'fixer log\ntokens used\n2,000\n' >"$repo/state/logs/$stage-fixer.log"
  mkdir -p "$round_dir"
  case "$status" in
    fixed) jq -n --arg id "$stage" --argjson r "$round" --arg w "$worker_id" --arg c "$wip" \
      '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"fixed",criteria:[{criterion:"1",
        red:{command:"cat output",observed:"wrong"},defect_class:"stale output",
        swept:[{member:"second line",command:"sed -n 2p output",observed:"right"}],green:{command:"cat output",observed:"right"}}]}' ;;
    dispute) jq -n --arg id "$stage" --argjson r "$round" --arg w "$worker_id" --arg c "$wip" \
      '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"dispute",
        disputes:[{criterion:"1",claim:"CLAIM-the-test-reads-line-one",evidence:"head -n 1 output"}]}' ;;
    blocked) jq -n --arg id "$stage" --argjson r "$round" --arg w "$worker_id" --arg c "$wip" \
      '{stage_id:$id,round:$r,fixer_identity:$w,started_from:$c,status:"blocked",blocked_reason:"REASON-no-tool"}' ;;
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
journal_has() { jq -se --arg r "$1" 'any(.[]; .phase == "outcome" and .result == $r)' "$(pc_journal_path "$repo")" >/dev/null 2>&1; }
unmoved() {
  local label="$1"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] || die "$label: the run worktree is not on the preserved commit"
  [[ -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" ]] || die "$label: the run worktree is not clean"
  [[ -L "$work/state" ]] || die "$label: the state link is gone"
  [[ "$(git -C "$repo" rev-parse dev)" == "$base" ]] || die "$label: the primary branch moved"
  cmp -s "$card" "$scratch/$case_name/card.before" || die "$label: the card changed"
  [[ "$(field .status)" == verifier_failed ]] || die "$label: the stage left verifier_failed"
}
# A collected fixed round: one child commit by the fixer, an accepted repair
# decision, an appended Recovery log and an unchanged Recovery attempt line.
accepted() {
  local attempt="$1" candidate decision
  candidate="$(git -C "$work" rev-parse HEAD)"
  [[ "$candidate" != "$wip" && "$(git -C "$work" rev-parse "$candidate^")" == "$wip" ]] || die "no child commit of the preserved commit"
  [[ "$(git -C "$work" show -s --format='%an <%ae>' "$candidate")" == "$worker_id" ]] || die "the repair commit is not authored by the fixer"
  [[ "$(git -C "$work" diff --name-only "$wip" "$candidate")" == output ]] || die "the repair commit holds $(git -C "$work" diff --name-only "$wip" "$candidate" | tr '\n' ' ')"
  [[ -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" && -L "$work/state" ]] || die "the run worktree is dirty or lost its state link"
  [[ "$(field .wip_commit)" == "$wip" && "$(field .wip_branch)" == "wip/$stage-attempt-1" ]] || die "fix-collect moved wip_commit or wip_branch"
  [[ "$(field .status)" == verifier_failed && "$(field '.fixer_pid // "null"')" == null ]] || die "fix-collect changed status or left fixer_pid"
  decision="$round_dir/decision.json"
  jq -e --arg c "$candidate" --arg e "state/uat/$stage/fix/1/evidence.md" \
    '.route == "repair" and .candidate == $c and .fixer_round == 1 and .evidence == $e' "$decision" >/dev/null 2>&1 \
    || die "decision.json is not a repair decision for the candidate and round 1"
  [[ -s "$round_dir/evidence.md" ]] && grep -q 'stale output' "$round_dir/evidence.md" || die "evidence.md does not carry the envelope's defect class"
  grep -qF "state/uat/$stage/fix/1/decision.json" "$out" && grep -q reassess "$out" || die "fix-collect did not print the decision path and the reassess command"
  python3 - "$scratch/$case_name/card.before" "$card" "$attempt" <<'PY' || die "the card bookkeeping is wrong"
import re, sys
before, after, attempt = open(sys.argv[1]).read(), open(sys.argv[2]).read(), sys.argv[3]
head = re.sub(r"^- \*\*Recovery attempts:\*\* \d+$", "", before, flags=re.M).rstrip()
body = re.sub(r"^- \*\*Recovery attempts:\*\* \d+$", "", after, flags=re.M)
if re.findall(r"^- \*\*Recovery attempt:\*\* (\d+)$", after, re.M) != [attempt]:
    sys.exit("the Recovery attempt line changed")
if not body.startswith(head):
    sys.exit("the card changed outside the appended log")
tail = body[len(head):]
if not tail.startswith("\n\n## Recovery log\n") or re.search(r"^#", tail[len("\n\n## Recovery log\n"):], re.M):
    sys.exit("the appendix is not one Recovery log section")
if len(re.findall(r"^- ", tail, re.M)) != 1:
    sys.exit("the Recovery log section does not hold exactly one bullet")
PY
  [[ "$(git -C "$repo" rev-list --count "$base..dev")" == 1 && "$(git -C "$repo" diff --name-only "$base" dev)" == "stage-cards/$stage.md" ]] \
    || die "the card is not committed in the primary checkout as one commit"
  ctl reassess "$repo" "$stage" "$decision" >"$scratch/$case_name/reassess.out" 2>&1 || die "reassess refused the collected decision: $(tail -n 1 "$scratch/$case_name/reassess.out")"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$candidate" ]] || die "reassess did not arm the candidate"
}

case_c_fixed() {
  fixture; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  collect || rc=$?
  [[ "$rc" == 0 ]] || die "(c) fix-collect exited $rc on a fixed envelope: $(tail -n 1 "$out")"
  accepted 1
}
case_c_cap() {
  fixture 10 10; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  collect || rc=$?
  [[ "$rc" != 0 ]] || die "(c-cap) accepted a fixer round at attempt 10 of 10"
  grep -Fq 'invalid fixer round' "$out" || die "(c-cap) refusal did not identify the round: $(tail -n 1 "$out")"
  [[ "$(field .reassessment)" == null ]] || die "(c-cap) the exhausted round armed reassessment"
}
case_c_raised() {
  fixture 3 3; fixer_ran fixed; echo 'right' >>"$work/output"
  sed -i.bak 's/^- \*\*Recovery attempts:\*\* 3$/- **Recovery attempts:** 10/' "$card"; rm -f "$card.bak"
  cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  collect || rc=$?
  [[ "$rc" == 0 ]] || die "(c-raised) a fixer round was refused after the limit was raised: $(tail -n 1 "$out")"
  accepted 3
}
case_c_plain() {
  fixture 3 3
  echo 'chat repair' >>"$work/output"; git -C "$work" commit -qam 'chat repair'
  sed -i.bak 's/^- \*\*Recovery attempt:\*\* 3$/- **Recovery attempt:** 4/' "$card"; rm -f "$card.bak"
  jq --arg c "$(git -C "$work" rev-parse HEAD)" --arg e "state/uat/$stage/index.md" \
    '.route="repair" | .candidate=$c | .diagnosis="chat repair" | .evidence=$e' "$form" >"$scratch/$case_name/decision.json"
  echo evidence >"$repo/state/uat/$stage/index.md"
  local rc=0
  ctl reassess "$repo" "$stage" "$scratch/$case_name/decision.json" >"$out" 2>&1 || rc=$?
  [[ "$rc" != 0 ]] && grep -q 'implementation attempt cap reached' "$out" || die "(c-plain) a chat's own repair past the cap was not refused as today: $(tail -n 1 "$out")"
}

refused_candidate() {
  local label="$1" ref="refs/autometta/fixes/$stage/refused-1" rc=0
  collect || rc=$?
  [[ "$rc" == 3 ]] || die "$label: fix-collect exited $rc, not 3: $(tail -n 1 "$out")"
  unmoved "$label"
  git -C "$repo" rev-parse -q --verify "$ref" >/dev/null || die "$label: the refused candidate is not pinned on $ref"
  [[ "$(git -C "$repo" rev-parse "$ref^")" == "$wip" ]] || die "$label: the pinned candidate is not a child of the preserved commit"
  [[ "$(field '.fixer_pid // "null"')" == null ]] || die "$label: fixer_pid left set"
}
case_d_frozen() {
  fixture; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  sed -i.bak 's/== implementation/!= nothing/' "$work/check.sh"; rm -f "$work/check.sh.bak"
  refused_candidate "(d) frozen block edited"
}
case_d_card() {
  fixture; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  printf '\nA fixer note.\n' >>"$work/stage-cards/$stage.md"
  refused_candidate "(d) card edited"
}

held() {
  local label="$1" status="$2" needle="$3" rc=0
  fixture; fixer_ran "$status"; echo 'partial' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  collect || rc=$?
  [[ "$rc" == 3 ]] || die "$label: fix-collect exited $rc, not 3: $(tail -n 1 "$out")"
  grep -qF "$needle" "$out" || die "$label: fix-collect did not print $needle"
  journal_has held || die "$label: no held outcome in the journal"
  unmoved "$label"
  git -C "$repo" rev-parse -q --verify "refs/autometta/fixes/$stage/held-1" >/dev/null || die "$label: the leftover change is not pinned under refs/autometta/fixes"
  [[ "$(field '.fixer_pid // "null"')" == null ]] || die "$label: fixer_pid left set"
}
case_e_dispute() { held "(e) dispute" dispute CLAIM-the-test-reads-line-one; }
case_e_blocked() { held "(e) blocked" blocked REASON-no-tool; }
case_e_none() {
  fixture; fixer_ran none; cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  collect || rc=$?
  [[ "$rc" == 1 ]] || die "(e-none) fix-collect exited $rc, not 1, with no envelope: $(tail -n 1 "$out")"
  grep -qF "state/logs/$stage-fixer.log" "$out" || die "(e-none) fix-collect did not name the log"
  journal_has failed || die "(e-none) no failed outcome in the journal"
  unmoved "(e-none)"
}

case_g_account() {
  fixture; fixer_ran dispute
  collect || true
  jq -se --arg id "$stage" 'any(.[]; .role == "fixer" and .stage_id == $id and .result == "partial")' "$repo/state/cost-log.jsonl" >/dev/null 2>&1 \
    || die "(g) no fixer cost-log row with result partial"
  (( $(jq -r '.tokens_spent' "$repo/state/budget.json") > 12 )) || die "(g) state/budget.json was not charged"
  (( $(field '.fixer_tokens // 0') > 0 )) || die "(g) fixer_tokens not recorded"
  cmp -s "$repo/state/logs/$stage-fixer.log" "$round_dir/fixer.log" || die "(g) the fixer log was not copied to the round directory"
}

case_l_missing() {
  fixture 1 10 '[{"id":1,"verdict":"FAIL","evidence":"wrong"},{"id":2,"verdict":"FAIL","evidence":"once"}]'
  fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  collect || rc=$?
  [[ "$rc" == 3 ]] || die "(l) a fixed envelope missing failed criterion 2 was not refused ($rc)"
  unmoved "(l)"
}
case_l_round() {
  fixture; fixer_ran fixed 2; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  collect || rc=$?
  [[ "$rc" == 3 ]] || die "(l-round) an envelope for round 2 was collected for round 1 ($rc)"
  unmoved "(l-round)"
}

case_r_live() {
  fixture; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  local p rc=0
  sleep 30 >/dev/null 2>&1 & p=$!; echo "$p" >>"$scratch/pids"
  set_field ".fixer_pid = $p"
  collect || rc=$?
  [[ "$rc" == 3 && "$(field .fixer_pid)" == "$p" ]] || die "(r) fix-collect did not refuse while the fixer is alive ($rc)"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] && cmp -s "$card" "$scratch/$case_name/card.before" || die "(r) fix-collect committed under a live fixer"
}
case_r_claim() {
  fixture; fixer_ran fixed; echo 'right' >>"$work/output"; cp "$card" "$scratch/$case_name/card.before"
  local rc=0
  AUTOMETTA_REPAIR_SESSION=bob collect || rc=$?
  [[ "$rc" == 3 ]] || die "(r-claim) fix-collect accepted another session's claim ($rc)"
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" ]] && cmp -s "$card" "$scratch/$case_name/card.before" || die "(r-claim) fix-collect committed for another session"
}

case_f_two_rounds() {
  fixture
  export FIX_REPO="$repo" FIX_STAGE="$stage" FIX_WORKER="$worker_id"
  local r pid rc
  spawn_verifier_for_stage() {
    jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"still wrong"}]}' >"$repo/state/verifiers/$stage.json"
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (.verifier_artefact = ("state/verifiers/" + $id + ".json") | .verifier_pid = 99999999)' --arg id "$stage"
  }
  for r in 1 2; do
    export FIX_ROUND="$r"
    if [[ "$r" == 2 ]]; then
      ctl recovery-plan "$repo" "$stage" >"$form"
      ctl repair-activity "$repo" "$stage" claim "$form" Alice >/dev/null
      ctl repair-activity "$repo" "$stage" fixing "$form" >/dev/null
    fi
    rc=0; ( main fix "$repo" "$stage" ) >"$out" 2>&1 || rc=$?
    [[ "$rc" == 0 ]] || die "(f) fix refused round $r: $(tail -n 1 "$out")"
    pid="$(field .fixer_pid)"
    for _ in $(seq 1 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
    rc=0; collect || rc=$?
    [[ "$rc" == 0 ]] || die "(f) fix-collect refused round $r: $(tail -n 1 "$out")"
    rc=0; ctl reassess "$repo" "$stage" "$repo/state/uat/$stage/fix/$r/decision.json" >"$out" 2>&1 || rc=$?
    [[ "$rc" == 0 ]] || die "(f) reassess refused round $r: $(tail -n 1 "$out")"
    [[ "$r" == 2 ]] && break
    _process_repo_locked "$repo" "" >/dev/null 2>&1 || true
    _process_repo_locked "$repo" "" >/dev/null 2>&1 || true
    [[ "$(field .status)" == verifier_failed ]] || die "(f) the first round's verifier FAIL left the stage $(field .status)"
  done
  [[ "$(field .fixer_round)" == 2 && "$(grep -c '^## Recovery log$' "$card")" == 2 ]] || die "(f) two rounds did not leave fixer_round 2 and two Recovery log sections"
  grep -qx -- '- \*\*Recovery attempt:\*\* 1' "$card" || die "(f) the Recovery attempt line moved"
}

all_cases=(c-fixed c-cap c-raised c-plain d-frozen d-card e-dispute e-blocked e-none g-account l-missing l-round r-live r-claim f-two-rounds)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
ran=0
for name in "${selected[@]}"; do
  rm -rf "$FIXER_CAPTURE_DIR"; mkdir -p "$FIXER_CAPTURE_DIR" "$scratch/$name"
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  ran=$((ran + 1))
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
complete=false
(( ran == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 200a-fix-collect: fix-collect commits a fixed round, refuses or holds everything else, and a round never trips the attempt limit (%s cases)\n' "$ran"
else
  printf 'PASS (partial, %s of %s cases: %s): 200a-fix-collect\n' "$ran" "${#all_cases[@]}" "$(IFS=' '; printf '%s' "${selected[*]}")"
fi
