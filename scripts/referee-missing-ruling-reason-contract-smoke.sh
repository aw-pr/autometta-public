#!/usr/bin/env bash
# Frozen contract for stage card 328. When a referee exits without a ruling,
# the collector classifies the referee log with the tick's existing
# dispatch-fault shapes and records one redacted reason on the stage: a fixed
# label with at most an environment variable name and an op exit code, never
# a line of the log. An unrecognised or long log keeps today's reason; how
# long after the start the log was written does not matter. Nothing else
# about the failed collection changes.
#
# A stub op-fetch stands in for the referee launch and writes the case's log
# text, as op-fetch does when a credential lookup fails before the model
# starts. Cases a to e dispatch through the real `referee` verb, let the stub
# exit and collect through the same verb. Case f runs the tick's own fire
# from an oracle FAIL to the escalation.
#
# Usage: referee-missing-ruling-reason-contract-smoke.sh [case]
#   case: one case name, or its letter (a to h).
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
fail() { printf 'FAIL: 328-referee-missing-ruling-reason: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/328-referee-missing-ruling-reason.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/home" TMPDIR="$scratch/tmp" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
export AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_REPAIR_SESSION=alice REF_PIDS="$scratch/pids"
mkdir -p "$AUTOMETTA_HOME/tick-requests" "$AUTOMETTA_ESCALATIONS" "$HOME" "$TMPDIR" "$scratch/bin"
chmod 0700 "$AUTOMETTA_HOME/tick-requests"
# The stub launch writes the case's log text and exits 1 with no ruling, as
# op-fetch does when it cannot resolve a credential. With no text it prints
# a token line and exits 0, as a referee that ran, after copying the ruling
# the case prepared, if any, into the round directory.
cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$REF_PIDS"
if [[ -n "${RULING_SRC:-}" && -f "$RULING_SRC" ]]; then
  mkdir -p "$(dirname "$RULING_DST")"
  cp "$RULING_SRC" "$RULING_DST"
fi
if [[ -n "${STUB_LOG_TEXT:-}" ]]; then
  cat "$STUB_LOG_TEXT" >&2
  exit 1
fi
printf 'Total tokens: 2000\n'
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
stage=99-ruled
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
marker=AUTOMETTA-CONTRACT-
ruling_rel="state/uat/$stage/referee/1/ruling.json"
bare="referee exited without $ruling_rel"

# A subscriber whose stage failed verification on an oracle criterion, with
# the preserved commit on a wip branch and the run worktree standing on it.
# With mode tick, the verifier has just exited with that FAIL instead and the
# worker's change is still uncommitted in the run worktree, as the tick finds it.
fixture() {
  local mode="${1:-chat}" meta=""
  [[ "$mode" != tick ]] || meta=$'- **Dispatch:** serial\n'
  repo="$scratch/$case_name/repo"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$stage.md"
  out="$scratch/$case_name/referee.out"
  loop="$repo/state/uat/$stage/attempts.jsonl"
  mkdir -p "$repo"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Operator
  git -C "$repo" config user.email operator@local
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs" "$repo/state/uat/$stage"
  printf '/state\n' >"$repo/.gitignore"
  printf '# %sBEGIN card=stage-cards/%s.md\n[[ "$(head -n 1 output)" == implementation ]]\n# %sEND\n' "$marker" "$stage" "$marker" >"$repo/check.sh"
  printf '# Stage card 99: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <owner@local>\n- **Worker:** %s\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Recovery attempt:** 1\n- **Recovery attempts:** 10\n%s\n## Objective\n\nThe output shows the result.\n\n## Deliverables\n\n1. `output`\n\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** `check.sh`\n- **Assertions digest:** `%s`\n\n## Budget\n\n- **Worker wall-clock:** 5 minutes\n- **Verifier wall-clock:** 5 minutes\n- **Spend basis:** 1M tokens for one attempt\n' \
    "$sol" "$meta" "$("$root/scripts/check-contract-test-gate.sh" print "$repo/check.sh")" >"$card"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$card" >/dev/null
  work="$(worktree_path_for_stage "$repo" "$stage")"
  echo implementation >"$work/output"
  if [[ "$mode" == tick ]]; then
    jq -n --arg id "$stage" --arg base "$base" --arg w "$sol" \
      '{version:1,current_stage:$id,stages:[{id:$id,run_id:"run-20261128-120000",worker:$w,
      verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"in_progress",base_branch:"dev",dispatch_base_tip:$base,
      started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
      verifier_pid:99999999,verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  else
    git -C "$work" add output
    git -C "$work" commit -qm preserved
    wip="$(git -C "$work" rev-parse HEAD)"
    git -C "$repo" branch "wip/$stage-attempt-1" "$wip"
    jq -n --arg id "$stage" --arg base "$base" --arg wip "$wip" --arg w "$sol" \
      '{version:1,current_stage:null,stages:[{id:$id,run_id:"run-20261128-120000",worker:$w,
      verifier:"Claude Opus 5.5 <claude-opus-5-5@local>",status:"verifier_failed",base_branch:"dev",dispatch_base_tip:$base,
      started_at:"2026-01-01T00:00:00Z",verifier_started_at:"2026-01-01T00:01:00Z",verifier_attempts:1,
      wip_commit:$wip,wip_branch:("wip/"+$id+"-attempt-1"),verifier_artefact:("state/verifiers/"+$id+".json")}]}' >"$yaml"
  fi
  jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["output"],notes:"worker finished"}' >"$repo/state/envelopes/$stage.json"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"FAIL",criteria:[{id:1,verdict:"FAIL",evidence:"output reads impl",
    failure_class:"oracle",defect_class:"exact match on a prefix",breaks:"criterion 1"}]}' >"$repo/state/verifiers/$stage.json"
  jq -n --arg day "$(date -u +%F)" '{window_started_at:$day,token_cap_total:100000000,tokens_spent:12,
    clock_tick_cap:100,clock_ticks_used:2,wall_clock_cap_seconds:6000,wall_clock_elapsed_seconds:2,
    consecutive_failures:1,consecutive_failure_cap:5,halted:false}' >"$repo/state/budget.json"
  gates_before="$(gates)"
  unset STUB_LOG_TEXT RULING_SRC RULING_DST
}
gates() { jq -c '[.token_cap_total, .clock_tick_cap, .wall_clock_cap_seconds, .consecutive_failure_cap, .consecutive_failures, .halted]' "$repo/state/budget.json"; }
field() { yq -r ".stages[] | select(.id == \"$stage\") | $1" "$yaml"; }
result() { grep '^{' "$out" | tail -n 1; }
referee() {
  local status=0
  set +e
  ( main referee "$repo" "$stage" "$@" ) >"$out" 2>"$out.err"
  status=$?
  set -e
  return "$status"
}
# Write LOG (may be empty) as the launch's output, dispatch, let it exit, then
# collect. With LATE set, the log's last write is first moved 30 seconds after
# the referee's recorded start.
exit_without_ruling() {
  local text="$1" rc=0 p i started
  if [[ -n "$text" ]]; then
    printf '%s' "$text" >"$scratch/$case_name/log-text"
    export STUB_LOG_TEXT="$scratch/$case_name/log-text"
  fi
  referee class || rc=$?
  [[ "$rc" == 0 ]] || die "referee dispatch exited $rc on an eligible stage: $(tail -n 1 "$out.err")"
  p="$(field '.referee_pid // ""')"
  [[ "$p" =~ ^[0-9]+$ ]] || die "no referee_pid recorded after dispatch"
  for i in $(seq 1 75); do kill -0 "$p" 2>/dev/null || break; sleep 0.2; done
  ! kill -0 "$p" 2>/dev/null || die "the stub launch did not exit"
  cp "$out.err" "$scratch/$case_name/dispatch.err"
  if [[ -n "${LATE:-}" ]]; then
    started="$(field .referee_started_at)"
    python3 -c 'import datetime, os, sys
start = datetime.datetime.strptime(sys.argv[2], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc).timestamp()
os.utime(sys.argv[1], (start + 30, start + 30))' "$repo/state/logs/$stage-referee.log" "$started"
  fi
  rc=0
  referee || rc=$?
  collected_rc="$rc"
}
# The failed collection is otherwise today's: exit 1, status failed, park,
# no halt and no change to gates, failure counts, attempts or the stage status.
unchanged() {
  local label="$1"
  [[ "$collected_rc" == 1 ]] || die "$label: the collection exited $collected_rc, not 1"
  result | jq -e '.status == "failed" and .next == "park"' >/dev/null 2>&1 || die "$label: the printed result is not failed and park: $(result)"
  [[ "$(gates)" == "$gates_before" ]] || die "$label: a budget gate, the halt or the failure count changed"
  [[ "$(field .status)" == verifier_failed && "$(field .verifier_attempts)" == 1 ]] || die "$label: the stage status or verifier attempts changed"
  [[ "$(field '.referee_pid // "null"')" == null ]] || die "$label: referee_pid was left set"
  [[ "$(field '.stall_marker // "null"')" == null ]] || die "$label: the stage gained a stall marker"
}
# The one reason appears in the printed result, the ledger's ruling row and
# on the stage, tied to the round.
recorded() {
  local label="$1" want="$2"
  [[ "$(result | jq -r .reason)" == "$want" ]] || die "$label: the printed reason is '$(result | jq -r .reason)', not '$want'"
  jq -sc '[.[] | select(.event == "referee_ruling")] | last' "$loop" | jq -e --arg want "$want" '.status == "failed" and .reason == $want' >/dev/null 2>&1 \
    || die "$label: the ledger's referee_ruling row does not carry the reason"
  yq -o=json ".stages[] | select(.id == \"$stage\") | .referee_exit" "$yaml" | jq -e --arg want "$want" '. == {round:1, reason:$want}' >/dev/null 2>&1 \
    || die "$label: the stage's referee_exit is not {round:1, reason:'$want'}: $(yq -o=json -I=0 ".stages[] | select(.id == \"$stage\") | .referee_exit" "$yaml")"
}
# No surface outside the raw referee log quotes the log's secret-shaped text.
swept() {
  local label="$1" needle hits
  shift
  for needle in "$@"; do
    hits="$( { grep -rlF -- "$needle" "$repo/state" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" 2>/dev/null || true; } \
      | grep -v "/state/logs/$stage-referee.log\$" || true)"
    [[ -z "$hits" ]] || die "$label: '$needle' surfaced in $(tr '\n' ' ' <<<"$hits")"
    ! grep -qF -- "$needle" "$out" "$out.err" || die "$label: '$needle' surfaced in the collector's output"
  done
}

