#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./budget.sh
source "$script_dir/budget.sh"
# shellcheck source=./cost-log.sh
source "$script_dir/cost-log.sh"
# shellcheck source=./usage-limit.sh
source "$script_dir/usage-limit.sh"
# shellcheck source=./quota-window.sh
source "$script_dir/quota-window.sh"
# shellcheck source=./session-slug.sh
source "$script_dir/session-slug.sh"
# shellcheck source=./subscribers.sh
source "$script_dir/subscribers.sh"
# shellcheck source=./resolve-root.sh
source "$script_dir/resolve-root.sh"
# shellcheck source=./vendor-set.sh
source "$script_dir/vendor-set.sh"
# shellcheck source=./escalations.sh
source "$script_dir/escalations.sh"
# shellcheck source=./worktree-readiness.sh
source "$script_dir/worktree-readiness.sh"
# The one definition of the failure statuses. Optional, so a harness that
# assembles its own script directory still loads; without it only the order
# link's start-of-fire backstop is skipped.
if [[ -f "$script_dir/alert-statuses.sh" ]]; then
  # shellcheck source=./alert-statuses.sh
  source "$script_dir/alert-statuses.sh"
fi

controller_home="$(autometta_controller_home)"
controller_log_dir="$controller_home/log"

log() {
  [[ "${quiet_dispatch_scan:-false}" != true ]] || return 0
  local msg="$1" timestamp suffix=""
  timestamp="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  if [[ -n "${tick_log_repo:-}" ]]; then
    suffix=" (repo: ${tick_log_repo})"
    msg="${msg//$'\n'/${suffix}$'\n'${timestamp} }"
  fi
  mkdir -p "$controller_log_dir"
  printf '%s %s%s\n' "$timestamp" "$msg" "$suffix" | tee -a "$controller_log_dir/tick-$(date +%F).log" >&2
}

# Fire profiling (card 114). Off by default -- every call site pays only a
# single `[[ ]]` test when AUTOMETTA_TICK_PROFILE is unset, per the
# deliverable's zero-cost-when-off requirement.
#
# profile_lap keeps one running mark rather than a start/end pair per phase.
# Each lap logs the elapsed time since the *previous* lap (or since
# profile_reset) and moves the mark to now, so consecutive phases share their
# boundary timestamp instead of each phase taking its own independent
# start-of-phase reading. That halves the external `date` forks (N+1 for N
# phases, not 2N) and, because every phase's window starts exactly where the
# previous one's ended, the reported windows tile the fire's wall clock with
# no measurement gap between them -- an early version that timed each phase
# independently left the bookkeeping between phases (variable assignment,
# loop-back, subshell spawns for reading each subscriber field) uncounted,
# and summed to as little as 85% of the real fire.
tick_profile_enabled() { [[ "${AUTOMETTA_TICK_PROFILE:-}" == "1" ]]; }

profile_mark_ns=""

profile_reset() {
  tick_profile_enabled || return 0
  profile_mark_ns="$(date +%s%N)"
}

profile_lap() {
  tick_profile_enabled || return 0
  local repo="$1" phase="$2"
  local now_ns
  now_ns="$(date +%s%N)"
  if [[ -n "$profile_mark_ns" ]]; then
    log "profile repo=${repo} phase=${phase} ms=$(( (now_ns - profile_mark_ns) / 1000000 ))"
  fi
  profile_mark_ns="$now_ns"
}

# Print the number of recent Claude API errors only when the newest transcript
# for this worktree contains no tool call in the same window, bounded by the
# current worker's start when known. Missing or
# unreadable transcripts are neutral: they are not evidence of a stall.
claude_api_error_stall_count() {
  local work_dir="$1"
  local window_min="${2:-10}"
  local now_epoch="${3:-$(date -u +%s)}"
  local started_at="${4:-}"
  local projects_dir="${AUTOMETTA_CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}"
  local transcript_dir="$projects_dir/${work_dir//\//-}"
  local transcript="" newest_mtime=-1 candidate mtime activity errors tools

  [[ "$window_min" =~ ^[0-9]+$ ]] && (( window_min > 0 )) || window_min=10
  [[ -d "$transcript_dir" ]] || { printf '0\n'; return 0; }

  for candidate in "$transcript_dir"/*.jsonl; do
    [[ -f "$candidate" ]] || continue
    mtime="$(stat -f '%m' "$candidate" 2>/dev/null || stat -c '%Y' "$candidate" 2>/dev/null || printf '0')"
    if (( mtime > newest_mtime )); then
      newest_mtime="$mtime"
      transcript="$candidate"
    fi
  done
  [[ -n "$transcript" ]] || { printf '0\n'; return 0; }

  local cutoff=$((now_epoch - window_min * 60)) started_epoch
  started_epoch="$(stage_started_epoch "$started_at" 2>/dev/null || true)"
  if [[ -n "$started_epoch" ]] && (( started_epoch > cutoff )); then
    cutoff="$started_epoch"
  fi
  activity="$(jq -nr --argjson cutoff "$cutoff" '
    [inputs
      | select(.timestamp? != null)
      | select(((.timestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601?) // 0) >= $cutoff)] as $recent
    | [
        ($recent | map(select(.type == "system" and .subtype == "api_error")) | length),
        ($recent | map(select(.type == "assistant" and any(.message.content[]?; .type == "tool_use"))) | length)
      ]
    | @tsv
  ' "$transcript" 2>/dev/null || true)"
  [[ -n "$activity" ]] || { printf '0\n'; return 0; }
  IFS=$'\t' read -r errors tools <<<"$activity"
  if (( errors >= 5 && tools == 0 )); then
    printf '%s\n' "$errors"
  else
    printf '0\n'
  fi
}

# The most recent system wake in epoch seconds, or nothing where the platform
# does not report one.
system_wake_epoch() {
  sysctl -n kern.waketime 2>/dev/null | sed -n 's/^{ sec = \([0-9][0-9]*\),.*/\1/p' || true
}

# Print how long a registered streaming dispatch has gone without writing its
# log or its newest Claude transcript. A wake later than both restarts the
# count, because a sleeping Mac suspends the agent with it. An unregistered
# agent, or one that does not stream its log, prints nothing: that is neutral,
# not silence.
dispatch_silence_seconds() {
  local repo_root="$1" pid="$2"
  local now_epoch="${3:-$(date -u +%s)}"
  local wake_epoch="${4-$(system_wake_epoch)}"
  local registry="$repo_root/state/active-agents/${pid}.json"
  local projects_dir="${AUTOMETTA_CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}"
  local log_path work_dir candidate mtime newest=-1
  local -a candidates=()

  [[ -f "$registry" ]] || return 0
  jq -e '.log_streams == true' "$registry" >/dev/null 2>&1 || return 0
  log_path="$(jq -r '.log_path // empty' "$registry" 2>/dev/null || true)"
  work_dir="$(jq -r '.working_dir // empty' "$registry" 2>/dev/null || true)"
  [[ -z "$log_path" ]] || candidates+=("$log_path")
  if [[ -n "$work_dir" ]]; then
    for candidate in "$projects_dir/${work_dir//\//-}"/*.jsonl; do
      candidates+=("$candidate")
    done
  fi
  for candidate in "${candidates[@]+"${candidates[@]}"}"; do
    [[ -f "$candidate" ]] || continue
    mtime="$(stat -f '%m' "$candidate" 2>/dev/null || stat -c '%Y' "$candidate" 2>/dev/null || printf '0')"
    if (( mtime > newest )); then
      newest="$mtime"
    fi
  done
  (( newest >= 0 )) || return 0
  if [[ "$wake_epoch" =~ ^[0-9]+$ ]] && (( wake_epoch > newest )); then
    newest="$wake_epoch"
  fi
  if (( now_epoch > newest )); then
    printf '%s\n' "$((now_epoch - newest))"
  else
    printf '0\n'
  fi
}

# Silence beyond this many seconds kills a streaming dispatch; 0 turns the
# check off. Quiet local compute and background tasks can outlive tool-call
# limits, so silence alone is opt-in; wall-clock and quota guards remain active.
dispatch_silence_limit_seconds() {
  local limit="${AUTOMETTA_SILENCE_KILL_SECONDS:-0}"
  [[ "$limit" =~ ^[0-9]+$ ]] || limit=0
  printf '%s\n' "$limit"
}

# Terminate a recorded wrapper and every descendant. Descendants are captured
# before TERM so reparenting cannot leave the agent itself behind. KILL is the
# bounded fallback for anything still alive after the grace period.
process_descendants_depth_first() {
  local parent="$1" descendant
  while IFS= read -r descendant; do
    [[ -n "$descendant" ]] || continue
    process_descendants_depth_first "$descendant"
    printf '%s\n' "$descendant"
  done < <(pgrep -P "$parent" 2>/dev/null || true)
}

terminate_process_tree() {
  local root_pid="$1" child
  local -a descendants targets alive
  [[ "$root_pid" =~ ^[0-9]+$ ]] || return 0

  while IFS= read -r child; do
    [[ -n "$child" ]] && descendants+=("$child")
  done < <(process_descendants_depth_first "$root_pid")
  targets=("${descendants[@]+"${descendants[@]}"}" "$root_pid")
  kill -TERM "${targets[@]}" 2>/dev/null || true

  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    alive=()
    for child in "${targets[@]}"; do
      kill -0 "$child" 2>/dev/null && alive+=("$child")
    done
    (( ${#alive[@]} == 0 )) && return 0
    sleep 0.1
  done
  kill -KILL "${alive[@]}" 2>/dev/null || true
}

quota_log_tick_readings() {
  local family reading status summary unknown_reason
  for family in claude codex; do
    reading="$(printf '%s' "$AUTOMETTA_QUOTA_TICK_JSON" | jq -c --arg family "$family" '.families[$family]')"
    status="$(printf '%s' "$reading" | jq -r '.status')"
    if [[ "$status" == "known" ]]; then
      summary="$(printf '%s' "$reading" | jq -r '[.windows[] | "\(.label) \(.utilization)% used, resets \(.resets_at // "unknown")"] | join("; ")')"
      log "quota ${family}: ${summary} (source $(printf '%s' "$reading" | jq -r '.source'))"
    else
      unknown_reason="$(printf '%s' "$reading" | jq -r '.reason // "reader failed"')"
      if [[ "$family" == claude && "$unknown_reason" != "snapshot absent" ]]; then
        log "quota ${family}: unknown (${unknown_reason}); Claude dispatch held under a hold reserve"
      else
        log "quota ${family}: unknown (${unknown_reason}); dispatch remains fail-open"
      fi
    fi
  done
}

# QUOTA_GATE_RESOLVED_WINDOW: which window_reserve rule the most recent
# quota_gate_family_dispatch call resolved under (default|daytime|overnight|
# drain-ignore-reserve). Set from quota_reserve_settings' own stdout rather
# than trusting its QUOTA_RESERVE_WINDOW global directly: this function
# reads that stdout through a $(...) command substitution, which forks a
# subshell, and a global written only inside that subshell never reaches
# back out even one level. The 3rd tab field is what actually survives.
QUOTA_GATE_RESOLVED_WINDOW="default"

# quota_gate_family_dispatch <repo> claude|codex <description> [model] [mode]
# Returns 1 after recording a pause at the published reset, or, for a Claude
# reading that is stale, malformed or unreadable under a hold reserve, after
# logging a hold for this tick only (there is no reset to pause to). Zero
# covers outside-reserve, reserve off, observe, an absent Claude snapshot and
# an unknown codex reading on the legacy reserve policy.
quota_gate_family_dispatch() {
  local repo_root="$1" family="$2" what="$3" model="${4:-}" mode="${5:-}"
  local settings reserve action window reading mandate_path curfew reserve_window
  QUOTA_GATE_RESOLVED_WINDOW="default"
  case "$family" in claude|codex) ;; *)
    log "quota ${what}: family unknown; dispatch remains fail-open"
    return 0
  esac
  mandate_path="${AUTOMETTA_CONTROLLER_MANDATE:-$controller_home/phat-controller-mandate.yaml}"
  if [[ "$family" == codex ]] && quota_codex_card_policy; then
    local unknown_reason
    reading="$(printf '%s' "$AUTOMETTA_QUOTA_TICK_JSON" | jq -c '.families.codex')"
    QUOTA_GATE_RESOLVED_WINDOW="codex-card"
    if quota_gate_codex_reading "$reading"; then return 0; fi
    unknown_reason="$(jq -r 'select(.status == "unknown") | .reason // "reading unavailable"' <<<"$reading")"
    if [[ -n "$unknown_reason" ]]; then
      QUOTA_GATE_REASON="Codex quota reading unknown: $unknown_reason"
    fi
    log "quota ${what} (codex): ${QUOTA_GATE_REASON}; no new card, active work may finish"
    return 1
  fi
  settings="$(quota_reserve_settings "$mandate_path" "$repo_root")"
  IFS=$'\t' read -r reserve action window <<<"$settings"
  reserve_window="$(quota_reserve_window_for_family "$family")"
  QUOTA_GATE_RESOLVED_WINDOW="${window:-default}"
  curfew="$(quota_schedule_curfew_window "$mandate_path" || true)"
  log "quota ${what} (${family}): ${reserve}% reserve, ${action} (${QUOTA_GATE_RESOLVED_WINDOW} schedule); curfew ${curfew:+on }${curfew:-off}"
  [[ -f "$mandate_path" ]] || log "quota ${what}: no controller mandate at ${mandate_path}; reserve off until autometta init-host installs one"
  reading="$(printf '%s' "$AUTOMETTA_QUOTA_TICK_JSON" | jq -c --arg family "$family" '.families[$family]')"
  if quota_gate_reading "$reading" "$reserve" "$action" "$model" "$reserve_window"; then
    if [[ "$QUOTA_GATE_REASON" == reading\ unknown:* ]]; then
      log "quota ${what} (${family}): ${QUOTA_GATE_REASON}; dispatch remains fail-open"
    elif [[ "$QUOTA_GATE_REASON" == *"inside reserve"* ]]; then
      log "quota ${what} (${family}): ${QUOTA_GATE_REASON} (${QUOTA_GATE_RESOLVED_WINDOW} schedule); dispatch proceeds"
    fi
    return 0
  fi
  if [[ -z "$QUOTA_GATE_RESET" ]]; then
    log "quota ${what} (${family}${model:+ model ${model}}): ${QUOTA_GATE_REASON} (${QUOTA_GATE_RESOLVED_WINDOW} schedule); no dispatch this tick"
    return 1
  fi
  [[ "$mode" != probe ]] || return 1
  local session_pause=false
  [[ "$QUOTA_GATE_WINDOW" != "5-hour" ]] || session_pause=true
  budget_pause_until "$repo_root" "$QUOTA_GATE_RESET" \
    "quota reserve: ${family} ${QUOTA_GATE_WINDOW}${model:+ for ${model}}; resets at $(date -u -r "$QUOTA_GATE_RESET" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || printf '%s' "$QUOTA_GATE_RESET")" \
    "$session_pause" "$QUOTA_GATE_WINDOW"
  log "quota ${what} (${family}${model:+ model ${model}}): held in ${reserve}% reserve on ${QUOTA_GATE_WINDOW} (${QUOTA_GATE_RESOLVED_WINDOW} schedule); paused until $(date -r "$QUOTA_GATE_RESET" '+%Y-%m-%d %H:%M %Z' 2>/dev/null || printf '%s' "$QUOTA_GATE_RESET")"
  return 1
}

quota_pause_clear_if_reset() {
  local repo_root="$1" reason family window model=""
  reason="$(jq -er '
    select((.paused_until | tonumber?) > now)
    | .paused_reason | strings | select(startswith("quota reserve: "))
  ' "$(budget_file "$repo_root")" 2>/dev/null)" || return 1

  window="${reason#quota reserve: }"
  window="${window%%'; resets at '*}"
  [[ "$window" == *' '* ]] || return 1
  family="${window%% *}"
  [[ "$family" == claude || "$family" == codex ]] || return 1
  window="${window#* }"
  if [[ "$window" == *' for '* ]]; then
    model="${window##*' for '}"
    window="${window%' for '*}"
  fi
  [[ -n "$window" ]] || return 1

  local mandate_path settings reserve action
  mandate_path="${AUTOMETTA_CONTROLLER_MANDATE:-$controller_home/phat-controller-mandate.yaml}"
  settings="$(quota_reserve_settings "$mandate_path" "$repo_root")" || return 1
  IFS=$'\t' read -r reserve action _ <<<"$settings"
  [[ "$action" == hold ]] && awk -v r="$reserve" 'BEGIN { exit !(r > 0) }' || return 1

  local reading
  [[ -n "${AUTOMETTA_QUOTA_TICK_JSON:-}" ]] || quota_refresh_tick || return 1
  # The gate can admit without a matching sample, which cannot clear a pause.
  reading="$(jq -ces --arg family "$family" --arg window "$window" '
    select(length == 1) | .[0].families[$family]
    | select(.status == "known" and (.windows | type) == "array")
    | select(all(.windows[]; type == "object" and (.label | type) == "string"))
    | select(any(.windows[]; .label == $window
        and (.utilization | type == "number" and isfinite and (isnan | not))))
  ' <<<"$AUTOMETTA_QUOTA_TICK_JSON" 2>/dev/null)" || return 1
  local QUOTA_GATE_WINDOW QUOTA_GATE_RESET QUOTA_GATE_REASON
  quota_gate_reading "$reading" "$reserve" "$action" "$model" "$window" || return 1
  [[ "$QUOTA_GATE_REASON" == "outside reserve" ]] || return 1

  budget_write_atomic "$repo_root" '
    select(.paused_reason == $reason and (.paused_until | tonumber?) > now)
    | .paused_until = null | .paused_reason = null
  ' --arg reason "$reason" || return 1
  log "quota pause cleared early for ${repo_root}: ${family} ${window}"
  return 0
}

quota_gate_stage_family() {
  local repo="$1" stage="$2" role="$3" family="$4" label="$5" model="${6:-}" mode="${7:-}"
  if quota_gate_family_dispatch "$repo" "$family" "$label $stage" "$model" "$mode"; then
    return 0
  fi
  if [[ -z "$QUOTA_GATE_RESET" ]]; then
    quota_data_holds="$(jq -c --arg family "$family" --arg role "$role" --arg stage "$stage" \
      --arg reason "$QUOTA_GATE_REASON" '. + [{$family,$role,$stage,$reason}] | unique_by([.stage,.role,.family])' \
      <<< "${quota_data_holds:-[]}")"
  fi
  return 1
}

# Resolve a stage role to its family, then use the same gate as the controller
# pass. Keeping one family gate prevents the two dispatch paths drifting.
#
# A verifier is exempt from the gate when the stage's worker was itself
# dispatched under a suspended reserve (the overnight window, or an
# --ignore-reserve drain) -- .reserve_exempt, stamped at worker-dispatch time
# below. An in-flight stage is not killed by the schedule stop and must still
# reap and land once its worker finishes, even if the clock has since crossed
# back into a protected daytime window; only *new* worker dispatch is subject
# to the schedule. A stage whose worker started under the ordinary daytime
# reserve carries no exemption and its verifier is gated exactly as before
# this card.
quota_gate_role_dispatch() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" role="$4" mode="${5:-}"
  local identity family model=""
  identity="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" --arg role "$role" \
    '.stages[] | select(.id == $id) | .[$role] // empty')"
  family="$(costlog_family_for_identity "$identity")"
  if [[ "$family" == claude ]]; then
    model="$(claude_model_for_identity "$identity")"
  fi
  # The schedule stop, before the reserve and before any reading is
  # consulted: outside an explicitly armed curfew no new work starts, however
  # healthy the quota looks. Refusing here rather than pausing the repo is
  # what lets an in-flight stage still land -- a budget pause returns before
  # any stage work at all, verifier included, so a stop implemented as a
  # pause would strand the very work the card says must finish.
  if [[ "$role" == "worker" ]]; then
    if ! quota_schedule_permits_dispatch \
         "${AUTOMETTA_CONTROLLER_MANDATE:-$controller_home/phat-controller-mandate.yaml}" "$repo_root"; then
      [[ "$mode" != probe ]] || return 2
      local settings reserve action window curfew mandate_path
      mandate_path="${AUTOMETTA_CONTROLLER_MANDATE:-$controller_home/phat-controller-mandate.yaml}"
      settings="$(quota_reserve_settings "$mandate_path" "$repo_root")"
      IFS=$'\t' read -r reserve action window <<<"$settings"
      curfew="$(quota_schedule_curfew_window "$mandate_path" || true)"
      log "schedule stop ${role} ${stage_id} (${family}): ${QUOTA_SCHEDULE_STOP_REASON}; ${reserve}% reserve, ${action} (${window:-default} schedule); curfew ${curfew:+on }${curfew:-off}; no new dispatch this tick"
      return 1
    fi
    local pace_worker pace_verifier
    pace_worker="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .worker // empty')"
    pace_verifier="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .verifier // empty')"
    if ! quota_card_pace_permits "$repo_root" "$pace_worker" "$pace_verifier"; then
      log "quota pace ${role} ${stage_id}: ${QUOTA_GATE_REASON}; no new card, active work may finish"
      return 1
    fi
    [[ -z "$QUOTA_GATE_REASON" ]] || log "quota pace ${role} ${stage_id}: ${QUOTA_GATE_REASON}"
    if [[ "$family" != claude ]] \
       && { quota_family_role_uses_subscription "$repo_root" claude "$pace_worker" worker \
         || quota_family_role_uses_subscription "$repo_root" claude "$pace_verifier" verifier; }; then
      local claude_identity claude_model
      if [[ "$(agent_family_for_identity "$pace_worker")" == claude ]]; then
        claude_identity="$pace_worker"
      else
        claude_identity="$pace_verifier"
      fi
      claude_model="$(claude_model_for_identity "$claude_identity")"
      quota_gate_stage_family "$repo_root" "$stage_id" worker claude card "$claude_model" "$mode" || return 1
    fi
  fi
  if quota_codex_card_policy; then
    local worker_id verifier_id uses_codex=false
    worker_id="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .worker // empty')"
    verifier_id="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .verifier // empty')"
    if quota_codex_role_uses_subscription "$repo_root" "$worker_id" worker || quota_codex_role_uses_subscription "$repo_root" "$verifier_id" verifier; then
      uses_codex=true
    fi
    if [[ "$role" == worker && "$uses_codex" == true ]]; then
      quota_gate_stage_family "$repo_root" "$stage_id" worker codex card "" "$mode" || return 1
      [[ "$family" != codex ]] || return 0
    elif [[ "$role" == verifier && "$family" == codex ]]; then
      log "quota verifier ${stage_id} (codex): finishing the admitted card; overage permitted"
      return 0
    elif [[ "$family" == codex ]]; then
      return 0
    fi
  fi
  if [[ "$role" == "verifier" ]]; then
    local exempt
    exempt="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
      '[.stages[] | select(.id == $id)][0].reserve_exempt // false')"
    if [[ "$exempt" == "true" ]]; then
      log "quota verifier ${stage_id} (${family}): reserve exempt, worker was dispatched under a suspended reserve; dispatch proceeds"
      return 0
    fi
  fi
  quota_gate_stage_family "$repo_root" "$stage_id" "$role" "$family" "$role" "$model" "$mode"
}

# Only status 1 permits stepping past the card. Status 2 is a schedule stop.
probe_worker_quota() {
  # Publish data holds while keeping the probe's gate results local to the scan.
  local quiet_dispatch_scan=true
  local QUOTA_GATE_WINDOW="" QUOTA_GATE_RESET="" QUOTA_GATE_REASON=""
  local QUOTA_GATE_RESOLVED_WINDOW="" QUOTA_SCHEDULE_STOP_REASON=""
  quota_gate_role_dispatch "$@" worker probe
}

repair_worktree_available() {
  local repo="$1" stage="$2" mode="${3:-check-unclaimed}"
  if [[ "$mode" == check-housekeeping || -e "$repo/state/repair-claims/$stage.json" ]]; then
    python3 "$script_dir/lib/repair_activity.py" "$mode" "$repo" "$stage"
  fi
}

# A terminal stall marker records a fault that another attempt cannot clear:
# a content refusal, a configuration fault, a run worktree or dispatch base
# that would not resolve, a missing card, a verifier's tree edits or a spend kill.
# Retrying could repeat the fault or discard evidence, so neither automatic
# retry nor bulk repair selects it. The stored value is matched exactly.
is_terminal_stall_marker() {
  case "$1" in
    dispatch_configuration_fault:*|run_worktree_failed|dispatch_base_tip_unresolved|card_missing|verifier_content_refusal|verifier_changed_tree|heartbeat_spend_kill) return 0 ;;
  esac
  return 1
}

# repair_mode: the unattended, every-subscriber form of requeue-stage.sh.
#
# A stage sitting in stalled or failed is usually an infrastructure casualty:
# an agent that died, an envelope that never arrived, a worktree the sandbox
# refused to write. Repair puts those back in the queue. A stalled or failed
# stage with a terminal stall marker is not a casualty but a fault another
# attempt would repeat, so repair skips it, reports it on its own line and
# leaves its status, marker and counters untouched for a person to decide.
# Repair does not touch in_progress (a live worker owns it), verifier_failed
# (that is a verdict, not a casualty, and re-running it without re-briefing
# the card just buys the same FAIL again) or superseded (a person decided the
# card should not run, and repairing it back into the queue would overturn
# that decision unattended).
#
# The per-stage mechanics are requeue-stage.sh's, called rather than copied:
# a stage reset has to remove the run worktree and branch, kill any live
# agent, purge the stale handoff and verifier artefacts, and refuse to
# unlatch a halt whose spend cap is still blown. Two implementations of that
# would drift, and the drift would only show up as a tick dispatching a
# verifier at unfixed code.
#
# repair_attempts caps the loop at AUTOMETTA_REPAIR_ATTEMPT_CAP
# (default 2). A stage that stalls twice after repair is not an
# infrastructure casualty; it stays down for a human, and the field is the
# audit trail that says how many goes it had.
repair_mode() {
  if ! command -v yq >/dev/null 2>&1; then
    log "repair: yq is required but missing, aborting"
    exit 1
  fi

  # Deprecated for one release: PHAT_CONTROLLER_REPAIR_ATTEMPT_CAP.
  local attempt_cap="${AUTOMETTA_REPAIR_ATTEMPT_CAP:-${PHAT_CONTROLLER_REPAIR_ATTEMPT_CAP:-2}}"
  local requeue_script="$script_dir/requeue-stage.sh"
  if [[ ! -x "$requeue_script" ]]; then
    log "repair: ${requeue_script} missing or not executable, aborting"
    exit 1
  fi

  local subscriber_file
  local total_requeued=0 total_card_missing=0 total_capped=0 total_blocked=0
  while IFS= read -r subscriber_file; do
    [[ -n "$subscriber_file" ]] || continue
    local enabled repo_path manifest_path
    enabled="$(read_subscriber_field "$subscriber_file" "enabled")"
    repo_path="$(read_subscriber_field "$subscriber_file" "repo_path")"
    manifest_path="$(read_subscriber_field "$subscriber_file" "manifest_path")"
    if [[ "$enabled" != "true" ]]; then
      continue
    fi
    if [[ -z "$repo_path" || ! -d "$repo_path" ]]; then
      log "repair: invalid repo_path in ${subscriber_file}"
      continue
    fi

    local state_yaml="$repo_path/state/state.yaml"
    if [[ ! -s "$state_yaml" ]] || ! state_json "$state_yaml" >/dev/null 2>&1; then
      log "repair: state.yaml missing or unreadable for ${repo_path}, skipping"
      continue
    fi

    # A repo over a spend cap can requeue but cannot dispatch, so repairing
    # it spends repair attempts against a wall. Ask once, before touching any
    # stage, rather than discovering it partway through and leaving half the
    # queue reset. requeue-stage.sh refuses on the same predicate.
    local blown=""
    if [[ -f "$repo_path/state/budget.json" ]]; then
      blown="$(budget_spend_caps_blown "$repo_path")"
    fi
    if [[ -n "$blown" ]]; then
      log "repair: ${repo_path} skipped, spend caps still exhausted (${blown}); the next UTC window resets the counters, or raise the cap deliberately"
      total_blocked=$((total_blocked + 1))
      continue
    fi

    # Take the same lock a tick takes. Requeueing a stage under a running
    # tick would race its state writes and could remove a run worktree out
    # from under a worker the tick has just spawned.
    if ! acquire_repo_lock "$repo_path"; then
      log "repair: ${repo_path} is locked by a running tick, skipping"
      continue
    fi

    # Snapshot the candidates before mutating anything: requeue-stage.sh
    # rewrites the whole state file, so repairing one stage must not change
    # which other stages this pass considers.
    local candidates
    candidates="$(state_json "$state_yaml" | jq -r \
      '.stages[] | select(.status == "stalled" or .status == "failed")
       | [.id, .status, (.repair_attempts // 0),
          (.stall_marker | if type == "string" then . else "" end)] | @tsv')"

    local stage_id status repair_attempts stall_marker
    while IFS=$'\t' read -r stage_id status repair_attempts stall_marker; do
      [[ -n "$stage_id" ]] || continue
      if is_terminal_stall_marker "$stall_marker"; then
        log "repair: ${repo_path} ${stage_id} skipped, terminal stall marker ${stall_marker}; staying ${status}, not requeued"
        continue
      fi
      [[ "$repair_attempts" =~ ^[0-9]+$ ]] || repair_attempts=0
      repair_worktree_available "$repo_path" "$stage_id" || continue

      if (( repair_attempts >= attempt_cap )); then
        log "repair: ${repo_path} ${stage_id} at repair cap (${repair_attempts}/${attempt_cap}), staying ${status}"
        total_capped=$((total_capped + 1))
        continue
      fi

      # Never requeue cardless work. Without a card the next dispatch has no
      # prompt, so the stage would stall again immediately and burn one of
      # its remaining attempts doing it.
      local card_path
      card_path="$(stage_card_for_id "$repo_path" "$stage_id" "$manifest_path")"
      if [[ -z "$card_path" ]]; then
        state_apply_json "$state_yaml" \
          '(.stages[] | select(.id == $id)).stall_marker = "card_missing"' \
          --arg id "$stage_id"
        log "repair: ${repo_path} ${stage_id} stage card no longer resolves; marked card_missing, not requeued"
        total_card_missing=$((total_card_missing + 1))
        continue
      fi

      local rq_rc=0
      "$requeue_script" "$repo_path" "$stage_id" >/dev/null 2>&1 || rq_rc=$?
      case "$rq_rc" in
        0)
          state_apply_json "$state_yaml" \
            '(.stages[] | select(.id == $id)).repair_attempts =
               (((.stages[] | select(.id == $id) | .repair_attempts) // 0) + 1)' \
            --arg id "$stage_id"
          log "repair: ${repo_path} ${stage_id} requeued ${status} -> pending (repair_attempts now $((repair_attempts + 1)))"
          total_requeued=$((total_requeued + 1))
          ;;
        3)
          # A cap was blown between the precheck above and this call. The
          # stage is reset but its halt stands, so stop here rather than
          # resetting the rest of the queue behind the same wall.
          log "repair: ${repo_path} went over a spend cap mid-pass at ${stage_id}; stopping repair for this repo"
          total_blocked=$((total_blocked + 1))
          break
          ;;
        *)
          log "repair: ${repo_path} ${stage_id} requeue failed (exit ${rq_rc}), left ${status}"
          total_blocked=$((total_blocked + 1))
          ;;
      esac
    done <<< "$candidates"

    release_repo_lock "$repo_path"
  done < <(sort_subscribers)

  log "repair summary: requeued=${total_requeued} card_missing=${total_card_missing} capped=${total_capped} blocked=${total_blocked}"
  exit 0
}

reset_repo_halt() {
  local repo_path="$1" reset_tokens="$2"
  local budget_path="$repo_path/state/budget.json"
  local before_reason before_ticks still_over
  before_reason="$(jq -r '.halt_reason // "none"' "$budget_path")"
  before_ticks="$(jq -r '"\(.clock_ticks_used)/\(.clock_tick_cap)"' "$budget_path")"
  still_over="$(set -e; budget_reset_halt "$repo_path" "$reset_tokens")"
  if [[ -n "$still_over" ]]; then
    log "reset halt state for ${repo_path} (was ${before_reason}, ticks ${before_ticks}); tick and failure counters cleared but ${still_over} is still over cap, so the halt stays latched"
  else
    log "reset halt state for ${repo_path} (was ${before_reason}, ticks ${before_ticks}); counters cleared"
  fi
}

reset_scoped_halt() (
  local target="$1" repo_path registrations subscriber_file enabled registered matches=0
  if ! repo_path="$(CDPATH= cd -P -- "$target" 2>/dev/null && pwd -P)"; then
    log "--reset-halt: repo path does not resolve to a directory: $target"
    return 1
  fi

  registrations="$(sort_subscribers)"
  while IFS= read -r subscriber_file; do
    [[ -n "$subscriber_file" ]] || continue
    enabled="$(read_subscriber_field "$subscriber_file" enabled)"
    [[ "$enabled" == true ]] || continue
    registered="$(read_subscriber_field "$subscriber_file" repo_path)"
    if [[ -n "$registered" && "$repo_path" -ef "$registered" ]]; then
      matches=$((matches + 1))
    fi
  done <<< "$registrations"
  if (( matches != 1 )); then
    log "--reset-halt: expected exactly one enabled registration for $repo_path, found $matches"
    return 1
  fi

  if ! acquire_repo_lock "$repo_path"; then
    log "--reset-halt: could not acquire the tick lock for $repo_path"
    return 1
  fi
  trap 'release_repo_lock "$repo_path"' EXIT

  if ! budget_readable "$repo_path"; then
    log "--reset-halt: budget file missing or unreadable for $repo_path"
    return 1
  fi
  reset_repo_halt "$repo_path" false
)

reset_halts_mode() {
  local reset_tokens="${1:-false}"
  local subscriber_file
  while IFS= read -r subscriber_file; do
    [[ -n "$subscriber_file" ]] || continue
    local enabled repo_path budget_path
    enabled="$(read_subscriber_field "$subscriber_file" "enabled")"
    repo_path="$(read_subscriber_field "$subscriber_file" "repo_path")"
    if [[ "$enabled" != "true" ]]; then
      continue
    fi
    if [[ -z "$repo_path" || ! -d "$repo_path" ]]; then
      log "invalid repo_path in ${subscriber_file}"
      continue
    fi
    budget_path="$repo_path/state/budget.json"
    if [[ ! -f "$budget_path" ]]; then
      log "budget file missing for ${repo_path}, skipping reset"
      continue
    fi
    reset_repo_halt "$repo_path" "$reset_tokens"
  done < <(sort_subscribers)
  exit 0
}

# read_subscriber_field and sort_subscribers now live in scripts/subscribers.sh,
# sourced above, so a fleet refresh walks the registry by exactly the rules this
# tick walks it by.

manifest_patterns() {
  local repo_root="$1"
  local manifest_path="$2"
  if [[ -n "$manifest_path" && -f "$manifest_path" ]]; then
    yq -r '.stage_card_globs[]? // empty' "$manifest_path" 2>/dev/null || true
  elif [[ -f "$repo_root/.autometta.local.yaml" ]]; then
    yq -r '.stage_card_globs[]? // empty' "$repo_root/.autometta.local.yaml" 2>/dev/null || true
  fi
  printf '%s\n' 'stage-cards/*.md'
  # Legacy fallback for subscribers that used the former common layout.
  printf '%s\n' 'docs/stages/*.md'
  # Legacy fallback for Autometta's former self-host layout.
  printf '%s\n' 'examples/self-host/*.md'
}

stage_card_for_id() {
  local repo_root="$1"
  local stage_id="$2"
  local manifest_path="${3:-}"
  local card=""
  local pattern search_path candidate
  while IFS= read -r pattern; do
    [[ -n "$pattern" ]] || continue
    if [[ "$pattern" = /* ]]; then
      search_path="$pattern"
    else
      search_path="$repo_root/$pattern"
    fi
    while IFS= read -r candidate; do
      [[ -n "$candidate" ]] || continue
      if [[ "$(basename "$candidate" .md)" == "$stage_id" ]]; then
        card="$candidate"
        break 2
      fi
    done < <(compgen -G "$search_path" || true)
  done < <(manifest_patterns "$repo_root" "$manifest_path")
  printf '%s\n' "$card"
}

state_json() {
  local state_yaml="$1"
  yq -o=json '.' "$state_yaml"
}

ensure_yq_or_halt() {
  local repo_root="$1"
  local miss="$repo_root/state/yq-missing"
  if command -v yq >/dev/null 2>&1; then
    rm -f "$miss" || return 1
    return 0
  fi
  if [[ ! -e "$miss" ]]; then
    : >"$miss" || return 1
    log "yq is missing, skipping this tick for ${repo_root}"
    return 2
  fi
  log "yq is required but missing, halting tick for ${repo_root}"
  budget_halt "$repo_root" "yq-missing"
  return 1
}

worker_budget_seconds_from_card() {
  local card_path="$1"
  local budget_line value unit
  budget_line="$(grep -A5 '^## Budget' "$card_path" | grep -E 'Worker wall-clock' | head -n1 || true)"
  # NB: bash 3.2 (macOS default) does not support \b in [[ =~ ]] regex.
  # Anchor units with an explicit "followed by non-letter or end" group instead.
  if [[ "$budget_line" =~ ([0-9]+)[[:space:]]*(seconds?|secs?|s)([^[:alpha:]]|$) ]]; then
    value="${BASH_REMATCH[1]}"
    printf '%s\n' "$value"
    return 0
  fi
  if [[ "$budget_line" =~ ([0-9]+)[[:space:]]*(minutes?|mins?|m)([^[:alpha:]]|$) ]]; then
    value="${BASH_REMATCH[1]}"
    printf '%s\n' "$((value * 60))"
    return 0
  fi
  log "warning: could not parse worker wall-clock budget from ${card_path}, defaulting to 600 seconds"
  printf '600\n'
}

verifier_budget_seconds_from_card() {
  local card_path="$1"
  local budget_line value
  budget_line="$(grep -A5 '^## Budget' "$card_path" | grep -E 'Verifier wall-clock' | head -n1 || true)"
  if [[ "$budget_line" =~ ([0-9]+)[[:space:]]*(seconds?|secs?|s)([^[:alpha:]]|$) ]]; then
    value="${BASH_REMATCH[1]}"
    printf '%s\n' "$value"
    return 0
  fi
  if [[ "$budget_line" =~ ([0-9]+)[[:space:]]*(minutes?|mins?|m)([^[:alpha:]]|$) ]]; then
    value="${BASH_REMATCH[1]}"
    printf '%s\n' "$((value * 60))"
    return 0
  fi
  log "warning: could not parse verifier wall-clock budget from ${card_path}, defaulting to 600 seconds"
  printf '600\n'
}

stage_started_epoch() {
  local started_at="$1"
  python3 - "$started_at" <<'PY'
import datetime
import sys

value = sys.argv[1]
if not value or value == "null":
    raise SystemExit(1)
dt = datetime.datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc)
print(int(dt.timestamp()))
PY
}

# The label for the most recent instant dispatch configuration fault.
INSTANT_DISPATCH_FAULT_REASON=""

# log_written_seconds_after_start <log_path> <started_at>
# Print the seconds from a role's start (ISO 8601 or epoch) to its log's last
# write, which may be negative. Returns 1 when either time cannot be read.
log_written_seconds_after_start() {
  local log_path="$1" started_at="$2" started_epoch log_epoch
  if [[ "$started_at" =~ ^[0-9]+$ ]]; then
    started_epoch="$started_at"
  else
    started_epoch="$(stage_started_epoch "$started_at" 2>/dev/null || true)"
  fi
  [[ "$started_epoch" =~ ^[0-9]+$ ]] || return 1
  if ! log_epoch="$(stat -f '%m' "$log_path" 2>/dev/null)"; then
    log_epoch="$(stat -c '%Y' "$log_path" 2>/dev/null || true)"
  fi
  [[ "$log_epoch" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n' "$((log_epoch - started_epoch))"
}

dispatch_configuration_fault_line() {
  local log_path="$1" limit="${2:-200}" binary_mode="${3:-binary}"
  # `failed to resolve` and `op exit N` are op-fetch's two shapes for a
  # credential lookup that never reached 1Password. On 2026-09-03 a dead
  # resolver produced `op-fetch: error: failed to resolve
  # CLAUDE_CODE_OAUTH_TOKEN (op exit 1)` twice, and because neither shape was
  # listed here each launch was charged to the failure cap as a worker stall
  # rather than halting once with the real reason.
  local matched
  # Preserve NULs as non-ASCII boundaries when reading a log as text.
  matched="$(grep --binary-files="$binary_mode" -Eim1 \
    "unknown (option|argument)|unrecognized (option|argument)|unexpected argument|invalid (option|argument)|^usage:|command not found|no such file or directory|not logged in|auth-route resolver failed|op-fetch not on path|requires .*auth_mode|failed to resolve|op exit [0-9]+" \
    "$log_path" | LC_ALL=C tr '\000' '\377')" || return 1
  printf '%s' "$matched" | tr -d '\r' | cut -c1-"$limit"
  return 0
}

dispatch_configuration_fault_label() {
  python3 -c '
import re
import sys

line = sys.stdin.buffer.read().decode("ascii", errors="replace")
resolved = re.search(
    r"(?i:failed to resolve) ([A-Z][A-Z0-9_]{0,63}) \((?i:op exit) ([0-9]{1,3})\)",
    line, re.ASCII,
)
exit_code = re.search(r"op exit ([0-9]{1,3})(?![0-9])", line, re.IGNORECASE | re.ASCII)
if resolved:
    print(f"credential lookup failed for {resolved[1]} (op exit {resolved[2]})")
elif exit_code:
    print(f"credential lookup failed (op exit {exit_code[1]})")
else:
    labels = (
        (r"failed to resolve|op exit", "credential lookup failed"),
        (r"not logged in", "CLI not logged in"),
        (r"auth-route resolver failed", "auth route resolver failed"),
        (r"op-fetch not on path", "op-fetch not on PATH"),
        (r"requires.*auth_mode", "auth mode mismatch"),
        (r"command not found", "command not found"),
        (r"no such file or directory", "file not found"),
    )
    for pattern, label in labels:
        if re.search(pattern, line, re.IGNORECASE | re.ASCII):
            print(label)
            break
    else:
        print("CLI usage error")
'
}

# A dead dispatch with no completion artefact is a configuration fault only
# when the remaining evidence agrees: it ended almost immediately, produced a
# tiny log, and that log contains a CLI usage, executable, or auth-route error.
# Keeping this conjunction narrow means an ordinary verifier crash still uses
# the existing bounded retry path.
is_instant_dispatch_configuration_fault() {
  local log_path="$1"
  local started_at="$2"
  local completion_path="$3"
  INSTANT_DISPATCH_FAULT_REASON=""

  [[ ! -e "$completion_path" && -f "$log_path" ]] || return 1

  local log_size
  log_size="$(wc -c < "$log_path" 2>/dev/null | tr -d '[:space:]')"
  [[ "$log_size" =~ ^[0-9]+$ ]] || return 1
  (( log_size > 0 && log_size <= 512 )) || return 1

  local elapsed
  elapsed="$(log_written_seconds_after_start "$log_path" "$started_at")" || return 1
  (( elapsed >= 0 && elapsed <= 2 )) || return 1

  local matched
  matched="$(LC_ALL=C dispatch_configuration_fault_line "$log_path" 512 text)" || return 1
  INSTANT_DISPATCH_FAULT_REASON="$(printf '%s' "$matched" | dispatch_configuration_fault_label)" || return 1
  return 0
}

# Status 78 carries one allowlisted diagnostic, separate from contract status 65.
verifier_route_refusal() {
  local pattern='^verifier-route-refused (env:AUTOMETTA_(CLAUDE|CODEX)_MODE(_VERIFIER)?|manifest:auth\.(claude|codex)\.(verifier\.)?mode|default|resolver) (invalid-mode|local-mode-refused|credential-ref-unavailable|resolution-failed)$'
  local line
  while IFS= read -r line; do
    if [[ "$line" =~ $pattern ]]; then
      jq -nc --arg source "${BASH_REMATCH[1]}" --arg reason "${BASH_REMATCH[6]}" \
        '{role:"verifier", source:$source, reason:$reason}'
      return
    fi
  done < "$1"
  return 1
}

verifier_route_candidate() (
  local repo="$1" stage="$2" card="$3" work head git_dir worktree_id objects scratch tree envelope digest
  local verifier card_digest
  work="$(worktree_path_for_stage "$repo" "$stage")" || return 1
  head="$(git -C "$work" rev-parse HEAD)" || return 1
  reassessment_checkout_matches "$repo" "$stage" "$head" || return 1
  git_dir="$(git -C "$work" rev-parse --absolute-git-dir)" || return 1
  worktree_id="$(python3 -c 'import os,sys; s=os.stat(sys.argv[1]); print(f"{s.st_dev}:{s.st_ino}")' "$git_dir")" || return 1
  objects="$(git -C "$work" rev-parse --path-format=absolute --git-path objects)" || return 1
  scratch="$(mktemp -d)" || return 1
  trap 'rm -rf "$scratch"' EXIT
  # Compute the tree the verifier would see without writing to the run's index or object store.
  tree="$(GIT_OBJECT_DIRECTORY="$scratch" GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects" stacked_worktree_tree "$work")" || return 1

  envelope="$(worker_envelope_path "$repo" "$stage")" || return 1
  jq -es --arg id "$stage" 'length == 1 and (.[0] | .stage_id == $id and .status == "pass")' "$envelope" >/dev/null || return 1
  digest="$(shasum -a 256 < "$envelope")" || return 1
  verifier="$(sed -n 's/^- \*\*Verifier:\*\* //p' "$card" | head -n1)" || return 1
  [[ -n "$verifier" ]] || return 1
  card_digest="$(shasum -a 256 < "$card")" || return 1
  jq -nc --arg worktree_id "$worktree_id" --arg head "$head" --arg tree "$tree" \
    --arg envelope "${envelope#"$repo/"}" --arg digest "${digest%% *}" --arg verifier "$verifier" \
    --arg card_digest "${card_digest%% *}" \
    '{worktree_id:$worktree_id, head:$head, tree:$tree, card_sha256:$card_digest,
      envelope:$envelope, envelope_sha256:$digest, verifier:$verifier}'
)

halt_dispatch_configuration_fault() {
  local repo_root="$1"
  local stage_id="$2"
  local role="$3"
  local return_reserved_attempt="${4:-true}"
  local detail="${5:-}"
  local route_fault="${6:-null}" card_path="${7:-}"
  local state_yaml="$repo_root/state/state.yaml"
  local loop_verifier=false
  local halt_reason="dispatch-configuration-fault"
  [[ -z "$detail" ]] || halt_reason="dispatch-configuration-fault: $detail"

  if [[ "$route_fault" != null ]]; then
    local candidate halted_at
    candidate="$(verifier_route_candidate "$repo_root" "$stage_id" "$card_path" 2>/dev/null)" || candidate=null
    # Latch first. A failed state write must leave dispatch stopped.
    budget_halt "$repo_root" "$halt_reason" "dispatch-configuration-fault" || return 1
    halted_at="$(jq -er .halted_at "$(budget_file "$repo_root")")" || return 1
    route_fault="$(jq -c --arg ts "$halted_at" --argjson candidate "$candidate" \
      '. + {halted_at:$ts, candidate:$candidate}' <<<"$route_fault")" || return 1
  fi

  if [[ "$role" == "verifier" ]]; then
    [[ "$(fix_loop_stage "$state_yaml")" != "$stage_id" ]] || loop_verifier=true
    # Attempts are reserved immediately before spawn. Return this one because
    # verification never began. A pre-spawn assertion passes false because no
    # attempt has been reserved yet.
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)).verifier_attempts =
         (if $return_attempt
          then ([((.stages[] | select(.id == $id) | .verifier_attempts // 0) - 1), 0] | max)
          else ((.stages[] | select(.id == $id) | .verifier_attempts // 0))
          end)
       | (.stages[] | select(.id == $id)).verifier_pid = null
       | (.stages[] | select(.id == $id)) |=
         (if $fault == null then del(.verifier_route_fault)
          else .verifier_route_fault = ($fault + {run_id:.run_id, started_at:.started_at,
                                                  verifier_attempts:.verifier_attempts})
          end)
       | if $loop then . else
           (.stages[] | select(.id == $id)).status = "stalled"
           | (.stages[] | select(.id == $id)).stall_marker = ("dispatch_configuration_fault:" + $role)
           | .current_stage = null
         end' \
      --arg id "$stage_id" --arg role "$role" --argjson return_attempt "$return_reserved_attempt" \
      --argjson loop "$loop_verifier" --argjson fault "$route_fault" || return 1
  else
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)).worker_pid = null
       | (.stages[] | select(.id == $id)).status = "stalled"
       | (.stages[] | select(.id == $id)).stall_marker = ("dispatch_configuration_fault:" + $role)
       | .current_stage = null' \
      --arg id "$stage_id" --arg role "$role"
  fi
  # halt_reasons keeps the bare category so the space-split ledger stays a list of one token.
  if [[ "$loop_verifier" != true ]]; then
    pipeline_release_tails "$state_yaml" "$stage_id"
    stacked_after_head_resolution "$state_yaml" "$stage_id"
  fi
  if [[ "$route_fault" == null ]]; then
    budget_halt "$repo_root" "$halt_reason" "dispatch-configuration-fault"
  fi
}

# Resolve the worker's dispatch envelope path for a stage: the current
# writer location (state/envelopes/<id>.json) if a file is there, else the
# legacy state/handoffs/<id>.json a subscriber still vendoring the
# pre-card-104 worker-prompt.md would have written, else the current
# location by default (the case where neither exists yet). The new path
# always wins when both are present -- see docs/dispatch-contract.md
# (envelope migration) for why the old one is still read at all.
worker_envelope_path() {
  local repo_root="$1"
  local stage_id="$2"
  local new_path="$repo_root/state/envelopes/${stage_id}.json"
  local old_path="$repo_root/state/handoffs/${stage_id}.json"
  if [[ ! -f "$new_path" && -f "$old_path" ]]; then
    printf '%s\n' "$old_path"
  else
    printf '%s\n' "$new_path"
  fi
}

# A completion file can be absent because the agent omitted it, or because a
# relative state/ path resolved into a private directory inside a damaged run
# worktree. Only the latter is a dispatch fault. Return 0 when the fault was
# handled so callers stop before charging or blaming the role.
handle_missing_completion_dispatch_fault() {
  local repo_root="$1"
  local stage_id="$2"
  local role="$3"
  local completion_path="$4"

  [[ ! -f "$completion_path" ]] || return 1
  if assert_run_worktree_state_link "$repo_root" "$stage_id"; then
    return 1
  fi

  halt_dispatch_configuration_fault "$repo_root" "$stage_id" "$role"
  pipeline_after_member_failure "$repo_root/state/state.yaml" "$stage_id"
  if [[ "$role" == "verifier" ]]; then
    log "stage ${stage_id} dispatch fault: verifier artefact is missing while the run worktree state symlink is invalid; reserved attempt returned (dispatch-configuration-fault)"
  else
    log "stage ${stage_id} dispatch fault: worker dispatch envelope is missing while the run worktree state symlink is invalid (dispatch-configuration-fault)"
  fi
  return 0
}

# Fail a pending role before spawn when its relative completion path cannot
# reach the shared state store. No verifier attempt exists yet on this path.
guard_run_worktree_state_before_dispatch() {
  local repo_root="$1"
  local stage_id="$2"
  local role="$3"

  if assert_run_worktree_state_link "$repo_root" "$stage_id"; then
    return 0
  fi
  halt_dispatch_configuration_fault "$repo_root" "$stage_id" "$role" false
  pipeline_after_member_failure "$repo_root/state/state.yaml" "$stage_id"
  log "stage ${stage_id} dispatch fault: ${role} not started because the run worktree state symlink is invalid; no attempt reserved (dispatch-configuration-fault)"
  return 1
}

# Apply a jq filter to state.yaml. Pass values via --arg / --argjson rather
# than string interpolation: a stage id with a quote or backslash would
# otherwise break the filter (or worse). Trailing args are forwarded to jq.
state_apply_json() {
  local state_yaml="$1"
  local jq_filter="$2"
  shift 2
  local cur_json tmp_json tmp_yaml lifecycle_changed
  cur_json="$(mktemp)"
  tmp_json="$(mktemp)"
  tmp_yaml="$(mktemp)"

  # Read guard: refuse to derive a new state from an unreadable or empty
  # current state. An empty read would otherwise cascade through jq into an
  # empty write, destroying the (gitignored, un-backed-up) state file.
  if ! state_json "$state_yaml" > "$cur_json" 2>/dev/null || [[ ! -s "$cur_json" ]]; then
    log "state_apply_json: current state ${state_yaml} unreadable or empty; refusing to mutate"
    rm -f "$cur_json" "$tmp_json" "$tmp_yaml"
    return 1
  fi

  jq "$@" "$jq_filter" "$cur_json" > "$tmp_json"

  # Write guard: the result must be non-empty, valid JSON, and still an
  # object carrying a .stages array. Never let a degenerate document
  # (e.g. {"stages":[]} or null) overwrite good state.
  if [[ ! -s "$tmp_json" ]] || ! lifecycle_changed="$(python3 - "$tmp_json" "$cur_json" 2>/dev/null <<'PY'
from datetime import datetime, timezone
import json
import sys
with open(sys.argv[1]) as source:
    after = json.load(source)
if not isinstance(after, dict) or not isinstance(after.get("stages"), list):
    sys.exit(1)
with open(sys.argv[2]) as source:
    before = json.load(source)
def lifecycle(doc, mask_fix_loops=False):
    def field(stage, key):
        value = stage.get(key)
        if key == "fix_loop":
            loop = value or {}
            return loop.get("state"), loop.get("opened_at")
        if (mask_fix_loops and key == "status" and (stage.get("fix_loop") or {}).get("state") == "open"
                and value in ("stalled", "verifier_failed", "failed")):
            return "in_progress"
        return value

    keys = ("id", "status", "integration", "run_id")
    if mask_fix_loops:
        keys += ("fix_loop",)
    return [{key: field(stage, key) for key in keys}
            if isinstance(stage, dict) else stage for stage in doc.get("stages", [])]
if lifecycle(before) != lifecycle(after):
    previous = {row.get("id"): row.get("status") for row in before.get("stages", []) if isinstance(row, dict)}
    blocked = [row for row in after["stages"] if isinstance(row, dict)
               and row.get("status") in ("stalled", "verifier_failed", "failed")
               and row["status"] != previous.get(row.get("id"))]
    if blocked:
        # Worktree setup can stall before started_at exists. Stamp the transition
        # itself so a later attempt cannot inherit the earlier decision notice.
        stamp = datetime.now(timezone.utc).isoformat()
        for row in blocked:
            row["blocked_at"] = stamp
        with open(sys.argv[1], "w") as target:
            json.dump(after, target)
if lifecycle(before, True) != lifecycle(after, True):
    print("changed")
PY
)"; then
    log "state_apply_json: refusing to write degenerate state to ${state_yaml} (filter: ${jq_filter})"
    rm -f "$cur_json" "$tmp_json" "$tmp_yaml"
    return 1
  fi

  # Render guard: a failed or empty YAML render must not replace the state.
  # Callers often run this where errexit is suspended, so refuse explicitly.
  if ! yq -P '.' "$tmp_json" > "$tmp_yaml" || [[ ! -s "$tmp_yaml" ]]; then
    log "state_apply_json: yq render of new state failed or was empty; ${state_yaml} left untouched"
    rm -f "$cur_json" "$tmp_json" "$tmp_yaml"
    return 1
  fi

  # state.yaml is gitignored and the state branch cannot persist it, so this
  # rolling backup is its only recovery point. Snapshot the prior good copy
  # before replacing it.
  cp -p "$state_yaml" "${state_yaml}.bak" 2>/dev/null || true

  if ! mv "$tmp_yaml" "$state_yaml"; then
    log "state_apply_json: could not move the rendered state over ${state_yaml}"
    rm -f "$cur_json" "$tmp_json" "$tmp_yaml"
    return 1
  fi
  if [[ "$lifecycle_changed" == changed ]]; then
    # A blocked state belongs to the tick while the loop is open. Show the
    # lifecycle producer the blocked transition only when the loop parks it.
    local lifecycle_view='(.stages[]?
      | select(.fix_loop.state == "open" and (.status | IN("stalled", "verifier_failed", "failed"))))
      .status = "in_progress"'
    python3 "$script_dir/lib/lifecycle_events.py" state "$(dirname "$(dirname "$state_yaml")")" \
      <(jq "$lifecycle_view" "$cur_json") <(jq "$lifecycle_view" "$tmp_json") 2>/dev/null || true
  fi
  rm -f "$cur_json" "$tmp_json"
}

# A zero count starts a new run of consecutive failures. Clear old marks
# lazily so every existing budget reset keeps its current behaviour.
stage_record_failure() {
  local repo="$1" yaml="$2" stage="$3" clear_marks
  clear_marks="$(jq -r '(.consecutive_failures // 0) == 0' "$(budget_file "$repo")")" || return 1
  state_apply_json "$yaml" '
    (if $clear then del(.stages[].failure_counted) else . end)
    | (.stages[] | select(.id == $id)).failure_counted = true' \
    --arg id "$stage" --argjson clear "$clear_marks" || return 1
  budget_record_failure "$repo"
}

verifier_attempt_cap_for_stage() {
  state_json "$1" | jq -er --arg id "$2" '
    [.stages[] | select(.id == $id)]
    | if length != 1 then error("stage not unique") else .[0] end
    | if has("verifier_attempt_cap") then
        .verifier_attempt_cap as $cap
        | (if .verifier_attempt_cap_reason == "bounded fix loop" and .fix_loop != null
           then 1000 + .fix_loop.rounds_limit else 1000 end) as $maximum
        | if ($cap | type) == "number" and $cap >= 1 and $cap <= $maximum
             and ($cap | floor) == $cap
             and ((.verifier_attempt_cap_reason // "") | type) == "string"
             and ((.verifier_attempt_cap_reason // "") | test("\\S"))
          then $cap else error("invalid verifier attempt cap or missing approval reason") end
      else 3 end'
}


# stage_snapshot_tokens: parse a worker/verifier log for its token count
# and snapshot it onto the matching stage entry in state.yaml. Sets one of
# worker_tokens / verifier_tokens (per $4) and recomputes .tokens as the
# sum of the two (treating absent halves as 0). Non-fatal: missing log,
# missing match, or non-numeric parse all silently no-op so the tick loop
# never aborts on accounting noise.
#
# Args: repo_root, state_yaml, stage_id, log_path, role (worker|verifier)
# role_started_epoch: epoch seconds at which a stage role was dispatched, or
# 0 when unknown. Scopes transcript token accounting to this dispatch.
role_started_epoch() {
  local state_yaml="$1"
  local stage_id="$2"
  local role="$3"
  local field started epoch
  case "$role" in
    worker) field="started_at" ;;
    verifier) field="verifier_started_at" ;;
    *) printf '0\n'; return 0 ;;
  esac
  started="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" --arg f "$field" \
    '.stages[] | select(.id == $id) | .[$f] // empty')"
  if [[ -n "$started" ]] && epoch="$(stage_started_epoch "$started" 2>/dev/null)"; then
    printf '%s\n' "$epoch"
  else
    printf '0\n'
  fi
}

# limit_refusal_pause_epoch <refusal_line> <family> [now_epoch] [with-window]
# Print the pause deadline and its source, optionally followed by its window.
limit_refusal_pause_epoch() {
  local line="$1" family="$2" now_epoch="${3:-$(date -u +%s)}"
  local reset_epoch reading_reset source window=unknown
  local weekly='(^|[^[:alnum:]])[Ww]eekly (usage )?limit'
  local session='(^|[^[:alnum:]])5[- ]hour (usage )?limit'
  if [[ "$line" =~ $weekly ]]; then window=weekly; fi
  if [[ "$line" =~ $session ]]; then window=5-hour; fi
  if reset_epoch="$(usage_limit_reset_epoch "$line" "$now_epoch")" && [[ -n "$reset_epoch" ]]; then
    source=parsed
  # A Codex rollout can still be marked known when live refresh is unavailable.
  # Check its age with the quota reader's rules and use the cached data only.
  elif [[ "$family" == claude || "$family" == codex ]] && [[ -n "${AUTOMETTA_QUOTA_TICK_JSON:-}" ]] &&
     reading_reset="$(python3 -B -c '
import json
import runpy
import sys

reader_path, family, now, cap = sys.argv[1:]
now, cap = int(now), int(cap)
reading = json.load(sys.stdin)["families"][family]
if reading["status"] != "known":
    sys.exit(0)

reader = runpy.run_path(reader_path)
parse_time = reader["parse_time"]
fetched_at = parse_time(reading.get("fetched_at"))
if fetched_at is None or now - fetched_at > reader["stale_seconds_limit"]():
    sys.exit(0)

resets = ((parse_time(window.get("resets_at")), window.get("label") or "unknown")
          for window in reading["windows"] if window["utilization"] >= 100)
earliest = min(((reset, label) for reset, label in resets if reset is not None and reset > now),
               key=lambda item: item[0], default=None)
if earliest is not None:
    reset, label = earliest
    print(f"{min(int(reset), now + cap)}\treading\t{label}")
' "$script_dir/quota-window.py" "$family" "$now_epoch" "$USAGE_LIMIT_MAX_PAUSE_SECONDS" \
       <<<"$AUTOMETTA_QUOTA_TICK_JSON" 2>/dev/null)" && [[ -n "$reading_reset" ]]; then
    IFS=$'\t' read -r reset_epoch source window <<<"$reading_reset"
  else
    reset_epoch="$(( now_epoch + 3600 ))"
    source=fallback
  fi

  if [[ "${4:-}" == with-window ]]; then
    printf '%s\t%s\t%s\n' "$reset_epoch" "$source" "$window"
  else
    printf '%s\t%s\n' "$reset_epoch" "$source"
  fi
}

# handle_limit_refusal: if a dead role's log is a provider limit refusal,
# park the loop and report success (0); otherwise report 1 and let the caller
# treat the death normally.
#
# A refusal is not a stage failure, even when the dispatch used tokens before
# hitting the limit. The caller accounts that usage before clearing its PID.
# Counting the refusal as a stage failure turned an exhausted window into two
# stalled stages and a halted fleet on 2026-08-16. This records no failure,
# consumes no attempt, leaves the
# stage status and its run worktree exactly as they were, and only sets a
# pause. The stage can be re-dispatched once the pause expires.
handle_limit_refusal() {
  local repo_root="$1"
  local stage_id="$2"
  local role="$3"
  local log_path="$4"
  local hit identity family pause pause_started_epoch reset_epoch reset_source window
  hit="${5:-}"
  if [[ -z "$hit" ]]; then hit="$(usage_limit_hit "$log_path")" || return 1; fi
  identity="$(state_json "$repo_root/state/state.yaml" 2>/dev/null | jq -r --arg id "$stage_id" --arg role "$role" \
    '.stages[] | select(.id == $id) | .[$role] // empty')" || identity=""
  family="$(agent_family_for_identity "$identity")"
  pause_started_epoch="$(date -u +%s)"
  pause="$(limit_refusal_pause_epoch "$hit" "$family" "$pause_started_epoch" with-window)"
  IFS=$'\t' read -r reset_epoch reset_source window <<<"$pause"
  budget_pause_until "$repo_root" "$reset_epoch" "$hit" true "$window"
  record_pause_window "$repo_root" "$pause_started_epoch" "$reset_epoch" "$hit"
  log "stage ${stage_id} ${role} was refused by the provider, not failed: ${hit}"
  log "  stage left untouched; dispatch paused until $(date -r "$reset_epoch" '+%Y-%m-%d %H:%M %Z' 2>/dev/null || echo "$reset_epoch") (reset source: $reset_source)"
  return 0
}

# Keep a bounded pause ledger in the existing budget file. The active pause
# fields still own dispatch control; this is observability for the separate
# worker-clock calculation below, so an elapsed pause can never be charged to
# an agent that was not running.
record_pause_window() {
  local repo_root="$1" started_epoch="$2" until_epoch="$3" reason="$4"
  local retain="${AUTOMETTA_PAUSE_RECORD_RETAIN:-50}"
  [[ "$started_epoch" =~ ^[0-9]+$ && "$until_epoch" =~ ^[0-9]+$ ]] || return 0
  (( until_epoch > started_epoch )) || return 0
  [[ "$retain" =~ ^[0-9]+$ && "$retain" -gt 0 ]] || retain=50
  budget_write_atomic "$repo_root" '
    .pause_windows = (((.pause_windows // []) + [{
      started_at: $started,
      until: $until,
      reason: $reason
    }]) | if length > $retain then .[-$retain:] else . end)
  ' --argjson started "$started_epoch" --argjson until "$until_epoch" \
    --arg reason "$reason" --argjson retain "$retain"
}

# Print elapsed worker seconds and excluded pause seconds as tab-separated
# values. A pause outside the worker interval contributes nothing, and an
# absent ledger preserves the original arithmetic exactly.
stage_stall_elapsed_seconds() {
  local repo_root="$1" started_epoch="$2" now_epoch="$3"
  local budget_path wall_elapsed paused_elapsed
  wall_elapsed=$((now_epoch - started_epoch))
  (( wall_elapsed < 0 )) && wall_elapsed=0
  budget_path="$(budget_file "$repo_root")"
  paused_elapsed="$(jq -r --argjson started "$started_epoch" --argjson now "$now_epoch" '
    [(.pause_windows // [])[]?
      | select((.started_at | type) == "number" and (.until | type) == "number")
      | select(.until > .started_at)
      | ([.started_at, $started] | max) as $overlap_start
      | ([.until, $now] | min) as $overlap_end
      | select($overlap_end > $overlap_start)
      | ($overlap_end - $overlap_start)]
    | add // 0
  ' "$budget_path" 2>/dev/null || printf '0')"
  [[ "$paused_elapsed" =~ ^[0-9]+$ ]] || paused_elapsed=0
  if (( paused_elapsed > wall_elapsed )); then
    paused_elapsed="$wall_elapsed"
  fi
  printf '%s\t%s\n' "$((wall_elapsed - paused_elapsed))" "$paused_elapsed"
}

stage_snapshot_tokens() {
  local repo_root="$1"
  local state_yaml="$2"
  local stage_id="$3"
  local log_path="$4"
  local role="$5"
  local work_dir="${6:-}"
  local since_epoch="${7:-0}"
  local family="${8:-claude}"
  local tokens=""
  # Prefer the transcript for the same reason budget_account_tokens_from_dispatch
  # does: a role killed at the dispatch timeout never writes its usage to the log.
  if [[ -n "$work_dir" ]]; then
    local triple t_in t_cached t_out
    triple="$(budget_parse_dispatch_tokens_from_transcript "$work_dir" "$since_epoch" "$family")"
    if [[ -n "$triple" ]]; then
      IFS=' ' read -r t_in t_cached t_out <<<"$triple"
      tokens=$(( t_in + t_cached + t_out ))
    fi
  fi
  if [[ -z "$tokens" ]]; then
    if [[ ! -f "$log_path" ]]; then
      return 0
    fi
    tokens="$(budget_parse_tokens_from_log "$log_path")"
  fi
  if [[ -z "$tokens" || ! "$tokens" =~ ^[0-9]+$ ]]; then
    return 0
  fi
  local field
  case "$role" in
    worker) field="worker_tokens" ;;
    verifier) field="verifier_tokens" ;;
    *) return 0 ;;
  esac
  state_apply_json "$state_yaml" \
    '(.stages[] | select(.id == $id))[$field] = ($tokens | tonumber)
     | (.stages[] | select(.id == $id)).tokens
       = (((.stages[] | select(.id == $id)).worker_tokens // 0)
          + ((.stages[] | select(.id == $id)).verifier_tokens // 0))' \
    --arg id "$stage_id" --arg field "$field" --arg tokens "$tokens"
}

# Emit one worker cost-log line (docs/cost-log.md). Reads the worker
# identity and start time from state.yaml, derives the role's result from the
# dispatch envelope (pass|fail|partial, else stalled), and estimates
# wall-clock as now - started_at at reap time. With a dispatch key, the
# cost row also owns the replay-safe budget charge.
costlog_emit_worker() {
  local repo_root="$1"
  local state_yaml="$2"
  local stage_id="$3"
  local started_at="$4"
  local worker_identity worker_log envelope result env_status start_epoch now_epoch wall
  worker_identity="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .worker // empty')"
  [[ -n "$worker_identity" ]] || return 0
  worker_log="$repo_root/state/logs/${stage_id}-worker.log"
  envelope="$(worker_envelope_path "$repo_root" "$stage_id")"
  result="stalled"
  if [[ -f "$envelope" ]] && jq empty "$envelope" 2>/dev/null; then
    env_status="$(jq -r '.status // empty' "$envelope")"
    case "$env_status" in pass|fail|partial) result="$env_status" ;; esac
  fi
  wall=0
  start_epoch=0
  if start_epoch="$(stage_started_epoch "$started_at" 2>/dev/null)"; then
    now_epoch="$(date -u +%s)"
    wall=$((now_epoch - start_epoch))
    (( wall < 0 )) && wall=0
  else
    start_epoch=0
  fi
  costlog_append "$repo_root" "$stage_id" worker "$worker_identity" "$worker_log" "$wall" "$result" \
    "$(worktree_path_for_stage "$repo_root" "$stage_id")" "$start_epoch" "${5:-}" || { [[ -z "${5:-}" ]] || return 1; }
}

# Registration can lag the row's start. A reused PID only matches if the
# signal was sent during this dispatch.
heartbeat_spend_kill_matches() {
  local repo="$1" stage="$2" role="$3" pid="$4" started="$5" epoch
  local record="$repo/state/kills/$stage.json"
  [[ -n "$pid" && -f "$record" ]] || return 1
  if [[ "$started" =~ ^[0-9]+$ ]]; then
    epoch="$started"
  else
    epoch="$(stage_started_epoch "$started" 2>/dev/null)" || return 1
  fi
  jq -e --arg stage "$stage" --arg role "$role" --arg pid "$pid" --argjson start "$epoch" '
    .stage_id == $stage and .role == $role and (.pid | tostring) == $pid
    and (.killed_at | type == "number" and . >= $start)' "$record" >/dev/null
}

stall_heartbeat_spend_kill() {
  local repo="$1" yaml="$2" stage="$3" role="$4"
  account_interrupted_role "$repo" "$yaml" "$stage" "$role" aborted heartbeat || return 1
  state_apply_json "$yaml" '
    (.stages[] | select(.id == $id)) |=
      (.status = "stalled" | .[$pid_field] = null | .stall_marker = "heartbeat_spend_kill")
    | if .current_stage == $id then .current_stage = null else . end' \
    --arg id "$stage" --arg pid_field "${role}_pid"
  preserve_failed_work "$repo" "$yaml" "$stage" "" heartbeat_spend_kill stalled || true
  pipeline_after_member_failure "$yaml" "$stage"
  stage_record_failure "$repo" "$yaml" "$stage"
  log "stage ${stage} stalled: heartbeat stopped ${role} for spend (heartbeat_spend_kill)"
}

# Account for a returned worker and retain its handoff for verifier admission.
reap_worker_handoff() {
  local repo_root="$1" state_yaml="$2" current_stage="$3" worker_pid="$4" started_at="$5"
  local handoff="$6" on_snapshot="$7" reason="${8:-}"
  if [[ "$reason" == heartbeat_spend_kill && ! -f "$handoff" ]]; then
    stall_heartbeat_spend_kill "$repo_root" "$state_yaml" "$current_stage" worker
    return
  fi
  local worker_log_path="$repo_root/state/logs/${current_stage}-worker.log"
  local worker_work_dir_acct worker_start_epoch worker_identity_acct worker_family_acct
  worker_work_dir_acct="$(worktree_path_for_stage "$repo_root" "$current_stage")"
  worker_start_epoch="$(role_started_epoch "$state_yaml" "$current_stage" worker)"
  worker_identity_acct="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
    '.stages[] | select(.id == $id) | .worker // empty')"
  worker_family_acct="$(costlog_family_for_identity "$worker_identity_acct")"
  local dispatch_charge=""
  if [[ -n "$worker_identity_acct" ]]; then
    dispatch_charge="$current_stage:worker:$worker_pid:$started_at"
  else
    budget_account_tokens_from_dispatch "$repo_root" "$worker_log_path" "worker" \
      "$worker_work_dir_acct" "$worker_start_epoch" "$worker_family_acct" || true
  fi
  # Per-stage snapshot (stage 11).
  stage_snapshot_tokens "$repo_root" "$state_yaml" "$current_stage" "$worker_log_path" "worker" \
    "$worker_work_dir_acct" "$worker_start_epoch" "$worker_family_acct"
  # Cost-log: the worker has exited and its log is final. Result is
  # read from the dispatch envelope inside the helper.
  costlog_emit_worker "$repo_root" "$state_yaml" "$current_stage" "$started_at" "$dispatch_charge" || return 1
  "$script_dir/lesson-receipts.sh" bind-worker "$repo_root" "$current_stage" "$worker_pid" >/dev/null 2>&1 || true

  # Envelope check (stage 17): the worker has exited. The dispatch
  # envelope, at state/envelopes/<stage-id>.json or the legacy
  # state/handoffs/<stage-id>.json (card 104), is the sole completion
  # signal. Process exit alone is no longer sufficient to advance.
  local envelope_path="$handoff"
  local invalid_path="${envelope_path%.json}.invalid.json"
  if [[ ! -f "$envelope_path" ]]; then
    # Worker exited but wrote no envelope. Mark stalled.
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)) |=
        (.status = "stalled" | .worker_pid = null | .stall_marker = "worker_envelope_missing_after_exit")
       | if .current_stage == $id then .current_stage = null else . end' \
      --arg id "$current_stage"
    preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" \
      "worker_envelope_missing_after_exit" "stalled" || true
    pipeline_after_member_failure "$state_yaml" "$current_stage"
    stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
    log "stage ${current_stage} stalled: worker exited but wrote no dispatch envelope (worker_envelope_missing_after_exit)"
    return 0
  fi

  # Validate the envelope against the schema.
  local envelope_valid=1
  if ! jq empty "$envelope_path" 2>/dev/null; then
    envelope_valid=0
  else
    local env_stage env_status env_deliverables env_notes
    env_stage="$(jq -r '.stage_id // empty' "$envelope_path")"
    env_status="$(jq -r '.status // empty' "$envelope_path")"
    env_deliverables="$(jq -r 'if .deliverables | type == "array" then "ok" else "bad" end' "$envelope_path")"
    env_notes="$(jq -r '.notes // empty' "$envelope_path")"
    if [[ -z "$env_stage" || -z "$env_status" || "$env_deliverables" != "ok" || -z "$env_notes" ]]; then
      envelope_valid=0
    elif [[ "$env_status" != "pass" && "$env_status" != "fail" && "$env_status" != "partial" ]]; then
      envelope_valid=0
    fi
  fi

  if (( envelope_valid == 0 )); then
    mv "$envelope_path" "$invalid_path" 2>/dev/null || true
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)) |=
        (.status = "stalled" | .worker_pid = null | .stall_marker = "worker_envelope_invalid")
       | if .current_stage == $id then .current_stage = null else . end' \
      --arg id "$current_stage"
    preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" \
      "worker_envelope_invalid" "stalled" || true
    pipeline_after_member_failure "$state_yaml" "$current_stage"
    stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
    log "stage ${current_stage} stalled: dispatch envelope failed schema validation (worker_envelope_invalid); moved to ${invalid_path}"
    return 0
  fi

  local env_notes_val
  env_notes_val="$(jq -r '.notes // ""' "$envelope_path")"
  local env_status_val
  env_status_val="$(jq -r '.status' "$envelope_path")"
  "$script_dir/lesson-receipts.sh" worker-applied "$repo_root" "$current_stage" "$envelope_path" >/dev/null 2>&1 || true
  if [[ "$on_snapshot" != true && "$env_status_val" == pass ]]; then
    stacked_snapshot_worker "$repo_root" "$state_yaml" "$current_stage" pass || true
  fi

  # fail: the worker itself says the run did not succeed. Do not
  # dispatch a verifier over a run its own author disowns.
  if [[ "$env_status_val" == "fail" ]]; then
    if [[ "$reason" == paused ]]; then
      preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" "$env_notes_val" "worker FAIL" || true
    fi
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)) |=
        (.status = "failed" | .worker_pid = null | .stall_marker = $notes)
       | if .current_stage == $id then .current_stage = null else . end' \
      --arg id "$current_stage" --arg notes "$env_notes_val"
    pipeline_after_member_failure "$state_yaml" "$current_stage"
    stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
    log "stage ${current_stage} failed: worker envelope status=fail; notes: ${env_notes_val}"
    return 0
  fi

  # partial: a worker-side annotation, not a verdict. The contract
  # (docs/dispatch-envelope.md) says partial means "substantially done,
  # some criteria deferred" and that acceptability is the verifier's
  # call, not the worker's. Treating it as fail throws away a
  # verify-green build because the worker was honest about what its
  # sandbox stopped it checking -- which is precisely the case the
  # sandbox boundary is designed to produce. Record it on the stanza so
  # spawn-verifier.sh can hand the deferred criteria to the verifier as
  # a checklist, then take the same path as pass.
  state_apply_json "$state_yaml" \
    '(.stages[] | select(.id == $id)) |=
      (.worker_pid = null | if $status == "partial" then .worker_envelope = "partial" else . end)' \
    --arg id "$current_stage" --arg status "$env_status_val"

  log "stage ${current_stage} worker envelope status=${env_status_val}"
}

# Emit one verifier cost-log line. Reads the verifier identity and
# verifier_started_at from state.yaml; the caller supplies the result
# (pass|fail from the artefact, or aborted when a verifier died without one).
# An optional fifth argument names the transcript directory; an empty one
# reads the verifier log alone.
costlog_emit_verifier() {
  local repo_root="$1"
  local state_yaml="$2"
  local stage_id="$3"
  local result="$4"
  local verifier_identity verifier_log started start_epoch now_epoch wall transcript_dir
  if [[ $# -ge 5 ]]; then
    transcript_dir="$5"
  else
    transcript_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  fi
  verifier_identity="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .verifier // empty')"
  [[ -n "$verifier_identity" ]] || return 0
  verifier_log="$repo_root/state/logs/${stage_id}-verifier.log"
  started="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .verifier_started_at // empty')"
  wall=0
  start_epoch=0
  if [[ -n "$started" ]] && start_epoch="$(stage_started_epoch "$started" 2>/dev/null)"; then
    now_epoch="$(date -u +%s)"
    wall=$((now_epoch - start_epoch))
    (( wall < 0 )) && wall=0
  else
    start_epoch=0
  fi
  costlog_append "$repo_root" "$stage_id" verifier "$verifier_identity" "$verifier_log" "$wall" "$result" \
    "$transcript_dir" "$start_epoch" "${6:-}" || { [[ -z "${6:-}" ]] || return 1; }
}

# Receipts use the original state values, before a rewind or PID clear. They
# remain stable on replay and differ for a fresh process on the same stage.
account_interrupted_role() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" role="$4" result="$5"
  local killed_by="${6:-}"
  local stage identity pid started start_field dispatch_id start_epoch wall=0
  stage="$(state_json "$state_yaml" | jq -c --arg id "$stage_id" \
    '.stages[] | select(.id == $id)')" || return 1
  start_field=started_at
  [[ "$role" != verifier ]] || start_field=verifier_started_at
  identity="$(jq -r --arg role "$role" '.[$role] // empty' <<<"$stage")"
  pid="$(jq -r --arg field "${role}_pid" '.[$field] // empty' <<<"$stage")"
  started="$(jq -r --arg field "$start_field" '.[$field] // empty' <<<"$stage")"
  if [[ -z "$pid" || -z "$started" || -z "$identity" ]]; then
    log "cannot account interrupted ${stage_id}/${role}: missing PID, original start or identity"
    [[ -z "$killed_by" ]] || return 0
    return 1
  fi
  dispatch_id="${stage_id}:${role}:${pid}:${started}"
  start_epoch="$(role_started_epoch "$state_yaml" "$stage_id" "$role")"
  if (( start_epoch > 0 )); then
    wall=$(( $(date -u +%s) - start_epoch ))
    (( wall >= 0 )) || wall=0
  fi
  local role_log="$repo_root/state/logs/${stage_id}-${role}.log" work_dir
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  costlog_append "$repo_root" "$stage_id" "$role" "$identity" \
    "$role_log" "$wall" "$result" "$work_dir" "$start_epoch" "$dispatch_id" || {
      [[ "$killed_by" == tick ]] || return 1
      log "cannot account interrupted ${stage_id}/${role}: ledger or budget write failed"
    }
  if [[ "$killed_by" == heartbeat ]]; then
    stage_snapshot_tokens "$repo_root" "$state_yaml" "$stage_id" "$role_log" "$role" \
      "$work_dir" "$start_epoch" "$(costlog_family_for_identity "$identity")"
  fi
}

# Used by both pending selectors and by the current verifier. Invalid
# deadlines impose no wait, even when jq would order them above a number.
connection_wait_filter='def waiting_for_connection:
  .connection_retry_at | if type == "number" then . == floor and . > $now else false end;'

# Return 1 for ordinary exit handling, 2 if recording a retry failed.
retry_lost_connection() {
  local repo="$1" yaml="$2" stage="$3" role="$4" row="$5" error="$6"
  local retry deadline
  provider_connection_error "$error" || return 1
  retry="$(jq -er '
    if has("connection_retries") then .connection_retries else 0 end
    | select(. == 0 or . == 1) | . + 1' <<<"$row")" || return 1
  if [[ "$role" == worker ]]; then
    preserve_failed_work "$repo" "$yaml" "$stage" "" "lost connection, no dispatch envelope" "lost connection" || return 1
    if ! record_limit_resume "$repo" "$yaml" "$stage"; then
      rm -f "$repo/state/worker-sessions/$stage.json"
      log "stage $stage starts afresh: could not record the preserved session"
    fi
  fi
  account_interrupted_role "$repo" "$yaml" "$stage" "$role" aborted || return 2
  deadline=$(( $(date -u +%s) + 300 ))
  # The ledger deduplicates by dispatch. Retire its PID in the same write
  # as the retry so a restarted tick cannot spend the allowance twice.
  state_apply_json "$yaml" '
    (.stages[] | select(.id == $id)) |= (
      .connection_retries = $retry | .connection_retry_at = $deadline
      | if $role == "worker" then
          .status = "pending" | .worker_pid = null | .started_at = null
        else
          .verifier_pid = null | .verifier_started_at = null
          | .verifier_attempts = ([((.verifier_attempts // 0) - 1), 0] | max)
        end)
    | if $role == "worker" then .current_stage = null else . end' \
    --arg id "$stage" --arg role "$role" --argjson retry "$retry" --argjson deadline "$deadline" || return 2
  log "stage $stage $role lost connection, retry $retry at $deadline: $error"
  return 0
}

# Stage ids end up in jq filters, yq selectors, log paths, and on-disk
# filenames. Reject anything that is not the documented kebab-slug shape so
# the rest of the script can treat the value as a safe identifier. Matches
# 00-bootstrap, 06-real-dispatch-test, 05a-phat-controller-hardening, etc.
validate_stage_id() {
  local stage_id="$1"
  [[ "$stage_id" =~ ^[0-9]{2,}[a-z]*-[a-z0-9-]+$ ]]
}

# Print the graph inspector report. Exit 0 means valid, 2 means structurally
# invalid with a report, and any other status means inspection was impossible.
dependency_graph_report() {
  local repo_root="$1" state_yaml="$2" base_branch="$3"
  "$script_dir/dependency-graph.sh" "$repo_root" "$state_yaml" "$base_branch"
}

# Print the first pending stage whose declared dispatch precondition is met,
# or all eligible stages after the supplied stage id.
# Unmet gates are observations, not state transitions: each one stays pending
# and the scan continues so a later eligible stage can still run.
select_next_dispatchable_stage() {
  local state_yaml="$1"
  local repo_root="${2:-}" base_branch="${3:-}" after_stage="${4:-}" graph_report='' graph_rc=0
  local stage_id gate_type prerequisite prerequisite_status active_others graph_ready graph_member blocker

  if [[ -n "$repo_root" || -n "$base_branch" ]]; then
    if [[ -z "$repo_root" || -z "$base_branch" ]]; then
      log "dependency graph inspection unavailable: selector requires both repo root and base branch"
      graph_rc=1
    else
      graph_report="$(dependency_graph_report "$repo_root" "$state_yaml" "$base_branch")" || graph_rc=$?
      if (( graph_rc != 0 && graph_rc != 2 )); then
        log "dependency graph inspection unavailable; dependency cards remain pending"
      elif (( graph_rc == 2 )); then
        log "dependency graph inspection found invalid graph; graph members remain pending"
      fi
    fi
  fi

  while IFS=$'\t' read -r stage_id gate_type prerequisite; do
    [[ -n "$stage_id" ]] || continue
    if [[ -n "$after_stage" ]]; then
      [[ "$stage_id" != "$after_stage" ]] || after_stage=""
      continue
    fi
    if [[ -n "$graph_report" ]]; then
      graph_ready="$(jq -r --arg id "$stage_id" '([.stages[] | select(.id == $id)][0]) as $stage | if $stage == null then true else $stage.dependency_ready end' <<<"$graph_report")"
      graph_member="$(jq -r --arg id "$stage_id" '[.stages[] | select(.id == $id)][0].graph_member // false' <<<"$graph_report")"
      if [[ "$graph_ready" != "true" ]]; then
        blocker="$(jq -r --arg id "$stage_id" '[.stages[] | select(.id == $id)][0].blocked_by[0] // {} | "\(.id // "unknown") is \(.reason // "unready")"' <<<"$graph_report")"
        log "stage ${stage_id} dependency unmet, stepping over: prerequisite ${blocker}"
        continue
      fi
    elif [[ "$graph_rc" != "0" ]]; then
      graph_member="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '
        any(.stages[];
          (.id == $id and ((.depends_on // []) | length > 0))
          or (((.depends_on // []) | index($id)) != null))')"
      if [[ "$graph_member" == "true" ]]; then
        log "stage ${stage_id} dependency unmet, stepping over: dependency graph inspection unavailable"
        continue
      fi
    fi
    case "$gate_type" in
      "") ;;
      stage_completed)
        prerequisite_status="$(state_json "$state_yaml" | jq -r --arg id "$prerequisite" \
          '[.stages[] | select(.id == $id)][0].status // empty')"
        if [[ -z "$prerequisite_status" ]]; then
          log "stage ${stage_id} gate unmet, stepping over: prerequisite ${prerequisite} is absent from the queue (requires completed)"
          continue
        elif [[ "$prerequisite_status" != "completed" ]]; then
          log "stage ${stage_id} gate unmet, stepping over: prerequisite ${prerequisite} is ${prerequisite_status} (requires completed)"
          continue
        fi
        ;;
      queue_empty)
        active_others="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
          '[.stages[] | select(.id != $id and (.status == "pending" or .status == "in_progress"))] | length')"
        if [[ "$active_others" != "0" ]]; then
          log "stage ${stage_id} gate unmet, stepping over: queue-empty requires no other pending or in_progress stages (found ${active_others})"
          continue
        fi
        ;;
      *)
        log "stage ${stage_id} gate unmet, stepping over: unknown gate type ${gate_type}"
        continue
        ;;
    esac
    printf '%s\n' "$stage_id"
    [[ -n "${4:-}" ]] || return 0
  done < <(state_json "$state_yaml" | jq -r --argjson now "$(date -u +%s)" \
    "$connection_wait_filter"'.stages[] | select(.status == "pending" and (waiting_for_connection | not)) | [.id, (.gate.type // ""), (.gate.stage_id // "")] | @tsv')
}

pipeline_claims_overlap() {
  local left_json="$1" right_json="$2"
  jq -e -n --argjson left "$left_json" --argjson right "$right_json" '
    any($left[]; . as $a |
      any($right[]; . as $b |
        $a == $b or ($a | startswith($b + "/")) or ($b | startswith($a + "/"))))
  ' >/dev/null
}

pipeline_claims_require_serial() {
  local claims_json="$1" pair_member="$2"
  jq -e -n --argjson claims "$claims_json" --arg member "$pair_member" '
    any($claims[];
      . == "scripts/lib" or startswith("scripts/lib/")
      or ($member == "tail" and . == "scripts/tick.sh"))
  ' >/dev/null
}

pipeline_stage_declares_serial() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" manifest_path="$4"
  local dispatch card_path
  dispatch="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '[.stages[] | select(.id == $id)][0].dispatch // empty')"
  if [[ -n "$dispatch" ]]; then
    [[ "$dispatch" == "serial" ]]
    return
  fi
  # Historic rows did not retain dispatch metadata at admission.
  card_path="$(stage_card_for_id "$repo_root" "$stage_id" "$manifest_path")"
  [[ -n "$card_path" ]] && grep -Fxq -- '- **Dispatch:** serial' "$card_path"
}

pipeline_record_pairing_failure() {
  local state_yaml="$1" stage_id="$2" cause="$3" failures
  state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $id)).pairing_failures
      = (((.stages[] | select(.id == $id)).pairing_failures // 0) + 1)
    | (.stages[] | select(.id == $id)).pairing_failure_causes
      = (((.stages[] | select(.id == $id)).pairing_failure_causes // []) + [$cause])' \
    --arg id "$stage_id" --arg cause "$cause"
  failures="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '[.stages[] | select(.id == $id)][0].pairing_failures')"
  log "pipeline pair member ${stage_id}: ${cause}; pairing_failures=${failures}"
}

pipeline_p95_tokens() {
  local repo_root="$1"
  local log_path="$repo_root/state/cost-log.jsonl"
  [[ -s "$log_path" ]] || return 1
  jq -rs '
    [ .[]
      | ((.total_tokens // .tokens //
          ((.input_tokens // 0) + (.cached_input_tokens // 0) + (.output_tokens // 0))) | tonumber?)
      | select(. != null and . > 0) ]
    | sort
    | if length == 0 then empty
      else .[(((length * 95 + 99) / 100 | floor) - 1)]
      end
  ' "$log_path" 2>/dev/null
}

pipeline_pairing_disabled_refresh() {
  local state_yaml="$1" cleared
  cleared="$(state_json "$state_yaml" | jq -r '
    [.stages[]
     | select(.status == "completed"
              and ((.pairing_failures // 0) > 0
                   or ((.pairing_failure_causes // []) | length) > 0))
     | .id] | join(", ")')"
  [[ -n "$cleared" ]] || return 1
  state_apply_json "$state_yaml" '
    (.stages[]
     | select(.status == "completed"))
     |= del(.pairing_failures, .pairing_failure_causes)'
  log "pipeline pairing failure history cleared after re-brief landed: ${cleared}"
  return 1
}

pipeline_adjacent_pending_stage() {
  local state_yaml="$1" head_stage="$2"
  state_json "$state_yaml" | jq -r --arg id "$head_stage" --argjson now "$(date -u +%s)" "$connection_wait_filter"'
    (.stages | map(.id) | index($id)) as $i
    | if $i == null then empty else .stages[$i + 1]
      | select(.status == "pending" and (waiting_for_connection | not)) | .id
      end'
}

# A verifier retry belongs to the same worker run. The neighbour and the
# worker start time distinguish a different pairing opportunity.
pipeline_attempt_key() {
  local state_yaml="$1" head="$2" tail="$3"
  state_json "$state_yaml" | jq -ce --arg h "$head" --arg t "$tail" '
    .stages[] | select(.id == $h and .status == "in_progress")
    | select((.started_at // "") != "")
    | {head:$h, tail:$t, started_at:.started_at}'
}

pipeline_record_attempt() {
  local repo_root="$1" state_yaml="$2" head="$3" tail="$4" key path
  key="$(pipeline_attempt_key "$state_yaml" "$head" "$tail")" || return 0
  path="$repo_root/state/pipeline-attempt.json"
  if [[ -f "$path" && "$(cat "$path")" == "$key" ]]; then
    return 0
  fi
  printf '%s\n' "$key" >"$path.tmp.$$" && mv -f "$path.tmp.$$" "$path"
}

pipeline_pair_has_claims() {
  local state_yaml="$1" head="$2" tail="$3"
  [[ -n "$tail" ]] || return 1
  state_json "$state_yaml" | jq -e --arg h "$head" --arg t "$tail" '
    [.stages[] | select(.id == $h or .id == $t)
     | select((.path_claims // []) | length > 0)] | length == 2' >/dev/null
}

# Short verifiers can finish before the next heartbeat. Publish demand once
# at launch, leaving all admission decisions to the next locked tick.
request_overlap_scan() {
  local repo="$1" state_yaml="$2" head="$3" manifest="$4" tail rows left right
  tail="$(pipeline_adjacent_pending_stage "$state_yaml" "$head")" || return 0
  [[ -n "$tail" ]] || return 0
  rows="$(state_json "$state_yaml" | jq -ce --arg h "$head" --arg t "$tail" '
    select(.pipeline_pair == null and .current_stage == $h)
    | {head: first(.stages[] | select(.id == $h and .verifier_pid != null)),
       tail: first(.stages[] | select(.id == $t))}')" || return 0
  if jq -e '.tail.dispatch == "stacked"' <<<"$rows" >/dev/null; then
    jq -e '.head.stack_snapshot != null and .tail.stacked == null and
      (.head.id as $id | (.tail.depends_on // []) | index($id) != null)' <<<"$rows" >/dev/null || return 0
  else
    left="$(jq -ce '.head.path_claims | select(length > 0)' <<<"$rows")" || return 0
    right="$(jq -ce '.tail.path_claims | select(length > 0)' <<<"$rows")" || return 0
    if pipeline_stage_declares_serial "$repo" "$state_yaml" "$head" "$manifest" ||
       pipeline_stage_declares_serial "$repo" "$state_yaml" "$tail" "$manifest" ||
       pipeline_claims_overlap "$left" "$right" ||
       pipeline_claims_require_serial "$left" head ||
       pipeline_claims_require_serial "$right" tail; then
      return 0
    fi
  fi
  request_fleet_tick "$repo"
}

pipeline_tail_gate_met() {
  local state_yaml="$1" stage_id="$2" gate_type prerequisite prerequisite_status active_others
  gate_type="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '[.stages[] | select(.id == $id)][0].gate.type // empty')"
  case "$gate_type" in
    "") return 0 ;;
    stage_completed)
      prerequisite="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
        '[.stages[] | select(.id == $id)][0].gate.stage_id // empty')"
      prerequisite_status="$(state_json "$state_yaml" | jq -r --arg id "$prerequisite" \
        '[.stages[] | select(.id == $id)][0].status // empty')"
      [[ "$prerequisite_status" == "completed" ]]
      ;;
    queue_empty)
      active_others="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
        '[.stages[] | select(.id != $id and (.status == "pending" or .status == "in_progress"))] | length')"
      [[ "$active_others" == "0" ]]
      ;;
    *) return 1 ;;
  esac
}

# The reason the last network preflight refused, for the deferral log line.
NETWORK_PREFLIGHT_REASON=""

# Is the network worth spending a dispatch on? Every launch below resolves
# 1Password for its credentials and then talks to a provider API, so a dead
# resolver turns one outage into a queue of dispatches that die at launch or
# retry a timeout until the wall clock cuts them (2026-09-03: 50 minutes of
# one worker, two instant launch failures, a stale quota read).
#
# A refusal is a deferral, not a halt and not a failure: nothing about the
# stage is wrong, so nothing about the stage changes and the next fire tries
# again. The gate is unconditional -- a fixture that needs to get past it
# supplies a resolver the preflight can satisfy, because a dispatch gate that
# steps aside for a test is not a gate.
network_preflight_ok() {
  NETWORK_PREFLIGHT_REASON=""
  local output rc=0
  # A checker that is not installed is not evidence of a dead network, and
  # refusing on its absence fails closed on the one condition this guard
  # cannot actually observe. Any harness that assembles its own script_dir --
  # scripts/landing-dispatch-smoke.sh does exactly that -- would otherwise
  # find every dispatch silently deferred. A preflight that runs and reports
  # a failure still defers, which is what stage 108 asks for.
  if [[ ! -x "$script_dir/preflight-network.sh" ]]; then
    return 0
  fi
  output="$("$script_dir/preflight-network.sh" 2>&1)" || rc=$?
  if (( rc == 0 )); then
    return 0
  fi
  NETWORK_PREFLIGHT_REASON="$(printf '%s\n' "$output" | head -n 1)"
  [[ -n "$NETWORK_PREFLIGHT_REASON" ]] || NETWORK_PREFLIGHT_REASON="preflight exited ${rc}"
  return 1
}

worker_admission_routes_ok() {
  local repo_root="$1" stage_id="$2" card_path="$3"
  local role field identity family output
  for role in worker verifier; do
    field=Worker
    [[ "$role" != verifier ]] || field=Verifier
    # Both spawns select the identity from the card at dispatch time.
    identity="$(awk -v prefix="- **${field}:** " 'index($0, prefix) == 1 {print substr($0, length(prefix) + 1); exit}' "$card_path")"
    family="$(agent_family_for_identity "$identity")"
    if [[ "$family" != codex && "$family" != claude ]]; then
      log "dispatch deferred: ${stage_id} ${role} route preflight could not identify the family from the card"
      return 1
    fi
    if ! output="$(REPO_ROOT="$repo_root" AUTOMETTA_AUTH_CHECK_IDENTITY="$identity" \
        "$script_dir/auth.sh" check "$family" --role "$role" 2>&1)"; then
      log "dispatch deferred: ${stage_id} ${role} route preflight: ${output%%$'\n'*}"
      return 1
    fi
  done
  return 0
}

card_requires_gui() {
  [[ -f "$1" ]] && grep -Eq '^- \*\*Requires GUI:\*\*[[:space:]]+true[[:space:]]*$' "$1"
}

gui_battery_dispatch_gate() {
  local repo_root="$1" stage_id="$2" card_path="$3" source settings
  card_requires_gui "$card_path" || return 0
  source="$(pmset -g batt 2>/dev/null)" || return 0
  [[ "$source" == *"'Battery Power'"* ]] || return 0
  settings="$(pmset -g 2>/dev/null)" || return 0
  # An assertion can expire or be overridden by closing the lid.
  if awk '
    $1 == "sleep" && $2 ~ /^[0-9]+$/ && $2 > 0 { enabled = 1 }
    $1 == "SleepDisabled" && $2 == 1 { disabled = 1 }
    END { exit !(enabled && !disabled) }
  ' <<<"$settings"; then
    log "dispatch held: ${stage_id} requires GUI and the host is on battery with sleep enabled"
    charge_held_start "$repo_root"
    return 1
  fi
}

ack_evidence_wait() {
  local id="$1" note="$2" dir
  [[ -n "$id" && "$id" != */* ]] || return 1
  dir="$(escalations_dir)" || return 1
  [[ -f "$dir/processed/$id.md" ]] || escalations_main ack "$id" "$note" ||
    [[ -f "$dir/processed/$id.md" ]]
}

settle_evidence_wait() {
  local yaml="$1" id="$2" note="$3"
  [[ -n "$id" ]] || return 0
  ack_evidence_wait "$id" "$note" || return 1
  state_apply_json "$yaml" 'del(.stages[] | select(.evidence_wait.escalation == $id) | .evidence_wait)' --arg id "$id"
}

settle_ended_evidence_waits() {
  local yaml="$1" ended id
  grep -q 'evidence_wait' "$yaml" || return 0
  ended="$(state_json "$yaml" | jq -r '.stages[] | select(.evidence_wait != null and
    (.status != "in_progress" or .started_at != .evidence_wait.worker_started_at)) | .evidence_wait.escalation')" || return 1
  while IFS= read -r id; do
    settle_evidence_wait "$yaml" "$id" "The worker attempt ended." || return 1
  done <<<"$ended"
}

chat_evidence_dispatch_gate() {
  local repo="$1" stage="$2" card="$3" row="$4" yaml="$1/state/state.yaml"
  local lines old answer="" rc=0 tree reason request path id
  old="$(jq -r '.evidence_wait.escalation // empty' <<<"$row")" || return 1
  # An ordinary card must not depend on the run tree being readable.
  if ! lines="$(python3 -I -B - "$script_dir/lib" "$card" <<'PY'
from pathlib import Path
import sys
sys.path.insert(0, sys.argv[1])
from chat_evidence import field_lines
print("\n".join(field_lines(Path(sys.argv[2]).read_text())))
PY
  )"; then
    lines="Could not read the card's Chat evidence lines."
  elif [[ -z "$lines" ]]; then
    settle_evidence_wait "$yaml" "$old" "The card no longer declares Chat evidence."
    return $?
  fi

  answer="$("$script_dir/chat-evidence.sh" check "$repo" "$stage" 2>/dev/null)" || rc=$?
  if ! jq -se 'length == 1 and (.[0] | type == "object" and (.status | type == "string"))' \
      <<<"$answer" >/dev/null 2>&1; then
    answer='{}'
  fi
  case "$rc:$(jq -r '.status // empty' <<<"$answer")" in
    0:valid|3:none)
      settle_evidence_wait "$yaml" "$old" "$(jq -r '.receipt // .reason' <<<"$answer")"
      return $? ;;
  esac

  tree="$(jq -r '.candidate_tree // ""' <<<"$answer")"
  reason="$(jq -r '.reason // "No readable answer from chat-evidence check"' <<<"$answer")"
  log "stage $stage waiting for chat evidence: ${reason%%$'\n'*}"
  charge_held_start "$repo"
  if [[ -n "$old" ]] && jq -e --arg tree "$tree" '
      .started_at == .evidence_wait.worker_started_at and .evidence_wait.candidate_tree == $tree' \
      <<<"$row" >/dev/null; then
    return 1
  fi

  printf -v request '%s\n\nautometta chat-evidence run %q %q\n\n%s' "$reason" "$repo" "$stage" "$lines"
  if ! path="$(escalation_write "$repo" "$stage" evidence-wanted "Stage $stage needs chat evidence" "" "$request")"; then
    log "stage $stage could not write evidence-wanted escalation, will retry"
    return 1
  fi
  id="${path##*/}"
  id="${id%.md}"
  if { [[ -n "$old" ]] && ! ack_evidence_wait "$old" "The candidate changed."; } ||
     ! state_apply_json "$yaml" '(.stages[] | select(.id == $stage)) |=
       (.evidence_wait = {worker_started_at:.started_at, candidate_tree:$tree, since:$now, escalation:$id})' \
       --arg stage "$stage" --arg tree "$tree" --arg now "$(date -u +%FT%TZ)" --arg id "$id"; then
    ack_evidence_wait "$id" "Could not record the wait, the tick will retry." || true
    return 1
  fi
  python3 -B "$script_dir/lib/lifecycle_events.py" evidence-wanted "$repo" "$stage" "$path" || true
  return 1
}

spawn_worker_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3"
  local -a resume_args=()
  if [[ -n "${4:-}" ]]; then
    resume_args=(--resume-session "$4")
  fi
  AUTOMETTA_RESERVE_GATED=1 "$script_dir/spawn-worker.sh" ${resume_args[@]+"${resume_args[@]}"} "$card_path" "$repo_root" "$work_dir"
}

reassessment_checkout_matches() {
  local repo="$1" stage="$2" candidate="$3" work common expected
  work="$(worktree_path_for_stage "$repo" "$stage")"
  [[ -d "$work" && ! -L "$work" ]] || return 1
  common="$(git -C "$work" rev-parse --path-format=absolute --git-common-dir)" || return 1
  expected="$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)" || return 1
  [[ "$(git -C "$work" rev-parse --show-toplevel)" -ef "$work" && "$common" -ef "$expected" && "$(git -C "$work" symbolic-ref -q --short HEAD)" == "$(run_branch_for_stage "$stage")" &&
     "$(git -C "$work" rev-parse HEAD)" == "$candidate" ]] || return 1
  assert_run_worktree_state_link "$repo" "$stage"
}

reassessment_tree_matches() {
  local repo="$1" stage="$2" candidate="$3" work dirty
  reassessment_checkout_matches "$repo" "$stage" "$candidate" || return 1
  work="$(worktree_path_for_stage "$repo" "$stage")"
  dirty="$(git -C "$work" status --porcelain --untracked-files=all -- . ':(exclude)state')" || return 1
  [[ -z "$dirty" ]]
}

# Kept in this run's private Git directory, so a later run cannot inherit it.
reassessment_episode_receipt() {
  local repo="$1" yaml="$2" stage="$3" row work key
  row="$(fix_loop_row "$yaml" "$stage")" || return 1
  [[ "$(jq -r '.reassessment.candidate // empty' <<<"$row")" != "" ]] || return 0
  work="$(worktree_path_for_stage "$repo" "$stage")"
  [[ -d "$work" ]] || return 0
  key="$(jq -c '[.run_id,.reassessment.archive,.reassessment.candidate,.verifier_attempts,.verifier_started_at]' <<<"$row" | git hash-object --stdin)" || return 1
  git -C "$work" rev-parse --path-format=absolute --git-path "landing-$key"
}

# Git's index records only the executable bit. Keep the actual permissions
# too, both to preserve a private ledger and to recognise a subsequent chmod.
reassessment_file_mode() {
  python3 - "$1" <<'PYMODE'
import os, stat, sys
try:
    mode = os.lstat(sys.argv[1]).st_mode
except FileNotFoundError:
    print("absent")
else:
    if not stat.S_ISREG(mode) or mode & 0o7000:
        sys.exit(1)
    print(format(stat.S_IMODE(mode), "03o"))
PYMODE
}

# Match a complete stage-zero index entry (including its mode and flags).
# Unmerged stages, assume-unchanged and skip-worktree entries are distinct.
reassessment_index_entry() {
  local work="$1" tip="$2" path="${3:-memory/facts.jsonl}" entry
  entry="$(git -C "$work" --literal-pathspecs ls-tree "$tip" -- "$path")" || return 1
  [[ -n "$entry" ]] || return 0
  printf '%s\n' "$entry" | awk -F '\t' '{split($1, meta, " "); print "H " meta[1] " " meta[3] " 0\t" $2}'
}

reassessment_card_checkout_matches() {
  local work="$1" tip="$2" card="$3" expected mode disk blob
  expected="$(reassessment_index_entry "$work" "$tip" "$card")" &&
    [[ "$expected" == 'H 100644 '* &&
       "$(git -C "$work" --literal-pathspecs ls-files -v --stage -- "$card")" == "$expected" ]] &&
    mode="$(reassessment_file_mode "$work/$card")" && [[ "$mode" != absent ]] && (( (8#$mode & 0111) == 0 )) &&
    disk="$(git -C "$work" hash-object -- "$card")" && blob="$(git -C "$work" rev-parse "$tip:$card")" &&
    [[ "$disk" == "$blob" ]]
}

publish_reassessment_checkout() {
  local work="$1" candidate="$2" prepared="$3" mode="$4" carried_card="$5"
  local path=memory/facts.jsonl mask
  # read-tree creates replacement files under the process umask.
  mask="$(umask)"
  if [[ "$mode" != absent ]]; then
    printf -v mask '%03o' "$((0777 & ~8#$mode))"
  fi
  ( umask "$mask"; git -C "$work" read-tree -m -u "$candidate" "$prepared" ) || return 1
  [[ "$(reassessment_file_mode "$work/$path")" == "$mode" ]] || return 1
  if [[ -n "$carried_card" ]]; then
    reassessment_card_checkout_matches "$work" "$prepared" "$carried_card" || return 1
  fi
  if git -C "$work" update-ref HEAD "$prepared" "$candidate"; then
    return 0
  fi
  # A reference-transaction hook can refuse the CAS. Reverse only this
  # checkout transition while its exact index, mode and bytes survive.
  if [[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" &&
        "$(git -C "$work" ls-files -v --stage -- "$path")" == "$(reassessment_index_entry "$work" "$prepared")" &&
        "$(reassessment_file_mode "$work/$path")" == "$mode" ]] &&
     { [[ -z "$carried_card" ]] || reassessment_card_checkout_matches "$work" "$prepared" "$carried_card"; } &&
     git -C "$work" diff-files --quiet -- "$path"; then
    ( umask "$mask"; git -C "$work" read-tree -m -u "$prepared" "$candidate" ) || return 1
  fi
  return 1
}

recover_reassessment_checkout() {
  local repo="$1" stage="$2" candidate="$3" receipt="$4" work prepared mode carried_card
  local path=memory/facts.jsonl indexed expected_index disk expected_disk dirty
  work="$(worktree_path_for_stage "$repo" "$stage")"
  [[ -f "$receipt" ]] || return 1
  { read -r prepared && { IFS= read -r carried_card || carried_card=""; }; } < "$receipt" || return 1
  read -r mode < "$receipt.mode" || return 1
  [[ ! -L "$work/memory" ]] || return 1
  local tip onto expected_tree ledger_tip="$prepared"
  tip="$(git -C "$work" rev-parse HEAD)" || return 1
  reassessment_checkout_matches "$repo" "$stage" "$tip" || return 1
  if [[ "$tip" != "$candidate" && "$tip" != "$prepared" ]]; then
    read -r onto < "$receipt.onto" || return 1
    [[ "$(git -C "$work" show -s --format=%P "$tip")" == "$onto" ]] || return 1
    expected_tree="$(git -C "$work" merge-tree --write-tree "$onto" "$prepared")" || return 1
    [[ "$(git -C "$work" rev-parse "$tip^{tree}")" == "$expected_tree" &&
       "$(git -C "$work" show -s --format='%an %ae %aI %B' "$prepared")" == "$(git -C "$work" show -s --format='%an %ae %aI %B' "$tip")" ]] || return 1
    ledger_tip="$tip"
  fi
  local -a exclude=( ':(exclude)state' ":(exclude)$path" )
  if [[ -n "$carried_card" ]]; then
    exclude+=( ":(exclude,literal)$carried_card" )
  fi
  dirty="$(git -C "$work" status --porcelain --untracked-files=all -- . "${exclude[@]}")" || return 1
  [[ -z "$dirty" ]] || return 1
  expected_index="$(reassessment_index_entry "$work" "$ledger_tip")" || return 1
  indexed="$(git -C "$work" ls-files -v --stage -- "$path")" || return 1
  [[ "$indexed" == "$expected_index" && "$(reassessment_file_mode "$work/$path")" == "$mode" ]] || return 1
  if [[ -n "$expected_index" ]]; then
    disk="$(git -C "$work" hash-object "$path")" && expected_disk="$(git -C "$work" rev-parse "$ledger_tip:$path")" &&
      [[ "$disk" == "$expected_disk" ]] || return 1
  fi
  if [[ -n "$carried_card" ]] && ! reassessment_card_checkout_matches "$work" "$ledger_tip" "$carried_card"; then
    # The receipt can predate the checkout when the ledger did not change.
    [[ "$tip" == "$candidate" ]] && reassessment_tree_matches "$repo" "$stage" "$candidate" &&
      reassessment_card_checkout_matches "$work" "$candidate" "$carried_card" &&
      publish_reassessment_checkout "$work" "$candidate" "$prepared" "$mode" "$carried_card" || return 1
    tip="$prepared"
  elif [[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" ]]; then
    # The checkout and index are already prepared, so only move the ref.
    git -C "$work" update-ref HEAD "$prepared" "$candidate" || return 1
    tip="$prepared"
  fi
  reassessment_tree_matches "$repo" "$stage" "$tip"
}

guard_reassessment() {
  local repo="$1" yaml="$2" stage="$3" card="$4" phase="$5" record digest floor attempts
  record="$(state_json "$yaml" | jq -ce --arg id "$stage" '.stages[] | select(.id == $id) | .reassessment // {}')" || return 1
  [[ "$record" != '{}' ]] || return 0
  [[ -n "$card" ]] || card="$(stage_card_for_id "$repo" "$stage")"
  local candidate verdict_digest="" recorded_digest=""
  if [[ "$phase" == consume ]]; then
    verdict_digest="$(shasum -a 256 < "$repo/state/verifiers/$stage.json")" || return 1
    recorded_digest="$(state_json "$yaml" | jq -r --arg id "$stage" '.stages[] | select(.id == $id) | .verifier_completed_receipt.sha256 // empty')" || return 1
  fi
  candidate="$(jq -er '.candidate' <<<"$record")" || return 1
  if [[ -z "$recorded_digest" || "${verdict_digest%% *}" == "$recorded_digest" ]] &&
     digest="$(shasum -a 256 < "$card")" && [[ "${digest%% *}" == "$(jq -r '.card_sha256' <<<"$record")" ]] &&
     python3 "$script_dir/lib/reassessment.py" integrity "$repo" "$stage" "$record" "$phase" &&
     { reassessment_tree_matches "$repo" "$stage" "$candidate" ||
       { [[ "$phase" == consume ]] && recover_reassessment_checkout "$repo" "$stage" "$candidate" "$(reassessment_episode_receipt "$repo" "$yaml" "$stage")"; }; }; then
    if [[ "$phase" == dispatch ]]; then return 0; fi
    floor="$(jq -r '.verifier_floor' <<<"$record")"
    attempts="$(state_json "$yaml" | jq -r --arg id "$stage" '.stages[] | select(.id == $id) | .verifier_attempts')"
    if (( attempts > floor )) && jq -e --arg stage "$stage" '.stage_id == $stage' "$repo/state/verifiers/$stage.json" >/dev/null; then return 0; fi
  fi
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |=
    (.status = "stalled" | .stall_marker = $reason) | .current_stage = null' --arg id "$stage" --arg reason "reassessment-held-before-$phase"
  log "stage $stage stalled: reassessment inputs or dispatch changed before $phase"
  return 1
}

# The status spawn-verifier.sh (and spawn-verifier-panel.sh) exit with when
# the candidate tree fails the required contract check and a detached copy of
# the stage's dispatch_base_tip passes it. The attempt fails; the repo goes on.
CONTRACT_CHECK_REFUSED_STATUS=65
VERIFIER_ROUTE_REFUSED_STATUS=78

spawn_verifier_for_stage() {
  local card_path="$1" repo_root="$2" work_dir="$3"
  if [[ -d "$work_dir" ]]; then
    "$script_dir/spawn-verifier.sh" "$card_path" "$repo_root" "$work_dir"
  else
    log "run worktree missing for ${current_stage} at ${work_dir}, verifying against ${repo_root} (deprecated fallback)"
    "$script_dir/spawn-verifier.sh" "$card_path" "$repo_root"
  fi
}

# pipeline_pair_on <repo-root> -> family | target | off
# Which key the pairing gate compares between the head and tail workers.
#   1. AUTOMETTA_PIPELINE_PAIR_ON env override
#   2. pipeline.pair_on in <repo>/.autometta.local.yaml
#   3. default: family, which is the behaviour every repo had before this key
# `off` disables the alternation comparison entirely: any two claimed,
# disjoint, in-headroom stages may pair, accepting that both draws may land
# on one provider window. An operator choice for speed over quota isolation.
# An invalid value falls back to family with a warning: pairing is the widening
# option, so an unreadable setting must never be the one that turns it on.
pipeline_pair_on() {
  local repo_root="$1" value=""
  local manifest="$repo_root/.autometta.local.yaml"
  if [[ -n "${AUTOMETTA_PIPELINE_PAIR_ON:-}" ]]; then
    value="${AUTOMETTA_PIPELINE_PAIR_ON}"
  elif [[ -f "$manifest" ]] && command -v yq >/dev/null 2>&1; then
    value="$(yq -r '.pipeline.pair_on // ""' "$manifest" 2>/dev/null || true)"
  fi
  case "$value" in
    target)    printf 'target\n' ;;
    off)       printf 'off\n' ;;
    family|"") printf 'family\n' ;;
    *)
      printf 'pipeline-pair-on: invalid value %s; using family\n' "$value" >&2
      printf 'family\n'
      ;;
  esac
}

# pipeline_pair_key <identity> <repo-root>
# The value the gate compares. Under the default `family` this is the family
# alone, exactly as before. Under `target` an identity that names local weights
# also carries its model id, because two different local models are genuinely
# independent: separate weights, separate loaded copies in Ollama, no shared
# rate-limit window. Cloud identities keep family alone, since there the shared
# provider window is the very thing the gate exists to protect, and two Codex
# API workers contend for it no matter which model they name.
pipeline_pair_key() {
  local identity="$1" repo_root="$2" family model
  family="$(costlog_family_for_identity "$identity")"
  [[ "$(pipeline_pair_on "$repo_root")" == "target" ]] || { printf '%s\n' "$family"; return 0; }
  model="$(codex_local_model_for_identity "$identity")"
  if [[ -n "$model" ]]; then
    printf '%s/%s\n' "$family" "$model"
  else
    printf '%s\n' "$family"
  fi
}

# The one exception to "graph members never pair": two adjacent dependency
# cards that both opted in with `Dispatch: pipeline`, declare the same
# non-empty prerequisite set, are neither an ancestor of the other, sit in a
# valid graph and have every prerequisite proven landed on the base. A root
# that only others name, and any parent/child pair, stay outside it. The caller
# still applies the claims, route, budget, network and serial checks.
pipeline_ready_siblings() {
  local state_yaml="$1" head_stage="$2" tail_stage="$3" graph_rc="$4" graph_report="$5"
  [[ "$graph_rc" == "0" ]] || return 1
  state_json "$state_yaml" | jq -e --arg head "$head_stage" --arg tail "$tail_stage" \
    --argjson report "$graph_report" '
    ([.stages[] | select(.id == $head)][0]) as $h
    | ([.stages[] | select(.id == $tail)][0]) as $t
    | ($h != null and $t != null)
      and $h.dispatch == "pipeline" and $t.dispatch == "pipeline"
      and (($h.depends_on // []) | length) > 0
      and (($h.depends_on // []) | unique) == (($t.depends_on // []) | unique)
      and (($h.depends_on // []) | index($tail)) == null
      and (($t.depends_on // []) | index($head)) == null
      and ([$report.stages[] | select(.id == $head or .id == $tail)
            | select(.graph_member == true and .dependency_ready == true)] | length) == 2
    ' >/dev/null
}

# Print the admission kind, or log the graph's existing refusal.
pipeline_graph_kind() {
  local repo_root="$1" state_yaml="$2" head_stage="$3" tail_stage="$4" base_branch="$5"
  local graph_report='' graph_rc=0 head_graph_member tail_graph_member
  graph_report="$(dependency_graph_report "$repo_root" "$state_yaml" "$base_branch")" || graph_rc=$?
  if (( graph_rc == 0 || graph_rc == 2 )); then
    head_graph_member="$(jq -r --arg id "$head_stage" '[.stages[] | select(.id == $id)][0].graph_member // false' <<<"$graph_report")"
    tail_graph_member="$(jq -r --arg id "$tail_stage" '[.stages[] | select(.id == $id)][0].graph_member // false' <<<"$graph_report")"
    if [[ "$head_graph_member" == "true" || "$tail_graph_member" == "true" ]]; then
      if ! pipeline_ready_siblings "$state_yaml" "$head_stage" "$tail_stage" "$graph_rc" "$graph_report"; then
        log "pipeline pair ${head_stage} + ${tail_stage} refused: dependency graph member (${head_graph_member}/${tail_graph_member}) is not an eligible ready-sibling pair"
        return 1
      fi
      printf 'siblings\n'
      return 0
    fi
  elif state_json "$state_yaml" | jq -e --arg head "$head_stage" --arg tail "$tail_stage" \
      '([.stages[] | .depends_on? // []] | flatten) as $prerequisites
       | any(.stages[]; (.id == $head or .id == $tail)
           and ((.depends_on // []) | length > 0))
         or ($prerequisites | index($head) != null)
         or ($prerequisites | index($tail) != null)' >/dev/null; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: dependency graph inspection unavailable"
    return 1
  fi
  printf 'roots\n'
}

pipeline_serial_dispatch_allowed() {
  local repo_root="$1" state_yaml="$2" head_stage="$3" tail_stage="$4" manifest_path="$5"
  if pipeline_stage_declares_serial "$repo_root" "$state_yaml" "$head_stage" "$manifest_path"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: head ${head_stage} declares serial dispatch"
    return 1
  fi
  if pipeline_stage_declares_serial "$repo_root" "$state_yaml" "$tail_stage" "$manifest_path"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: tail ${tail_stage} declares serial dispatch"
    return 1
  fi
  return 0
}

pipeline_claimed_paths_allowed() {
  local head_stage="$1" tail_stage="$2" head_claims="$3" tail_claims="$4"
  if pipeline_claims_overlap "$head_claims" "$tail_claims"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: path claims overlap"
    return 1
  fi
  if pipeline_claims_require_serial "$head_claims" head \
     || pipeline_claims_require_serial "$tail_claims" tail; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: tick.sh and scripts/lib claims are serial-only"
    return 1
  fi
  return 0
}

pipeline_report_untried_pair() {
  local repo_root="$1" state_yaml="$2" head_stage="$3" manifest_path="$4"
  local tail_stage key path base_branch head_claims tail_claims
  tail_stage="$(pipeline_adjacent_pending_stage "$state_yaml" "$head_stage")" || return 0
  pipeline_pair_has_claims "$state_yaml" "$head_stage" "$tail_stage" || return 0
  key="$(pipeline_attempt_key "$state_yaml" "$head_stage" "$tail_stage")" || return 0
  path="$repo_root/state/pipeline-attempt.json"
  if [[ -f "$path" ]]; then
    local recorded
    recorded="$(cat "$path")" || return 0
    [[ "$recorded" != "$key" ]] || return 0
  fi
  # A formed pair may predate the attempt record.
  if state_json "$state_yaml" | jq -e --arg h "$head_stage" --arg t "$tail_stage" \
      '.pipeline_pair.head == $h and .pipeline_pair.tail == $t' >/dev/null; then
    return 0
  fi
  base_branch="$(resolve_base_branch "$repo_root" "$manifest_path")" || return 0
  [[ -n "$base_branch" ]] || return 0
  pipeline_graph_kind "$repo_root" "$state_yaml" "$head_stage" "$tail_stage" "$base_branch" >/dev/null || return 0
  pipeline_serial_dispatch_allowed "$repo_root" "$state_yaml" "$head_stage" "$tail_stage" "$manifest_path" || return 0
  head_claims="$(state_json "$state_yaml" | jq -c --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].path_claims // []')" || return 0
  tail_claims="$(state_json "$state_yaml" | jq -c --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].path_claims // []')" || return 0
  pipeline_claimed_paths_allowed "$head_stage" "$tail_stage" "$head_claims" "$tail_claims" || return 0
  log "pipeline pair ${head_stage} + ${tail_stage} not attempted: the verifier for ${head_stage} ended before any tick found it running"
}

pipeline_try_dispatch_tail() {
  local repo_root="$1" state_yaml="$2" head_stage="$3" manifest_path="$4"
  local tail_stage head_claims tail_claims head_failures tail_failures head_causes tail_causes
  local head_worker tail_worker head_family tail_family
  local base_branch graph_kind sibling_pair=false
  local pair_tail head_link head_verifier_pid loop_stage stacked_stage

  tail_stage="$(pipeline_adjacent_pending_stage "$state_yaml" "$head_stage")"
  if [[ -n "$tail_stage" ]]; then
    pipeline_record_attempt "$repo_root" "$state_yaml" "$head_stage" "$tail_stage" || true
  fi
  loop_stage="$(fix_loop_stage "$state_yaml")"
  if [[ -n "$loop_stage" ]]; then
    if pipeline_pair_has_claims "$state_yaml" "$head_stage" "$tail_stage"; then
      log "pipeline pair ${head_stage} + ${tail_stage} refused: a fix loop is open on ${loop_stage}" || true
    fi
    return 1
  fi
  pair_tail="$(state_json "$state_yaml" | jq -r '.pipeline_pair.tail // empty')" || return 1
  [[ -z "$pair_tail" || "$pair_tail" == "$head_stage" ]] || return 1
  [[ -n "$tail_stage" ]] || return 1
  stacked_stage="$(stacked_active_dependant "$state_yaml")"
  if [[ -n "$stacked_stage" ]]; then
    if pipeline_pair_has_claims "$state_yaml" "$head_stage" "$tail_stage"; then
      log "pipeline pair ${head_stage} + ${tail_stage} refused: stacked card ${stacked_stage} is already running" || true
    fi
    return 1
  fi
  base_branch="$(resolve_base_branch "$repo_root" "$manifest_path")"
  [[ -n "$base_branch" ]] || { log "pipeline pair ${head_stage} + ${tail_stage} refused: base branch unresolved"; return 1; }
  graph_kind="$(pipeline_graph_kind "$repo_root" "$state_yaml" "$head_stage" "$tail_stage" "$base_branch")" || return 1
  [[ "$graph_kind" != siblings ]] || sibling_pair=true
  head_claims="$(state_json "$state_yaml" | jq -c --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].path_claims // []')"
  tail_claims="$(state_json "$state_yaml" | jq -c --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].path_claims // []')"

  # No claims means serial by default and, deliberately, no pairing log.
  [[ "$(jq 'length' <<<"$head_claims")" != "0" && "$(jq 'length' <<<"$tail_claims")" != "0" ]] || return 1
  pipeline_serial_dispatch_allowed "$repo_root" "$state_yaml" "$head_stage" "$tail_stage" "$manifest_path" || return 1
  if [[ -n "$pair_tail" ]]; then
    head_link="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
      '[.stages[] | select(.id == $id)][0].lands_after // empty')" || return 1
    if [[ -n "$head_link" ]]; then
      log "pipeline pair ${head_stage} + ${tail_stage} refused: head ${head_stage} still lands after ${head_link}"
      return 1
    fi
    if [[ "$sibling_pair" == "true" ]]; then
      log "pipeline pair ${head_stage} + ${tail_stage} refused: ready siblings cannot chain"
      return 1
    fi
    head_verifier_pid="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
      '[.stages[] | select(.id == $id)][0].verifier_pid // empty')" || return 1
    if [[ -z "$head_verifier_pid" ]] || ! kill -0 "$head_verifier_pid" 2>/dev/null; then
      log "pipeline pair ${head_stage} + ${tail_stage} refused: head ${head_stage} has no running verifier" || true
      return 1
    fi
  fi
  if ! operator_hold_dispatch_gate "$repo_root" "$tail_stage"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: operator hold in force" || true
    return 1
  fi
  pipeline_pairing_disabled_refresh "$state_yaml" || true
  head_failures="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].pairing_failures // 0')"
  tail_failures="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].pairing_failures // 0')"
  if (( head_failures >= 2 )); then
    head_causes="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
      '[.stages[] | select(.id == $id)][0].pairing_failure_causes // [] | join(",")')"
    log "pipeline pair ${head_stage} + ${tail_stage} refused: head ${head_stage} pairing_failures=${head_failures}, causes=${head_causes}"
    return 1
  fi
  if (( tail_failures >= 2 )); then
    tail_causes="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
      '[.stages[] | select(.id == $id)][0].pairing_failure_causes // [] | join(",")')"
    log "pipeline pair ${head_stage} + ${tail_stage} refused: tail ${tail_stage} pairing_failures=${tail_failures}, causes=${tail_causes}"
    return 1
  fi
  if ! pipeline_tail_gate_met "$state_yaml" "$tail_stage"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: tail dispatch gate is not met"
    return 1
  fi
  pipeline_claimed_paths_allowed "$head_stage" "$tail_stage" "$head_claims" "$tail_claims" || return 1

  local head_dispatch_tip tail_base_tip
  head_dispatch_tip="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].dispatch_base_tip // empty')"
  tail_base_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
  if [[ "$sibling_pair" == "true" && -z "$head_dispatch_tip" ]]; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: head ${head_stage} records no dispatch base tip, so the common base is unproven; ${tail_stage} stays pending for serial dispatch"
    return 1
  fi
  if [[ "$sibling_pair" == "true" && "$tail_base_tip" != "$head_dispatch_tip" ]]; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: ${base_branch} is not at the head's dispatch base tip; ${tail_stage} stays pending for serial dispatch"
    return 1
  fi

  head_worker="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].worker // empty')"
  tail_worker="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].worker // empty')"
  if [[ "$(pipeline_pair_on "$repo_root")" == "off" ]]; then
    log "pipeline pair ${head_stage} + ${tail_stage}: alternation check off by configuration"
  else
    head_family="$(pipeline_pair_key "$head_worker" "$repo_root")"
    tail_family="$(pipeline_pair_key "$tail_worker" "$repo_root")"
    if [[ -z "$head_family" || "$head_family" == "$tail_family" ]]; then
      log "pipeline pair ${head_stage} + ${tail_stage} refused: worker dispatch targets do not alternate (${head_family})"
      return 1
    fi
  fi

  local p95 budget_path cap spent headroom required
  if ! p95="$(pipeline_p95_tokens "$repo_root")" || [[ ! "$p95" =~ ^[0-9]+$ ]]; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: no repo p95 dispatch history"
    return 1
  fi
  budget_path="$(budget_file "$repo_root")"
  # The same resolution the caps use (drain, then repo, then host default,
  # then floor): a repo without its own token_cap_total is not at zero
  # headroom, it is on the host default.
  cap="$(budget_effective_token_cap "$repo_root")"
  spent="$(jq -r '.tokens_spent // 0' "$budget_path")"
  headroom=$((cap - spent))
  required=$((p95 * 2))
  if (( headroom < required )); then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: budget headroom ${headroom} is below two p95 dispatches (${required})"
    return 1
  fi

  local card_path work_dir now_iso base_tip dispatch_base_tip worktree_rc=0
  card_path="$(stage_card_for_id "$repo_root" "$tail_stage" "$manifest_path")"
  [[ -n "$card_path" ]] || { log "pipeline pair ${head_stage} + ${tail_stage} refused: tail card missing"; return 1; }
  gui_battery_dispatch_gate "$repo_root" "$tail_stage" "$card_path" || return 1
  if ! quota_gate_role_dispatch "$repo_root" "$state_yaml" "$tail_stage" worker; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: provider-window reserve held"
    return 1
  fi
  # Captured immediately: the tail's own reserve_exempt stamp below records
  # the rule that let this dispatch through, so its verifier can still land
  # the stage even if the clock has moved on by the time it is reaped.
  local tail_reserve_exempt=false
  [[ "$QUOTA_GATE_RESOLVED_WINDOW" == "overnight" || "$QUOTA_GATE_RESOLVED_WINDOW" == "drain-ignore-reserve" ]] \
    && tail_reserve_exempt=true
  if ! budget_gate_dispatch "$repo_root" "worker dispatch for ${tail_stage}"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: budget gate refused"
    return 1
  fi
  if ! network_preflight_ok; then
    log "dispatch deferred: network preflight failed (${NETWORK_PREFLIGHT_REASON}); pipeline pair ${head_stage} + ${tail_stage} not formed"
    return 1
  fi
  if ! worker_admission_routes_ok "$repo_root" "$tail_stage" "$card_path"; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: route preflight failed for ${tail_stage}" || true
    return 1
  fi
  base_tip="$(git -C "$repo_root" rev-parse "refs/heads/${base_branch}" 2>/dev/null || true)"
  work_dir="$(ensure_run_worktree "$repo_root" "$tail_stage" "$base_branch" "$card_path")" || worktree_rc=$?
  if (( worktree_rc == 2 )); then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: run worktree for ${tail_stage} is not ready" || true
    return 1
  fi
  if (( worktree_rc != 0 )) || [[ -z "$work_dir" ]]; then
    log "pipeline pair ${head_stage} + ${tail_stage} refused: tail run worktree failed"
    return 1
  fi
  dispatch_base_tip="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || true)"
  [[ -n "$dispatch_base_tip" ]] || { log "pipeline pair ${head_stage} + ${tail_stage} refused: tail dispatch base tip unresolved"; return 1; }
  # The base can move between the tip comparison above and the worktree cut
  # (network preflight, quota reads), so the cut itself is the evidence: the
  # tail's worktree and the base must both sit at the head's tip after it.
  if [[ "$sibling_pair" == "true" ]]; then
    local base_after_cut
    base_after_cut="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
    if [[ "$dispatch_base_tip" != "$head_dispatch_tip" || "$base_after_cut" != "$head_dispatch_tip" ]]; then
      teardown_run_worktree "$repo_root" "$tail_stage"
      log "pipeline pair ${head_stage} + ${tail_stage} refused: ${base_branch} moved while admitting the tail (worktree cut at ${dispatch_base_tip}, ${base_branch} at ${base_after_cut:-unresolved}, head's tip ${head_dispatch_tip}); its worktree was removed and ${tail_stage} stays pending for serial dispatch"
      return 1
    fi
  fi
  base_tip="$dispatch_base_tip"

  now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $tail)).status = "in_progress"
    | (.stages[] | select(.id == $tail)).started_at = $now
    | (.stages[] | select(.id == $tail)).base_branch = $base
    | (.stages[] | select(.id == $tail)).dispatch_base_tip = $dispatch_base_tip
    | del((.stages[] | select(.id == $tail)).pair_rebased_onto)
    | (.stages[] | select(.id == $tail)).reserve_exempt = $exempt
    | (.stages[] | select(.id == $tail)).lands_after = $head
    | .pipeline_pair = {head:$head, tail:$tail, base_tip:$tip,
                        phase:"workers-overlapped", rebase_required:false}' \
    --arg head "$head_stage" --arg tail "$tail_stage" --arg now "$now_iso" \
    --arg base "$base_branch" --arg tip "$base_tip" --arg dispatch_base_tip "$dispatch_base_tip" \
    --argjson exempt "$tail_reserve_exempt"
  local worker_spawn_rc=0
  if [[ -f "$repo_root/state/worker-sessions/$tail_stage.json" ]]; then
    log "stage $tail_stage starts afresh: pipeline pair tail cannot resume"
  fi
  spawn_worker_for_stage "$card_path" "$repo_root" "$work_dir" || worker_spawn_rc=$?
  if (( worker_spawn_rc != 0 )); then
    state_apply_json "$state_yaml" '
      (.stages[] | select(.id == $id)).status = "stalled"
      | (.stages[] | select(.id == $id)).stall_marker = "dispatch_configuration_fault:worker"
      | del(.pipeline_pair)' --arg id "$tail_stage"
    pipeline_release_tails "$state_yaml" "$tail_stage"
    budget_halt "$repo_root" "dispatch-configuration-fault"
    log "pipeline pair ${head_stage} + ${tail_stage} dropped to serial: tail worker dispatch failed"
    return 1
  fi
  budget_dispatch_started "$repo_root" "$tail_stage" worker
  state_apply_json "$state_yaml" '.current_stage = $head' --arg head "$head_stage" || return 1
  log "pipeline pair formed: worker ${tail_stage} dispatched while verifier ${head_stage} is running (p95 ${p95}, headroom ${headroom})"
  return 0
}

# The order link. Every pipeline pair gives its tail `lands_after: <head>` when
# it forms, and the field outlives the pair record. It is dropped in three
# places only: where the tick consumes the head's failure
# (pipeline_release_tails), where the tail is rebased onto the head's landed
# commit (pipeline_drop_link_after_rebase), and where the tail is dispatched
# again outside the pair (dispatch_pending_stage_if_available). While it
# stands, every path that can move a base asks pipeline_tail_landing_hold_reason
# first.

# pipeline_order_link <state.yaml> <tail-stage>: one JSON object holding the
# tail's link and what the state records about its head. `head` is empty when
# the tail carries no link. The head's dispatch base and landed run tip are
# diff_from and diff_to. A rebased head also needs the tail's dispatch base
# to isolate its own changes. landed_commit is the commit that reached the
# base, which differs after a disjoint rebase.
pipeline_order_link() {
  local state_yaml="$1" stage_id="$2"
  state_json "$state_yaml" | jq -c --arg id "$stage_id" '
    ([.stages[] | select(.id == $id)][0] // {}) as $t
    | ($t.lands_after // "") as $head
    | ([.stages[] | select(.id == $head)][0] // {}) as $h
    | {head: $head,
       status: ($h.status // ""),
       integration: ($h.integration.state // ""),
       diff_from: ($h.dispatch_base_tip // ""),
       diff_to: ($h.integration.head // ""),
       head_rebased_onto: ($h.pair_rebased_onto // ""),
       tail_dispatch_base_tip: ($t.dispatch_base_tip // ""),
       landed_commit: ($h.integration.rebased_tip // $h.integration.head // ""),
       base_branch: ($h.integration.base_branch // "")}'
}

# pipeline_changed_paths <repo-root> <from> <to>: the files that differ between
# two commits, state/ aside. Rename detection is off, so a renamed file counts
# as both its old and its new path. It fails, printing why, when a commit is not
# recorded, cannot be read, or the diff itself fails, so a caller can never
# take an uncomputable comparison for an empty one.
pipeline_changed_paths() {
  local repo_root="$1" from="$2" to="$3" commit paths
  for commit in "$from" "$to"; do
    if [[ ! "$commit" =~ ^[0-9a-f]{7,40}$ ]]; then
      printf 'a commit it needs is not recorded\n'
      return 1
    fi
    if ! git -C "$repo_root" cat-file -e "${commit}^{commit}" 2>/dev/null; then
      printf 'commit %s cannot be read\n' "$commit"
      return 1
    fi
  done
  if ! paths="$(git -C "$repo_root" diff --no-renames --name-only "$from" "$to" -- . ':(exclude)state' 2>/dev/null)"; then
    printf 'the diff from %s to %s failed\n' "$from" "$to"
    return 1
  fi
  printf '%s\n' "$paths"
}

# A chained tail was cut after its grandparent landed and its head rebased.
# Their common base excludes the inherited changes even if dev moved again
# between the head's rebase and the tail's dispatch. Use the recorded run tip
# before any landing-time rebase, rather than the current base branch.
pipeline_head_changed_paths() {
  local repo_root="$1" link="$2" from to tail_base
  from="$(jq -r '.diff_from' <<<"$link")"
  to="$(jq -r '.diff_to' <<<"$link")"
  if [[ -n "$(jq -r '.head_rebased_onto // empty' <<<"$link")" ]]; then
    tail_base="$(jq -r '.tail_dispatch_base_tip' <<<"$link")"
    if [[ ! "$from" =~ ^[0-9a-f]{7,40}$ || ! "$to" =~ ^[0-9a-f]{7,40}$ || ! "$tail_base" =~ ^[0-9a-f]{7,40}$ ]]; then
      printf 'a commit it needs is not recorded\n'
      return 1
    fi
    if ! git -C "$repo_root" cat-file -e "${from}^{commit}" 2>/dev/null; then
      printf 'commit %s cannot be read\n' "$from"
      return 1
    fi
    if ! from="$(git -C "$repo_root" merge-base --all "$tail_base" "$to" 2>/dev/null)" || [[ ! "$from" =~ ^[0-9a-f]{7,40}$ ]]; then
      printf 'the rebased head and tail dispatch base share no unique readable merge base\n'
      return 1
    fi
  fi
  pipeline_changed_paths "$repo_root" "$from" "$to"
}

# pipeline_run_branch_paths <repo-root> <base-branch> <run-branch>: the files a
# run branch would bring to its base, from where it left the base to its tip.
# Fails like pipeline_changed_paths.
pipeline_run_branch_paths() {
  local repo_root="$1" base_branch="$2" run_branch="$3" base_tip run_tip fork
  base_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
  run_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${run_branch}" 2>/dev/null || true)"
  if [[ -z "$base_tip" || -z "$run_tip" ]]; then
    printf '%s or %s does not resolve\n' "$base_branch" "$run_branch"
    return 1
  fi
  if ! fork="$(git -C "$repo_root" merge-base "$base_tip" "$run_tip" 2>/dev/null)" || [[ -z "$fork" ]]; then
    printf '%s and %s share no merge base\n' "$base_branch" "$run_branch"
    return 1
  fi
  pipeline_changed_paths "$repo_root" "$fork" "$run_tip"
}

# pipeline_tail_landing_hold_reason <repo-root> <state.yaml> <stage> <base-branch> <run-branch>
# Prints a reason and returns 0 when this stage carries an order link and must
# not land now; returns 1 when it may. The tail is held while its head is
# pending, in progress, or completed without a merged integration; any other
# head status releases it. Once the head has landed, the tail is held if its
# run branch changes a file the head's landed diff changed, or if that
# comparison cannot be computed. The landing rebase checks the union ledger.
# Callers hold the repo lock, so the run branch compared is the one about to land.
pipeline_tail_landing_hold_reason() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" base_branch="$4" run_branch="$5"
  local link head_stage head_status head_integration head_paths tail_paths overlap ignore_path=""
  if ! link="$(pipeline_order_link "$state_yaml" "$stage_id")" || [[ -z "$link" ]]; then
    printf 'its order link cannot be read from the state\n'
    return 0
  fi
  head_stage="$(jq -r '.head' <<<"$link")"
  [[ -n "$head_stage" ]] || return 1
  head_status="$(jq -r '.status' <<<"$link")"
  head_integration="$(jq -r '.integration' <<<"$link")"
  case "$head_status" in
    pending|in_progress)
      printf 'head %s is unresolved (%s)\n' "$head_stage" "$head_status"
      return 0
      ;;
    completed) ;;
    *) return 1 ;;
  esac
  if [[ "$head_integration" != "merged" ]]; then
    printf 'head %s has not landed (integration %s)\n' "$head_stage" "${head_integration:-unrecorded}"
    return 0
  fi
  if ! head_paths="$(pipeline_head_changed_paths "$repo_root" "$link")"; then
    if [[ -n "$(jq -r '.head_rebased_onto // empty' <<<"$link")" ]]; then
      printf 'pipeline-rebase-input-missing: '
    fi
    printf 'the landed diff of head %s cannot be computed (%s)\n' "$head_stage" "$head_paths"
    return 0
  fi
  if ! tail_paths="$(pipeline_run_branch_paths "$repo_root" "$base_branch" "$run_branch")"; then
    printf 'its own diff cannot be compared with landed head %s (%s)\n' "$head_stage" "$tail_paths"
    return 0
  fi
  if [[ $'\n'"$head_paths"$'\n' == *$'\nmemory/facts.jsonl\n'* ]] && fact_ledger_uses_union "$repo_root"; then
    ignore_path=memory/facts.jsonl
  fi
  overlap="$(file_path_overlap "$head_paths" "$tail_paths" "$ignore_path")"
  [[ -n "$overlap" ]] || return 1
  printf 'it changes %s, which its landed head %s also changed\n' "$overlap" "$head_stage"
}

# pipeline_release_tails <state.yaml> <head-stage>: drop the order link of every
# tail waiting on this head. Called wherever the tick consumes a head's end
# that is not a PASS, so a released tail stays released if the head is later
# requeued. Keyed on the link itself, because the pair record may be gone.
pipeline_release_tails() {
  local state_yaml="$1" head_stage="$2" tails
  tails="$(state_json "$state_yaml" | jq -r --arg head "$head_stage" \
    '[.stages[] | select(.lands_after == $head) | .id] | join(", ")')" || return 0
  [[ -n "$tails" ]] || return 0
  state_apply_json "$state_yaml" \
    '(.stages[] | select(.lands_after == $head)) |= del(.lands_after)' --arg head "$head_stage"
  log "order link dropped: ${head_stage} did not pass, so ${tails} no longer lands behind it"
}

# Backstop for pipeline_release_tails. Every failure end the tick records
# leaves the head in one of the shared failure statuses (alert-statuses.sh),
# so a link still pointing at such a head is dropped at the next fire
# whichever path recorded the end.
pipeline_release_tails_of_failed_heads() {
  local state_yaml="$1" head_stage
  declare -F alert_stage_statuses_json >/dev/null || return 0
  while IFS= read -r head_stage; do
    [[ -n "$head_stage" ]] || continue
    pipeline_release_tails "$state_yaml" "$head_stage"
  done < <(state_json "$state_yaml" | jq -r --argjson failure_statuses "$(alert_stage_statuses_json)" '
    [.stages[] | select(.fix_loop.state != "open")
      | select(.status as $status | $failure_statuses | index($status) != null) | .id] as $failed
    | [.stages[] | (.lands_after // empty) | select(. as $head | $failed | index($head) != null)]
    | unique | .[]' 2>/dev/null || true)
}

# pipeline_drop_link_after_rebase <repo-root> <state.yaml> <tail-stage> <tail-tip>
# Drop the tail's order link once the tail sits on its head's landed commit and
# that commit is on the base. From then on the tail lands as any single stage.
pipeline_drop_link_after_rebase() {
  local repo_root="$1" state_yaml="$2" tail_stage="$3" tail_tip="$4"
  local link head_stage landed base_branch
  link="$(pipeline_order_link "$state_yaml" "$tail_stage")" || return 0
  head_stage="$(jq -r '.head // empty' <<<"$link")"
  [[ -n "$head_stage" ]] || return 0
  [[ "$(jq -r '.status' <<<"$link")" == "completed" && "$(jq -r '.integration' <<<"$link")" == "merged" ]] || return 0
  landed="$(jq -r '.landed_commit' <<<"$link")"
  base_branch="$(jq -r '.base_branch' <<<"$link")"
  [[ "$landed" =~ ^[0-9a-f]{7,40}$ && -n "$base_branch" && -n "$tail_tip" ]] || return 0
  git -C "$repo_root" merge-base --is-ancestor "$landed" "refs/heads/${base_branch}" 2>/dev/null || return 0
  git -C "$repo_root" merge-base --is-ancestor "$landed" "$tail_tip" 2>/dev/null || return 0
  state_apply_json "$state_yaml" \
    'del((.stages[] | select(.id == $tail)).lands_after)' --arg tail "$tail_stage"
  log "order link dropped: ${tail_stage} is rebased onto ${head_stage}'s landed commit ${landed}"
}

pipeline_after_head_resolution() {
  local state_yaml="$1" head_stage="$2"
  local pair_head tail_stage head_status head_integration tail_lands_after
  pair_head="$(state_json "$state_yaml" | jq -r '.pipeline_pair.head // empty')"
  [[ "$pair_head" == "$head_stage" ]] || return 0
  tail_stage="$(state_json "$state_yaml" | jq -r '.pipeline_pair.tail // empty')"
  [[ -n "$tail_stage" ]] || return 0
  head_status="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].status // empty')"
  head_integration="$(state_json "$state_yaml" | jq -r --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0].integration.state // empty')"
  tail_lands_after="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].lands_after // empty')"

  if [[ "$head_status" == "completed" && "$tail_lands_after" == "$head_stage" \
        && "$head_integration" != "merged" ]]; then
    state_apply_json "$state_yaml" '
      .pipeline_pair.phase = "head-awaiting"
      | .pipeline_pair.rebase_required = false
      | .current_stage = $tail' --arg tail "$tail_stage"
    log "pipeline pair ${head_stage} + ${tail_stage}: queue head passed but has not landed (integration ${head_integration:-unrecorded}); tail lands only behind it"
  elif [[ "$head_status" == "completed" ]]; then
    state_apply_json "$state_yaml" '
      .pipeline_pair.phase = "head-landed"
      | .pipeline_pair.rebase_required = true
      | .current_stage = $tail' --arg tail "$tail_stage"
    log "pipeline pair ${head_stage} + ${tail_stage}: queue head landed; tail waits for actual-diff rebase"
  else
    state_apply_json "$state_yaml" '
      .pipeline_pair.phase = "head-failed"
      | .pipeline_pair.rebase_required = false
      | .current_stage = $tail' --arg tail "$tail_stage"
    log "pipeline pair ${head_stage} + ${tail_stage} dropped to serial after ${head_status}; ${tail_stage} will use plain fast-forward"
  fi
}

pipeline_escalate_tail() {
  local repo_root="$1" state_yaml="$2" tail_stage="$3" reason="$4" pairing_cause="${5:-}"
  if [[ -n "$pairing_cause" ]]; then
    pipeline_record_pairing_failure "$state_yaml" "$tail_stage" "$pairing_cause"
  fi
  state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $tail)).status = "stalled"
    | (.stages[] | select(.id == $tail)).stall_marker = $reason
    | .pipeline_pair.phase = "controller-escalation"
    | .current_stage = null' --arg tail "$tail_stage" --arg reason "$reason"
  pipeline_release_tails "$state_yaml" "$tail_stage"
  budget_halt "$repo_root" "controller-escalation"
  log "pipeline pair controller escalation for ${tail_stage}: ${reason}; no headless conflict resolution attempted"
}

# file_path_overlap: print the first path shared by two newline-delimited path
# lists, with an optional exact path to ignore.
file_path_overlap() {
  local left_paths="$1" right_paths="$2" ignore_path="${3:-}"
  comm -12 <(printf '%s\n' "$left_paths" | awk -v ignore="$ignore_path" 'length && $0 != ignore' | sort -u) \
           <(printf '%s\n' "$right_paths" | sed '/^$/d' | sort -u) | head -n1
}

fact_ledger_uses_union() {
  local attribute
  attribute="$(git -C "$1" check-attr merge -- memory/facts.jsonl)" || return 1
  [[ "$attribute" == 'memory/facts.jsonl: merge: union' ]]
}

fact_ledger_only_adds_lines() {
  local work="$1" dispatch_tip="$2" base_tip="$3" run_tip="$4"
  local path=memory/facts.jsonl tip entry changes
  for tip in "$dispatch_tip" "$base_tip" "$run_tip"; do
    entry="$(git -C "$work" ls-tree "$tip" -- "$path")" || return 1
    [[ "$entry" == '100644 blob '* ]] || return 1
  done
  for tip in "$base_tip" "$run_tip"; do
    changes="$(git -C "$work" diff --no-ext-diff --no-textconv --text --numstat "$dispatch_tip" "$tip" -- "$path")" || return 1
    [[ -z "$changes" || "$changes" == *$'\t0\t'"$path" ]] || return 1
  done
}

# rebase_disjoint_run_branch: mechanically rebase a committed, verified run
# branch only when the base movement and the run's verified diff are
# disjoint apart from an append-only union ledger. Its stdout reports
# rebased:<new-tip>, overlap:<path>, unavailable, or
# conflict. A conflict is always aborted in the run worktree; callers park it.
rebase_disjoint_run_branch() {
  local repo_root="$1" work_dir="$2" dispatch_base_tip="$3" base_branch="$4" run_branch="$5"
  local base_tip run_tip base_paths run_paths overlap rebase_rc=0 rebased_tip
  base_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
  run_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${run_branch}" 2>/dev/null || true)"
  if [[ -z "$dispatch_base_tip" || -z "$base_tip" || -z "$run_tip" ]] \
     || ! git -C "$repo_root" merge-base --is-ancestor "$dispatch_base_tip" "$base_tip" 2>/dev/null \
     || ! git -C "$repo_root" merge-base --is-ancestor "$dispatch_base_tip" "$run_tip" 2>/dev/null; then
    printf 'unavailable\n'
    return 0
  fi

  local differing_paths shared_paths ignore_path=""
  base_paths="$(git -C "$repo_root" diff --ignore-submodules=none --no-renames --name-only "$dispatch_base_tip" "$base_tip" -- . ':(exclude)state' | sort -u)" &&
  run_paths="$(git -C "$repo_root" diff --ignore-submodules=none --no-renames --name-only "$dispatch_base_tip" "$run_tip" -- . ':(exclude)state' | sort -u)" &&
  differing_paths="$(git -C "$repo_root" diff --ignore-submodules=none --no-renames --name-only "$base_tip" "$run_tip" -- . ':(exclude)state' | sort -u)" || {
    printf 'unavailable\n'
    return 0
  }
  shared_paths="$(comm -12 <(printf '%s\n' "$base_paths") <(printf '%s\n' "$run_paths"))"
  if [[ $'\n'"$shared_paths"$'\n' == *$'\nmemory/facts.jsonl\n'* ]] &&
     fact_ledger_uses_union "$work_dir" && fact_ledger_only_adds_lines "$work_dir" "$dispatch_base_tip" "$base_tip" "$run_tip"; then
    ignore_path=memory/facts.jsonl
  fi
  overlap="$(file_path_overlap "$shared_paths" "$differing_paths" "$ignore_path")"
  if [[ -n "$overlap" ]]; then
    printf 'overlap:%s\n' "$overlap"
    return 0
  fi

  if [[ -n "${6:-}" ]]; then
    printf '%s\n' "$base_tip" > "$6.onto.tmp" && mv "$6.onto.tmp" "$6.onto" || return 1
  fi
  if [[ -n "${7:-}" ]]; then
    landing_step "$work_dir" "$7" onto "$run_tip" "$base_tip" || return 1
    local -x GIT_REFLOG_ACTION="${7##*/}"
  fi
  git -c maintenance.auto=false -C "$work_dir" rebase "$base_tip" >/dev/null 2>&1 || rebase_rc=$?
  if (( rebase_rc != 0 )); then
    git -c maintenance.auto=false -C "$work_dir" rebase --abort >/dev/null 2>&1 || true
    printf 'conflict\n'
    return 0
  fi
  rebased_tip="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || true)"
  if [[ -z "$rebased_tip" ]]; then
    printf 'conflict\n'
    return 0
  fi
  printf 'rebased:%s\n' "$rebased_tip"
}

# stage_run_worktree_changes <work-dir>: stage every change in a run worktree
# except its state link. `git add` exits 1 when an exclude pathspec names an
# ignored path, which is what a subscriber's literal `state` ignore makes of
# the link, so the exclusion is used only where the link is not already
# ignored. Either way the link is never staged.
stage_run_worktree_changes() {
  local work_dir="$1"
  if git -C "$work_dir" check-ignore -q -- state 2>/dev/null; then
    git -C "$work_dir" add -A -- . >/dev/null 2>&1
  else
    git -C "$work_dir" add -A -- . ':(exclude)state' >/dev/null 2>&1
  fi
}

stacked_on_snapshot() {
  state_json "$1" | jq -e --arg id "$2" '
    any(.stages[]?; .id == $id and .stacked.cut_commit != null
        and .dispatch_base_tip == .stacked.cut_commit)' >/dev/null
}

stacked_refuse_snapshot() {
  local state_yaml="$1" stage_id="$2" action="$3"
  if stacked_on_snapshot "$state_yaml" "$stage_id"; then
    log "${action}: ${stage_id} is still on its stacked snapshot"
    return 1
  fi
}

stacked_active_dependant() {
  local state_yaml="$1" head="${2:-}"
  state_json "$state_yaml" | jq -r --arg head "$head" '
    first(.stages[]? | select(.status == "in_progress" and .stacked.cut_commit != null
      and .dispatch_base_tip == .stacked.cut_commit and ($head == "" or .stacked.head == $head)) | .id) // empty'
}

# Verdict resolution makes the dependant current. Only revisit it for a head
# consumed in this fire, once its worker has actually returned.
stacked_returned_after_landing() {
  local repo="$1" yaml="$2" tail worker verifier candidate
  shift 2
  candidate="$(state_json "$yaml" | jq -r --args '
    .current_stage as $current
    | [.stages[] | select(.status == "completed" and .integration.state == "merged")
       | .id | select(IN($ARGS.positional[]))] as $landed
    | .stages[] | select(.id == $current and .status == "in_progress" and
        .stacked.cut_commit != null and .dispatch_base_tip == .stacked.cut_commit and
        (.stacked.head | IN($landed[])))
    | [.id, (.worker_pid // "-"), (.verifier_pid // "-")] | @tsv' "$@")" || return 1
  [[ -n "$candidate" ]] || return 0
  IFS=$'\t' read -r tail worker verifier <<<"$candidate"
  if { [[ "$worker" == - ]] || ! kill -0 "$worker" 2>/dev/null; } &&
     { [[ "$verifier" == - ]] || ! kill -0 "$verifier" 2>/dev/null; } &&
     [[ -f "$(worker_envelope_path "$repo" "$tail")" ]]; then
    printf '%s\n' "$tail"
  fi
}

# Copy the index so staged paths remain known to add, even when ignored, but
# take the content from the worktree just as the PASS commit does.
stacked_worktree_tree() (
  local work_dir="$1" scratch index
  scratch="$(mktemp -d)" || return 1
  trap 'rm -rf "$scratch"' EXIT
  index="$(git -C "$work_dir" rev-parse --path-format=absolute --git-path index)" || return 1
  export GIT_INDEX_FILE="$scratch/index"
  if [[ -f "$index" ]]; then
    cp "$index" "$GIT_INDEX_FILE" || return 1
  else
    git -C "$work_dir" read-tree HEAD || return 1
  fi
  git -C "$work_dir" reset -q HEAD -- state || return 1
  # A literal exclude can still make add complain about an ignored state
  # link when the index tracks paths below it. Match the same paths by glob.
  git -C "$work_dir" add -A -- . ':(glob,exclude)[s]tate' ':(glob,exclude)[s]tate/**' || return 1
  git -C "$work_dir" write-tree
)

# Keep both the index and newly hashed objects temporary. Git quotes unusual
# path names in the listing so even a name containing a newline occupies one line.
verifier_tree_listing() (
  local work="$1" objects scratch head tree
  head="$(git -C "$work" rev-parse HEAD)" || return 1
  printf '%s\n' "$head"
  objects="$(git -C "$work" rev-parse --path-format=absolute --git-path objects)" || return 1
  scratch="$(mktemp -d)" || return 1
  trap 'rm -rf "$scratch"' EXIT
  export GIT_OBJECT_DIRECTORY="$scratch" GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects"
  tree="$(stacked_worktree_tree "$work")" || return 1
  git -C "$work" -c core.quotePath=true ls-tree -r --full-tree "$tree" |
    awk -F '\t' '$2 !~ /^"?state(\/|$)/'
)

# The verifier record describes the input. This private, atomic receipt names
# the staged tree, then the original commit and each intended rebase target.
# The receipt name also marks Git's ref updates, including the interval before
# the tick can read back a newly created commit id.
landing_step() {
  python3 -I - "$@" <<'PYLAND'
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile

work, receipt, step, *args = sys.argv[1:]
os.chdir(work)
receipt = Path(receipt)
ledger = Path("memory/facts.jsonl")


def require(condition):
    if not condition:
        sys.exit(1)


def git(*args):
    return subprocess.check_output(["git", *args]).rstrip(b"\n")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def contents(path):
    require(not path.is_symlink())
    return path.read_bytes() if path.exists() else b""


def replace(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.write(data)
    os.replace(out.name, path)


def save(**fields):
    record.update(fields)
    payload = json.dumps(record, sort_keys=True).encode()
    replace(receipt, sha(payload).encode() + b"\n" + payload)


def prefix(data):
    return [len(data), sha(data)]


def before_commit(listing, verified):
    if "ledger" not in record:
        require(listing == verified)
        return

    def without_ledger(lines):
        return [line for line in lines.split(b"\n") if not line.endswith(b"\tmemory/facts.jsonl")]

    require(without_ledger(listing) == without_ledger(verified))
    require(not ledger.parent.is_symlink())
    data = contents(ledger)
    size, digest = record["ledger"]
    require(sha(data[:size]) == digest)
    mode = record["mode"]
    if mode is not None:
        require(ledger.is_file() and ledger.stat().st_mode == mode)
        if len(data) > size:
            with ledger.open("r+b") as out:
                out.truncate(size)
    elif ledger.exists():
        require(data and not ledger.stat().st_mode & 0o111)
        ledger.unlink()


def recover(branch, base, verifier):
    saved = Path(verifier).read_bytes()
    require(sha(saved) == record["verifier"])
    listing = os.fdopen(3, "rb").read()
    head = git("rev-parse", "HEAD").decode()
    run = git("rev-parse", branch).decode()
    original, onto = record["original"], record["onto"]
    rebase = receipt.parent / "rebase-merge"
    require(not (receipt.parent / "rebase-apply").exists())
    if not rebase.exists():
        require(git("symbolic-ref", "HEAD").decode() == branch and head == run)
        if not original and head == record["verified"]:
            before_commit(listing, saved.split(b"\n", 1)[1])
            return

    # Check the index as well as the files before any abort or reset.
    require(not git("status", "--porcelain", "--untracked-files=all", "--", ".", ":(exclude)state"))
    entries = git("-c", "core.quotePath=true", "ls-tree", "-r", "HEAD").splitlines()
    tree = b"\n".join(line for line in entries if line.split(b"\t", 1)[1].lstrip(b'"').split(b"/", 1)[0] != b"state")
    require(listing.rstrip(b"\n") == (head.encode() + b"\n" + tree).rstrip(b"\n"))
    action = receipt.name
    if rebase.exists():
        require(onto and run == original)
        for name, value in (("head-name", branch), ("orig-head", original), ("onto", onto)):
            require((rebase / name).read_text().strip() == value)
        # Every detached commit back to the recorded target must be a pick
        # made by this rebase. A clean checkout alone also fits a foreign commit.
        git("merge-base", "--is-ancestor", onto, head)
        picks = git("rev-list", "--first-parent", f"{onto}..HEAD").splitlines()
        log = git("reflog", "show", "-n", str(len(picks) + 1), "--format=%H %gs", "HEAD").splitlines()
        require(len(log) == len(picks) + 1 and log[-1].startswith(f"{onto} {action} (start):".encode()))
        require(all(line.startswith(oid + f" {action} (pick):".encode()) for oid, line in zip(picks, log)))
        git("-c", "maintenance.auto=false", "rebase", "--abort")
    elif not original:
        require(git("show", "-s", "--format=%P %T", head).decode() == f"{record['verified']} {record['tree']}")
        require(git("reflog", "show", "-1", "--format=%H %gs", branch).startswith(f"{head} {action}:".encode()))
        original = head
    elif head != original:
        require(onto and git("reflog", "show", "-1", "--format=%H %gs", branch)
                == f"{head} {action} (finish): {branch} onto {onto}".encode())
        git("merge-base", "--is-ancestor", onto, head)
        if git("rev-parse", base).decode() != onto:
            ancestor_rc = subprocess.run(["git", "merge-base", "--is-ancestor", head, base]).returncode
            require(ancestor_rc in (0, 1))
            if ancestor_rc == 1:
                # Compare only the original work with the new base.
                git("reset", "--keep", original)
    print(original)


if step == "begin":
    verifier = Path(args[0])
    saved = verifier.read_bytes()
    require(not receipt.exists())
    record = {}
    save(episode=receipt.name, verifier=sha(saved), verified=saved.splitlines()[1].decode(),
         tree=None, original=None, onto=None)
    sys.exit(0)

digest, _, payload = contents(receipt).partition(b"\n")
require(sha(payload).encode() == digest)
record = json.loads(payload)
require(record["episode"] == receipt.name)
if step == "resume":
    recover(*args)
elif step == "facts":
    require(not ledger.parent.is_symlink())
    mode = ledger.lstat().st_mode if ledger.exists() else None
    require(mode is None or stat.S_ISREG(mode))
    save(ledger=prefix(contents(ledger)), mode=mode, pending=prefix(contents(Path(args[0]))))
elif step == "prepare":
    save(tree=git("write-tree").decode())
elif step == "seal":
    if not record["original"]:
        tip = git("rev-parse", "HEAD").decode()
        pending = Path(args[0])
        data = contents(pending)
        if "pending" in record:
            size, digest = record["pending"]
            # A later queue entry belongs to the next landing. If the tick
            # died after the rename, the old prefix is already gone.
            if size and sha(data[:size]) == digest:
                replace(pending, data[size:])
        elif len(args) > 1:
            # Keep the first timestamps if interrupted between the two renames.
            measured = record["measured"].encode() if "measured" in record else Path(args[1]).read_bytes()
            if measured and not data[record.get("offset", len(data)):].startswith(measured):
                save(measured=measured.decode(), offset=len(data))
                replace(pending, data + measured)
        save(original=tip)
    print(record["original"])
elif step == "onto":
    require(record["original"] == args[0])
    save(onto=args[1])
else:
    sys.exit(1)
PYLAND
}

# A matching record outlives a verifier crash, but a new worker attempt or
# tick-owned rebase changes the key. Status 1 means the stage was stopped;
# status 2 means the guard could not finish and no dispatch may proceed.
# Status 3 means consumption has a matching record (or a deferred verdict
# still needs to establish whether it matches). Keep that worktree intact
# if a paused verdict cannot be settled yet.
guard_verifier_tree() (
  local repo="$1" yaml="$2" stage="$3" phase="$4" work row key record saved_key="" tmp listing detail
  local landing="" episode base resumed last_action
  work="$(worktree_path_for_stage "$repo" "$stage")" || return 2
  [[ -d "$work" ]] || return 0
  row="$(fix_loop_row "$yaml" "$stage")" || return 2
  jq -e '.reassessment == null' <<<"$row" >/dev/null || return 0
  key="$(jq -c '[.started_at,.dispatch_base_tip,.pair_rebased_onto,.stacked.rebased_onto]' <<<"$row")" || return 2
  if ! record="$(git -C "$work" rev-parse --path-format=absolute --git-path autometta-verifier-tree 2>/dev/null)"; then
    log "stage ${stage}: cannot locate verifier tree record"
    return 2
  fi
  if [[ "$phase" == consume && "${5:-}" == PASS ]]; then
    base="$(jq -r '.base_branch // empty' <<<"$row")" || return 2
    if [[ -n "$base" ]]; then
      episode="$(jq -c --arg key "$key" '[$key,.id,.run_id,.repair_attempts,.limit_rewinds,.verifier_attempts,.verifier_started_at,.base_branch]' <<<"$row" |
        git hash-object --stdin)" || return 2
      landing="${record%/*}/autometta-landing-$episode"
    fi
  fi
  if [[ -e "$record" ]] && ! IFS= read -r saved_key 2>/dev/null < "$record"; then
    [[ "$phase" != deferred ]] || return 3
    if [[ "$phase" == dispatch ]]; then
      log "dispatch deferred: cannot read verifier tree record for ${stage}"
      return 2
    fi
    detail="comparison unavailable"
  elif [[ "$phase" == deferred ]]; then
    [[ "$saved_key" != "$key" ]] || return 3
    return 0
  elif [[ "$saved_key" != "$key" ]]; then
    if [[ "$phase" == consume ]]; then
      # A legacy verdict has no dispatch snapshot. Capture its starting
      # point now, unless this attempt has already begun landing.
      if [[ -n "$landing" ]]; then
        last_action="$(git -C "$work" reflog show -1 --format=%gs HEAD)" || return 2
        if [[ -e "$landing" || -L "$landing" || "$last_action" == "${landing##*/}"* ]]; then
          detail="comparison unavailable"
        fi
      fi
      if [[ -z "${detail:-}" ]]; then
        log "stage ${stage}: no matching verifier tree record, skipping comparison"
        [[ -n "$landing" ]] || return 0
      fi
    fi
    if [[ -z "${detail:-}" ]]; then
      tmp="$(mktemp "$record.XXXXXX" 2>/dev/null)" || return 2
      trap 'rm -f "$tmp"' EXIT
      if ! { printf '%s\n' "$key" && verifier_tree_listing "$work"; } >"$tmp" 2>/dev/null ||
         ! mv "$tmp" "$record" 2>/dev/null; then
        log "$phase deferred: cannot write verifier tree record for ${stage}"
        return 2
      fi
      [[ "$phase" != dispatch ]] || return 0
      detail=""
    fi
  elif ! listing="$(verifier_tree_listing "$work" 2>/dev/null)" ||
       ! detail="$(awk -F '\t' '
         NR == FNR { if (FNR == 2) head = $0; if (FNR > 2) before[$2] = $1; next }
         FNR == 1 { if ($0 != head) print "HEAD"; next }
         { if (!($2 in before) || before[$2] != $1) print $2; delete before[$2] }
         END { for (path in before) print path }
       ' "$record" - <<<"$listing" 2>/dev/null)"; then
    detail="comparison unavailable"
    local recorded_head fresh_head
    recorded_head="$(sed -n '2p' "$record" 2>/dev/null)" || recorded_head=""
    fresh_head="${listing%%$'\n'*}"
    if [[ -n "$recorded_head" && -n "$fresh_head" && "$recorded_head" != "$fresh_head" ]]; then
      detail=$'HEAD\ncomparison unavailable'
    fi
  elif [[ -e "$landing" || -L "$landing" ]]; then
    if resumed="$(landing_step "$work" "$landing" resume "refs/heads/$(run_branch_for_stage "$stage")" \
        "refs/heads/$base" "$record" 3<<<"$listing")"; then
      printf '%s\n%s\n' "$landing" "$resumed"
      return 3
    fi
    detail="${detail:-comparison unavailable}"
  fi
  if [[ -z "$detail" ]]; then
    if [[ -n "$landing" ]]; then
      landing_step "$work" "$landing" begin "$record" || return 2
      printf '%s\n' "$landing"
    fi
    [[ "$phase" != consume ]] || return 3
    return 0
  fi
  tmp="$(mktemp)" || return 2
  trap 'rm -f "$tmp"' EXIT
  printf '%s\n' "$detail" >"$tmp" || return 2
  state_apply_json "$yaml" '
    (.stages[] | select(.id == $id)) |= (.status = "stalled" | .stall_marker = "verifier_changed_tree")
    | if .current_stage == $id then .current_stage = null else . end' --arg id "$stage" || return 2
  stage_record_failure "$repo" "$yaml" "$stage" || return 2
  if escalation_write "$repo" "$stage" verifier-changed-tree "Stage $stage: verifier changed the run tree" \
       "$tmp" >/dev/null; then
    log "stage ${stage} stalled: verifier_changed_tree"
  else
    log "stage ${stage} stalled: verifier_changed_tree (escalation write failed)"
  fi
  return 1
)

stacked_snapshot_worker() {
  local repo_root="$1" state_yaml="$2" head="$3" worker_status="$4"
  local ref="refs/autometta/stacked/$head" rows eligible old work_dir parent tree cut
  rows="$(state_json "$state_yaml")" || return 1
  old="$(jq -r --arg head "$head" '.stages[] | select(.id == $head) | .stack_snapshot // empty' <<<"$rows")"
  eligible="$(jq -r --arg head "$head" '
    (.stages | map(.id) | index($head)) as $i
    | if $i == null then false else
        .stages[$i] as $h | .stages[$i + 1] as $t
        | $h.dispatch != null and $h.reassessment == null
          and $t.status == "pending" and $t.dispatch == "stacked"
          and (($t.depends_on // []) | index($head)) != null
      end' <<<"$rows")"
  if [[ -n "$old" ]] || git -C "$repo_root" show-ref --verify --quiet "$ref"; then
    state_apply_json "$state_yaml" 'del((.stages[] | select(.id == $head)).stack_snapshot)' --arg head "$head" || return 1
    git -C "$repo_root" update-ref -d "$ref" || return 1
  fi
  [[ "$worker_status" == pass && "$eligible" == true ]] || return 0
  work_dir="$(worktree_path_for_stage "$repo_root" "$head")"
  if ! assert_run_worktree_state_link "$repo_root" "$head" ||
     ! parent="$(git -C "$work_dir" rev-parse --verify HEAD)" ||
     [[ "$parent" != "$(jq -r --arg head "$head" '.stages[] | select(.id == $head) | .dispatch_base_tip' <<<"$rows")" ]] ||
     ! tree="$(stacked_worktree_tree "$work_dir")" ||
     ! cut="$(git -C "$work_dir" commit-tree "$tree" -p "$parent" -m "Snapshot of ${head} at worker exit")" ||
     ! git -C "$repo_root" update-ref "$ref" "$cut" ""; then
    log "stacked snapshot for ${head} failed; dependant remains pending"
    return 0
  fi
  if ! state_apply_json "$state_yaml" '(.stages[] | select(.id == $head)).stack_snapshot = $cut' \
      --arg head "$head" --arg cut "$cut"; then
    git -C "$repo_root" update-ref -d "$ref" "$cut" || true
    log "stacked snapshot for ${head} could not be recorded; dependant remains pending"
  fi
}

stacked_try_dispatch_tail() {
  local repo_root="$1" state_yaml="$2" head="$3" manifest_path="$4"
  local tail rows snapshot base graph p95 cap spent card_path work_dir tree now reason=""
  rows="$(state_json "$state_yaml")" || return 1
  [[ -z "$(fix_loop_stage "$state_yaml")" ]] || return 1
  tail="$(pipeline_adjacent_pending_stage "$state_yaml" "$head")"
  [[ -n "$tail" ]] && jq -e --arg id "$tail" 'any(.stages[]; .id == $id and .dispatch == "stacked")' <<<"$rows" >/dev/null || return 1
  operator_hold_dispatch_gate "$repo_root" "$tail" || return 1
  snapshot="$(jq -r --arg id "$head" '.stages[] | select(.id == $id and .reassessment == null) | .stack_snapshot // empty' <<<"$rows")"
  base="$(jq -r --arg id "$head" '.stages[] | select(.id == $id) | .base_branch // empty' <<<"$rows")"
  if [[ -z "$snapshot" ]]; then
    reason="head has no snapshot from this worker attempt"
  elif [[ -z "$base" ]] || ! graph="$(dependency_graph_report "$repo_root" "$state_yaml" "$base")" ||
       ! jq -e --arg head "$head" --arg tail "$tail" 'any(.stages[]; .id == $tail and [.blocked_by[].id] == [$head])' <<<"$graph" >/dev/null; then
    reason="head is not the sole unlanded prerequisite"
  elif jq -e --arg head "$head" --arg tail "$tail" '
      .pipeline_pair != null
      or any(.stages[]; .id == $head and .lands_after != null)
      or any(.stages[]; .id == $tail and .stacked != null)' <<<"$rows" >/dev/null ||
       [[ -n "$(stacked_active_dependant "$state_yaml")" ]]; then
    reason="an existing overlap or prior stacked attempt requires ordinary dispatch"
  elif jq -e --arg tail "$tail" '
      .stacked_disabled.run_id as $disabled
      | $disabled != null and any(.stages[]; .id == $tail and .run_id == $disabled)' <<<"$rows" >/dev/null; then
    reason="stacked starts are disabled for this run"
  elif ! p95="$(pipeline_p95_tokens "$repo_root")" || [[ ! "$p95" =~ ^[0-9]+$ ]]; then
    reason="no repo p95 dispatch history"
  elif ! cap="$(budget_effective_token_cap "$repo_root")" ||
       ! spent="$(jq -r '.tokens_spent // 0' "$(budget_file "$repo_root")")" ||
       (( cap - spent < p95 * 2 )); then
    reason="budget headroom is below two p95 dispatches"
  elif ! quota_gate_role_dispatch "$repo_root" "$state_yaml" "$tail" worker; then
    reason="provider-window reserve held"
  fi
  if [[ -n "${reason:-}" ]]; then
    log "stacked start ${head} + ${tail} refused: ${reason}"
    return 1
  fi

  local exempt=false
  case "$QUOTA_GATE_RESOLVED_WINDOW" in overnight|drain-ignore-reserve) exempt=true ;; esac
  if ! budget_gate_dispatch "$repo_root" "worker dispatch for ${tail}"; then
    reason="budget gate refused"
  elif ! network_preflight_ok; then
    reason="network preflight failed (${NETWORK_PREFLIGHT_REASON})"
  elif ! validate_stage_id "$tail" || ! card_path="$(stage_card_for_id "$repo_root" "$tail" "$manifest_path")" || [[ -z "$card_path" ]]; then
    reason="dependant card missing or invalid"
  elif ! gui_battery_dispatch_gate "$repo_root" "$tail" "$card_path"; then
    return 1
  elif [[ ! "$snapshot" =~ ^[0-9a-f]{40}$ ]] ||
       [[ "$(git -C "$repo_root" rev-parse -q --verify "refs/autometta/stacked/${head}")" != "$snapshot" ]] ||
       ! tree="$(git -C "$repo_root" rev-parse --verify "${snapshot}^{tree}" 2>/dev/null)"; then
    reason="head snapshot is unavailable"
  elif ! worker_admission_routes_ok "$repo_root" "$tail" "$card_path"; then
    return 1
  elif ! work_dir="$(ensure_run_worktree "$repo_root" "$tail" "$base" "$card_path" stacked "$snapshot")"; then
    reason="dependant run worktree cut failed"
  fi
  if [[ -n "${reason:-}" ]]; then
    log "stacked start ${head} + ${tail} refused: ${reason}"
    return 1
  fi

  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if ! state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $tail)) |= (
      .status = "in_progress" | .started_at = $now | .base_branch = $base
      | .dispatch_base_tip = $cut | .reserve_exempt = $exempt
      | .stacked = {head:$head, cut_commit:$cut, cut_tree:$tree})' \
    --arg tail "$tail" --arg head "$head" --arg now "$now" --arg base "$base" \
    --arg cut "$snapshot" --arg tree "$tree" --argjson exempt "$exempt"; then
    teardown_run_worktree "$repo_root" "$tail"
    log "stacked start ${head} + ${tail} refused: could not record the cut"
    return 1
  fi
  local spawn_rc=0
  if [[ -f "$repo_root/state/worker-sessions/$tail.json" ]]; then
    log "stage $tail starts afresh: stacked start cannot resume"
  fi
  spawn_worker_for_stage "$card_path" "$repo_root" "$work_dir" || spawn_rc=$?
  if (( spawn_rc != 0 )); then
    halt_dispatch_configuration_fault "$repo_root" "$tail" worker
    log "stacked dependant ${tail} worker dispatch failed (exit ${spawn_rc})"
  else
    budget_dispatch_started "$repo_root" "$tail" worker
  fi
  state_apply_json "$state_yaml" '.current_stage = $head' --arg head "$head" || return 1
  (( spawn_rc == 0 )) || return 1
  log "stacked start ${head} + ${tail}: worker dispatched on ${snapshot}"
}

stacked_after_head_resolution() {
  local state_yaml="$1" head="$2" tail now
  tail="$(stacked_active_dependant "$state_yaml" "$head")" || return 1
  [[ -n "$tail" ]] || return 0
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  state_apply_json "$state_yaml" '
    ([.stages[] | select(.id == $head)][0]) as $h
    | ([.stages[] | select(.id == $tail)][0]) as $t
    | if $h.fix_loop.state == "open" then . else
      .current_stage = (if $h.status == "in_progress" then $head else $tail end)
    | if $h.status != "in_progress" and $h.status != "completed" and $t.run_id != null and
         ([.stacked_disabled.run_id, .stacked_disabled.stage, .stacked_disabled.reason]
          != [$t.run_id, $tail, "head-failed"]) then
        .stacked_disabled = {run_id:$t.run_id, stage:$tail, reason:"head-failed", at:$now}
      else . end end' --arg head "$head" --arg tail "$tail" --arg now "$now"
}

stacked_stall() {
  local repo_root="$1" state_yaml="$2" tail="$3" marker="$4" result="$5" now
  if [[ "$result" == rebase-stalled ]]; then
    preserve_failed_work "$repo_root" "$state_yaml" "$tail" "" "$marker" stalled || true
  fi
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $tail)) |= (
      .status = "stalled" | .stall_marker = $marker | .stacked.result = $result | del(.integration))
    | .current_stage = null
    | ([.stages[] | select(.id == $tail)][0].run_id) as $run
    | if $result == "rebase-stalled" and $run != null then
        .stacked_disabled = {run_id:$run, stage:$tail, reason:$result, at:$now}
      else . end' --arg tail "$tail" --arg marker "$marker" --arg result "$result" --arg now "$now" || return 1
  log "stage ${tail} stalled: ${marker}"
}

stacked_hold_after_head_failure() {
  local repo_root="$1" state_yaml="$2" tail="$3" cut="$4" work_dir head dirt
  work_dir="$(worktree_path_for_stage "$repo_root" "$tail")"
  if ! preserve_failed_work "$repo_root" "$state_yaml" "$tail" "" "head did not pass" "stacked hold" ||
     ! head="$(git -C "$work_dir" rev-parse --verify HEAD)" ||
     ! dirt="$(git -C "$work_dir" status --porcelain -- . ':(exclude)state')" || [[ -n "$dirt" ]]; then
    stacked_stall "$repo_root" "$state_yaml" "$tail" stacked-hold-preserve-failed head-failed
    return
  fi
  rm -f "$repo_root/state/envelopes/$tail.json" "$repo_root/state/handoffs/$tail.json" \
        "$repo_root/state/verifiers/$tail.json" "$repo_root/state/logs/$tail-worker.log" \
        "$repo_root/state/logs/$tail-verifier.log" || return 1
  state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $tail)) |= (
      .status = "pending" | .stacked.result = "head-failed" | .started_at = null
      | .worker_pid = null | .worker_dispatch_id = null | .worker_envelope = null
      | .verifier_pid = null | .verifier_attempts = 0 | .verifier_started_at = null
      | .verifier_completed_at = null | .verifier_completed_receipt = null | .verifier_artefact = null
      | del(.integration, .stall_marker)) | .current_stage = null' --arg tail "$tail" || return 1
  # An empty attempt has no ref to make the synthetic run tip reaper-safe.
  if [[ "$head" == "$cut" ]]; then
    teardown_run_worktree "$repo_root" "$tail"
  fi
  log "stage ${tail} held after its stacked head did not pass"
}

# Apply only the base's disjoint changes to the checkout. Keep the dependant's
# additions in the index so a new ignore rule on L cannot hide them at landing.
stacked_replay_transition() (
  local work_dir="$1" cut="$2" base="$3" tree="$4" state_yaml="$5" tail="$6" result="$7"
  local scratch patch paths additions original
  original="$(git -C "$work_dir" rev-parse --verify HEAD)" || return 1
  scratch="$(mktemp -d)" || return 1
  trap 'rm -rf "$scratch"' EXIT
  patch="$scratch/base.patch"
  paths="$scratch/base.paths"
  additions="$scratch/worker-additions"
  git -C "$work_dir" diff --binary --full-index --no-renames --no-ext-diff --no-textconv \
    "$cut" "$base" -- . ':(exclude)state' >"$patch" || return 1
  git -C "$work_dir" diff --no-renames --name-only --diff-filter=A -z \
    "$cut" "$tree" -- . ':(exclude)state' >"$additions" || return 1
  if [[ -s "$patch" ]]; then
    git -C "$work_dir" diff --no-renames --name-only -z "$cut" "$base" -- . ':(exclude)state' >"$paths" || return 1
    git -C "$work_dir" apply --check --whitespace=nowarn "$patch" || return 1
  fi
  if { [[ ! -s "$patch" ]] || git -C "$work_dir" apply --whitespace=nowarn "$patch"; } &&
     git -C "$work_dir" reset --mixed --quiet "$base" &&
     { [[ ! -s "$additions" ]] || git -C "$work_dir" --literal-pathspecs add -f \
       --pathspec-from-file="$additions" --pathspec-file-nul; } &&
     state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $tail)) |= (
      .dispatch_base_tip = $base | .stacked.rebased_onto = $base | .stacked.result = $result
      | .verifier_pid = null | .verifier_attempts = 0 | .verifier_started_at = null
      | .verifier_completed_at = null | .verifier_completed_receipt = null | .verifier_artefact = null)' \
    --arg tail "$tail" --arg base "$base" --arg result "$result"; then
    return 0
  fi
  if [[ -s "$patch" ]]; then
    # A path-type collision can leave a partially applied patch. The base
    # index also makes files introduced by that patch eligible for removal.
    if ! GIT_INDEX_FILE="$scratch/base.index" git -C "$work_dir" read-tree "$base" ||
       ! GIT_INDEX_FILE="$scratch/base.index" git -C "$work_dir" --literal-pathspecs restore \
         --source="$tree" --worktree --pathspec-from-file="$paths" --pathspec-file-nul; then
      log "stacked replay could not restore affected paths in ${work_dir}"
    fi
  fi
  if [[ "$(git -C "$work_dir" rev-parse --verify HEAD)" != "$original" ]]; then
    git -C "$work_dir" reset --mixed --quiet "$original" ||
      log "stacked replay could not restore HEAD to ${original} in ${work_dir}"
  fi
  return 1
)

stacked_replay() {
  local repo_root="$1" state_yaml="$2" tail="$3" row="$4" head_row="$5"
  local cut cut_tree base landed verified work_dir tree head_paths own_paths overlap changed result
  cut="$(jq -r '.stacked.cut_commit' <<<"$row")"
  cut_tree="$(jq -r '.stacked.cut_tree' <<<"$row")"
  base="$(jq -r '.base_branch // empty' <<<"$row")"
  landed="$(jq -r '.integration.rebased_tip // .commit // .integration.head // empty' <<<"$head_row")"
  verified="$(jq -r '.integration.head // empty' <<<"$head_row")"
  work_dir="$(worktree_path_for_stage "$repo_root" "$tail")"
  local -a compare=( . )
  if git -C "$repo_root" cat-file -e "${verified}:memory/facts.jsonl" 2>/dev/null; then
    compare+=( ':(exclude)memory/facts.jsonl' )
  fi
  if [[ -z "$base" || -z "$landed" || -z "$verified" ]] ||
     ! base="$(git -C "$repo_root" rev-parse --verify "refs/heads/${base}^{commit}" 2>/dev/null)" ||
     [[ "$(git -C "$repo_root" rev-parse --verify "${cut}^{tree}" 2>/dev/null)" != "$cut_tree" ]] ||
     ! git -C "$repo_root" merge-base --is-ancestor "$landed" "$base" 2>/dev/null ||
     ! assert_run_worktree_state_link "$repo_root" "$tail" ||
     [[ "$(git -C "$work_dir" symbolic-ref --quiet --short HEAD)" != "$(run_branch_for_stage "$tail")" ]] ||
     ! tree="$(stacked_worktree_tree "$work_dir")" ||
     ! head_paths="$(pipeline_changed_paths "$repo_root" "$cut" "$base")" ||
     ! own_paths="$(git -C "$repo_root" diff --no-renames --name-only "$cut_tree" "$tree")" ||
     ! changed="$(git -C "$repo_root" diff --no-renames --name-only "$cut_tree" "${verified}^{tree}" -- "${compare[@]}")"; then
    stacked_stall "$repo_root" "$state_yaml" "$tail" stacked-rebase-input-missing rebase-stalled
    return
  fi
  overlap="$(file_path_overlap "$head_paths" "$own_paths")"
  if [[ -n "$overlap" ]]; then
    stacked_stall "$repo_root" "$state_yaml" "$tail" "stacked-rebase-overlap:${overlap}" rebase-stalled
    return
  fi
  result=landed-as-cut
  [[ -z "$changed" ]] || result=rebased
  # A verdict placed here before replay cannot belong to the replayed tree.
  if ! rm -f "$repo_root/state/verifiers/$tail.json" ||
     ! stacked_replay_transition "$work_dir" "$cut" "$base" "$tree" "$state_yaml" "$tail" "$result"; then
    stacked_stall "$repo_root" "$state_yaml" "$tail" stacked-rebase-conflict rebase-stalled
    return
  fi

  log "stage ${tail} replayed onto ${base} (${result})"
}

stacked_prepare_returned_worker() {
  local repo_root="$1" state_yaml="$2" tail="$3" tail_row head_row status cut
  tail_row="$(state_json "$state_yaml" | jq -c --arg id "$tail" 'first(.stages[] | select(.id == $id))')" || return 1
  head_row="$(state_json "$state_yaml" | jq -c --argjson tail "$tail_row" \
    'first(.stages[] | select(.id == $tail.stacked.head)) // {}')" || return 1
  status="$(jq -r '.status // empty' <<<"$head_row")"
  cut="$(jq -r '.stacked.cut_commit' <<<"$tail_row")"
  if ! git -C "$repo_root" cat-file -e "${cut}^{commit}" 2>/dev/null; then
    stacked_stall "$repo_root" "$state_yaml" "$tail" stacked-rebase-input-missing rebase-stalled
  elif [[ "$status" == completed ]]; then
    if [[ "$(jq -r '.integration.state // empty' <<<"$head_row")" == merged ]]; then
      stacked_replay "$repo_root" "$state_yaml" "$tail" "$tail_row" "$head_row"
    else
      log "verifier dispatch: ${tail} is still on its stacked snapshot, waiting for its head to land"
    fi
  elif [[ "$status" == in_progress ]]; then
    log "verifier dispatch: ${tail} is still on its stacked snapshot, waiting for its head's verdict"
  else
    stacked_hold_after_head_failure "$repo_root" "$state_yaml" "$tail" "$cut"
  fi
}

pipeline_prepare_tail_rebase() {
  local repo_root="$1" state_yaml="$2" tail_stage="$3"
  local pair_tail required worker_pid head_stage old_base base_branch head_row head_commit work_dir
  pair_tail="$(state_json "$state_yaml" | jq -r '.pipeline_pair.tail // empty')"
  [[ "$pair_tail" == "$tail_stage" ]] || return 0
  # The rebase is decided from the head's live integration record, not from
  # the pair phase: a head that ended awaiting may since have landed through
  # merge-awaiting. A verification already running or awaiting consumption is
  # left alone; a verifier that died without a verdict is re-dispatched only
  # after the rebase, so it sees the landed head.
  local tail_verifier_pid tail_artefact
  required="$(state_json "$state_yaml" | jq -r --arg tail "$tail_stage" '
    .pipeline_pair as $p
    | ([.stages[] | select(.id == $p.head)][0] // {}) as $h
    | ([.stages[] | select(.id == $tail)][0] // {}) as $t
    | if ($p.rebase_required // false) then true
      elif ($p.phase // "") == "tail-rebased" then false
      else (($t.lands_after // "") == $p.head and $h.status == "completed"
            and ($h.integration.state // "") == "merged")
      end')"
  [[ "$required" == "true" ]] || return 0
  tail_verifier_pid="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].verifier_pid // empty')"
  tail_artefact="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].verifier_artefact // empty')"
  if [[ -n "$tail_verifier_pid" ]] && kill -0 "$tail_verifier_pid" 2>/dev/null; then
    return 0
  fi
  if [[ -n "$tail_artefact" && -f "$repo_root/$tail_artefact" ]]; then
    return 0
  fi

  worker_pid="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].worker_pid // empty')"
  if [[ -n "$worker_pid" ]] && kill -0 "$worker_pid" 2>/dev/null; then
    return 2
  fi

  head_stage="$(state_json "$state_yaml" | jq -r '.pipeline_pair.head')"
  old_base="$(state_json "$state_yaml" | jq -r '.pipeline_pair.base_tip // empty')"
  base_branch="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].base_branch // empty')"
  head_row="$(state_json "$state_yaml" | jq -c --arg id "$head_stage" \
    '[.stages[] | select(.id == $id)][0]')"
  head_commit="$(jq -r '.commit // empty' <<<"$head_row")"
  work_dir="$(worktree_path_for_stage "$repo_root" "$tail_stage")"
  if [[ -z "$old_base" || -z "$base_branch" || -z "$head_commit" || ! -d "$work_dir" ]]; then
    pipeline_escalate_tail "$repo_root" "$state_yaml" "$tail_stage" "pipeline-rebase-input-missing"
    return 1
  fi

  # A linked tail is compared with its head's landed diff. A rebased head
  # contributes only its own changes, measured from the shared base at the
  # next link. A head that lacks its dispatch base or landed run tip holds the
  # tail with the missing evidence named; it never falls back to the pair's base,
  # which differs from the head's own base when a claims-only pair formed after
  # the base moved. Only a pair with no link, formed before links existed,
  # compares the pair's base with the verified tip, excluding other work
  # picked up by a rebase. An uncomputable comparison holds the tail too.
  local head_from="$old_base" head_to link missing=""
  local head_paths tail_tracked tail_untracked tail_paths overlap
  link="$(pipeline_order_link "$state_yaml" "$tail_stage" || true)"
  if [[ -n "$link" && "$(jq -r '.head' <<<"$link")" == "$head_stage" ]]; then
    head_from="$(jq -r '.diff_from' <<<"$link")"
    head_to="$(jq -r '.diff_to' <<<"$link")"
    if [[ -z "$head_from" ]]; then
      missing="head ${head_stage} records no dispatch_base_tip"
    elif [[ -z "$head_to" ]]; then
      missing="head ${head_stage} records no landed run tip (integration.head)"
    elif ! head_paths="$(pipeline_head_changed_paths "$repo_root" "$link")"; then
      missing="the landed diff of head ${head_stage} cannot be computed: ${head_paths}"
    fi
  else
    head_to="$(jq -r '.integration.head // .commit // empty' <<<"$head_row")"
    if ! head_paths="$(pipeline_changed_paths "$repo_root" "$head_from" "$head_to")"; then
      missing="the landed diff of head ${head_stage} cannot be computed: ${head_paths}"
    fi
  fi
  if [[ -n "$missing" ]]; then
    log "pipeline pair ${head_stage} + ${tail_stage}: ${missing}; tail held"
    pipeline_escalate_tail "$repo_root" "$state_yaml" "$tail_stage" "pipeline-rebase-input-missing:${missing}"
    return 1
  fi
  if ! tail_tracked="$(git -C "$work_dir" diff --no-renames --name-only "$old_base" -- \
         . ':(exclude)state' 2>/dev/null)" \
     || ! tail_untracked="$(git -C "$work_dir" ls-files --others --exclude-standard -- \
         . ':(exclude)state' 2>/dev/null)"; then
    log "pipeline pair ${head_stage} + ${tail_stage}: the tail's own diff cannot be computed; tail held"
    pipeline_escalate_tail "$repo_root" "$state_yaml" "$tail_stage" "pipeline-rebase-input-missing"
    return 1
  fi
  tail_paths="$(printf '%s\n%s\n' "$tail_tracked" "$tail_untracked")"
  overlap="$(file_path_overlap "$head_paths" "$tail_paths")"
  if [[ -n "$overlap" ]]; then
    pipeline_escalate_tail "$repo_root" "$state_yaml" "$tail_stage" \
      "pipeline-actual-diff-overlap:${overlap}" "claim-collision"
    return 1
  fi

  local tail_head saved_sha="" rebase_rc=0
  tail_head="$(git -C "$work_dir" rev-parse -q --verify HEAD 2>/dev/null)" || rebase_rc=1
  if (( rebase_rc == 0 )); then
    stage_run_worktree_changes "$work_dir" || rebase_rc=$?
  fi
  if (( rebase_rc == 0 )); then
    saved_sha="$(git -C "$work_dir" stash create "autometta pipeline ${tail_stage}" 2>/dev/null)" \
      || rebase_rc=$?
  fi
  if (( rebase_rc != 0 )); then
    pipeline_escalate_tail "$repo_root" "$state_yaml" "$tail_stage" \
      "pipeline-rebase-conflict" "tail-rebase-failed"
    return 1
  fi

  if [[ -n "$saved_sha" ]]; then
    git -C "$work_dir" reset --hard HEAD >/dev/null 2>&1 || rebase_rc=$?
  fi
  if (( rebase_rc == 0 )); then
    git -c maintenance.auto=false -C "$work_dir" rebase "$base_branch" >/dev/null 2>&1 || rebase_rc=$?
  fi
  if (( rebase_rc == 0 )) && [[ -n "$saved_sha" ]]; then
    git -C "$work_dir" stash apply --index "$saved_sha" >/dev/null 2>&1 || rebase_rc=$?
  fi
  if (( rebase_rc != 0 )); then
    git -c maintenance.auto=false -C "$work_dir" rebase --abort >/dev/null 2>&1 || true
    git -C "$work_dir" reset --hard "$tail_head" >/dev/null 2>&1 || true
    if [[ -n "$saved_sha" ]]; then
      git -C "$work_dir" stash apply --index "$saved_sha" >/dev/null 2>&1 || true
    fi
    pipeline_escalate_tail "$repo_root" "$state_yaml" "$tail_stage" \
      "pipeline-rebase-conflict" "tail-rebase-failed"
    return 1
  fi

  state_apply_json "$state_yaml" '
    .pipeline_pair.phase = "tail-rebased"
    | .pipeline_pair.rebase_required = false
    | (.stages[] | select(.id == $tail)).pair_rebased_onto = $head' \
    --arg tail "$tail_stage" --arg head "$head_commit"
  log "pipeline pair ${head_stage} + ${tail_stage}: actual diffs are file-disjoint; rebased tail worktree onto ${base_branch}"
  pipeline_drop_link_after_rebase "$repo_root" "$state_yaml" "$tail_stage" \
    "$(git -C "$work_dir" rev-parse -q --verify HEAD 2>/dev/null || true)"
  return 0
}

pipeline_after_tail_resolution() {
  local state_yaml="$1" tail_stage="$2"
  local pair_tail tail_status
  pair_tail="$(state_json "$state_yaml" | jq -r '.pipeline_pair.tail // empty')"
  [[ "$pair_tail" == "$tail_stage" ]] || return 0
  tail_status="$(state_json "$state_yaml" | jq -r --arg id "$tail_stage" \
    '[.stages[] | select(.id == $id)][0].status // empty')"
  if [[ "$tail_status" != "completed" ]]; then
    log "pipeline pair tail ${tail_stage} failed; current pair dropped to serial"
  fi
  state_apply_json "$state_yaml" 'del(.pipeline_pair)'
}

pipeline_after_member_failure() {
  local state_yaml="$1" stage_id="$2"
  [[ "$(fix_loop_stage "$state_yaml")" != "$stage_id" ]] || return 0
  local pair_head pair_tail
  pipeline_release_tails "$state_yaml" "$stage_id"
  stacked_after_head_resolution "$state_yaml" "$stage_id"
  pair_head="$(state_json "$state_yaml" | jq -r '.pipeline_pair.head // empty')"
  pair_tail="$(state_json "$state_yaml" | jq -r '.pipeline_pair.tail // empty')"
  if [[ "$pair_head" == "$stage_id" ]]; then
    pipeline_after_head_resolution "$state_yaml" "$stage_id"
  elif [[ "$pair_tail" == "$stage_id" ]]; then
    pipeline_after_tail_resolution "$state_yaml" "$stage_id"
  fi
}

verifier_completion_ready() {
  local artefact_abs="$1" verifier_pid="${2:-}"
  [[ -f "$artefact_abs" ]] || return 1
  if [[ -n "$verifier_pid" ]] && kill -0 "$verifier_pid" 2>/dev/null; then
    return 1
  fi
  return 0
}

# The loop's own snapshot ref. A branch rather than a private ref namespace
# because the tick loop owns its snapshots. Loop-owned: never
# checked out, never pushed, and no operator ever commits on it.
state_snapshot_ref="refs/heads/autometta/state"

# commit_state_branch: snapshot the loop's state files onto
# autometta/state without touching repo_root's HEAD, index or working
# tree.
#
# Why plumbing rather than a checkout. The previous implementation ran
# `git checkout -B phat-controller/state` in repo_root, committed, and
# restored the operator's branch from an EXIT trap. The window is short, but
# repo_root is the tree the operator is expected to work in and the fleet job
# opens the window roughly 288 times a day per subscriber. On 2026-08-23 an
# orchestrator commit authored against dev landed on phat-controller/state
# inside that window (2d4dc08). It was invisible to `git push origin dev`,
# and the next tick's `checkout -B` would have reset the ref past it and made
# it unreachable; it survived only because it was noticed within minutes and
# cherry-picked back as 1efd82a.
#
# A throwaway index plus write-tree / commit-tree / update-ref has no window
# at all: no checkout, no HEAD move, no write to repo_root's index (the lock
# taken is $GIT_INDEX_FILE.lock, not .git/index.lock), and no change to any
# file in the working tree. A concurrent operator commit has nothing to race
# with. A dedicated worktree for the ref would also have kept HEAD still, but
# it is a fixture to create, maintain and reap, and the files being snapshot
# live in repo_root/state, so it would have to copy them across on every
# tick. Plumbing needs neither.
#
# What is captured: state/state.yaml, state/budget.json and, when a verifier
# FAIL has spooled one, state/facts-pending.jsonl, plus whatever of
# state/verifiers, state/envelopes and state/handoffs the repo does not
# ignore. What is not:
# state/logs, state/cost-log.jsonl, state/active-agents, state/recent-agents
# and state/heartbeat.json, all of which are either large, high-churn or
# machine-local liveness.
#
# state.yaml and budget.json are gitignored in every subscriber, so they are
# staged with `git add -f`. That is deliberate and it is the only way this
# ref can hold what its name promises: before this change the plain
# `git add state/state.yaml` was a documented no-op (docs/lessons.md gotcha
# 10), so the ref only ever held the repo tree it had been reset to and not
# one line of state. Forcing them here does not make them tracked on any
# working branch -- .gitignore still governs every operator commit, and
# whether state.yaml should be tracked is a separate decision this did not
# take. The commit body names exactly what landed, so the snapshot never
# claims more than it holds.
#
# Durable means recoverable from the local object store. The loop never
# pushes this ref, and nothing else should either.
# Normalise the two odometer fields out of a state.yaml/budget.json pair so
# their tree hash reflects only what the tick actually decided. state.yaml's
# tick_count and last_tick_at, and budget.json's idle_ticks_used (an
# "odometer, not a cap" per budget.sh), all bump on every fire including
# idle ones. Args: a directory holding state/state.yaml and/or
# state/budget.json (may be a scratch dir populated from a git blob, not
# repo_root itself). Writes two blob shas into the index at $GIT_INDEX_FILE
# under the real state/ paths, replacing whatever is already staged there.
state_branch_stage_normalized() {
  local source_dir="$1"
  if [[ -f "$source_dir/state/state.yaml" ]]; then
    local state_blob
    if state_blob="$(yq -P 'del(.tick_count, .last_tick_at)' "$source_dir/state/state.yaml" \
         | git hash-object -w --stdin 2>/dev/null)" && [[ -n "$state_blob" ]]; then
      git update-index --add --cacheinfo 100644,"$state_blob",state/state.yaml >/dev/null 2>&1
    fi
  fi
  if [[ -f "$source_dir/state/budget.json" ]]; then
    local budget_blob
    if budget_blob="$(jq 'del(.idle_ticks_used)' "$source_dir/state/budget.json" \
         | git hash-object -w --stdin 2>/dev/null)" && [[ -n "$budget_blob" ]]; then
      git update-index --add --cacheinfo 100644,"$budget_blob",state/budget.json >/dev/null 2>&1
    fi
  fi
}

# push_awaiting_run_branch <repo_root> <run_branch>: the only push the tick
# makes. The estate's push policy lives in git-push-check, so the run branch
# goes to origin only on its PUSH verdict; anything else, or a missing
# helper, holds the push for a human. Prints `pushed`, or `held: <reason>`
# and returns non-zero.
push_awaiting_run_branch() {
  local repo_root="$1" run_branch="$2" verdict
  if ! command -v git-push-check >/dev/null 2>&1; then
    printf 'held: git-push-check is not on PATH\n'
    return 1
  fi
  verdict="$(cd "$repo_root" && git-push-check origin "$run_branch" 2>&1 | tail -n1 || true)"
  if [[ "${verdict%%$'\t'*}" != PUSH ]]; then
    printf 'held: git-push-check said %s\n' "${verdict:-nothing}"
    return 1
  fi
  if ! (cd "$repo_root" && git push origin "$run_branch" >/dev/null 2>&1); then
    printf 'held: verdict PUSH but git push origin %s failed\n' "$run_branch"
    return 1
  fi
  printf 'pushed\n'
}

state_branch_capture() {
  local p
  for p in state/state.yaml state/budget.json state/facts-pending.jsonl; do
    if [[ -f "$p" ]] && git add -f -- "$p" >/dev/null 2>&1; then
      captured+=( "$p" )
    fi
  done
  for p in state/verifiers state/envelopes state/handoffs; do
    if [[ -e "$p" ]] && git add -- "$p" >/dev/null 2>&1; then
      captured+=( "$p" )
    fi
  done
}

commit_state_branch() {
  local repo_root="$1"
  if ! (
    cd "$repo_root" || exit 1
    local object_dir scratch tree parent
    object_dir="$(git rev-parse --path-format=absolute --git-path objects)" || exit 1
    scratch="$(mktemp -d)" || exit 1
    trap 'rm -rf -- "$scratch"' EXIT
    export GIT_INDEX_FILE="$scratch/index"
    local -a captured=()
    parent="$(git rev-parse -q --verify "${state_snapshot_ref}^{commit}" 2>/dev/null || true)"
    if [[ -n "$parent" ]]; then
      # The comparison can read the real store, including in a linked
      # worktree, while all new blobs and trees go to the scratch store.
      local comparison
      comparison="$(
        mkdir -p "$scratch/objects/info" "$scratch/parent/state" || exit 1
        printf '%s\n' "$object_dir" > "$scratch/objects/info/alternates" || exit 1
        export GIT_OBJECT_DIRECTORY="$scratch/objects"
        export GIT_INDEX_FILE="$scratch/compare-index"
        state_branch_capture
        local current_tree parent_tree
        current_tree="$(git write-tree)" || exit 1
        parent_tree="$(git rev-parse --verify "${parent}^{tree}")" || exit 1
        if [[ "$current_tree" == "$parent_tree" ]]; then
          printf 'unchanged\n'
          exit 0
        fi

        # Strip only the odometer fields from both trees. Every other
        # captured path still participates in the comparison.
        state_branch_stage_normalized "."
        current_tree="$(git write-tree)" || exit 1
        export GIT_INDEX_FILE="$scratch/parent-index"
        git read-tree "$parent_tree" || exit 1
        git show "${parent}:state/state.yaml" > "$scratch/parent/state/state.yaml" 2>/dev/null || true
        git show "${parent}:state/budget.json" > "$scratch/parent/state/budget.json" 2>/dev/null || true
        state_branch_stage_normalized "$scratch/parent"
        parent_tree="$(git write-tree)" || exit 1
        if [[ "$current_tree" == "$parent_tree" ]]; then
          printf 'unchanged\n'
        fi
      )" || exit 1
      if [[ "$comparison" == unchanged ]]; then
        exit 0
      fi
    fi

    state_branch_capture
    tree="$(git write-tree)" || exit 1
    # IFS is newline/tab in this script, so join the list in a subshell
    # rather than letting ${captured[*]} fold it onto separate lines.
    local body
    body="captured: $(IFS=' '; printf '%s' "${captured[*]:-nothing}")"
    local -a commit_argv=( commit-tree "$tree" )
    [[ -n "$parent" ]] && commit_argv+=( -p "$parent" )
    commit_argv+=( -m "autometta: tick state update" -m "$body" )
    # The loop writes the snapshot, not a model, so it is authored as the
    # loop. agent-whoami would name whichever family's config it falls
    # through to (whoever launched the cron), a wrong but plausible author.
    # The committer stays whatever git is configured with.
    export GIT_AUTHOR_NAME="Phat Controller" GIT_AUTHOR_EMAIL="phat-controller@local"
    local commit
    commit="$(git "${commit_argv[@]}")"
    [[ -n "$commit" ]] || exit 1
    # Compare-and-swap on the old tip: two ticks racing on the same repo
    # cannot lose one another's snapshot silently.
    git update-ref "$state_snapshot_ref" "$commit" "${parent:-}"
  ); then
    log "commit_state_branch: state snapshot failed for ${repo_root} (non-fatal)"
  fi
  return 0
}

# --- Worktree-per-run dispatch --------------------------------------------
#
# Backport of the emergence-viewer stage-44 pilot (memory/adopters/
# emergence-viewer/feedback-worktree-dispatch-thinned-preflight.md). Each
# stage dispatches into an ephemeral sibling worktree cut from the base
# branch; the shared checkout at repo_root is never touched by a worker or
# verifier.

# resolve_base_branch: the manifest's 'base_branch' field if present, else
# the repo's current branch at tick time. Manifest lookup mirrors
# manifest_patterns' fallback-to-repo-local-file behaviour.
resolve_base_branch() {
  local repo_root="$1"
  local manifest_path="${2:-}"
  local base=""
  if [[ -n "$manifest_path" && -f "$manifest_path" ]] && command -v yq >/dev/null 2>&1; then
    base="$(yq -r '.base_branch // ""' "$manifest_path" 2>/dev/null || true)"
  fi
  if [[ -z "$base" && -f "$repo_root/.autometta.local.yaml" ]] && command -v yq >/dev/null 2>&1; then
    base="$(yq -r '.base_branch // ""' "$repo_root/.autometta.local.yaml" 2>/dev/null || true)"
  fi
  if [[ -z "$base" ]]; then
    base="$(cd "$repo_root" && git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  fi
  printf '%s\n' "$base"
}

run_branch_for_stage() {
  printf 'autometta/%s\n' "$1"
}

# Sibling path, not a subdirectory, so '../sibling-repo'-style card inputs
# still resolve exactly as they do from the main checkout.
worktree_path_for_stage() {
  local repo_root="$1" stage_id="$2"
  printf '%s/%s-run-%s\n' "$(dirname "$repo_root")" "$(basename "$repo_root")" "$stage_id"
}

# Relative completion paths are part of the prompt contract. Prove the link
# that gives them their shared meaning exists and resolves to repo_root/state;
# a real directory at the same path is specifically not equivalent.
assert_run_worktree_state_link() {
  local repo_root="$1" stage_id="$2"
  local work_dir state_link expected_state actual_state
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  state_link="$work_dir/state"

  if [[ ! -L "$state_link" ]]; then
    log "dispatch fault for ${stage_id}: run worktree state symlink is missing or has been replaced at ${state_link}"
    return 1
  fi
  if ! expected_state="$(cd "$repo_root/state" 2>/dev/null && pwd -P)"; then
    log "dispatch fault for ${stage_id}: subscriber state directory cannot be resolved at ${repo_root}/state"
    return 1
  fi
  if ! actual_state="$(cd "$state_link" 2>/dev/null && pwd -P)"; then
    log "dispatch fault for ${stage_id}: run worktree state symlink is broken at ${state_link}"
    return 1
  fi
  if [[ "$actual_state" != "$expected_state" ]]; then
    log "dispatch fault for ${stage_id}: run worktree state symlink resolves to ${actual_state}, expected ${expected_state}"
    return 1
  fi
}

# remove_run_worktree: the single implementation of "get rid of this stage's
# run worktree and run branch", which is requeue-stage.sh's. It is called
# rather than copied so a reset, a teardown after an ff-merge, a re-cut of a
# stale worktree and the reaper cannot drift apart; --worktree-only is the
# entry point that does the removal and nothing else to the stage.
remove_run_worktree() {
  local repo_root="$1" stage_id="$2"
  "$script_dir/requeue-stage.sh" --worktree-only "$repo_root" "$stage_id" >/dev/null 2>&1 || true
}

# worktree_dir_for_branch: the checkout that currently holds a branch, or
# empty if no worktree has it checked out. Used to move a branch without
# ever running `git checkout` in repo_root.
worktree_dir_for_branch() {
  local repo_root="$1" branch="$2"
  local line dir=""
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) dir="${line#worktree }" ;;
      "branch refs/heads/$branch")
        printf '%s\n' "$dir"
        return 0
        ;;
    esac
  done < <(cd "$repo_root" && git worktree list --porcelain 2>/dev/null || true)
  return 0
}

# run_worktree_holds_unpinned_work: return 0, after logging why, when
# removing this stage's run worktree and run branch would lose work. Removal
# is `git worktree remove --force`, `rm -rf` and `git branch -D`, so a stage
# rewound with its tree still dirty would lose the whole attempt at
# re-dispatch, as promo-flow stage 35 did on 2026-10-22. Uncommitted work is pinned on a wip
# ref first; anything that cannot be pinned keeps the worktree standing.
# Log output goes to stderr: the caller's stdout carries only the path.
run_worktree_holds_unpinned_work() {
  local repo_root="$1" stage_id="$2" base_branch="$3"
  local run_branch work_dir status unpinned
  run_branch="$(run_branch_for_stage "$stage_id")"
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  if [[ -d "$work_dir" ]]; then
    if [[ -e "$work_dir/state" && ! -L "$work_dir/state" ]]; then
      log "ensure_run_worktree: ${work_dir}/state is a real directory, not the shared state link; left standing for ${stage_id}"
      return 0
    fi
    if ! status="$(git -C "$work_dir" status --porcelain -- . ':(exclude)state' 2>/dev/null)"; then
      log "ensure_run_worktree: cannot read git status in ${work_dir}; left standing for ${stage_id}"
      return 0
    fi
    if [[ -n "$status" ]] \
       && ! preserve_failed_work "$repo_root" "$repo_root/state/state.yaml" "$stage_id" "" \
              "unpreserved work found at re-dispatch" "re-dispatch" >&2; then
      log "ensure_run_worktree: uncommitted work in ${work_dir} could not be pinned; left standing for ${stage_id}"
      return 0
    fi
  fi
  if git -C "$repo_root" rev-parse --verify --quiet "refs/heads/${run_branch}" >/dev/null 2>&1; then
    local -a keep=()
    local ref
    while IFS= read -r ref; do
      [[ -n "$ref" ]] && keep+=("^$ref")
    done < <(git -C "$repo_root" for-each-ref --format='%(refname)' "refs/heads/wip/${stage_id}-attempt-*" 2>/dev/null)
    if ! unpinned="$(git -C "$repo_root" rev-list --count "refs/heads/${run_branch}" \
                       "^${base_branch}" ${keep[@]+"${keep[@]}"} 2>/dev/null)"; then
      log "ensure_run_worktree: cannot tell whether ${run_branch} holds commits outside ${base_branch}; left standing for ${stage_id}"
      return 0
    fi
    if [[ "$unpinned" != 0 ]]; then
      log "ensure_run_worktree: ${run_branch} holds ${unpinned} commit(s) reachable from neither ${base_branch} nor a wip/${stage_id}-attempt-* ref; left standing for ${stage_id}"
      return 0
    fi
  fi
  return 1
}

skip_tracked_run_state() {
  local work_dir="$1" tracked_state
  tracked_state="$(git -C "$work_dir" ls-files -- state)" || return 1
  if [[ -n "$tracked_state" ]]; then
    git -C "$work_dir" ls-files -z -- state | xargs -0 git -C "$work_dir" update-index --skip-worktree
  fi
}

# ensure_run_worktree: remove any worktree/branch left standing by a prior
# attempt at this stage, cut a fresh one from base_branch, and link its
# state/ to the shared repo_root/state/ (state.yaml, budget.json, logs,
# handoffs, verifier artefacts all stay centralised; only code deliverables
# live in the worktree). Prints the worktree path on success, prints
# nothing and returns 2 on a dependency deferral or 1 on a worktree failure.
#
# It refuses, removing nothing, when the prior attempt left work it cannot
# pin first (see run_worktree_holds_unpinned_work).
ensure_run_worktree() {
  local repo_root="$1" stage_id="$2" base_branch="$3"
  local card_path="${4-}" dependency_mode='' dependency_source diagnostic run_branch work_dir
  local mode="${5:-}" cut="${6:-$base_branch}"
  if (( $# < 4 )); then
    card_path="$(stage_card_for_id "$repo_root" "$stage_id")"
  fi
  if [[ -n "$card_path" ]] && ! dependency_mode="$(worktree_dependency_mode "$card_path" 2>&1)"; then
    log "dispatch deferred: worktree readiness for ${stage_id} ($dependency_mode)"
    return 2
  fi
  if [[ "$dependency_mode" == "local-copy" ]]; then
    if ! dependency_source="$(worktree_dependency_source "$repo_root" 2>&1)"; then
      log "dispatch deferred: worktree readiness for ${stage_id} ($dependency_source)"
      return 2
    fi
  fi
  run_branch="$(run_branch_for_stage "$stage_id")"
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  if [[ "$mode" == restore ]]; then
    [[ ! -e "$work_dir" && ! -L "$work_dir" ]] || return 1
    if git -C "$repo_root" show-ref --verify --quiet "refs/heads/$run_branch"; then
      [[ "$(git -C "$repo_root" rev-parse "refs/heads/$run_branch")" == "$base_branch" ]] || return 1
      git -C "$repo_root" worktree add "$work_dir" "$run_branch" >/dev/null || return 1
    else
      git -C "$repo_root" worktree add -b "$run_branch" "$work_dir" "$base_branch" >/dev/null || return 1
    fi
  else
    if run_worktree_holds_unpinned_work "$repo_root" "$stage_id" "$base_branch"; then
      return 1
    fi
    if [[ "$dependency_mode" == "local-copy" ]] && ! clear_interrupted_dependency_staging "$work_dir"; then
      log "dispatch deferred: worktree readiness for ${stage_id} (cannot clear interrupted node_modules staging in ${work_dir}; check write permissions)"
      return 2
    fi
    remove_run_worktree "$repo_root" "$stage_id"
    if [[ "$mode" == stacked ]] && { [[ -e "$work_dir" || -L "$work_dir" ]] ||
        git -C "$repo_root" show-ref --verify --quiet "refs/heads/$run_branch"; }; then
      return 1
    fi
    (
      cd "$repo_root" || exit 1
      git worktree add "$work_dir" -b "$run_branch" "$cut" >/dev/null 2>&1
    ) || {
      if [[ "$mode" == stacked ]]; then teardown_run_worktree "$repo_root" "$stage_id"; fi
      log "ensure_run_worktree: failed to cut ${work_dir} from ${cut} for ${stage_id}"
      return 1
    }
  fi
  # Any path git tracks under state/ is a live threat to the symlink below.
  # `git worktree add` materialises those files, which makes state/ a real
  # directory, and so does any later checkout, restore, stash or clean the
  # worker happens to run. The symlink we create is then silently gone and the
  # worker writes its dispatch envelope into the worktree's own state/ instead
  # of the subscriber's shared one. tick.sh reads the shared one, finds
  # nothing, and scores a finished stage as stalled.
  #
  # emergence-lab tracks state/handoffs/.gitkeep and state/handoffs/README.md,
  # and lost cards 63 and 66 to exactly this on 2026-08-30: roughly 6.9M tokens
  # of completed work, envelopes present but in the wrong directory, both
  # reported as worker_envelope_missing_after_exit.
  #
  # skip-worktree tells git this worktree's copy is authoritative and not to
  # write those paths, so nothing re-creates the directory under the link.
  skip_tracked_run_state "$work_dir" 2>/dev/null \
    || log "ensure_run_worktree: could not skip-worktree tracked state paths in ${work_dir}"

  rm -rf "${work_dir:?}/state"
  ln -s "../$(basename "$repo_root")/state" "$work_dir/state"
  if ! assert_run_worktree_state_link "$repo_root" "$stage_id" ||
     { [[ "$mode" == stacked ]] && [[ "$(git -C "$work_dir" rev-parse --verify HEAD)" != "$cut" ]]; }; then
    if [[ "$mode" == stacked ]]; then teardown_run_worktree "$repo_root" "$stage_id"; fi
    return 1
  fi
  if [[ "$dependency_mode" == "local-copy" ]]; then
    if ! diagnostic="$(provision_worktree_dependencies "$dependency_source" "$work_dir" 2>&1)"; then
      if [[ "$mode" == stacked ]]; then teardown_run_worktree "$repo_root" "$stage_id"; fi
      log "dispatch deferred: worktree readiness for ${stage_id} (${diagnostic:-cannot provision node_modules; check the run worktree})"
      return 2
    fi
  # Older cards share the checkout's install to make tool checks available
  # without a package install on each dispatch.
  elif [[ -d "$repo_root/node_modules" && ! -e "$work_dir/node_modules" ]]; then
    ln -s "../$(basename "$repo_root")/node_modules" "$work_dir/node_modules"
    # A repo that ignores "node_modules/" does not ignore this, because the
    # trailing slash matches a directory and what we just made is a symlink.
    # emergence-lab's stage-57 worker duly committed it, putting a link that
    # dangles in every clone onto the base branch. Exclude it per worktree so
    # no subscriber has to fix its own .gitignore for an artefact we created.
    worktree_exclude "$work_dir" '/node_modules'
  fi
  printf '%s\n' "$work_dir"
}

# teardown_run_worktree: remove the worktree and run branch after a
# successful ff-merge. Never called on FAIL -- that path leaves both
# standing for operator inspection (autometta-requeue tears them down on
# re-dispatch, and reap-worktrees.sh collects one nobody came back for).
teardown_run_worktree() {
  local repo_root="$1" stage_id="$2"
  remove_run_worktree "$repo_root" "$stage_id"
}

# card_deliverable_paths: repo-relative backticked paths in Deliverables.
# A declared path opens a numbered item outside a code fence, as in card-lint.
# A path may be mentioned repeatedly but belongs to only one of the two sets.
card_deliverable_paths() {
  local card_path="$1" kind="${2:-declared}"
  [[ -n "$card_path" && -f "$card_path" ]] || return 0
  awk -v kind="$kind" '
    /^## Deliverables/ { inblk=1; next }
    /^## / { if (inblk) exit }
    inblk {
      if (match($0, /^[[:space:]]*(```+|~~~+)/)) {
        marker=substr($0, RSTART, RLENGTH)
        sub(/^[[:space:]]*/, "", marker)
        if (!length(fence)) fence=marker
        else if (substr(marker, 1, 1) == substr(fence, 1, 1) &&
                 length(marker) >= length(fence) &&
                 substr($0, RLENGTH+1) ~ /^[[:space:]]*$/) fence=""
        next
      }
      if (!length(fence) && match($0, /^[[:space:]]*[0-9]+\.[[:space:]]+`[^`]+`/)) {
        token=substr($0, RSTART, RLENGTH)
        sub(/^[^`]*`/, "", token)
        sub(/`$/, "", token)
        declared[token]=1
      }
      line=$0
      while (match(line, /`[^`]+`/)) {
        token=substr(line, RSTART+1, RLENGTH-2)
        if (!(token in seen)) {
          seen[token]=1
          paths[++count]=token
        }
        line=substr(line, RSTART+RLENGTH)
      }
    }
    END {
      for (i=1; i<=count; i++) {
        token=paths[i]
        if ((kind == "declared") == (token in declared)) print token
      }
    }
  ' "$card_path" | while IFS= read -r tok; do
    case "$tok" in
      */*) ;;
      *) continue ;;
    esac
    case "$tok" in
      /*|~*) continue ;;
    esac
    case "/$tok/" in
      */../*) continue ;;
    esac
    case "$tok" in
      *[[:space:]]*|*'<'*|*'>'*|*'*'*|*'|'*) continue ;;
    esac
    printf '%s\n' "$tok"
  done
}

# card_deliverable_physical_path: print a card-named path only when resolving
# it with symlinks followed leaves it inside the run worktree.  readlink has
# no portable realpath equivalent on the macOS bash route, so resolve a final
# symlink here after pwd -P has resolved every directory component.
card_deliverable_physical_path() {
  local work_dir="$1" rel_path="$2"
  local work_phys candidate parent leaf link
  [[ -d "$work_dir" && -n "$rel_path" && -e "$work_dir/$rel_path" ]] || return 1
  work_phys="$(cd -P "$work_dir" 2>/dev/null && pwd -P)" || return 1
  candidate="$work_dir/$rel_path"

  while :; do
    parent="$(dirname "$candidate")"
    leaf="$(basename "$candidate")"
    parent="$(cd -P "$parent" 2>/dev/null && pwd -P)" || return 1
    candidate="$parent/$leaf"
    [[ -L "$candidate" ]] || break
    link="$(readlink "$candidate")" || return 1
    case "$link" in
      /*) candidate="$link" ;;
      *) candidate="$parent/$link" ;;
    esac
  done

  case "$candidate" in
    "$work_phys"/*) printf '%s\n' "$candidate" ;;
    *) return 1 ;;
  esac
}

# card_deliverables_exist: true if any card-named deliverable path has
# uncommitted content in the worktree, ignored or not. `git status
# --porcelain` (used to decide whether there is anything at all to preserve)
# never reports an ignored path, so an ignored-only deliverable would
# otherwise read as a clean worktree. `--ignored=matching` scoped to the
# exact path also makes this false once that deliverable is already
# committed, so re-running preserve on an already-preserved stage is a
# no-op rather than a redundant attempt-N+1 commit.
card_deliverables_exist() {
  local work_dir="$1" card_path="$2" rel_path physical_path work_phys
  work_phys="$(cd -P "$work_dir" 2>/dev/null && pwd -P)" || return 1
  while IFS= read -r rel_path; do
    [[ -n "$rel_path" ]] || continue
    physical_path="$(card_deliverable_physical_path "$work_dir" "$rel_path")" || continue
    rel_path="${physical_path#"$work_phys/"}"
    case "$rel_path" in state|state/*) continue ;; esac
    [[ -n "$(git -C "$work_dir" status --porcelain --ignored=matching -- "$rel_path" 2>/dev/null)" ]] && return 0
  done < <(card_deliverable_paths "$card_path")
  return 1
}

# file_size_bytes: portable stat -- BSD (macOS) and GNU (Linux) spell the
# single-file-size flag differently.
file_size_bytes() {
  stat -f%z "$1" 2>/dev/null || stat -c%s "$1" 2>/dev/null || printf '0\n'
}

# force_add_card_deliverables: after the ordinary ignore-respecting add, walk
# the card's declared files and ignored directories. An ignored directory
# is added file-by-file so the size limit applies to each file.
# Must run with $PWD == the worktree being preserved.
force_add_card_deliverables() {
  local repo_root="$1" stage_id="$2" reason_label="$3" card_path="$4"
  local max_mb="${AUTOMETTA_PRESERVE_MAX_MB:-50}"
  local max_bytes=$((max_mb * 1024 * 1024))
  local work_dir rel_path physical_path safe_path
  work_dir="$(pwd -P)" || return 1
  while IFS= read -r rel_path; do
    [[ -n "$rel_path" ]] || continue
    [[ -e "$rel_path" ]] || continue
    physical_path="$(card_deliverable_physical_path "$work_dir" "$rel_path")" || {
      log "stage ${stage_id} ${reason_label}: skipping deliverable ${rel_path} outside run worktree"
      continue
    }
    safe_path="${physical_path#"$work_dir/"}"
    case "$safe_path" in state|state/*) continue ;; esac
    if [[ -d "$safe_path" ]]; then
      git check-ignore --no-index -q -- "$safe_path/" || continue
      local f size
      while IFS= read -r -d '' f; do
        size="$(file_size_bytes "$f")"
        if (( size > max_bytes )); then
          log "stage ${stage_id} ${reason_label}: skipping oversized deliverable ${f} (${size} bytes > ${max_mb}MB limit)"
          continue
        fi
        git add -f -- "$f" 2>/dev/null || true
      done < <(find "$safe_path" -type f -print0 2>/dev/null)
    else
      size="$(file_size_bytes "$safe_path")"
      if (( size > max_bytes )); then
        log "stage ${stage_id} ${reason_label}: skipping oversized deliverable ${safe_path} (${size} bytes > ${max_mb}MB limit)"
      else
        git add -f -- "$safe_path" 2>/dev/null || true
      fi
    fi
  done < <(card_deliverable_paths "$card_path")
  log_unpreserved_card_mentions "$stage_id" "$reason_label" "$work_dir" "$card_path"
}

# Log ignored mentions still outside the index, including when there is no
# work to commit. A declared directory or a worker-staged file may already
# have brought the mentioned path into the index.
log_unpreserved_card_mentions() {
  local stage_id="$1" reason_label="$2" work_dir="$3" card_path="$4"
  local rel_path physical_path safe_path work_phys
  work_phys="$(cd -P "$work_dir" 2>/dev/null && pwd -P)" || return 1
  while IFS= read -r rel_path; do
    [[ -e "$work_dir/$rel_path" ]] || continue
    physical_path="$(card_deliverable_physical_path "$work_dir" "$rel_path")" || {
      log "stage ${stage_id} ${reason_label}: skipping deliverable ${rel_path} outside run worktree"
      continue
    }
    safe_path="${physical_path#"$work_phys/"}"
    case "$safe_path" in state|state/*) continue ;; esac
    [[ ! -d "$physical_path" ]] || safe_path="${safe_path}/"
    git -C "$work_dir" check-ignore --no-index -q -- "$safe_path" || continue
    if [[ -n "$(git -C "$work_dir" --literal-pathspecs ls-files --others --ignored --exclude-standard -- "$safe_path")" ]]; then
      log "stage ${stage_id} ${reason_label}: leaving mentioned ignored path ${rel_path} out of preservation"
    fi
  done < <(card_deliverable_paths "$card_path" mentioned)
}

# The hooks directory the operator's checkout runs, as an absolute path. Git
# resolves a relative core.hooksPath (husky's .husky/_, a tracked .githooks)
# inside whichever worktree it runs in, so pinning core.hooksPath to this keeps
# a tick-side git command in a run worktree off hooks the worker could have
# edited there. An unset or absolute core.hooksPath resolves as git would.
operator_hooks_path() {
  local repo_root="$1"
  git -C "$repo_root" rev-parse --path-format=absolute --git-path hooks 2>/dev/null
}

# Materialise a tree with its own index, leaving runtime state out of the
# checkout entirely. The detached HEAD remains at the recorded dispatch base.
leak_guard_checkout() {
  local repo="$1" checkout="$2" base="$3" tree="$4" state_paths="$5"
  git -C "$repo" worktree add --quiet --detach --no-checkout "$checkout" "$base" &&
    git -C "$checkout" read-tree "$tree" &&
    git -C "$checkout" ls-files -z -- state >"$state_paths" &&
    git -C "$checkout" update-index --force-remove -z --stdin <"$state_paths" &&
    git -C "$checkout" checkout-index --all --force
}

leak_guard_install_patterns() {
  local checkout="$1" patterns_dir="$2" config
  for config in .publish-guard.local .publish-guard-strict.local; do
    rm -rf -- "$checkout/$config" || return 1
    if [[ -f "$patterns_dir/$config" ]]; then
      cp "$patterns_dir/$config" "$checkout/$config" || return 1
    fi
  done
}

# The hook executes chained scripts by their worktree paths. Put the base's
# trusted executables there, retaining the candidate originals in the index
# for the personal scan and at another path for the strict worktree scan.
# Intent-to-add makes the aliases visible to ls-files even under ignore rules,
# without adding them to the staged diff.
leak_guard_install_base_scripts() {
  local checkout="$1" base_checkout="$2" aliases path original kept=false
  aliases="$(mktemp -d "$checkout/.leak-guard-content.XXXXXX")" || return 1
  if [[ -L "$checkout/scripts" || ( -e "$checkout/scripts" && ! -d "$checkout/scripts" ) ]]; then
    mv "$checkout/scripts" "$aliases/scripts" || return 1
    kept=true
  fi
  mkdir -p "$checkout/scripts" || return 1
  for path in scripts/publish-guard-strict-scan.sh scripts/check-secrets.sh; do
    original="$checkout/$path"
    if [[ -e "$original" || -L "$original" ]]; then
      mkdir -p "$aliases/scripts" &&
        mv "$original" "$aliases/$path" || return 1
      kept=true
    fi
    if [[ -x "$base_checkout/$path" ]]; then
      [[ -f "$base_checkout/$path" && ! -L "$base_checkout/$path" && ! -L "$base_checkout/scripts" ]] || return 1
      cp -p "$base_checkout/$path" "$original" || return 1
    fi
  done
  if [[ "$kept" == true ]]; then
    git -C "$checkout" add --intent-to-add --force -- "$aliases" || return 1
  fi
}

# The caller captures both streams in the stage's leak-guard log. Status 1
# means a candidate finding, 3 means only inherited findings,
# and the remaining non-zero statuses identify configuration faults.
leak_guard_scan() (
  local repo="$1" yaml="$2" stage="$3" work_dir="$4" hook="$5"
  local scratch checkout base_checkout config patterns pattern rc base tree objects repo_phys work_phys
  scratch="$(mktemp -d)" || return 7
  checkout="$scratch/candidate"
  base_checkout="$scratch/base"
  trap '
    result=$?
    for dir in "$checkout" "$base_checkout"; do
      if [[ -e "$dir/.git" ]]; then
        git -C "$repo" worktree remove --force "$dir" || result=7
      fi
    done
    rm -rf "$scratch" || result=7
    exit "$result"
  ' EXIT
  repo_phys="$(cd "$repo" && pwd -P)" &&
    work_phys="$(cd "$work_dir" && pwd -P)" &&
    scratch="$(cd "$scratch" && pwd -P)" || return 7
  case "$scratch/" in "$repo_phys/"*|"$work_phys/"*) return 7 ;; esac
  mkdir "$scratch/patterns" "$scratch/objects" || return 7
  for config in .publish-guard.local .publish-guard-strict.local; do
    [[ -e "$repo/$config" || -L "$repo/$config" ]] || continue
    [[ -f "$repo/$config" && -r "$repo/$config" ]] &&
      cp -L "$repo/$config" "$scratch/patterns/$config" || return 4
    rc=0
    patterns="$(grep -vE '^[[:space:]]*(#|$)' "$scratch/patterns/$config")" || rc=$?
    (( rc <= 1 )) || return 4
    while IFS= read -r pattern; do
      [[ -n "$pattern" ]] || continue
      rc=0
      grep -E -- "$pattern" </dev/null >/dev/null || rc=$?
      (( rc <= 1 )) || return 5
    done <<<"$patterns"
  done

  base="$(state_json "$yaml" | jq -r --arg id "$stage" \
    '.stages[] | select(.id == $id) | .dispatch_base_tip // empty')" || return 6
  [[ -n "$base" ]] && base="$(git -C "$repo" rev-parse --verify "${base}^{commit}")" || return 6
  objects="$(git -C "$repo" rev-parse --path-format=absolute --git-path objects)" || return 7
  export GIT_OBJECT_DIRECTORY="$scratch/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects"
  # Index writes and the synthetic detached HEAD are scratch plumbing. They
  # must not run hooks from a directory the worker could have edited.
  local config_index="${GIT_CONFIG_COUNT:-0}"
  [[ "$config_index" =~ ^[0-9]+$ ]] || config_index=0
  local -x GIT_CONFIG_COUNT=$((config_index + 1))
  local -x "GIT_CONFIG_KEY_${config_index}=core.hooksPath"
  local -x "GIT_CONFIG_VALUE_${config_index}=/dev/null"

  tree="$(stacked_worktree_tree "$work_dir")" || return 7
  leak_guard_checkout "$repo" "$checkout" "$base" "$tree" "$scratch/state-paths" &&
    leak_guard_checkout "$repo" "$base_checkout" "$base" "$base" "$scratch/state-paths" &&
    leak_guard_install_patterns "$checkout" "$scratch/patterns" &&
    leak_guard_install_patterns "$base_checkout" "$scratch/patterns" &&
    leak_guard_install_base_scripts "$checkout" "$base_checkout" || return 7

  cd "$checkout" || return 7
  rc=0
  "$hook" || rc=$?
  cd "$scratch" || return 7
  (( rc != 0 )) || return 0
  (( rc == 1 )) || return 8

  # Stage the base's versions of precisely the candidate's changed paths.
  # Removing those paths from a synthetic HEAD also leaves strictly scanned
  # files outside that path set in the base's worktree.
  local without_paths comparison_head
  git -C "$repo" diff --no-renames --name-only -z "$base" "$tree" -- . ':(exclude)state' >"$scratch/changed" &&
    git -C "$base_checkout" update-index --force-remove -z --stdin <"$scratch/changed" &&
    without_paths="$(git -C "$base_checkout" write-tree)" &&
    comparison_head="$(git -C "$base_checkout" -c user.name='Autometta tick' -c user.email='autometta@local' \
      commit-tree "$without_paths" -p "$base" -m 'Leak guard base comparison')" &&
    git -C "$base_checkout" update-ref --no-deref HEAD "$comparison_head" "$base" &&
    git -C "$base_checkout" read-tree "$base" &&
    git -C "$base_checkout" update-index --force-remove -z --stdin <"$scratch/state-paths" || return 7
  cd "$base_checkout" || return 7
  rc=0
  "$hook" || rc=$?
  cd "$scratch" || return 7
  case "$rc" in
    0) return 1 ;;
    1) ;;
    *) return 8 ;;
  esac

  rc=0
  python3 -B "$script_dir/lib/leak_guard.py" added-lines "$repo" "$base" "$tree" "$hook" || rc=$?
  case "$rc" in
    0) ;;
    1) return 1 ;;
    *) return 9 ;;
  esac

  # A chained whole-tree check can refuse independently of the patterns.
  local dir
  for dir in "$checkout" "$base_checkout"; do
    rm -f -- "$dir/.publish-guard.local" "$dir/.publish-guard-strict.local" || return 7
    rc=0
    (cd "$dir" || exit 7; "$hook") || rc=$?
    (( rc == 0 || rc == 1 )) || return 8
    if (( rc == 0 )); then
      [[ "$dir" == "$checkout" ]] || return 1
      printf '%s\n' "$tree" >&4
      return 3
    fi
  done
  return 10
)

# Only fixed descriptions may leave the guard log. A refusal is distinct from
# a fault that prevented either tree from being judged.
candidate_leak_guard() (
  local repo="$1" yaml="$2" stage="$3" work_dir="$4" hooks rc=0
  if [[ ! -e "$repo/.publish-guard.local" && ! -L "$repo/.publish-guard.local" &&
        ! -e "$repo/.publish-guard-strict.local" && ! -L "$repo/.publish-guard-strict.local" ]]; then
    return 0
  fi
  hooks="$(operator_hooks_path "$repo")" || {
    printf '%s\n' 'leak guard: cannot resolve the operator hook'
    return 2
  }
  [[ -x "$hooks/pre-commit" ]] || return 0
  if ! mkdir -p "$repo/state/logs" || ! exec 3>>"$repo/state/logs/${stage}-leak-guard.log"; then
    printf '%s\n' 'leak guard: cannot initialise guard log'
    return 2
  fi
  local candidate
  candidate="$(leak_guard_scan "$repo" "$yaml" "$stage" "$work_dir" "$hooks/pre-commit" 4>&1 >&3 2>&1)" || rc=$?
  case "$rc" in
    0|1) return "$rc" ;;
    3)
      printf '%s\n' 'leak guard refuses the dispatch base too'
      fix_loop_row "$yaml" "$stage" |
        python3 -B "$script_dir/lib/lifecycle_events.py" leak-guard-masked "$repo" "$stage" "$candidate" || true
      return 0 ;;
    4) printf '%s\n' 'leak guard: cannot read pattern file' ;;
    5) printf '%s\n' 'leak guard: invalid pattern configuration' ;;
    6) printf '%s\n' 'leak guard: missing or unresolved dispatch base' ;;
    7) printf '%s\n' 'leak guard: cannot build or remove detached checkout' ;;
    8) printf '%s\n' 'leak guard: unexpected hook exit status' ;;
    9) printf '%s\n' 'leak guard: cannot judge added lines' ;;
    10) printf '%s\n' 'leak guard: cannot attribute the refusal to a pattern' ;;
    *) printf '%s\n' 'leak guard: cannot judge candidate' ;;
  esac
  return 2
)

# Stage the non-state work and commit it. An optional pin command takes the
# commit SHA as its last argument and returns 2 to roll back the commit.
commit_stage_work() {
  local repo_root="$1" stage_id="$2" work_dir="$3" card_path="$4"
  local author="$5" message="$6" reason_label="$7"
  shift 7
  local index_path index_backup parent commit_sha commit_rc=0
  local hook_log="$repo_root/state/logs/${stage_id}-leak-guard.log"
  mkdir -p "$repo_root/state/logs" || return 1
  index_path="$(git -C "$work_dir" rev-parse --git-path index 2>/dev/null || true)"
  [[ -n "$index_path" ]] || { log "stage ${stage_id} ${reason_label}: cannot resolve git index; worktree left standing"; return 1; }
  [[ "$index_path" = /* ]] || index_path="$work_dir/$index_path"
  index_backup="$(mktemp)"
  if [[ -f "$index_path" ]]; then
    cp -p "$index_path" "$index_backup" || { rm -f "$index_backup"; return 1; }
  else
    : > "$index_backup"
  fi
  parent="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || true)"

  (
    cd "$work_dir" || exit 1
    git reset -q HEAD -- state || exit 1
    # A path git cannot read must not cost the readable work: stage what can
    # be staged, and name what was left behind.
    if ! git add --ignore-errors -- . ':(exclude)state'; then
      local skipped
      while IFS= read -r skipped; do
        [[ -n "$skipped" ]] || continue
        log "stage ${stage_id} ${reason_label}: could not stage ${skipped}; preserving the rest without it"
      done < <(git ls-files --others --exclude-standard -- . ':(exclude)state' 2>/dev/null
               git diff --name-only -- . ':(exclude)state' 2>/dev/null)
    fi
    force_add_card_deliverables "$repo_root" "$stage_id" "$reason_label" "$card_path"
    git diff --cached --quiet && exit 3
    local trace operator_hooks staged_tree=""
    operator_hooks="$(operator_hooks_path "$repo_root")" || exit 1
    if [[ "${1:-}" == pin_preservation_commit ]]; then
      staged_tree="$(git write-tree)" || exit 1
    fi
    trace="$(mktemp)" || exit 1
    trap 'rm -f "$trace"' EXIT
    if ! GIT_TRACE2_EVENT="$trace" git -c maintenance.auto=false -c core.hooksPath="$operator_hooks" \
        commit --author="$author" -m "$message" >>"$hook_log" 2>&1; then
      # Git's exit status alone cannot distinguish a hook refusal from a
      # failed index, object or ref write. Only a refusing hook on this commit
      # permits the preservation-only retry.
      if [[ "${1:-}" != pin_preservation_commit || "$(git rev-parse HEAD)" != "$parent" ]] ||
         ! jq -es '
           . as $events | any($events[];
             .event == "child_start" and .sid == $events[0].sid and
             .child_class == "hook" and
             ((.hook_name | IN("pre-commit", "prepare-commit-msg", "commit-msg")) or
               (.hook_name == "reference-transaction" and .argv[-1] == "prepared")) and
             (. as $start | any($events[]; .event == "child_exit" and
               .sid == $start.sid and .child_id == $start.child_id and .code != 0)))' "$trace" >/dev/null 2>&1; then
        exit 1
      fi
      log "stage ${stage_id} ${reason_label}: operator hook refused preservation; pinning the work without hooks"
      git -c core.hooksPath=/dev/null read-tree "$staged_tree" >>"$hook_log" 2>&1 || exit 1
      git -c maintenance.auto=false -c core.hooksPath=/dev/null commit --author="$author" \
        -m "$message" >>"$hook_log" 2>&1 || exit 1
    fi
  ) || commit_rc=$?
  if (( commit_rc != 0 )); then
    cp -p "$index_backup" "$index_path" 2>/dev/null || true
    rm -f "$index_backup"
    if (( commit_rc != 3 )); then
      log "stage ${stage_id} ${reason_label}: git commit preservation failed (exit ${commit_rc}); worktree left standing"
    fi
    return "$commit_rc"
  fi
  commit_sha="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || true)"
  local pin_rc=0
  if (( $# )); then
    "$@" "$commit_sha" || pin_rc=$?
  fi
  if (( pin_rc == 2 )); then
    git -C "$work_dir" reset --mixed "$parent" >/dev/null 2>&1 || true
    cp -p "$index_backup" "$index_path" 2>/dev/null || true
    rm -f "$index_backup"
    log "stage ${stage_id} ${reason_label}: could not pin the commit; preservation rolled back and worktree left standing"
    return 1
  fi
  rm -f "$index_backup"
  return "$pin_rc"
}

pin_preservation_commit() {
  record_preservation_pin "$1" "$2" "$3" "$7" "$4" "$5" "$6"
}

# Preserve a verifier-FAILed attempt before the stage is released. The worker
# diff is committed on the run branch and pinned on a per-attempt wip branch,
# so requeue can remove the ephemeral run branch without orphaning useful work.
# Any git failure restores the original index and dirty tree, logs loudly, and
# returns non-zero. The caller deliberately treats that as non-fatal.
#
# The two trailing arguments are optional and default to the verifier-FAIL
# case, so every existing caller is unchanged. They exist for the other way a
# run worktree ends up holding stranded work: a stage that went `stalled`
# because its worker exited without a dispatch envelope, where there is no
# verifier artefact to read a reason out of and calling the preserved commit
# a verifier FAIL would be untrue. scripts/phat-controller.sh passes
# ("worker_envelope_missing_after_exit", "stalled"). The index-safe git
# surgery below is the part that must not be duplicated.
#
# Every git command here runs with core.hooksPath pinned to the operator's
# hooks directory (operator_hooks_path), so a worker that edits a tracked
# relative hooks directory in its worktree cannot get the tick to run it.
preserve_failed_work() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" artefact_abs="$4"
  local reason_override="${5:-}" reason_label="${6:-verifier FAIL}"
  local work_dir run_branch worker_identity attempt previous_wip_branch wip_branch reason
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  run_branch="$(run_branch_for_stage "$stage_id")"
  worker_identity="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .worker // empty')"
  attempt=1
  previous_wip_branch="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '.stages[] | select(.id == $id) | .wip_branch // empty')"
  if [[ "$previous_wip_branch" =~ ^wip/${stage_id}-attempt-([1-9][0-9]*)$ ]]; then
    attempt=$((BASH_REMATCH[1] + 1))
  fi
  wip_branch="wip/${stage_id}-attempt-${attempt}"

  if [[ ! -d "$work_dir" ]]; then
    log "stage ${stage_id} ${reason_label}: no run worktree to preserve; left standing as before"
    return 1
  fi
  local operator_hooks config_index
  operator_hooks="$(operator_hooks_path "$repo_root")" || operator_hooks=""
  if [[ -z "$operator_hooks" ]]; then
    log "stage ${stage_id} ${reason_label}: cannot resolve the operator's git hooks directory; preservation skipped and worktree left standing"
    return 1
  fi
  config_index="${GIT_CONFIG_COUNT:-0}"
  [[ "$config_index" =~ ^[0-9]+$ ]] || config_index=0
  local -x GIT_CONFIG_COUNT=$((config_index + 1))
  local -x "GIT_CONFIG_KEY_${config_index}=core.hooksPath"
  local -x "GIT_CONFIG_VALUE_${config_index}=${operator_hooks}"
  if [[ "$(git -C "$work_dir" symbolic-ref --quiet --short HEAD 2>/dev/null || true)" != "$run_branch" ]]; then
    log "stage ${stage_id} ${reason_label}: ${work_dir} is not on ${run_branch}; preservation skipped and worktree left standing"
    return 1
  fi

  local card_path
  card_path="$(stage_card_for_id "$repo_root" "$stage_id" "")"

  local non_state_changes
  non_state_changes="$(git -C "$work_dir" status --porcelain -- . ':(exclude)state' 2>/dev/null || true)"
  if [[ -z "$non_state_changes" ]] && ! card_deliverables_exist "$work_dir" "$card_path"; then
    log_unpreserved_card_mentions "$stage_id" "$reason_label" "$work_dir" "$card_path"
    pin_committed_run_tip "$repo_root" "$state_yaml" "$stage_id" "$work_dir" "$wip_branch" "$attempt" "$reason_label" \
      "clean worktree, nothing to preserve"
    return
  fi
  if [[ -z "$worker_identity" ]]; then
    log "stage ${stage_id} ${reason_label}: worker identity missing; preservation skipped and worktree left standing"
    return 1
  fi

  if [[ -n "$reason_override" ]]; then
    reason="$reason_override"
  else
    reason="$(jq -r '
      ([.criteria[]? | select(.verdict == "FAIL")
        | "criterion \(.id) \(.name): \(.evidence)"][0])
      // (if (.additional_findings // "") != "" then .additional_findings else "verifier reported FAIL" end)
    ' "$artefact_abs" 2>/dev/null || printf 'verifier reported FAIL')"
  fi
  reason="$(printf '%s' "$reason" | redact_stage_paths "$repo_root" "$stage_id" | tr '\r\n\t' '   ' | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//' | cut -c1-240)"
  [[ -n "$reason" ]] || reason="verifier reported FAIL"

  local rc=0 wip_subject
  wip_subject="$(printf 'wip(%s): attempt %s, %s' "$stage_id" "$attempt" "$reason_label" |
    redact_stage_paths "$repo_root" "$stage_id")" || return 1
  commit_stage_work "$repo_root" "$stage_id" "$work_dir" "$card_path" "$worker_identity" \
    "${wip_subject}: ${reason}" "$reason_label" \
    pin_preservation_commit "$repo_root" "$state_yaml" "$stage_id" "$wip_branch" "$attempt" "$reason_label" || rc=$?
  if (( rc == 3 )); then
    pin_committed_run_tip "$repo_root" "$state_yaml" "$stage_id" "$work_dir" "$wip_branch" "$attempt" "$reason_label" \
      "no new work to preserve"
    return
  fi
  return "$rc"
}

# record_preservation_pin <repo> <state-yaml> <stage> <sha> <wip-branch> <attempt> <label>
# Create the append-only wip ref at sha and record it on the stage. Returns 2
# when the ref could not be created (the caller rolls back), 1 when the ref
# exists but state recording failed.
record_preservation_pin() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" commit_sha="$4" wip_branch="$5" attempt="$6" reason_label="$7"
  if [[ -z "$commit_sha" ]] \
     || ! git -C "$repo_root" update-ref "refs/heads/${wip_branch}" "$commit_sha" "" 2>/dev/null; then
    return 2
  fi
  if ! state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)) |= (.wip_commit = $sha | .wip_worker_started_at = .started_at)
       | (.stages[] | select(.id == $id)).wip_branch = $branch' \
      --arg id "$stage_id" --arg sha "$commit_sha" --arg branch "$wip_branch"; then
    log "stage ${stage_id} ${reason_label}: work is pinned at ${commit_sha} on ${wip_branch}, but state recording failed"
    return 1
  fi
  log "stage ${stage_id} ${reason_label}: preserved attempt ${attempt} as ${commit_sha} on ${wip_branch}"
  return 0
}

# pin_committed_run_tip <repo> <state-yaml> <stage> <work-dir> <wip-branch> <attempt> <label> <nothing-message>
# A clean run worktree can still hold work: commits on the run branch, which
# requeue deletes. Pin the run tip when it is ahead of the stage's dispatch
# base and no wip ref of the stage already contains it.
pin_committed_run_tip() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" work_dir="$4" wip_branch="$5" attempt="$6" reason_label="$7" nothing="$8"
  local tip base pinned pin_rc=0
  tip="$(git -C "$work_dir" rev-parse --verify -q HEAD 2>/dev/null || true)"
  base="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
    '[.stages[] | select(.id == $id)][0] | .dispatch_base_tip // (if (.base_branch // "") != "" then "refs/heads/" + .base_branch else "" end)')"
  base="$(git -C "$repo_root" rev-parse --verify -q "${base:-HEAD}^{commit}" 2>/dev/null || true)"
  if [[ -z "$tip" || -z "$base" ]] || git -C "$repo_root" merge-base --is-ancestor "$tip" "$base" 2>/dev/null; then
    log "stage ${stage_id} ${reason_label}: ${nothing}"
    return 0
  fi
  while IFS= read -r pinned; do
    [[ -n "$pinned" ]] || continue
    if git -C "$repo_root" merge-base --is-ancestor "$tip" "$pinned" 2>/dev/null; then
      log "stage ${stage_id} ${reason_label}: ${nothing}; committed run tip ${tip} is already pinned"
      return 0
    fi
  done < <(git -C "$repo_root" for-each-ref --format='%(objectname)' "refs/heads/wip/${stage_id}-attempt-*" 2>/dev/null || true)
  record_preservation_pin "$repo_root" "$state_yaml" "$stage_id" "$tip" "$wip_branch" "$attempt" "$reason_label" || pin_rc=$?
  if (( pin_rc == 2 )); then
    log "stage ${stage_id} ${reason_label}: could not create append-only ${wip_branch} for committed run tip ${tip}; worktree left standing"
    return 1
  fi
  return "$pin_rc"
}

# Card metadata survives requeue, unlike the per-attempt auto_retries field.
recovery_attempt_available() {
  local card_path="$1" limit attempt
  [[ -f "$card_path" ]] || return 0
  limit="$(sed -n 's/^- \*\*Recovery attempts:\*\* //p' "$card_path")"
  attempt="$(sed -n 's/^- \*\*Recovery attempt:\*\* //p' "$card_path")"
  if [[ -z "$limit" ]]; then
    limit="$(python3 -B "$script_dir/lib/reassessment.py" recovery-default)" || return 1
  fi
  attempt="${attempt:-1}"
  [[ "$limit" =~ ^[1-9][0-9]*$ && "$attempt" =~ ^[1-9][0-9]*$ ]] || return 1
  [[ ${#limit} -le 6 && ${#attempt} -le 6 ]] || return 1
  (( attempt < limit ))
}

keep_dead_worker_log() {
  python3 -B - "$script_dir/lib" "$1" "$2" <<'PY'
import filecmp
import os
from pathlib import Path
import shutil
import sys
import tempfile

sys.path.insert(0, sys.argv[1])
import attempt_ledger

repo, stage = Path(sys.argv[2]), sys.argv[3]
source = repo / "state" / "logs" / f"{stage}-worker.log"
try:
    stream = source.open("rb")
except FileNotFoundError:
    sys.exit(0)

with stream:
    try:
        starts = sum(row.get("event") == "worker_started" for row in attempt_ledger.read(repo, stage))
    except OSError:
        starts = 0
    directory = attempt_ledger.ledger_path(repo, stage).parent / f"attempt-{starts or 1}"
    directory.mkdir(parents=True, exist_ok=True)
    target = directory / "worker.log"
    number = 1
    while target.exists() or target.is_symlink():
        if not target.is_symlink() and target.is_file() and filecmp.cmp(source, target, shallow=False):
            break
        number += 1
        target = directory / f"worker-{number}.log"
    else:
        # Publish only a complete, independent copy without replacing a racing writer.
        with tempfile.NamedTemporaryFile(dir=directory) as copy:
            shutil.copyfileobj(stream, copy)
            copy.flush()
            os.link(copy.name, target)
    print(target.relative_to(repo))
PY
}

auto_retry_dead_workers() {
  local repo_root="$1" state_yaml="$2"
  local stage stage_id worker_pid marker reason wip_commit recovery_card kept_log
  if [[ -f "$repo_root/state/budget.json" ]] \
      && ! jq -e '.halted != true' "$repo_root/state/budget.json" >/dev/null 2>&1; then
    return 0
  fi

  while IFS= read -r stage; do
    stage_id="$(printf '%s' "$stage" | jq -r '.id')"
    validate_stage_id "$stage_id" || continue
    [[ ! -f "$repo_root/state/envelopes/$stage_id.json" \
       && ! -f "$repo_root/state/handoffs/$stage_id.json" ]] || continue
    worker_pid="$(printf '%s' "$stage" | jq -r '.worker_pid // empty')"
    if [[ -n "$worker_pid" ]] && kill -0 "$worker_pid" 2>/dev/null; then
      continue
    fi
    marker="$(printf '%s' "$stage" | jq -r '.stall_marker // empty')"
    is_terminal_stall_marker "$marker" && continue
    recovery_card="$(stage_card_for_id "$repo_root" "$stage_id" "" || true)"
    if ! recovery_attempt_available "$recovery_card"; then
      log "stage ${stage_id} automatic retry held: recorded recovery allowance exhausted or invalid"
      continue
    fi
    reason="${marker:-worker ended without a usable envelope}"
    repair_worktree_available "$repo_root" "$stage_id" || continue
    if [[ -d "$(worktree_path_for_stage "$repo_root" "$stage_id")" ]] \
        && ! preserve_failed_work "$repo_root" "$state_yaml" "$stage_id" "" "$reason" "stalled"; then
      log "stage ${stage_id} automatic retry skipped: preservation failed (${reason})"
      continue
    fi
    wip_commit="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
      '.stages[] | select(.id == $id and .started_at != null and .wip_worker_started_at == .started_at)
       | .wip_commit // empty')"
    if ! kept_log="$(keep_dead_worker_log "$repo_root" "$stage_id")"; then
      log "stage ${stage_id} automatic retry held: could not keep state/logs/${stage_id}-worker.log"
      continue
    fi
    if ! "$script_dir/requeue-stage.sh" --keep-budget "$repo_root" "$stage_id"; then
      log "stage ${stage_id} automatic retry failed: requeue refused (${reason}); preserved commit ${wip_commit:-none}"
      continue
    fi
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)) |=
        (.auto_retries = 1 | if $sha != "" then .retry_commit = $sha else . end)' \
      --arg id "$stage_id" --arg sha "$wip_commit" || return 1
    log "stage ${stage_id} automatic retry 1: ${reason}; preserved commit ${wip_commit:-none (clean worktree)}${kept_log:+; kept $kept_log}"
  done < <(state_json "$state_yaml" | jq -c \
    '.stages[] | select(.status == "stalled" and (.auto_retries // 0) == 0)')
  return 0
}

# integration_record / record_stage_integration: the stage's answer to "did
# this land on the base branch, and if not, what has to happen next".
#
# 'merged' means the ff-merge happened and there is nothing outstanding.
# 'awaiting' means base moved between dispatch and PASS -- the normal case
# during an active session, not an edge case -- so the run branch holds a
# real commit that is not on base yet. The record is the only machine-
# readable statement of that, and reap-worktrees.sh refuses to remove a
# worktree while it says 'awaiting'.
integration_record() {
  local state="$1" base_branch="$2" run_branch="$3" head="$4" pushed="$5"
  local rebased="${6:-}" rebased_tip="${7:-}"
  jq -nc \
    --arg state "$state" \
    --arg base "$base_branch" \
    --arg run "$run_branch" \
    --arg head "$head" \
    --arg pushed "$pushed" \
    --arg rebased "$rebased" \
    --arg rebased_tip "$rebased_tip" \
    --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{state: $state, base_branch: $base, run_branch: $run,
      head: (if $head == "" then null else $head end),
      pushed: (if $pushed == "" then null else ($pushed == "true") end),
      rebased: (if $rebased == "" then null else ($rebased == "true") end),
      rebased_tip: (if $rebased_tip == "" then null else $rebased_tip end),
      recorded_at: $now}'
}

record_stage_integration() {
  local state_yaml="$1" stage_id="$2" record_json="$3"
  [[ -n "$record_json" ]] || return 0
  state_apply_json "$state_yaml" \
    '(.stages[] | select(.id == $id)).integration = ($rec | fromjson)' \
    --arg id "$stage_id" --arg rec "$record_json"
}

# finalize_run_worktree: on PASS, fast-forward the base branch to the run
# branch if base hasn't moved since the worktree was cut. If base has
# moved, print 'diverged' and leave both branch and worktree alone for the
# caller to record and push. Prints 'merged' or 'diverged'.
#
# The fast-forward never checks out base in repo_root. It used to, and that
# is the same shared-tree HEAD move commit_state_branch had: an operator on
# another branch would find themselves moved onto base mid-session. A
# fast-forward is a ref move, so this does the ref move where it can and
# only asks git to touch a working tree when the branch is checked out in
# one -- in which case that tree has to be updated anyway, and HEAD stays on
# the branch it was already on.
finalize_run_worktree() {
  local repo_root="$1" stage_id="$2" base_branch="$3"
  local run_tip="${4:-}"
  (
    cd "$repo_root"
    local base_tip current_branch base_dir
    if [[ -z "$run_tip" ]]; then
      run_tip="$(git rev-parse -q --verify "refs/heads/$(run_branch_for_stage "$stage_id")" 2>/dev/null || true)"
    fi
    base_tip="$(git rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
    if [[ -z "$run_tip" || -z "$base_tip" ]]; then
      printf 'diverged\n'
      exit 0
    fi
    if ! git merge-base --is-ancestor "$base_tip" "$run_tip" 2>/dev/null; then
      printf 'diverged\n'
      exit 0
    fi
    current_branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [[ "$current_branch" == "$base_branch" ]]; then
      if git merge --ff-only "$run_tip" >/dev/null 2>&1; then
        printf 'merged\n'
      else
        printf 'diverged\n'
      fi
      exit 0
    fi
    base_dir="$(worktree_dir_for_branch "$repo_root" "$base_branch")"
    if [[ -n "$base_dir" ]]; then
      if git -C "$base_dir" merge --ff-only "$run_tip" >/dev/null 2>&1; then
        printf 'merged\n'
      else
        printf 'diverged\n'
      fi
      exit 0
    fi
    if git update-ref "refs/heads/${base_branch}" "$run_tip" "$base_tip" 2>/dev/null; then
      printf 'merged\n'
    else
      printf 'diverged\n'
    fi
  )
}

# Pull the stage card's title-line summary for the commit message.
# Cards open with: "# Stage card <stage-id>: <summary>" — return the
# <summary> portion. Returns empty if no card / no match; the caller
# substitutes a generic fallback.
stage_card_summary() {
  local card_path="$1"
  [[ -n "$card_path" && -f "$card_path" ]] || { printf ''; return 0; }
  local line
  line="$(grep -m1 '^# ' "$card_path" || true)"
  # Drop "# Stage card <id>: " or just "# " prefix, keep the rest.
  if [[ "$line" =~ ^#\ Stage\ card\ [^:]+:\ (.+)$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$line" =~ ^#\ (.+)$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  printf ''
}

# Orchestrator identity from the card metadata. The orchestrator is fixed at
# card-authoring time, so the card is its source of truth (worker and verifier
# are resolved at dispatch and live in state.yaml). Mirrors the parse in
# scripts/aggregate-dashboard.sh.
stage_card_orchestrator() {
  local card_path="$1"
  [[ -n "$card_path" && -f "$card_path" ]] || { printf ''; return 0; }
  grep -E '^- \*\*Orchestrator:\*\*' "$card_path" 2>/dev/null \
    | head -n1 \
    | sed -E 's/^- \*\*Orchestrator:\*\*[[:space:]]*//'
}

# --- Fact ledger ----------------------------------------------------------
#
# memory/facts.jsonl is the repo's typed, append-only fact ledger (docs/
# fact-ledger.md, schemas/fact-ledger.json). The tick is its only automated
# writer, and it writes two things: who verified a stage that landed, and
# which criterion rejected one that did not.
#
# One rule shapes everything below: a ledger write must never change a
# landing. Two consequences follow.
#
# Every line is put through scripts/facts-lint.sh against a temp file before
# the ledger is opened, so the gate that guards the committed ledger is the
# same gate that guards this write. A rejection warns to the controller log
# and returns non-zero, and no caller acts on that return.
#
# Nothing is ever written into repo_root's working tree. A PASS writes into
# the run worktree that is about to be committed, so the fact lands in the
# same commit as the work it describes. A FAIL has no commit to ride, so its
# fact is spooled to state/facts-pending.jsonl -- gitignored, captured by the
# same state commit the tick is about to make, drained into the ledger by the
# next landing. Appending straight into the operator checkout's ledger would
# leave a dirty tracked file, and the next ff-merge of a run branch refuses to
# overwrite one: every later landing would drop to 'awaiting' manual
# integration. A ledger write that costs a landing is the failure this must
# not have.

# Identity recorded against every tick-written fact. The loop, not the model
# behind any one dispatch: the worker and the verifier are named in the fact
# itself, and agent-whoami would report whichever family happened to launch
# the cron.
facts_recorder_identity='phat-controller <phat-controller@local>'

facts_pending_path() { printf '%s\n' "$1/state/facts-pending.jsonl"; }

# The ledger is opt-in per repo. A subscriber with no memory/ directory has
# not adopted it, and a landing is no place to create one.
facts_ledger_enabled() { [[ -d "$1/memory" ]]; }

# Scrub path tokens before bounding prose or appending a fact. Older spooled
# facts belong to their own stage, which may have a different run worktree.
redact_stage_paths() {
  local repo="$1" stage="$2" mode="${3:-text}"
  python3 -c '
import json, os, re, sys
repo, work, mode = sys.argv[1:]
text = sys.stdin.read()
if mode == "fact":
    fact = json.loads(text)
    if fact.get("stage_id"):
        work = repo + "-run-" + fact["stage_id"]

roots = {os.path.expanduser("~"): "~", repo: ".", work: "."}
prefixes = "|".join(map(re.escape, sorted(roots, key=len, reverse=True)))
end = r"(?=$|[\s`\x22\x27,;:)\]}>]|[.!?](?![\w./-]))"
pattern = re.compile(r"(?<![\w./~-])(" + prefixes + r")(?:(/?)" + end + r"|(/))")

def replace(match):
    root = roots[match[1]]
    if match[3]:
        return "~/" if root == "~" else ""
    return root

def redact(value):
    return pattern.sub(replace, value)

if mode == "fact":
    clean = {k: redact(v) if isinstance(v, str) else v for k, v in fact.items()}
    sys.stdout.write(text if clean == fact else json.dumps(clean, ensure_ascii=False, separators=(",", ":")))
elif mode == "refusal":
    # A guard can also report paths outside the checkout, such as a temporary snapshot.
    clean = re.sub(r"(?<![\w./~])/(?!/)[^\s\x22\x27,;:)\]}>]+", "[path]", redact(text))
    sys.stdout.write(" ".join(clean.split())[-512:].strip())
else:
    sys.stdout.write(redact(text))
' "$repo" "$(worktree_path_for_stage "$repo" "$stage")" "$mode"
}

# Collapse a verifier's prose to one bounded line. Same scrub the wip commit
# subject uses, for the same reason: it is going somewhere that cannot hold a
# paragraph.
facts_oneline() {
  printf '%s' "$1" | tr '\r\n\t' '   ' | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//' | cut -c1-200
}

# facts_append <target-file> <json-line> <repo-root> <stage-id>
#
# Validate one fact line and append it. On any failure the target file is not
# opened at all, so a rejected line cannot leave a half-written ledger behind.
facts_append() {
  local target="$1" line="$2" repo="$3" stage="$4"
  line="$(printf '%s' "$line" | redact_stage_paths "$repo" "$stage" fact)" || return 1
  local lint="$script_dir/facts-lint.sh"
  if [[ -z "$target" || -z "$line" ]]; then
    log "facts: refusing to append an empty fact"
    return 1
  fi
  if [[ ! -f "$lint" ]]; then
    log "facts: ${lint} is missing; ${target:-ledger} unchanged"
    return 1
  fi
  local tmp
  tmp="$(mktemp 2>/dev/null || true)"
  if [[ -z "$tmp" ]]; then
    log "facts: mktemp failed; ${target} unchanged"
    return 1
  fi
  if ! printf '%s\n' "$line" > "$tmp"; then
    rm -f "$tmp"
    log "facts: could not stage a fact for validation; ${target} unchanged"
    return 1
  fi
  # A multi-token command travels in an array, expanded quoted (gotcha 12).
  # The bash prefix is the fallback for a lint file that has lost its exec
  # bit, which a stubbed or freshly checked-out tree can do.
  local -a lint_argv=()
  if [[ -x "$lint" ]]; then
    lint_argv=( "$lint" )
  else
    lint_argv=( bash "$lint" )
  fi
  local lint_out lint_rc=0
  lint_out="$("${lint_argv[@]}" "$tmp" 2>&1)" || lint_rc=$?
  rm -f "$tmp"
  if (( lint_rc != 0 )); then
    local why
    why="$(facts_oneline "$lint_out")"
    [[ -n "$why" ]] || why="no reason given"
    log "facts: facts-lint rejected a fact (exit ${lint_rc}): ${why}; ${target} unchanged"
    return 1
  fi
  if ! mkdir -p "$(dirname "$target")" 2>/dev/null; then
    log "facts: cannot create $(dirname "$target"); ${target} unchanged"
    return 1
  fi
  if ! printf '%s\n' "$line" >> "$target"; then
    log "facts: append to ${target} failed"
    return 1
  fi
  return 0
}

# facts_line <subject> <predicate> <object> <source> [stage_id] [run_id] [confidence]
#
# jq builds the object so every value is escaped rather than pasted. The
# optional fields are dropped unless they match the pattern the schema holds
# them to: a malformed stage_id would take the whole fact down at the lint,
# and the fact is worth more than the annotation.
facts_line() {
  local subject="$1" predicate="$2" object="$3" source="$4"
  local stage_id="${5:-}" run_id="${6:-}" confidence="${7:-}"
  [[ "$stage_id" =~ ^[0-9]{2,}[a-z]*-[a-z0-9-]+$ ]] || stage_id=""
  [[ "$run_id" =~ ^run-[0-9]{8}-[0-9]{6}$ ]] || run_id=""
  case "$confidence" in high|medium|low) ;; *) confidence="" ;; esac
  jq -nc \
    --arg subject "$subject" \
    --arg predicate "$predicate" \
    --arg object "$object" \
    --arg source "$source" \
    --arg agent "$facts_recorder_identity" \
    --arg recorded_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg stage_id "$stage_id" \
    --arg run_id "$run_id" \
    --arg confidence "$confidence" \
    '{subject: $subject, predicate: $predicate, object: $object,
      source: $source, agent: $agent, recorded_at: $recorded_at}
     + (if $stage_id == "" then {} else {stage_id: $stage_id} end)
     + (if $run_id == "" then {} else {run_id: $run_id} end)
     + (if $confidence == "" then {} else {confidence: $confidence} end)' 2>/dev/null || true
}

# One stage field out of state.yaml, empty when absent. The inline form of
# this appears half a dozen times above; the ledger callers use it enough to
# name it.
facts_stage_field() {
  local state_yaml="$1" stage_id="$2" field="$3"
  state_json "$state_yaml" 2>/dev/null \
    | jq -r --arg id "$stage_id" --arg f "$field" \
        '.stages[] | select(.id == $id) | .[$f] // empty' 2>/dev/null || true
}

# The object of a failed-criterion fact reads the way docs/fact-ledger.md
# writes it: "acceptance-3: lint accepted a bad line". First FAIL criterion
# wins; a verdict carrying no criteria falls back to its additional findings.
facts_failed_criterion_object() {
  local artefact_abs="$1" object=""
  object="$(jq -r '
    ([.criteria[]? | select(.verdict == "FAIL")
      | "acceptance-\(.id): \(.evidence // .name // "no evidence recorded")"][0])
    // (if (.additional_findings // "") != "" then .additional_findings else "verifier reported FAIL" end)
  ' "$artefact_abs" 2>/dev/null || printf 'verifier reported FAIL')"
  [[ -n "$object" && "$object" != "null" ]] || object="verifier reported FAIL"
  object="$(printf '%s' "$object" | redact_stage_paths "$2" "$3")" || return 1
  facts_oneline "$object"
}

# facts_repair_relation <card-path> <commit-subject> <stage-id>
#
# Print "predicate<TAB>subject<TAB>object<TAB>confidence" when this stage
# names an earlier one it repairs, else nothing. Two forms are read: a card
# metadata line,
#
#     - **Fixes:** 30-effort-flags-ifs-wordsplit
#     - **Supersedes:** 43-alert-worthy-status
#
# and, in the card's objective or the commit subject, a verb immediately
# followed by a stage id. The id has to follow the verb directly. Cards say
# "card 37 fixes two panels" constantly and a ledger line is permanent, so a
# loose match is worse than no match at all. A declared metadata line is
# high confidence; one read out of prose is medium, because the sentence may
# be describing some third card's work rather than this one's.
facts_repair_relation() {
  local card_path="$1" subject_line="$2" stage_id="$3"
  local id_re='[0-9]{2,}[a-z]*-[a-z0-9-]+'
  local declared="" hit="" haystack="$subject_line"

  if [[ -n "$card_path" && -f "$card_path" ]]; then
    declared="$(grep -E '^- \*\*Fixes:\*\*' "$card_path" 2>/dev/null | head -n1 \
      | sed -E 's/^- \*\*Fixes:\*\*[[:space:]]*//' | grep -oE "^$id_re" || true)"
    if [[ -n "$declared" && "$declared" != "$stage_id" ]]; then
      printf 'fixed-by\t%s\t%s\thigh\n' "$declared" "$stage_id"
      return 0
    fi
    declared="$(grep -E '^- \*\*Supersedes:\*\*' "$card_path" 2>/dev/null | head -n1 \
      | sed -E 's/^- \*\*Supersedes:\*\*[[:space:]]*//' | grep -oE "^$id_re" || true)"
    if [[ -n "$declared" && "$declared" != "$stage_id" ]]; then
      printf 'supersedes\t%s\t%s\thigh\n' "$stage_id" "$declared"
      return 0
    fi
    haystack="$haystack
$(awk '/^## Objective/{found=1;next} /^## /{found=0} found' "$card_path" 2>/dev/null || true)"
  fi

  hit="$(printf '%s' "$haystack" | grep -oiE "(fixes|fixed|repairs|closes)[[:space:]]+$id_re" | head -n1 || true)"
  hit="$(printf '%s' "$hit" | grep -oE "$id_re\$" || true)"
  if [[ -n "$hit" && "$hit" != "$stage_id" ]]; then
    printf 'fixed-by\t%s\t%s\tmedium\n' "$hit" "$stage_id"
    return 0
  fi

  hit="$(printf '%s' "$haystack" | grep -oiE "(supersedes|supersede|superseded|replaces)[[:space:]]+$id_re" | head -n1 || true)"
  hit="$(printf '%s' "$hit" | grep -oE "$id_re\$" || true)"
  if [[ -n "$hit" && "$hit" != "$stage_id" ]]; then
    printf 'supersedes\t%s\t%s\tmedium\n' "$stage_id" "$hit"
    return 0
  fi

  printf ''
}

facts_record_measurements() {
  local target="$1" stage_id="$2" run_id="$3" measurements="$4" repo="$5" object
  while IFS= read -r object; do
    [[ -n "$object" ]] || continue
    facts_append "$target" \
      "$(facts_line "$stage_id" measured "$object" state/cost-log.jsonl "$stage_id" "$run_id")" "$repo" "$stage_id" || true
  done <<<"$measurements"
}

# facts_record_landing <commit-dir> <repo-root> <state-yaml> <stage-id>
#                      <verifier-identity> <artefact-rel> <card-path> <commit-subject> <measurements>
#
# Called from inside the landing commit's subshell, after the worker diff is
# staged and before the commit, so everything written here is part of the same
# commit as the work. Any facts an earlier FAIL spooled are drained on the way
# past; the spool is cleared by facts_clear_pending once the commit exists, so
# a commit that never happens does not lose them.
facts_record_landing() {
  local commit_dir="$1" repo_root="$2" state_yaml="$3" stage_id="$4"
  local verifier_identity="$5" artefact_rel="$6" card_path="$7" commit_subject="$8"
  local measurements="${9:-}"
  local ledger="$commit_dir/memory/facts.jsonl"
  local pending run_id source_rel written=0 verdict_facts=false
  facts_ledger_enabled "$commit_dir" && verdict_facts=true
  pending="$(facts_pending_path "$repo_root")"
  run_id="$(facts_stage_field "$state_yaml" "$stage_id" run_id)"
  source_rel="$artefact_rel"
  [[ -n "$source_rel" ]] || source_rel="state/verifiers/${stage_id}.json"

  if [[ -s "$pending" ]]; then
    local queued
    while IFS= read -r queued; do
      [[ -n "$queued" ]] || continue
      if facts_append "$ledger" "$queued" "$repo_root" "$stage_id"; then
        written=$((written + 1))
      fi
    done < "$pending"
  fi

  facts_record_measurements "$ledger" "$stage_id" "$run_id" "$measurements" "$repo_root"
  [[ "$verdict_facts" == true ]] || return 0

  if [[ -n "$verifier_identity" ]]; then
    if facts_append "$ledger" \
        "$(facts_line "$stage_id" verified-by "$verifier_identity" "$source_rel" "$stage_id" "$run_id")" "$repo_root" "$stage_id"; then
      written=$((written + 1))
    fi
  else
    log "stage ${stage_id} PASS: no verifier identity in state.yaml; no verified-by fact recorded"
  fi

  local relation predicate rel_subject rel_object rel_confidence
  relation="$(facts_repair_relation "$card_path" "$commit_subject" "$stage_id")"
  if [[ -n "$relation" ]]; then
    IFS=$'\t' read -r predicate rel_subject rel_object rel_confidence <<<"$relation"
    if facts_append "$ledger" \
        "$(facts_line "$rel_subject" "$predicate" "$rel_object" "$source_rel" "$stage_id" "$run_id" "$rel_confidence")" "$repo_root" "$stage_id"; then
      written=$((written + 1))
    fi
  fi

  log "stage ${stage_id} PASS: ${written} verification and pending fact(s) written to memory/facts.jsonl"
  return 0
}

# Clear the FAIL spool. Only ever called once the landing commit exists, so a
# fact is dropped from the spool because it is in a commit, never because a
# tick read it.
facts_clear_pending() {
  local pending
  pending="$(facts_pending_path "$1")"
  [[ -f "$pending" ]] || return 0
  if [[ -n "${2:-}" ]]; then
    [[ -f "$2.pending" && "$(git hash-object "$pending")" == "$(cat "$2.pending")" ]] || return 0
  fi
  if ! : > "$pending" 2>/dev/null; then
    log "facts: could not clear ${pending}; queued facts may be recorded twice"
    return 1
  fi
  return 0
}

# facts_queue_failed_criterion: a FAIL has no landing commit to ride, so the
# fact is spooled instead. commit_state_branch captures the spool with the
# state commit this tick is about to make, and the next landing drains it into
# the ledger. See the section header for why this does not write the ledger
# directly.
facts_queue_failed_criterion() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" artefact_rel="$4" artefact_abs="$5"
  facts_ledger_enabled "$repo_root" || return 0
  local source_rel object run_id line
  source_rel="$artefact_rel"
  [[ -n "$source_rel" ]] || source_rel="state/verifiers/${stage_id}.json"
  object="$(facts_failed_criterion_object "$artefact_abs" "$repo_root" "$stage_id")"
  run_id="$(facts_stage_field "$state_yaml" "$stage_id" run_id)"
  line="$(facts_line "$stage_id" failed-criterion "$object" "$source_rel" "$stage_id" "$run_id")"
  if facts_append "$(facts_pending_path "$repo_root")" "$line" "$repo_root" "$stage_id"; then
    log "stage ${stage_id} FAIL: queued a failed-criterion fact for the next landing"
    return 0
  fi
  return 1
}

fix_loop_stage() {
  state_json "$1" | jq -r 'first(.stages[]? | select(.fix_loop.state == "open") | .id) // empty'
}

fix_loop_row() {
  state_json "$1" | jq -ce --arg id "$2" '.stages[] | select(.id == $id)'
}

record_attempt_event() {
  local repo="$1" stage="$2" episode="$3" event="$4" fields="$5" suffix="${6:-}"
  local payload
  payload="$(jq -c --arg e "$event" --arg k "$event:$episode$suffix" '. + {event:$e,key:$k}' <<<"$fields")" || return 1
  python3 -B "$script_dir/lib/attempt_ledger.py" append "$repo" "$stage" "$payload"
}

fix_loop_event() {
  record_attempt_event "$@" || { log "attempt ledger: could not record $4 for $2" || true; }
}

# The opening verdict's charge is already in the log. The byte position makes
# the boundary exact even if another charge is written in the same second.
fix_loop_open() {
  local repo="$1" yaml="$2" stage="$3" settings="$4" failures="$5" cap
  cap="$(verifier_attempt_cap_for_stage "$yaml" "$stage")" || return 1
  local opened offset=0 clock_remaining
  opened="$(python3 -c 'from datetime import datetime, timezone; print(datetime.now(timezone.utc).isoformat())')" || return 1
  if [[ -f "$repo/state/cost-log.jsonl" ]]; then
    offset="$(wc -c <"$repo/state/cost-log.jsonl" | tr -d '[:space:]')" || return 1
  fi
  # Some subscriber states lack the schema's clock cache. Its authority is
  # still budget.json, so seed it from the live budget when it is absent.
  clock_remaining="$(jq -er '[(.clock_tick_cap // 0) - (.clock_ticks_used // 0), 0] | max' \
    "$(budget_file "$repo")")" || return 1
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (
    . as $row | ($settings.rounds_limit - (.fixer_round // 0) | if . > 0 then . else 0 end) as $left
    | del(.fix_loop_admission)
    | .fix_loop = ($settings + {state:"open", opened_at:$opened, cost_offset:$offset, spend_tokens:0,
        reason:null, failure_streaks:$failures, prior_verifier_cap:($row |
          {cap:.verifier_attempt_cap, reason:.verifier_attempt_cap_reason})})
    | .verifier_attempt_cap = ($cap + $left)
    | .verifier_attempt_cap_reason = "bounded fix loop"
    | .status = "verifier_failed") | .current_stage = null
    | .clock_tick_budget_remaining //= $clock_remaining' \
    --arg id "$stage" --arg opened "$opened" --argjson offset "$offset" --argjson cap "$cap" \
    --argjson settings "$settings" --argjson failures "$failures" \
    --argjson clock_remaining "$clock_remaining" || return 1
  fix_loop_event "$repo" "$stage" "$opened" fix_loop_opened "$settings"
  log "stage $stage opened a bounded fix loop"
}

fix_loop_spend() {
  local repo="$1" yaml="$2" stage="$3" row="$4" spent offset
  offset="$(jq -er '.fix_loop.cost_offset' <<<"$row")" || return 1
  spent="$(python3 -B "$script_dir/lib/attempt_ledger.py" fix-loop-spend "$repo" "$stage" "$offset")" || return 1
  if [[ "$spent" != "$(jq -r '.fix_loop.spend_tokens' <<<"$row")" ]]; then
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fix_loop.spend_tokens = $spent' \
      --arg id "$stage" --argjson spent "$spent" || return 1
  fi
  printf '%s\n' "$spent"
}

fix_loop_forecast_reason() {
  local repo="$1" yaml="$2" stage="$3" row="$4" spent="$5" offset remaining forecast
  offset="$(jq -er '.fix_loop.cost_offset' <<<"$row")" || return 1
  remaining="$(jq -er --argjson spent "$spent" '.fix_loop.allowance_tokens - $spent' <<<"$row")" || return 1
  forecast="$(python3 -B "$script_dir/lib/attempt_ledger.py" fix-loop-forecast "$repo" "$stage" "$offset" "$remaining")" || return 1
  if jq -e '. != null and .remaining_tokens < .projected_tokens' <<<"$forecast" >/dev/null; then
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fix_loop.forecast = $forecast' \
      --arg id "$stage" --argjson forecast "$forecast" || return 1
    echo forecast
  fi
}

fix_loop_record_refusal() {
  local repo="$1" stage="$2" diagnostic="$3" fallback="$4" refusal
  refusal="$(printf '%s' "$diagnostic" | redact_stage_paths "$repo" "$stage" refusal)" || refusal=""
  state_apply_json "$repo/state/state.yaml" '(.stages[] | select(.id == $id)).fix_loop.refusal = $refusal' \
    --arg id "$stage" --arg refusal "${refusal:-$fallback}"
}

fix_loop_spawn_fixer() {
  local repo="$1" stage="$2" prior_pid diagnostic rc=0
  prior_pid="$(fix_loop_row "$repo/state/state.yaml" "$stage" | jq -r '.fixer_pid // empty')" || prior_pid=unknown
  diagnostic="$(pc_fix_locked "$@" 2>&1)" || rc=$?
  if (( rc != 0 && rc != 75 )); then
    fix_loop_record_refusal "$repo" "$stage" "$diagnostic" "fix exited $rc" || return 1
    return "$rc"
  fi
  [[ -z "$diagnostic" ]] || printf '%s\n' "$diagnostic" >&2
  (( rc == 0 )) || return "$rc"
  if [[ "$prior_pid" != unknown ]] && fix_loop_row "$repo/state/state.yaml" "$stage" |
    jq -e --arg prior "$prior_pid" '.fixer_pid != null and (.fixer_pid | tostring) != $prior' >/dev/null; then
    budget_dispatch_started "$repo" "$stage" fixer
  fi
}

# A ruling can cite a subset of the failures. Read the whole report bound
# to the collected decision, including when a later fire resumes the hand-off.
fix_loop_environment_reverify() {
  local repo="$1" stage="$2" card
  card="$(stage_card_for_id "$repo" "$stage")" || return 1
  python3 -B - "$script_dir/lib" "$repo" "$stage" "$card" <<'PY'
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, sys.argv[1])
from reassessment import (check_referee_decision, checked_archive, contents, git,
                          read_episode, receipt_path, stage_state)
from referee import plain_path, round_path

repo, stage, card = Path(sys.argv[2]).resolve(), sys.argv[3], Path(sys.argv[4]).resolve()
try:
    state, row = stage_state(repo, stage)
    folder = round_path(repo, stage, row["referee_round"])
    decision = contents(plain_path(folder, "decision.json"))
    if decision["referee"]["kind"] != "reverify":
        sys.exit(1)
    binding, _, raw = read_episode(repo, stage, row, receipt_path(repo, stage, row))
    if decision["episode"] != binding or decision["candidate"] != binding["preserved"]:
        sys.exit(1)
    previous = row.get("reassessment")
    if previous:
        previous_card = (checked_archive(repo, stage, previous) / "card.md").read_text()
    else:
        previous_card = git(repo, "show", row["dispatch_base_tip"] + ":" + str(card.relative_to(repo))).decode()
    check_referee_decision(repo, stage, card, state, row, decision, previous_card, card.read_text())
    report = json.loads(raw)
    criteria = report["criteria"]
    if report["stage_id"] != stage or report["overall"] != "FAIL" or not isinstance(criteria, list):
        sys.exit(1)
    failures = [c for c in criteria if c["verdict"] != "PASS"]
    environment_only = failures and all(c["verdict"] == "FAIL" and c["failure_class"] == "environment"
                                        for c in failures)
    sys.exit(0 if environment_only else 1)
except (KeyError, OSError, TypeError, ValueError, RecursionError, subprocess.CalledProcessError):
    sys.exit(1)
PY
}

# Opening classification and decisions inside an open loop share this
# referee hand-off.
fix_loop_referee_handoff() {
  local repo="$1" stage="$2" trigger="$3" yaml="$1/state/state.yaml" row result next path spent reason rc=0
  local pc_tick_repair=true
  local -x AUTOMETTA_REPAIR_SESSION=autometta-tick AUTOMETTA_ACTOR=autometta-tick
  if ! declare -F pc_referee_locked >/dev/null; then
    source "$script_dir/phat-controller.sh" --tick-repair-library
  fi
  row="$(fix_loop_row "$yaml" "$stage")" || { echo park; return; }
  # Resume an interrupted close without trying the same terminal refusal again.
  if jq -e '.fix_loop.reassessment_refused' <<<"$row" >/dev/null; then echo park; return; fi
  next="$(jq -r '.fix_loop.referee_next // empty' <<<"$row")"
  if [[ -z "$next" ]]; then
    result="$(pc_referee_locked "$repo" "$stage" "$trigger" "$repo/state/verifiers/$stage.json")" || rc=$?
    case "$(jq -r '.status // empty' <<<"$result")" in
      dispatched)
        if (( rc == 0 )); then budget_dispatch_started "$repo" "$stage" referee; fi
        echo open; return ;;
      running) echo open; return ;;
      ruled) next="$(jq -r .next <<<"$result")" ;;
      refused)
        if jq -e '.referee_pid != null and .fix_loop.state == "open"' <<<"$row" >/dev/null; then
          reason="$(jq -r '.reason // empty' <<<"$result")"
          fix_loop_record_refusal "$repo" "$stage" "$reason" "referee exited $rc" || return 1
        fi
        echo park; return ;;
      *) echo park; return ;;
    esac
    [[ "$next" == reassess || "$next" == fix ]] || { echo park; return; }
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fix_loop.referee_next = $next' \
      --arg id "$stage" --arg next "$next" || { echo park; return; }
    row="$(fix_loop_row "$yaml" "$stage")" || { echo park; return; }
  fi
  spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || { echo park; return; }
  if jq -e --argjson spent "$spent" '$spent >= .fix_loop.allowance_tokens' <<<"$row" >/dev/null; then
    echo allowance; return
  fi
  if [[ "$next" == reassess ]] && fix_loop_environment_reverify "$repo" "$stage"; then
    echo environment-reverify; return
  fi
  path="$repo/state/uat/$stage/referee/$(jq -r .referee_round <<<"$row")"
  if [[ "$next" == fix ]]; then
    jq -e '(.fixer_round // 0) < .fix_loop.rounds_limit' <<<"$row" >/dev/null || { echo park; return; }
    reason="$(fix_loop_forecast_reason "$repo" "$yaml" "$stage" "$row" "$spent")" || { echo park; return; }
    if [[ -n "$reason" ]]; then
      echo "$reason"; return
    fi
    if ! pc_fixer_dispatch_gate "$repo" "$yaml" "$stage" >&2; then
      if [[ "${start_tick_kind:-work}" == idle ]]; then
        echo held
      else
        echo open
      fi
      return
    fi
  fi
  python3 -B "$script_dir/lib/repair_activity.py" tick-claim "$repo" "$stage" >&2 || { echo open; return; }
  rc=0
  if [[ "$next" == reassess ]]; then
    local diagnostic decision="$path/decision.json"
    diagnostic="$(pc_reassessment_locked reassess "$repo" "$stage" "$decision" 2>&1)" || rc=$?
    [[ -z "$diagnostic" ]] || printf '%s\n' "$diagnostic" >&2
    local refused=false
    if (( rc != 0 && rc != 75 )) &&
       jq -e --argjson row "$row" '.referee.kind == "amend" and .referee.round == $row.referee_round
         and $row.referee_authority == "decide-and-flag"' "$decision" >/dev/null; then
      reason="$(printf '%s' "$diagnostic" | redact_stage_paths "$repo" "$stage" refusal)" || reason=""
      # Keep referee_next until close so the next fire can finish the transfer.
      state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fix_loop.reassessment_refused =
        {decision:$decision, reason:$reason}' --arg id "$stage" --arg decision "${decision#"$repo"/}" \
        --arg reason "${reason:-reassessment exited $rc}" || log "could not record reassessment refusal for $stage"
      refused=true
    fi
    python3 -B "$script_dir/lib/repair_activity.py" tick-release "$repo" "$stage" >&2 || { echo park; return; }
    if [[ "$refused" == true ]]; then echo park; return; fi
  else
    fix_loop_spawn_fixer "$repo" "$stage" "$path/brief.md" >&2 || rc=$?
  fi
  if (( rc == 75 )); then echo open; return; fi
  state_apply_json "$yaml" 'del((.stages[] | select(.id == $id)).fix_loop.referee_next)' --arg id "$stage" || { echo park; return; }
  if (( rc == 0 )); then echo open; else echo park; fi
}

fix_loop_close() {
  local repo="$1" yaml="$2" stage="$3" reason="$4" spent="$5" row opened rounds refusal
  case "$reason" in
    passed|allowance|forecast|rounds-spent|no-progress|class|dispute|blocked|no-envelope|fixer-timeout|fix-refused|repeated-refusals|environment-reverify) ;;
    *) log "invalid fix loop stop reason for $stage: $reason"; return 1 ;;
  esac
  row="$(fix_loop_row "$yaml" "$stage")" || return 1
  opened="$(jq -r '.fix_loop | select(.state == "open") | .opened_at' <<<"$row")" || return 1
  [[ -n "$opened" ]] || return 0
  rounds="$(jq -r '.fixer_round // 0' <<<"$row")" || return 1
  # Only a terminal collection counts. A later ruling or repair refusal takes precedence.
  refusal="$(jq -r --arg reason "$reason" '.fix_loop |
    if $reason == "passed" then empty
    else .refusal // (.collection | select(.outcome == "refused") | .reason // empty) end' <<<"$row")" || return 1
  state_apply_json "$yaml" '
    (.stages[] | select(.id == $id)) |= (
      .fix_loop |= (.state = "closed" | .reason = $reason | .spend_tokens = $spent
        | if $refusal == "" then del(.refusal) else .refusal = $refusal end
        | del(.collection, .refused_round, .fixer_timed_out, .failure_streaks, .referee_next, .reassessment_refused)
        | if $reason == "forecast" then . else del(.forecast) end)
      | if $reason == "passed" then . else .status = "verifier_failed" end)
    | if .current_stage == $id and $reason != "passed" then .current_stage = null else . end' \
    --arg id "$stage" --arg reason "$reason" --argjson spent "$spent" --arg refusal "$refusal" || return 1
  python3 -B "$script_dir/lib/repair_activity.py" tick-release "$repo" "$stage" ||
    log "fix loop: could not release the tick's claim on $stage" || true
  if [[ "$reason" != passed ]]; then
    stage_record_failure "$repo" "$yaml" "$stage" || return 1
  fi
  fix_loop_event "$repo" "$stage" "$opened" fix_loop_closed \
    "$(jq -c --arg reason "$reason" --argjson rounds "$rounds" --argjson spend "$spent" --arg refusal "$refusal" \
      '{reason:$reason, rounds:$rounds, spend_tokens:$spend}
        + (.fix_loop | {reassessment_refused, refusal:($refusal | select(length > 0) // null)} | map_values(values))
        + (if $reason == "forecast" then {forecast:.fix_loop.forecast} else {} end)' <<<"$row")"
  log "stage $stage closed its fix loop: $reason ($rounds rounds, $spent tokens)${refusal:+: $refusal}"
}

# Rounds spent bars another fixer. A fixed final round still needs its
# verifier, so callers checking a candidate pass false for the round bound.
fix_loop_stop_reason() {
  local row="$1" spent="$2" check_rounds="$3" outcome="${4:-}"
  jq -r --argjson spent "$spent" --argjson rounds "$check_rounds" --arg outcome "$outcome" '
    if $spent >= .fix_loop.allowance_tokens then "allowance"
    elif $outcome == "not-judged" then "class"
    elif $rounds and (.fixer_round // 0) >= .fix_loop.rounds_limit then "rounds-spent"
    elif $outcome != "fixed" and any(.fix_loop.failure_streaks[]?; . >= 3) then "no-progress"
    elif $outcome == "class" or $outcome == "dispute" or $outcome == "blocked" then $outcome
    elif $outcome == "none" then
      if .fix_loop.collection.timed_out then "fixer-timeout" else "no-envelope" end
    elif $outcome == "refused" and .fix_loop.refused_round != null and .fix_loop.refused_round < .fixer_round
      then "repeated-refusals"
    else $outcome | select(. != "fixed" and . != "refused")
    end' <<<"$row"
}

fix_loop_stop() {
  local repo="$1" yaml="$2" stage="$3" reason="$4" spent="$5"
  case "$reason" in
    class|dispute|no-progress|rounds-spent)
      local handoff row
      handoff="$(fix_loop_referee_handoff "$repo" "$stage" "$reason")"
      case "$handoff" in
        held) start_tick_kind=idle; return 0 ;;
        open) return 0 ;;
        allowance|forecast|environment-reverify) reason="$handoff" ;;
      esac
      row="$(fix_loop_row "$yaml" "$stage")" || return 1
      spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || return 1
      ;;
  esac
  fix_loop_close "$repo" "$yaml" "$stage" "$reason" "$spent"
}

fix_loop_record_decline() {
  local repo="$1" yaml="$2" stage="$3" rule="$4" detail="$5" unclassified="${6:-[]}"
  detail="$(printf '%s' "$detail" | redact_stage_paths "$repo" "$stage")" || return 1
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (
      .fix_loop_admission = {decided_at:$now, rule:$rule,
        detail:($detail | gsub("\\s+"; " ") | gsub("^ | $"; "") | .[:240]), unclassified:$ids}
      | if $rule == "referee-declined" and .fix_loop.state == null then del(.fix_loop) else . end)' \
    --arg id "$stage" --arg rule "$rule" --arg detail "$detail" \
    --argjson ids "$unclassified" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}

tick_card_conflict_detail() {
  local repo="$1" artefact="$2" row="$3" recorded digest
  recorded="$(jq -cer --arg artefact "${artefact#"$repo"/}" '
    ((.verifier_attempts // 0 | tostring) + ":" + (.verifier_started_at // "")) as $dispatch
    | .verifier_completed_receipt
    | select(.dispatch == $dispatch and .artefact == $artefact and (.card_conflict | strings | length > 0))
    ' <<<"$row")" || return 1
  digest="$(shasum -a 256 <"$artefact" | awk '{print $1}')" || return 1
  jq -er --arg digest "$digest" 'select(.sha256 == $digest) | .card_conflict' <<<"$recorded"
}

# Returns 1 when the ordinary FAIL path should count the verdict, or 75
# when recovery remains to be decided after a pause.
fix_loop_on_fail() {
  local repo="$1" yaml="$2" stage="$3" artefact="$4" manifest="$5"
  local paused="${6:-false}" card_conflict
  local row phase findings implementation failures card declared='[]' settings spent reason fallback=""
  row="$(fix_loop_row "$yaml" "$stage")" || return 2
  phase="$(jq -r '.fix_loop.state // ""' <<<"$row")" || return 2
  [[ "$phase" != closed ]] || return 1
  [[ "$phase" != open || "$paused" != true ]] || return 75
  if [[ "$phase" != open ]] && card_conflict="$(tick_card_conflict_detail "$repo" "$artefact" "$row")"; then
    fix_loop_record_decline "$repo" "$yaml" "$stage" card-conflict "$card_conflict" || return 2
    return 1
  fi
  card="$(stage_card_for_id "$repo" "$stage" "$manifest")"
  if jq -e 'any(.criteria[]?; .verdict == "OPERATOR")' "$artefact" >/dev/null 2>&1; then
    declared="$(python3 -B "$script_dir/lib/reassessment.py" operator-criteria "$card")" || return 2
  fi
  findings="$(jq -ce --argjson declared "$declared" '
    def classified: .failure_class | IN("implementation","oracle","card","environment");
    def declared_operator: .verdict == "OPERATOR" and (.id as $id | any($declared[]; . == $id or tonumber == $id));
    def not_judged: .verdict | IN("NOT JUDGED","OPERATOR");
    select(.overall == "FAIL") | (.criteria | type == "array") as $has_list |
    [.criteria[]? | select(.verdict != "PASS" and (declared_operator | not))] |
    any(.[]; not_judged) as $blocked |
    {implementation:(length > 0 and all(.[]; .verdict == "FAIL" and .failure_class == "implementation")),
     not_judged:$blocked,
     classed:($blocked or (all(.[]; .verdict == "FAIL" and classified)
       and any(.[]; .failure_class | IN("oracle","card","environment")))),
     unclassified:([.[] | select($has_list and .verdict == "FAIL" and (classified | not)) | .id]),
     ids:([.[] | select(not_judged | not) | .id | select(. != null) | tostring] | unique)}' "$artefact" 2>/dev/null)" ||
    findings='{"implementation":false,"ids":[]}'
  implementation="$(jq -r .implementation <<<"$findings")"
  failures="$(jq -nc --argjson row "$row" --argjson findings "$findings" '
    reduce $findings.ids[] as $id ({}; .[$id] = (($row.fix_loop.failure_streaks[$id] // 0) + 1))')" || return 2
  if [[ "$phase" != open ]]; then
    if [[ "$implementation" != true ]] && ! jq -e '.classed' <<<"$findings" >/dev/null; then
      if jq -e '(.unclassified | length) > 0' <<<"$findings" >/dev/null; then
        local unclassified
        unclassified="$(jq -c '[.unclassified[] | values | tostring] | unique' <<<"$findings")" || return 2
        fix_loop_record_decline "$repo" "$yaml" "$stage" unclassified "A failed criterion lacks a valid failure_class." "$unclassified" || return 2
      else
        fix_loop_record_decline "$repo" "$yaml" "$stage" malformed-verdict "Expected an overall FAIL with a readable list of failed criteria." || return 2
      fi
      return 1
    fi
    if [[ ! -f "$card" ]]; then
      log "fix loop for $stage: missing stage card"
      fix_loop_record_decline "$repo" "$yaml" "$stage" card-missing "The stage card could not be found." || return 2
      return 1
    fi
    if ! settings="$(python3 -B "$script_dir/lib/reassessment.py" fix-loop-settings "$card" 2>&1)"; then
      log "fix loop for $stage: $settings"
      fix_loop_record_decline "$repo" "$yaml" "$stage" settings-invalid "$settings" || return 2
      return 1
    fi
    if ! jq -e '.rounds_limit > 0' <<<"$settings" >/dev/null; then
      fix_loop_record_decline "$repo" "$yaml" "$stage" ceiling-zero "The card allows zero fix rounds on this attempt." || return 2
      return 1
    fi
    [[ "$paused" != true ]] || return 75
    if [[ "$implementation" != true ]]; then
      # Admission needs the preserved FAIL. Publish the loop and raise the
      # cap only once the referee starts, before a later fire can collect it.
      state_apply_json "$yaml" '(.stages[] | select(.id == $id)).status = "verifier_failed"' \
        --arg id "$stage" || return 2
      if [[ "$(fix_loop_referee_handoff "$repo" "$stage" class)" != open ]]; then
        fix_loop_record_decline "$repo" "$yaml" "$stage" referee-declined "The class hand-off to the referee did not open." || return 2
        return 1
      fi
      fix_loop_open "$repo" "$yaml" "$stage" "$settings" "$failures" || return 2
      return 0
    fi
    fix_loop_open "$repo" "$yaml" "$stage" "$settings" "$failures" || return 2
  else
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (
      .fix_loop.failure_streaks = $failures | .status = "verifier_failed") | .current_stage = null' \
      --arg id "$stage" --argjson failures "$failures" || return 2
    if jq -e '.not_judged' <<<"$findings" >/dev/null; then
      fallback=not-judged
    elif [[ "$implementation" != true ]]; then
      fallback=class
    fi
  fi
  row="$(fix_loop_row "$yaml" "$stage")" || return 2
  spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || return 2
  reason="$(fix_loop_stop_reason "$row" "$spent" true "$fallback")" || return 2
  if [[ -n "$reason" ]]; then
    fix_loop_stop "$repo" "$yaml" "$stage" "$reason" "$spent" || return 2
  fi
  return 0
}

fix_loop_stop_between_verdicts() {
  local repo="$1" yaml="$2" stage="$3" reason="$4" spent="$5"
  fix_loop_stop "$repo" "$yaml" "$stage" "$reason" "$spent" || return 1
  resolve_verdict_order "$yaml" "$stage"
}

fix_loop_verifier_stopped() {
  local repo="$1" yaml="$2" stage="$3" fallback="$4" row spent reason check_rounds=false
  row="$(fix_loop_row "$yaml" "$stage")" || return 1
  [[ "$(jq -r '.fix_loop.state // ""' <<<"$row")" == open ]] || return 0
  spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || return 1
  [[ "$fallback" != none ]] || check_rounds=true
  reason="$(fix_loop_stop_reason "$row" "$spent" "$check_rounds" "$fallback")" || return 1
  fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" "$reason" "$spent"
}

supervise_worker_clock() {
  local repo_root="$1" state_yaml="$2" current_stage="$3" manifest_path="$4" worker_pid="$5" started_at="$6"
  local silence_limit silence_seconds=""
  silence_limit="$(dispatch_silence_limit_seconds)"
  if (( silence_limit > 0 )) \
     && [[ -n "${worker_pid:-}" ]] && kill -0 "$worker_pid" 2>/dev/null; then
    silence_seconds="$(dispatch_silence_seconds "$repo_root" "$worker_pid")"
  fi
  if [[ -n "$silence_seconds" ]] && (( silence_seconds > silence_limit )); then
    terminate_process_tree "$worker_pid"
    account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" worker aborted tick
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)).status = "stalled" | if .current_stage == $id then .current_stage = null else . end' \
      --arg id "$current_stage"
    preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" \
      "worker silent for ${silence_seconds}s (limit ${silence_limit}s)" "stalled" || true
    pipeline_after_member_failure "$state_yaml" "$current_stage"
    stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
    log "stage ${current_stage} stalled: worker ${worker_pid} silent for ${silence_seconds}s, no log or transcript write (limit ${silence_limit}s)"
    worker_clock_stalled=true
    return 0
  fi

  if [[ -n "$started_at" ]]; then
    local card_path budget_seconds grace_seconds stall_threshold started_epoch now_epoch elapsed wall_elapsed paused_elapsed
    card_path="$(stage_card_for_id "$repo_root" "$current_stage" "$manifest_path")"
    if [[ -n "$card_path" ]]; then
      budget_seconds="$(worker_budget_seconds_from_card "$card_path")"
    else
      log "warning: stage card missing for ${current_stage}, defaulting worker wall-clock budget to 600 seconds"
      budget_seconds=600
    fi
    grace_seconds=$((budget_seconds / 2))
    stall_threshold=$((budget_seconds + grace_seconds))
    if started_epoch="$(stage_started_epoch "$started_at" 2>/dev/null)"; then
      now_epoch="$(date -u +%s)"
      wall_elapsed=$((now_epoch - started_epoch))
      IFS=$'\t' read -r elapsed paused_elapsed < <(
        stage_stall_elapsed_seconds "$repo_root" "$started_epoch" "$now_epoch"
      )
      if (( elapsed > stall_threshold )); then
        if [[ -n "${worker_pid:-}" ]]; then
          terminate_process_tree "$worker_pid"
        fi
        account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" worker aborted tick
        state_apply_json "$state_yaml" \
          '(.stages[] | select(.id == $id)).status = "stalled" | if .current_stage == $id then .current_stage = null else . end' \
          --arg id "$current_stage"
        preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" \
          "wall-clock stall after ${elapsed}s (budget ${budget_seconds}s + 50% grace)" "stalled" || true
        pipeline_after_member_failure "$state_yaml" "$current_stage"
        stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
        if (( paused_elapsed > 0 )); then
          log "stage ${current_stage} stalled after ${elapsed}s active (${wall_elapsed}s wall, ${paused_elapsed}s paused; budget ${budget_seconds}s + 50% grace), marked stalled"
        else
          log "stage ${current_stage} stalled after ${elapsed}s (budget ${budget_seconds}s + 50% grace), marked stalled"
        fi
        worker_clock_stalled=true
        return 0
      fi
    else
      log "warning: invalid started_at for ${current_stage}, skipping stall check"
    fi
  fi
}

fix_loop_drive() {
  local repo="$1" yaml="$2" stage="$3" row="$4" manifest="$5"
  local claim="$script_dir/lib/repair_activity.py" pid round opened spent reason outcome rc=0
  local timed_out started card seconds
  local pc_tick_repair=true
  local -x AUTOMETTA_REPAIR_SESSION=autometta-tick AUTOMETTA_ACTOR=autometta-tick
  # Load the shared cores without re-sourcing tick.sh or resetting its quota
  # read. The repo lock already belongs to this fire.
  if ! declare -F pc_fix_locked >/dev/null; then
    source "$script_dir/phat-controller.sh" --tick-repair-library
  fi
  if jq -e '.referee_pid or .fix_loop.referee_next' <<<"$row" >/dev/null; then
    reason="$(jq -er .referee_trigger <<<"$row")" || return 1
    spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || return 1
    fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" "$reason" "$spent"
    return
  fi
  pid="$(jq -r '.fixer_pid // empty' <<<"$row")"
  if [[ -z "$pid" ]]; then
    python3 -B "$claim" tick-claim "$repo" "$stage" probe || return 0
  fi
  if [[ -n "$pid" ]]; then
    python3 -B "$claim" tick-claim "$repo" "$stage" collect || return 0
    timed_out="$(jq -r '.fix_loop.fixer_timed_out // false' <<<"$row")"
    if kill -0 "$pid" 2>/dev/null; then
      card="$(stage_card_for_id "$repo" "$stage" "$manifest")"
      seconds="$(worker_budget_seconds_from_card "$card")" || return 1
      started="$(stage_started_epoch "$(jq -r '.fixer_started_at' <<<"$row")")" || return 1
      if (( $(date +%s) <= started + seconds + 30 * 60 )); then
        return 0
      fi
      state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fix_loop.fixer_timed_out = true' --arg id "$stage" || return 1
      timed_out=true
      terminate_process_tree "$pid"
      if kill -0 "$pid" 2>/dev/null; then
        return 0
      fi
    fi
    pc_fix_collect_locked "$repo" "$stage" "$timed_out" || return 1
    row="$(fix_loop_row "$yaml" "$stage")" || return 1
  fi

  outcome="$(jq -r '.fix_loop.collection.outcome // ""' <<<"$row")"
  if [[ -n "$outcome" ]]; then
    round="$(jq -er '.fixer_round' <<<"$row")" || return 1
    opened="$(jq -er '.fix_loop.opened_at' <<<"$row")" || return 1
    python3 -B "$claim" tick-release "$repo" "$stage" || return 1
    fix_loop_event "$repo" "$stage" "$opened" fix_collected \
      "$(jq -c '{round:.fixer_round} + (.fix_loop.collection | {outcome,candidate,reason,envelope})' <<<"$row")" ":$round"
  fi
  spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || return 1
  if [[ -n "$outcome" ]]; then
    local check_rounds=true
    [[ "$outcome" != fixed ]] || check_rounds=false
    reason="$(fix_loop_stop_reason "$row" "$spent" "$check_rounds" "$outcome")" || return 1
    # A referee hand-off can continue the loop. Remember the first refusal
    # until a different outcome breaks the sequence, even across a hold.
    if jq -e '(.fix_loop.collection.outcome == "refused") != (.fix_loop.refused_round != null)' <<<"$row" >/dev/null; then
      state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (
        if .fix_loop.collection.outcome == "refused" then .fix_loop.refused_round = .fixer_round
        else del(.fix_loop.refused_round) end)' --arg id "$stage" || return 1
    fi
    if [[ -n "$reason" ]]; then
      fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" "$reason" "$spent"
    elif [[ "$outcome" == fixed ]]; then
      # Check for chat ownership before arming a candidate held across fires.
      python3 -B "$claim" tick-claim "$repo" "$stage" || return 0
      local diagnostic
      diagnostic="$(pc_reassessment_locked reassess "$repo" "$stage" "$repo/state/uat/$stage/fix/$round/decision.json" 2>&1)" || rc=$?
      python3 -B "$claim" tick-release "$repo" "$stage" || return 1
      if (( rc != 0 && rc != 75 )); then
        fix_loop_record_refusal "$repo" "$stage" "$diagnostic" "reassessment exited $rc" || return 1
        fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" fix-refused "$spent"
      elif [[ -n "$diagnostic" ]]; then
        printf '%s\n' "$diagnostic" >&2
      fi
    else
      state_apply_json "$yaml" 'del((.stages[] | select(.id == $id)).fix_loop.collection)' --arg id "$stage"
    fi
    return
  fi

  reason="$(fix_loop_stop_reason "$row" "$spent" true)" || return 1
  if [[ -n "$reason" ]]; then
    fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" "$reason" "$spent"
    return
  fi
  reason="$(fix_loop_forecast_reason "$repo" "$yaml" "$stage" "$row" "$spent")" || return 1
  if [[ -n "$reason" ]]; then
    fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" "$reason" "$spent"
    return
  fi
  pc_fixer_dispatch_gate "$repo" "$yaml" "$stage" || return 0
  python3 -B "$claim" tick-claim "$repo" "$stage" || return 0
  fix_loop_spawn_fixer "$repo" "$stage" >/dev/null || rc=$?
  if (( rc != 0 )); then
    python3 -B "$claim" tick-release "$repo" "$stage" || return 1
    (( rc != 75 )) || return 0
    fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" fix-refused "$spent"
  fi
}

# Decide what to do with a verifier artefact: commit-on-PASS or
# mark-verifier_failed-on-FAIL. Treats a missing / malformed 'overall'
# field as FAIL (fail-safe). The working tree on the operator branch
# is the source of truth for the worker's diff; we commit the non-state
# changes with the worker as --author and the verifier as Co-Authored-By.
#
# Backward-compat: if a worker on the old prompt has already
# self-committed (clean working tree on a PASS artefact), log a
# deprecated-path warning and mark the stage completed without
# erroring.
_process_verifier_artefact() {
  local repo_root="$1"
  local state_yaml="$2"
  local stage_id="$3"
  local artefact_rel="$4"
  local manifest_path="$5"
  local operator_criteria="${6:-[]}"
  local paused="${7:-false}"
  local artefact_abs="$repo_root/$artefact_rel"
  stacked_refuse_snapshot "$state_yaml" "$stage_id" "verifier landing" || return 1

  local tree_guard_rc=0 overall landing="" resumed_tip="" guard_result
  overall="$(jq -r '.overall // empty' "$artefact_abs" 2>/dev/null || true)"
  guard_result="$(guard_verifier_tree "$repo_root" "$state_yaml" "$stage_id" consume "$overall")" || tree_guard_rc=$?
  case "$tree_guard_rc" in
    0) ;;
    3)
      landing="${guard_result%%$'\n'*}"
      if [[ "$guard_result" != "$landing" ]]; then resumed_tip="${guard_result#*$'\n'}"; fi
      ;;
    1) return 0 ;;
    *) return 1 ;;
  esac

  if [[ "$overall" != "PASS" && "$overall" != "FAIL" ]]; then
    log "verifier artefact for ${stage_id} has missing or malformed 'overall' field (got '${overall}'); treating as FAIL"
    overall="FAIL"
  fi

  if [[ "$overall" == "FAIL" ]]; then
    local loop_rc=0
    # A paused admission may defer settlement. A preservation commit now
    # would move HEAD before the next comparison with the verifier's record.
    if [[ "$paused" == true && "$tree_guard_rc" == 3 ]]; then
      fix_loop_on_fail "$repo_root" "$state_yaml" "$stage_id" "$artefact_abs" "$manifest_path" "$paused" || loop_rc=$?
      (( loop_rc != 75 )) || return 75
      preserve_failed_work "$repo_root" "$state_yaml" "$stage_id" "$artefact_abs" || true
    else
      preserve_failed_work "$repo_root" "$state_yaml" "$stage_id" "$artefact_abs" || true
      fix_loop_on_fail "$repo_root" "$state_yaml" "$stage_id" "$artefact_abs" "$manifest_path" "$paused" || loop_rc=$?
    fi
    (( loop_rc != 75 )) || return 75
    if ! jq -e 'any(.criteria[]?; .verdict | IN("NOT JUDGED","OPERATOR"))
        and all(.criteria[]?; .verdict != "FAIL")' "$artefact_abs" >/dev/null 2>&1; then
      facts_queue_failed_criterion "$repo_root" "$state_yaml" "$stage_id" "$artefact_rel" "$artefact_abs" || true
    fi
    case "$loop_rc" in
      1)
        state_apply_json "$state_yaml" \
          '(.stages[] | select(.id == $id)).status = "verifier_failed"
           | if .current_stage == $id then .current_stage = null else . end' \
          --arg id "$stage_id" || return 1
        local reassessment_archive
        reassessment_archive="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '
          .stages[] | select(.id == $id and .failure_counted == true)
          | .reassessment | select(type == "object" and (has("fixer_round") | not))
          | .archive // empty')" || return 1
        if [[ -n "$reassessment_archive" ]] &&
          jq -e '(.consecutive_failures // 0) > 0' "$(budget_file "$repo_root")" >/dev/null &&
          jq -e '.route | IN("evidence", "oracle")' "$repo_root/$reassessment_archive/decision.json" >/dev/null 2>&1; then
          log "stage ${stage_id} failed reassessment was already counted"
        else
          stage_record_failure "$repo_root" "$state_yaml" "$stage_id" || return 1
        fi
        ;;
      0) ;;
      *) return 1 ;;
    esac
    log "stage ${stage_id} verifier reported FAIL; preserved work is pinned when available and the run worktree remains for review (status=verifier_failed)"
    return 0
  fi

  local loop_row loop_spent
  loop_row="$(fix_loop_row "$state_yaml" "$stage_id")" || return 1
  if jq -e 'has("fix_loop_admission")' <<<"$loop_row" >/dev/null; then
    state_apply_json "$state_yaml" 'del((.stages[] | select(.id == $id)).fix_loop_admission)' \
      --arg id "$stage_id" || return 1
  fi
  if [[ "$(jq -r '.fix_loop.state // ""' <<<"$loop_row")" == open ]]; then
    loop_spent="$(fix_loop_spend "$repo_root" "$state_yaml" "$stage_id" "$loop_row")" ||
      loop_spent="$(jq -r '.fix_loop.spend_tokens' <<<"$loop_row")"
    fix_loop_close "$repo_root" "$state_yaml" "$stage_id" passed "$loop_spent" || return 1
  fi

  # PASS path. Stage non-state changes and commit them on the stage's run
  # branch, inside its worktree if one is standing (worktree-per-run
  # dispatch), falling back to repo_root's checked-out branch for a stage
  # dispatched before this feature landed (deprecated path). Commit author
  # is the worker, with the orchestrator and verifier as role-named
  # Co-Authored-By lines and Autometta-Orchestrator / -Worker / -Verifier
  # role trailers. The state-branch commit that follows handles state/ files
  # in repo_root, which are shared with the worktree via a symlink.
  local worker_identity verifier_identity orchestrator_identity summary commit_subject card_path
  worker_identity="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .worker // empty')"
  verifier_identity="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .verifier // empty')"
  card_path="$(stage_card_for_id "$repo_root" "$stage_id" "$manifest_path")"
  orchestrator_identity="$(stage_card_orchestrator "$card_path")"
  summary="$(stage_card_summary "$card_path")"
  if [[ -z "$summary" ]]; then
    summary="worker output accepted"
  fi
  commit_subject="$(printf '%s: %s' "$stage_id" "$summary" | redact_stage_paths "$repo_root" "$stage_id")" || return 1

  local base_branch work_dir
  base_branch="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '.stages[] | select(.id == $id) | .base_branch // empty')"
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  local commit_dir="$repo_root"
  if [[ -n "$base_branch" && -d "$work_dir" ]]; then
    commit_dir="$work_dir"
  elif [[ -n "$(pipeline_order_link "$state_yaml" "$stage_id" | jq -r '.head // empty' || true)" ]]; then
    # The deprecated repo_root commit moves whatever branch is checked out
    # there, past the order link and with any operator file beside it. A
    # linked tail stalls instead; nothing is staged or committed.
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)).status = "stalled"
       | (.stages[] | select(.id == $id)).stall_marker = "pipeline-tail-run-worktree-missing"
       | .current_stage = null' --arg id "$stage_id"
    stage_record_failure "$repo_root" "$state_yaml" "$stage_id"
    log "stage ${stage_id} PASS but its run worktree ${work_dir} is missing and it carries an order link; stalled, nothing committed in ${repo_root}"
    return 0
  fi

  local accounting='{}' spend_trailers="" measurements="" spend_totals=""
  if accounting="$(python3 -B "$script_dir/lib/attempt_ledger.py" landing "$repo_root" "$stage_id")"; then
    spend_trailers="$(jq -r '.trailers[]' <<<"$accounting")" ||
      log "attempt ledger: could not prepare landing trailers for $stage_id" || true
    measurements="$(jq -r '.measurements[]' <<<"$accounting")" ||
      log "attempt ledger: could not prepare measured facts for $stage_id" || true
    spend_totals="$(jq -c '.totals' <<<"$accounting")" ||
      log "attempt ledger: could not prepare landing totals for $stage_id" || true
  else
    log "attempt ledger: could not read landing spend for $stage_id" || true
  fi

  local commit_rc=0 made_commit
  made_commit="$(
    cd "$commit_dir" || exit 2
    if [[ -n "$resumed_tip" ]]; then
      printf '%s\n' committed
      exit 0
    fi
    local candidate dispatch_base non_state_changes scratch receipt prepared expected_tree carried_card=""
    candidate="$(jq -r '.reassessment.candidate // empty' <<<"$loop_row")" || exit 2
    non_state_changes="$(git status --porcelain -- . ':(exclude)state' || true)"
    if [[ -z "$candidate" && -z "$non_state_changes" ]]; then
      log "stage ${stage_id} PASS but no diff to commit, presumably worker self-committed (deprecated path)"
      exit 0
    fi
    if [[ -z "$worker_identity" ]]; then
      log "stage ${stage_id} PASS but worker identity missing from state.yaml; refusing to commit"
      exit 2
    fi
    if [[ -n "$candidate" ]]; then
      dispatch_base="$(jq -er '.dispatch_base_tip' <<<"$loop_row")" || exit 2
      [[ "$commit_dir" == "$work_dir" ]] || exit 2
      receipt="$(reassessment_episode_receipt "$repo_root" "$state_yaml" "$stage_id")" || exit 2
      [[ -n "$receipt" ]] || exit 2
      scratch="$receipt-work"
      if [[ -e "$scratch" ]]; then
        git worktree remove --force "$scratch" || exit 2
      fi
      if [[ -f "$receipt" ]]; then
        read -r prepared < "$receipt" || exit 2
        if recover_reassessment_checkout "$repo_root" "$stage_id" "$candidate" "$receipt"; then
          facts_clear_pending "$repo_root" "${receipt:-}" || true
          printf '%s\n' committed
          exit 0
        fi
      fi
      reassessment_tree_matches "$repo_root" "$stage_id" "$candidate" &&
        git merge-base --is-ancestor "$dispatch_base" "$candidate" || exit 2
      git worktree add --quiet --detach --no-checkout "$scratch" "$dispatch_base" || exit 2
      trap 'git -C "$work_dir" worktree remove --force "$scratch" >&2 || true' EXIT
      cd "$scratch" && git read-tree --reset -u "$candidate" || exit 2
      [[ ! -L memory && ! -L memory/facts.jsonl ]] || exit 2
      local base_tip card_sha card_relative
      if [[ "$card_path" == "$repo_root/"* ]] &&
         base_tip="$(git rev-parse -q --verify "refs/heads/$base_branch")" &&
         [[ "$base_tip" != "$dispatch_base" ]]; then
        card_relative="${card_path#"$repo_root/"}"
        card_sha="$(jq -er '.reassessment.card_sha256' <<<"$loop_row")" || exit 2
        if python3 "$script_dir/lib/reassessment.py" carry-recovery-card . "$candidate" "$base_tip" "$card_relative" "$card_sha"; then
          git --literal-pathspecs restore --source="$base_tip" --staged --worktree -- "$card_relative" || exit 2
          carried_card="$card_relative"
        fi
      fi
      local pending
      pending="$(facts_pending_path "$repo_root")"
      if [[ -f "$pending" ]]; then
        git hash-object "$pending" > "$receipt.pending" || exit 2
      fi
      commit_dir="$scratch"
    else
      local add_error
      add_error="$(mktemp)" || exit 2
      trap 'rm -f "$add_error"' EXIT
      # Glob exclusions avoid the error from naming an ignored state link
      # literally, while still excluding state when it is not ignored.
      if ! git add -- . ':(glob,exclude)[s]tate' ':(glob,exclude)[s]tate/**' >/dev/null 2>"$add_error"; then
        log "stage ${stage_id} PASS: git add failed; nothing landed"
        escalation_write "$repo_root" "$stage_id" git-add-failed \
          "Stage $stage_id: git add failed in $commit_dir. Clear the cause. Run phat-controller.sh preserve before any requeue." \
          "$add_error" >/dev/null || log "stage ${stage_id}: landing escalation write failed"
        exit 2
      fi
      if git diff --cached --quiet; then
        log "stage ${stage_id} PASS: nothing staged after add (state-only diff); skipping worker commit"
        exit 0
      fi
    fi
    # The ledger is written after the worker diff is staged and before the
    # commit, so the facts about this landing are part of it. It runs after
    # the two guards above rather than before them, so a stage with nothing
    # to commit still takes the path it always took.
    if [[ -n "$landing" && ( -L memory || -L memory/facts.jsonl ) ]]; then
      # Leave the link in the staged diff for the overlap check. Its target
      # is outside the ledger bytes that recovery can safely restore.
      log "stage ${stage_id} PASS: leaving linked fact ledger untouched"
    elif facts_ledger_enabled "$commit_dir"; then
      if [[ -n "$landing" ]]; then
        landing_step "$work_dir" "$landing" facts "$(facts_pending_path "$repo_root")" || exit 2
      fi
      facts_record_landing "$commit_dir" "$repo_root" "$state_yaml" "$stage_id" \
        "$verifier_identity" "$artefact_rel" "$card_path" "$commit_subject" "$measurements" || true
      if ! git add -- memory/facts.jsonl; then
        [[ -z "$candidate" ]] || exit 2
        log "stage ${stage_id} PASS: memory/facts.jsonl could not be staged; landing continues without it"
      fi
    fi
    # Author is the worker (the coder). Trailers carry the full role record:
    # plain Co-Authored-By lines for the orchestrator and verifier (git-native
    # convention), plus role-keyed Autometta-* trailers for analysis. The role
    # is never folded into the display name — an annotated identity is a
    # different name for the same model, which lists it twice on the forge and
    # splits `git shortlog`. All trailer lines go in one -m so git parses them
    # as a single block.
    local commit_args=( --author="$worker_identity" -m "$commit_subject" )
    local -a trailer_lines=()
    [[ -n "$orchestrator_identity" ]] && trailer_lines+=( "Co-Authored-By: $orchestrator_identity" )
    [[ -n "$verifier_identity" ]]     && trailer_lines+=( "Co-Authored-By: $verifier_identity" )
    [[ -n "$orchestrator_identity" ]] && trailer_lines+=( "Autometta-Orchestrator: $orchestrator_identity" )
    [[ -n "$worker_identity" ]]       && trailer_lines+=( "Autometta-Worker: $worker_identity" )
    [[ -n "$verifier_identity" ]]     && trailer_lines+=( "Autometta-Verifier: $verifier_identity" )
    local spend_trailer
    while IFS= read -r spend_trailer; do
      [[ -n "$spend_trailer" ]] && trailer_lines+=( "$spend_trailer" )
    done <<<"$spend_trailers"
    if (( ${#trailer_lines[@]} > 0 )); then
      local trailers
      trailers="$(printf '%s\n' "${trailer_lines[@]}" | redact_stage_paths "$repo_root" "$stage_id")" || exit 2
      commit_args+=( -m "$trailers" )
    fi
    if [[ -n "$candidate" ]]; then
      expected_tree="$(git write-tree)" || exit 2
      commit_args+=( --allow-empty )
    elif [[ -n "$landing" ]]; then
      landing_step "$work_dir" "$landing" prepare || exit 2
      export GIT_REFLOG_ACTION="${landing##*/}"
    fi
    local operator_hooks hook_log="$repo_root/state/logs/${stage_id}-leak-guard.log"
    operator_hooks="$(operator_hooks_path "$repo_root")" || exit 2
    mkdir -p "$repo_root/state/logs" || exit 2
    if ! git -c maintenance.auto=false -c core.hooksPath="$operator_hooks" commit "${commit_args[@]}" >>"$hook_log" 2>&1; then
      log "stage ${stage_id} PASS: git commit failed; leaving working tree intact"
      exit 2
    fi
    if [[ -n "$candidate" ]]; then
      prepared="$(git rev-parse HEAD)" || exit 2
      [[ "$(git rev-parse HEAD^{tree})" == "$expected_tree" && "$(git show -s --format=%P HEAD)" == "$dispatch_base" ]] || exit 2
      cd "$work_dir" && reassessment_tree_matches "$repo_root" "$stage_id" "$candidate" || exit 2
      if [[ -n "$carried_card" ]]; then
        reassessment_card_checkout_matches "$work_dir" "$candidate" "$carried_card" || exit 2
      fi
      local path=memory/facts.jsonl indexed old_entry mode original_mode
      old_entry="$(reassessment_index_entry "$work_dir" "$candidate")" &&
        indexed="$(git ls-files -v --stage -- "$path")" && [[ "$indexed" == "$old_entry" ]] || exit 2
      original_mode="$(reassessment_file_mode "$work_dir/$path")" || exit 2
      mode="$original_mode"
      if [[ -z "$old_entry" ]]; then
        [[ "$original_mode" == absent ]] || exit 2
        mode="$(reassessment_file_mode "$scratch/$path")" || exit 2
      else
        # An executable override hidden by core.fileMode is an operator edit.
        if [[ "$old_entry" == 'H 100644 '* ]]; then
          (( (8#$original_mode & 0111) == 0 )) || exit 2
        fi
        [[ "$(git hash-object "$path")" == "$(git rev-parse "$candidate:$path")" ]] || exit 2
      fi
      printf '%s\n' "$mode" > "$receipt.mode" &&
        printf '%s\n' "$prepared" "$carried_card" > "$receipt.tmp" && mv "$receipt.tmp" "$receipt" || exit 2
      publish_reassessment_checkout "$work_dir" "$candidate" "$prepared" "$mode" "$carried_card" || exit 2
    fi
    if [[ -z "$landing" ]]; then
      facts_clear_pending "$repo_root" "${receipt:-}" || true
    fi
    printf '%s\n' committed
  )" || commit_rc=$?
  if (( commit_rc != 0 )); then
    local archive
    archive="$(jq -r '.reassessment.archive // empty' <<<"$loop_row")" || return 1
    if [[ -n "$archive" ]]; then
      # Requeue retires the live verifier envelope. Preserve the independently
      # produced PASS alongside the original archived reassessment evidence.
      cp "$artefact_abs" "$repo_root/$archive/landing-pass.json.tmp" &&
        mv "$repo_root/$archive/landing-pass.json.tmp" "$repo_root/$archive/landing-pass.json" || return 1
    fi
    state_apply_json "$state_yaml" \
      '(.stages[] | select(.id == $id)).status = "verifier_failed" | .current_stage = null' \
      --arg id "$stage_id" || return 1
    stage_record_failure "$repo_root" "$state_yaml" "$stage_id"
    return 0
  fi

  # Capture the verified commit before integration can rebase the run branch.
  local commit_sha
  commit_sha="$(cd "$commit_dir" && git rev-parse HEAD 2>/dev/null || true)"
  local publication="" original_tip=""
  if jq -e '.reassessment.candidate' <<<"$loop_row" >/dev/null; then
    publication="$(reassessment_episode_receipt "$repo_root" "$state_yaml" "$stage_id")" || return 1
    read -r original_tip < "$publication" || return 1
    commit_sha="$original_tip"
  elif [[ -n "$landing" ]]; then
    original_tip="$(
      pending="$(facts_pending_path "$repo_root")"
      if [[ "$made_commit" != committed && -n "$measurements" ]] && facts_ledger_enabled "$commit_dir"; then
        measured="$(mktemp)" || exit 1
        trap 'rm -f "$measured"' EXIT
        facts_record_measurements "$measured" "$stage_id" \
          "$(facts_stage_field "$state_yaml" "$stage_id" run_id)" "$measurements" "$repo_root" || true
        landing_step "$work_dir" "$landing" seal "$pending" "$measured"
      else
        landing_step "$work_dir" "$landing" seal "$pending"
      fi
    )" || return 1
    commit_sha="$original_tip"
  fi
  if [[ -n "$commit_sha" ]]; then
    if [[ -z "$landing" && "$made_commit" != committed && -n "$measurements" ]] && facts_ledger_enabled "$commit_dir"; then
      facts_record_measurements "$(facts_pending_path "$repo_root")" "$stage_id" \
        "$(facts_stage_field "$state_yaml" "$stage_id" run_id)" "$measurements" "$repo_root" || true
    fi
    if [[ -n "$spend_totals" ]]; then
      python3 -B "$script_dir/lib/attempt_ledger.py" landed "$repo_root" "$stage_id" "$commit_sha" "$spend_totals" ||
        log "attempt ledger: could not record landing of $stage_id at $commit_sha" || true
    fi
  fi

  # Integrate the run branch. An unchanged base fast-forwards immediately. If
  # it moved after dispatch, a file-disjoint verified branch rebases in its
  # own worktree and then fast-forwards; overlap or any rebase conflict parks
  # it for phat-controller. The verifier's verdict is never re-run after a
  # mechanical disjoint rebase. No-op on the deprecated repo_root-commit path
  # (base_branch empty / no worktree).
  local tail_hold_reason="" defer_teardown=false
  if [[ -n "$base_branch" && -d "$work_dir" ]]; then
    tail_hold_reason="$(pipeline_tail_landing_hold_reason "$repo_root" "$state_yaml" "$stage_id" \
      "$base_branch" "$(run_branch_for_stage "$stage_id")" || true)"
  fi
  if [[ -n "$tail_hold_reason" ]]; then
    local held_run_branch held_run_tip
    held_run_branch="$(run_branch_for_stage "$stage_id")"
    held_run_tip="$(cd "$repo_root" && git rev-parse -q --verify "refs/heads/${held_run_branch}" 2>/dev/null || true)"
    record_stage_integration "$state_yaml" "$stage_id" \
      "$(integration_record awaiting "$base_branch" "$held_run_branch" "$held_run_tip" "")" || return 1
    log "stage ${stage_id} PASS: ${tail_hold_reason}; ${held_run_branch} left standing and not landed"
  elif [[ -n "$base_branch" && -d "$work_dir" ]]; then
    local merge_result run_branch run_tip dispatch_base_tip rebase_result rebased_tip="" current_base_tip
    run_branch="$(run_branch_for_stage "$stage_id")"
    run_tip="$(cd "$repo_root" && git rev-parse -q --verify "refs/heads/${run_branch}" 2>/dev/null || true)"
    # A landing can resume after the rebase but before the integration record.
    if [[ -n "$original_tip" && "$run_tip" != "$original_tip" ]]; then
      rebased_tip="$run_tip"
      run_tip="$original_tip"
    fi
    if [[ -n "$resumed_tip" ]] &&
       git -C "$repo_root" merge-base --is-ancestor "${rebased_tip:-$run_tip}" "refs/heads/$base_branch"; then
      merge_result=merged
    else
      merge_result="$(finalize_run_worktree "$repo_root" "$stage_id" "$base_branch")"
    fi
    if [[ "$merge_result" == "merged" ]]; then
      defer_teardown=true
      record_stage_integration "$state_yaml" "$stage_id" \
        "$(integration_record merged "$base_branch" "$run_branch" "$run_tip" "" "${rebased_tip:+true}" "$rebased_tip")" || return 1
      log "stage ${stage_id} PASS: fast-forwarded ${base_branch} to ${run_branch}"
    else
      dispatch_base_tip="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
        '.stages[] | select(.id == $id) | .dispatch_base_tip // empty')"
      current_base_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null || true)"
      rebase_result="unavailable"
      if [[ -n "$dispatch_base_tip" && -n "$current_base_tip" && "$dispatch_base_tip" != "$current_base_tip" ]]; then
        rebase_result="$(rebase_disjoint_run_branch "$repo_root" "$work_dir" "$dispatch_base_tip" "$base_branch" "$run_branch" "$publication" "$landing")" || return 1
      fi
      if [[ "$rebase_result" == rebased:* ]]; then
        rebased_tip="${rebase_result#rebased:}"
        pipeline_drop_link_after_rebase "$repo_root" "$state_yaml" "$stage_id" "$rebased_tip"
        merge_result="$(finalize_run_worktree "$repo_root" "$stage_id" "$base_branch")"
        if [[ "$merge_result" == "merged" ]]; then
          defer_teardown=true
          record_stage_integration "$state_yaml" "$stage_id" \
            "$(integration_record merged "$base_branch" "$run_branch" "$run_tip" "" true "$rebased_tip")" || return 1
          log "stage ${stage_id} PASS: rebased disjoint ${run_branch} onto ${base_branch}, fast-forwarded, and removed the run worktree"
          rebase_result="landed"
        fi
      fi
      if [[ "$rebase_result" != "landed" ]]; then
        local push_note pushed=false
        case "$rebase_result" in
          overlap:*) push_note="stage ${stage_id}: ${base_branch} moved with overlapping path ${rebase_result#overlap:}; ${run_branch} left standing" ;;
          conflict)  push_note="stage ${stage_id}: disjoint rebase conflicted and was aborted; ${run_branch} left standing" ;;
          unavailable) push_note="stage ${stage_id}: ${base_branch} moved since dispatch; ${run_branch} left standing" ;;
          rebased:*) push_note="stage ${stage_id}: rebased ${run_branch} could not fast-forward ${base_branch}; ${run_branch} left standing" ;;
          *) push_note="stage ${stage_id}: ${base_branch} moved since dispatch; ${run_branch} left standing" ;;
        esac
        local push_result
        if push_result="$(push_awaiting_run_branch "$repo_root" "$run_branch")"; then
          pushed=true
          push_note="${push_note}, pushed to origin/${run_branch} for manual integration"
        else
          push_note="${push_note}; push held (${push_result#held: }), integrate locally"
        fi
        record_stage_integration "$state_yaml" "$stage_id" \
          "$(integration_record awaiting "$base_branch" "$run_branch" "$run_tip" "$pushed" "${rebased_tip:+true}" "$rebased_tip")" || return 1
        log "stage ${stage_id} PASS: ${push_note}"
      fi
    fi
    commit_sha="${rebased_tip:-$commit_sha}"
  fi

  state_apply_json "$state_yaml" '
    (.stages[] | select(.id == $id)) |= (
      .status = "completed" | .completed_at = $now
      | if $sha == "" then . else .commit = $sha end
      | if ($operator | length) > 0 then .operator_criteria = $operator else del(.operator_criteria) end
    ) | .current_stage = null' \
    --arg id "$stage_id" --arg sha "$commit_sha" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson operator "$operator_criteria" || return 1
  if [[ "$defer_teardown" == true ]]; then
    teardown_run_worktree "$repo_root" "$stage_id"
  fi
  pipeline_pairing_disabled_refresh "$state_yaml" || true
  budget_reset_failures "$repo_root"
  log "stage ${stage_id} PASS: committed worker output as ${commit_sha:-unknown} with --author=${worker_identity}"
}

# Record when the harness first saw this dispatch's verifier finish. The report's
# own ran_at is model-authored and can precede the file by minutes, so
# freshness and chronology use this observation instead. The receipt names the
# dispatch (attempt and start) and the report it was taken from; a replay of
# the same dispatch keeps its first receipt untouched, even if the report bytes
# are replaced afterwards (the reader then rejects the mismatched digest); only a
# new dispatch records its own first receipt. For a pre-dispatch refusal,
# publish the receipt with the artefact and attempt update so a later tick
# can settle a card conflict without verifier accounting.
stamp_verifier_completion() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" artefact="$4"
  local before_dispatch="${5:-}" card_conflict="${6:-}"
  local reported_at digest
  reported_at="$(jq -r '.ran_at // empty' "$repo_root/$artefact" 2>/dev/null || true)"
  digest="$(shasum -a 256 < "$repo_root/$artefact" 2>/dev/null | awk '{print $1}')"
  state_apply_json "$state_yaml" \
    '(.stages[] | select(.id == $id)) |= (
       if $before_dispatch != "" then
         .verifier_attempts = ([((.verifier_attempts // 0) - (if $before_dispatch == "true" then 1 else 0 end)), 0] | max)
         | .verifier_pid = null | .verifier_artefact = $artefact
       else . end
       | ((.verifier_attempts // 0 | tostring) + ":" + (.verifier_started_at // "")) as $dispatch
       | if (.verifier_completed_at // "") != "" and .verifier_completed_receipt.dispatch == $dispatch
         then .
         else .verifier_completed_at = $now
              | .verifier_completed_receipt = {dispatch: $dispatch, artefact: $artefact, reported_at: ($reported // null), sha256: $digest}
              | if $card_conflict != "" then .verifier_completed_receipt.card_conflict = $card_conflict else . end
         end)' \
    --arg id "$stage_id" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg artefact "$artefact" --arg reported "$reported_at" --arg digest "$digest" \
    --arg before_dispatch "$before_dispatch" --arg card_conflict "$card_conflict"
}

merge_failure_classes() {
  local original="$1" answer="$2" criteria="$3"
  jq -e --argjson ids "$criteria" --slurpfile answers "$answer" '
    def nonempty: type == "string" and test("\\S");
    def classified: .failure_class | IN("implementation","oracle","card","environment");
    select(($answers | length) == 1 and ($answers[0].criteria | type) == "array")
    | reduce $ids[] as $id ({};
        ($id | tostring) as $key
        | [$answers[0].criteria[] | select(type == "object" and (.id | tostring) == $key)] as $matches
        | if ($matches | length) == 1 and ($matches[0] |
            classified and (.defect_class | nonempty) and (.breaks | nonempty))
          then .[$key] = ($matches[0] | {failure_class, defect_class, breaks})
          else . end
      ) as $classes
    | select(($classes | length) == ($ids | length))
    | .criteria |= map(
        $classes[.id | tostring] as $class
        | if .verdict == "FAIL" and (classified | not) and $class != null then . + $class else . end
      )' "$original"
}

classifiable_failure_criteria() {
  jq -ce '
    select(.overall == "FAIL" and (.criteria | type) == "array")
    | [.criteria[] | select(.verdict == "FAIL" and
        (.failure_class | IN("implementation","oracle","card","environment") | not)) | .id]
    | select(length > 0 and all(.[]; type == "number" or (type == "string" and length > 0)))
    | unique_by(tostring)' "$1" 2>/dev/null
}

collect_missing_failure_classes() (
  local repo="$1" yaml="$2" stage="$3" artefact="$4" card="$5" work_dir="$6"
  local verdict="$repo/$artefact" answer="$repo/state/verifiers/$stage-classify.json"
  [[ -f "$repo/state/logs/$stage-verifier.log" && -d "$work_dir" && -f "$card" ]] || return 0
  jq -e '.overall == "FAIL"' "$verdict" >/dev/null 2>&1 || return 0
  local row dispatch ledger previous criteria
  row="$(fix_loop_row "$yaml" "$stage")" || return 1
  dispatch="$(jq -r '(.verifier_attempts // 0 | tostring) + ":" + (.verifier_started_at // "")' <<<"$row")" || return 1
  ledger="$repo/state/uat/$stage/attempts.jsonl"
  if [[ -f "$ledger" ]]; then
    previous="$(jq -Rsc --arg dispatch "$dispatch" '
      [split("\n")[] | fromjson? | select(.dispatch == $dispatch and
        (.event | IN("failure_class_asked", "failure_class_ask_started")))] | last // {}' "$ledger")" || return 1
    case "$(jq -r '.event // empty' <<<"$previous")" in
      failure_class_asked) return 0 ;;
      failure_class_ask_started)
        record_attempt_event "$repo" "$stage" "$dispatch" failure_class_asked \
          "$(jq -c '{dispatch, sha256, criteria, outcome:"interrupted"}' <<<"$previous")"
        return "$?" ;;
    esac
  fi
  if jq -e --arg dispatch "$dispatch" '.verifier_completed_receipt.dispatch == $dispatch' <<<"$row" >/dev/null; then
    return 0
  fi
  criteria="$(classifiable_failure_criteria "$verdict")" || return 0

  local scratch digest fields rc=0 outcome
  scratch="$(mktemp -d "${verdict%/*}/.classify.XXXXXX")" || return 1
  trap 'rm -f "$answer" "$scratch/original" "$scratch/merged"; rmdir "$scratch"' EXIT
  cp "$verdict" "$scratch/original" || return 1
  digest="$(shasum -a 256 <"$scratch/original" | awk '{print $1}')" || return 1
  fields="$(jq -nc --arg dispatch "$dispatch" --arg sha "$digest" --argjson criteria "$criteria" \
    '{dispatch:$dispatch, sha256:$sha, criteria:$criteria}')" || return 1
  rm -f "$answer" || return 1
  # Keep the reservation in the ledger so a tick interrupted during the call
  # cannot spend another ask on the same verifier dispatch.
  record_attempt_event "$repo" "$stage" "$dispatch" failure_class_ask_started "$fields" || return 1
  "$script_dir/spawn-verifier.sh" --classify "$card" "$repo" "$work_dir" "$artefact" "$criteria" || rc=$?
  if ! cmp -s "$scratch/original" "$verdict"; then
    mv -f "$scratch/original" "$verdict" || return 1
    outcome="verdict-changed"
  elif (( rc == 124 )); then
    outcome=timeout
  elif (( rc != 0 )); then
    outcome="call-failed"
  elif [[ ! -f "$answer" ]]; then
    outcome="answer-missing"
  elif ! merge_failure_classes "$scratch/original" "$answer" "$criteria" >"$scratch/merged" 2>/dev/null; then
    outcome="answer-invalid"
  elif mv -f "$scratch/original" "$repo/state/verifiers/$stage.as-written.json" && mv -f "$scratch/merged" "$verdict"; then
    outcome=collected
  else
    outcome="write-failed"
  fi
  record_attempt_event "$repo" "$stage" "$dispatch" failure_class_asked \
    "$(jq -c --arg outcome "$outcome" --argjson status "$rc" '. + {outcome:$outcome, exit_status:$status}' <<<"$fields")" || return 1
  if [[ "$outcome" == collected ]]; then
    record_attempt_event "$repo" "$stage" "$dispatch" failure_class_collected "$fields" || return 1
  fi
)

host_sleep_verdict_key() {
  local row="$1" worker_epoch verifier_epoch pid
  worker_epoch="$(stage_started_epoch "$(jq -r '.started_at // empty' <<<"$row")" 2>/dev/null)" || return 1
  verifier_epoch="$(stage_started_epoch "$(jq -r '.verifier_started_at // empty' <<<"$row")" 2>/dev/null)" || return 1
  pid="$(jq -r '.verifier_pid // 0' <<<"$row")"
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  printf '%s-%s-%s.json\n' "$worker_epoch" "$verifier_epoch" "$pid"
}

host_sleep_verdict_destination() {
  local repo="$1" yaml="$2" stage="$3" artefact="$4" card="$5" row="$6" written="$7"
  local key kept_dir kept verifier_epoch
  card_requires_gui "$card" || return 1
  jq -e '.reassessment == null' <<<"$row" >/dev/null || return 1
  [[ -z "$(fix_loop_stage "$yaml")" ]] || return 1
  jq -e '.overall == "FAIL" and any(.criteria[]?;
    .verdict == "FAIL" and .failure_class == "environment")' "$repo/$artefact" >/dev/null 2>&1 || return 1
  [[ "$written" =~ ^[0-9]+$ ]] || return 1
  key="$(host_sleep_verdict_key "$row")" || return 1
  kept_dir="$repo/state/uat/$stage/host-sleep"
  # The worker start, rather than the verifier attempt, owns this allowance.
  for kept in "$kept_dir/${key%%-*}-"*.json; do
    [[ ! -f "$kept" ]] || return 1
  done
  verifier_epoch="${key#*-}"
  verifier_epoch="${verifier_epoch%%-*}"
  (( written >= verifier_epoch )) || return 1
  # Read the expensive power log only once every other condition is met.
  pmset -g log 2>/dev/null | python3 -c '
import datetime
import re
import sys

start, end = map(int, sys.argv[1:])
pattern = re.compile(r"^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} [+-]\d{2}:?\d{2})\s+Sleep\s+Entering Sleep state(?:\s|$)")
slept = False
for line in sys.stdin:
    match = pattern.match(line)
    if match:
        try:
            at = datetime.datetime.strptime(match.group(1), "%Y-%m-%d %H:%M:%S %z").timestamp()
        except ValueError:
            continue
        if start <= at <= end:
            slept = True
sys.exit(0 if slept else 1)
' "$verifier_epoch" "$written" || return 1
  printf '%s/%s\n' "$kept_dir" "$key"
}

finish_host_sleep_set_aside() {
  local yaml="$1" stage="$2"
  state_apply_json "$yaml" \
    '(.stages[] | select(.id == $id)) |= (
      .verifier_attempts = ([((.verifier_attempts // 0) - 1), 0] | max)
      | .verifier_pid = null | .verifier_artefact = null | .verifier_started_at = null
      | .verifier_completed_at = null | .verifier_completed_receipt = null)' \
    --arg id "$stage" || return 1
  log "stage ${stage}: the host slept during verification; verdict set aside for a fresh verifier"
}

keep_verifier_report() {
  local repo_root="$1" stage_id="$2" artefact="$3" error
  if ! error="$(python3 -B - "$repo_root/$artefact" "$repo_root/state/uat/$stage_id/verifier/verifier-report.json" 2>&1 <<'PY'
import os
import shutil
import sys
import tempfile
from pathlib import Path

source, report = map(Path, sys.argv[1:])
try:
    if report.is_file():
        sys.exit(0)
    report.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=report.parent) as temporary:
        with source.open("rb") as incoming:
            shutil.copyfileobj(incoming, temporary)
        temporary.flush()
        # Publish the complete copy without replacing an earlier report.
        try:
            os.link(temporary.name, report)
        except FileExistsError:
            if not report.is_file():
                raise
except OSError as exc:
    sys.exit(str(exc))
PY
)"; then
    log "stage $stage_id: could not keep verifier-report.json: $error" || true
  fi
}

# Consume one completed verifier artefact using the same accounting and
# pipeline-resolution sequence whether it is the displayed current stage or
# an in-progress stage found by the verdict backstop.
consume_verifier_artefact() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" artefact="$4" manifest_path="$5"
  local paused="${6:-false}"
  local verifier_log_path verifier_work_dir_acct verifier_start_epoch
  local verifier_identity_acct verifier_family_acct verifier_overall verifier_result
  stacked_refuse_snapshot "$state_yaml" "$stage_id" "verifier artefact" || return 1

  local landing_receipt dispatch_charge card operator_criteria row defer_classification=false
  local verdict_written="" sleep_destination
  row="$(fix_loop_row "$state_yaml" "$stage_id")" || return 1
  if tick_card_conflict_detail "$repo_root" "$repo_root/$artefact" "$row" >/dev/null; then
    python3 -B "$script_dir/lib/lifecycle_events.py" verifier-collected "$repo_root" "$stage_id" <<<"$row" || true
    settle_verifier_verdict "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path" fail
    return $?
  fi
  keep_verifier_report "$repo_root" "$stage_id" "$artefact"
  landing_receipt="$(reassessment_episode_receipt "$repo_root" "$state_yaml" "$stage_id")" || return 1
  if [[ -n "$landing_receipt" ]]; then
    dispatch_charge="$stage_id:verifier:${landing_receipt##*/}"
  else
    dispatch_charge="$(jq -r --arg id "$stage_id" '
      if .verifier_pid != null and .verifier_started_at != null
      then [$id, "verifier", .verifier_pid, .verifier_started_at]
      else [$id, "verifier", "completion", .run_id, .started_at, .verifier_attempts, .verifier_started_at]
      end | join(":")' <<<"$row")" || return 1
  fi
  card="$(stage_card_for_id "$repo_root" "$stage_id" "$manifest_path")"
  if card_requires_gui "$card"; then
    # Intake may rewrite the file, but a later sleep cannot explain its verdict.
    verdict_written="$(stat -f '%m' "$repo_root/$artefact" 2>/dev/null)" ||
      verdict_written="$(stat -c '%Y' "$repo_root/$artefact" 2>/dev/null || true)"
  fi
  verifier_work_dir_acct="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  if [[ "$paused" != true ]]; then
    collect_missing_failure_classes "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$card" "$verifier_work_dir_acct" ||
      log "stage $stage_id: failed to collect missing verifier failure classes"
  elif [[ -f "$repo_root/state/logs/$stage_id-verifier.log" && -d "$verifier_work_dir_acct" && -f "$card" ]] &&
       classifiable_failure_criteria "$repo_root/$artefact" >/dev/null; then
    # A completion stamp also closes classification for this dispatch.
    defer_classification=true
  fi

  verifier_log_path="$repo_root/state/logs/${stage_id}-verifier.log"
  verifier_start_epoch="$(role_started_epoch "$state_yaml" "$stage_id" verifier)"
  verifier_identity_acct="$(jq -r '.verifier // empty' <<<"$row")"
  verifier_family_acct="$(costlog_family_for_identity "$verifier_identity_acct")"
  # A panel's synthesis log carries the sum of its three panellists. Any one
  # panellist's transcript in the run worktree would be charged alone.
  if jq -e 'has("panellists")' "$repo_root/$artefact" >/dev/null 2>&1; then
    verifier_work_dir_acct=""
  fi
  # Older stage rows can lack the verifier identity required by cost-log.
  if [[ -z "$verifier_identity_acct" && "$paused" != true && -z "$landing_receipt" ]]; then
    budget_account_tokens_from_dispatch "$repo_root" "$verifier_log_path" "verifier" \
      "$verifier_work_dir_acct" "$verifier_start_epoch" "$verifier_family_acct" || true
  fi
  stage_snapshot_tokens "$repo_root" "$state_yaml" "$stage_id" "$verifier_log_path" "verifier" \
    "$verifier_work_dir_acct" "$verifier_start_epoch" "$verifier_family_acct"
  verifier_overall="$(jq -r '.overall // empty' "$repo_root/$artefact" 2>/dev/null || true)"
  case "$verifier_overall" in
    PASS) verifier_result="pass" ;;
    *)    verifier_result="fail" ;;
  esac
  if [[ "$paused" == true ]]; then
    costlog_emit_verifier "$repo_root" "$state_yaml" "$stage_id" "$verifier_result" "$verifier_work_dir_acct" "$dispatch_charge" || return 1
    # Reassessment guards can close a fix loop, so run them after release.
    if [[ "$defer_classification" == true ]]; then
      if ! jq -e '(.reassessment // {}) != {}' <<<"$row" >/dev/null &&
         guard_verifier_tree "$repo_root" "$state_yaml" "$stage_id" deferred; then
        preserve_failed_work "$repo_root" "$state_yaml" "$stage_id" "$repo_root/$artefact" || true
      fi
      return 0
    fi
    if [[ "$verifier_result" == pass ]] || jq -e '(.reassessment // {}) != {}' <<<"$row" >/dev/null; then
      stamp_verifier_completion "$repo_root" "$state_yaml" "$stage_id" "$artefact" || true
      return 0
    fi
  fi

  operator_criteria="$(python3 -B "$script_dir/lib/reassessment.py" verifier-intake "$repo_root/$artefact" \
    "$repo_root/state/verifiers/$stage_id.as-written.json" "$card")" || return 1
  python3 -B "$script_dir/lib/lifecycle_events.py" verifier-collected "$repo_root" "$stage_id" <<<"$row" || true
  stamp_verifier_completion "$repo_root" "$state_yaml" "$stage_id" "$artefact" || true
  if ! guard_reassessment "$repo_root" "$state_yaml" "$stage_id" "" consume; then
    costlog_emit_verifier "$repo_root" "$state_yaml" "$stage_id" fail "$verifier_work_dir_acct" "$dispatch_charge" || return 1
    fix_loop_verifier_stopped "$repo_root" "$state_yaml" "$stage_id" fix-refused
    return 0
  fi
  if [[ "$paused" != true ]]; then
    costlog_emit_verifier "$repo_root" "$state_yaml" "$stage_id" "$verifier_result" "$verifier_work_dir_acct" "$dispatch_charge" || return 1
  fi
  if sleep_destination="$(host_sleep_verdict_destination "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$card" "$row" "$verdict_written")"; then
    mkdir -p "${sleep_destination%/*}" || return 1
    mv "$repo_root/$artefact" "$sleep_destination" || return 1
    finish_host_sleep_set_aside "$state_yaml" "$stage_id"
    return $?
  fi
  pipeline_report_untried_pair "$repo_root" "$state_yaml" "$stage_id" "$manifest_path" || true
  settle_verifier_verdict "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path" "$verifier_result" "$operator_criteria" "$paused"
}

# settle_verifier_verdict <repo> <state-yaml> <stage> <artefact-rel> <manifest> <pass|fail>
# The steps after a verdict is accounted for: record the lesson outcome,
# land or fail the stage, record the recovery observation, and resolve its
# pipeline pair. Shared by a verifier's own artefact and the verdict the tick
# writes when the candidate fails the required contract check.
settle_verifier_verdict() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" artefact="$4" manifest_path="$5" verifier_result="$6"
  local operator_criteria="${7:-[]}" paused="${8:-false}" card landing_rc=0
  stacked_refuse_snapshot "$state_yaml" "$stage_id" "verifier verdict" || return 1
  "$script_dir/lesson-receipts.sh" consume "$repo_root" "$stage_id" "$artefact" >/dev/null 2>&1 || true
  card="$(stage_card_for_id "$repo_root" "$stage_id" "$manifest_path")"
  python3 -B "$script_dir/lib/attempt_ledger.py" verdict "$repo_root" "$stage_id" "$repo_root/$artefact" \
    "$(facts_stage_field "$state_yaml" "$stage_id" verifier)" --card "$card" ||
    log "attempt ledger: could not record verdict for $stage_id" || true
  if [[ "$paused" == true ]]; then
    _process_verifier_artefact "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path" "$operator_criteria" "$paused" || landing_rc=$?
    (( landing_rc != 75 )) || return 0
  else
    _process_verifier_artefact "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path" "$operator_criteria"
    landing_rc=$?
  fi
  (( landing_rc == 0 )) || return "$landing_rc"
  if [[ "$verifier_result" != pass || -d "$repo_root/state/uat/$stage_id/verification-history" ]]; then
    python3 -B "$script_dir/lib/recovery_report.py" observe "$repo_root" "$stage_id" "$repo_root/$artefact" "$card" ||
      log "recovery report could not record $stage_id; verdict and costs remain available"
  fi
  resolve_verdict_order "$state_yaml" "$stage_id"
}

resolve_verdict_order() {
  local state_yaml="$1" stage_id="$2"
  [[ "$(fix_loop_stage "$state_yaml")" != "$stage_id" ]] || return 0
  if [[ "$(state_json "$state_yaml" | jq -r --arg id "$stage_id" \
        '[.stages[] | select(.id == $id)][0].status // empty')" != "completed" ]]; then
    pipeline_release_tails "$state_yaml" "$stage_id"
  fi
  stacked_after_head_resolution "$state_yaml" "$stage_id"

  local pair_head pair_tail
  pair_head="$(state_json "$state_yaml" | jq -r '.pipeline_pair.head // empty')"
  pair_tail="$(state_json "$state_yaml" | jq -r '.pipeline_pair.tail // empty')"
  if [[ "$pair_head" == "$stage_id" ]]; then
    pipeline_after_head_resolution "$state_yaml" "$stage_id"
  elif [[ "$pair_tail" == "$stage_id" ]]; then
    pipeline_after_tail_resolution "$state_yaml" "$stage_id"
  fi
}

last_acceptance_criterion() {
  local last
  last="$(awk '/^## / { in_section = ($0 ~ /^## Acceptance criteria/) } in_section && /^[0-9]+\. / { n = $1 + 0; if (n > max) max = n } END { print max + 0 }' "$1" 2>/dev/null || printf '0')"
  [[ "$last" =~ ^[0-9]+$ ]] || last=0
  printf '%s\n' "$last"
}

contract_check_card_conflict() {
  local worktree="$1" base="$2" checker_output="$3"
  [[ "$base" =~ ^[a-f0-9]{40}$ ]] || return 1
  python3 -I - "$worktree" "$base" "$checker_output" <<'PY'
import re
import subprocess
import sys

worktree, base, evidence = sys.argv[1:]
lines = evidence.splitlines()
if not lines:
    sys.exit(1)

summary = re.fullmatch(r"contract-gate: ([1-9][0-9]*) contract-test freeze violation\(s\); see messages above",
                       lines.pop())
if not summary:
    sys.exit(1)

pairs = []
for line in lines:
    if line.startswith("contract-gate: named oracle ") or line == (
        "contract-gate: shellcheck unavailable or failed; skipped ignored-assertion checks"
    ):
        continue
    finding = re.fullmatch(r"contract-gate: (.+?): AUTOMETTA-CONTRACT-NONE contradicts (.+?\.md), which declares .+",
                           line)
    if not finding:
        sys.exit(1)
    pairs.append(finding.groups())
if len(pairs) != int(summary[1]):
    sys.exit(1)


def base_file(path):
    return subprocess.check_output(["git", "-C", worktree, "show", f"{base}:{path}"],
                                   stderr=subprocess.DEVNULL)


def names_test(card, path):
    for declaration in re.findall(r"^[^\S\n]*-[^\S\n]+\*\*Test file:\*\*([^\n]*)",
                                  card, re.MULTILINE):
        for entry in declaration.translate(str.maketrans("", "", "*`")).split(","):
            if re.sub(r"\s*\([^)]*\)\s*$", "", entry).strip() == path:
                return True
    return False


def contradicts_opt_out(card):
    sections = re.findall(r"^## Contract tests?[ \t]*\r?$(.*?)(?=^## |\Z)", card,
                          re.MULTILINE | re.DOTALL | re.IGNORECASE)
    if len(sections) > 1:
        return True
    metadata = (sections[0] if sections else card).translate(str.maketrans("", "", "*`"))
    digests = re.findall(r"^[^\S\n]*-?[^\S\n]*Assertions digest:[^\S\n]*(.*?)[^\S\n]*$",
                         metadata, re.MULTILINE)
    if len(digests) != 1:
        return bool(digests)
    return bool(digests[0]) and not re.fullmatch(r"None(?:\s*\([^\n]*\)|\s*[:\-].*)?\.?",
                                               digests[0], re.IGNORECASE)


try:
    for path, card_path in pairs:
        test = base_file(path)
        card = base_file(card_path).decode("utf-8")
        if (b"AUTOMETTA-CONTRACT-BEGIN" in test
                or not re.search(rb"^[^\S\n]*#[^\S\n]*AUTOMETTA-CONTRACT-NONE[^\S\n]+reason=\S",
                                 test, re.MULTILINE)
                or not names_test(card, path) or not contradicts_opt_out(card)):
            sys.exit(1)
except (OSError, subprocess.CalledProcessError, UnicodeError):
    sys.exit(1)
path, card_path = pairs[0]
print(f"{path} opts out of freezing, but {card_path} names it as its contract test at the dispatch base.")
PY
}

# write_contract_check_verdict <repo> <stage> <card> <preflight-output> <dispatch-base>
# The candidate tree failed the required contract check before any verifier
# started. Write the verdict a verifier would have had to reach: one FAIL
# entry, numbered after the card's last acceptance criterion, whose evidence
# is the checker's command, exit and output from the spawn's receipt. Print
# the admission detail only when the tick has established a card conflict.
write_contract_check_verdict() {
  local repo_root="$1" stage_id="$2" card_path="$3" preflight="$4" base="$5"
  local artefact="state/verifiers/${stage_id}.json" receipt command checker_exit checker_output base_note
  local last_criterion test_file evidence tmp_artefact worktree card_conflict failure_class breaks defect_class
  receipt="$(awk '/^## Required contract check/ { buf = "" } { buf = buf $0 "\n" } END { printf "%s", buf }' "$preflight" 2>/dev/null || true)"
  command="$(printf '%s\n' "$receipt" | sed -n 's/^- Command: `\(.*\)`$/\1/p' | head -n 1)"
  checker_exit="$(printf '%s\n' "$receipt" | sed -n 's/^- Checker exit: //p' | head -n 1)"
  checker_output="$(printf '%s\n' "$receipt" | awk '/^```text$/ { on = 1; next } on && /^```$/ { exit } on { print }')"
  base_note="$(printf '%s\n' "$receipt" | grep -E '^(Dispatch base tree|- Base command:|The dispatch base tree passes)' || true)"
  last_criterion="$(last_acceptance_criterion "$card_path")"
  # The checker's own expressions, verbatim, so the path reported is the path
  # check-contract-test-gate.sh checked, in every form it accepts.
  local declared_test_py
  IFS= read -r -d '' declared_test_py <<'PY' || true
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
sections = re.findall(r"^## Contract tests?[ \t]*\r?$(.*?)(?=^## |\Z)", text,
                      re.MULTILINE | re.DOTALL | re.IGNORECASE)
if len(sections) == 1:
    values = re.findall(r"^\s*-?\s*" + "Test file" + r":\s*(.*?)\s*$",
                        sections[0].replace("*", "").replace("`", ""), re.MULTILINE)
    if len(values) == 1:
        print(re.sub(r"\s+\([^)]*\)\s*$", "", values[0]))
PY
  test_file="$(python3 -c "$declared_test_py" "$card_path" 2>/dev/null)"
  worktree="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  printf -v evidence 'The required contract check refused the candidate tree before any verifier started.\nCommand: %s\nChecker exit: %s\nChecked path: %s\nChecked tree: %s\nChecker output:\n%s\n%s' \
    "${command:-unknown}" "${checker_exit:-unknown}" "${test_file:-unknown (the card declares no Test file)}" \
    "$worktree" \
    "${checker_output:-(no checker output captured)}" "$base_note"
  [[ -n "$test_file" ]] || test_file="the card's frozen test"
  failure_class=implementation
  defect_class="A candidate tree that changes, duplicates or adds a frozen contract block the card does not account for"
  breaks="Contract test: the frozen block of ${test_file} and its Assertions digest on the card"
  if card_conflict="$(contract_check_card_conflict "$worktree" "$base" "$checker_output")"; then
    failure_class=card
    defect_class="A smoke's existing opt-out contradicts an existing card's contract test declaration"
    breaks="$card_conflict"
  fi
  tmp_artefact="$repo_root/state/verifiers/.${stage_id}.json.tmp.$$"
  mkdir -p "$repo_root/state/verifiers"
  if ! jq -n \
      --arg stage "$stage_id" \
      --arg invocation "scripts/tick.sh required contract check before verifier dispatch: ${command:-unknown}" \
      --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --argjson id "$((last_criterion + 1))" \
      --arg evidence "$evidence" \
      --arg class "$failure_class" --arg defect_class "$defect_class" --arg breaks "$breaks" \
      '{stage_id: $stage,
        verifier_identity: "Autometta tick contract gate (scripts/check-contract-test-gate.sh)",
        verifier_invocation: $invocation,
        ran_at: $now,
        criteria: [{id: $id, name: "Required contract check", verdict: "FAIL", evidence: $evidence,
                    failure_class: $class,
                    defect_class: $defect_class,
                    breaks: $breaks}],
        additional_findings: "No verifier agent was started: the candidate failed the required contract check and the dispatch base tree passed it.",
        overall: "FAIL"}' >"$tmp_artefact" || ! mv -f "$tmp_artefact" "$repo_root/$artefact"; then
    rm -f "$tmp_artefact"
    return 1
  fi
  printf '%s' "$card_conflict"
}

write_leak_guard_verdict() {
  local repo="$1" stage="$2" card="$3" last_criterion tmp_artefact
  last_criterion="$(last_acceptance_criterion "$card")"
  tmp_artefact="$repo/state/verifiers/.${stage}.json.tmp.$$"
  mkdir -p "$repo/state/verifiers" || return 1
  if ! jq -n \
      --arg stage "$stage" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --argjson id "$((last_criterion + 1))" \
      --arg evidence "The subscriber's leak guard refused a change in the candidate. See state/logs/${stage}-leak-guard.log." \
      '{stage_id: $stage,
        verifier_identity: "Autometta tick leak guard",
        verifier_invocation: "scripts/tick.sh leak guard before verifier dispatch",
        ran_at: $now,
        criteria: [{id: $id, name: "Subscriber leak guard", verdict: "FAIL", evidence: $evidence,
                    failure_class: "implementation",
                    defect_class: "Candidate content refused by the subscriber pre-commit hook",
                    breaks: "Subscriber pre-commit guard"}],
        additional_findings: "No verifier agent was started.",
        overall: "FAIL"}' >"$tmp_artefact" || ! mv -f "$tmp_artefact" "$repo/state/verifiers/${stage}.json"; then
    rm -f "$tmp_artefact"
    return 1
  fi
}

# Settle a tick-written FAIL before verifier dispatch, returning the reserved
# attempt if one was already reserved. No tokens are booked and the verifier
# log is never read: no verifier ran.
fail_attempt_before_verifier() {
  local repo_root="$1" state_yaml="$2" stage_id="$3" manifest_path="$4"
  local return_reserved_attempt="$5" card_conflict="${6:-}"
  local artefact="state/verifiers/${stage_id}.json"
  stamp_verifier_completion "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$return_reserved_attempt" "$card_conflict" || return 1
  settle_verifier_verdict "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path" fail
}

fail_attempt_on_leak_guard() {
  local repo="$1" yaml="$2" stage="$3" manifest="$4" card="$5" row spent
  write_leak_guard_verdict "$repo" "$stage" "$card" || return 1
  row="$(fix_loop_row "$yaml" "$stage")" || return 1
  if jq -e '.reassessment != null and .fix_loop.state == "open"' <<<"$row" >/dev/null; then
    local artefact="state/verifiers/${stage}.json"
    state_apply_json "$yaml" \
      '(.stages[] | select(.id == $id)) |= (.verifier_pid = null | .verifier_artefact = $artefact)' \
      --arg id "$stage" --arg artefact "$artefact" || return 1
    preserve_failed_work "$repo" "$yaml" "$stage" "$repo/$artefact" || true
    spent="$(fix_loop_spend "$repo" "$yaml" "$stage" "$row")" || return 1
    fix_loop_stop_between_verdicts "$repo" "$yaml" "$stage" fix-refused "$spent"
  else
    fail_attempt_before_verifier "$repo" "$yaml" "$stage" "$manifest" false
  fi
}

# The displayed current stage is the normal fast path. When a pipeline pair,
# restart or crash leaves another stage in progress, scan the recorded order
# so a completed verifier cannot be orphaned by the single display pointer.
CONSUMED_VERIFIER_STAGES=()
consume_orphaned_verifier_artefacts() {
  local repo_root="$1" state_yaml="$2" manifest_path="$3"
  local stage_id artefact verifier_pid
  CONSUMED_VERIFIER_STAGES=()

  while IFS=$'\t' read -r stage_id artefact verifier_pid; do
    [[ -n "$stage_id" && -n "$artefact" ]] || continue
    stacked_refuse_snapshot "$state_yaml" "$stage_id" "verifier artefact scan" || continue
    verifier_completion_ready "$repo_root/$artefact" "$verifier_pid" || continue
    log "stage ${stage_id} verifier artefact found by in-progress verdict scan; consuming"
    consume_verifier_artefact "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path"
    CONSUMED_VERIFIER_STAGES+=("$stage_id")
  done < <(state_json "$state_yaml" | jq -r '
    .stages[] | select(.status == "in_progress")
    | [.id, (.verifier_artefact // ""), (.verifier_pid // "")] | @tsv')
}

# A pause holds admission and landing. Only collect roles with final output;
# exits without output still go through the ordinary refusal and retry paths.
reap_paused_roles() {
  local repo_root="$1" state_yaml="$2" manifest_path="$3"
  local stage_id row artefact verifier_pid worker_pid envelope started_at on_snapshot
  local reaped=false
  while IFS= read -r stage_id; do
    validate_stage_id "$stage_id" || continue
    row="$(fix_loop_row "$state_yaml" "$stage_id")" || return 1
    jq -e '.status == "in_progress" and .verifier_route_fault.resume_armed != true' <<<"$row" >/dev/null || continue
    worker_pid="$(jq -r '.worker_pid // empty' <<<"$row")"
    if [[ -n "$worker_pid" ]] && kill -0 "$worker_pid" 2>/dev/null; then
      continue
    fi
    artefact="$(jq -r '.verifier_artefact // empty' <<<"$row")"
    verifier_pid="$(jq -r '.verifier_pid // empty' <<<"$row")"
    if [[ -n "$artefact" || -n "$verifier_pid" ]]; then
      [[ -n "$artefact" ]] || continue
      verifier_completion_ready "$repo_root/$artefact" "$verifier_pid" || continue
      jq -e '.verifier | strings | length > 0' <<<"$row" >/dev/null || continue
      stacked_refuse_snapshot "$state_yaml" "$stage_id" "paused verifier artefact" || continue
      consume_verifier_artefact "$repo_root" "$state_yaml" "$stage_id" "$artefact" "$manifest_path" true
      reaped=true
      continue
    fi
    [[ -n "$worker_pid" ]] || continue
    # Rows without an identity use legacy accounting on the ordinary path.
    jq -e '.worker | strings | length > 0' <<<"$row" >/dev/null || continue
    envelope="$(worker_envelope_path "$repo_root" "$stage_id")"
    [[ -f "$envelope" ]] || continue
    started_at="$(jq -r '.started_at // empty' <<<"$row")"
    on_snapshot=false
    if stacked_on_snapshot "$state_yaml" "$stage_id"; then on_snapshot=true; fi
    stacked_snapshot_worker "$repo_root" "$state_yaml" "$stage_id" reap || true
    reap_worker_handoff "$repo_root" "$state_yaml" "$stage_id" "$worker_pid" "$started_at" "$envelope" "$on_snapshot" paused
    reaped=true
  done < <(state_json "$state_yaml" | jq -r '.stages[] | select(.status == "in_progress") | .id')
  if [[ "$reaped" == true ]]; then
    commit_state_branch "$repo_root"
  fi
}

charge_held_start() {
  # Reaping or an automatic requeue earlier in this fire still counts as work.
  if [[ -n "${state_before_dispatch:-}" && "$(cksum < "$1/state/state.yaml")" == "$state_before_dispatch" ]]; then
    start_tick_kind=idle
  fi
}

operator_hold_dispatch_gate() {
  if budget_hold_in_force "$1"; then
    log "operator hold: refusing start for $2"
    budget_publish_hold_refusal "$1" "$2" || true
    charge_held_start "$1"
    return 1
  fi
}

# A worker session is eligible only after a mid-run limit exit has been
# preserved. Keep the original dispatch base, even if dev has since moved.
record_limit_resume() {
  local repo_root="$1" state_yaml="$2" stage="$3"
  local path="$repo_root/state/worker-sessions/$stage.json" tip base tmp
  [[ -f "$path" ]] || return 0
  tip="$(git -C "$(worktree_path_for_stage "$repo_root" "$stage")" rev-parse --verify HEAD)" || return 1
  base="$(state_json "$state_yaml" | jq -er --arg id "$stage" '.stages[] | select(.id == $id) | .dispatch_base_tip // empty')" || return 1
  tmp="$(mktemp "$path.XXXXXX")" || return 1
  if ! jq --arg tip "$tip" --arg base "$base" '.commit = $tip | .base = $base' "$path" >"$tmp" ||
     ! mv -f "$tmp" "$path"; then
    rm -f "$tmp"
    return 1
  fi
}

# The cost parser includes the entire second of started_at, across every
# transcript under this worktree. Wait for a strictly later second so a
# resumed dispatch cannot bill a preceding dispatch's usage again.
wait_for_resume_usage_second() {
  python3 - "$1" <<'PY'
import datetime as dt
import json
from pathlib import Path
import sys
import time

last = 0
for path in Path(sys.argv[1]).rglob("*.jsonl"):
    with path.open(encoding="utf-8", errors="replace") as transcript:
        for line in transcript:
            if '"usage"' not in line:
                continue
            try:
                record = json.loads(line)
            except ValueError:
                continue
            if not (record.get("message") or {}).get("usage"):
                continue
            timestamp = record.get("timestamp")
            if not timestamp:
                sys.exit(1)
            try:
                last = max(last, int(dt.datetime.fromisoformat(timestamp.replace("Z", "+00:00")).timestamp()))
            except ValueError:
                sys.exit(1)
deadline = time.monotonic() + 10
while int(time.time()) <= last:
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        sys.exit(1)
    time.sleep(min(remaining, 0.1))
PY
}

limit_resume_candidate() {
  local repo_root="$1" stage="$2" base_branch="$3" card_path="$4"
  local path="$repo_root/state/worker-sessions/$stage.json" record session tip base digest transcripts reason
  [[ -f "$path" ]] || return 1
  if ! record="$(jq -ce 'select(type == "object")' "$path")" ||
     ! session="$(jq -er '.session_id | select(type == "string" and test("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$"))' <<<"$record")"; then
    reason="invalid session record"
  elif [[ "$(agent_family_for_identity "$(sed -n 's/^- \*\*Worker:\*\* //p' "$card_path" | head -n1)")" != claude ]]; then
    reason="worker is not Claude"
  elif ! tip="$(jq -er '.commit // empty' <<<"$record")" ||
       ! base="$(jq -er '.base // empty' <<<"$record")"; then
    reason="no preserved mid-run limit exit"
  elif [[ ! "$tip" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ || ! "$base" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] ||
       ! git -C "$repo_root" cat-file -e "$tip^{commit}" 2>/dev/null ||
       ! git -C "$repo_root" merge-base --is-ancestor "$base" "$tip" 2>/dev/null; then
    reason="recorded commit or base is unavailable"
  elif ! git -C "$repo_root" merge-base --is-ancestor "$base" "refs/heads/$base_branch" 2>/dev/null; then
    reason="recorded base is no longer on the base branch"
  elif ! digest="$(shasum -a 256 <"$card_path")" ||
       [[ "${digest%% *}" != "$(jq -r '.card_sha256' <<<"$record")" ]]; then
    reason="stage card changed"
  elif ! transcripts="$(budget_transcript_dir "$(worktree_path_for_stage "$repo_root" "$stage")")" ||
       [[ ! -f "$transcripts/$session.jsonl" ]]; then
    reason="session transcript missing"
  elif ! wait_for_resume_usage_second "$transcripts"; then
    reason="clock could not pass the last recorded usage second"
  else
    printf '%s\n' "$record"
    return 0
  fi
  log "stage $stage starts afresh: $reason"
  return 1
}

refused_worker_resume() {
  local repo_root="$1" stage="$2" log_path="$3" started_at="$4"
  local session elapsed
  session="$(jq -er 'select(.resuming == true) | .session_id // empty' \
    "$repo_root/state/worker-sessions/$stage.json" 2>/dev/null)" || return 1
  elapsed="$(log_written_seconds_after_start "$log_path" "$started_at")" || return 1
  [[ "$elapsed" =~ ^[0-9]+$ ]] && (( elapsed <= USAGE_LIMIT_INSTANT_SECONDS )) &&
    grep -Fxq -- "No conversation found with session ID: $session" "$log_path"
}

reassessment_waiting() {
  local request="$1/state/pending-reassessment.json"
  [[ -f "$request" ]] && jq -e '(.deadline | type) == "number" and .deadline > now' "$request" >/dev/null
}

try_dispatch_tail() {
  reassessment_waiting "$1" && return 0
  stacked_try_dispatch_tail "$@" || pipeline_try_dispatch_tail "$@" || true
}

# The caller holds the repo lock. Return 0 to reserve this fire, 1 to
# continue selection after a drop or when an expired request can wait.
try_pending_reassessment() {
  local repo="$1" yaml="$2" request="$1/state/pending-reassessment.json"
  local stage diagnostic reason rc=0 busy
  local pc_tick_repair=true
  local -x AUTOMETTA_ACTOR=autometta-tick
  busy="$(state_json "$yaml" | jq -r '(.current_stage // "") != "" or any(.stages[]; .status == "in_progress")')" || return 0
  if [[ "$busy" == true ]]; then
    reassessment_waiting "$repo"
    return
  fi
  if budget_pause_active "$repo" || ! budget_check_caps "$repo"; then
    return 0
  fi
  if ! declare -F pc_reassessment_locked >/dev/null; then
    source "$script_dir/phat-controller.sh" --tick-repair-library
  fi
  stage="$(jq -er '.stage | strings' "$request")" || stage=""
  if ! validate_stage_id "$stage"; then
    stage=""
    reason="invalid request stage"
  else
    diagnostic="$(pc_reassessment_locked reassess "$repo" "$stage" "$request" pending 2>&1)" || rc=$?
    if (( rc == 0 || rc == 75 )); then
      [[ -z "$diagnostic" ]] || printf '%s\n' "$diagnostic" >&2
      return 0
    fi
    reason="$(printf '%s' "$diagnostic" | redact_stage_paths "$repo" "$stage" refusal)" || reason=""
  fi
  reason="stage ${stage:-unknown} pending reassessment dropped: ${reason:-reassessment exited $rc}"
  log "$reason"
  escalation_write "$repo" "$stage" controller-nonblocking "$reason" >/dev/null ||
    log "could not escalate dropped reassessment for $stage"
  rm -f "$request" || log "could not remove dropped reassessment for $stage"
  return 1
}

# Dispatch at most one eligible pending stage. This is shared by the ordinary
# empty-queue path and the terminal landing path: one fire may advance two
# different stages, but never makes two transitions on the same stage.
PENDING_STAGE_FOUND=false
dispatch_pending_stage_if_available() {
  local repo_root="$1" state_yaml="$2" manifest_path="$3"
  local next_stage base_branch
  PENDING_STAGE_FOUND=false
  [[ -z "$(fix_loop_stage "$state_yaml")" ]] || return 0
  [[ -z "$(stacked_active_dependant "$state_yaml")" ]] || return 0
  if [[ -f "$repo_root/state/pending-reassessment.json" ]] &&
     try_pending_reassessment "$repo_root" "$state_yaml"; then
    return 0
  fi
  # Selection steps over terminal stages and pending stages whose declared
  # gate is not met. Neither case is a state transition or a failure.
  base_branch="$(resolve_base_branch "$repo_root" "$manifest_path")"
  if [[ -z "$base_branch" ]]; then
    log "could not resolve a base branch for pending-stage selection in ${repo_root}"
    return 0
  fi
  next_stage="$(select_next_dispatchable_stage "$state_yaml" "$repo_root" "$base_branch")"
  if [[ -z "$next_stage" ]]; then
    return 0
  fi

  PENDING_STAGE_FOUND=true
  local active_pair_tail
  active_pair_tail="$(state_json "$state_yaml" | jq -r '
    .pipeline_pair.tail as $tail
    | .stages[] | select(.id == $tail and .status == "in_progress") | .id')" || return 1
  if [[ -n "$active_pair_tail" ]]; then
    log "dispatch held: ${next_stage} waits for pipeline tail ${active_pair_tail} in progress"
    return 0
  fi
  operator_hold_dispatch_gate "$repo_root" "$next_stage" || return 0
  if ! validate_stage_id "$next_stage"; then
    log "rejecting malformed pending stage id ${next_stage} in ${repo_root}"
    budget_halt "$repo_root" "invalid-stage-id"
    return 1
  fi
  local card_path now_iso
  card_path="$(stage_card_for_id "$repo_root" "$next_stage" "$manifest_path")"
  if [[ -n "$card_path" ]]; then
    local probe_rc=0 candidate candidate_card
    probe_worker_quota "$repo_root" "$state_yaml" "$next_stage" || probe_rc=$?
    if (( probe_rc == 1 )); then
      while IFS= read -r candidate; do
        validate_stage_id "$candidate" || continue
        candidate_card="$(stage_card_for_id "$repo_root" "$candidate" "$manifest_path")"
        [[ -f "$candidate_card" ]] || continue
        if probe_worker_quota "$repo_root" "$state_yaml" "$candidate"; then
          log "quota hold: ${next_stage} stays pending; selected ${candidate} for dispatch"
          next_stage="$candidate"
          card_path="$candidate_card"
          break
        fi
      done < <(quiet_dispatch_scan=true select_next_dispatchable_stage "$state_yaml" "$repo_root" "$base_branch" "$next_stage")
    fi
  fi
  if [[ -z "$card_path" ]]; then
    log "stage card missing for ${next_stage} in ${repo_root}"
  elif ! gui_battery_dispatch_gate "$repo_root" "$next_stage" "$card_path"; then
    return 0
  elif ! quota_gate_role_dispatch "$repo_root" "$state_yaml" "$next_stage" worker; then
    log "not dispatching worker for ${next_stage}: provider-window reserve held"
  elif ! budget_gate_dispatch "$repo_root" "worker dispatch for ${next_stage}"; then
    # Refuse before any state is mutated and before a run worktree is cut,
    # so a gated stage stays cleanly pending for the next window rather than
    # being left in_progress with nothing running.
    log "not dispatching worker for ${next_stage}: budget gate refused"
  elif ! network_preflight_ok; then
    # Same position in the chain, and for the same reason: nothing is
    # reserved, nothing is counted, and no worktree is cut. Ported here from
    # stage 108, which was written against the inline dispatch block this
    # function replaced.
    log "dispatch deferred: network preflight failed (${NETWORK_PREFLIGHT_REASON}); worker for ${next_stage} stays pending"
  elif ! worker_admission_routes_ok "$repo_root" "$next_stage" "$card_path"; then
    return 0
  else
    # Captured immediately after the gate passed: records which rule let
    # this worker start, so its verifier can still land the stage later
    # even if the clock has since crossed back into a protected window.
    local next_stage_reserve_exempt=false
    [[ "$QUOTA_GATE_RESOLVED_WINDOW" == "overnight" || "$QUOTA_GATE_RESOLVED_WINDOW" == "drain-ignore-reserve" ]] \
      && next_stage_reserve_exempt=true
    local work_dir dispatch_base_tip worktree_rc=0 resume_record="" resume_session="" signature
    local -a cut_args=()
    if resume_record="$(limit_resume_candidate "$repo_root" "$next_stage" "$base_branch" "$card_path")"; then
      cut_args=(resume "$(jq -r '.commit' <<<"$resume_record")")
    fi
    work_dir="$(ensure_run_worktree "$repo_root" "$next_stage" "$base_branch" "$card_path" ${cut_args[@]+"${cut_args[@]}"})" || worktree_rc=$?
    if (( worktree_rc == 0 )) && [[ -n "$resume_record" && -n "$work_dir" ]]; then
      # Resolve relative MCP paths in the rebuilt checkout, where Claude
      # will actually read them. The pin is still a clean checkout here,
      # so a flags mismatch can safely re-cut from the current base.
      if signature="$("$script_dir/spawn-worker.sh" --resume-signature "$card_path" "$repo_root" "$work_dir")" &&
         jq -e --argjson sig "$signature" '
           .card_sha256 == $sig.card_sha256 and .flags_sha256 == $sig.flags_sha256
         ' <<<"$resume_record" >/dev/null; then
        resume_session="$(jq -r '.session_id' <<<"$resume_record")"
        local original_base
        original_base="$(jq -r '.base' <<<"$resume_record")"
        # Leave the pinned tree on disk, but put the run branch and index
        # back on the original base so the verifier sees the whole change.
        if ! git -C "$work_dir" reset --mixed "$original_base" >/dev/null ||
           ! skip_tracked_run_state "$work_dir" ||
           ! assert_run_worktree_state_link "$repo_root" "$next_stage"; then
          worktree_rc=1
        fi
      else
        log "stage $next_stage starts afresh: card or launch flags changed"
        work_dir="$(ensure_run_worktree "$repo_root" "$next_stage" "$base_branch" "$card_path")" || worktree_rc=$?
      fi
    fi
    if (( worktree_rc == 2 )); then
      return 0
    fi
    if (( worktree_rc != 0 )) || [[ -z "$work_dir" ]]; then
      log "could not cut a run worktree for ${next_stage} in ${repo_root} from ${base_branch}, stalling stage"
      state_apply_json "$state_yaml" \
        '(.stages[] | select(.id == $id)).status = "stalled" | (.stages[] | select(.id == $id)).stall_marker = "run_worktree_failed"' \
        --arg id "$next_stage"
      pipeline_release_tails "$state_yaml" "$next_stage"
      stage_record_failure "$repo_root" "$state_yaml" "$next_stage"
    else
      dispatch_base_tip="$(git -C "$work_dir" rev-parse HEAD 2>/dev/null || true)"
      if [[ -z "$dispatch_base_tip" ]]; then
        log "could not record dispatch base tip for ${next_stage} in ${repo_root}, stalling stage"
        state_apply_json "$state_yaml" \
          '(.stages[] | select(.id == $id)).status = "stalled" | (.stages[] | select(.id == $id)).stall_marker = "dispatch_base_tip_unresolved"' \
          --arg id "$next_stage"
        pipeline_release_tails "$state_yaml" "$next_stage"
        stage_record_failure "$repo_root" "$state_yaml" "$next_stage"
        return 0
      fi
      now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      state_apply_json "$state_yaml" \
        '(.stages[] | select(.id == $id)) |= (
           .status = "in_progress" | .started_at = $now | .base_branch = $base
           | .dispatch_base_tip = $dispatch_base_tip | .reserve_exempt = $exempt
           | del(.lands_after, .stacked, .stack_snapshot, .pair_rebased_onto))
         | (if (.pipeline_pair.tail // "") == $id then del(.pipeline_pair) else . end) | .current_stage = $id' \
        --arg id "$next_stage" --arg now "$now_iso" --arg base "$base_branch" --arg dispatch_base_tip "$dispatch_base_tip" \
        --argjson exempt "$next_stage_reserve_exempt"
      local worker_spawn_rc=0
      spawn_worker_for_stage "$card_path" "$repo_root" "$work_dir" "$resume_session" || worker_spawn_rc=$?
      if (( worker_spawn_rc == 5 )) && [[ -n "$resume_session" ]]; then
        rm -f "$repo_root/state/worker-sessions/$next_stage.json"
        state_apply_json "$state_yaml" '
          (.stages[] | select(.id == $id)) |= (.status = "pending" | .started_at = null | .worker_pid = null)
          | .current_stage = null' --arg id "$next_stage"
        log "stage $next_stage starts afresh: card or launch flags changed before resume"
      elif (( worker_spawn_rc != 0 )); then
        halt_dispatch_configuration_fault "$repo_root" "$next_stage" worker
        log "stage ${next_stage} halted: worker dispatch command failed before an agent started (dispatch-configuration-fault, exit ${worker_spawn_rc})"
      else
        if [[ -n "$resume_session" ]]; then
          log "stage $next_stage resumed Claude worker session $resume_session"
        fi
        budget_dispatch_started "$repo_root" "$next_stage" worker
      fi
    fi
  fi
}

observe_run_history() {
  local repo_root="$1" store="$2" enabled=false
  if [[ "$(git -C "$repo_root" config --local --no-includes --type=bool --get autometta.runHistory 2>/dev/null)" == true ]]; then
    enabled=true
  fi
  if [[ "$enabled" == true || -f "$store/cursor.json" ]]; then
    python3 -B "$script_dir/lib/run_history.py" "$repo_root" "$store" "$enabled" \
      || log "run history: observation failed for ${repo_root}; see the tick error log"
  fi
}

process_repo() {
  local repo_root="$1"
  local manifest_path="${2:-}"
  local profile_repo
  profile_repo="$(basename "$repo_root")"

  if ! acquire_repo_lock "$repo_root"; then
    log "tick already in progress for ${repo_root}, skipping"
    return 0
  fi
  profile_lap "$profile_repo" "lock"

  local history_store="" history_git_dir
  if history_git_dir="$(git -C "$repo_root" rev-parse --absolute-git-dir 2>/dev/null)"; then
    history_store="$history_git_dir/autometta-run-history"
    observe_run_history "$repo_root" "$history_store"
  fi

  run_heartbeat "$repo_root"
  profile_lap "$profile_repo" "heartbeat"

  warn_if_vendor_stale "$repo_root" || true
  profile_lap "$profile_repo" "vendor-stale"

  # Never `_process_repo_locked ... || rc=$?`: bash suspends errexit for a
  # function called in a condition, all the way down through every subshell
  # it starts, so a failing step would carry on to dispatch. The subshell
  # keeps errexit live inside and confines its exit to this repo's fire.
  local rc=0 caller_errexit=false
  [[ "$-" != *e* ]] || caller_errexit=true
  set +e
  (
    set -e
    local quota_state_due=false quota_data_holds='[]'
    _process_repo_locked "$repo_root" "$manifest_path"
    rc=$?
    (( rc == 0 )) || exit "$rc"
    if [[ "$quota_state_due" == true ]]; then
      quota_write_repo_state "$repo_root" "$quota_data_holds"
    fi
  )
  rc=$?
  [[ "$caller_errexit" != true ]] || set -e
  profile_lap "$profile_repo" "dispatch"

  if [[ -n "$history_store" ]]; then
    observe_run_history "$repo_root" "$history_store"
  fi

  escalations_scan "$repo_root" || true

  # Runs after the tick's own dispatch decision, not before: a stage that
  # goes pending -> in_progress in this same tick must already be reflected
  # in state.yaml for the "only when actually doing work" check below to see
  # it, rather than lagging a full tick behind.
  ensure_tmux_viewer "$repo_root"
  profile_lap "$profile_repo" "tmux-viewer"

  sweep_repo_retention "$repo_root"
  profile_lap "$profile_repo" "retention"

  release_repo_lock "$repo_root"
  return $rc
}

# File drift is stale; a behind stamp over current files is only cosmetic.
#
# It is a warning and only ever a warning. A stale copy still dispatches: the
# operator decides when to take a release, and a tick that refused to work
# until someone ran a refresh would turn a housekeeping note into an outage.
#
# Once per repo per pass. process_repo is called once per subscriber per tick
# fire, so the guard below is belt and braces -- it is what makes "once per
# pass" a property of the code rather than of the caller.
vendor_staleness_warned=""
autometta_sha_this_pass=""

warn_if_vendor_stale() {
  local repo_root="$1"
  local stamp="$repo_root/$autometta_vendor_stamp_name"
  [[ -f "$stamp" ]] || return 0

  case "$vendor_staleness_warned" in
    *"|${repo_root}|"*) return 0 ;;
  esac
  vendor_staleness_warned="${vendor_staleness_warned}|${repo_root}|"

  local vendored_from
  vendored_from="$(autometta_vendor_stamp_field "$stamp" vendored_from)"
  vendored_from="$(printf '%s' "$vendored_from" | tr -d '[:space:]')"

  autometta_resolve_root "$(autometta_self_root "$script_dir")"
  if [[ -z "$autometta_sha_this_pass" ]]; then
    autometta_sha_this_pass="$(autometta_root_sha "$AUTOMETTA_ROOT_RESOLVED")"
  fi

  local drifted_files current_count
  drifted_files="$(autometta_vendor_drifted_files "$repo_root" "$AUTOMETTA_ROOT_RESOLVED")"
  if [[ -n "$drifted_files" ]]; then
    log "stale vendor: ${repo_root} holds the contract from ${vendored_from:-unknown}, autometta is at ${autometta_sha_this_pass}; drifted files: ${drifted_files//$'\n'/, }; dispatch continues; run: autometta refresh-repo ${repo_root}"
  elif [[ -n "$vendored_from" && -n "$autometta_sha_this_pass" && "$autometta_sha_this_pass" != unknown && "$vendored_from" != "$autometta_sha_this_pass" ]]; then
    current_count="$(autometta_vendored_files | awk 'NF {n++} END {print n+0}')"
    log "vendor stamp behind: ${repo_root}, ${current_count} vendored files current; dispatch continues; run: autometta refresh-repo ${repo_root}"
  fi
  return 0
}

# Best-effort: walk the per-agent liveness registry and surface stalls /
# overruns into state/heartbeat.json. Never fatal; the heartbeat itself
# is a watchdog, not a gate.
#
# The build check is controller-wide. Main fills this cache before starting
# the first subscriber, so each subshell inherits the same result and no
# repo lock is held while waiting for the controller-wide work.
heartbeat_build_check_json=""
refresh_heartbeat_build_check() {
  [[ -n "$heartbeat_build_check_json" ]] && return 0
  heartbeat_build_check_json="$("$script_dir/heartbeat.sh" --build-check-json 2>/dev/null || true)"
  if ! printf '%s' "$heartbeat_build_check_json" | jq -e '
    (.status == "current" or .status == "stale" or .status == "unreadable") and
    (.stale | type == "boolean") and
    ((.installed_sha == null) or (.installed_sha | type == "string")) and
    ((.checkout_sha == null) or (.checkout_sha | type == "string")) and
    (.checked_at | type == "string")' >/dev/null 2>&1; then
    heartbeat_build_check_json="$(jq -nc --arg checked_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      '{status:"unreadable",stale:false,installed_sha:null,checkout_sha:null,checked_at:$checked_at}')"
  fi
}

run_heartbeat() {
  local repo_root="$1"
  if [[ -x "$script_dir/heartbeat.sh" ]]; then
    local heartbeat_output
    refresh_heartbeat_build_check
    heartbeat_output="$(AUTOMETTA_BUILD_CHECK_JSON="$heartbeat_build_check_json" \
      "$script_dir/heartbeat.sh" "$repo_root" 2>&1 || true)"
    while IFS= read -r heartbeat_line; do
      # `if`, not `[[ ]] &&`: on empty output the herestring still feeds one
      # empty line, and a guard-list returning 1 as the loop's last body
      # command becomes the loop's own status, run_heartbeat's return value,
      # and under set -e the death of the whole fleet tick.
      if [[ -n "$heartbeat_line" ]]; then
        log "heartbeat: $heartbeat_line"
      fi
    done <<<"$heartbeat_output"
  fi
}

# Best-effort: keep the autometta-<repo> tmux viewer alive whenever the
# loop is actually doing work for a repo. Idempotent and non-fatal —
# cron runs without a TTY, but `tmux new-session -d` does not need one.
#
# "Actually doing work" is current_stage being non-null. Without this
# check, ensure_tmux_viewer ran (and resurrected) a session for every
# enabled repo on every tick, so repos halted for weeks kept their dash
# session alive forever. dash_active_at is stamped in budget.json each
# time this fires with a live stage, so reap_idle_dash_sessions has a
# durable "last actually active" signal distinct from the loop heartbeat:
# tick_count and last_tick_at record every tick, including idle ticks.
ensure_tmux_viewer() {
  local repo_root="$1"
  if ! command -v tmux >/dev/null 2>&1; then
    return 0
  fi
  local state_yaml="$repo_root/state/state.yaml"
  local current_stage=""
  if [[ -f "$state_yaml" ]]; then
    current_stage="$(state_json "$state_yaml" 2>/dev/null | jq -r '.current_stage // empty' 2>/dev/null || true)"
  fi
  if [[ -z "$current_stage" || "$current_stage" == "null" ]]; then
    return 0
  fi
  if [[ -f "$(budget_file "$repo_root")" ]]; then
    budget_write_atomic "$repo_root" ".dash_active_at = $(date -u +%s)" 2>/dev/null || true
  fi
  "$script_dir/attach.sh" --ensure "$repo_root" >/dev/null 2>&1 || true
}

# reap_idle_dash_sessions: kill autometta-<slug> tmux viewers that no
# longer earn a live session — the subscriber is disabled or retired
# (<slug>.yaml.disabled), or the repo has had no current_stage (per
# dash_active_at) for more than AUTOMETTA_DASH_IDLE_HOURS (default 24). An
# attached operator always wins: tmux list-clients non-empty skips the
# session regardless of the repo's state, exactly like ensure_tmux_viewer
# skips spawning one for an idle repo.
#
# Only sessions this tool owns are candidates, by the same rule as
# attach.sh's viewer_sessions: the slug must belong to a registered
# subscriber, enabled or not. A session whose name merely shares the prefix
# (an operator's own `autometta-dash-run`) is left alone; the cost is that a
# viewer whose subscriber file was deleted outright is no longer reaped.
reap_idle_dash_sessions() {
  if ! command -v tmux >/dev/null 2>&1; then
    return 0
  fi
  # Deprecated for one release: PHAT_CONTROLLER_DASH_IDLE_HOURS.
  local idle_seconds=$(( ${AUTOMETTA_DASH_IDLE_HOURS:-${PHAT_CONTROLLER_DASH_IDLE_HOURS:-24}} * 3600 ))
  local now_epoch
  now_epoch="$(date -u +%s)"
  local registry
  registry="$(sort_subscribers; list_disabled_subscribers)"

  local session
  while IFS= read -r session; do
    [[ -n "$session" ]] || continue
    [[ "$session" == autometta-* ]] || continue

    local slug="${session#autometta-}"
    local matched_file="" matched_repo=""
    local subscriber_file candidate_repo
    while IFS= read -r subscriber_file; do
      [[ -n "$subscriber_file" ]] || continue
      candidate_repo="$(read_subscriber_field "$subscriber_file" "repo_path")"
      [[ -n "$candidate_repo" ]] || continue
      if [[ "$(session_slug "$candidate_repo")" == "$slug" ]]; then
        matched_file="$subscriber_file"
        matched_repo="$candidate_repo"
        break
      fi
    done <<< "$registry"

    [[ -n "$matched_repo" ]] || continue

    if [[ -n "$(tmux list-clients -t "=$session" 2>/dev/null)" ]]; then
      continue
    fi

    if [[ "$matched_file" == *.yaml.disabled \
        || "$(read_subscriber_field "$matched_file" "enabled")" != "true" ]]; then
      tmux kill-session -t "=$session" 2>/dev/null || true
      log "dash reaper: killed ${session} (subscriber disabled: ${matched_repo})"
      continue
    fi

    local budget_path="$matched_repo/state/budget.json"
    local last_active=0
    if [[ -f "$budget_path" ]]; then
      last_active="$(jq -r '.dash_active_at // 0' "$budget_path" 2>/dev/null || echo 0)"
      [[ "$last_active" =~ ^[0-9]+$ ]] || last_active=0
    fi
    if (( now_epoch - last_active > idle_seconds )); then
      tmux kill-session -t "=$session" 2>/dev/null || true
      log "dash reaper: killed ${session} (idle >${idle_seconds}s, no current_stage: ${matched_repo})"
    fi
  done < <(tmux list-sessions -F '#S' 2>/dev/null || true)
}

# sweep_repo_retention: per-repo housekeeping run after every tick.
# - state/recent-agents/*.json older than AUTOMETTA_RECENT_AGENT_RETENTION_DAYS
#   (default 30) are deleted; this also caps what agent-ticker.sh's RECENT
#   pane can ever show.
# - state/logs/*.log (worker/verifier logs, the audit trail) are never
#   deleted in v1, only gzip'd once older than
#   AUTOMETTA_WORKER_LOG_GZIP_DAYS (default 30).
# - run worktrees whose stage is finished with them, via reap-worktrees.sh.
# Best-effort and silent, like run_heartbeat: housekeeping is not a gate.
sweep_repo_retention() {
  local repo_root="$1"
  # The reaper prints only when it acts on or reports a worktree, so a
  # quiet tick stays quiet. It refuses to remove anything in_progress,
  # dirty, or awaiting integration; see reap-worktrees.sh.
  local reap_line
  while IFS= read -r reap_line; do
    [[ -n "$reap_line" ]] || continue
    log "$reap_line"
  done < <("$script_dir/reap-worktrees.sh" "$repo_root" 2>/dev/null || true)
  local recent_dir="$repo_root/state/recent-agents"
  # Deprecated for one release: PHAT_CONTROLLER_RECENT_AGENT_RETENTION_DAYS.
  local recent_retention_days="${AUTOMETTA_RECENT_AGENT_RETENTION_DAYS:-${PHAT_CONTROLLER_RECENT_AGENT_RETENTION_DAYS:-30}}"
  if [[ -d "$recent_dir" ]]; then
    local f
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      rm -f "$f"
    done < <(find "$recent_dir" -maxdepth 1 -name '*.json' -type f -mtime "+${recent_retention_days}" 2>/dev/null || true)
  fi

  local logs_dir="$repo_root/state/logs"
  # Deprecated for one release: PHAT_CONTROLLER_WORKER_LOG_GZIP_DAYS.
  local gzip_days="${AUTOMETTA_WORKER_LOG_GZIP_DAYS:-${PHAT_CONTROLLER_WORKER_LOG_GZIP_DAYS:-30}}"
  if [[ -d "$logs_dir" ]] && command -v gzip >/dev/null 2>&1; then
    local lf
    while IFS= read -r lf; do
      [[ -n "$lf" ]] || continue
      gzip -f "$lf" 2>/dev/null || true
    done < <(find "$logs_dir" -maxdepth 1 -name '*.log' -type f -mtime "+${gzip_days}" 2>/dev/null || true)
  fi
}

# sweep_controller_log_retention: controller-wide (not per-repo) sweep of
# ~/.autometta/log/tick-YYYY-MM-DD.log files older than
# AUTOMETTA_LOG_RETENTION_DAYS (default 14). Runs once per tick fire,
# before the subscriber loop.
sweep_controller_log_retention() {
  [[ -d "$controller_log_dir" ]] || return 0
  # Deprecated for one release: PHAT_CONTROLLER_LOG_RETENTION_DAYS.
  local retention_days="${AUTOMETTA_LOG_RETENTION_DAYS:-${PHAT_CONTROLLER_LOG_RETENTION_DAYS:-14}}"
  local f
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    rm -f "$f"
    log "retention: deleted tick log ${f} (older than ${retention_days}d)"
  done < <(find "$controller_log_dir" -maxdepth 1 -name 'tick-*.log' -type f -mtime "+${retention_days}" 2>/dev/null || true)
}

_process_repo_locked() {
  local repo_root="$1"
  local manifest_path="${2:-}"
  local state_yaml="$repo_root/state/state.yaml"

  local yq_rc=0
  ensure_yq_or_halt "$repo_root" || yq_rc=$?
  case "$yq_rc" in
    0) ;;
    2) return 0 ;; # A single miss is a skipped fire.
    *) return "$yq_rc" ;;
  esac

  "$script_dir/lesson-receipts.sh" reconcile "$repo_root" >/dev/null 2>&1 || true

  # Budget-integrity guard: never dispatch against a budget that cannot be
  # read. A missing, empty or corrupt budget.json reads as "no cap hit" to
  # every jq comparison, so it would otherwise lift every cap at once. The
  # file is left exactly as found (not repaired, moved or recreated) and
  # this repo sits out every fire until the operator restores it.
  if ! budget_readable "$repo_root"; then
    log "budget-integrity: $(budget_file "$repo_root") is missing, empty or not a JSON object; dispatch refused (manual recovery required)"
    return 1
  fi

  # State-integrity guard: never dispatch against a corrupt/empty state.yaml.
  # state.yaml is gitignored with no remote copy, so if it has been truncated
  # we auto-restore the rolling .bak written by state_apply_json; failing
  # that, halt loudly rather than proceed against (or re-initialise over)
  # lost stage history. This runs before the heartbeat stamp so a restored
  # state records this tick through the normal guarded writer.
  local state_restored=false
  if [[ ! -s "$state_yaml" ]] || ! state_json "$state_yaml" 2>/dev/null \
       | jq -e 'type == "object" and (.stages | type == "array")' >/dev/null 2>&1; then
    if [[ -s "${state_yaml}.bak" ]] && state_json "${state_yaml}.bak" 2>/dev/null \
         | jq -e 'type == "object" and (.stages | type == "array")' >/dev/null 2>&1; then
      cp -p "${state_yaml}.bak" "$state_yaml"
      state_restored=true
      log "state-integrity: ${state_yaml} was corrupt/empty; restored from .bak"
    else
      budget_halt "$repo_root" "state-corrupt"
      log "state-integrity: ${state_yaml} corrupt/empty and no valid .bak; halted (manual recovery required)"
      return 0
    fi
  fi

  # The repo heartbeat means the loop ran, not that it dispatched. Stamp it
  # before budget, pause, gate and empty-queue paths can return, using the
  # single guarded state writer that also maintains state.yaml.bak.
  state_apply_json "$state_yaml" \
    '.last_tick_at = $now | .tick_count = ((.tick_count // 0) + 1)' \
    --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if [[ "$state_restored" == "true" ]]; then
    log "state-integrity: heartbeat stamped after recovery; stopping this tick before queue work"
    return 0
  fi

  # The reader ran once for this tick fire. Persist only its sanitised result
  # for the dashboard surfaces; no publisher payload or credential field can
  # cross this seam.
  quota_state_due=true

  budget_ensure_window "$repo_root"
  budget_publish_pause_lifecycle "$repo_root"

  local due_cutoff
  due_cutoff="$(budget_apply_hold_cutoff "$repo_root")" || return 1
  if [[ -n "$due_cutoff" ]]; then
    log "operator hold: cutoff reached at $due_cutoff for $repo_root"
  fi

  local overrun
  if overrun="$(budget_overrun "$repo_root" --changes)" && [[ -n "$overrun" ]]; then
    log "budget overrun: ${repo_root}: ${overrun}. The repo halts at its next budget check and counters reset at the next UTC day."
  fi

  # A reserve pause may clear early when the current reading shows room.
  quota_pause_clear_if_reset "$repo_root" || true

  # A drain is a deliberate, time-boxed lift of the token cap, so it says so
  # in the log for every tick it is in force. A cap that moved silently is
  # indistinguishable from a cap that was never there.
  local drain_cap
  if drain_cap="$(budget_drain_active "$repo_root" 2>/dev/null)" && [[ -n "$drain_cap" ]]; then
    local drain_expires
    drain_expires="$(jq -r '.expires_at // 0' "$(budget_drain_file)" 2>/dev/null || echo 0)"
    log "drain active for ${repo_root}: token cap ${drain_cap} until $(date -r "$drain_expires" '+%Y-%m-%d %H:%M %Z' 2>/dev/null || echo "$drain_expires")"
  fi

  local budget_rc=0
  budget_check_caps "$repo_root" || budget_rc=$?
  # Report an overrun during a pause, but latch it only on return to
  # admission. An existing halt or unreadable budget still stops collection.
  if (( budget_rc == 0 || budget_rc == 1 )) && budget_pause_active "$repo_root"; then
    local paused_until_epoch paused_reason_text budget_path_p
    budget_path_p="$(budget_file "$repo_root")"
    paused_until_epoch="$(jq -r '.paused_until // 0' "$budget_path_p")"
    paused_reason_text="$(jq -r '.paused_reason // "provider limit"' "$budget_path_p")"
    log "paused ${repo_root} until $(date -r "$paused_until_epoch" '+%Y-%m-%d %H:%M %Z' 2>/dev/null || echo "$paused_until_epoch"): ${paused_reason_text}"
    reap_paused_roles "$repo_root" "$state_yaml" "$manifest_path"
    return 0
  fi

  case "$budget_rc" in
    0)
      ;;
    2)
      local existing_reason budget_path
      budget_path="$(budget_file "$repo_root")"
      existing_reason="$(jq -r '.halt_reason // "unknown"' "$budget_path")"
      if budget_should_log_halt "$repo_root" "$existing_reason"; then
        log "halted ${repo_root} (reason already recorded: ${existing_reason})"
      fi
      return 0
      ;;
    1)
      local cap_name="${BUDGET_CHECK_LAST_HIT:-unknown-cap}"
      budget_halt "$repo_root" "$cap_name"
      log "halted ${repo_root} due to ${BUDGET_CHECK_ALL_HITS:-$cap_name}"
      return 0
      ;;
    *)
      log "budget_check_caps returned unexpected code ${budget_rc} for ${repo_root}"
      return 1
      ;;
  esac

  settle_ended_evidence_waits "$state_yaml" || return 1
  local loop_stage loop_row start_tick_kind=work state_before_dispatch
  local collecting_reassessment=false current_stage
  state_before_dispatch="$(cksum < "$state_yaml")"
  loop_stage="$(fix_loop_stage "$state_yaml")"
  if [[ -n "$loop_stage" ]]; then
    local workers other pid snapshot started waiting="" worker_clock_stalled=false
    workers="$(state_json "$state_yaml" | jq -r --arg id "$loop_stage" '
      .stages[] | select(.id != $id and .status == "in_progress" and .worker_pid != null)
      | [.id, .worker_pid, (.stacked.head == $id and .stacked.cut_commit != null
          and .dispatch_base_tip == .stacked.cut_commit), (.started_at // "")] | @tsv')" || return 1
    while IFS=$'\t' read -r other pid snapshot started; do
      [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null || continue
      supervise_worker_clock "$repo_root" "$state_yaml" "$other" "$manifest_path" "$pid" "$started"
      if [[ "$snapshot" != true ]]; then
        waiting="${waiting:+$waiting, }$other"
      fi
    done <<<"$workers"
    if [[ -n "$waiting" ]]; then
      log "stage $loop_stage fix loop waiting for worker on $waiting"
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi
    loop_row="$(fix_loop_row "$state_yaml" "$loop_stage")"
    if [[ "$(jq -r .status <<<"$loop_row")" == verifier_failed ]]; then
      fix_loop_drive "$repo_root" "$state_yaml" "$loop_stage" "$loop_row" "$manifest_path"
      # Only an armed reassessment of this stage can continue. Its prior
      # verifier artefact has been archived and neither role needs reaping.
      loop_row="$(state_json "$state_yaml" | jq -c --arg id "$loop_stage" '
        select(.current_stage == $id) | .stages[]
        | select(.id == $id and .status == "in_progress" and .reassessment.candidate != null
          and .worker_pid == null and .verifier_pid == null and .verifier_artefact == null
          and .verifier_started_at == null)')" || return 1
      if [[ -z "$loop_row" ]]; then
        budget_increment_tick "$repo_root" "$start_tick_kind"
        commit_state_branch "$repo_root"
        return 0
      fi
      collecting_reassessment=true
      current_stage="$loop_stage"
    fi
  fi

  if [[ "$collecting_reassessment" == false ]]; then
    pipeline_release_tails_of_failed_heads "$state_yaml"
    auto_retry_dead_workers "$repo_root" "$state_yaml"
    current_stage="$(state_json "$state_yaml" | jq -r '.current_stage')"
  fi

  # Work versus idle polling (card 37). A tick charges clock_ticks_used only
  # when it supervises a stage in flight or dispatches a queued one; a tick
  # that finds nothing to do charges idle_ticks_used, which halts nothing.
  # A hold refusal sets start_tick_kind for paths that only tried a start.
  # A landing still charges work when its same-tick successor is held.
  local tick_kind="idle"

  if [[ "$current_stage" == null || -z "$current_stage" ]]; then
    local stacked_head
    stacked_head="$(state_json "$state_yaml" | jq -r '
      first(.stages[] | select(.status == "in_progress" and .stacked.cut_commit != null
        and .dispatch_base_tip == .stacked.cut_commit) | .stacked.head) // empty')"
    if [[ -n "$stacked_head" ]]; then
      stacked_after_head_resolution "$state_yaml" "$stacked_head"
      current_stage="$(state_json "$state_yaml" | jq -r '.current_stage')"
    fi
  fi

  # Keep the single current-stage path below unchanged when it is the only
  # in-progress stage. A second in-progress stage means current_stage is no
  # longer a complete representation of verdicts that may be ready.
  local in_progress_elsewhere=""
  if [[ "$collecting_reassessment" == false ]]; then
    in_progress_elsewhere="$(state_json "$state_yaml" | jq -r --arg current "$current_stage" \
      '.stages[] | select(.status == "in_progress" and .id != $current) | .id' | head -n1)"
  fi
  if [[ -n "$in_progress_elsewhere" ]]; then
    consume_orphaned_verifier_artefacts "$repo_root" "$state_yaml" "$manifest_path"
    if (( ${#CONSUMED_VERIFIER_STAGES[@]} > 0 )); then
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      current_stage="$(stacked_returned_after_landing "$repo_root" "$state_yaml" "${CONSUMED_VERIFIER_STAGES[@]}")" || return 1
      [[ -n "$current_stage" ]] || return 0
    fi
  fi

  if [[ "$current_stage" == null || -z "$current_stage" ]]; then
    dispatch_pending_stage_if_available "$repo_root" "$state_yaml" "$manifest_path"
    [[ "$PENDING_STAGE_FOUND" == "true" ]] && tick_kind="$start_tick_kind"
    budget_increment_tick "$repo_root" "$tick_kind"
    commit_state_branch "$repo_root"
    return
  fi

  while :; do
    tick_kind="work"
    if ! validate_stage_id "$current_stage"; then
      log "rejecting malformed current_stage id ${current_stage} in ${repo_root}"
      budget_halt "$repo_root" "invalid-stage-id"
      return 1
    fi
    local current_row current_status route_recovered=false route_resume
    current_row="$(state_json "$state_yaml" | jq -c --arg id "$current_stage" '
      first(.stages[] | select(.id == $id)) // null')" || return 1
    current_status="$(jq -r '.status // empty' <<<"$current_row")"
    route_resume="$(jq -c '
      select(.status == "in_progress" and .verifier_route_fault.resume_armed == true)
      | .verifier_route_fault' <<<"$current_row")" || return 1
    if [[ -n "$route_resume" ]]; then
      local route_halted_at route_card route_candidate
      route_halted_at="$(jq -er .halted_at <<<"$route_resume")" || return 1
      if ! jq -e --arg at "$route_halted_at" '.verifier_route_recovered_at == $at' "$(budget_file "$repo_root")" >/dev/null; then
        log "stage $current_stage: verifier recovery is awaiting its matching budget clear"
        return 0
      fi
      if budget_hold_in_force "$repo_root"; then
        log "stage $current_stage: recovered verifier held by operator hold"
        return 0
      fi
      if [[ -e "$repo_root/state/verifiers/$current_stage.json" || -L "$repo_root/state/verifiers/$current_stage.json" ]]; then
        log "stage $current_stage: unexpected verifier artefact after recovery"
        return 0
      fi
      if [[ "${AUTOMETTA_VERIFIER_PANEL:-}" == 1 ]] || ! jq -e '
        .verifier_route_fault as $fault
        | .run_id == $fault.run_id and .started_at == $fault.started_at
          and .verifier == $fault.candidate.verifier and .verifier_attempts == $fault.verifier_attempts
        ' <<<"$current_row" >/dev/null; then
        log "stage $current_stage: run or verifier changed after recovery"
        return 0
      fi
      route_card="$(stage_card_for_id "$repo_root" "$current_stage" "$manifest_path")"
      if ! route_candidate="$(verifier_route_candidate "$repo_root" "$current_stage" "$route_card" 2>/dev/null)" ||
         ! jq -e --argjson candidate "$route_candidate" '.candidate == $candidate' <<<"$route_resume" >/dev/null; then
        log "stage $current_stage: preserved envelope, candidate or verifier changed after recovery"
        return 0
      fi
      route_recovered=true
    fi
    # An operator can retire a card while it is the current stage: one whose
    # worker is still to start, or one retired mid-flight after its agent was
    # killed. superseded is terminal and is not a failure, so the stage is
    # released rather than reaped -- current_stage is cleared, no stall marker
    # is written and consecutive_failures is untouched. Without this the
    # reaping block below would eventually stall it on wall-clock and record
    # an infrastructure casualty for a decision a person made.
    if [[ "$current_status" == "superseded" ]]; then
      state_apply_json "$state_yaml" '.current_stage = null'
      log "stage ${current_stage} is superseded; cleared current_stage without reaping (not a failure)"
      # A superseded head releases its tail: the pair resolves and the tail
      # carries on as the current stage. Its order link stays, because a
      # retirement is not a consumed failure.
      pipeline_after_head_resolution "$state_yaml" "$current_stage"
      stacked_after_head_resolution "$state_yaml" "$current_stage"
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi

    local started_at worker_pid verifier_pid
    started_at="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" '.stages[] | select(.id == $id) | .started_at // empty')"
    worker_pid="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" '.stages[] | select(.id == $id) | .worker_pid // empty')"
    verifier_pid="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" '.stages[] | select(.id == $id) | .verifier_pid // empty')"

    # Resolve a spend kill before a tail rebase, clock check or log match
    # can turn it into a retryable failure. Completed output still wins.
    local killed_role="" completed_worker_envelope artefact on_snapshot=false
    completed_worker_envelope="$(worker_envelope_path "$repo_root" "$current_stage")"
    artefact="$(jq -r '.verifier_artefact // empty' <<<"$current_row")"
    # If the tick stopped after moving a slept verdict, finish returning its
    # attempt. The kept file identifies that exact verifier dispatch.
    local sleep_key
    if [[ -n "$artefact" && ! -e "$repo_root/$artefact" ]] &&
       sleep_key="$(host_sleep_verdict_key "$current_row")" &&
       [[ -f "$repo_root/state/uat/$current_stage/host-sleep/$sleep_key" ]]; then
      finish_host_sleep_set_aside "$state_yaml" "$current_stage"
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi
    if [[ "$current_stage" != "$loop_stage" && -f "$repo_root/state/kills/$current_stage.json" ]]; then
      if [[ ! -f "$completed_worker_envelope" ]] &&
         heartbeat_spend_kill_matches "$repo_root" "$current_stage" worker "$worker_pid" "$started_at"; then
        killed_role=worker
      elif [[ ! -f "$repo_root/$artefact" && ! -f "$repo_root/state/verifiers/$current_stage.json" ]] &&
           heartbeat_spend_kill_matches "$repo_root" "$current_stage" verifier "$verifier_pid" \
             "$(jq -r '.verifier_started_at // empty' <<<"$current_row")"; then
        killed_role=verifier
      fi
    fi
    if [[ -n "$killed_role" ]]; then
      if [[ "$killed_role" == worker ]]; then
        if ! kill -0 "$worker_pid" 2>/dev/null; then
          stacked_snapshot_worker "$repo_root" "$state_yaml" "$current_stage" reap || true
          reap_worker_handoff "$repo_root" "$state_yaml" "$current_stage" "$worker_pid" \
            "$started_at" "$completed_worker_envelope" false heartbeat_spend_kill
        fi
      elif ! kill -0 "$verifier_pid" 2>/dev/null; then
        stall_heartbeat_spend_kill "$repo_root" "$state_yaml" "$current_stage" verifier
      fi
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi

    local pair_rebase_rc=0
    pipeline_prepare_tail_rebase "$repo_root" "$state_yaml" "$current_stage" || pair_rebase_rc=$?
    if (( pair_rebase_rc == 1 )); then
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi

    # Artefact check must run BEFORE the stall check: a verifier that
    # produced a passing artefact wins, even if the worker phase ran
    # past its declared wall-clock budget. Stalling a completed stage
    # corrupts the loop's accounting (false consecutive_failures bump)
    # and forces operator repair.
    if stacked_on_snapshot "$state_yaml" "$current_stage"; then
      on_snapshot=true
      if [[ -n "$artefact" && -f "$repo_root/$artefact" ]]; then
        stacked_refuse_snapshot "$state_yaml" "$current_stage" "verifier artefact" || true
      fi
      artefact=""
    fi
    if [[ -n "$artefact" && -f "$repo_root/$artefact" ]]; then
      # The artefact is output, not process completion. A verifier may write
      # it before finishing further checks, so never account, land or reap
      # until the recorded writer pid is gone (run-lessons entry 17).
      if ! verifier_completion_ready "$repo_root/$artefact" "$verifier_pid"; then
        try_dispatch_tail "$repo_root" "$state_yaml" "$current_stage" "$manifest_path"
        log "verifier ${verifier_pid} for ${current_stage} wrote its artefact but is still running; deferring consumption"
        budget_increment_tick "$repo_root" "$start_tick_kind"
        commit_state_branch "$repo_root"
        return 0
      fi
      consume_verifier_artefact "$repo_root" "$state_yaml" "$current_stage" "$artefact" "$manifest_path"
      local returned_dependant
      returned_dependant="$(stacked_returned_after_landing "$repo_root" "$state_yaml" "$current_stage")" || return 1
      if [[ -n "$returned_dependant" ]]; then
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        current_stage="$returned_dependant"
        continue
      fi
      # A completed stage is terminal for this fire. Its successor has not
      # yet transitioned, so it may take the ordinary pending dispatch path
      # now. FAIL and landing faults leave a non-completed status and return
      # here for human review.
      if [[ "$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
        '.stages[] | select(.id == $id) | .status // empty')" == "completed" ]]; then
        local landing_dispatch_rc=0
        dispatch_pending_stage_if_available "$repo_root" "$state_yaml" "$manifest_path" || landing_dispatch_rc=$?
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        return "$landing_dispatch_rc"
      fi
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi

    # A PASS or partial handoff means the worker has returned. Its wall clock
    # is no longer relevant, even where the controller has not yet consumed
    # the envelope because it is waiting to dispatch a verifier.
    local worker_returned=false
    if [[ -f "$completed_worker_envelope" ]] \
       && { [[ -z "${worker_pid:-}" ]] || ! kill -0 "$worker_pid" 2>/dev/null; } \
       && jq -e '.status == "pass" or .status == "partial"' "$completed_worker_envelope" >/dev/null 2>&1; then
      worker_returned=true
      log "stage ${current_stage} has a completed worker envelope; skipping worker-clock stall check"
    fi

    local worker_identity_for_stall worker_family_for_stall worker_work_dir_for_stall
    local api_error_window_min api_error_count
    worker_identity_for_stall="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
      '.stages[] | select(.id == $id) | .worker // empty')"
    worker_family_for_stall="$(costlog_family_for_identity "$worker_identity_for_stall")"
    api_error_window_min="${AUTOMETTA_API_ERROR_WINDOW_MIN:-10}"
    [[ "$api_error_window_min" =~ ^[0-9]+$ ]] && (( api_error_window_min > 0 )) || api_error_window_min=10
    api_error_count=0
    if [[ "$worker_returned" != "true" && "$worker_family_for_stall" == "claude" ]]; then
      worker_work_dir_for_stall="$(worktree_path_for_stage "$repo_root" "$current_stage")"
      api_error_count="$(claude_api_error_stall_count "$worker_work_dir_for_stall" "$api_error_window_min" "" "$started_at")"
    fi
    if (( api_error_count >= 5 )); then
      [[ -z "${worker_pid:-}" ]] || terminate_process_tree "$worker_pid"
      account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" worker aborted tick
      state_apply_json "$state_yaml" \
        '(.stages[] | select(.id == $id)).status = "stalled" | .current_stage = null' \
        --arg id "$current_stage"
      pipeline_after_member_failure "$state_yaml" "$current_stage"
      stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
      log "stage ${current_stage} stalled: ${api_error_count} api errors and no tool call in ${api_error_window_min} min"
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi

    if [[ "$worker_returned" != true ]]; then
      local worker_clock_stalled=false
      supervise_worker_clock "$repo_root" "$state_yaml" "$current_stage" "$manifest_path" "$worker_pid" "$started_at"
      if [[ "$worker_clock_stalled" == true ]]; then
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        return 0
      fi
    fi

    local card_path
    # A tail whose rebase was deferred while its worker ran ends the fire
    # here even if that worker has since exited: its tree does not yet hold
    # the landed head, so the next fire rebases it before any verifier.
    if (( pair_rebase_rc == 2 )); then
      log "tail ${current_stage} rebase onto its landed head deferred while worker ${worker_pid:-} ran, skipping verifier dispatch"
      budget_increment_tick "$repo_root" work
      commit_state_branch "$repo_root"
      return 0
    fi
    if [[ -n "${worker_pid:-}" ]] && kill -0 "$worker_pid" 2>/dev/null; then
        log "worker ${worker_pid} for ${current_stage} still running, skipping verifier dispatch"
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        return 0
      fi
      # Token accounting (stage 10): worker_pid was set but is no longer
      # alive — the worker has exited. Parse its log once, then clear
      # worker_pid so subsequent ticks (still waiting on the verifier) do
      # not double-count.
      if [[ -n "${worker_pid:-}" ]]; then
        local worker_log_path="$repo_root/state/logs/${current_stage}-worker.log"
        local expected_worker_envelope
        expected_worker_envelope="$(worker_envelope_path "$repo_root" "$current_stage")"
        stacked_snapshot_worker "$repo_root" "$state_yaml" "$current_stage" reap || true

        if handle_missing_completion_dispatch_fault \
             "$repo_root" "$current_stage" worker "$expected_worker_envelope"; then
          commit_state_branch "$repo_root"
          return 0
        fi

        # Provider refusal: the worker exited without a dispatch envelope and
        # its log matches a provider limit message. Rewind it to pending so
        # the next unpaused tick can dispatch it without counting a failure.
        # A mid-run Claude exit may resume from the preserved tip; other
        # starts re-cut the worktree from the base branch.
        #
        # Only an exit whose log was last written within
        # USAGE_LIMIT_INSTANT_SECONDS of started_at is a refusal that never
        # started, rewound untouched and uncounted. The pattern is broad, so a
        # later match may be the worker's own output (promo-flow stage 35,
        # 2026-10-22, lost 72 minutes of work that way). Its work is pinned
        # on a wip ref before the rewind, at most USAGE_LIMIT_MAX_REWINDS
        # times per stage; after that, or if the work cannot be pinned, the
        # exit takes the ordinary missing-envelope path below.
        #
        # Gated on the absence of a dispatch envelope. A worker that finished
        # its stage has written one, and a stage whose subject matter is rate
        # limiting would otherwise match the refusal pattern from its own
        # output, get rewound, and loop forever losing completed work.
        local worker_error
        worker_error="$(provider_closing_error "$worker_log_path" "$expected_worker_envelope")" || worker_error=""
        if provider_limit_error "$worker_error"; then
          local limit_elapsed limit_when limit_rewinds=0 limit_rewind=false limit_preserved=false
          limit_elapsed="$(log_written_seconds_after_start "$worker_log_path" "$started_at")" \
            || limit_elapsed=""
          limit_when="${limit_elapsed:+${limit_elapsed}s}"
          limit_when="${limit_when:-an unknown time} after dispatch"
          if [[ "$limit_elapsed" =~ ^-?[0-9]+$ ]] \
             && (( limit_elapsed >= 0 && limit_elapsed <= USAGE_LIMIT_INSTANT_SECONDS )); then
            limit_rewind=true
          else
            limit_rewinds="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
              '.stages[] | select(.id == $id) | .limit_rewinds // 0')"
            [[ "$limit_rewinds" =~ ^[0-9]+$ ]] || limit_rewinds="$USAGE_LIMIT_MAX_REWINDS"
            if (( limit_rewinds >= USAGE_LIMIT_MAX_REWINDS )); then
              log "stage ${current_stage} worker matched a provider limit ${limit_when}, but ${limit_rewinds} limit rewinds is the bound (USAGE_LIMIT_MAX_REWINDS); not rewound"
            elif ! preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" \
                   "provider limit message ${limit_when}, no dispatch envelope" \
                   "provider limit"; then
              log "stage ${current_stage} worker matched a provider limit ${limit_when}, but its work could not be pinned; not rewound"
            else
              limit_preserved=true
              limit_rewind=true
            fi
          fi
          if [[ "$limit_rewind" == true ]]; then
            account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" worker refused || return 1
            handle_limit_refusal "$repo_root" "$current_stage" worker "$worker_log_path" "$worker_error" || return 1
            if [[ "$limit_preserved" == true ]] &&
               ! record_limit_resume "$repo_root" "$state_yaml" "$current_stage"; then
              rm -f "$repo_root/state/worker-sessions/$current_stage.json"
              log "stage $current_stage starts afresh: could not record the preserved session"
            fi
            state_apply_json "$state_yaml" \
              '(.stages[] | select(.id == $id)).status = "pending"
               | (.stages[] | select(.id == $id)).worker_pid = null
               | (.stages[] | select(.id == $id)).started_at = null
               | if $preserved then (.stages[] | select(.id == $id)).limit_rewinds = $n else . end
               | .current_stage = null' \
              --arg id "$current_stage" --argjson preserved "$limit_preserved" \
              --argjson n "$((limit_rewinds + 1))"
            commit_state_branch "$repo_root"
            return 0
          fi
        elif retry_lost_connection "$repo_root" "$state_yaml" "$current_stage" worker "$current_row" "$worker_error"; then
          commit_state_branch "$repo_root"
          return 0
        elif [[ $? != 1 ]]; then
          return 1
        fi

        if [[ ! -f "$expected_worker_envelope" ]] &&
           refused_worker_resume "$repo_root" "$current_stage" "$worker_log_path" "$started_at"; then
          account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" worker refused || return 1
          rm -f "$repo_root/state/worker-sessions/$current_stage.json"
          state_apply_json "$state_yaml" '
            (.stages[] | select(.id == $id)) |= (.status = "pending" | .worker_pid = null | .started_at = null)
            | .current_stage = null' --arg id "$current_stage"
          log "stage $current_stage starts afresh: CLI refused the recorded session"
          commit_state_branch "$repo_root"
          return 0
        fi

        if [[ ! -f "$expected_worker_envelope" ]] \
           && is_instant_dispatch_configuration_fault \
                "$worker_log_path" "$started_at" "$expected_worker_envelope"; then
          halt_dispatch_configuration_fault "$repo_root" "$current_stage" worker true \
            "$INSTANT_DISPATCH_FAULT_REASON"
          pipeline_after_member_failure "$state_yaml" "$current_stage"
          log "stage ${current_stage} halted: worker exited before starting because its dispatch configuration is invalid (dispatch-configuration-fault: ${INSTANT_DISPATCH_FAULT_REASON})"
          commit_state_branch "$repo_root"
          return 0
        fi

        reap_worker_handoff "$repo_root" "$state_yaml" "$current_stage" "$worker_pid" \
          "$started_at" "$expected_worker_envelope" "$on_snapshot"
        worker_pid=""
        if [[ "$(facts_stage_field "$state_yaml" "$current_stage" status)" != in_progress ]]; then
          budget_increment_tick "$repo_root" work
          commit_state_branch "$repo_root"
          return 0
        fi
      fi

      if [[ "$on_snapshot" == true ]]; then
        stacked_prepare_returned_worker "$repo_root" "$state_yaml" "$current_stage"
        if stacked_on_snapshot "$state_yaml" "$current_stage"; then
          budget_increment_tick "$repo_root" work
          commit_state_branch "$repo_root"
          return 0
        fi
        verifier_pid=""
        if jq -e '.status == "pass"' "$completed_worker_envelope" >/dev/null 2>&1; then
          stacked_snapshot_worker "$repo_root" "$state_yaml" "$current_stage" pass || true
        fi
      fi

      if [[ -n "${verifier_pid:-}" ]] && kill -0 "$verifier_pid" 2>/dev/null; then
        local verifier_silence_limit verifier_silence_seconds=""
        verifier_silence_limit="$(dispatch_silence_limit_seconds)"
        if (( verifier_silence_limit > 0 )); then
          verifier_silence_seconds="$(dispatch_silence_seconds "$repo_root" "$verifier_pid")"
        fi
        if [[ -n "$verifier_silence_seconds" ]] && (( verifier_silence_seconds > verifier_silence_limit )); then
          terminate_process_tree "$verifier_pid"
          if [[ "$current_stage" == "$loop_stage" ]]; then
            account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" verifier aborted
            fix_loop_verifier_stopped "$repo_root" "$state_yaml" "$current_stage" none
            budget_increment_tick "$repo_root" work
            commit_state_branch "$repo_root"
            return 0
          fi
          account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" verifier aborted tick
          state_apply_json "$state_yaml" \
            '(.stages[] | select(.id == $id)).status = "stalled" | .current_stage = null' \
            --arg id "$current_stage"
          pipeline_after_member_failure "$state_yaml" "$current_stage"
          stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
          log "verifier for stage ${current_stage} stalled: verifier ${verifier_pid} silent for ${verifier_silence_seconds}s, no log or transcript write (limit ${verifier_silence_limit}s)"
          budget_increment_tick "$repo_root" work
          commit_state_branch "$repo_root"
          return 0
        fi
        local verifier_started_at verifier_budget_seconds verifier_grace_seconds
        local verifier_threshold verifier_started_epoch verifier_now_epoch verifier_elapsed verifier_paused_elapsed
        verifier_started_at="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
          '.stages[] | select(.id == $id) | .verifier_started_at // empty')"
        card_path="$(stage_card_for_id "$repo_root" "$current_stage" "$manifest_path")"
        if [[ -n "$card_path" && -n "$verifier_started_at" ]] \
           && verifier_started_epoch="$(stage_started_epoch "$verifier_started_at" 2>/dev/null)"; then
          verifier_budget_seconds="$(verifier_budget_seconds_from_card "$card_path")"
          verifier_grace_seconds=$((verifier_budget_seconds / 2))
          verifier_threshold=$((verifier_budget_seconds + verifier_grace_seconds))
          verifier_now_epoch="$(date -u +%s)"
          IFS=$'\t' read -r verifier_elapsed verifier_paused_elapsed < <(
            stage_stall_elapsed_seconds "$repo_root" "$verifier_started_epoch" "$verifier_now_epoch"
          )
          if (( verifier_elapsed > verifier_threshold )); then
            terminate_process_tree "$verifier_pid"
            if [[ "$current_stage" == "$loop_stage" ]]; then
              account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" verifier aborted
              fix_loop_verifier_stopped "$repo_root" "$state_yaml" "$current_stage" none
              budget_increment_tick "$repo_root" work
              commit_state_branch "$repo_root"
              return 0
            fi
            account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" verifier aborted tick
            state_apply_json "$state_yaml" \
              '(.stages[] | select(.id == $id)).status = "stalled" | .current_stage = null' \
              --arg id "$current_stage"
            pipeline_after_member_failure "$state_yaml" "$current_stage"
            stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
            if (( verifier_paused_elapsed > 0 )); then
              log "verifier for stage ${current_stage} stalled after ${verifier_elapsed}s active (${verifier_paused_elapsed}s paused; budget ${verifier_budget_seconds}s + 50% grace), marked stalled"
            else
              log "verifier for stage ${current_stage} stalled after ${verifier_elapsed}s (budget ${verifier_budget_seconds}s + 50% grace), marked stalled"
            fi
            budget_increment_tick "$repo_root" work
            commit_state_branch "$repo_root"
            return 0
          fi
        fi
        try_dispatch_tail "$repo_root" "$state_yaml" "$current_stage" "$manifest_path"
        log "verifier ${verifier_pid} for ${current_stage} still running, skipping verifier dispatch"
        budget_increment_tick "$repo_root" "$start_tick_kind"
        commit_state_branch "$repo_root"
        return 0
      fi
      # Token accounting (stage 10): a previous verifier_pid is dead but
      # left no artefact (the re-dispatch path). Capture its tokens before
      # we spawn a fresh verifier, then clear verifier_pid for idempotency.
      local verifier_stall_marker=""
      if [[ -n "${verifier_pid:-}" ]]; then
        local stale_verifier_log_path="$repo_root/state/logs/${current_stage}-verifier.log"
        local expected_verifier_artefact="$repo_root/state/verifiers/${current_stage}.json"

        if handle_missing_completion_dispatch_fault \
             "$repo_root" "$current_stage" verifier "$expected_verifier_artefact"; then
          commit_state_branch "$repo_root"
          return 0
        fi

        local stale_verifier_started_at
        stale_verifier_started_at="$(jq -r '.verifier_started_at // empty' <<<"$current_row")"
        # A later match may be the verifier's own output. Only an instant
        # refusal returns the attempt reserved at spawn.
        local verifier_error
        verifier_error="$(provider_closing_error "$stale_verifier_log_path" "$expected_verifier_artefact")" || verifier_error=""
        if provider_limit_error "$verifier_error"; then
          local refusal_elapsed refund_attempt=false
          if [[ "$current_stage" != "$loop_stage" ]] &&
             refusal_elapsed="$(log_written_seconds_after_start "$stale_verifier_log_path" "$stale_verifier_started_at")" &&
             (( refusal_elapsed >= 0 && refusal_elapsed <= USAGE_LIMIT_INSTANT_SECONDS )); then
            refund_attempt=true
          fi
          account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" verifier refused || return 1
          handle_limit_refusal "$repo_root" "$current_stage" verifier "$stale_verifier_log_path" "$verifier_error" || return 1
          state_apply_json "$state_yaml" \
            '(.stages[] | select(.id == $id)) |=
              (.verifier_pid = null | if $refund then
                .verifier_attempts = ([((.verifier_attempts // 0) - 1), 0] | max)
              else . end)' \
            --arg id "$current_stage" --argjson refund "$refund_attempt"
          commit_state_branch "$repo_root"
          return 0
        elif [[ "$current_stage" != "$loop_stage" ]] &&
             retry_lost_connection "$repo_root" "$state_yaml" "$current_stage" verifier "$current_row" "$verifier_error"; then
          commit_state_branch "$repo_root"
          return 0
        elif [[ $? != 1 ]]; then
          return 1
        fi

        if is_instant_dispatch_configuration_fault \
             "$stale_verifier_log_path" "$stale_verifier_started_at" \
             "$repo_root/state/verifiers/${current_stage}.json"; then
          halt_dispatch_configuration_fault "$repo_root" "$current_stage" verifier true \
            "$INSTANT_DISPATCH_FAULT_REASON"
          pipeline_after_member_failure "$state_yaml" "$current_stage"
          log "stage ${current_stage} halted: verifier exited before verification because its dispatch configuration is invalid; reserved attempt returned (dispatch-configuration-fault: ${INSTANT_DISPATCH_FAULT_REASON})"
          commit_state_branch "$repo_root"
          return 0
        fi

        if [[ -z "$loop_stage" && -z "$in_progress_elsewhere" && "$on_snapshot" == false \
              && ! -f "$expected_verifier_artefact" ]] &&
           provider_content_refusal "$stale_verifier_log_path" &&
           state_json "$state_yaml" | jq -e --arg id "$current_stage" '
             .pipeline_pair == null and any(.stages[];
               .id == $id and .lands_after == null and .stacked.head == null)' >/dev/null; then
          verifier_stall_marker=verifier_content_refusal
        fi

        if [[ -z "$verifier_stall_marker" && ! -f "$expected_verifier_artefact" ]]; then
          local verifier_exit_detail
          verifier_exit_detail="$(jq -Rrs --argjson pid "$verifier_pid" --arg since "$stale_verifier_started_at" '
            [split("\n")[] | fromjson? | objects | select(.pid == $pid
              and (.event == "verifier_started" or .event == "verifier_exited")
              and (.started_at | type) == "string" and .started_at >= $since)]
            | (map(.started_at) | max) as $start
            | map(select(.event == "verifier_exited" and .started_at == $start)) | last
            | if .exit_status != null then "exit status \(.exit_status)"
              elif .signal != null then "signal \(.signal)"
              else "exit not observed" end
          ' "$repo_root/state/uat/$current_stage/attempts.jsonl" 2>/dev/null)" || verifier_exit_detail="exit not observed"
          log "verifier ${verifier_pid} for ${current_stage} ended without a verdict: ${verifier_exit_detail} (state/logs/${current_stage}-verifier.log)"
        fi

        local stale_work_dir_acct stale_start_epoch stale_verifier_identity_acct stale_verifier_family_acct
        stale_work_dir_acct="$(worktree_path_for_stage "$repo_root" "$current_stage")"
        stale_start_epoch="$(role_started_epoch "$state_yaml" "$current_stage" verifier)"
        stale_verifier_identity_acct="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
          '.stages[] | select(.id == $id) | .verifier // empty')"
        stale_verifier_family_acct="$(costlog_family_for_identity "$stale_verifier_identity_acct")"
        account_interrupted_role "$repo_root" "$state_yaml" "$current_stage" verifier aborted || return 1
        # Per-stage snapshot (stage 11).
        stage_snapshot_tokens "$repo_root" "$state_yaml" "$current_stage" "$stale_verifier_log_path" "verifier" \
          "$stale_work_dir_acct" "$stale_start_epoch" "$stale_verifier_family_acct"
        # Clear a terminal refusal's PID together with its stalled status.
        if [[ -z "$verifier_stall_marker" ]]; then
          state_apply_json "$state_yaml" \
            '(.stages[] | select(.id == $id)).verifier_pid = null' \
            --arg id "$current_stage"
          verifier_pid=""
        fi
      fi
      if jq -e --argjson now "$(date -u +%s)" "$connection_wait_filter waiting_for_connection" <<<"$current_row" >/dev/null; then
        return 0
      fi
      # Bound verifier re-dispatch. A verifier that crashes without writing
      # its artefact would otherwise be re-spawned every tick until the
      # consecutive-failure cap kicks in, which is wasteful and noisy. Cap per-stage
      # attempts and stall the stage when the cap is reached so a human can
      # look at it.
      local verifier_attempts verifier_attempt_cap=3
      if ! verifier_attempt_cap="$(verifier_attempt_cap_for_stage "$state_yaml" "$current_stage")"; then
        log "invalid verifier attempt cap for ${current_stage}; no dispatch"
        return 1
      fi
      verifier_attempts="$(state_json "$state_yaml" | jq -r --arg id "$current_stage" '.stages[] | select(.id == $id) | .verifier_attempts // 0')"
      if (( verifier_attempts >= verifier_attempt_cap )) || [[ -n "$verifier_stall_marker" ]]; then
        if [[ "$current_stage" == "$loop_stage" ]]; then
          fix_loop_verifier_stopped "$repo_root" "$state_yaml" "$current_stage" none
          budget_increment_tick "$repo_root" work
          commit_state_branch "$repo_root"
          return 0
        fi
        local verifier_stall_reason="verifier attempt cap reached without artefact"
        if [[ -n "$verifier_stall_marker" ]]; then
          verifier_stall_reason="$verifier_stall_marker"
          log "stage ${current_stage} stalled: ${verifier_stall_marker}"
        else
          log "verifier attempt cap (${verifier_attempt_cap}) reached for ${current_stage} without artefact, marking stalled"
        fi
        state_apply_json "$state_yaml" \
          '(.stages[] | select(.id == $id)) |=
             (.status = "stalled" | if $marker == "" then . else
                .verifier_pid = null | .stall_marker = $marker
              end) | .current_stage = null' \
          --arg id "$current_stage" --arg marker "$verifier_stall_marker" || return 1
        preserve_failed_work "$repo_root" "$state_yaml" "$current_stage" "" \
          "$verifier_stall_reason" "stalled" || true
        pipeline_after_member_failure "$state_yaml" "$current_stage"
        stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        return 0
      fi
    card_path="$(stage_card_for_id "$repo_root" "$current_stage" "$manifest_path")"
    if [[ -n "$card_path" ]]; then
      if [[ "$current_stage" == "$loop_stage" ]]; then
        local verifier_loop_spend
        verifier_loop_spend="$(fix_loop_spend "$repo_root" "$state_yaml" "$current_stage" "$loop_row")"
        if [[ "$(fix_loop_stop_reason "$loop_row" "$verifier_loop_spend" false)" == allowance ]]; then
          fix_loop_stop_between_verdicts "$repo_root" "$state_yaml" "$current_stage" allowance "$verifier_loop_spend"
          budget_increment_tick "$repo_root" work
          commit_state_branch "$repo_root"
          return 0
        fi
      fi
      if ! stacked_refuse_snapshot "$state_yaml" "$current_stage" "verifier dispatch"; then
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        return 0
      fi
      if state_json "$state_yaml" | jq -e --arg id "$current_stage" --argjson attempts "$verifier_attempts" '
           any(.stages[]; .id == $id and
             (.reassessment != null or ($attempts == 0 and .stacked.rebased_onto != null)))' >/dev/null &&
         ! operator_hold_dispatch_gate "$repo_root" "$current_stage"; then
        budget_increment_tick "$repo_root" "$start_tick_kind"
        commit_state_branch "$repo_root"
        return 0
      fi
      if ! gui_battery_dispatch_gate "$repo_root" "$current_stage" "$card_path" ||
         ! chat_evidence_dispatch_gate "$repo_root" "$current_stage" "$card_path" "$current_row"; then
        budget_increment_tick "$repo_root" "$start_tick_kind"
        commit_state_branch "$repo_root"
        return 0
      fi
      # Completion paths are relative to the run worktree. Check its state
      # link before reserving an attempt, and read the budget again after
      # accounting for any role collected during this visit.
      local verifier_dispatch_ready=false
      if ! guard_run_worktree_state_before_dispatch "$repo_root" "$current_stage" verifier; then
        : # The guard records the dispatch configuration fault.
      elif ! quota_gate_role_dispatch "$repo_root" "$state_yaml" "$current_stage" verifier; then
        log "not dispatching verifier for ${current_stage}: provider-window reserve held"
      elif ! budget_gate_dispatch "$repo_root" "verifier dispatch for ${current_stage}"; then
        log "not dispatching verifier for ${current_stage}: budget gate refused"
      elif ! network_preflight_ok; then
        log "dispatch deferred: network preflight failed (${NETWORK_PREFLIGHT_REASON}); verifier for ${current_stage} stays pending"
      elif ! guard_reassessment "$repo_root" "$state_yaml" "$current_stage" "$card_path" dispatch; then
        fix_loop_verifier_stopped "$repo_root" "$state_yaml" "$current_stage" fix-refused
      else
        verifier_dispatch_ready=true
      fi
      if [[ "$verifier_dispatch_ready" != true ]]; then
        if [[ "$collecting_reassessment" == true ]]; then
          budget_increment_tick "$repo_root" work
        fi
        commit_state_branch "$repo_root"
        return 0
      fi
      local tree_guard_rc=0
      guard_verifier_tree "$repo_root" "$state_yaml" "$current_stage" dispatch || tree_guard_rc=$?
      if (( tree_guard_rc != 0 )); then
        if (( tree_guard_rc == 1 )); then
          pipeline_after_member_failure "$state_yaml" "$current_stage"
          budget_increment_tick "$repo_root" work
        fi
        commit_state_branch "$repo_root"
        return 0
      fi
      local verifier_work_dir leak_guard_rc=0 leak_guard_detail
      verifier_work_dir="$(worktree_path_for_stage "$repo_root" "$current_stage")"
      leak_guard_detail="$(candidate_leak_guard "$repo_root" "$state_yaml" "$current_stage" "$verifier_work_dir")" || leak_guard_rc=$?
      if (( leak_guard_rc != 0 )); then
        if (( leak_guard_rc == 1 )); then
          fail_attempt_on_leak_guard "$repo_root" "$state_yaml" "$current_stage" "$manifest_path" "$card_path" || return 1
          log "stage ${current_stage} failed its attempt: the leak guard refused the candidate before a verifier started"
          budget_increment_tick "$repo_root" work
        else
          halt_dispatch_configuration_fault "$repo_root" "$current_stage" verifier false "$leak_guard_detail" || return 1
          pipeline_after_member_failure "$state_yaml" "$current_stage"
          log "stage ${current_stage} halted: $leak_guard_detail"
          if [[ "$collecting_reassessment" == true ]]; then
            budget_increment_tick "$repo_root" work
          fi
        fi
        commit_state_branch "$repo_root"
        return 0
      fi
      if [[ -n "$leak_guard_detail" ]]; then
        log "stage ${current_stage}: $leak_guard_detail"
      fi
      # Stamp verifier_started_at alongside the attempt bump so the cost-log
      # can estimate verifier wall-clock when the artefact lands next tick.
      state_apply_json "$state_yaml" \
        '(.stages[] | select(.id == $id)).verifier_attempts = ((.stages[] | select(.id == $id) | .verifier_attempts // 0) + 1)
         | (.stages[] | select(.id == $id)).verifier_started_at = $now
         | (.stages[] | select(.id == $id)).verifier_completed_at = null
         | (.stages[] | select(.id == $id)).verifier_completed_receipt = null
         | if $recovered then del((.stages[] | select(.id == $id)).verifier_route_fault) else . end' \
        --arg id "$current_stage" --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson recovered "$route_recovered"
      local verifier_spawn_rc=0 verifier_preflight="$repo_root/state/logs/${current_stage}-verifier-preflight.out"
      mkdir -p "$repo_root/state/logs" &&
        spawn_verifier_for_stage "$card_path" "$repo_root" "$verifier_work_dir" >"$verifier_preflight" || verifier_spawn_rc=$?
      if (( verifier_spawn_rc == 0 )); then
        budget_dispatch_started "$repo_root" "$current_stage" verifier
        if [[ -z "$loop_stage" ]]; then
          request_overlap_scan "$repo_root" "$state_yaml" "$current_stage" "$manifest_path" || true
        fi
      fi
      cat "$verifier_preflight" 2>/dev/null || true
      local contract_verdict_written=false contract_conflict contract_base
      # A reassessed candidate already passed this check, so its refusal halts.
      # The status alone is not the verdict: any command in the spawn can exit
      # 65, so a refusal also needs the classifier's own receipt line.
      if (( verifier_spawn_rc == CONTRACT_CHECK_REFUSED_STATUS )) &&
         grep -qF "The dispatch base tree passes, so the refusal is the candidate's." "$verifier_preflight" 2>/dev/null &&
         [[ "$(state_json "$state_yaml" | jq -r --arg id "$current_stage" \
              '[.stages[] | select(.id == $id)][0].reassessment // null | type')" == null ]] &&
         contract_base="$(facts_stage_field "$state_yaml" "$current_stage" dispatch_base_tip)" &&
         contract_conflict="$(write_contract_check_verdict "$repo_root" "$current_stage" "$card_path" "$verifier_preflight" "$contract_base")"; then
        contract_verdict_written=true
      fi
      local route_fault=null
      if (( verifier_spawn_rc == VERIFIER_ROUTE_REFUSED_STATUS )); then
        route_fault="$(verifier_route_refusal "$verifier_preflight")" || route_fault=null
      fi
      rm -f "$verifier_preflight"
      if [[ "$contract_verdict_written" == true ]]; then
        fail_attempt_before_verifier "$repo_root" "$state_yaml" "$current_stage" "$manifest_path" true "$contract_conflict"
        log "stage ${current_stage} failed its attempt: the candidate failed the required contract check before a verifier started (exit ${verifier_spawn_rc}); verdict written to state/verifiers/${current_stage}.json, reserved attempt returned"
      elif (( verifier_spawn_rc != 0 )); then
        halt_dispatch_configuration_fault "$repo_root" "$current_stage" verifier true "" "$route_fault" "$card_path" || return 1
        pipeline_after_member_failure "$state_yaml" "$current_stage"
        log "stage ${current_stage} halted: verifier dispatch command failed before an agent started (dispatch-configuration-fault, exit ${verifier_spawn_rc}); reserved attempt returned"
        if [[ "$collecting_reassessment" == true ]]; then
          budget_increment_tick "$repo_root" work
        fi
        commit_state_branch "$repo_root"
        return 0
      fi
    else
      if [[ "$current_stage" == "$loop_stage" ]]; then
        fix_loop_verifier_stopped "$repo_root" "$state_yaml" "$current_stage" fix-refused
        budget_increment_tick "$repo_root" work
        commit_state_branch "$repo_root"
        return 0
      fi
      state_apply_json "$state_yaml" \
        '(.stages[] | select(.id == $id)).status = "stalled"' \
        --arg id "$current_stage"
      pipeline_release_tails "$state_yaml" "$current_stage"
      stacked_after_head_resolution "$state_yaml" "$current_stage"
      stage_record_failure "$repo_root" "$state_yaml" "$current_stage"
    fi
    budget_increment_tick "$repo_root" "$tick_kind"
    commit_state_branch "$repo_root"
    return
  done
}

check_unwatched_fleet() {
  [[ -e "$controller_home/wakeups/state.json" ]] || return 0

  local picture digest quiet record="$controller_home/fleet-unwatched-digest"
  if ! picture="$(bash "$script_dir/fleet-watch.sh" --json --quota-json /dev/stdin \
      <<<"$AUTOMETTA_QUOTA_TICK_JSON" 2>/dev/null)" ||
     ! digest="$(jq -er '.digest | select(type == "string" and length > 0)' <<<"$picture" 2>/dev/null)" ||
     ! quiet="$(jq -r '
       .fleet_owner.state == "live" or
       (any(.repos[]; (.in_flight | length > 0) or .pending > 0 or .blocked > 0 or .escalations > 0) | not)
     ' <<<"$picture" 2>/dev/null)"; then
    log "could not read fleet picture"
    return 0
  fi

  if [[ "$quiet" == true ]]; then
    rm -f "$record" 2>/dev/null || log "could not forget fleet-unwatched digest"
    return 0
  fi
  [[ "$digest" != "$(cat "$record" 2>/dev/null || true)" ]] || return 0

  local dir path pending=false detail
  if ! dir="$(escalations_dir)"; then
    log "could not locate fleet-unwatched escalations"
    return 0
  fi
  for path in "$dir/pending/"*.md; do
    [[ -f "$path" ]] || continue
    if sed -n '2,5p' "$path" 2>/dev/null | grep -Fxq 'kind: "fleet-unwatched"'; then
      pending=true
      break
    fi
  done

  if [[ "$pending" == false ]]; then
    if ! detail="$(jq -r '"Digest: \(.digest)",
        (.signals[] | select(.watch) | "\(.scope): \(.signal) \(.subject)")' <<<"$picture" 2>/dev/null)"; then
      log "could not read fleet picture signals"
      return 0
    fi
    if ! escalation_write "$controller_home/fleet" "" fleet-unwatched \
        "Fleet has work and no live fleet owner" /dev/stdin <<<"$detail" >/dev/null 2>&1; then
      log "could not write fleet-unwatched escalation"
      return 0
    fi
  fi

  ( printf '%s\n' "$digest" >"$record" ) 2>/dev/null || log "could not record fleet-unwatched digest"
  return 0
}

check_review_due() {
  autometta_resolve_root "$(autometta_self_root "$script_dir")"
  local root="$AUTOMETTA_ROOT_RESOLVED"
  local ledger="$root/memory/proposals.jsonl" record="$controller_home/review-due.json"
  [[ -e "$ledger" || -L "$ledger" ]] || return 0

  local report detail dir path
  if ! report="$(PROPOSALS_LEDGER_PATH="$ledger" bash "$script_dir/proposals.sh" due --seen "$record" 2>/dev/null)" ||
     ! detail="$(jq -r 'select(.reasons | length > 0) | .reasons[], "",
       (.undecided[] | "- \(.id) \(.title | gsub("[\r\n]"; " "))")' <<<"$report" 2>/dev/null)"; then
    log "could not read proposals for review-due"
    return 0
  fi
  [[ -n "$detail" ]] || return 0

  if ! dir="$(escalations_dir)"; then
    log "could not locate review-due escalations"
    return 0
  fi
  for path in "$dir/pending/"*.md; do
    [[ -f "$path" ]] || continue
    if sed -n '2,5p' "$path" 2>/dev/null | grep -Fxq 'kind: "review-due"'; then
      return 0
    fi
  done

  if ! escalation_write "$root" "" review-due "Harness proposals are ready for review" \
      /dev/stdin <<<"$detail" >/dev/null 2>&1; then
    log "could not write review-due escalation"
    return 0
  fi

  if ! python3 - "$record" 3<<<"$report" 2>/dev/null <<'PY'
import json
import os
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

record = Path(sys.argv[1])
with os.fdopen(3) as source:
    seen = {item["id"]: item["recurrences"] for item in json.load(source)["undecided"]}
with TemporaryDirectory(dir=record.parent, prefix=".review-due.") as directory:
    replacement = Path(directory) / record.name
    replacement.write_text(json.dumps(seen) + "\n", encoding="utf-8")
    replacement.replace(record)
PY
  then
    log "could not write review-due record"
  fi
  return 0
}

fire_parallel_width() {
  local setting="${AUTOMETTA_FIRE_PARALLEL:-}"
  if tick_profile_enabled; then
    printf '1\n'
  elif [[ "$setting" =~ ^0*([1-9][0-9]?)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  else
    printf '4\n'
  fi
}

fire_linger_seconds() {
  local setting="${AUTOMETTA_FIRE_LINGER_SECONDS:-}"
  if [[ "$setting" =~ ^0*([1-9][0-9]{0,4})$ ]] && (( BASH_REMATCH[1] <= 86400 )); then
    printf '%s\n' "${BASH_REMATCH[1]}"
  else
    printf '60\n'
  fi
}

flush_tick_wakeups() {
  if [[ -f "$controller_home/wakeups/state.json" ]]; then
    python3 "$script_dir/lib/wakeups.py" flush </dev/null 2>/dev/null || true
  fi
}

# Each record names FIRE.GROUP.NONCE and holds the repo and its Git common
# directory. Publish before taking the lock, so even SIGKILL of the fire
# leaves the next fire enough information to account for the work.
earlier_subscriber_jobs() {
  local record name fire group path common
  earlier_count=0
  earlier_skip=""
  for record in "$fire_jobs_dir"/[0-9]*; do
    [[ -f "$record" ]] || continue
    name="${record##*/}"
    fire="${name%%.*}"
    group="${name#*.}"
    group="${group%%.*}"
    [[ "$fire" =~ ^[1-9][0-9]*$ && "$group" =~ ^[1-9][0-9]*$ ]] || continue
    # Overlapping live fires have independent pools.
    if [[ "$name" != *.left ]] && kill -0 "$fire" 2>/dev/null; then continue; fi
    if ! repo_lock_owner_alive "$group"; then
      rm -f "$record"
      continue
    fi
    { IFS= read -r path && IFS= read -r common; } 2>/dev/null <"$record" || continue
    earlier_count=$((earlier_count + 1))
    if [[ "$path" -ef "$1" ]]; then
      earlier_skip="tick already in progress for $1, skipping"
    elif [[ -z "$earlier_skip" && "$common" -ef "$2" ]]; then
      earlier_skip="an earlier fire is still working in the Git repository of $1, skipping"
    fi
  done
}

subscriber_finished() {
  local rc="$1" path="$2" record="$3"
  if (( rc != 0 )); then
    log "subscriber $path fire ended with rc=${rc}; continuing with the next subscriber"
  fi
  # TERM and HUP can run this trap while the group still has work.
  # Only the reaping fire or a later fire can see the whole group die.
  # Before the rename the fire's own flush still covers this subscriber.
  if [[ -f "$record.left" ]] || ! kill -0 "$$" 2>/dev/null; then
    flush_tick_wakeups
  fi
}

# The pool arrays belong to main. Empty pid entries have a place but are
# waiting for an earlier worktree of the same repository; done entries no
# longer occupy a place. Only the parent starts and waits for jobs.
advance_subscriber_jobs() {
  local i earlier pid rc pending subscriber_record subscriber_path tick_log_repo=""
  for ((i=0; i<fire_assigned; i++)); do
    pid="${fire_pids[i]}"
    if [[ "$pid" == done ]]; then
      continue
    elif [[ -z "$pid" ]]; then
      for ((earlier=0; earlier<i; earlier++)); do
        if [[ "${fire_pids[earlier]}" != done &&
              "${fire_git_dirs[i]}" -ef "${fire_git_dirs[earlier]}" ]]; then
          break
        fi
      done
      (( earlier == i )) || continue
      pending="$(mktemp "$fire_jobs_dir/pending.XXXXXX")"
      printf '%s\n' "${fire_repo_paths[i]}" "${fire_git_dirs[i]}" >"$pending"
      # Give just the subscriber a group. Its synchronous commands must
      # stay in it. Bash 3.2 retains the fire's $$ in the subshell, so ask
      # an exec'd child for its parent PID.
      set -m
      # Do not put process_repo in a condition: it needs live errexit.
      (
        set +m
        set -e
        tick_subscriber_pid="$(exec /bin/sh -c 'echo "$PPID"')"
        subscriber_record="$fire_jobs_dir/$$.$tick_subscriber_pid.${pending##*.}"
        subscriber_path="${fire_repo_paths[i]}"
        mv "$pending" "$subscriber_record"
        trap 'subscriber_finished "$?" "$subscriber_path" "$subscriber_record"' EXIT
        tick_log_repo="$(basename "$subscriber_path")"
        process_repo "$subscriber_path" "${fire_manifest_paths[i]}"
      ) </dev/null &
      fire_pids[i]=$!
      set +m
      fire_records[i]="$fire_jobs_dir/$$.${fire_pids[i]}.${pending##*.}"
      fire_last_start=$SECONDS
      fire_waiting=$((fire_waiting - 1))
    elif (( fire_width == 1 )) || ! repo_lock_owner_alive "$pid"; then
      # bash 3.2 has no wait -n. Reap whichever job has finished; at width
      # one the next subscriber must also wait for any surviving commands.
      rc=0
      wait "$pid" || rc=$?
      while repo_lock_owner_alive "$pid"; do sleep 0.1; done
      fire_pids[i]=done
      fire_outstanding=$((fire_outstanding - 1))
      profile_reset
      rm -f "${fire_records[i]}"
      if (( rc > 128 )); then
        # A signal may have prevented the subscriber's EXIT trap.
        tick_log_repo="$(basename "${fire_repo_paths[i]}")"
        log "subscriber ${fire_repo_paths[i]} fire ended with rc=${rc}; continuing with the next subscriber"
        tick_log_repo=""
      fi
    fi
  done
}

main() {
  # Flags are collected before any of them acts, so --reset-halt can be
  # qualified by --reset-tokens whatever order they arrive in.
  local do_repair=false do_reset_halt=false reset_tokens=false reset_target=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repair)
        do_repair=true
        ;;
      --reset-halt)
        if [[ "$do_reset_halt" == "true" ]]; then
          log "--reset-halt may only be specified once"
          exit 1
        fi
        do_reset_halt=true
        if [[ $# -gt 1 && "$2" != -* ]]; then
          reset_target="$2"
          if [[ -z "$reset_target" ]]; then
            log "--reset-halt: repo path is empty"
            exit 1
          fi
          shift
        fi
        ;;
      --reset-tokens)
        reset_tokens=true
        ;;
      *)
        log "unknown flag: $1"
        exit 1
        ;;
    esac
    shift
  done

  if [[ "$reset_tokens" == "true" && "$do_reset_halt" != "true" ]]; then
    log "--reset-tokens only qualifies --reset-halt; nothing to do"
    exit 1
  fi
  if [[ -n "$reset_target" ]]; then
    if [[ "$reset_tokens" == "true" || "$do_repair" == "true" ]]; then
      log "scoped --reset-halt cannot be combined with --reset-tokens or --repair"
      exit 1
    fi
    reset_scoped_halt "$reset_target"
    return
  fi
  if [[ "$do_repair" == "true" ]]; then
    repair_mode
  fi
  if [[ "$do_reset_halt" == "true" ]]; then
    reset_halts_mode "$reset_tokens"
  fi

  mkdir -p "$controller_log_dir"

  local request_dir scan_receipt scanned_at now interval
  request_dir="$(tick_request_dir)"
  if [[ -e "$request_dir" || -L "$request_dir" ]]; then
    scan_receipt="$controller_log_dir/fleet-scan-start"
    now="$(date +%s)"
    if ! consume_fleet_tick_request; then
      # launchd also fires repeatedly while an unreadable request remains.
      # Keep scanning at heartbeat cadence until the request path recovers.
      interval="${AUTOMETTA_TICK_INTERVAL_SECONDS:-300}"
      [[ "$interval" =~ ^[1-9][0-9]*$ ]] || interval=300
      scanned_at=0
      if [[ -r "$scan_receipt" ]]; then
        IFS= read -r scanned_at < "$scan_receipt" || scanned_at=0
      fi
      if [[ "$scanned_at" =~ ^[1-9][0-9]*$ ]] &&
          (( now >= scanned_at && now - scanned_at < interval )); then
        return 0
      fi
      log "could not clear the fleet tick request directory; running the heartbeat scan"
    fi
    printf '%s\n' "$now" > "$scan_receipt"
  fi

  local fire_start_ns=""
  if tick_profile_enabled; then
    profile_reset
    fire_start_ns="$profile_mark_ns"
  fi

  # Host-level dependency pre-flight. Cheap (a handful of command -v calls).
  # Run on every tick fire so a missing dependency surfaces in the cron log
  # immediately rather than as a partial halt across subscribers.
  if ! "$script_dir/check-deps.sh" >/dev/null; then
    log "dependency pre-flight failed; run scripts/check-deps.sh for details"
    exit 1
  fi
  profile_lap "global" "check-deps"

  # One read per tick fire, shared by every subscriber and every display.
  # Failure becomes explicit unknown data and never blocks the queue.
  quota_refresh_tick || true
  quota_log_tick_readings
  local clearance
  if clearance="$(python3 "$script_dir/quota-window.py" observe-claude-reset <<<"$AUTOMETTA_QUOTA_TICK_JSON")"; then
    [[ -z "$clearance" ]] || log "$clearance"
  else
    log "could not record the Claude five-hour window observation"
  fi
  profile_lap "global" "quota"

  sweep_controller_log_retention
  reap_idle_dash_sessions
  profile_lap "global" "controller-sweep"

  # Read into a variable rather than `done < <(sort_subscribers)`: a process
  # substitution forks and runs concurrently with the loop's first blocking
  # read, which would otherwise land its cost (a glob, one
  # read_subscriber_field per file, sort, cut) in the fire's wall clock but
  # outside the lap it should count against.
  local subscriber_list
  subscriber_list="$(sort_subscribers)"
  profile_lap "global" "subscriber-sort"

  local fire_width fire_assigned=0 fire_outstanding=0 fire_waiting=0
  local fire_jobs_dir="$controller_home/subscriber-jobs" earlier_count earlier_skip
  local fire_last_start=0 linger announced=false i
  mkdir -p "$fire_jobs_dir"
  fire_width="$(fire_parallel_width)"
  linger="$(fire_linger_seconds)"
  local -a fire_repo_paths=() fire_manifest_paths=() fire_git_dirs=() fire_pids=() fire_records=()
  local subscriber_file tick_log_repo=""
  while IFS= read -r subscriber_file; do
    [[ -n "$subscriber_file" ]] || continue
    local enabled repo_path manifest_path
    enabled="$(read_subscriber_field "$subscriber_file" "enabled")"
    repo_path="$(read_subscriber_field "$subscriber_file" "repo_path")"
    manifest_path="$(read_subscriber_field "$subscriber_file" "manifest_path")"
    tick_log_repo="$(basename "${repo_path:-$subscriber_file}")"
    profile_lap "$tick_log_repo" "subscriber-read"
    if [[ "$enabled" != "true" ]]; then
      tick_log_repo=""
      continue
    fi
    if [[ -z "$repo_path" || ! -d "$repo_path" ]]; then
      log "invalid repo_path in ${subscriber_file}"
      tick_log_repo=""
      continue
    fi
    local common_dir
    common_dir="$(git -C "$repo_path" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
    while :; do
      earlier_subscriber_jobs "$repo_path" "$common_dir"
      if [[ -n "$earlier_skip" ]]; then
        log "$earlier_skip"
        tick_log_repo=""
        continue 2
      fi
      (( fire_outstanding + earlier_count >= fire_width )) || break
      advance_subscriber_jobs
      if (( fire_outstanding + earlier_count >= fire_width )); then sleep 0.1; fi
    done
    tick_log_repo=""
    if [[ -z "$heartbeat_build_check_json" && -x "$script_dir/heartbeat.sh" ]]; then
      refresh_heartbeat_build_check
      profile_lap "global" "build-check"
    fi
    fire_repo_paths[fire_assigned]="$repo_path"
    fire_manifest_paths[fire_assigned]="$manifest_path"
    fire_git_dirs[fire_assigned]="$common_dir"
    fire_pids[fire_assigned]=""
    fire_assigned=$((fire_assigned + 1))
    fire_outstanding=$((fire_outstanding + 1))
    fire_waiting=$((fire_waiting + 1))
    advance_subscriber_jobs
    if (( fire_width == 1 )); then advance_subscriber_jobs; fi
  done <<< "$subscriber_list"
  while (( fire_outstanding > 0 )); do
    advance_subscriber_jobs
    (( fire_outstanding > 0 )) || break
    if (( fire_width > 1 && fire_waiting == 0 )); then
      if [[ "$announced" == false ]]; then
        log "every subscriber has begun; the fire ends within $linger seconds"
        announced=true
      fi
      if (( SECONDS - fire_last_start >= linger )); then
        for ((i=0; i<fire_assigned; i++)); do
          [[ "${fire_pids[i]}" != done ]] || continue
          if mv "${fire_records[i]}" "${fire_records[i]}.left" 2>/dev/null; then
            tick_log_repo="$(basename "${fire_repo_paths[i]}")"
            log "subscriber ${fire_repo_paths[i]} is still working; the fire ends without it"
            tick_log_repo=""
          fi
          disown "${fire_pids[i]}" 2>/dev/null || true
        done
        break
      fi
    fi
    sleep 0.1
  done
  heartbeat_build_check_json=""

  flush_tick_wakeups

  if tick_profile_enabled; then
    local fire_end_ns
    fire_end_ns="$(date +%s%N)"
    log "profile fire total_ms=$(( (fire_end_ns - fire_start_ns) / 1000000 ))"
  fi

  check_unwatched_fleet || true
  check_review_due || true
}

# Only auto-run when executed directly; sourcing (e.g. for tests) loads the
# functions without firing the tick loop.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
