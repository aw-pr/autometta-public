#!/usr/bin/env bash
# Frozen contract for stage card 207. Every worker start, verifier start,
# verdict, requeue and fixer round leaves one append-only line in
# state/uat/<stage>/attempts.jsonl; a landing commit carries the stage's
# cache-inclusive token total and estimated cost across every attempt, in its
# trailers, in a measured fact and in a landed ledger line; the aggregator
# carries the derived figures; a backfill rebuilds the record from the cost
# log. Every case builds its own throwaway repo under one temporary directory.
#
# Usage: attempt-ledger-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_ACTOR=chat-207
export TMPDIR="$scratch/tmp" HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_ESCALATIONS" "$TMPDIR" "$HOME"

fail() { printf 'FAIL: 207-attempt-ledger: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/207-attempt-ledger.md
lib="$root/scripts/lib/attempt_ledger.py"
wid="GPT-6.2 Sol <gpt-6-2-sol@local>"
vid="Claude Opus 5.5 <claude-opus-5-5@local>"
oid="Claude Opus 5.5 <claude-opus-5-5@local>"
stage=60-ledger-fixture

new_repo() {
  repo="$scratch/$1"; yaml="$repo/state/state.yaml"; ledger="$repo/state/uat/$stage/attempts.jsonl"
  mkdir -p "$repo/state/verifiers" "$repo/state/logs" "$repo/stage-cards" "$repo/memory"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.email smoke@local; git -C "$repo" config user.name smoke
  git -C "$repo" config commit.gpgsign false
  printf 'state/**\n' >"$repo/.gitignore"; : >"$repo/memory/facts.jsonl"
  printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** %s\n- **Worker:** %s\n- **Verifier:** %s\n- **Recovery attempts:** 10\n- **Recovery attempt:** 1\n' \
    "$stage" "$oid" "$wid" "$vid" >"$repo/stage-cards/$stage.md"
  git -C "$repo" add -A; git -C "$repo" commit -qm seed
  printf '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,"clock_tick_cap":400,"clock_ticks_used":1,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false,"window_started_at":"2026-11-30"}\n' >"$repo/state/budget.json"
  cat >"$yaml" <<YAML
version: 1
current_stage: $stage
stages:
  - id: $stage
    status: in_progress
    worker: "$wid"
    verifier: "$vid"
    base_branch: dev
    run_id: run-20261130-100000
    started_at: "2026-11-30T10:00:00Z"
    verifier_artefact: state/verifiers/$stage.json
    verifier_attempts: 2
    worker_tokens: 900000
    tokens: 1300000
YAML
}

row() { # stage role total cost result
  jq -nc --arg s "$1" --arg r "$2" --argjson t "$3" --argjson c "$4" --arg res "$5" \
    '{ts:"2026-11-30T10:00:00Z", stage_id:$s, role:$r, identity:"x <x@local>", total_tokens:$t, cost_usd_est:$c, result:$res}' \
    >>"$repo/state/cost-log.jsonl"
}

# Three worker rows (one total-only), three verifier rows (one unread), one
# fixer row and another stage's row: 4200000 tokens, 3.00 USD, 1 unread, 2 unpriced.
spend_rows() {
  row "$stage" worker 1000000 1.00 fail; row "$stage" verifier 500000 0.50 fail
  row "$stage" fixer 200000 0.20 pass;   row "$stage" worker 1200000 null fail
  row "$stage" verifier null null fail;  row "$stage" worker 900000 0.90 pass
  row "$stage" verifier 400000 0.40 pass; row 61-other-stage worker 9999999 9.99 pass
}

settle() { # artefact-json pass|fail
  printf '%s\n' "$1" >"$repo/state/verifiers/$stage.json"
  ( source "$root/scripts/tick.sh"
    if [[ "$2" == pass ]]; then
      wt="$(ensure_run_worktree "$repo" "$stage" dev)"; printf 'deliverable\n' >"$wt/out.txt"
    fi
    settle_verifier_verdict "$repo" "$yaml" "$stage" "state/verifiers/$stage.json" "" "$2"
  ) >>"$scratch/settle.log" 2>&1 || true
}

field() { yq -r ".stages[] | select(.id == \"$stage\") | .$1" "$yaml"; }
lines() { [[ -f "$ledger" ]] && jq -c . "$ledger" 2>/dev/null || true; }
landing() {
  new_repo "$1"; spend_rows
  settle "{\"overall\":\"PASS\",\"stage_id\":\"$stage\",\"headline\":\"ledger fixture\"}" pass
  commit="$(field commit)"; [[ -n "$commit" && "$commit" != null ]] || commit=dev
  message="$(git -C "$repo" log -1 --format=%B "$commit")"
}
ev() { jq -nc "$1" ; }
append() { python3 "$lib" append "$repo" "$1" "$2" >/dev/null 2>&1 || fail "append refused $2"; }

case_register() {
  new_repo register; local card="$repo/stage-cards/$stage.md" n
  "$root/scripts/register-agent.sh" "$repo" 41001 worker codex "$wid" "$card" "$repo/state/logs/$stage-worker.log" 600 >/dev/null 2>&1
  AUTOMETTA_PANEL_MEMBER=1 "$root/scripts/register-agent.sh" "$repo" 41002 verifier claude "$vid" "$card" "$repo/state/logs/$stage-verifier.log" 600 >/dev/null 2>&1
  [[ -s "$ledger" ]] || fail "(register) registering a worker and a verifier wrote no ledger"
  sleep 1.2
  "$root/scripts/register-agent.sh" "$repo" 41001 worker codex "$wid" "$card" "$repo/state/logs/$stage-worker.log" 600 >/dev/null 2>&1
  n="$(lines | wc -l | tr -d ' ')"; [[ "$n" == 3 ]] || fail "(register) a later start under a reused pid did not append its own line ($n lines)"
  lines | jq -se '.[2].event == "worker_started" and .[2].attempt == 2 and .[2].key != .[0].key' >/dev/null \
    || fail "(register) the start under a reused pid is not a second worker_started with attempt 2 and its own key"
  lines | jq -se --arg w "$wid" --arg v "$vid" '.[0].event == "worker_started" and .[0].seq == 1 and .[0].attempt == 1
    and .[0].identity == $w and .[0].source == "live" and .[0].v == 1 and .[1].event == "verifier_started"
    and .[1].seq == 2 and .[1].identity == $v and (.[1].key | length > 0)' >/dev/null || fail "(register) lines are not worker_started then verifier_started as the card defines"
  lines | jq -se '[.. | strings | select(startswith("/"))] | length == 0' >/dev/null || fail "(register) a ledger line holds an absolute path"
}

case_verdict() {
  new_repo verdict; local art sha
  art="{\"overall\":\"FAIL\",\"stage_id\":\"$stage\",\"criteria\":[{\"id\":\"1\",\"verdict\":\"PASS\"},{\"id\":\"2\",\"verdict\":\"FAIL\",\"failure_class\":\"implementation\"}]}"
  settle "$art" fail; settle "$art" fail
  sha="$(shasum -a 256 <"$repo/state/verifiers/$stage.json" | cut -d' ' -f1)"
  [[ "$(lines | jq -c 'select(.event == "verdict")' | wc -l | tr -d ' ')" == 1 ]] || fail "(verdict) settling one FAIL artefact twice did not leave exactly one verdict line"
  lines | jq -se --arg sha "$sha" --arg v "$vid" 'map(select(.event == "verdict"))[0] | .verdict == "FAIL" and .report_sha256 == $sha
    and .verifier == $v and (.failed | length == 1) and .failed[0].id == "2" and .failed[0].failure_class == "implementation"' >/dev/null \
    || fail "(verdict) the verdict line does not carry FAIL, the failed criterion with its class and the artefact sha256"
  [[ "$(field status)" == verifier_failed ]] || fail "(verdict) the stage does not read verifier_failed"
}

case_land_trailer() {
  landing land-trailer
  grep -qxF 'Autometta-Tokens: 4200000+ (3 attempts, 1 fixer round, 1 unread)' <<<"$message" \
    || fail "(land-trailer) the landing commit has no 'Autometta-Tokens: 4200000+ (3 attempts, 1 fixer round, 1 unread)'"
  grep -qxF 'Autometta-Cost-Est: 3.00+ USD (2 unpriced)' <<<"$message" || fail "(land-trailer) the landing commit has no 'Autometta-Cost-Est: 3.00+ USD (2 unpriced)'"
}

case_land_kept() {
  landing land-kept
  [[ "$(git -C "$repo" log -1 --format='%an <%ae>' "$commit")" == "$wid" ]] || fail "(land-kept) the landing commit is not authored by the worker"
  for t in "Co-Authored-By: $oid" "Co-Authored-By: $vid" "Autometta-Orchestrator: $oid" "Autometta-Worker: $wid" "Autometta-Verifier: $vid"; do
    grep -qxF "$t" <<<"$message" || fail "(land-kept) the landing commit lost '$t'"
  done
}

case_land_fact() {
  landing land-fact; local facts
  facts="$(git -C "$repo" show "$commit:memory/facts.jsonl" 2>/dev/null || true)"
  for o in 'total_tokens=4200000+' 'cost_usd_est=3.00+'; do
    jq -se --arg s "$stage" --arg o "$o" 'any(.[]; .predicate == "measured" and .subject == $s and .object == $o)' <<<"$facts" >/dev/null 2>&1 \
      || fail "(land-fact) the landing commit's facts hold no measured $o for the stage"
  done
}

case_land_ledger() {
  landing land-ledger
  lines | jq -se --arg c "$(git -C "$repo" rev-parse "$commit")" 'last | .event == "landed" and .commit == $c and .total_tokens == 4200000
    and .attempts == 3 and .fixer_rounds == 1 and .unread_rows == 1 and (.by_role | has("worker") and has("verifier") and has("fixer"))' >/dev/null 2>&1 \
    || fail "(land-ledger) the ledger does not end with a landed line carrying the commit and the total"
}

case_land_unwritable() {
  new_repo land-unwritable; spend_rows
  mkdir -p "$repo/state/uat"; printf 'not a directory\n' >"$repo/state/uat/$stage"
  settle "{\"overall\":\"PASS\",\"stage_id\":\"$stage\",\"headline\":\"ledger fixture\"}" pass
  [[ "$(field status)" == completed ]] || fail "(land-unwritable) with the ledger unwritable the stage is not completed"
  commit="$(field commit)"; [[ -n "$commit" && "$commit" != null ]] || commit=dev
  git -C "$repo" log -1 --format=%B "$commit" | grep -q '^Autometta-Tokens: 4200000+' || fail "(land-unwritable) with the ledger unwritable the landing commit lost the token trailer"
}

# A candidate already committed in the run worktree (a reassessed or collected
# fixer candidate) lands as it is: no trailer is added and it is not rewritten;
# its total goes on the landed line and the measured facts wait in the spool.
case_land_committed() {
  new_repo land-committed; spend_rows; local cand wt
  wt="$( source "$root/scripts/tick.sh"; ensure_run_worktree "$repo" "$stage" dev 2>/dev/null )"
  printf 'deliverable\n' >"$wt/out.txt"
  git -C "$wt" add out.txt; git -C "$wt" -c user.name=w -c user.email=w@local commit -qm "candidate"
  cand="$(git -C "$wt" rev-parse HEAD)"
  ( source "$root/scripts/tick.sh"; printf '{"overall":"PASS","stage_id":"%s"}\n' "$stage" >"$repo/state/verifiers/$stage.json"
    settle_verifier_verdict "$repo" "$yaml" "$stage" "state/verifiers/$stage.json" "" pass ) >>"$scratch/settle.log" 2>&1 || true
  [[ "$(field status)" == completed ]] || fail "(land-committed) the committed candidate did not land"
  git -C "$repo" cat-file -e "$cand^{commit}" && [[ "$(git -C "$repo" log -1 --format=%B "$cand")" == candidate* ]] || fail "(land-committed) the candidate commit is gone"
  git -C "$repo" log --format=%B dev | grep -q '^Autometta-Tokens:' && fail "(land-committed) an already-committed candidate was given a token trailer"
  lines | jq -se --arg c "$cand" 'last | .event == "landed" and .commit == $c and .total_tokens == 4200000 and .unread_rows == 1' >/dev/null 2>&1 \
    || fail "(land-committed) the ledger does not end with a landed line carrying the candidate and the total"
  jq -se --arg s "$stage" 'any(.[]; .predicate == "measured" and .subject == $s and .object == "total_tokens=4200000+")' "$repo/state/facts-pending.jsonl" >/dev/null 2>&1 \
    || fail "(land-committed) no measured total_tokens fact waits in state/facts-pending.jsonl"
}

# A subscriber without memory/ has not adopted the fact ledger. Its landing
# still records tokens, but no fact line in the commit, the checkout or the spool.
noadopt_landing() { # case name [candidate already committed]
  new_repo "$1"; spend_rows; local wt
  git -C "$repo" rm -rq memory; git -C "$repo" commit -q --amend --no-edit
  [[ ! -e "$repo/memory" ]] || fail "($1) the fixture still has memory/"
  if [[ -n "${2:-}" ]]; then
    wt="$( source "$root/scripts/tick.sh"; ensure_run_worktree "$repo" "$stage" dev 2>/dev/null )"
    printf 'candidate\n' >"$wt/candidate.txt"
    git -C "$wt" add candidate.txt; git -C "$wt" commit -qm candidate
    printf '{"overall":"PASS","stage_id":"%s"}\n' "$stage" >"$repo/state/verifiers/$stage.json"
    ( source "$root/scripts/tick.sh"
      settle_verifier_verdict "$repo" "$yaml" "$stage" "state/verifiers/$stage.json" "" pass ) >>"$scratch/settle.log" 2>&1 || true
  else
    settle "{\"overall\":\"PASS\",\"stage_id\":\"$stage\",\"headline\":\"ledger fixture\"}" pass
  fi
  [[ "$(field status)" == completed && "$(field commit)" == "$(git -C "$repo" rev-parse dev)" ]] || fail "($1) the stage did not land"
  lines | jq -se --arg c "$(field commit)" 'map(select(.event == "landed")) | length == 1 and .[0].commit == $c and .[0].total_tokens == 4200000' >/dev/null 2>&1 \
    || fail "($1) the attempt ledger does not hold one landed line with the total"
  [[ -z "$(git -C "$repo" ls-tree -r --name-only dev -- memory)" ]] || fail "($1) the landing commit created memory/ in a repo that has not adopted it"
  [[ ! -e "$repo/memory" ]] || fail "($1) the landing created memory/ in the checkout"
  [[ ! -s "$repo/state/facts-pending.jsonl" ]] || fail "($1) the landing left a fact in state/facts-pending.jsonl"
}

case_noadopt_diff() {
  noadopt_landing noadopt-diff
  git -C "$repo" log -1 --format=%B dev | grep -q '^Autometta-Tokens: 4200000+' || fail "(noadopt-diff) the landing commit lost the token trailer"
}

case_noadopt_committed() { noadopt_landing noadopt-committed committed; }

requeue_fixture() {
  new_repo "$1"
  yq -i "(.stages[] | select(.id == \"$stage\")).status = \"verifier_failed\" | .current_stage = null" "$yaml"
  mkdir -p "$(dirname "$ledger")"
  printf '%s\n' "{\"v\":1,\"seq\":1,\"ts\":\"2026-11-30T10:00:00Z\",\"stage\":\"$stage\",\"event\":\"worker_started\",\"attempt\":1,\"source\":\"live\",\"key\":\"worker_started:7\",\"identity\":\"w\",\"family\":\"codex\",\"pid\":7,\"started_at\":\"2026-11-30T10:00:00Z\"}" \
    "{\"v\":1,\"seq\":2,\"ts\":\"2026-11-30T11:00:00Z\",\"stage\":\"$stage\",\"event\":\"verdict\",\"attempt\":1,\"source\":\"live\",\"key\":\"verdict:ab\",\"verdict\":\"FAIL\",\"verifier\":\"v\",\"failed\":[],\"report_sha256\":\"ab\"}" >"$ledger"
  cp "$ledger" "$scratch/$1.before"
  bash "$root/scripts/requeue-stage.sh" "$repo" "$stage" >/dev/null 2>&1 || true
}

case_requeue() {
  requeue_fixture requeue; local size
  [[ -f "$ledger" ]] || fail "(requeue) requeue-stage.sh removed attempts.jsonl"
  size="$(wc -c <"$scratch/requeue.before" | tr -d ' ')"
  head -c "$size" "$ledger" | cmp -s - "$scratch/requeue.before" || fail "(requeue) requeue-stage.sh changed the existing ledger lines"
  tail -c "+$((size + 1))" "$ledger" | jq -se 'length == 1 and .[0].event == "requeued" and .[0].by == "chat-207" and .[0].seq == 3' >/dev/null 2>&1 \
    || fail "(requeue) requeue-stage.sh did not append exactly one requeued line with by from AUTOMETTA_ACTOR"
}

case_requeue_reset() {
  requeue_fixture requeue-reset
  [[ "$(field verifier_attempts)" == 0 && "$(field worker_tokens)" == 0 && "$(field tokens)" == 0 ]] \
    || fail "(requeue-reset) the requeue no longer zeroes verifier_attempts and the token counters"
}

case_torn() {
  new_repo torn; mkdir -p "$(dirname "$ledger")"
  printf '%s\n' "{\"v\":1,\"seq\":1,\"ts\":\"2026-11-30T10:00:00Z\",\"stage\":\"$stage\",\"event\":\"requeued\",\"attempt\":0,\"source\":\"live\",\"key\":\"k1\",\"by\":\"a\"}" \
    "{\"v\":1,\"seq\":2,\"ts\":\"2026-11-30T10:01:00Z\",\"stage\":\"$stage\",\"event\":\"requeued\",\"attempt\":0,\"source\":\"live\",\"key\":\"k2\",\"by\":\"a\"}" >"$ledger"
  printf '{"v":1,"seq":3,"st' >>"$ledger"
  [[ "$(python3 "$lib" read "$repo" "$stage" 2>/dev/null | jq -c . | wc -l | tr -d ' ')" == 2 ]] || fail "(torn) read did not return the two complete lines of a torn ledger"
  append "$stage" '{"event":"requeued","by":"b","key":"k3"}'
  append "$stage" '{"event":"requeued","by":"c","key":"k3"}'
  python3 "$lib" read "$repo" "$stage" 2>/dev/null | jq -se 'length == 3 and .[2].seq == 3 and .[2].key == "k3"' >/dev/null 2>&1 \
    || fail "(torn) the append after a torn line is not a new parseable line with seq 3, or a repeated key appended twice"
}

case_summarise() {
  new_repo summarise; local out
  append "$stage" '{"event":"worker_started","identity":"w","family":"codex","pid":1,"started_at":"2026-11-30T10:00:00Z","key":"worker_started:1"}'
  append "$stage" '{"event":"verdict","verdict":"FAIL","verifier":"v","failed":[],"report_sha256":"a1","key":"verdict:a1"}'
  append "$stage" '{"event":"worker_started","identity":"w","family":"codex","pid":2,"started_at":"2026-11-30T11:00:00Z","key":"worker_started:2"}'
  append "$stage" '{"event":"verdict","verdict":"FAIL","verifier":"v","failed":[],"report_sha256":"a2","key":"verdict:a2"}'
  append "$stage" '{"event":"worker_started","identity":"w","family":"codex","pid":3,"started_at":"2026-11-30T12:00:00Z","key":"worker_started:3"}'
  append "$stage" '{"event":"fixer_round","round":1,"fixer":"w","started_at":"2026-11-30T12:30:00Z","outcome":"fixed","result":"pass","candidate":null,"accepted":true,"key":"fixer_round:1:2026-11-30T12:30:00Z"}'
  append "$stage" '{"event":"verdict","verdict":"PASS","verifier":"v","failed":[],"report_sha256":"a3","key":"verdict:a3"}'
  append 61-no-card '{"event":"worker_started","identity":"w","family":"codex","pid":4,"started_at":"2026-11-30T10:00:00Z","key":"worker_started:4"}'
  row "$stage" worker 700 0.07 pass
  lines | jq -se 'map(select(.event == "fixer_round"))[0].attempt == 3' >/dev/null || fail "(summarise) a fixer round changed the attempt number"
  out="$(python3 "$lib" summarise "$repo" "$stage" 61-no-card 62-nothing 2>/dev/null)" || fail "(summarise) summarise failed over three stages"
  jq -e --arg s "$stage" '.[$s].attempts_ledger | .attempts == 3 and .ceiling == 10 and .fixer_rounds == 1 and .sequence == ["F","F","P"] and .source == "live"' <<<"$out" >/dev/null 2>&1 \
    || fail "(summarise) the stage with three attempts, F F P and one fixer round is not summarised as the card defines"
  jq -e --arg s "$stage" '.[$s].stage_totals.tokens == 700 and .["61-no-card"].attempts_ledger.ceiling == null and .["61-no-card"].attempts_ledger.attempts == 1
    and .["62-nothing"].attempts_ledger == null and .["62-nothing"].stage_totals == null' <<<"$out" >/dev/null 2>&1 \
    || fail "(summarise) stage_totals, a missing card's ceiling or an empty stage's null keys are wrong"
}

case_aggregate() {
  new_repo aggregate; local out
  yq -i ".stages += [{\"id\":\"62-nothing\",\"status\":\"pending\",\"run_id\":\"run-20261130-100000\"}]" "$yaml"
  spend_rows
  append "$stage" '{"event":"worker_started","identity":"w","family":"codex","pid":1,"started_at":"2026-11-30T10:00:00Z","key":"worker_started:1"}'
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/aggregate.yaml"
  out="$("$root/scripts/aggregate-dashboard.sh" --repo "$repo" 2>/dev/null)" || fail "(aggregate) aggregate-dashboard.sh failed"
  jq -e --arg s "$stage" '(.stages[] | select(.id == $s)) | .attempts_ledger.attempts == 1 and .attempts_ledger.ceiling == 10
    and .stage_totals.tokens == 4200000 and .stage_totals.fixer_rounds == 1 and .verifier_attempts == 2' <<<"$out" >/dev/null 2>&1 \
    || fail "(aggregate) the stage row lacks attempts_ledger or stage_totals, or verifier_attempts moved"
  jq -e '(.stages[] | select(.id == "62-nothing")) | has("attempts_ledger") and .attempts_ledger == null and .stage_totals == null' <<<"$out" >/dev/null 2>&1 \
    || fail "(aggregate) a stage with no ledger and no cost rows does not carry null keys"
  jq -e '.current_run.run_totals | .tokens == 4200000 and .attempts == 3 and .fixer_rounds == 1 and .unread_rows == 1' <<<"$out" >/dev/null 2>&1 \
    || fail "(aggregate) current_run carries no run_totals summed over the run"
  jq -e '.verifier_attempt_cap == 3' <<<"$out" >/dev/null 2>&1 || fail "(aggregate) verifier_attempt_cap moved"
}

case_trailers_clean() {
  new_repo trailers-clean; local out
  row "$stage" worker 900000 0.90 pass; row "$stage" verifier 400000 0.40 pass
  out="$(python3 "$lib" trailers "$repo" "$stage" 2>/dev/null)" || fail "(trailers-clean) trailers failed"
  [[ "$out" == $'Autometta-Tokens: 1300000 (1 attempt)\nAutometta-Cost-Est: 1.30 USD' ]] || fail "(trailers-clean) trailers printed '$out'"
  out="$(python3 "$lib" trailers "$repo" 64-no-rows 2>/dev/null)" || fail "(trailers-clean) trailers failed on a stage with no rows"
  [[ -z "$out" ]] || fail "(trailers-clean) a stage with no cost rows printed '$out'"
}

case_backfill() {
  new_repo backfill; local out old=65-old-stage sha=0123456789abcdef0123456789abcdef01234567 has
  yq -i ".stages += [{\"id\":\"$old\",\"status\":\"completed\",\"commit\":\"$sha\"}]" "$yaml"
  row "$old" worker 100 0.01 fail; row "$old" verifier 50 0.01 fail; row "$old" worker 100 0.01 fail
  row "$old" verifier 50 0.01 fail; row "$old" fixer 30 0.01 pass; row "$old" worker 100 0.01 pass
  row "$old" verifier 50 null aborted; row "$old" verifier 50 0.01 pass; row "$stage" worker 10 0.01 pass
  has="$repo/state/uat/$stage/attempts.jsonl"; mkdir -p "$(dirname "$has")"
  printf '%s\n' "{\"v\":1,\"seq\":1,\"ts\":\"2026-11-30T10:00:00Z\",\"stage\":\"$stage\",\"event\":\"requeued\",\"attempt\":0,\"source\":\"live\",\"key\":\"k\",\"by\":\"a\"}" >"$has"
  cp "$has" "$scratch/has.before"
  out="$(bash "$root/scripts/attempts.sh" backfill "$repo" 2>/dev/null)" || fail "(backfill) the dry run failed"
  [[ ! -e "$repo/state/uat/$old" ]] || fail "(backfill) the dry run wrote a file"
  jq -se --arg s "$old" --arg c "$sha" 'map(select(.stage == $s)) as $l | ($l | length > 0) and all($l[]; .source == "backfill")
    and ([$l[] | select(.event == "worker_started")] | length == 3) and ([$l[] | select(.event == "verifier_started")] | length == 4)
    and ([$l[] | select(.event == "verdict") | .verdict] == ["FAIL","FAIL","PASS"]) and ([$l[] | select(.event == "fixer_round")] | length == 1)
    and ($l | last | .event == "landed" and .commit == $c)' <<<"$out" >/dev/null 2>&1 \
    || fail "(backfill) the dry run did not print the stage's events from its cost rows as the card defines"
  jq -se --arg s "$stage" 'all(.[]; .stage != $s)' <<<"$out" >/dev/null 2>&1 || fail "(backfill) a stage that has a ledger was backfilled"
  bash "$root/scripts/attempts.sh" backfill "$repo" --write >/dev/null 2>&1 || fail "(backfill) --write failed"
  [[ -s "$repo/state/uat/$old/attempts.jsonl" ]] || fail "(backfill) --write created no ledger"
  cp "$repo/state/uat/$old/attempts.jsonl" "$scratch/old.first"
  bash "$root/scripts/attempts.sh" backfill "$repo" --write >/dev/null 2>&1 || true
  cmp -s "$repo/state/uat/$old/attempts.jsonl" "$scratch/old.first" || fail "(backfill) a second --write changed the backfilled ledger"
  cmp -s "$has" "$scratch/has.before" || fail "(backfill) --write touched a stage that already had a ledger"
}

cases=(register verdict land-trailer land-kept land-fact land-ledger land-unwritable land-committed noadopt-diff noadopt-committed requeue requeue-reset torn summarise aggregate trailers-clean backfill)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do [[ "$c" == "$1" || "$c" == "$1"-* ]] && selected+=("$c"); done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
if [[ ${#selected[@]} -eq ${#cases[@]} ]]; then
  printf 'PASS: 207-attempt-ledger: all %s cases\n' "${#cases[@]}"
else
  printf 'PASS: 207-attempt-ledger: cases %s\n' "${selected[*]}"
fi
