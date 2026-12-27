#!/usr/bin/env bash
# Frozen contract for stage card 392. A Claude worker stopped part way by a
# provider limit carries on in its own session, with its files as it left them,
# instead of starting the stage again. When it cannot, the stage starts afresh
# as before.
#
# Every case is a throwaway repository driven by whole fires (process_repo).
# The tick, the reaper, requeue-stage.sh and spawn-worker.sh are the real ones.
# claude, codex and op-fetch are stubs on PATH: the claude stub keeps a
# transcript per session id, as the CLI does, and refuses to resume an id it
# has no transcript for. The quota, network and route gates, the state-branch
# snapshot, the tmux viewer and the verifier's process are stood in for.
#
# Usage: limit-resume-contract-smoke.sh [case|controls]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 392-limit-resume: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/392-limit-resume.md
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
# One start: note the arguments, find or open the session, do what the case
# asked for in the current directory, spend tokens, then stop at a limit or end.
cat >"$scratch/bin/claude" <<'STUB'
#!/usr/bin/env python3
import datetime, json, os, re, subprocess, sys, uuid
fix = os.environ["FIX"]
args = sys.argv[1:]
with open(fix + "/starts.jsonl", "a") as out:
    out.write(json.dumps({"cwd": os.getcwd(), "args": args}) + "\n")
def value(flag):
    return args[args.index(flag) + 1] if flag in args else None
where = os.path.join(os.environ["HOME"], ".claude", "projects", re.sub(r"[^A-Za-z0-9]", "-", os.getcwd()))
session = value("--resume") or value("--session-id") or str(uuid.uuid4())
path = os.path.join(where, session + ".jsonl")
if value("--resume") and os.path.exists(fix + "/crash-resume"):
    sys.exit("the worker crashed")
if value("--resume") and (os.path.exists(fix + "/refuse-resume") or not os.path.exists(path)):
    sys.exit("No conversation found with session ID: " + session)
os.makedirs(where, exist_ok=True)
print(json.dumps({"type": "system", "subtype": "init", "session_id": session}), flush=True)
subprocess.run(["bash", "-eu", fix + "/act"], check=True)
tokens = int(open(fix + "/tokens").read())
now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with open(path, "a") as out:
    out.write(json.dumps({"type": "assistant", "timestamp": now, "requestId": str(uuid.uuid4()), "sessionId": session,
        "message": {"model": "claude-opus-5-6", "usage": {"input_tokens": tokens, "output_tokens": 0,
        "cache_creation_input_tokens": 0, "cache_read_input_tokens": 0}}}) + "\n")
with open(fix + "/sessions", "a") as out:
    out.write(session + "\n")
if os.path.exists(fix + "/limit"):
    print("You've hit your session limit")
    sys.exit(1)
STUB
cat >"$scratch/bin/codex" <<'STUB'
#!/usr/bin/env python3
import json, os, subprocess, sys
fix = os.environ["FIX"]
args = sys.argv[1:]
with open(fix + "/starts.jsonl", "a") as out:
    out.write(json.dumps({"cwd": os.getcwd(), "args": args}) + "\n")