case_a_resolve() {
  fixture
  exit_without_ruling $'op-fetch: error: failed to resolve CLAUDE_CODE_OAUTH_TOKEN (op exit 1)\n'
  unchanged "(a)"
  recorded "(a)" "$bare: credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)"
}
case_b_redact() {
  local text
  fixture
  text=$'[ERROR] 2026/12/18 07:17:01 could not read secret op://LeakVault/LeakItem/credential\nop-fetch: error: unexpected argument \'CLAUDE_CODE_OAUTH_TOKEN=op://LeakVault/LeakItem/credential\' (expected NAME=op://..., --pass VAR, or --)\n'
  exit_without_ruling "$text"
  unchanged "(b op)"
  recorded "(b op)" "$bare: CLI usage error"
  swept "(b op)" "op://" LeakVault LeakItem
  case_name="${case_name}-env"
  mkdir -p "$scratch/$case_name"
  fixture
  exit_without_ruling $'usage: claude [options] ANTHROPIC_API_KEY=sk-ant-LEAKSECRET-0123456789\n'
  unchanged "(b env)"
  recorded "(b env)" "$bare: CLI usage error"
  swept "(b env)" LEAKSECRET ANTHROPIC_API_KEY sk-ant-
}
case_c_unrecognised() {
  fixture
  exit_without_ruling ""
  unchanged "(c token line only)"
  recorded "(c token line only)" "$bare"
  case_name="${case_name}-text"
  mkdir -p "$scratch/$case_name"
  fixture
  exit_without_ruling $'referee: the model is overloaded, try again later op://LeakVault/LeakItem/credential\n'
  unchanged "(c unlisted shape)"
  recorded "(c unlisted shape)" "$bare"
  swept "(c unlisted shape)" "op://" LeakVault
}
case_d_long() {
  local filler
  fixture
  filler="$(printf 'session line %03d of a referee that ran before it failed\n' $(seq 1 12))"
  exit_without_ruling "$filler"$'\nop-fetch: error: failed to resolve CLAUDE_CODE_OAUTH_TOKEN (op exit 1)\n'
  unchanged "(d)"
  recorded "(d)" "$bare"
}

