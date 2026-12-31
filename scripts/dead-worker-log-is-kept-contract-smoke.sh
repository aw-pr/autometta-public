#!/usr/bin/env bash
# A worker that dies without an envelope leaves its log behind when the tick
# retries it, and the retry is told where the dead worker's work is kept.
#
# Every case is a throwaway repository driven by whole fires (process_repo).
# The tick, the reaper, requeue-stage.sh and spawn-worker.sh are the real ones.
# claude, codex and op-fetch are stubs on PATH.
#
# Usage: dead-worker-log-is-kept-contract-smoke.sh [case|controls]
set -euo pipefail
IFS=$'\n\t'
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
cleanup() { chmod -R u+w "$scratch" 2>/dev/null || true; rm -rf "$scratch"; }
trap cleanup EXIT
fail() { printf 'FAIL: 499-dead-worker-log-is-kept: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/499-dead-worker-log-is-kept.md
only="${1:-}"
export HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/user/config" XDG_STATE_HOME="$scratch/user/state" CODEX_HOME="$scratch/user/codex"
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0
export AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$scratch/codex-transcripts" AUTOMETTA_CODEX_SESSIONS="$scratch/codex-sessions"
export AUTOMETTA_CLAUDE_PROJECTS_DIR="$HOME/.claude/projects" AI_QUOTA_DIR="$scratch/quota"
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
unset CLAUDE_CONFIG_DIR AUTOMETTA_SILENCE_KILL_SECONDS AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_DRAIN_FILE
mkdir -p "$HOME" "$AUTOMETTA_HOME/log" "$AUTOMETTA_HOME/subscribers" "$scratch/bin" "$scratch/codex-transcripts" "$scratch/codex-sessions"

cat >"$scratch/bin/op-fetch" <<'STUB'
#!/usr/bin/env bash
while [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done
shift
exec "$@"
STUB
# A worker that notes its prompt, does what the case asks and dies: no envelope.
cat >"$scratch/bin/worker" <<'STUB'
#!/usr/bin/env python3
import json, os, subprocess, sys
fix, args = os.environ["FIX"], sys.argv[1:]
prompt = args[args.index("-p") + 1] if "-p" in args else args[-1]
with open(fix + "/starts.jsonl", "a") as out:
    out.write(json.dumps({"prompt": prompt}) + "\n")
if "-C" in args:
    os.chdir(args[args.index("-C") + 1])
number = sum(1 for _ in open(fix + "/starts.jsonl"))
print("worker %d said this before it died\n" % number + "x" * 700, flush=True)
subprocess.run(["bash", "-eu", fix + "/act"], check=True)
sys.exit("fatal: worker %d lost its footing" % number)
STUB
cp "$scratch/bin/worker" "$scratch/bin/claude"
cp "$scratch/bin/worker" "$scratch/bin/codex"
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
chmod +x "$scratch/bin"/*
export PATH="$scratch/bin:$PATH"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

die() { printf '%s\n' "$1" >&2; exit 1; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; [[ ! -e "$FIX/quota-shut" ]]; }
probe_worker_quota() { [[ ! -e "$FIX/quota-shut" ]]; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
worker_admission_routes_ok() { return 0; }
commit_state_branch() { return 0; }
ensure_tmux_viewer() { return 0; }

stage=01-work
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
ago() { python3 -c 'import sys,datetime as d; print((d.datetime.now(d.timezone.utc)-d.timedelta(seconds=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"; }
row() { state_json "$yaml" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | $1"; }
set_row() { state_apply_json "$yaml" "(.stages[] | select(.id == \"$stage\")) |= ($1)"; }
starts() { grep -c . "$FIX/starts.jsonl" || true; }
prompt() { sed -n "$1p" "$FIX/starts.jsonl" | jq -r .prompt; }
kept() { ls -A "$repo/state/uat/$stage" 2>/dev/null | grep '^attempt-' || true; }
new_repo() { # name [worker]
  repo="$scratch/repos/$1" yaml="$scratch/repos/$1/state/state.yaml" work="$scratch/repos/$1-run-$stage"
  live="$repo/state/logs/$stage-worker.log" evidence="$repo/state/uat/$stage"
  export FIX="$scratch/fix/$1"
  mkdir -p "$repo/stage-cards" "$FIX"
  : >"$FIX/starts.jsonl"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\ncache/\n' >"$repo/.gitignore"
  printf 'seed\n' >"$repo/result.txt"
  printf '# Stage card 01: fixture\n\n## Metadata\n\n- **Worker:** %s\n- **Verifier:** %s\n\n## Deliverables\n\n1. `result.txt`\n\n## Budget\n\n- **Worker wall-clock:** 90 minutes\n- **Verifier wall-clock:** 30 minutes\n' \
    "${2:-$opus}" "$sol" >"$repo/stage-cards/$stage.md"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo"/state/{envelopes,verifiers,logs,active-agents,recent-agents}
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:900000000,clock_tick_cap:100000,clock_ticks_used:0,idle_ticks_used:0,consecutive_failure_cap:50,
    consecutive_failures:0,wall_clock_cap_seconds:864000,wall_clock_elapsed_seconds:0,halted:false}' >"$repo/state/budget.json"
  jq -n --arg id "$stage" --arg w "${2:-$opus}" --arg v "$sol" --arg now "$(ago 0)" '
    {version:1,current_stage:null,tick_count:0,last_tick_at:$now,stages:[{id:$id,status:"pending",
     worker:$w,verifier:$v,worker_pid:null,verifier_pid:null,verifier_attempts:0}]}' >"$yaml"
  printf 'printf "half done %%s\\n" "$(grep -c . "$FIX/starts.jsonl")" >result.txt\n' >"$FIX/act"
}
fire() {
  local rc
  set +e
  ( set -e; process_repo "$repo" "" ) >>"$FIX/fire.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$FIX/fire.log")"
}
# dies N: wait for the Nth worker, which must have started, to end. Keep a copy of its log.
dies() {
  local pid n=0
  pid="$(row .worker_pid)"
  [[ "$pid" != null ]] || die "worker $1 was not started ($(row .status)): $(tail -n 2 "$FIX/fire.log" | tr '\n' '|')"
  while kill -0 "$pid" 2>/dev/null; do
    n=$((n + 1)); (( n < 600 )) || die "setup: worker $1 did not exit"; sleep 0.1
  done
  [[ "$(starts)" == "$1" ]] || die "$(starts) workers started, not $1"
  # It ran for a while, so its exit is a death and not a dispatch fault.
  set_row ".started_at = \"$(ago $((3600 - 60 * $1)))\""
  cp "$live" "$FIX/log-$1"
  grep -q "worker $1 said this" "$FIX/log-$1" || die "setup: worker $1 wrote no log"
}
stalls() {
  fire
  [[ "$(row .status) $(row .stall_marker)" == "stalled worker_envelope_missing_after_exit" ]] || die "setup: the dead worker's stage is $(row .status) ($(row .stall_marker))"
}
first_death() { fire; dies 1; stalls; }
retried() { [[ "$(row .auto_retries)" == 1 && "$(starts)" == "$1" ]] || die "not retried (status $(row .status), $(starts) starts): $(grep 'automatic retry' "$FIX/fire.log" | tail -n 1)"; }
log_is() { # attempt file, worker number
  cmp -s "$evidence/$1" "$FIX/log-$2" || die "worker $2's log is not at state/uat/$stage/$1 (kept: $(kept | tr '\n' ' '))"
}
# The prompt is the first worker's with one line added, set off by blank lines
# or not: it names the commit once and says whose work that is and that nobody
# verified it.
names() { # prompt number, commit
  prompt "$1" >"$FIX/prompt-$1"; prompt 1 >"$FIX/prompt-1"
  python3 - "$FIX/prompt-1" "$FIX/prompt-$1" "$2" >&2 <<'PY' || exit 1
import os, sys
first, retry = (open(path).read() for path in sys.argv[1:3])
sha, size = sys.argv[3], len(retry) - len(first)
if sha not in retry:
    sys.exit("the retry's prompt does not name the preserved commit " + sha)
start = len(os.path.commonprefix([first, retry]))
added = [retry[at:at + size].strip() for at in range(start + 1) if first[at:] == retry[at + size:]] if size > 0 else []
added = [text for text in added if "\n" not in text and text.count(sha) == 1]
if not added:
    sys.exit("the retry's prompt changed in more than one added line")
if not any(all(word in text.lower() for word in ("previous worker", "unverified")) for text in added):
    sys.exit("the added line does not say that this is the previous worker's unverified work: " + added[0])
PY
}
silent() { [[ "$(prompt "$1")" == "$(prompt 1)" ]] || die "$2: $(diff <(prompt 1) <(prompt "$1") | grep '^[<>]' | head -n 2 | cut -c1-200)"; }

case_preserved() {
  new_repo preserved; first_death
  local pin; pin="$(row .wip_commit)"
  [[ "$(git -C "$repo" show "$pin:result.txt")" == 'half done 1' ]] || die "setup: the work was not preserved"
  fire; dies 2; retried 2
  log_is attempt-1/worker.log 1
  names 2 "$pin"
  grep 'automatic retry 1' "$FIX/fire.log" | grep -F "$pin" | grep -Fq "state/uat/$stage/attempt-1/worker.log" || die "the retry's log line does not name the commit and the kept log"
  grep -q "worker 2 said this" "$live" && ! grep -q "worker 1 said this" "$live" || die "the retry did not get a log of its own"
  [[ "$(jq .consecutive_failures "$repo/state/budget.json")" == 1 ]] || die "the retry moved the failure count"
}
case_codex() {
  new_repo codex "$sol"; first_death; local pin; pin="$(row .wip_commit)"; [[ "$pin" =~ ^[0-9a-f]{40}$ ]] || die "setup: nothing was preserved"
  fire; dies 2; retried 2; log_is attempt-1/worker.log 1; names 2 "$pin"
}
case_clean_tree() {
  new_repo clean; : >"$FIX/act"; first_death
  [[ "$(row '.wip_commit // ""')" == "" ]] || die "setup: a clean tree was preserved"
  fire; dies 2; retried 2; log_is attempt-1/worker.log 1
  silent 2 "nothing was preserved, yet the prompt changed"
  grep 'automatic retry 1' "$FIX/fire.log" | grep -q 'preserved commit none' || die "the retry's log line does not say that no commit was kept"
}
# An operator requeues after two deaths. The third worker leaves nothing.
case_later_attempts() {
  new_repo later; first_death; fire; dies 2; stalls
  local second third; second="$(row .wip_commit)"
  fire; fire
  [[ "$(starts)" == 2 && "$(row .status)" == stalled ]] || die "a second death was retried ($(starts) starts, $(row .status))"
  cmp -s "$live" "$FIX/log-2" && [[ "$(kept)" == attempt-1 ]] || die "a death with no retry moved its log (kept: $(kept | tr '\n' ' '))"
  "$root/scripts/requeue-stage.sh" "$repo" "$stage" >>"$FIX/fire.log" 2>&1 || die "setup: the operator's requeue was refused"
  fire; dies 3
  silent 3 "an operator's requeue named a commit"
  : >"$repo/state/cost-log.jsonl" # the number comes from the starts, not from what they cost
  printf '{"half a line' >>"$evidence/attempts.jsonl"
  stalls; third="$(row .wip_commit)"; [[ "$third" != "$second" ]] || die "setup: the third worker's work was not preserved"
  fire; dies 4; retried 4
  log_is attempt-3/worker.log 3; log_is attempt-1/worker.log 1
  names 4 "$third"
}
case_older_commit() {
  new_repo older; first_death; fire; dies 2; stalls
  "$root/scripts/requeue-stage.sh" "$repo" "$stage" >>"$FIX/fire.log" 2>&1 || die "setup: the operator's requeue was refused"
  : >"$FIX/act"; fire; dies 3; stalls
  [[ "$(row '.wip_commit // ""')" != "" ]] || die "setup: the older commit is no longer on record"
  fire; dies 4; retried 4; log_is attempt-3/worker.log 3
  silent 4 "the third worker left nothing, yet its retry was sent to an older attempt"
}
case_no_log() {
  new_repo nolog; first_death; local pin; pin="$(row .wip_commit)"; rm "$live"
  fire; dies 2; retried 2; names 2 "$pin"
  [[ -z "$(find "$evidence" -name 'worker*.log')" ]] || die "a log was made up for a worker that left none"
}
case_copy_fails() {
  new_repo fails; first_death
  mkdir -p "$evidence/attempt-1"; chmod 555 "$evidence/attempt-1"
  fire; fire
  [[ "$(starts)" == 1 && "$(row .status)" == stalled && "$(row '.auto_retries // 0')" == 0 ]] || die "the retry went ahead without the log ($(row .status), $(starts) starts)"
  cmp -s "$live" "$FIX/log-1" || die "the live log is gone and no copy was made"
  grep 'automatic retry' "$FIX/fire.log" | grep -Fq "$stage-worker.log" || die "nothing says that the log could not be kept"
  chmod 755 "$evidence/attempt-1"
  [[ -z "$(kept | grep -v '^attempt-1$')" && -z "$(ls -A "$evidence/attempt-1")" ]] || die "a failed copy left something behind"
  fire; dies 2; retried 2; log_is attempt-1/worker.log 1
}
# No file may grow past one megabyte during the fire, and the log is three.
case_copy_cut_short() {
  new_repo cut_short; first_death
  python3 -c 'print("y" * 3000000)' >>"$live"; cp "$live" "$FIX/log-1"
  ( ulimit -f 2048; trap '' XFSZ; fire )
  [[ "$(starts)" == 1 && "$(row .status)" == stalled && "$(row '.auto_retries // 0')" == 0 ]] || die "the retry went ahead on half a copy ($(row .status), $(starts) starts)"
  cmp -s "$live" "$FIX/log-1" || die "the live log is gone and its copy is not whole"
  [[ -z "$(ls -A "$evidence/attempt-1" 2>/dev/null)" ]] || die "a copy cut short left $(ls -A "$evidence/attempt-1" | tr '\n' ' ')"
  fire; dies 2; retried 2; log_is attempt-1/worker.log 1
}
case_earlier_evidence() {
  new_repo earlier; first_death
  mkdir -p "$evidence/attempt-1"; printf 'kept by a chat\n' >"$evidence/attempt-1/worker.log"
  fire; dies 2; retried 2
  [[ "$(cat "$evidence/attempt-1/worker.log")" == 'kept by a chat' ]] || die "earlier evidence was overwritten"
  log_is attempt-1/worker-2.log 1
}
case_two_earlier() {
  new_repo two_earlier; first_death
  mkdir -p "$evidence/attempt-1"; printf 'one\n' >"$evidence/attempt-1/worker.log"; printf 'two\n' >"$evidence/attempt-1/worker-2.log"
  fire; dies 2; retried 2; log_is attempt-1/worker-3.log 1
  [[ "$(cat "$evidence/attempt-1/worker.log" "$evidence/attempt-1/worker-2.log" | tr '\n' ' ')" == 'one two ' ]] || die "earlier evidence was overwritten"
}
case_no_starts_on_record() {
  new_repo no_starts; first_death; rm -f "$evidence/attempts.jsonl"
  fire; dies 2; retried 2; log_is attempt-1/worker.log 1
}
case_unreadable_ledger() {
  new_repo bad_ledger; first_death; rm "$evidence/attempts.jsonl"; mkdir "$evidence/attempts.jsonl"
  fire; [[ -f "$evidence/attempt-1/worker.log" ]] || die "an unreadable ledger lost the log ($(row .status)): $(tail -n 2 "$FIX/fire.log" | tr '\n' '|')"
  log_is attempt-1/worker.log 1; [[ "$(row .auto_retries)" == 1 ]] || die "an unreadable ledger held the retry"
}
# The requeue refuses while an ignored file would be lost, fire after fire.
case_refused_requeue() {
  new_repo refused; first_death
  set_row 'del(.wip_commit, .wip_branch, .wip_worker_started_at)'
  for _ in 1 2; do
    # The first fire reaped the run worktree. This one was left with nothing but an ignored file.
    git -C "$repo" worktree remove --force "$work" 2>/dev/null || true
    git -C "$repo" worktree prune; git -C "$repo" worktree add -q -B "autometta/$stage" "$work" dev || die "setup: no run worktree"
    mkdir -p "$work/cache"; printf 'x\n' >"$work/cache/x"
    fire; [[ "$(starts)" == 1 && "$(row .status)" == stalled ]] || die "setup: the requeue was not refused ($(row .status), $(starts) starts)"
  done
  [[ "$(cd "$evidence" && ls -A attempt-1)" == worker.log ]] || die "repeated refusals left $(ls -A "$evidence/attempt-1" 2>/dev/null | tr '\n' ' ')"
  log_is attempt-1/worker.log 1
}
case_held_dispatch() {
  new_repo held; first_death; local pin; pin="$(row .wip_commit)"
  : >"$FIX/quota-shut"; fire; fire
  [[ "$(starts)" == 1 && "$(row .status)" == pending ]] || die "setup: the shut gate left the stage $(row .status) with $(starts) starts"
  rm "$FIX/quota-shut"; fire; dies 2; names 2 "$pin"; log_is attempt-1/worker.log 1
}
case_state_is_valid() {
  new_repo valid; first_death; : >"$FIX/quota-shut"; fire
  local key
  while IFS= read -r key; do
    jq -e --arg k "$key" '[.. | objects | select(has("auto_retries")) | has($k)] | any' "$root/schemas/state.yaml.json" >/dev/null || die "stage field $key is not in the state schema"
  done < <(state_json "$yaml" | jq -r '.stages[0] | keys[]')
}

risks=(preserved codex clean-tree later-attempts older-commit no-log copy-fails copy-cut-short earlier-evidence two-earlier no-starts-on-record unreadable-ledger refused-requeue held-dispatch)
controls=(state-is-valid)
selected=()
for one in "${risks[@]}" "${controls[@]}"; do
  if [[ -z "$only" || "$one" == "$only" || ( "$only" == controls && "$one" == state-is-valid ) ]]; then selected+=("$one"); fi
done
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
failures=0
for one in "${selected[@]}"; do
  set +e
  ( set -e; "case_${one//-/_}" ) >/dev/null 2>"$scratch/$one.err"
  rc=$?
  set -e
  if (( rc == 0 )); then printf 'ok: %s\n' "$one"; else failures=$((failures + 1)); printf 'FAIL: 499-dead-worker-log-is-kept: %s: %s\n' "$one" "$(grep -v '^[[:space:]]*$' "$scratch/$one.err" | tail -n 1)" >&2; fi
done
(( failures == 0 )) || fail "$failures of ${#selected[@]} cases failed"
# AUTOMETTA-CONTRACT-END

printf 'PASS: a dead worker leaves its log, and the retry knows where its work is\n'