print("session id: 0199aaaa-bbbb-7ccc-8ddd-eeeeffff0000", flush=True)
os.chdir(args[args.index("-C") + 1])
subprocess.run(["bash", "-eu", fix + "/act"], check=True)
print("ERROR: You've hit your usage limit.")
sys.exit(1)
STUB
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
chmod +x "$scratch/bin"/*
export PATH="$scratch/bin:$PATH"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

die() { printf '%s\n' "$1" >&2; exit 1; }
# A gate is shut by a file of its name. Hold and budget are otherwise the real ones.
eval "real_$(declare -f operator_hold_dispatch_gate)"
eval "real_$(declare -f budget_gate_dispatch)"
operator_hold_dispatch_gate() { [[ ! -e "$FIX/hold-shut" ]] && real_operator_hold_dispatch_gate "$@"; }
budget_gate_dispatch() { [[ ! -e "$FIX/budget-shut" ]] && real_budget_gate_dispatch "$@"; }
gui_battery_dispatch_gate() { [[ ! -e "$FIX/battery-shut" ]]; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; [[ ! -e "$FIX/quota-shut" ]]; }
probe_worker_quota() { [[ ! -e "$FIX/quota-shut" ]]; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=fixture; [[ ! -e "$FIX/network-shut" ]]; }
worker_admission_routes_ok() { [[ ! -e "$FIX/route-shut" ]]; }
commit_state_branch() { return 0; }
ensure_tmux_viewer() { return 0; }
spawn_verifier_for_stage() {
  printf 'start\n' >>"$FIX/verifier-starts"
  set_row '.verifier_pid = 99999999'
}

stage=01-work
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'
ago() { python3 -c 'import sys,datetime as d; print((d.datetime.now(d.timezone.utc)-d.timedelta(seconds=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"; }
row() { state_json "$yaml" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | $1"; }
set_row() { state_apply_json "$yaml" "(.stages[] | select(.id == \"$stage\")) |= ($1)"; }
starts() { grep -c . "$FIX/starts.jsonl" || true; }
# start N FILTER: the Nth start, counted from 1.
start() { sed -n "$1p" "$FIX/starts.jsonl" | jq -r "$2"; }
resumed() { start "$1" '.args as $a | ($a | index("--resume")) as $i | if $i then $a[$i + 1] else "" end'; }
session() { sed -n "$1p" "$FIX/sessions"; }

# new_repo NAME WORKER VERIFIER: one pending stage. The repo tracks a file
# under state/, as some subscribers do, and ignores one of its deliverables.
new_repo() {
  repo="$scratch/repos/$1"
  yaml="$repo/state/state.yaml"
  budget="$repo/state/budget.json"
  work="$scratch/repos/$1-run-$stage"
  export FIX="$scratch/fix/$1"
  mkdir -p "$repo/stage-cards" "$repo/state" "$repo/docs" "$FIX"
  : >"$FIX/starts.jsonl"
  : >"$FIX/verifier-starts"
  : >"$FIX/sessions"
  : >"$FIX/limit"
  printf '1000\n' >"$FIX/tokens"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  git -C "$repo" config commit.gpgsign false
  printf 'state/**\nout/\n' >"$repo/.gitignore"
  printf 'seed\n' | tee "$repo/result.txt" "$repo/old.txt" "$repo/state/README.md" >"$repo/docs/note.md"
  {
    printf '# Stage card 01: fixture\n\n## Metadata\n\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n- **Worker effort:** high\n' "$2" "$3"
    printf '\n## Deliverables\n\n1. `result.txt`\n2. `out/built.bin`\n'
    printf '\n## Budget\n\n- **Worker wall-clock:** 90 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$stage.md"
  git -C "$repo" add -A
  git -C "$repo" add -f state/README.md
  git -C "$repo" commit -qm seed
  cut="$(git -C "$repo" rev-parse HEAD)"
  mkdir -p "$repo"/state/{envelopes,verifiers,logs,active-agents,recent-agents}
  jq -n --arg day "$(date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:900000000,clock_tick_cap:100000,clock_ticks_used:0,idle_ticks_used:0,consecutive_failure_cap:50,
    consecutive_failures:0,wall_clock_cap_seconds:864000,wall_clock_elapsed_seconds:0,halted:false}' >"$budget"
  jq -n --arg id "$stage" --arg w "$2" --arg v "$3" --arg now "$(ago 0)" '
    {version:1,current_stage:null,tick_count:0,last_tick_at:$now,stages:[{id:$id,status:"pending",
     worker:$w,verifier:$v,worker_pid:null,verifier_pid:null,verifier_attempts:0}]}' >"$yaml"
}
act() { cat >"$FIX/act"; }
fires=0
# As process_repo is run by a real fire: errexit live, confined to a subshell.
fire() {
  local rc
  fires=$((fires + 1))
  set +e
  ( set -e; process_repo "$repo" "" ) >>"$FIX/fire.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "fire $fires exited $rc: $(tail -n 1 "$FIX/fire.log")"
}
unpause() { budget_write_atomic "$repo" 'del(.paused_until, .paused_reason)'; }
# launch N: a fire that must start the Nth worker; wait for it to exit.
launch() {
  local pid n=0
  unpause
  fire
  [[ "$(starts)" == "$1" || "$(row .worker_pid)" != null ]] || die "fire $fires started no worker: $(tail -n 2 "$FIX/fire.log" | head -n 1)"
  pid="$(row .worker_pid)"
  while kill -0 "$pid" 2>/dev/null; do
    n=$((n + 1))
    (( n < 300 )) || die "worker start $1 did not exit"
    sleep 0.1
  done
  [[ "$(starts)" == "$1" ]] || die "$(starts) worker starts, not $1"
}
# stopped [SECONDS]: the exited worker had run this long, and spent its tokens
# midway. Then the fire that collects it.
stopped() {
  local ran="${1:-2400}" file
  set_row ".started_at = \"$(ago "$ran")\""
  python3 -c 'import os,sys,time; t=time.time(); os.utime(sys.argv[1],(t,t))' "$repo/state/logs/$stage-worker.log"
  if (( ran > 60 )); then
    for file in "$HOME"/.claude/projects/*/*.jsonl; do
      [[ -f "$file" ]] || continue
      jq -c --arg ts "$(ago $((ran / 2)))" 'if .seen then . else .timestamp = $ts | .seen = true end' "$file" >"$file.tmp"
      mv "$file.tmp" "$file"
    done
  fi
  fire
}
rewound() {
  [[ "$(row .status)" == pending && "$(row '.limit_rewinds // 0')" == "$1" ]] \
    || die "setup: the limit left the stage $(row .status) with $(row '.limit_rewinds // 0') rewinds, not pending with $1"
}
worked() {
  act <<'ACT'
printf 'first half\n' >result.txt
printf 'draft\n' >docs/new.md
mkdir -p out
printf 'binary\n' >out/built.bin
rm old.txt
ACT
}
# interrupted NAME: a Claude worker that did half its work, then met a limit.
interrupted() {
  new_repo "$1" "$opus" "$sol"
  worked
  launch 1
  stopped
  rewound 1
}