case_e_late() {
  fixture
  LATE=1 exit_without_ruling $'op-fetch: error: failed to resolve CLAUDE_CODE_OAUTH_TOKEN (op exit 1)\n'
  unchanged "(e)"
  recorded "(e)" "$bare: credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)"
}

# Case g: every row of the label table, through the collector, with the exact
# label. A malformed credential line gets the generic label, the phrases match
# in any case, and a line that fits two rows takes the earlier one.
case_g_labels() {
  local entry row text want n=0
  local -a rows=(
    'resolve|op-fetch: error: failed to resolve OPENAI_API_KEY (op exit 2)|credential lookup failed for OPENAI_API_KEY (op exit 2)'
    'resolve-upper|OP-FETCH: ERROR: FAILED TO RESOLVE OPENAI_API_KEY (OP EXIT 2)|credential lookup failed for OPENAI_API_KEY (op exit 2)'
    'op-exit|[ERROR] 2026/12/18 07:17:01 op exit 6 reading LeakVault|credential lookup failed (op exit 6)'
    'resolve-lower-name|op-fetch: error: failed to resolve leak_name (op exit 1)|credential lookup failed (op exit 1)'
    'resolve-reference|op-fetch: error: failed to resolve op://LeakVault/LeakItem/credential: no such file or directory|credential lookup failed'
    'resolve-long-code|op-fetch: error: failed to resolve OPENAI_API_KEY (op exit 1234)|credential lookup failed'
    'resolve-bare|op-fetch: error: failed to resolve|credential lookup failed'
    'login|Error: Not Logged In. Run claude to sign in|CLI not logged in'
    'resolver|autometta: auth-route resolver failed for claude|auth route resolver failed'
    'no-op-fetch|autometta: op-fetch not on PATH|op-fetch not on PATH'
    'auth-mode|codex api mode requires auth_mode apikey in LeakHome|auth mode mismatch'
    'not-found|bash: leakcli: command not found|command not found'
    'no-file|bash: /opt/LeakDir/claude: No such file or directory|file not found'
    'usage|error: unknown option --leak-flag|CLI usage error'
    'two-rows|bash: leakcli: command not found; not logged in|CLI not logged in'
  )
  for entry in "${rows[@]}"; do
    IFS='|' read -r row text want <<<"$entry"
    case_name="g-labels-$row"
    mkdir -p "$scratch/$case_name"
    fixture
    exit_without_ruling "$text"$'\n'
    unchanged "(g $row)"
    recorded "(g $row)" "$bare: $want"
    n=$((n + 1))
  done
  (( n == 15 )) || die "(g) $n label rows ran, not 15"
}

