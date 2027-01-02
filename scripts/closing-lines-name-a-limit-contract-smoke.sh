#!/usr/bin/env bash
# Only the error a seat closed on can name a provider limit, and a seat that
# lost its connection starts again after a short wait.
#
# The `reads` cases call usage_limit_hit on whole logs. Every other case is a
# throwaway repository driven by whole fires (process_repo) of the real tick,
# with the two spawn functions stubbed and the clock held by a `date` on PATH.
#
# Usage: closing-lines-name-a-limit-contract-smoke.sh [case...|controls]
set -euo pipefail
IFS=$'\n\t'
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 500-only-closing-lines-name-a-limit: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/500-only-closing-lines-name-a-limit.md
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

# The clock stands still at the epoch in $FIX/clock.
cat >"$scratch/bin/date" <<'STUB'
#!/usr/bin/env bash
for arg in "$@"; do case "$arg" in -r*|-d*|-j*|-v*|-f*) exec /bin/date "$@" ;; esac; done
[[ -f "${FIX:-}/clock" ]] || exec /bin/date "$@"
if /bin/date -r 0 >/dev/null 2>&1; then exec /bin/date -r "$(cat "$FIX/clock")" "$@"; fi
exec /bin/date -d "@$(cat "$FIX/clock")" "$@"
STUB
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"
chmod +x "$scratch/bin"/*
export PATH="$scratch/bin:$PATH"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"

die() { printf '%s\n' "$1" >&2; exit 1; }
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; }
probe_worker_quota() { return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { NETWORK_PREFLIGHT_REASON=""; return 0; }
worker_admission_routes_ok() { return 0; }
commit_state_branch() { return 0; }
ensure_tmux_viewer() { return 0; }
# A role that has already exited: its log is $FIX/log, last written $FIX/ran
# seconds after it started. Its PID belongs to nothing.
started() { # role card repo
  local id log_file; id="$(basename "$2" .md)"; log_file="$3/state/logs/$id-$1.log"
  printf '%s %s\n' "$1" "$id" >>"$FIX/starts"
  cp "$FIX/log" "$log_file"
  python3 -c 'import os,sys; t=int(sys.argv[2])+int(sys.argv[3]); os.utime(sys.argv[1],(t,t))' "$log_file" "$(cat "$FIX/clock")" "$(cat "$FIX/ran")"
  state_apply_json "$3/state/state.yaml" "(.stages[] | select(.id == \"$id\")).$1_pid = 99999999"
}
spawn_worker_for_stage() { started worker "$1" "$2"; bash -eu -c 'cd "$1" && . "$2"' _ "$3" "$FIX/act"; }
spawn_verifier_for_stage() { started verifier "$1" "$2"; }

stage=01-work
opus='Claude Opus 5.6 <claude-opus-5-6@local>'
sol='GPT-6.2 Sol <gpt-6-2-sol@local>'

# What the repo was paused for on 30 December 2026, word for word, and other
# lines that have paused one.
browser_flag='        ? { args: ["--use-angle=metal", "--enable-gpu", "--disable-gpu-vsync", "--disable-frame-rate-limit"] }'
note='- when the user asked for “30% session limit saved” by day, “10%” at night, and to “manually override when i need” -> encode provider- and schedule-specific thresholds with an explicit operator escape hatch. [Task 1]'
clock_line='- **Worker wall-clock:** 1440 minutes (operator 2026-10-06: no timebox; provider session limits bound spend)'
numbered=$'    48\tRATE_LIMIT = re.compile(r"\\b429\\b")'
# The error that seat died of, without the address it was sent to.
no_host='ERROR: unexpected status 502 Bad Gateway: {"error":"dial tcp: lookup chatgpt.com: no such host"}'
# Refusals both families have printed.
claude_limit="You've hit your 5-hour limit · resets 9:20pm (Europe/London) · out of usage credits"
claude_session="You've hit your session limit · resets 1:10pm (Europe/London)"
codex_limit="ERROR: You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/codex/settings/usage to purchase more credits or try again at 3:49 PM."
sdk_limit="anthropic.RateLimitError: Error code: 429 - {'type': 'error', 'error': {'type': 'rate_limit_error', 'message': 'Error'}, 'request_id': 'req_fixture'}"
panel_limit="verify-sdk-openai: You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/codex/settings/usage to purchase more credits or try again at 9:04 PM."
content='ERROR: This content was flagged for possible cybersecurity risk.'
codex_trailer=$'tokens used\n72,816'
claude_trailer='Total tokens: 72816'
session_end='SessionEnd hook [${CLAUDE_PLUGIN_ROOT}/hooks/run-hook.sh SessionEnd] failed: Hook cancelled'
trace='2026-12-30T04:18:18.250Z ERROR codex_core::tools::router: error=collab spawn failed: no thread with id'

is_limit() { # what, closing refusal, log lines...
  local what="$1" want="$2" got; shift 2; printf '%s\n' "$@" >"$probe"
  got="$(usage_limit_hit "$probe")" || die "$what: the refusal was missed"
  [[ "$got" == "$want" ]] || die "$what: it named [$got]"
}
no_limit() { # what, log lines...
  local what="$1" got rc=0; shift; printf '%s\n' "$@" >"$probe"
  got="$(usage_limit_hit "$probe")" || rc=$?
  [[ "$rc" == 1 && -z "$got" ]] || die "$what: read as a limit (exit $rc) [$got]"
}
case_reads_refusals() {
  local one
  is_limit "a refusal and nothing else" "$claude_session" "$claude_session"
  for one in "$claude_limit" "$claude_session" "$codex_limit" "$sdk_limit" "$panel_limit" "Credit balance is too low" "Claude AI usage limit reached|1798607946" \
      "You've reached your weekly limit" '5-hour limit reached · resets 3pm' 'Session limit reached' 'weekly limit reached' 'openai.APIException: status 429' 'error: HTTP 429' \
      'API Error: 429 {"type":"error","error":{"type":"rate_limit_error","message":"Error"}}' 'API Error: 529 {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}' \
      'ERROR: exceeded retry limit, last status: 429 Too Many Requests' 'ERROR: Selected model is at capacity. Please try a different model.'; do
    is_limit "after a day's work" "$one" 'edited work.txt' "$browser_flag" "$one"
    is_limit "printed twice, Codex trailer" "$one" 'edited work.txt' "$one" "$one" "$codex_trailer"
    is_limit "printed twice, Claude trailer" "$one" 'edited work.txt' "$one" "$one" "$claude_trailer"
  done
  is_limit "a trailer, then the refusal" "$claude_session" "$claude_trailer" "$claude_session"
  is_limit "two runs in one log" "$claude_limit" "$claude_limit" 'Total tokens: 1156247' "$claude_limit" "$claude_limit" 'Total tokens: 0'
  is_limit "blank and indented trailer lines" "$codex_limit" "$codex_limit" '' '  tokens used  ' '  812  ' '   ' ''
  is_limit "hook lines after it" "$codex_limit" "$codex_limit" 'hook: Stop' 'hook: Stop Completed' "$codex_trailer"
  is_limit "a hook error after the trailer" "$claude_limit" "$claude_limit" "$claude_trailer" "$session_end"
  is_limit "trace lines after it" "$codex_limit" "$codex_limit" "$trace" "${trace/ERROR/ WARN}" "$codex_trailer"
  printf '%s\r\n' "$codex_limit" 'tokens used' '72,816' >"$probe"
  [[ "$(usage_limit_hit "$probe")" == "$codex_limit" ]] || die "carriage returns: the refusal was missed"
  is_limit "a limit that broke the stream" 'ERROR: stream disconnected before completion: Rate limit reached for gpt-6.2-sol' 'ERROR: stream disconnected before completion: Rate limit reached for gpt-6.2-sol'
  is_limit "a lost connection, then a refusal" "$codex_limit" "$no_host" "$codex_limit" "$codex_trailer"
}
case_reads_quotes() {
  local one
  for one in "$browser_flag" "$note" "$clock_line" "$numbered" "$claude_limit" "$codex_limit" "$sdk_limit" 'I added the rate limit handling.'; do
    no_limit "quoted, then a lost connection" "$one" "$no_host" "$codex_trailer"
    no_limit "quoted, then another error" 'user' "$one" 'ERROR: invalid request' "$codex_trailer"
    no_limit "quoted, then more work" "$one" 'edited work.txt' "$claude_trailer"
  done
  for one in "$browser_flag" "$note" "$clock_line" "$numbered" 'I added the rate limit handling.' "    $claude_limit" "> $codex_limit"; do
    no_limit "the last thing printed" "$one"
    no_limit "the last thing printed before a trailer" "$one" "$codex_trailer"
  done
  no_limit "a refusal, then a lost connection" "$codex_limit" "$no_host"
  no_limit "a number that closes no trailer" "$codex_limit" '72,816'
  no_limit "a trailer with no number" "$codex_limit" 'tokens used'
  no_limit "a content refusal" "$content"
  no_limit "a content refusal that names a limit" "$content See the usage limit page."
  no_limit "a trailer alone" "$codex_trailer"
  : >"$probe"; ! usage_limit_hit "$probe" >/dev/null || die "an empty log was read as a limit"
  ! usage_limit_hit "$scratch/none" >/dev/null || die "a missing log was read as a limit"
  printf '%s\n' "$codex_limit" >"$probe"; ! usage_limit_hit "$probe" "$probe" >/dev/null || die "a finished role was read as a limit"
}

row() { state_json "$yaml" | jq -r --arg id "$stage" ".stages[] | select(.id == \$id) | $1"; }
set_row() { state_apply_json "$yaml" "(.stages[] | select(.id == \"$stage\")) |= ($1)"; }
money() { jq -r "$1" "$repo/state/budget.json"; }
later() { printf '%s\n' "$(( $(cat "$FIX/clock") + $1 ))" >"$FIX/clock"; }
starts() { tr '\n' ',' <"$FIX/starts"; }
seat_log() { printf '%s\n' "$@" >"$FIX/log"; }
said() { grep 'connection' "$FIX/fire.log" | tail -n 2 | tr '\n' '|'; }
new_repo() { # name [worker]
  repo="$scratch/repos/$1" yaml="$scratch/repos/$1/state/state.yaml" work="$scratch/repos/$1-run-$stage"
  export FIX="$scratch/fix/$1"
  mkdir -p "$repo/stage-cards" "$FIX"
  : >"$FIX/starts"; /bin/date +%s >"$FIX/clock"; printf '1200\n' >"$FIX/ran"
  printf 'printf "half done\\n" >result.txt\n' >"$FIX/act"
  seat_log 'edited work.txt' "$browser_flag" "$no_host" "$no_host" "$codex_trailer"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\n' >"$repo/.gitignore"
  printf 'seed\n' >"$repo/result.txt"
  local id
  for id in "$stage" 02-other; do
    printf '# Stage card: fixture\n\n## Metadata\n\n- **Orchestrator:** F <f@local>\n- **Worker:** %s\n- **Verifier:** %s\n\n## Deliverables\n\n1. `result.txt`\n\n## Budget\n\n- **Worker wall-clock:** 90 minutes\n- **Verifier wall-clock:** 90 minutes\n' \
      "${2:-$sol}" "$sol" >"$repo/stage-cards/$id.md"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo"/state/{envelopes,verifiers,logs,active-agents,recent-agents}
  jq -n --arg day "$(/bin/date -u +%F)" '{version:1,window_started_at:$day,tokens_spent:0,lifetime_tokens_spent:0,
    token_cap_total:900000000,clock_tick_cap:100000,clock_ticks_used:0,idle_ticks_used:0,consecutive_failure_cap:50,
    consecutive_failures:0,wall_clock_cap_seconds:864000,wall_clock_elapsed_seconds:0,halted:false}' >"$repo/state/budget.json"
  jq -n --arg id "$stage" --arg w "${2:-$sol}" --arg v "$sol" '
    {version:1,current_stage:null,tick_count:0,last_tick_at:"2026-12-30T00:00:00Z",stages:[{id:$id,status:"pending",
     worker:$w,verifier:$v,worker_pid:null,verifier_pid:null,verifier_attempts:0}]}' >"$yaml"
}
fire() {
  local rc
  set +e
  ( set -e; process_repo "$repo" "" ) >>"$FIX/fire.log" 2>&1
  rc=$?
  set -e
  (( rc == 0 )) || die "a fire exited $rc: $(tail -n 1 "$FIX/fire.log")"
}
begun() { [[ "$(starts)" == "$1" ]] || die "$2: started [$(starts)], not [$1] (stage $(row .status)): $(said)"; }
calm() { [[ "$(money '[.paused_until, .halted, .consecutive_failures] | tostring')" == "[null,false,${1:-0}]" ]] || die "pause, halt and failures are $(money '[.paused_reason, .halted, .consecutive_failures] | tostring')"; }
# The stage waits five minutes exactly, then the same role starts.
waits() { # starts before, starts after
  fire; begun "$1" "in the same minute"
  later 299; fire; begun "$1" "a second early"
  later 1; fire; begun "$2" "after five minutes"
}
worker_lost() { later 1200; fire; [[ "$(row .status)" == pending && "$(row .worker_pid)" == null ]] || die "the worker's stage is $(row .status) ($(row .stall_marker)): $(said)"; calm; }
verifier_lost() { later 1200; fire; [[ "$(row .status)" == in_progress && "$(row .verifier_pid)" == null && "$(row .verifier_attempts)" == "$1" ]] || die "the verifier's stage is $(row .status), $(row .verifier_attempts) attempts: $(said)"; calm; }
envelope() { jq -n --arg id "$stage" '{stage_id:$id,status:"pass",deliverables:["result.txt"],notes:"fixture"}' >"$repo/state/envelopes/$stage.json"; }
# A finished worker, and a verifier started for it.
verifying() { fire; envelope; later 1200; fire; begun 'worker 01-work,verifier 01-work,' setup; [[ "$(row .verifier_attempts)" == 1 ]] || die "setup: $(row .verifier_attempts) verifier attempts"; }
# One line of the tick log names the stage, the role, the error and the retry.
told() { grep -F 'no such host' "$FIX/fire.log" | grep -F "$stage" | grep -w "$1" | grep -qw "retry $2" || die "no log line names the stage, the $1, the error and retry $2: $(said)"; }
W='worker 01-work,' V='verifier 01-work,'

case_worker() {
  new_repo worker; fire; begun "$W" setup
  worker_lost
  local pin; pin="$(row .wip_commit)"
  [[ "$(git -C "$repo" show "$pin:result.txt" 2>/dev/null)" == 'half done' ]] || die "the worker's changes were not kept"
  [[ "$(money .tokens_spent)" == 72816 ]] || die "the first worker was charged $(money .tokens_spent)"
  told worker 1
  waits "$W" "$W$W"
  worker_lost; told worker 2
  waits "$W$W" "$W$W$W"
  later 1200; fire
  [[ "$(row .status) $(row .stall_marker)" == 'stalled worker_envelope_missing_after_exit' ]] || die "a third loss left the stage $(row .status) ($(row .stall_marker))"
  calm 1; begun "$W$W$W" "after the third loss"
  [[ "$(money .tokens_spent)" == 218448 ]] || die "three workers were charged $(money .tokens_spent)"
}
# The ordinary retry is a new attempt, with two retries of its own.
case_new_attempt() {
  new_repo new_attempt; fire; worker_lost; later 300; fire; worker_lost; later 300; fire; later 1200; fire
  [[ "$(row .status)" == stalled ]] || die "setup: $(row .status)"
  fire; begun "$W$W$W$W" "the ordinary retry"
  later 1200; fire; [[ "$(row .status)" == pending ]] || die "the new attempt's first loss left the stage $(row .status)"
  calm 1; waits "$W$W$W$W" "$W$W$W$W$W"
  later 1200; fire; "$root/scripts/requeue-stage.sh" "$repo" "$stage" >>"$FIX/fire.log" 2>&1 || die "setup: the operator's requeue was refused"
  [[ "$(row '[.connection_retries // 0, .connection_retry_at // 0] | join(" ")')" == "0 0" ]] || die "an operator's requeue kept $(row '[.connection_retries, .connection_retry_at] | tostring')"
}
case_verifier() {
  new_repo verifier; verifying
  verifier_lost 0; told verifier 1; waits "$W$V" "$W$V$V"
  verifier_lost 0; told verifier 2; waits "$W$V$V" "$W$V$V$V"
  later 1200; fire; begun "$W$V$V$V$V" "a third loss is an ordinary exit"
  [[ "$(row .verifier_attempts)" == 2 ]] || die "$(row .verifier_attempts) attempts after the ordinary exit"
  [[ "$(money .tokens_spent)" == 291264 && "$(row .status)" == in_progress ]] || die "charged $(money .tokens_spent), stage $(row .status)"
}
case_shared_count() {
  new_repo shared; fire; worker_lost; later 300; fire
  envelope; later 1200; fire; begun "$W$W$V" setup
  verifier_lost 0; waits "$W$W$V" "$W$W$V$V"
  later 1200; fire; begun "$W$W$V$V$V" "the attempt's two retries were spent"
}
# The stage waits, not the repo.
case_next_card() {
  new_repo next_card
  state_apply_json "$yaml" '.stages += [.stages[0] | .id = "02-other"]'
  fire; worker_lost; fire; begun "${W}worker 02-other," "the next card"
  [[ "$(row .status)" == pending ]] || die "the waiting stage is $(row .status)"
}
# A verifier's stage is still the current one, so nothing else starts before it.
case_verifier_holds_queue() {
  new_repo holds_queue; verifying
  state_apply_json "$yaml" '.stages += [.stages[0] | {id:"02-other",status:"pending",worker,verifier,worker_pid:null,verifier_pid:null,verifier_attempts:0}]'
  verifier_lost 0; waits "$W$V" "$W$V$V"
}
case_at_once() { new_repo at_once; printf '5\n' >"$FIX/ran"; : >"$FIX/act"; fire; later 5; fire; [[ "$(row .status)" == pending ]] || die "a worker that never connected left the stage $(row .status) ($(row .stall_marker))"; calm; waits "$W" "$W$W"; }
case_unpinnable() {
  new_repo unpinnable; fire; printf 'gitdir: %s/nowhere\n' "$scratch" >"$work/.git"
  cp "$work/result.txt" "$FIX/result"
  later 1200; fire; [[ "$(row .status)" == stalled ]] || die "work that could not be kept: the stage is $(row .status)"
  cmp -s "$work/result.txt" "$FIX/result" || die "the work that could not be kept is gone"
}
case_session_kept() {
  new_repo session "$opus"; seat_log 'edited work.txt' "API Error: Connection error." "$claude_trailer"
  fire; mkdir -p "$repo/state/worker-sessions"; printf '{"session_id":"s"}\n' >"$repo/state/worker-sessions/$stage.json"
  local base; base="$(row .dispatch_base_tip)"; worker_lost
  [[ "$(jq -r '[.commit, .base] | join(" ")' "$repo/state/worker-sessions/$stage.json")" == "$(row .wip_commit) $base" ]] || die "the session is not tied to the kept work, as after a limit: $(cat "$repo/state/worker-sessions/$stage.json")"
}
# Every wording, by the worker that closed on it.
case_wordings() {
  local one; new_repo wordings
  for one in 'ERROR: unexpected status 502 Bad Gateway: upstream' 'ERROR: unexpected status 503 Service Unavailable: upstream' 'API Error: 503 upstream' \
      'ERROR: exceeded retry limit, last status: 504 Gateway Timeout' 'openai.InternalServerError: Error code: 502 - upstream' 'ERROR: stream disconnected before completion: early end' \
      'ERROR: error sending request for url' 'ERROR: lookup failed: No such host' 'ERROR: dns error: failed to lookup address' 'anthropic.APIConnectionError: Connection error.' \
      'verify-sdk: connection refused' 'ERROR: tcp: Connection reset by peer' 'ERROR: connection closed before message completed' 'ERROR: connection timed out' \
      'API Error: Unable to connect to API' 'API Error: fetch failed' 'API Error: read ECONNRESET' 'API Error: connect ECONNREFUSED' \
      'API Error: getaddrinfo ENOTFOUND' 'API Error: getaddrinfo EAI_AGAIN' 'API Error: read ETIMEDOUT'; do
    seat_log 'edited work.txt' "$one" "$one" "$claude_trailer"
    fire; later 1200; fire; [[ "$(row .status)" == pending ]] || die "[$one] left the stage $(row .status)"
    calm; set_row 'del(.connection_retries, .connection_retry_at)'
  done
}
case_quoted_connection() {
  local one; new_repo quoted
  for one in "    $no_host" "- $no_host" "the log said: no such host"; do
    seat_log "$no_host" 'edited work.txt' "$one" "$codex_trailer"; fire; later 1200; fire
    [[ "$(row .status)" == stalled ]] || die "[$one] left the stage $(row .status)"
    set_row '.status = "pending" | del(.stall_marker, .worker_pid, .started_at)'
  done
  for one in 'ERROR: invalid request' 'API Error: 500 Internal server error' 'ERROR: unexpected status 505 HTTP Version Not Supported'; do
    seat_log "$no_host" "$one" "$codex_trailer"; fire; later 1200; fire
    [[ "$(row .status)" == stalled ]] || die "[$one] is no lost connection and left the stage $(row .status)"
    set_row '.status = "pending" | del(.stall_marker, .worker_pid, .started_at)'
  done
}
# A count that cannot be read is spent. A wait that cannot be read is over.
case_unreadable() {
  local one; new_repo unreadable
  for one in '"two"' 1.5 -1 '[1]'; do
    set_row ".status = \"pending\" | .auto_retries = 1 | .connection_retries = $one | del(.stall_marker, .worker_pid, .started_at)"
    fire; later 1200; fire; [[ "$(row .status)" == stalled ]] || die "a count of $one left the stage $(row .status)"
  done
  : >"$FIX/starts"; set_row '.status = "pending" | .connection_retry_at = "soon" | del(.connection_retries, .stall_marker, .worker_pid, .started_at)'
  fire; begun "$W" "a wait of \"soon\""
}
paused_for() { [[ "$(money .paused_reason)" == "$1" && "$(money '.consecutive_failures')" == 0 ]] || die "the repo is paused for [$(money .paused_reason)], $(money .consecutive_failures) failures"; }
case_limit_worker() {
  new_repo limit_worker; seat_log "$browser_flag" 'edited work.txt' "$codex_limit" "$codex_limit" "$codex_trailer"
  fire; later 1200; fire; paused_for "$codex_limit"
  [[ "$(row .status) $(row .limit_rewinds)" == 'pending 1' && "$(row '.connection_retry_at')" == null ]] || die "the stage is $(row .status), $(row .limit_rewinds) limit rewinds, connection wait $(row .connection_retry_at)"
}
case_limit_verifier() {
  new_repo limit_verifier; verifying
  seat_log "$no_host" "$claude_limit" "$claude_limit" "$claude_trailer"; cp "$FIX/log" "$repo/state/logs/$stage-verifier.log"
  later 1200; fire; paused_for "$claude_limit"; begun "$W$V" "while paused"
}
case_quote_worker() {
  new_repo quote_worker; seat_log "$browser_flag" "$codex_limit" 'edited work.txt' "$codex_trailer"
  fire; later 1200; fire; calm 1; [[ "$(row .status)" == stalled ]] || die "the stage is $(row .status)"
}
case_quote_verifier() {
  new_repo quote_verifier; seat_log "$browser_flag" "$codex_limit" 'read work.txt' "$codex_trailer"; verifying
  later 1200; fire; calm; begun "$W$V$V" "an ordinary verifier exit"; [[ "$(row .verifier_attempts)" == 2 ]] || die "$(row .verifier_attempts) attempts"
}
# A limit that broke the stream is a limit, even once the limit rewinds are spent.
case_limit_broke_stream() {
  local both='ERROR: stream disconnected before completion: Rate limit reached for gpt-6.2-sol'
  new_repo broke; seat_log "$both" "$both" "$codex_trailer"; fire; later 1200; fire; paused_for "$both"
  new_repo broke_bound; seat_log "$both" "$both" "$codex_trailer"; set_row '.limit_rewinds = 2'
  fire; later 1200; fire; [[ "$(row .status)" == stalled ]] || die "past the limit rewinds the stage is $(row .status)"
}
# Inside an open fix loop a lost verifier is what it was: the next one starts, the attempt is spent.
case_fix_loop_verifier() {
  new_repo loop; verifying
  set_row '.fixer_round = 1 | .fix_loop = {state:"open",cost_offset:0,spend_tokens:0,allowance_tokens:900000000,rounds_limit:3,failure_streaks:{}}'
  later 1200; fire; begun "$W$V$V" "a fix-loop verifier"; calm; [[ "$(row .verifier_attempts)" == 2 ]] || die "$(row .verifier_attempts) attempts"
}
case_finished() {
  new_repo finished; fire; envelope; later 1200; fire; begun "$W$V" "a finished worker that lost its connection on the way out"; calm
}
# A verdict decides, whatever the verifier's log closed on.
case_finished_verifier() {
  local how
  for how in lost limit; do
    new_repo "finished_verifier_$how"; verifying
    [[ "$how" == lost ]] || seat_log 'read work.txt' "$codex_limit" "$codex_limit" "$codex_trailer"
    cp "$FIX/log" "$repo/state/logs/$stage-verifier.log"
    jq -n --arg id "$stage" '{stage_id:$id,overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$stage.json"
    set_row ".verifier_artefact = \"state/verifiers/$stage.json\"" # as the real spawner records it
    later 1200; fire; calm; begun "$W$V" "a verdict stands ($how)"
    [[ "$(row .status)" == completed && "$(row .connection_retries)" == null ]] || die "a verdict stands ($how), and the stage is $(row .status) ($(row .stall_marker)): $(tail -n 2 "$FIX/fire.log" | tr '\n' '|')"
  done
}
case_state_is_valid() {
  local key; new_repo valid; fire; worker_lost
  while IFS= read -r key; do
    jq -e --arg k "$key" '[.. | objects | select(has("auto_retries")) | has($k)] | any' "$root/schemas/state.yaml.json" >/dev/null || die "stage field $key is not in the state schema"
  done < <(row 'keys[]')
}
# Card 168's fixture named a limit only in the middle of its log, and card 438's test pins that fixture's digest.
case_owners() {
  python3 - "$root" <<'PY' || exit 1
import hashlib, pathlib, re, subprocess, sys
root = pathlib.Path(sys.argv[1])
ROWS = (  # card, test, digest before, digest after, the card's text before
    ("168-a-limit-refusal-keeps-the-work", "limit-refusal-keeps-work-smoke",
     "3e6b5ed16b2490878313f7d91cdcaa45c16be706b3e7038eb042d8483a783dda",
     "4728d180e9139a91f69539de76419adfec861383129fe55c44b345b0552b5115",
     "a4cfa30780b782bb5a4960b15826a3628013ee2469bdbf9a7253eacfaa4f3466"),
    ("438-smokes-ignore-load-and-the-clock", "smokes-ignore-load-and-the-clock-contract-smoke",
     "84ed3b3766359ec6251c03f3fd8de80ae75e57c3a28abcd2928ec601e9524294",
     "4e327f9be1edc12593b4b02112e04a5b40aa235ddfa3122b7df55646dcb47981",
     "257d928178cdad1ff34cb7970e1232ccb973e9faa98be056b241e737f9392424"),
)
approval = re.search(r'(?m)^- \*\*Approval:\*\* .*?"([^"\n]{2,})"', (root / "stage-cards/500-only-closing-lines-name-a-limit.md").read_text())
if not approval:
    sys.exit("card 500 quotes no approval")
for card, smoke, before, after, history in ROWS:
    printed = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", str(root / f"scripts/{smoke}.sh")], capture_output=True, text=True).stdout.strip()
    if printed != "sha256:" + after:
        sys.exit(f"{smoke} is not amended as card 500 lists: {printed}")
    body, _, note = (root / f"stage-cards/{card}.md").read_text().rpartition("\n## Amendment, ")
    declared = re.findall(r"(?m)^- \*\*Assertions digest:\*\* `?sha256:(\w+)", body)
    if declared != [after]:
        sys.exit(f"{card} declares {declared}")
    earlier = re.sub(r"(?m)^(- \*\*Assertions digest:\*\* `?sha256:)\w+", r"\g<1>" + before, body).rstrip("\n")
    if hashlib.sha256(earlier.encode()).hexdigest() != history or re.search(r"(?m)^#", note):
        sys.exit(f"{card} changed outside its digest line and one new Amendment at its end")
    for want in ("ard 500", approval[1], f"scripts/{smoke}.sh", f"Digest before `sha256:{before}`. Digest after `sha256:{after}`."):
        if want not in note:
            sys.exit(f"the Amendment on {card} does not name {want}")
PY
}

risks=(reads-refusals reads-quotes worker new-attempt verifier shared-count next-card verifier-holds-queue at-once session-kept wordings unreadable quote-worker quote-verifier
  limit-worker fix-loop-verifier owners state-is-valid)
controls=(limit-verifier limit-broke-stream quoted-connection unpinnable finished finished-verifier)
chosen=("$@")
if (( $# == 0 )); then chosen=("${risks[@]}" "${controls[@]}"); elif [[ "$1" == controls ]]; then chosen=("${controls[@]}"); fi
for one in "${chosen[@]}"; do declare -F "case_${one//-/_}" >/dev/null || fail "no such case: $one"; done
# Four at a time: every case has a repository and a clock of its own.
failures=0
for (( first = 0; first < ${#chosen[@]}; first += 4 )); do
  batch=()
  for (( n = first; n < first + 4 && n < ${#chosen[@]}; n++ )); do batch+=("${chosen[n]}"); done
  for one in "${batch[@]}"; do
    probe="$scratch/$one.probe"
    ( trap - EXIT; set +e; ( set -e; "case_${one//-/_}" ) >/dev/null 2>"$scratch/$one.err"; rc=$?; (( rc != 0 )) || touch "$scratch/$one.ok" ) &
  done
  wait
  for one in "${batch[@]}"; do
    if [[ -e "$scratch/$one.ok" ]]; then printf 'ok: %s\n' "$one"; continue; fi
    failures=$((failures + 1))
    printf 'FAIL: 500-only-closing-lines-name-a-limit: %s: %s\n' "$one" "$(grep -v '^[[:space:]]*$' "$scratch/$one.err" | tail -n 1)" >&2
  done
done
(( failures == 0 )) || fail "$failures of ${#chosen[@]} cases failed"
# AUTOMETTA-CONTRACT-END

printf 'PASS: only the error a seat closed on names a limit, and a lost connection is retried\n'