case_resumes_with_its_files() {
  interrupted resumes
  printf 'moved\n' >"$repo/other.txt"
  git -C "$repo" add other.txt
  git -C "$repo" commit -qm 'dev moves on'
  # "?? state" is the shared state link, as in any run worktree.
  act <<'ACT'
cat result.txt docs/new.md out/built.bin >"$FIX/seen"
[ ! -e old.txt ] || printf 'old.txt is back\n' >>"$FIX/seen"
git rev-parse HEAD >"$FIX/head"
git status --porcelain >"$FIX/status"
[ -L state ] && [ -d state/envelopes ] && printf 'linked\n' >"$FIX/link"
ACT
  launch 2
  [[ "$(resumed 2)" == "$(session 1)" ]] || die "the second start did not resume session $(session 1): $(start 2 '.args[:-1] | join(" ")')"
  [[ "$(start 2 '[.args[] | select(. == "--session-id" or . == "--fork-session" or . == "--continue")] | length')" == 0 ]] \
    || die "the resume asked for another session as well"
  [[ "$(start 2 .cwd)" == "$(start 1 .cwd)" ]] || die "the resume ran in $(start 2 .cwd)"
  [[ "$(cat "$FIX/seen")" == $'first half\ndraft\nbinary' ]] || die "the resumed worker found: $(tr '\n' ' ' <"$FIX/seen")"
  [[ "$(cat "$FIX/head")" == "$cut" && "$(row .dispatch_base_tip)" == "$cut" ]] \
    || die "the resume is not on its original base: HEAD $(cat "$FIX/head"), recorded $(row .dispatch_base_tip), cut at $cut"
  [[ "$(sort "$FIX/status")" == $' D old.txt\n M result.txt\n?? docs/new.md\n?? state' ]] \
    || die "the resumed worktree's changes are: $(tr '\n' ';' <"$FIX/status")"
  [[ "$(cat "$FIX/link" 2>/dev/null)" == linked ]] || die "the resumed worktree has no shared state link"
  [[ "$(git -C "$repo" show "wip/$stage-attempt-1:result.txt")" == 'first half' ]] || die "the pinned attempt is gone"
}

case_resume_keeps_the_start_flags() {
  local plain='.args as $a | [range(0; ($a | length) - 1) | select($a[.] | IN("--resume", "--session-id") | not)
    | select(. == 0 or ($a[. - 1] | IN("--resume", "--session-id") | not)) | $a[.]] | join(" ")' prompt
  interrupted flags
  launch 2
  [[ -n "$(resumed 2)" ]] || die "the second start did not resume"
  [[ "$(start 2 "$plain")" == "$(start 1 "$plain")" ]] || die "the resume ran with '$(start 2 "$plain")', not '$(start 1 "$plain")'"
  [[ "$(start 1 "$plain")" == *--dangerously-skip-permissions*stream-json* && "$(start 1 "$plain")" == *'--effort high'* ]] \
    || die "setup: the first start's flags were '$(start 1 "$plain")'"
  prompt="$(start 2 '.args[-1]')"
  [[ "$prompt" != "$(start 1 '.args[-1]')" ]] || die "the resume was given the opening prompt again"
  for want in 'usage limit' "stage-cards/$stage.md" "state/envelopes/$stage.json" "$work"; do
    grep -qF -- "$want" <<<"$prompt" || die "the resume prompt does not mention '$want'"
  done
}