# Case h: a later collection that finds a ruling removes the earlier exit, so
# the stage never shows a stale exit beside a ruling.
case_h_ruled() {
  local rc=0 identity sha
  fixture
  exit_without_ruling $'op-fetch: error: failed to resolve CLAUDE_CODE_OAUTH_TOKEN (op exit 1)\n'
  unchanged "(h round 1)"
  recorded "(h round 1)" "$bare: credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)"
  identity="$(field .referee_identity)"
  sha="$(shasum -a 256 <"$repo/state/verifiers/$stage.json" | awk '{print $1}')"
  jq -n --arg id "$stage" --arg who "$identity" --arg c "$wip" --arg v "$sha" \
    '{stage_id:$id,round:2,referee_identity:$who,candidate:$c,verdict_sha256:$v,kind:"park",criteria:["1"],reason:"REASON-park",
      park:{decision:"DECISION-hold",recommended:"RECOMMENDED-yes"}}' >"$scratch/$case_name/ruling.json"
  unset STUB_LOG_TEXT
  export RULING_SRC="$scratch/$case_name/ruling.json" RULING_DST="$repo/state/uat/$stage/referee/2/ruling.json"
  exit_without_ruling ""
  [[ "$collected_rc" == 3 ]] || die "(h) the round 2 park ruling exited $collected_rc, not 3: $(result)"
  result | jq -e '.status == "ruled" and .kind == "park" and .round == 2' >/dev/null 2>&1 || die "(h) round 2 was not ruled: $(result)"
  [[ "$(field .referee_round)" == 2 ]] || die "(h) referee_round is $(field .referee_round), not 2"
  [[ "$(field 'has("referee_exit")')" == false ]] || die "(h) the stage keeps a stale referee_exit beside a ruling: $(yq -o=json -I=0 ".stages[] | select(.id == \"$stage\") | .referee_exit" "$yaml")"
}