case_resume_is_charged_and_verified() {
  interrupted charged
  [[ "$(jq .tokens_spent "$budget")" == 1000 ]] || die "setup: the first start was charged $(jq .tokens_spent "$budget")"
  printf '700\n' >"$FIX/tokens"
  rm "$FIX/limit"
  act <<ACT
printf 'whole\n' >result.txt
printf '{"stage_id":"$stage","status":"pass","deliverables":["result.txt"],"notes":"done"}\n' >state/envelopes/$stage.json
ACT
  launch 2
  [[ -n "$(resumed 2)" ]] || die "the second start did not resume"
  [[ "$(row .started_at)" > "$(ago 600)" ]] || die "the resume kept the first start's clock"
  fire
  [[ "$(jq .tokens_spent "$budget")" == 1700 ]] || die "two starts of 1000 and 700 tokens were charged $(jq .tokens_spent "$budget")"
  [[ "$(jq -sc '[.[] | select(.role == "worker") | .total_tokens]' "$repo/state/cost-log.jsonl")" == '[1000,700]' ]] \
    || die "the worker cost rows are $(jq -sc '[.[] | select(.role == "worker") | .total_tokens]' "$repo/state/cost-log.jsonl")"
  [[ "$(row .status)" == in_progress && "$(grep -c . "$FIX/verifier-starts")" == 1 ]] \
    || die "the resumed worker's pass went to $(grep -c . "$FIX/verifier-starts") verifiers and left the stage $(row .status)"
  [[ "$(row '.limit_rewinds')$(row '.auto_retries // 0')$(jq .consecutive_failures "$budget")" == 100 ]] \
    || die "the resume moved a counter: rewinds $(row .limit_rewinds), retries $(row '.auto_retries // 0'), failures $(jq .consecutive_failures "$budget")"
}

case_refused_resume_is_tried_again() {
  interrupted refused
  act <<<'cat result.txt >"$FIX/seen"'
  launch 2
  [[ -n "$(resumed 2)" ]] || die "the second start did not resume"
  stopped 0
  rewound 1
  rm -f "$FIX/seen"
  launch 3
  [[ "$(resumed 3)" == "$(session 1)" ]] || die "after an instant refusal the third start did not resume session $(session 1)"
  [[ "$(cat "$FIX/seen")" == 'first half' ]] || die "after an instant refusal the files were lost"
}

# The CLI can refuse a session whose transcript is there. The stage must not
# be left stalled for it, and the bounded path must still end.
case_rejected_resume_starts_afresh() {
  interrupted rejected
  : >"$FIX/refuse-resume"
  look
  launch 2
  [[ -n "$(resumed 2)" ]] || die "the second start did not resume"
  fire
  [[ "$(row .status)" == pending ]] || die "a refused resume left the stage $(row .status)"
  launch 3
  afresh "a refused resume" 3
  [[ "$(row '.auto_retries // 0')$(row .limit_rewinds)" == 01 ]] || die "a refused resume moved a counter"
}

# Any other early death is an ordinary failed attempt.
case_crashed_resume_is_a_failure() {
  interrupted crashed
  : >"$FIX/crash-resume"
  launch 2
  [[ -n "$(resumed 2)" ]] || die "the second start did not resume"
  fire
  [[ "$(row .status) $(jq .consecutive_failures "$budget") $(jq .halted "$budget")" == 'stalled 1 false' ]] \
    || die "a crashed resume left the stage $(row .status) with $(jq .consecutive_failures "$budget") failures"
}

# The parser charges usage stamped in the start's own second. Here the first
# start's last usage falls in a second the next fire has yet to reach.
case_a_shared_second_is_charged_once() {
  local last file
  interrupted second
  last="$(ago -7)"
  for file in "$HOME"/.claude/projects/*/"$(session 1)".jsonl; do
    jq -c --arg ts "$last" '.timestamp = $ts' "$file" >"$file.tmp"
    mv "$file.tmp" "$file"
  done
  printf '700\n' >"$FIX/tokens"
  act <<<':'
  launch 2
  [[ "$(resumed 2)" == "$(session 1)" ]] || die "the second start did not resume"
  [[ "$(row .started_at)" > "$last" ]] || die "the resume started at $(row .started_at), not after usage stamped $last"
  fire
  [[ "$(jq .tokens_spent "$budget")" == 1700 ]] || die "two starts of 1000 and 700 tokens were charged $(jq .tokens_spent "$budget")"
}

pins() { git -C "$repo" for-each-ref --format='%(refname:short)' "refs/heads/wip/$stage-attempt-*" | tr '\n' ' '; }
case_resumes_when_nothing_new_was_pinned() {
  new_repo no-work "$opus" "$sol"
  act <<<':'
  launch 1
  stopped
  rewound 1
  [[ -z "$(pins)" ]] || die "setup: a start with no work was pinned on $(pins)"
  look
  launch 2
  [[ "$(resumed 2)" == "$(session 1)" ]] || die "a start with no work to pin was not resumed"
  [[ "$(cat "$FIX/seen")" == "seed $cut" ]] || die "a start with no work resumed on '$(cat "$FIX/seen")'"

  new_repo own-commits "$opus" "$sol"
  act <<'ACT'
printf 'committed\n' >result.txt
git add result.txt
git commit -qm 'the worker commits'
ACT
  launch 1
  stopped
  rewound 1
  act <<ACT
printf '%s %s\n' "\$(cat result.txt)" "\$(git rev-parse HEAD)" >"\$FIX/seen"
git reset -q --hard wip/$stage-attempt-1
ACT
  launch 2
  [[ "$(cat "$FIX/seen")" == "committed $cut" ]] || die "work the worker committed resumed as '$(cat "$FIX/seen")'"
  stopped
  rewound 2
  [[ "$(pins)" == "wip/$stage-attempt-1 " ]] && grep -q 'is already pinned' "$FIX/fire.log" \
    || die "setup: the second limit was not an already-pinned one: $(pins)"
  look
  launch 3
  [[ "$(resumed 3)" == "$(session 1)" && "$(cat "$FIX/seen")" == "committed $cut" ]] \
    || die "already-pinned work came back as '$(cat "$FIX/seen")' in session '$(resumed 3)'"
}

case_housekeeping_keeps_the_record() {
  interrupted housekeeping
  "$root/scripts/requeue-stage.sh" --worktree-only "$repo" "$stage" >>"$FIX/fire.log" 2>&1 || die "setup: the housekeeping was refused"
  look
  launch 2
  [[ "$(resumed 2)" == "$(session 1)" ]] || die "after --worktree-only the stage did not resume"
}

case_limit_bound_still_holds() {
  sweep_repo_retention() { return 0; }
  interrupted bound
  act <<<'printf "second half\n" >>result.txt'
  launch 2
  stopped
  rewound 2
  act <<<'cp result.txt "$FIX/seen"'
  launch 3
  [[ "$(resumed 3)" == "$(session 1)" ]] || die "the third start did not resume session $(session 1)"
  [[ "$(cat "$FIX/seen")" == $'first half\nsecond half' ]] || die "the third start found: $(tr '\n' ' ' <"$FIX/seen")"
  stopped
  [[ "$(jq .consecutive_failures "$budget")" == 1 ]] || die "a third limit counted $(jq .consecutive_failures "$budget") failures, not 1"
  act <<<'cp result.txt "$FIX/seen"'
  launch 4
  [[ -z "$(resumed 4)" && "$(cat "$FIX/seen")" == seed ]] || die "after the bound the retry did not start afresh"
}

# afresh N: the Nth start is a new session on the tip of dev, with no failure.
afresh() {
  [[ -z "$(resumed "$2")" ]] || die "$1: the start resumed session $(resumed "$2")"
  [[ "$(cat "$FIX/seen")" == "seed $(git -C "$repo" rev-parse dev)" ]] || die "$1: the start found '$(cat "$FIX/seen")'"
  [[ "$(row .dispatch_base_tip)" == "$(git -C "$repo" rev-parse dev)" ]] || die "$1: the recorded base is not dev's tip"
  [[ "$(jq .consecutive_failures "$budget")$(jq .halted "$budget")" == 0false ]] || die "$1: a failure or halt was recorded"
}
look() { act <<<'printf "%s %s\n" "$(cat result.txt)" "$(git rev-parse HEAD)" >"$FIX/seen"'; }
case_what_cannot_resume_starts_afresh() {
  interrupted no-transcript
  rm -r "$HOME/.claude/projects"
  look
  launch 2
  afresh "no transcript" 2

  interrupted card-changed
  printf '\nOne more rule.\n' >>"$repo/stage-cards/$stage.md"
  git -C "$repo" commit -qam 'the card changes'
  look
  launch 2
  afresh "a changed card" 2

  interrupted base-rewritten
  git -C "$repo" commit -q --amend -m 'seed, rewritten' --date '2020-01-01T00:00:00Z'
  look
  launch 2
  afresh "a rewritten base" 2

  new_repo mcp-changed "$opus" "$sol"
  printf 'dispatch:\n  claude:\n    mcp_config: "%s"\n' "$repo/state/servers.json" >"$repo/.autometta.local.yaml"
  printf '{"mcpServers":{}}\n' >"$repo/state/servers.json"
  worked
  launch 1
  stopped
  rewound 1
  printf '{"mcpServers":{"new":{"command":"true"}}}\n' >"$repo/state/servers.json"
  look
  launch 2
  afresh "a changed MCP file" 2

  interrupted mcp-moved
  printf '{"mcpServers":{}}\n' >"$repo/state/servers.json"
  printf 'dispatch:\n  claude:\n    mcp_config: "%s"\n' "$repo/state/servers.json" >"$repo/.autometta.local.yaml"
  look
  launch 2
  afresh "another MCP file" 2

  interrupted requeued
  "$root/scripts/requeue-stage.sh" "$repo" "$stage" >>"$FIX/fire.log" 2>&1 || die "setup: the requeue was refused"
  look
  launch 2
  afresh "a requeued stage" 2

  new_repo refused-at-once "$opus" "$sol"
  act <<<':'
  launch 1
  stopped 0
  rewound 0
  look
  launch 2
  afresh "a first start refused at once" 2
}

case_codex_starts_afresh() {
  new_repo codex "$sol" "$opus"
  worked
  launch 1
  stopped
  rewound 1
  look
  launch 2
  [[ "$(start 2 '.args[0]')" == exec && "$(start 2 '.args | index("resume")')" == null ]] || die "a Codex worker was resumed"
  [[ "$(start 2 '.args | index("workspace-write")')" != null ]] || die "a Codex worker lost its sandbox flag"
  afresh "a Codex worker" 2
}

case_gates_come_first() {
  interrupted gates
  fire
  [[ "$(starts)" == 1 ]] || die "a paused repo started a worker"
  unpause
  local gate
  for gate in hold battery quota budget network route; do
    : >"$FIX/$gate-shut"
    fire
    [[ "$(starts)" == 1 && "$(row .status)" == pending && "$(row .started_at)" == null ]] \
      || die "with the $gate gate shut there were $(starts) starts and the stage was $(row .status)"
    rm "$FIX/$gate-shut"
  done
  launch 2
}

case_docs_describe_the_resume() {
  grep '^\*\*Provider-limit refusal\.\*\*' "$root/docs/tick-loop.md" | grep -qi 'resume' \
    || die "docs/tick-loop.md's provider-limit paragraph does not mention the resume"
  awk '/^## Headless gotcha 23/ { on = 1; print; next } /^##/ { on = 0 } on' "$root/docs/lessons.md" | grep -qi 'resume' \
    || die "docs/lessons.md gotcha 23 does not mention the resume"
}

risks=(resumes-with-its-files resume-keeps-the-start-flags resume-is-charged-and-verified
  refused-resume-is-tried-again rejected-resume-starts-afresh crashed-resume-is-a-failure
  a-shared-second-is-charged-once resumes-when-nothing-new-was-pinned housekeeping-keeps-the-record limit-bound-still-holds docs-describe-the-resume)
controls=(what-cannot-resume-starts-afresh codex-starts-afresh gates-come-first)
selected=()
for case_id in "${risks[@]}" "${controls[@]}"; do
  if [[ -z "$only" || "$case_id" == "$only" ]]; then selected+=("$case_id"); fi
done
if [[ "$only" == controls ]]; then selected=("${controls[@]}"); fi
(( ${#selected[@]} > 0 )) || fail "no such case: $only"
reasons=()
for case_id in "${selected[@]}"; do
  set +e
  ( set -e; "case_${case_id//-/_}" ) >"$scratch/$case_id.out" 2>"$scratch/$case_id.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_id: $(grep -v '^[[:space:]]*$' "$scratch/$case_id.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_id"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 392-limit-resume: %s case(s)\n' "${#selected[@]}"