# Case f: the tick's own fire hands an oracle FAIL to the referee, whose
# launch fails on a line carrying a secret-store reference. The loop stops,
# the repo escalates, and no surface but the raw log carries the reference.
case_f_tick() {
  quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
  budget_gate_dispatch() { return 0; }
  budget_ensure_window() { return 0; }
  budget_check_caps() { return 0; }
  commit_state_branch() { return 0; }
  quota_write_repo_state() { return 0; }
  local i p pending
  export AUTOMETTA_ESCALATIONS="$scratch/$case_name/escalations"
  mkdir -p "$AUTOMETTA_ESCALATIONS"
  fixture tick
  printf '%s' $'op-fetch: error: unexpected argument \'CLAUDE_CODE_OAUTH_TOKEN=op://LeakVault/LeakItem/credential\' (expected NAME=op://..., --pass VAR, or --)\n' \
    >"$scratch/$case_name/log-text"
  export STUB_LOG_TEXT="$scratch/$case_name/log-text"
  for ((i = 1; i <= 8; i++)); do
    ( set -e; _process_repo_locked "$repo" "" ) >>"$scratch/$case_name/tick.log" 2>&1 || die "(f) a fire exited non-zero: $(tail -n 1 "$scratch/$case_name/tick.log")"
    escalations_scan "$repo" >>"$scratch/$case_name/tick.log" 2>&1 || true
    p="$(field '.referee_pid // ""')"
    if [[ -n "$p" && "$p" != null ]]; then
      for _ in $(seq 1 75); do kill -0 "$p" 2>/dev/null || break; sleep 0.2; done
    fi
    [[ -z "$(field '.referee_exit // ""')" ]] || break
  done
  yq -o=json ".stages[] | select(.id == \"$stage\") | .referee_exit" "$yaml" | jq -e --arg want "$bare: CLI usage error" '. == {round:1, reason:$want}' >/dev/null 2>&1 \
    || die "(f) the tick path did not record referee_exit {round:1, reason:'$bare: CLI usage error'}: $(yq -o=json -I=0 ".stages[] | select(.id == \"$stage\") | .referee_exit" "$yaml")"
  for ((i = 1; i <= 3; i++)); do
    ( set -e; _process_repo_locked "$repo" "" ) >>"$scratch/$case_name/tick.log" 2>&1 || true
    escalations_scan "$repo" >>"$scratch/$case_name/tick.log" 2>&1 || true
  done
  pending="$(find "$AUTOMETTA_ESCALATIONS/pending" -type f -name "*-$stage-*" 2>/dev/null | wc -l | tr -d ' ')"
  (( pending > 0 )) || die "(f) the stopped stage raised no escalation, so the sweep would prove nothing"
  [[ "$(jq -r .halted "$repo/state/budget.json")" == false ]] || die "(f) the repo halted on a referee launch fault"
  swept "(f)" "op://" LeakVault LeakItem
  ! grep -qF -- "op://" "$scratch/$case_name/tick.log" || die "(f) the tick log quotes the secret-store reference"
}

all_cases=(a-resolve b-redact c-unrecognised d-long e-late f-tick g-labels h-ruled)
selected=()
for name in "${all_cases[@]}"; do
  if [[ -z "$only" || "$name" == "$only" || "${name%%-*}" == "$only" ]]; then selected+=("$name"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for name in "${selected[@]}"; do
  mkdir -p "$scratch/$name"
  set +e
  ( set -e; case_name="$name"; "case_${name//-/_}" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
  fi
done
(( ${#reasons[@]} == 0 )) || fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
complete=false
(( ${#selected[@]} == ${#all_cases[@]} )) && complete=true
# AUTOMETTA-CONTRACT-END

if [[ "$complete" == true ]]; then
  printf 'PASS: 328-referee-missing-ruling-reason: a referee that exits without a ruling leaves one redacted reason (8 cases)\n'
else
  printf 'PASS (partial: %s): 328-referee-missing-ruling-reason\n' "${selected[*]}"
fi
