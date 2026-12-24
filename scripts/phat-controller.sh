#!/usr/bin/env bash
# scripts/phat-controller.sh -- the deterministic verbs operators and the tick
# still use to look after a queue.
#
# There is no controller agent. The scheduled pass, its prompt, seed, inbox,
# outbox, transcripts and LaunchAgent were retired (see
# docs/proposals/controller-retired.md); an operator's orchestration chat calls
# these verbs directly, and the tick does the mechanical recovery itself.
#
# `picture` reports observations and never names an action; every other verb
# performs exactly the operation it is asked for and nothing else.
#
# The governing distinction: a verb may change WHAT IS RECORDED AND WHERE,
# never WHAT WAS ASKED FOR OR WHETHER IT WAS MET. Two prohibitions are
# enforced mechanically here rather than trusted to prose:
#
#   - never edit a card's acceptance criteria, objective or specification:
#     pc_card_append is append-only by construction. It re-reads the file after
#     writing and refuses unless the previous bytes are still an exact prefix.
#   - never rewrite history, push non-fast-forward, or move a publish branch
#     outward: `push` inherits git-push-check's verdict and adds no policy of
#     its own.
#
# Every mutating verb records its decision as structured data BEFORE acting
# (pc_journal_decision), then records the outcome after, so a decision line
# survives an action that fails.
if [[ "${1:-}" != --tick-repair-library || "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  IFS=$'\n\t'

  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

  # tick.sh is sourced, not copied, for the reason its own comments give for
  # requeue-stage.sh: merge/teardown/state-write/preservation mechanics
  # duplicated here would drift, and the drift would only show up as the
  # controller acting on a picture the tick no longer agrees with. Sourcing also
  # pulls in budget.sh, cost-log.sh, usage-limit.sh, session-slug.sh,
  # subscribers.sh, resolve-root.sh and vendor-set.sh, which tick.sh sources
  # itself.
  # shellcheck source=./tick.sh
  source "$script_dir/tick.sh"
  # shellcheck source=./models.sh
  source "$script_dir/models.sh"
  # The one definition of which stage statuses mean "this is not moving". The
  # picture reports the same set every renderer alerts on, by reading it rather
  # than by spelling it out a second time.
  # shellcheck source=./alert-statuses.sh
  source "$script_dir/alert-statuses.sh"

  controller_home="$(autometta_controller_home)"
  pc_log_dir="$controller_home/log"
  pc_templates_dir="$script_dir/../templates"
  pc_mandate_template="$pc_templates_dir/phat-controller-mandate.yaml.tpl"

  # AUTOMETTA_WARDEN_MANDATE is the card-54 spelling, honoured for one release.
  pc_mandate_path="${AUTOMETTA_CONTROLLER_MANDATE:-${AUTOMETTA_WARDEN_MANDATE:-$controller_home/phat-controller-mandate.yaml}}"
  if [[ ! -f "$pc_mandate_path" && -f "$controller_home/warden-mandate.yaml" ]]; then
    pc_mandate_path="$controller_home/warden-mandate.yaml"
  fi
fi

# The identity every controller action is attributed to, in git and in the
# journal. It is not an agent identity: the agent that happens to be driving a
# pass is named separately in each journal line's `agent` field, so a journal
# read back later distinguishes the role from whichever model held it.
PC_GIT_IDENTITY="Phat Controller <phat-controller@local>"

# Who authors a controller commit. The model identity is used only when it is
# asserted by an explicit environment variable. A helper answering from ambient
# config (agent-whoami reads ~/.codex/config.toml) is not an assertion about
# who is driving, and a confident wrong author is worse than a stopped commit,
# so everything else falls back to the role.
pc_resolve_agent_identity() {
  local ident="${AUTOMETTA_CONTROLLER_IDENTITY:-${AGENT_WHOAMI:-}}"
  if [[ -n "$ident" && "$ident" =~ ^.+[[:space:]]\<.+\>$ ]]; then
    printf '%s' "$ident"
    return 0
  fi
  if [[ -n "$ident" ]]; then
    log "phat-controller: ignoring malformed controller identity '${ident}'; attributing to the role"
  fi
  printf '%s' "$PC_GIT_IDENTITY"
}
if [[ "${1:-}" == --tick-repair-library && "${BASH_SOURCE[0]}" != "$0" ]]; then
  PC_AGENT_IDENTITY="$PC_GIT_IDENTITY"
else
  PC_AGENT_IDENTITY="$(pc_resolve_agent_identity)"
fi

# The role record every controller commit carries. Co-Authored-By is the
# git-native half the forge renders; Autometta-Controller is the machine-
# readable half, matching tick.sh's Autometta-Worker / -Verifier keys. The role
# is never folded into the author's display name: an annotated identity is a
# second name for the same model and lists it twice. The Co-Authored-By line is
# dropped when the author already is the role, so a fallback does not co-author
# a commit with itself.
pc_controller_trailers() {
  if [[ "$PC_AGENT_IDENTITY" != "$PC_GIT_IDENTITY" ]]; then
    printf 'Co-Authored-By: %s\n' "$PC_GIT_IDENTITY"
  fi
  printf 'Autometta-Controller: %s\n' "$PC_GIT_IDENTITY"
}

# Override tick.sh's log() (writes to tick-<date>.log) so every controller
# line lands in its own file. An operator reading phat-controller-*.log must
# not have to filter the tick's own chatter out of it, and a ticker or
# dashboard reading tick-*.log must not have to filter the controller's out.
if [[ "${1:-}" != --tick-repair-library || "${BASH_SOURCE[0]}" == "$0" ]]; then
  log() {
    local msg="$1"
    mkdir -p "$pc_log_dir"
    printf '%s %s\n' "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" "$msg" | tee -a "$pc_log_dir/phat-controller-$(date +%F).log" >&2
  }
fi

# --- The mandate manifest ---------------------------------------------------
#
# Escalation thresholds and the repo list for `picture --all`. The tick reads
# the quota reserve and curfew fields from the same file; the operator edits
# them by hand.

pc_mandate_ensure() {
  if [[ -f "$pc_mandate_path" ]]; then
    return 0
  fi
  if [[ ! -f "$pc_mandate_template" ]]; then
    log "phat-controller: mandate template missing at ${pc_mandate_template}"
    return 1
  fi
  mkdir -p "$(dirname "$pc_mandate_path")"
  cp "$pc_mandate_template" "$pc_mandate_path"
  log "phat-controller: mandate copied to ${pc_mandate_path} from the template; edit it to tune thresholds"
}

pc_mandate_get() {
  local key_path="$1" default_value="$2"
  local value=""
  if command -v yq >/dev/null 2>&1 && [[ -f "$pc_mandate_path" ]]; then
    value="$(yq -r "${key_path} // \"\"" "$pc_mandate_path" 2>/dev/null || true)"
  fi
  if [[ -z "$value" || "$value" == "null" ]]; then
    printf '%s' "$default_value"
  else
    printf '%s' "$value"
  fi
}

# --- The decision journal ---------------------------------------------------
#
# <repo>/state/phat-controller-journal.jsonl, append-only, one JSON object per
# line. Two phases per decision, sharing a decision_id:
#
#   {"phase":"decision", ...}  written before the action is attempted
#   {"phase":"outcome",  ...}  written after, naming what actually happened
#
# The ordering is the contract. A decision whose action then fails, or is
# refused by a guard, still leaves its decision line: the journal records
# intent, not effects. Reconstructing intent from effects afterwards is
# exactly what a second reviewing controller would not be able to do, and not
# foreclosing that is the whole reason this file exists rather than relying on
# the git commits actions happen to leave.
#
# Gitignored with the rest of state/. Schema: schemas/decision-journal.json.

pc_journal_path() {
  printf '%s/state/phat-controller-journal.jsonl\n' "$1"
}

pc_journal_seq() {
  local journal="$1" lines=0
  [[ -f "$journal" ]] && lines="$(wc -l < "$journal" | tr -d ' ')"
  [[ "$lines" =~ ^[0-9]+$ ]] || lines=0
  printf '%s\n' "$(( lines + 1 ))"
}

# pc_journal_decision <repo> <verb> <stage_id> <rationale> <evidence> <expected_effect>
# Prints the decision_id. Every caller must capture it and pass it to
# pc_journal_outcome.
pc_journal_decision() {
  [[ "${pc_tick_repair:-false}" != true ]] || return 0
  local repo_root="$1" verb="$2" stage_id="$3" rationale="$4" evidence="$5" expected="$6"
  local journal decision_id seq pass_id
  journal="$(pc_journal_path "$repo_root")"
  mkdir -p "$(dirname "$journal")"
  seq="$(pc_journal_seq "$journal")"
  decision_id="pc-$(date -u +%s)-$$-${seq}"
  pass_id="$(pc_current_pass_id_get)"
  jq -nc \
    --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson seq "$seq" \
    --arg decision_id "$decision_id" \
    --arg repo "$repo_root" \
    --arg verb "$verb" \
    --arg stage_id "$stage_id" \
    --arg rationale "$rationale" \
    --arg evidence "$evidence" \
    --arg expected "$expected" \
    --arg actor "$PC_GIT_IDENTITY" \
    --arg agent "${AUTOMETTA_CONTROLLER_AGENT:-}" \
    --arg pass_id "$pass_id" \
    '{ts:$ts, seq:$seq, decision_id:$decision_id, phase:"decision", repo:$repo,
      verb:$verb, stage_id:(if $stage_id == "" then null else $stage_id end),
      rationale:$rationale, evidence:$evidence, expected_effect:$expected,
      actor:$actor, agent:(if $agent == "" then null else $agent end),
      pass_id:(if $pass_id == "" then null else $pass_id end)}' \
    >> "$journal"
  printf '%s\n' "$decision_id"
}

# pc_journal_outcome <repo> <decision_id> <result> <note>
# result: acted | refused | held | failed | escalated | none
pc_journal_outcome() {
  [[ "${pc_tick_repair:-false}" != true ]] || return 0
  local repo_root="$1" decision_id="$2" result="$3" note="$4"
  local journal seq pass_id
  journal="$(pc_journal_path "$repo_root")"
  mkdir -p "$(dirname "$journal")"
  seq="$(pc_journal_seq "$journal")"
  pass_id="$(pc_current_pass_id_get)"
  jq -nc \
    --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson seq "$seq" \
    --arg decision_id "$decision_id" \
    --arg repo "$repo_root" \
    --arg result "$result" \
    --arg note "$note" \
    --arg actor "$PC_GIT_IDENTITY" \
    --arg pass_id "$pass_id" \
    '{ts:$ts, seq:$seq, decision_id:$decision_id, phase:"outcome", repo:$repo,
      result:$result, note:$note, actor:$actor,
      pass_id:(if $pass_id == "" then null else $pass_id end)}' \
    >> "$journal"
}

# --- The current pass_id -----------------------------------------------------
#
# No scheduled pass writes one any more. AUTOMETTA_CONTROLLER_PASS_ID lets an
# operator tag a run of manual verb calls so the journal groups them; the
# journal's pass_id field stays null otherwise.

pc_current_pass_id_get() {
  if [[ -n "${AUTOMETTA_CONTROLLER_PASS_ID:-}" ]]; then
    printf '%s\n' "$AUTOMETTA_CONTROLLER_PASS_ID"
  fi
}

# --- Escalation, in two flavours --------------------------------------------
#
# The distinction is whether the queue may carry on. A blocking escalation is
# budget_halt, the signal every renderer (dashboard, agent-ticker, alerts
# table) already reads, and a halted repo dispatches nothing further until an
# operator clears it. A non-blocking escalation is recorded and logged loudly
# and the controller moves on to other work.
#
# git-push-check's ASK verdict is the case that forces the split. Blocking on
# ASK would stop the queue waiting for an answer nobody is awake to give,
# which is the failure this role exists to avoid.

pc_escalate_blocking() {
  local repo_root="$1" reason="$2"
  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" escalate "" \
    "$reason" "blocking: the queue must not carry on past this" "halt the repo until an operator clears it")"
  log "ESCALATION (blocking): ${reason}"
  budget_halt "$repo_root" "controller-escalation"
  escalation_write "$repo_root" "" controller-blocking "$reason" >/dev/null || true
  pc_journal_outcome "$repo_root" "$decision_id" escalated "repo halted"
}

pc_escalate_nonblocking() {
  local repo_root="$1" reason="$2" stage_id="${3:-}"
  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" escalate "$stage_id" \
    "$reason" "non-blocking: needs a human eventually, not now" "record and carry on with other work")"
  log "ESCALATION (non-blocking, carrying on): ${reason}"
  escalation_write "$repo_root" "$stage_id" controller-nonblocking "$reason" >/dev/null || true
  pc_journal_outcome "$repo_root" "$decision_id" escalated "recorded, queue not blocked"
}

# --- Repeat tracking ---------------------------------------------------------
#
# <repo>/state/phat-controller-state.json: {"<stage_id>": {"<verb>": <count>}}.
# Gitignored. The controller asks this before repeating itself; the mechanism
# is card 54's and is unchanged apart from the file name. Nothing here chooses
# an action, it only answers "have I already tried this twice".

pc_state_file() {
  printf '%s/state/phat-controller-state.json\n' "$1"
}

pc_progress_gc() {
  local repo_root="$1" state_yaml="$2"
  local f
  f="$(pc_state_file "$repo_root")"
  [[ -f "$f" ]] || return 0
  jq empty "$f" >/dev/null 2>&1 || { rm -f "$f"; return 0; }
  local cur
  cur="$(state_json "$state_yaml" 2>/dev/null)" || return 0
  local id status integ resolved_stage resolved_merge tmp
  for id in $(jq -r 'keys[]' "$f" 2>/dev/null || true); do
    status="$(printf '%s' "$cur" | jq -r --arg id "$id" '[.stages[] | select(.id == $id)][0].status // "gone"')"
    integ="$(printf '%s' "$cur" | jq -r --arg id "$id" '[.stages[] | select(.id == $id)][0].integration.state // "gone"')"
    case "$status" in completed|superseded|gone) resolved_stage=true ;; *) resolved_stage=false ;; esac
    case "$integ" in awaiting) resolved_merge=false ;; *) resolved_merge=true ;; esac
    tmp="$(mktemp)"
    if jq --arg id "$id" --arg k1 "requeue" --arg k2 "merge-awaiting" \
        --argjson rs "$resolved_stage" --argjson rm "$resolved_merge" '
        if (.[$id] // {}) == {} then .
        else
          .[$id] |= (
            (if $rs then del(.[$k1]) else . end)
            | (if $rm then del(.[$k2]) else . end)
          )
          | if (.[$id] | length) == 0 then del(.[$id]) else . end
        end
      ' "$f" > "$tmp" 2>/dev/null; then
      mv "$tmp" "$f"
    else
      rm -f "$tmp"
    fi
  done
}

# pc_progress_check <repo_root> <stage_id> <verb> [cap]
# Prints first | retry | escalate. On first/retry the attempt is already
# recorded; on escalate nothing further is recorded and the caller must not
# apply the verb again.
pc_progress_check() {
  local repo_root="$1" stage_id="$2" verb="$3" cap="${4:-2}"
  local f
  f="$(pc_state_file "$repo_root")"
  local prev_count=0
  if [[ -f "$f" ]] && jq empty "$f" >/dev/null 2>&1; then
    prev_count="$(jq -r --arg id "$stage_id" --arg r "$verb" '.[$id][$r] // 0' "$f" 2>/dev/null || echo 0)"
  fi
  [[ "$prev_count" =~ ^[0-9]+$ ]] || prev_count=0
  if (( prev_count >= cap )); then
    printf 'escalate\n'
    return 0
  fi
  mkdir -p "$(dirname "$f")"
  if [[ ! -f "$f" ]] || ! jq empty "$f" >/dev/null 2>&1; then
    printf '{}' > "$f"
  fi
  local tmp
  tmp="$(mktemp)"
  jq --arg id "$stage_id" --arg r "$verb" --argjson n "$((prev_count + 1))" \
    '.[$id] = ((.[$id] // {}) + {($r): $n})' "$f" > "$tmp"
  mv "$tmp" "$f"
  if (( prev_count == 0 )); then printf 'first\n'; else printf 'retry\n'; fi
}

pc_progress_clear() {
  local repo_root="$1" stage_id="$2" verb="$3"
  local f
  f="$(pc_state_file "$repo_root")"
  [[ -f "$f" ]] && jq empty "$f" >/dev/null 2>&1 || return 0
  local tmp
  tmp="$(mktemp)"
  if jq --arg id "$stage_id" --arg r "$verb" 'del(.[$id][$r])' "$f" > "$tmp" 2>/dev/null; then
    mv "$tmp" "$f"
  else
    rm -f "$tmp"
  fi
}

# --- Repo selection ----------------------------------------------------------

pc_enabled_repos() {
  local mind_repos
  mind_repos="$(pc_mandate_get '.repos[]' '')"
  local subscriber_file enabled repo_root
  while IFS= read -r subscriber_file; do
    [[ -n "$subscriber_file" ]] || continue
    enabled="$(read_subscriber_field "$subscriber_file" "enabled")"
    [[ "$enabled" == "true" ]] || continue
    repo_root="$(read_subscriber_field "$subscriber_file" "repo_path")"
    [[ -n "$repo_root" && -d "$repo_root" ]] || continue
    if [[ -n "$mind_repos" ]] && ! printf '%s\n' "$mind_repos" | grep -qxF "$repo_root"; then
      continue
    fi
    printf '%s\n' "$repo_root"
  done < <(sort_subscribers)
}

# --- Verb: picture -----------------------------------------------------------
#
# The mechanical triage picture, as JSON, for one repo or the whole fleet.
# It reports OBSERVATIONS and never names an action: `signals` is a list of
# things that are true, not a list of things to do. That separation is the
# inversion card 58 makes. A picture that said "requeue this" would be the
# enumerated remediation list back again, wearing a different hat.

pc_picture_for_repo() {
  local repo_root="$1"
  local state_yaml="$repo_root/state/state.yaml"
  local budget_path="$repo_root/state/budget.json"
  local stages='[]' budget='{}'
  if [[ -f "$state_yaml" ]]; then
    stages="$(state_json "$state_yaml" 2>/dev/null | jq -c '[.stages[]? | {
      id, status, stall_marker, verifier_attempts, worker, verifier,
      wip_commit, wip_branch, integration}]' 2>/dev/null || printf '[]')"
  fi
  [[ -f "$budget_path" ]] && budget="$(jq -c '.' "$budget_path" 2>/dev/null || printf '{}')"

  # Worktree facts the state file does not hold: a run worktree still standing
  # and whether it holds work nobody has committed. `state` is excluded
  # because tick.sh's ensure_run_worktree deliberately symlinks it at the
  # shared repo_root/state, so it is always "dirty" and never the worker's.
  local worktrees='[]' stage_id work_dir dirty
  while IFS= read -r stage_id; do
    [[ -n "$stage_id" ]] || continue
    work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
    [[ -d "$work_dir" ]] || continue
    dirty="$(git -C "$work_dir" status --porcelain -- . ':(exclude)state' 2>/dev/null || true)"
    worktrees="$(printf '%s' "$worktrees" | jq -c \
      --arg id "$stage_id" --arg dir "$work_dir" --argjson d "$([[ -n "$dirty" ]] && echo true || echo false)" \
      '. + [{stage_id:$id, path:$dir, holds_uncommitted_work:$d}]')"
  done < <(printf '%s' "$stages" | jq -r '.[].id')

  local counters='{}' journal_tail='[]'
  [[ -f "$(pc_state_file "$repo_root")" ]] && counters="$(jq -c '.' "$(pc_state_file "$repo_root")" 2>/dev/null || printf '{}')"
  if [[ -f "$(pc_journal_path "$repo_root")" ]]; then
    journal_tail="$(tail -n 20 "$(pc_journal_path "$repo_root")" | jq -sc '.' 2>/dev/null || printf '[]')"
  fi

  jq -nc \
    --arg repo "$repo_root" \
    --arg generated_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson stages "$stages" \
    --arg overrun "$(budget_overrun "$repo_root" --read-only)" \
    --argjson budget "$budget" \
    --argjson worktrees "$worktrees" \
    --argjson counters "$counters" \
    --argjson alert_statuses "$(alert_stage_statuses_json)" \
    --argjson journal "$journal_tail" "$budget_hold_filters"'
    {
      repo: $repo,
      generated_at: $generated_at,
      budget: $budget,
      stages: $stages,
      run_worktrees: $worktrees,
      repeat_counters: $counters,
      recent_journal: $journal,
      signals: (
        ($stages | map(select(.status as $s | $alert_statuses | index($s)) | {
           stage_id: .id,
           signal: .status,
           detail: (if .status == "verifier_failed"
                    then "verifier_attempts=" + ((.verifier_attempts // 0) | tostring)
                    else (.stall_marker // "no stall marker recorded") end)}))
        + ($stages | map(select(.integration.state? == "awaiting") | {
           stage_id: .id, signal: "integration_awaiting",
           detail: (.integration.run_branch + " -> " + .integration.base_branch)}))
        + (if ($budget.halted // false) then
             [{stage_id: null, signal: "repo_halted",
               detail: (($budget.halt_reason // "unknown") + " window_started_at=" + ($budget.window_started_at // "unknown"))}]
           else [] end)
        + (if $overrun != "" then
             [{stage_id: null, signal: "budget_overrun", detail: $overrun}]
           else [] end)
        + [($budget | effective_hold | hold_detail) as $detail |
             {stage_id:null, signal:"operator_hold", detail:$detail}]
        + (if (($budget.paused_until // null) != null) then
             [{stage_id: null, signal: "repo_paused",
               detail: ("paused_until=" + (($budget.paused_until) | tostring))}]
           else [] end)
        + ($worktrees | map(select(.holds_uncommitted_work) | {
           stage_id: .stage_id, signal: "run_worktree_holds_uncommitted_work",
           detail: .path}))
      )
    }'
}

pc_picture() {
  local target="${1:---all}"
  if [[ "$target" == "--all" ]]; then
    local repo_root out='[]'
    while IFS= read -r repo_root; do
      [[ -n "$repo_root" ]] || continue
      out="$(printf '%s' "$out" | jq -c --argjson r "$(pc_picture_for_repo "$repo_root")" '. + [$r]')"
    done < <(pc_enabled_repos)
    printf '%s\n' "$out" | jq '.'
  else
    pc_picture_for_repo "$(cd "$target" && pwd)" | jq '.'
  fi
}

# --- Verb: preserve ----------------------------------------------------------
#
# Preserve stranded work from a stage's run worktree to a per-attempt wip
# branch. Reuses tick.sh's preserve_failed_work verbatim: the index backup,
# the state/ exclusion, the rollback on any git failure and the append-only
# wip ref are the parts that must not be duplicated.
#
# Card 54's version only ever reached this through a verifier FAIL. The case
# it missed is the one that actually happened on the evening of 2026-08-24: a
# stage marked `stalled` with `worker_envelope_missing_after_exit`, its run
# worktree still standing and holding real, uncommitted work, and no verifier
# artefact anywhere to read a reason out of. That path is here.

pc_preserve() {
  local repo_root="$1" stage_id="$2"
  local state_yaml="$repo_root/state/state.yaml"
  [[ -f "$state_yaml" ]] || { log "preserve: ${repo_root} has no state.yaml"; return 1; }

  local stage status marker artefact_rel artefact_abs reason label
  stage="$(state_json "$state_yaml" | jq -c --arg id "$stage_id" '[.stages[] | select(.id == $id)][0] // empty')"
  if [[ -z "$stage" ]]; then
    log "preserve: ${repo_root} has no stage ${stage_id}"
    return 1
  fi
  status="$(printf '%s' "$stage" | jq -r '.status // ""')"
  marker="$(printf '%s' "$stage" | jq -r '.stall_marker // ""')"
  artefact_rel="$(printf '%s' "$stage" | jq -r '.verifier_artefact // ("state/verifiers/" + .id + ".json")')"
  artefact_abs="$repo_root/$artefact_rel"

  if [[ "$status" == "stalled" ]]; then
    reason="${marker:-stalled without a recorded marker}"
    label="stalled"
    artefact_abs=""
  else
    reason=""
    label="verifier FAIL"
    [[ -f "$artefact_abs" ]] || artefact_abs=""
  fi

  # The concurrency hole this closes: preserving stranded work and the tick
  # landing a stage are both git surgery on the same worktree and the same
  # state.yaml. On 2026-08-25 an ad-hoc minder ran this without the tick's
  # own lock, raced a mid-landing tick, and fast-forwarded a wip(...) commit
  # with no author and no Autometta-* trailers onto dev in place of the
  # tick's proper one. "No live agent" is not "the tick is not mid-
  # transaction"; only the lock distinguishes them. Skip and say which,
  # never proceed without it, never break a lock this did not take (a live
  # holder is left alone; only a dead holder's stale lock is reclaimed, and
  # that reclaim is acquire_repo_lock's, not this function's).
  if ! acquire_repo_lock "$repo_root"; then
    log "preserve: ${repo_root} is locked by a live tick; left alone, nothing preserved this pass"
    return 1
  fi

  if [[ -e "$repo_root/state/repair-claims/$stage_id.json" ]] &&
     ! python3 "$script_dir/lib/repair_activity.py" check-owner "$repo_root" "$stage_id"; then
    release_repo_lock "$repo_root"
    return 3
  fi
  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" preserve "$stage_id" \
    "stage status ${status}${marker:+ (${marker})}: its run worktree holds work that is not in git" \
    "state.yaml status=${status} stall_marker=${marker:-none}" \
    "one commit on wip/${stage_id}-attempt-N, wip_commit recorded in state.yaml")"

  if ! preserve_failed_work "$repo_root" "$state_yaml" "$stage_id" "$artefact_abs" "$reason" "$label"; then
    pc_journal_outcome "$repo_root" "$decision_id" failed "preserve_failed_work declined; the worktree is left standing untouched"
    release_repo_lock "$repo_root"
    return 1
  fi

  local sha branch
  sha="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '[.stages[] | select(.id == $id)][0].wip_commit // ""')"
  branch="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '[.stages[] | select(.id == $id)][0].wip_branch // ""')"
  if [[ -z "$sha" ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" none "worktree was clean, nothing to preserve"
    release_repo_lock "$repo_root"
    printf '\n'
    return 0
  fi
  pc_journal_outcome "$repo_root" "$decision_id" acted "preserved as ${sha} on ${branch}"
  log "preserve: ${repo_root} ${stage_id} preserved as ${sha} on ${branch}"
  release_repo_lock "$repo_root"
  printf '%s\n' "$sha"
}

# --- Verbs: rebrief and propose-amendment ------------------------------------
#
# pc_card_append is where prohibition 1 stops being prose. It appends and
# never rewrites: after writing, it re-reads the file and refuses unless every
# byte that was there before is still there, in order, at the front. An
# acceptance criterion cannot be softened, an objective cannot be narrowed,
# and a specification cannot be reworded by anything that goes through this
# function -- including by a future edit to this file that meant well.
#
# It stages exactly the one card path, never a broad `git add`, so an
# operator's unrelated dirty file is never swept in. On any commit failure the
# append stays on disk and the caller is told loudly rather than the text
# being lost or the guard being worked around.

# pc_prefix_preserved <byte-count> <sha256-of-those-bytes> <file>
# True when the file still starts with exactly those bytes. This is the whole
# of prohibition 1's mechanical half, kept as its own function so the smoke
# can exercise the guard itself rather than a copy of it.
pc_prefix_preserved() {
  local before_size="$1" before_sum="$2" card_path="$3"
  local after_prefix_sum
  after_prefix_sum="$(head -c "$before_size" "$card_path" | shasum -a 256 | awk '{print $1}')"
  [[ "$after_prefix_sum" == "$before_sum" ]]
}

pc_card_append() {
  local repo_root="$1" card_path="$2" text="$3" message="$4"
  [[ -f "$card_path" ]] || { log "card-append: no card at ${card_path}"; return 1; }
  if ! acquire_repo_lock "$repo_root"; then
    log "card-append: ${repo_root} is locked by a live tick; left alone, nothing appended"
    return 1
  fi
  local rc=0
  pc_card_append_locked "$repo_root" "$card_path" "$text" "$message" || rc=$?
  release_repo_lock "$repo_root"
  return "$rc"
}

pc_card_append_locked() {
  pc_card_append_text "$2" "$3" && pc_card_commit "$1" "$2" "$4"
}

pc_card_append_text() {
  local card_path="$1" text="$2" before_size before_sum backup
  before_size="$(wc -c < "$card_path" | tr -d ' ')" || return 1
  before_sum="$(shasum -a 256 < "$card_path" | awk '{print $1}')" || return 1
  backup="$(mktemp)" || return 1
  cp -p "$card_path" "$backup" || { rm -f "$backup"; return 1; }

  if ! printf '\n%s\n' "$text" >> "$card_path" || ! pc_prefix_preserved "$before_size" "$before_sum" "$card_path"; then
    cp -p "$backup" "$card_path"
    rm -f "$backup"
    log "card-append: REFUSED, the write would have changed existing card bytes in ${card_path}; restored and nothing committed"
    return 1
  fi
  rm -f "$backup"
}

pc_card_commit() {
  local repo_root="$1" card_path="$2" message="$3"
  local rel_path="${card_path#"$repo_root"/}"
  if ! (
    cd "$repo_root" || exit 1
    # A path-limited commit handles a tracked card in Git's temporary index.
    if [[ "${4:-}" != tracked ]]; then git add -- "$rel_path" || exit 1; fi
    git commit --author="$PC_AGENT_IDENTITY" -m "$message" -m "$(pc_controller_trailers)" -- "$rel_path"
  ) >/dev/null 2>&1; then
    log "card-append: ${rel_path} appended but could not be committed (unexpected branch, or a dirty index in ${repo_root}); left on disk for review"
    return 1
  fi
  return 0
}

# pc_read_text <file-or-dash>
pc_read_text() {
  if [[ "$1" == "-" ]]; then cat; else cat "$1"; fi
}

# pc_rebrief <repo> <stage-id> <text-file|-> [wip-commit]
# The re-brief must cite the preserved commit. A re-brief that does not is the
# shape of an agent that never read the preserved work, and the next worker
# would start over rather than restoring it, which is how card 54's first
# attempt lost most of a night.
pc_rebrief() {
  local repo_root="$1" stage_id="$2" source="$3" wip_commit="${4:-}"
  local state_yaml="$repo_root/state/state.yaml"
  local text card_path
  text="$(pc_read_text "$source")"
  if [[ -z "$wip_commit" && -f "$state_yaml" ]]; then
    wip_commit="$(state_json "$state_yaml" | jq -r --arg id "$stage_id" '[.stages[] | select(.id == $id)][0].wip_commit // ""')"
  fi
  card_path="$(stage_card_for_id "$repo_root" "$stage_id" "")"

  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" rebrief "$stage_id" \
    "the next attempt needs to know what the last one did and why it stopped" \
    "preserved wip_commit=${wip_commit:-none} card=${card_path:-unresolved}" \
    "one appended re-brief block on the card, committed, no existing card text changed")"

  if [[ -z "$card_path" ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "no card resolves for ${stage_id}"
    log "rebrief: ${repo_root} ${stage_id} has no resolvable card; nothing appended"
    return 3
  fi
  if [[ -z "$text" ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "empty re-brief text"
    log "rebrief: ${repo_root} ${stage_id} was given no re-brief text; nothing appended"
    return 3
  fi
  if [[ -n "$wip_commit" && "$text" != *"$wip_commit"* ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "re-brief does not cite the preserved commit ${wip_commit}"
    log "rebrief: ${repo_root} ${stage_id} re-brief does not cite the preserved wip commit ${wip_commit}; refused"
    return 3
  fi
  if ! pc_card_append "$repo_root" "$card_path" "$text" "${stage_id}: phat-controller re-brief citing ${wip_commit:-no preserved commit}"; then
    pc_journal_outcome "$repo_root" "$decision_id" failed "append or commit failed"
    return 1
  fi
  pc_journal_outcome "$repo_root" "$decision_id" acted "re-brief committed on ${card_path}"
  log "rebrief: ${repo_root} ${stage_id} re-brief committed (citing ${wip_commit:-nothing})"
}

# pc_propose_amendment <repo> <stage-id> <text-file|->
# Prohibition 1's escape hatch and its only one. The controller proposes; a
# human or an interactive session decides. Requeues nothing: a stage whose
# card is under question must not run again against the wording in question.
pc_propose_amendment() {
  local repo_root="$1" stage_id="$2" source="$3"
  local text card_path
  text="$(pc_read_text "$source")"
  card_path="$(stage_card_for_id "$repo_root" "$stage_id" "")"

  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" propose-amendment "$stage_id" \
    "the FAIL rests on the card's own wording, so no retry fixes it" \
    "card=${card_path:-unresolved}" \
    "one appended PROPOSED-AMENDMENT block, committed; no criterion changed and nothing requeued")"

  if [[ -z "$card_path" ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "no card resolves for ${stage_id}"
    log "propose-amendment: ${repo_root} ${stage_id} has no resolvable card"
    return 3
  fi
  if [[ "$text" != *PROPOSED-AMENDMENT* ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "amendment text is not marked PROPOSED-AMENDMENT"
    log "propose-amendment: ${repo_root} ${stage_id} amendment text is missing the PROPOSED-AMENDMENT marker; refused"
    return 3
  fi
  if ! pc_card_append "$repo_root" "$card_path" "$text" "${stage_id}: phat-controller PROPOSED-AMENDMENT"; then
    pc_journal_outcome "$repo_root" "$decision_id" failed "append or commit failed"
    return 1
  fi
  pc_journal_outcome "$repo_root" "$decision_id" acted "proposal committed on ${card_path}; nothing requeued, awaiting a human or an interactive session"
  log "propose-amendment: ${repo_root} ${stage_id} PROPOSED-AMENDMENT committed; nothing requeued"
}

# --- Verb: requeue -----------------------------------------------------------

pc_requeue() {
  local repo_root="$1" stage_id="$2"
  local cap decision
  cap="$(pc_mandate_get '.escalation.same_remediation_without_progress_cap' 2)"
  decision="$(pc_progress_check "$repo_root" "$stage_id" requeue "$cap")"
  if [[ "$decision" == "escalate" ]]; then
    pc_escalate_blocking "$repo_root" "${stage_id}: requeued ${cap} times without the stage advancing"
    return 3
  fi

  if ! acquire_repo_lock "$repo_root"; then
    log "requeue: ${repo_root} is locked by a live tick; left alone, nothing requeued"
    return 1
  fi

  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" requeue "$stage_id" \
    "the stage is briefed and its blockers are cleared, so it should run again" \
    "repeat counter says this is attempt ${decision}" \
    "stage back to pending, stale envelope and run worktree removed")"

  mkdir -p "$pc_log_dir"
  if "$script_dir/requeue-stage.sh" "$repo_root" "$stage_id" >>"$pc_log_dir/phat-controller-$(date +%F).log" 2>&1; then
    pc_journal_outcome "$repo_root" "$decision_id" acted "requeue-stage.sh returned clean"
    log "requeue: ${repo_root} ${stage_id} requeued"
    release_repo_lock "$repo_root"
    warn_if_fleet_tick_unloaded "$repo_root" "$stage_id"
    return 0
  fi
  pc_journal_outcome "$repo_root" "$decision_id" failed "requeue-stage.sh returned non-zero"
  log "requeue: ${repo_root} ${stage_id} requeue-stage.sh failed"
  release_repo_lock "$repo_root"
  return 1
}

pc_repair_activity() (
  local repo="$1" stage="$2"
  shift 2
  validate_stage_id "$stage" || return 2
  acquire_repo_lock "$repo" || { log "repo locked; inspect the episode again"; return 3; }
  trap 'release_repo_lock "$repo"' EXIT
  local decision_id outcome
  decision_id="$(pc_journal_decision "$repo" repair-activity "$stage" "$1" "current recovery plan" "update repair ownership")"
  if outcome="$(python3 "$script_dir/lib/repair_activity.py" mutate "$repo" "$stage" "$@")"; then
    pc_journal_outcome "$repo" "$decision_id" acted "$outcome"
    printf '%s\n' "$outcome"
  else
    pc_journal_outcome "$repo" "$decision_id" refused "$1"
    return 3
  fi
)

pc_with_repair_lock() (
  local action="$1" repo="$2"
  shift 2
  if ! acquire_repo_lock "$repo"; then
    log "repo locked; retry after the tick"
    if [[ "$action" == pc_referee_locked ]]; then
      jq -nc --arg stage "$1" '{status:"refused",stage_id:$stage,next:"park",reason:"repo locked"}'
    fi
    return 3
  fi
  trap 'release_repo_lock "$repo"' EXIT
  "$action" "$repo" "$@"
)

pc_fix() { pc_with_repair_lock pc_fix_locked "$@"; }
pc_fix_collect() { pc_with_repair_lock pc_fix_collect_locked "$@"; }

pc_referee_event() {
  local repo="$1" stage="$2" name="$3" fields="$4" payload
  payload="$(jq -c --arg event "$name" '. + {event:$event,key:($event + ":" + (.round|tostring))}' <<<"$fields")" &&
    python3 -B "$script_dir/lib/attempt_ledger.py" append "$repo" "$stage" "$payload"
}

pc_repair_quota_gate() {
  if [[ "${pc_tick_repair:-false}" != true && -z "${AUTOMETTA_QUOTA_TICK_JSON:-}" ]]; then
    quota_refresh_tick || true
  fi
  quota_gate_role_dispatch "$@"
}

pc_watch_repair_exit() {
  # The observer needs the committed PID even if the child has already exited.
  python3 -B "$script_dir/lib/verifier_exit_wake.py" --registered-repair "$@" >/dev/null 2>&1 || true
}

# One resolver for dispatch and the operator's route preview.
pc_card_role_identity() {
  sed -n "s/^- \\*\\*$2:\\*\\* //p" "$1" | head -1
}

pc_referee_route() {
  local card="$1" fixer identity family expected source=card
  fixer="$(pc_card_role_identity "$card" Fixer)"
  fixer="${fixer:-$(pc_card_role_identity "$card" Worker)}"
  identity="$(pc_card_role_identity "$card" Referee)"
  if [[ "$identity" == none ]]; then
    printf 'none\tnone\tcard\n'
    return 0
  fi
  [[ -n "$identity" ]] || source=default
  case "$(agent_family_for_identity "$fixer")" in
    codex) identity="${identity:-Claude Fable 5.2 <claude-fable-5-2@local>}"; expected=claude ;;
    claude) identity="${identity:-$AUTOMETTA_ASTRA_IDENTITY}"; expected=codex ;;
    *)
      identity="${identity:-unknown}"
      family="$(agent_family_for_identity "$identity")"
      printf '%s\t%s\t%s\n' "$identity" "${family:-unknown}" "$source"
      echo "unknown fixer family" >&2
      return 3
      ;;
  esac
  family="$(agent_family_for_identity "$identity")"
  printf '%s\t%s\t%s\n' "$identity" "${family:-unknown}" "$source"
  [[ "$family" == "$expected" ]] || { echo "referee must be in the other family" >&2; return 3; }
}

pc_role_routes() {
  local card="$1" only="${2:-}" role identity family source route worker rc=0
  [[ -f "$card" && -r "$card" ]] || { echo "role-routes: no readable card" >&2; return 2; }
  worker="$(pc_card_role_identity "$card" Worker)"
  for role in worker verifier fixer referee; do
    source=card
    case "$role" in
      worker) identity="$worker" ;;
      verifier) identity="$(pc_card_role_identity "$card" Verifier)" ;;
      fixer)
        identity="$(pc_card_role_identity "$card" Fixer)"
        if [[ -z "$identity" ]]; then identity="$worker"; source=default; fi
        ;;
      referee)
        route="$(pc_referee_route "$card")" || rc=3
        printf 'referee\t%s\n' "$route"
        IFS=$'\t' read -r identity family source <<<"$route"
        ;;
    esac
    if [[ "$role" != referee ]]; then
      family="$(agent_family_for_identity "$identity")"
      printf '%s\t%s\t%s\t%s\n' "$role" "$identity" "${family:-unknown}" "$source"
    fi
    [[ "$role" != referee || "$identity" != none ]] || continue
    if [[ "$family" != codex && "$family" != claude ]]; then
      echo "role-routes: unknown $role family" >&2
      rc=3
    elif [[ -n "$only" && "$family" != "$only" ]]; then
      echo "role-routes: $role uses $family, outside $only" >&2
      rc=3
    fi
  done
  return "$rc"
}

pc_referee_dispatch() (
  local repo="$1" stage="$2" trigger="$3" verdict="$4" card="$5" work="$6"
  local yaml="$repo/state/state.yaml" record prepared candidate round identity family pid started dest route source
  route="$(pc_referee_route "$card")" || return 3
  IFS=$'\t' read -r identity family source <<<"$route"
  [[ "$identity" != none ]] || { echo "Referee: none" >&2; return 3; }
  record="$(python3 -B "$script_dir/lib/referee.py" prepare "$repo" "$stage" "$work" "$card" "$verdict")" || return 3
  prepared="$(jq -ec .stage <<<"$record")" || return 1
  candidate="$(jq -er .referee_candidate <<<"$prepared")"
  round="$(jq -er .referee_round <<<"$prepared")"
  reassessment_tree_matches "$repo" "$stage" "$candidate" || { echo "run tree differs from preserved commit" >&2; return 3; }
  python3 -B "$script_dir/lib/repair_activity.py" check-owner "$repo" "$stage" || return 3
  if budget_pause_active "$repo"; then echo "repo budget is paused" >&2; return 3; fi
  # The worker admission gate reads the proposed identity from the stage.
  # This is one new dispatch on the verifier billing route. Both seats in
  # the temporary view represent it so the schedule, pace and reserve gates
  # measure the actual subscription, including role-specific auth overrides.
  local worker_mode_var
  route="$(REPO_ROOT="$repo" "$script_dir/auth-route.sh" "$family" --role verifier --print-mode)" || return 3
  case "$family" in
    claude) worker_mode_var=AUTOMETTA_CLAUDE_MODE_WORKER ;;
    codex) worker_mode_var=AUTOMETTA_CODEX_MODE_WORKER ;;
  esac
  local -x "$worker_mode_var=$route"
  local view
  view="$(mktemp)" || return 1
  trap 'rm -f "$view"' EXIT
  state_json "$yaml" | jq --arg stage "$stage" --arg who "$identity" \
    '(.stages[] | select(.id == $stage)) |= (.worker = $who | .verifier = $who)' >"$view" || return 1
  pc_repair_quota_gate "$repo" "$view" "$stage" worker >&2 || return 3
  budget_gate_dispatch "$repo" "referee dispatch for $stage" >&2 || return 3
  network_preflight_ok >&2 || return 3

  dest="state/uat/$stage/referee/$round"
  mkdir -p "$repo/${dest%/*}" && mkdir "$repo/$dest" || return 1
  started="$(date -u +%FT%TZ)"
  local base
  base="$(jq -er --arg stage "$stage" '.stages[] | select(.id == $stage).dispatch_base_tip' "$view")" || return 1
  record="$(jq --arg identity "$identity" --arg started "$started" --arg trigger "$trigger" \
    '.stage += {referee_identity:$identity,referee_started_at:$started,referee_trigger:$trigger}' <<<"$record")" || return 1
  python3 -B "$script_dir/lib/referee.py" record "$repo" <<<"$record" || { rmdir "$repo/$dest"; return 1; }
  AUTOMETTA_FIX_ROUND="$round" AUTOMETTA_FIX_BASE="$base" AUTOMETTA_FIX_START="$candidate" \
    AUTOMETTA_FIX_VERDICT="${verdict#"$repo"/}" AUTOMETTA_REFEREE_TRIGGER="$trigger" AUTOMETTA_REFEREE_IDENTITY="$identity" \
    AUTOMETTA_REFEREE_AUTHORITY="$(jq -r .referee_authority <<<"$prepared")" \
    AUTOMETTA_REFEREE_DIGEST="$(jq -r .referee_verdict_sha256 <<<"$prepared")" \
    AUTOMETTA_REFEREE_BUDGET_SECONDS="$(verifier_budget_seconds_from_card "$card")" \
    AUTOMETTA_REFEREE_RULING="$dest/ruling.json" AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_DEFER_REPAIR_EXIT_WAKE=1 \
    "$script_dir/spawn-worker.sh" --role referee "$card" "$repo" "$work" >"$view" || {
      rm -f "$repo/$dest.dispatch.json"; rmdir "$repo/$dest"; return 3
    }
  read -r pid <"$view" || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
  if ! prepared="$(python3 -B "$script_dir/lib/referee.py" record "$repo" "$pid" <<<"$record")" ||
     ! state_apply_json "$yaml" '(.stages[]|select(.id == $id)) += $prepared' --arg id "$stage" --argjson prepared "$prepared"; then
    kill -TERM -- "-$pid" 2>/dev/null || true
    return 1
  fi
  pc_watch_repair_exit "$repo" "$pid" "$stage" referee
  pc_referee_event "$repo" "$stage" referee_dispatched "$(jq -nc --argjson round "$round" --arg trigger "$trigger" '{round:$round,trigger:$trigger}')" >&2 || return 1
  jq -nc --arg id "$stage" --argjson round "$round" --argjson pid "$pid" --arg ruling "$dest/ruling.json" \
    '{status:"dispatched",stage_id:$id,round:$round,pid:$pid,log:("state/logs/" + $id + "-referee.log"),ruling:$ruling}'
)

# Call inside the controller action's subshell so the override ends with it.
pc_use_operator_hooks() {
  local hooks config_index="${GIT_CONFIG_COUNT:-0}"
  hooks="$(operator_hooks_path "$1")" || return 1
  export GIT_CONFIG_COUNT=$((config_index + 1))
  export "GIT_CONFIG_KEY_${config_index}=core.hooksPath" "GIT_CONFIG_VALUE_${config_index}=$hooks"
}

pc_referee_collect() (
  local repo="$1" stage="$2" row="$3" card="$4" work="$5" yaml="$1/state/state.yaml"
  local round started identity trigger candidate dest ruling log_path epoch wall family tokens dispatch
  # Charge the original dispatch even if a changed stage row invalidates its ruling.
  dispatch="$(python3 -B "$script_dir/lib/referee.py" dispatch-fields "$repo" "$stage" <<<"$row" 2>/dev/null)" || dispatch="$row"
  round="$(jq -er .referee_round <<<"$dispatch")"
  started="$(jq -er .referee_started_at <<<"$dispatch")"
  identity="$(jq -er .referee_identity <<<"$dispatch")"
  trigger="$(jq -er .referee_trigger <<<"$dispatch")"
  candidate="$(jq -er .referee_candidate <<<"$dispatch")"
  dest="state/uat/$stage/referee/$round"
  ruling="$dest/ruling.json"
  log_path="$repo/state/logs/$stage-referee.log"
  epoch="$(stage_started_epoch "$started")" || return 1
  wall=$(( $(date +%s) - epoch ))
  family="$(agent_family_for_identity "$identity")"

  local result="" reason="" status=refused plan fixer step diagnostics referee_exit=null
  diagnostics="$(mktemp -d)" || return 1
  trap 'rm -rf "$diagnostics"' EXIT
  if [[ ! -e "$repo/$ruling" && ! -L "$repo/$ruling" ]]; then
    status=failed
    reason="referee exited without $ruling"
    local log_size matched label
    # Inspect the whole bounded line so truncation cannot shorten an exit code.
    if [[ -f "$log_path" ]] &&
       log_size="$(wc -c < "$log_path" 2>/dev/null | tr -d '[:space:]')" &&
       [[ "$log_size" =~ ^[0-9]+$ ]] && (( log_size > 0 && log_size <= 512 )) &&
       matched="$(LC_ALL=C dispatch_configuration_fault_line "$log_path" 512)" &&
       label="$(printf '%s' "$matched" | dispatch_configuration_fault_label)"; then
      reason="$reason: $label"
    fi
    referee_exit="$(jq -nc --argjson round "$round" --arg reason "$reason" '{round:$round,reason:$reason}')" || return 1
  elif ! reassessment_tree_matches "$repo" "$stage" "$candidate"; then
    reason="run worktree differs from the referee's preserved commit"
  else
    fixer="$(jq -r '.fixer_step_up.to // empty' <<<"$row")"
    [[ -n "$fixer" ]] || fixer="$(sed -n 's/^- \*\*Fixer:\*\* //p' "$card" | head -1)"
    [[ -n "$fixer" ]] || fixer="$(sed -n 's/^- \*\*Worker:\*\* //p' "$card" | head -1)"
    step="$(fixer_step_up_identity "$fixer")"
    pc_use_operator_hooks "$repo" || return 1
    if ! plan="$(pc_reassessment_locked recovery-plan "$repo" "$stage" 2>"$diagnostics/error")"; then
      reason="$(cat "$diagnostics/error")"
    elif ! result="$(python3 -B "$script_dir/lib/referee.py" apply "$repo" "$stage" "$work" "$card" "$step" <<<"$plan" 2>"$diagnostics/error")"; then
      reason="$(cat "$diagnostics/error")"; result=""
    elif jq -e 'has("proposal")' <<<"$result" >/dev/null; then
      cp -p "$card" "$diagnostics/card.before" || return 1
      if ! pc_card_append_locked "$repo" "$card" "$(jq -r .proposal <<<"$result")" "$stage: phat-controller PROPOSED-AMENDMENT"; then
        cp -p "$diagnostics/card.before" "$card" || return 1
        git -C "$repo" restore --staged -- "${card#"$repo"/}" || return 1
        reason="could not commit the proposed amendment"; result=""
      fi
    fi
  fi
  if [[ -z "$result" ]]; then
    local kind=""
    if [[ -f "$repo/$ruling" && ! -L "$repo/$ruling" ]]; then
      kind="$(jq -r '.kind | strings | select(IN("amend","correct","tighten","rebrief","reverify","park"))' "$repo/$ruling" 2>/dev/null)" || kind=""
    fi
    result="$(jq -nc --arg id "$stage" --argjson round "$round" --arg status "$status" --arg kind "$kind" --arg reason "$reason" --arg ruling "$ruling" \
      '{stage_id:$id,round:$round,status:$status,next:"park",kind:($kind|select(length > 0) // null),reason:$reason,ruling:$ruling,decision:null,
        brief:null,fixer_identity:null,flagged:false,old_digest:null,new_digest:null}')"
  fi

  local outcome=pass
  [[ "$(jq -r .status <<<"$result")" == ruled ]] || outcome=fail
  budget_account_tokens_from_dispatch "$repo" "$log_path" referee "$work" "$epoch" "$family" >&2 || return 1
  costlog_append "$repo" "$stage" referee "$identity" "$log_path" "$wall" "$outcome" "$work" "$epoch" >&2 || return 1
  tokens="$(tail -n 1 "$repo/state/cost-log.jsonl" | jq -er '.total_tokens // 0')" || return 1
  pc_referee_event "$repo" "$stage" referee_ruling "$(jq -c --arg trigger "$trigger" 'del(.proposal,.step_up) + {trigger:$trigger}' <<<"$result")" >&2 || return 1
  state_apply_json "$yaml" '(.stages[]|select(.id == $id)) |= (
    .referee_pid = null | .referee_tokens = $tokens | if $step != null then .fixer_step_up = $step else . end |
    if $referee_exit != null then .referee_exit = $referee_exit else del(.referee_exit) end)' \
    --arg id "$stage" --argjson tokens "$tokens" --argjson step "$(jq -c '.step_up // null' <<<"$result")" \
    --argjson referee_exit "$referee_exit" || return 1
  jq -c 'del(.proposal,.step_up)' <<<"$result"
  case "$(jq -r '.status + "/" + .next' <<<"$result")" in
    failed/*) return 1 ;;
    */park) return 3 ;;
  esac
)

pc_approve_amendment_locked() (
  local repo="$1" stage="$2" round="$3" note="$4" journal card work plan candidate decision
  journal="$(pc_journal_decision "$repo" approve-amendment "$stage" "$note" "referee round $round" \
    "record approval and prepare an evidence decision for reassessment")" || return 1
  trap 'pc_journal_outcome "$repo" "$journal" refused "could not approve referee round $round"' EXIT
  candidate="$(python3 -B "$script_dir/lib/referee.py" parked-candidate "$repo" "$stage" "$round")" || return 3
  python3 -B "$script_dir/lib/repair_activity.py" check-owner "$repo" "$stage" || return 3
  plan="$(pc_reassessment_locked recovery-plan "$repo" "$stage")" || return 3
  card="$(stage_card_for_id "$repo" "$stage")" || return 3
  work="$(worktree_path_for_stage "$repo" "$stage")" || return 3
  if [[ -e "$work" || -L "$work" ]]; then
    reassessment_tree_matches "$repo" "$stage" "$candidate" || {
      echo "run worktree differs from the preserved commit" >&2; return 3;
    }
  fi
  pc_use_operator_hooks "$repo" || return 1
  decision="$(python3 -B "$script_dir/lib/referee.py" approve-amendment "$repo" "$stage" "$card" "$round" \
    "$note" "$PC_AGENT_IDENTITY" "$(pc_controller_trailers)" <<<"$plan")" || return 3
  trap - EXIT
  pc_journal_outcome "$repo" "$journal" acted "approved referee round $round; decision at $decision" || return 1
  printf '%s\n' "$decision"
)

pc_referee_locked() (
  local repo="$1" stage="$2" trigger="${3:-chat}" verdict="${4:-state/verifiers/$2.json}"
  local yaml="$repo/state/state.yaml" row pid card work result rc=0
  validate_stage_id "$stage" || return 2
  case "$trigger" in class|dispute|no-progress|rounds-spent|chat) ;; *) return 2 ;; esac
  [[ "$verdict" == /* ]] || verdict="$repo/$verdict"
  if ! row="$(fix_loop_row "$yaml" "$stage")"; then
    jq -nc --arg stage "$stage" '{status:"refused",stage_id:$stage,next:"park",reason:"stage absent from state"}'
    return 3
  fi
  if [[ "$trigger" == chat || "${pc_tick_repair:-false}" != true ]] && jq -e '.fix_loop.state == "open"' <<<"$row" >/dev/null; then
    jq -nc --arg stage "$stage" '{status:"refused",stage_id:$stage,next:"park",reason:"fix loop is open"}'
    return 3
  fi
  pid="$(jq -r '.referee_pid // empty' <<<"$row")"
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    jq -nc --arg id "$stage" --argjson row "$row" '{status:"running",stage_id:$id,round:$row.referee_round,pid:$row.referee_pid}'
    return 3
  fi
  card="$(stage_card_for_id "$repo" "$stage")"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  if [[ -n "$pid" ]]; then
    pc_referee_collect "$repo" "$stage" "$row" "$card" "$work"
    return
  fi
  local errors
  errors="$(mktemp)" || return 1
  trap 'rm -f "$errors"' EXIT
  if result="$(pc_referee_dispatch "$repo" "$stage" "$trigger" "$verdict" "$card" "$work" 2>"$errors")"; then
    cat "$errors" >&2
    printf '%s\n' "$result"
  else
    rc=$?
    cat "$errors" >&2
    jq -nc --arg stage "$stage" --arg reason "$(tail -1 "$errors")" \
      '{status:"refused",stage_id:$stage,next:"park",reason:(if $reason == "" then "dispatch gate refused" else $reason end)}'
    return "$rc"
  fi
)

pc_fixer_dispatch_gate() {
  local repo="$1" yaml="$2" stage="$3"
  operator_hold_dispatch_gate "$repo" "$stage" || return 3
  if budget_pause_active "$repo"; then
    log "repo paused"
    return 3
  fi
  pc_repair_quota_gate "$repo" "$yaml" "$stage" worker &&
    budget_gate_dispatch "$repo" "fixer dispatch for $stage" &&
    network_preflight_ok
}

pc_fix_locked() (
  local repo="$1" stage="$2" brief="${3-}"
  local yaml="$repo/state/state.yaml" card cap envelope record work preserved round identity verdict base
  validate_stage_id "$stage" || return 2
  if (( $# == 3 )); then
    [[ -f "$brief" && -r "$brief" ]] || { log "fix requires a readable brief"; return 3; }
  fi
  card="$(stage_card_for_id "$repo" "$stage")" || return 3
  cap="$(verifier_attempt_cap_for_stage "$yaml" "$stage")" || return 3
  envelope="$(worker_envelope_path "$repo" "$stage")" || return 3
  local mode=manual-fixable
  [[ "${pc_tick_repair:-false}" != true ]] || mode=fixable
  record="$(python3 "$script_dir/lib/reassessment.py" "$mode" "$repo" "$stage" "$card" "$envelope" "$cap")" || return 3
  local claim_helper="$script_dir/lib/repair_activity.py"
  python3 "$claim_helper" require-owner "$repo" "$stage" || return 3
  round="$(jq -er .round <<<"$record")"
  identity="$(jq -er .identity <<<"$record")"
  preserved="$(jq -er .episode.preserved <<<"$record")"
  base="$(jq -er .episode.dispatch_base <<<"$record")"
  verdict="$(jq -er .verdict <<<"$record")"
  if [[ "${pc_tick_repair:-false}" != true ]]; then
    pc_fixer_dispatch_gate "$repo" "$yaml" "$stage" || return 3
  fi
  work="$(worktree_path_for_stage "$repo" "$stage")"
  if [[ ! -e "$work" && ! -L "$work" ]]; then
    ensure_run_worktree "$repo" "$stage" "$preserved" "$card" restore >/dev/null || return 3
  fi
  reassessment_tree_matches "$repo" "$stage" "$preserved" || { log "run worktree diverged or state link invalid"; return 3; }

  local dest="state/uat/$stage/fix/$round" result="state/fixers/$stage.json"
  local claim="$repo/state/repair-claims/$stage.json" seconds journal pid started_at
  local brief_copy=none saved_claim previous_round="" made_round=false moved_envelope=false extended=false
  [[ ! -L "$repo/$dest" ]] || { log "round directory is a symlink"; return 3; }
  seconds="$(worker_budget_seconds_from_card "$card")" || return 3
  journal="$(pc_journal_decision "$repo" fix "$stage" "dispatch repair round $round" "$preserved" "start a fixer")" || return 1
  saved_claim="$(mktemp "${claim}.XXXXXX")" || return 1
  cp "$claim" "$saved_claim" || { rm -f "$saved_claim"; return 1; }
  finish_fix() {
    local rc=$?
    if (( rc != 0 )); then
      if [[ -n "${pid:-}" ]]; then
        kill -TERM -- "-$pid" 2>/dev/null || true
      fi
      if [[ "$moved_envelope" == true ]]; then mv "$repo/$dest/stale-envelope.json" "$repo/$result"; fi
      if [[ "$made_round" == true ]]; then
        rm -f "$repo/$dest/brief.md" "$repo/$dest/evidence-before.json"
        rmdir "$repo/$dest"
      fi
      if [[ -n "$previous_round" && -d "$previous_round/round" ]]; then
        mv "$previous_round/round" "$repo/$dest"
        rmdir "$previous_round"
      fi
      if [[ "$extended" == true ]]; then mv "$saved_claim" "$claim"; fi
      pc_journal_outcome "$repo" "$journal" refused "fixer round $round did not start"
    fi
    rm -f "$saved_claim"
  }
  trap finish_fix EXIT
  # Requeue resets the round counter. Retain the evidence from its previous use.
  if [[ -d "$repo/$dest" ]]; then
    previous_round="$(mktemp -d "$repo/$dest.previous.XXXXXX")" || return 1
    mv "$repo/$dest" "$previous_round/round" || return 1
  fi
  mkdir -p "$repo/state/fixers" "$repo/$dest" || return 1
  made_round=true
  if [[ -n "$brief" ]]; then
    brief_copy="$dest/brief.md"
    cp "$brief" "$repo/$brief_copy" || return 1
  fi
  if [[ -e "$repo/$result" ]]; then
    mv "$repo/$result" "$repo/$dest/stale-envelope.json" || return 1
    moved_envelope=true
  fi
  python3 "$script_dir/lib/reassessment.py" fix-evidence-before "$repo" "$stage" "$envelope" \
    >"$repo/$dest/evidence-before.json" || return 1
  python3 "$claim_helper" extend-fixer "$repo" "$stage" "$seconds" || return 3
  extended=true
  started_at="$(date -u +%FT%TZ)"
  pid="$(AUTOMETTA_FIX_ROUND="$round" AUTOMETTA_FIX_BASE="$base" AUTOMETTA_FIX_START="$preserved" \
    AUTOMETTA_FIX_VERDICT="$verdict" AUTOMETTA_FIX_BRIEF="$brief_copy" AUTOMETTA_RESERVE_GATED=1 \
    AUTOMETTA_DEFER_REPAIR_EXIT_WAKE=1 \
    "$script_dir/spawn-worker.sh" --role fixer "$card" "$repo" "$work")" || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |=
    (.fixer_pid = $pid | .fixer_identity = $identity | .fixer_started_at = $started | .fixer_round = $round)' \
    --arg id "$stage" --argjson pid "$pid" --arg identity "$identity" --arg started "$started_at" --argjson round "$round" || return 1
  pc_watch_repair_exit "$repo" "$pid" "$stage" fixer
  trap 'rm -f "$saved_claim"' EXIT
  pc_journal_outcome "$repo" "$journal" acted "started fixer round $round, pid $pid"
  printf '%s\n' "$pid" "$repo/state/logs/$stage-fixer.log" "$repo/$result"
)

# Read the recovery plan on stdin. Only a tree repair needs a Recovery log.
pc_record_fixed_round() {
  local scratch="$1" dest="$2" candidate="$3" started="$4" wip_ref="$5"
  shift 5
  local repo="$1" stage="$2" card="$3" envelope="$4" decision="$1/$dest/decision.json"
  local evidence="$scratch/evidence.md" appendix round
  if [[ -z "$candidate" ]]; then
    python3 "$script_dir/lib/reassessment.py" fix-evidence-index "$repo" "$stage" "$envelope" \
      "$repo/$dest/evidence-before.json" >"$evidence" || return 3
    [[ -s "$evidence" ]] || { echo "fixer returned fixed with no change"; return 3; }
    printf '\n' >>"$evidence" || return 1
  fi
  jq -r '.criteria[] | "## Criterion " + .criterion, "", "Red", .red.command, .red.observed,
    "", "Defect class", .defect_class, "", "Sweep", (.swept[] | .member, .command, .observed),
    (.sweep_note // empty), "", "Green", .green.command, .green.observed, ""' "$scratch/envelope" >>"$evidence" || return 1
  jq --arg c "$candidate" --arg e "$dest/evidence.md" --slurpfile fix "$scratch/envelope" '
    . + {evidence:$e, diagnosis: ([$fix[0].criteria[].defect_class] | unique | join(", ") | gsub("[[:space:]]+"; " "))}
    | if $c == "" then . + {route:"evidence", candidate:.episode.preserved}
      else . + {route:"repair", candidate:$c, fixer_round:$fix[0].round} end' \
    >"$scratch/decision.json" || return 1
  mv -f "$evidence" "$scratch/decision.json" "$repo/$dest/" || return 1
  if [[ -z "$candidate" ]]; then
    python3 "$script_dir/lib/reassessment.py" check "$@" "$decision" >/dev/null || return 3
    return 0
  fi
  round="$(jq -er .fixer_round "$decision")" || return 1
  appendix="$(jq -r --arg started "$started" --arg ref "$wip_ref" '
    "## Recovery log\n\n- Fixer round \(.fixer_round), dispatched \($started) on base \(.episode.dispatch_base). " +
    "Fixed from \(.episode.preserved) (\($ref)) in \(.candidate). \(.diagnosis). Evidence in \(.evidence)."' "$decision")" || return 1
  cp -p "$card" "$scratch/card.before" || return 1
  if pc_card_append_text "$card" "$appendix" &&
     python3 "$script_dir/lib/reassessment.py" check "$@" "$decision" >/dev/null &&
     pc_card_commit "$repo" "$card" "$stage: record fixer round $round" tracked; then
    return 0
  fi
  cp -p "$scratch/card.before" "$card" || return 1
  return 3
}

pc_record_fixer_collection() {
  local code="$1" repo="$2" stage="$3" round="$4" started="$5" identity="$6"
  local status="$7" result="$8" candidate="$9" accepted=false payload
  local reason="${10}" envelope="${11}"
  case "$status" in dispute|blocked|missing) candidate="" ;; esac
  case "$status" in fixed|dispute|blocked) ;; *) status=none ;; esac
  [[ "$code" != 0 ]] || accepted=true
  payload="$(jq -nc --argjson round "$round" --arg fixer "$identity" --arg started "$started" \
    --arg outcome "$status" --arg result "$result" --arg candidate "$candidate" --argjson accepted "$accepted" \
    --arg reason "$reason" --arg envelope "$envelope" '
    {event:"fixer_round", key:"fixer_round:\($round):\($started)", round:$round, fixer:$fixer,
     started_at:$started, outcome:$outcome, result:$result, accepted:$accepted,
     candidate:(if $candidate == "" then null else $candidate end),
     reason:($reason | select(length > 0) // null), envelope:($envelope | select(length > 0) // null)}')" &&
    python3 -B "$script_dir/lib/attempt_ledger.py" append "$repo" "$stage" "$payload"
}

pc_fix_collect_locked() (
  local repo="$1" stage="$2" timed_out="${3:-false}" yaml="$1/state/state.yaml"
  validate_stage_id "$stage" || return 2
  python3 "$script_dir/lib/repair_activity.py" require-owner "$repo" "$stage" || return 3

  local row pid round started identity work card cap envelope
  row="$(state_json "$yaml" | jq -ce --arg id "$stage" '.stages[] | select(.id == $id and .status == "verifier_failed")')" || return 3
  pid="$(jq -er '.fixer_pid // empty' <<<"$row")" || { log "no fixer awaiting collection"; return 3; }
  if kill -0 "$pid" 2>/dev/null; then log "fixer $pid is still running"; return 3; fi
  round="$(jq -er .fixer_round <<<"$row")" || return 3
  started="$(jq -er .fixer_started_at <<<"$row")" || return 3
  identity="$(jq -er .fixer_identity <<<"$row")" || return 3
  work="$(worktree_path_for_stage "$repo" "$stage")"
  card="$(stage_card_for_id "$repo" "$stage")" || return 3
  cap="$(verifier_attempt_cap_for_stage "$yaml" "$stage")" || return 3
  envelope="$(worker_envelope_path "$repo" "$stage")" || return 3
  local -a inputs=( "$repo" "$stage" "$card" "$envelope" "$cap" )
  local helper="$script_dir/lib/reassessment.py" plan preserved dest scratch
  plan="$(python3 "$helper" plan "${inputs[@]}")" || return 3
  preserved="$(jq -er .episode.preserved <<<"$plan")" || return 3
  dest="state/uat/$stage/fix/$round"
  local dir
  for dir in "$repo/state/uat" "$repo/state/uat/$stage" "$repo/state/uat/$stage/fix" "$repo/$dest"; do
    [[ ! -L "$dir" ]] || { log "unsafe round directory $dir"; return 3; }
  done
  mkdir -p "$repo/$dest" || return 1
  scratch="$(mktemp -d "$repo/$dest/.collect.XXXXXX")" || return 1
  trap 'rm -rf "$scratch"' EXIT

  local start_epoch status result journal log_path wall tokens
  local fix_envelope="$repo/state/fixers/$stage.json" claimed="" reason="" rejected=""
  start_epoch="$(stage_started_epoch "$started")" || return 3
  if [[ "$timed_out" == true ]]; then
    printf '%s\n' '{"status":"missing","reason":"fixer wall-clock expired"}' >"$scratch/envelope" || return 1
  else
    python3 "$helper" fix-envelope "$fix_envelope" "$round" "$start_epoch" \
      <<<"$plan" >"$scratch/envelope" || return 1
  fi
  status="$(jq -er .status "$scratch/envelope")" || return 1
  if [[ -f "$fix_envelope" ]]; then
    claimed="$(jq -rs 'if length == 1 then .[0] | objects | .status | select(IN("fixed","dispute","blocked")) else empty end' \
      "$fix_envelope" 2>/dev/null || true)"
  fi
  if [[ "$status" == refused || "$status" == missing ]]; then
    reason="$(jq -r .reason "$scratch/envelope")" || return 1
    if [[ -f "$fix_envelope" && ! -L "$fix_envelope" ]]; then
      cp "$fix_envelope" "$scratch/rejected-envelope.json" &&
        mv -f "$scratch/rejected-envelope.json" "$repo/$dest/rejected-envelope.json" || return 1
      rejected="$dest/rejected-envelope.json"
    fi
  fi
  case "$status" in
    fixed) result=pass ;;
    dispute) result=partial ;;
    blocked) result=fail ;;
    *) result=stalled ;;
  esac
  journal="$(pc_journal_decision "$repo" fix-collect "$stage" "collect fixer round $round" "$preserved" "account spend and inspect candidate")" || return 1
  log_path="$repo/state/logs/$stage-fixer.log"
  if [[ -f "$log_path" ]]; then
    cp "$log_path" "$scratch/fixer.log" && mv -f "$scratch/fixer.log" "$repo/$dest/fixer.log" || return 1
  fi
  wall=$(( $(date -u +%s) - start_epoch ))
  local family
  family="$(costlog_family_for_identity "$identity")"
  budget_account_tokens_from_dispatch "$repo" "$log_path" fixer "$work" "$start_epoch" "$family" || return 1
  costlog_append "$repo" "$stage" fixer "$identity" "$log_path" "$wall" "$result" "$work" "$start_epoch" || return 1
  local candidate="" collection_code=""
  trap 'rc=$?; pc_record_fixer_collection "${collection_code:-$rc}" "$repo" "$stage" "$round" "$started" "$identity" "$status" "$result" "$candidate" "$reason" "$rejected" ||
    log "attempt ledger: could not record fixer round $round for $stage" || true
    rm -rf "$scratch"; exit "$rc"' EXIT
  tokens="$(tail -n 1 "$repo/state/cost-log.jsonl" | jq -r '.total_tokens // 0')" || return 1
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fixer_tokens = $tokens' \
    --arg id "$stage" --argjson tokens "$tokens" || return 1

  local outcome=refused code=3 note reference=refused collected=refused
  local hooks common expected
  hooks="$(operator_hooks_path "$repo")" || return 1
  local config_index="${GIT_CONFIG_COUNT:-0}"
  local -x GIT_CONFIG_COUNT=$((config_index + 1))
  local -x "GIT_CONFIG_KEY_${config_index}=core.hooksPath"
  local -x "GIT_CONFIG_VALUE_${config_index}=$hooks"
  expected="$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)" || return 3
  common="$(git -C "$work" rev-parse --path-format=absolute --git-common-dir)" ||
    [[ "$status" == missing ]] || return 3
  if [[ ! "$common" -ef "$expected" || -L "$work" || ! "$(git -C "$work" rev-parse --show-toplevel)" -ef "$work" ||
        "$(git -C "$work" symbolic-ref -q --short HEAD)" != "$(run_branch_for_stage "$stage")" ||
        "$(git -C "$work" rev-parse HEAD)" != "$preserved" ]] || ! assert_run_worktree_state_link "$repo" "$stage"; then
    note="run worktree differs from the fixer's preserved checkout"
  else
    local rc=0
    commit_stage_work "$repo" "$stage" "$work" "$card" "$identity" "$stage: fixer round $round" fixer || rc=$?
    case "$rc" in
      0) candidate="$(git -C "$work" rev-parse HEAD)" || return 1 ;;
      3) ;; # No staged change.
      *) pc_journal_outcome "$repo" "$journal" failed "could not preserve fixer changes"; return 1 ;;
    esac
    case "$status" in
      fixed)
        local wip_ref
        wip_ref="$(jq -r .wip_branch <<<"$row")"
        if note="$(pc_record_fixed_round "$scratch" "$dest" "$candidate" "$started" "$wip_ref" \
            "${inputs[@]}" <<<"$plan" 2>&1)"; then
          candidate="${candidate:-$preserved}"
          reference=""
          outcome=acted
          collected=fixed
          code=0
          printf -v note 'autometta phat-controller reassess %q %q %q' "$repo" "$stage" "$repo/$dest/decision.json"
        fi ;;
      refused) note="$reason" ;;
      dispute|blocked)
        outcome=held; reference=held; collected="$status"
        note="$(jq -r '.blocked_reason // (.disputes[] | "Criterion " + .criterion + ": " + .claim + " (" + .evidence + ")")' "$scratch/envelope")" ;;
      missing) reference=held ;;
    esac
    if [[ -n "$reference" && -n "$candidate" ]]; then
      local pin="refs/autometta/fixes/$stage/$reference-$round"
      git -C "$repo" update-ref "$pin" "$candidate" "" || return 1
      git -C "$work" reset --hard "$preserved" >/dev/null || return 1
      if [[ "$outcome" == held && "${pc_tick_repair:-false}" != true ]]; then
        note+=$'\n'"Partial work preserved at $pin"
      fi
    fi
  fi
  if [[ "$status" == missing ]]; then
    outcome=failed; code=1; collected=none
    note="no valid fixer envelope ($reason); inspect $log_path"
  elif [[ "$status" == refused ]]; then
    note="$reason"
  elif [[ "$collected" == refused ]]; then
    reason="$(printf '%s' "$note" | redact_stage_paths "$repo" "$stage" |
      jq -Rrs 'gsub("\\s+"; " ") | gsub("^ | $"; "") | .[:240]')" || return 1
    reason="${reason:-fixer candidate was refused}"
    note="$reason"
  fi
  if [[ "${pc_tick_repair:-false}" == true ]]; then
    [[ "$timed_out" != true ]] || collected=none
    state_apply_json "$yaml" '(.stages[] | select(.id == $id)) |= (
      .fixer_pid = null
      | .fix_loop.collection = {outcome:$outcome, candidate:($candidate | select(length > 0) // null),
          timed_out:(.fix_loop.fixer_timed_out // false), reason:($reason | select(length > 0) // null),
          envelope:($envelope | select(length > 0) // null)}
      | del(.fix_loop.fixer_timed_out))' \
      --arg id "$stage" --arg outcome "$collected" --arg candidate "$candidate" \
      --arg reason "$reason" --arg envelope "$rejected" || return 1
    collection_code="$code"
    python3 "$script_dir/lib/lifecycle_events.py" fixer-collected "$repo" "$stage" "$round" "$started" "$claimed" "$collected" "$reason" "$repo/$dest" || true
    return 0
  fi
  state_apply_json "$yaml" '(.stages[] | select(.id == $id)).fixer_pid = null' --arg id "$stage" || return 1
  python3 "$script_dir/lib/lifecycle_events.py" fixer-collected "$repo" "$stage" "$round" "$started" "$claimed" "$collected" "$reason" "$repo/$dest" || true
  pc_journal_outcome "$repo" "$journal" "$outcome" "$note" || return 1
  printf '%s\n' "$note"
  return "$code"
)

pc_reassessment() (
  local mode="$1" repo="$2" rc=0
  if [[ "$mode" == recovery-plan ]]; then
    pc_reassessment_locked "$@"
    return
  fi
  acquire_repo_lock "$repo" || { log "repo locked; retry after the tick"; return 3; }
  trap 'release_repo_lock "$repo"' EXIT
  pc_reassessment_locked "$@"
  rc=$?
  if (( rc == 0 )); then
    trap - EXIT
    if release_repo_lock "$repo"; then
      request_fleet_tick "$repo" || true
    fi
  fi
  return "$rc"
)

pc_reassessment_gate() (
  local work="$1" card="$2" decision="$3" base
  base="$(jq -er '.episode.dispatch_base' "$decision")" || return 3
  cd "$work" || return 3
  "$script_dir/check-contract-test-gate.sh" --verify-card "$card" --base "$base" >&2
)

pc_waiting_tree_check() (
  local repo="$1" stage="$2" card="$3" decision="$4" original="$5" candidate="$6"
  local work branch tip scratch
  work="$(worktree_path_for_stage "$repo" "$stage")"
  branch="$(run_branch_for_stage "$stage")"
  if [[ -e "$work" || -L "$work" ]]; then
    if reassessment_tree_matches "$repo" "$stage" "$candidate"; then
      pc_reassessment_gate "$work" "$card" "$decision"
      return
    fi
    reassessment_tree_matches "$repo" "$stage" "$original" || { log "run worktree has diverged"; return 3; }
  elif git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; then
    tip="$(git -C "$repo" rev-parse "refs/heads/$branch")" || return 3
    [[ "$tip" == "$candidate" || "$tip" == "$original" ]] || { log "run branch has diverged"; return 3; }
  fi
  # Check the candidate without restoring or advancing a waiting stage's checkout.
  scratch="$(mktemp -d)" || return 3
  trap 'rm -rf "$scratch"' EXIT
  git clone --quiet --shared --no-checkout "$repo" "$scratch" &&
    git -C "$scratch" checkout --quiet --detach "$candidate" &&
    pc_reassessment_gate "$scratch" "$card" "$decision"
)

pc_reassessment_locked() (
  local mode="$1" repo="$2" stage="$3" decision="${4:-}" option="${5:-}"
  local yaml="$repo/state/state.yaml" work card envelope cap record candidate original head branch report journal
  validate_stage_id "$stage" || { log "invalid stage id"; return 2; }
  if [[ "$mode" == reassess ]]; then
    stacked_refuse_snapshot "$yaml" "$stage" reassess || return 3
  fi
  card="$(stage_card_for_id "$repo" "$stage")"
  [[ -f "$card" ]] || { log "missing stage card"; return 3; }
  envelope="$(worker_envelope_path "$repo" "$stage")"
  cap="$(verifier_attempt_cap_for_stage "$yaml" "$stage")" || return 3
  local -a inputs=( "$repo" "$stage" "$card" "$envelope" "$cap" )
  local helper="$script_dir/lib/reassessment.py"
  if [[ "$mode" == recovery-plan ]]; then
    python3 "$helper" plan "${inputs[@]}"
    return
  fi
  local activity="$script_dir/lib/repair_activity.py" check=check snapshot
  local pending="$repo/state/pending-reassessment.json"
  snapshot="$(mktemp)" || return 1
  trap 'rm -f "$snapshot"' EXIT
  if [[ "$option" == pending ]]; then
    python3 "$activity" read-pending "$repo" "$stage" "$card" "$envelope" "$pending" >"$snapshot" || return 3
  else
    if [[ "$option" != --when-idle ]]; then
      python3 "$activity" check-owner "$repo" "$stage" || return 3
    fi
    if ! cp "$decision" "$snapshot"; then
      [[ "$option" == --when-idle ]] && return 3
      return 1
    fi
    if [[ "$option" == --when-idle ]]; then
      check=when-idle
      python3 "$activity" check-wait "$repo" "$stage" "$card" "$envelope" "$snapshot" || return 3
    fi
  fi
  decision="$snapshot"
  record="$(python3 "$helper" "$check" "${inputs[@]}" "$decision")" || return 3
  candidate="$(jq -er '.candidate' <<<"$record")"
  original="$(jq -er '.episode.preserved' "$decision")"
  if [[ "$check" == when-idle ]] && jq -e '.waiting' <<<"$record" >/dev/null; then
    pc_waiting_tree_check "$repo" "$stage" "$card" "$decision" "$original" "$candidate" || return 3
    python3 "$activity" wait "$repo" "$stage" "$card" "$envelope" "$decision" || return 3
    log "reassessment for $stage waiting until the repo is idle"
    return 0
  fi
  if budget_pause_active "$repo" || ! budget_check_caps "$repo"; then
    log "reassessment held by repo budget or pause"
    [[ "${pc_tick_repair:-false}" != true ]] || return 75
    return 3
  fi
  work="$(worktree_path_for_stage "$repo" "$stage")"
  branch="$(run_branch_for_stage "$stage")"
  journal="$(pc_journal_decision "$repo" reassess "$stage" "$(jq -r '.diagnosis' "$decision")" \
    "$original -> $candidate" "next tick dispatches the independent verifier")"
  trap 'rc=$?; if (( rc != 0 )); then pc_journal_outcome "$repo" "$journal" refused "reassessment did not arm"; fi; rm -f "$snapshot"' EXIT
  if [[ ! -e "$work" && ! -L "$work" ]]; then
    local restore_tip="$candidate"
    if git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; then
      restore_tip="$(git -C "$repo" rev-parse "refs/heads/$branch")"
      [[ "$restore_tip" == "$candidate" || "$restore_tip" == "$original" ]] || return 3
    fi
    ensure_run_worktree "$repo" "$stage" "$restore_tip" "$card" restore >/dev/null || return 3
  fi
  reassessment_tree_matches "$repo" "$stage" "$original" ||
    reassessment_tree_matches "$repo" "$stage" "$candidate" || { log "run worktree has diverged"; return 3; }
  head="$(git -C "$work" rev-parse HEAD)"
  if [[ "$head" != "$candidate" ]]; then
    git -C "$work" merge --ff-only "$candidate" >/dev/null || return 3
  fi
  reassessment_tree_matches "$repo" "$stage" "$candidate" || return 3
  pc_reassessment_gate "$work" "$card" "$decision" || return 3
  if [[ "$option" == pending ]]; then
    python3 "$activity" read-pending "$repo" "$stage" "$card" "$envelope" "$pending" >/dev/null || return 3
  fi
  record="$(python3 "$helper" archive "${inputs[@]}" "$decision")" || return 3
  local archive pin
  archive="$(jq -r '.archive' <<<"$record")"
  pin="refs/autometta/reassessments/$stage/${archive##*/}"
  if ! git -C "$repo" update-ref "$pin" "$candidate" "" 2>/dev/null; then
    [[ "$(git -C "$repo" rev-parse --verify "$pin")" == "$candidate" ]] || return 3
  fi
  local panel_dir="$repo/state/verifiers/$stage.panel"
  report="$repo/state/verifiers/$stage.json"
  if [[ -f "$report" ]]; then
    cmp -s "$report" "$repo/$archive/verifier.json" || return 3
    if [[ -d "$panel_dir" ]]; then
      [[ ! -e "$repo/$archive/panel" ]] || return 3
      mv "$panel_dir" "$repo/$archive/panel" || return 1
    fi
    rm "$report" || return 1
  fi
  state_apply_json "$yaml" '
    (.stages[] | select(.id == $id)) |= (.status = "in_progress" | .stall_marker = null
      | .worker_pid = null | .verifier_pid = null | .verifier_started_at = null
      | .verifier_completed_at = null | .verifier_completed_receipt = null | .verifier_artefact = null
      | del(.integration, .fix_loop.collection) | .reassessment = $record) | .current_stage = $id' \
    --arg id "$stage" --argjson record "$record" || return 1
  python3 -B "$script_dir/lib/attempt_ledger.py" reassessed "$repo" "$stage" "$decision" "${AUTOMETTA_ACTOR:-unknown}" ||
    log "attempt ledger: could not record reassessment for $stage" || true
  rm -f "$repo/state/repair-claims/$stage.json" || log "reassessment armed; obsolete claim file could not be removed"
  if [[ -f "$pending" ]] && jq -e --arg id "$stage" '.stage == $id' "$pending" >/dev/null; then
    rm -f "$pending" || log "reassessment armed; obsolete request could not be removed"
  fi
  pc_journal_outcome "$repo" "$journal" acted "queued verifier reassessment at $candidate; $archive"
  log "reassessment armed at $candidate; the next eligible tick dispatches the verifier"
  return 0
)

# --- Verb: resume-to-verifier ------------------------------------------------
#
# The 2026-09-03 shape: a passing (or partial) worker envelope that no
# verifier ever consumed, because current_stage had gone null by hand while
# stall_marker stayed set. tick.sh dispatches a verifier for whatever stage
# current_stage names, provided its envelope reads pass/partial and no
# worker or verifier pid is alive for it -- this verb puts exactly that
# shape back, and refuses everything it cannot prove. It never repairs a
# missing worktree; that is requeue's job, not this one's.

pc_arm_verifier() {
  local state_yaml="$1" stage_id="$2" route_fault="${3:-false}"
  state_apply_json "$state_yaml" \
    '(.stages[] | select(.id == $id)) |=
       (.status = "in_progress" | .stall_marker = null | .worker_pid = null
        | .verifier_pid = null | .verifier_started_at = null | .verifier_completed_at = null
        | .verifier_completed_receipt = null | .verifier_artefact = null
        | if $route_fault then .verifier_route_fault.resume_armed = true else . end)
     | .current_stage = $id' \
    --arg id "$stage_id" --argjson route_fault "$route_fault"
}

pc_resume_verifier_fault_locked() {
  local repo="$1" stage="$2" halted_at="$3" yaml="$1/state/state.yaml"
  local snapshot row fault card candidate pid decision_id subscriber registered_repo manifest=""
  budget_matches_verifier_fault "$repo" "$halted_at" || {
    log "resume-to-verifier: matching configuration halt is absent or another hold is active"
    return 3
  }
  snapshot="$(state_json "$yaml")" || return 3
  row="$(jq -ec --arg id "$stage" '
    .current_stage as $current
    | select(all(.stages[]; .id == $id or (.status != "in_progress" and .fix_loop.state != "open")))
    | [.stages[] | select(.id == $id)] | select(length == 1) | .[0]
    | select(.reassessment == null and .fix_loop.state != "open")
    | select((($current // "") == "" and .status == "stalled"
               and .stall_marker == "dispatch_configuration_fault:verifier")
          or ($current == $id and .status == "in_progress" and .verifier_route_fault.resume_armed == true))' <<<"$snapshot")" || {
    log "resume-to-verifier: stage is no longer at that verifier refusal or another stage is active"
    return 3
  }
  fault="$(jq -ec --arg at "$halted_at" '
    . as $row | .verifier_route_fault
    | select(.role == "verifier" and .halted_at == $at and .candidate != null
       and (.run_id | type == "string" and length > 0) and .run_id == $row.run_id
       and .started_at == $row.started_at and .verifier_attempts == $row.verifier_attempts
       and .candidate.verifier == $row.verifier)' <<<"$row")" || {
    log "resume-to-verifier: stage has no preserved worker for that fault episode"
    return 3
  }
  stacked_refuse_snapshot "$yaml" "$stage" resume-to-verifier || return 3
  if [[ -e "$repo/state/verifiers/$stage.json" || -L "$repo/state/verifiers/$stage.json" ]]; then
    log "resume-to-verifier: verifier artefact already exists"
    return 3
  fi
  while IFS= read -r pid; do
    if [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null; then
      log "resume-to-verifier: stage still has a live role"
      return 3
    fi
  done < <(jq -r '.worker_pid, .verifier_pid' <<<"$row")

  while IFS= read -r subscriber; do
    registered_repo="$(read_subscriber_field "$subscriber" repo_path)"
    [[ -n "$registered_repo" && "$registered_repo" -ef "$repo" ]] || continue
    [[ "$(read_subscriber_field "$subscriber" enabled)" == true ]] || continue
    manifest="$(read_subscriber_field "$subscriber" manifest_path)"
    break
  done < <(sort_subscribers)
  card="$(stage_card_for_id "$repo" "$stage" "$manifest")" || return 3
  if ! candidate="$(verifier_route_candidate "$repo" "$stage" "$card" 2>/dev/null)" ||
     ! jq -e --argjson candidate "$candidate" '.candidate == $candidate' <<<"$fault" >/dev/null; then
    log "resume-to-verifier: preserved envelope, candidate or verifier changed"
    return 3
  fi
  if ! "$script_dir/spawn-verifier.sh" --check-route "$card" "$repo" >/dev/null 2>&1; then
    log "resume-to-verifier: effective verifier route still fails local preflight"
    return 3
  fi

  decision_id="$(pc_journal_decision "$repo" resume-to-verifier "$stage" \
    "matching verifier configuration halt and preserved passing worker" \
    "halted_at=$halted_at" "arm the original verifier and clear only the matching halt")" || return 1
  # Arm while the latch still blocks the tick. If the clear fails, retrying
  # this episode can finish it without returning an attempt or replaying work.
  if ! jq -e '.resume_armed == true' <<<"$fault" >/dev/null &&
     ! pc_arm_verifier "$yaml" "$stage" true; then
    pc_journal_outcome "$repo" "$decision_id" failed "could not arm the verifier"
    return 1
  fi
  if ! budget_clear_verifier_fault "$repo" "$halted_at"; then
    pc_journal_outcome "$repo" "$decision_id" failed "verifier armed; matching halt could not be cleared"
    log "resume-to-verifier: matching halt clear failed; retry the same episode"
    return 1
  fi
  pc_journal_outcome "$repo" "$decision_id" acted "cleared matching halt and resumed to verifier dispatch" || true
  log "resume-to-verifier: $stage resumed; the next tick checks the original verifier" || true
}

pc_resume_verifier_fault() (
  local repo="$1" stage="$2" halted_at="$3"
  validate_stage_id "$stage" || return 2
  acquire_repo_lock "$repo" || { log "resume-to-verifier: repo locked"; return 3; }
  trap 'release_repo_lock "$repo"' EXIT
  pc_resume_verifier_fault_locked "$repo" "$stage" "$halted_at" || return "$?"
  release_repo_lock "$repo" || return 1
  trap - EXIT
  request_fleet_tick "$repo" || true
)

pc_resume_to_verifier() {
  local repo_root="$1" stage_id="$2" accept_partial="${3:-false}"
  local state_yaml="$repo_root/state/state.yaml"
  [[ -f "$state_yaml" ]] || { log "resume-to-verifier: ${repo_root} has no state.yaml"; return 1; }

  local stage_json
  stage_json="$(state_json "$state_yaml" | jq -c --arg id "$stage_id" '[.stages[] | select(.id == $id)][0] // empty' 2>/dev/null || true)"
  if [[ -z "$stage_json" || "$stage_json" == "null" ]]; then
    log "resume-to-verifier: ${repo_root} ${stage_id} not found in state.yaml"
    return 3
  fi
  stacked_refuse_snapshot "$state_yaml" "$stage_id" resume-to-verifier || return 3

  local envelope_path env_status
  envelope_path="$(worker_envelope_path "$repo_root" "$stage_id")"
  if [[ ! -f "$envelope_path" ]]; then
    log "resume-to-verifier: ${repo_root} ${stage_id} has no worker envelope at ${envelope_path}"
    return 3
  fi
  env_status="$(jq -r '.status // empty' "$envelope_path" 2>/dev/null || true)"
  case "$env_status" in
    pass) ;;
    partial)
      if [[ "$accept_partial" != true ]]; then
        log "resume-to-verifier: ${repo_root} ${stage_id} envelope status=partial; pass --accept-partial to resume it"
        return 3
      fi
      ;;
    *)
      log "resume-to-verifier: ${repo_root} ${stage_id} envelope status=${env_status:-<missing>}, not pass or partial"
      return 3
      ;;
  esac

  local work_dir run_branch
  work_dir="$(worktree_path_for_stage "$repo_root" "$stage_id")"
  run_branch="autometta/${stage_id}"
  if [[ ! -d "$work_dir" ]]; then
    log "resume-to-verifier: ${repo_root} ${stage_id} has no run worktree at ${work_dir}; a missing worktree is a requeue, not a resume"
    return 3
  fi
  if ! git -C "$repo_root" rev-parse -q --verify "refs/heads/${run_branch}" >/dev/null 2>&1; then
    log "resume-to-verifier: ${repo_root} ${stage_id} run branch ${run_branch} does not exist; a missing branch is a requeue, not a resume"
    return 3
  fi

  local verifier_pid
  verifier_pid="$(printf '%s' "$stage_json" | jq -r '.verifier_pid // empty')"
  if [[ -n "$verifier_pid" ]] && kill -0 "$verifier_pid" 2>/dev/null; then
    log "resume-to-verifier: ${repo_root} ${stage_id} verifier pid ${verifier_pid} is still alive"
    return 3
  fi

  local current_stage
  current_stage="$(state_json "$state_yaml" | jq -r '.current_stage // empty')"
  if [[ -n "$current_stage" && "$current_stage" != "null" && "$current_stage" != "$stage_id" ]]; then
    log "resume-to-verifier: ${repo_root} current_stage is already ${current_stage}, not ${stage_id}"
    return 3
  fi

  if ! acquire_repo_lock "$repo_root"; then
    log "resume-to-verifier: ${repo_root} is locked by a live tick; left alone"
    return 1
  fi
  if ! stacked_refuse_snapshot "$state_yaml" "$stage_id" resume-to-verifier; then
    release_repo_lock "$repo_root"
    return 3
  fi

  if [[ -e "$repo_root/state/verifiers/$stage_id.json" ]] || ! state_json "$state_yaml" |
      jq -e --arg id "$stage_id" '.stages[] | select(.id == $id) |
        (.status == "stalled" or .status == "in_progress") and (.reassessment == null)' >/dev/null; then
    log "resume-to-verifier: inspect the recorded episode with recovery-plan"
    release_repo_lock "$repo_root"
    return 3
  fi
  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" resume-to-verifier "$stage_id" \
    "the envelope already reads ${env_status} and the run worktree stands, so the tick needs only its own fields restored" \
    "envelope=${envelope_path} status=${env_status} worktree=${work_dir}" \
    "status=in_progress current_stage=${stage_id} stall_marker=null worker_pid=null verifier fields cleared")"

  if ! pc_arm_verifier "$state_yaml" "$stage_id"; then
    pc_journal_outcome "$repo_root" "$decision_id" failed "state_apply_json refused the write"
    log "resume-to-verifier: ${repo_root} ${stage_id} state write failed"
    release_repo_lock "$repo_root"
    return 1
  fi

  pc_journal_outcome "$repo_root" "$decision_id" acted "resumed to verifier dispatch"
  log "resume-to-verifier: ${repo_root} ${stage_id} resumed; the next tick dispatches its verifier"
  release_repo_lock "$repo_root" || return 1
  request_fleet_tick "$repo_root" || true
  return 0
}

# --- Verb: stale-halt --------------------------------------------------------
#
# Uses the tick's own checks for reserve pauses, elapsed pauses and halts
# from a previous UTC window. Anything it cannot prove stale stands.

pc_stale_halt() {
  local repo_root="$1"
  local budget_path="$repo_root/state/budget.json"
  [[ -f "$budget_path" ]] || { log "stale-halt: ${repo_root} has no budget ledger"; return 1; }
  if ! acquire_repo_lock "$repo_root"; then
    log "stale-halt: ${repo_root} is locked by a live tick; left alone"
    return 1
  fi
  local acted=3
  local before_paused before_halted before_window
  before_paused="$(jq -r '.paused_until // empty' "$budget_path" 2>/dev/null || true)"
  before_halted="$(jq -r '.halted // false' "$budget_path" 2>/dev/null || echo false)"
  before_window="$(jq -r '.window_started_at // empty' "$budget_path" 2>/dev/null || true)"

  if [[ -z "$before_paused" && "$before_halted" != "true" ]]; then
    release_repo_lock "$repo_root"
    log "stale-halt: ${repo_root} is neither paused nor halted; nothing to clear"
    return 3
  fi

  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" stale-halt "" \
    "a pause or halt is standing; only a provably stale one may be cleared" \
    "paused_until=${before_paused:-none} halted=${before_halted} window_started_at=${before_window:-none}" \
    "clear only a pause or halt the tick's checks prove stale")"

  if [[ -n "$before_paused" ]]; then
    if quota_pause_clear_if_reset "$repo_root"; then
      pc_journal_outcome "$repo_root" "$decision_id" acted "named quota window outside reserve before epoch ${before_paused}"
      acted=0
    elif ! budget_pause_active "$repo_root" >/dev/null 2>&1; then
      if [[ -z "$(jq -r '.paused_until // empty' "$budget_path" 2>/dev/null || true)" ]]; then
        log "stale-halt: ${repo_root} stale pause cleared (was until epoch ${before_paused})"
        pc_journal_outcome "$repo_root" "$decision_id" acted "paused_until ${before_paused} had elapsed"
        acted=0
      fi
    fi
  fi

  if (( acted != 0 )) && [[ "$before_halted" == "true" && "$before_window" != "$(date -u +%F)" ]]; then
    budget_ensure_window "$repo_root"
    if [[ "$(jq -r '.halted // false' "$budget_path" 2>/dev/null || echo false)" == "false" ]]; then
      log "stale-halt: ${repo_root} previous-window halt (window_started_at ${before_window}) cleared at the window boundary"
      pc_journal_outcome "$repo_root" "$decision_id" acted "previous window ${before_window}"
      acted=0
    fi
  fi

  if (( acted != 0 )); then
    log "stale-halt: ${repo_root} pause or halt could not be proved stale; left standing"
    pc_journal_outcome "$repo_root" "$decision_id" none "not provably stale, left standing"
  fi
  release_repo_lock "$repo_root"
  return "$acted"
}

# --- Verb: smokes ------------------------------------------------------------

pc_run_offline_smokes() (
  local repo_root="$1" log_path="$2"
  unset GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
  local smoke scratch common config controller rc=0
  common="$(git -C "$repo_root" rev-parse --path-format=absolute --git-common-dir)" || return 1
  config="$common/config"
  scratch="$(mktemp -d)" || return 1
  trap 'rm -rf "$scratch"' EXIT
  for smoke in "$repo_root"/scripts/*-smoke.sh; do
    [[ -f "$smoke" ]] || continue
    # sdk-cache-smoke.sh makes a live Anthropic API call. It is a useful
    # release check, but it is explicitly not an offline smoke and must not
    # turn a deterministic verb into metered spend.
    [[ "$(basename "$smoke")" == "sdk-cache-smoke.sh" ]] && continue
    printf '\n-- %s --\n' "$smoke" >> "$log_path"
    cp "$config" "$scratch/config.before" || return 1
    controller="$(mktemp -d "$scratch/controller.XXXXXXXX")" || return 1
    if ! (
      cd "$repo_root" || exit 1
      export AUTOMETTA_HOME="$controller" PHAT_CONTROLLER_HOME="$controller"
      if [[ -x "./scripts/${smoke##*/}" ]]; then
        "./scripts/${smoke##*/}"
      else
        bash "./scripts/${smoke##*/}"
      fi
    ) >> "$log_path" 2>&1; then
      rc=1
    fi
    if ! cmp -s "$scratch/config.before" "$config"; then
      printf '%s changed caller Git config %s\n' "$smoke" "$config" >> "$log_path"
      return 1
    fi
  done
  return "$rc"
)

pc_smokes() {
  local repo_root="$1"
  mkdir -p "$pc_log_dir"
  local smoke_log="${2:-$pc_log_dir/phat-controller-smokes-$(date +%F).log}"
  : > "$smoke_log"
  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" smokes "" \
    "a change has landed and the repo's own offline checks are the cheapest evidence it holds" \
    "running every scripts/*-smoke.sh except the live sdk-cache-smoke.sh" \
    "a pass or fail recorded against ${smoke_log}")"
  if pc_run_offline_smokes "$repo_root" "$smoke_log"; then
    pc_journal_outcome "$repo_root" "$decision_id" acted "offline smokes passed"
    log "smokes: ${repo_root} offline smokes passed (${smoke_log})"
    return 0
  fi
  pc_journal_outcome "$repo_root" "$decision_id" failed "offline smokes failed, see ${smoke_log}"
  log "smokes: ${repo_root} offline smokes FAILED (${smoke_log})"
  return 1
}

# --- Verb: push --------------------------------------------------------------
#
# No new policy surface. git-push-check already encodes the fleet's rule, and
# its three verdicts read directly as a human-presence protocol:
#
#   PUSH  act; a private working branch, nothing downstream sees it
#   ASK   escalate, record, and carry on with other work
#   HOLD  stop, and report the reason
#
# ASK deliberately exits 0. The caller has other work to do and there is
# nobody awake to answer; blocking here would be the queue sitting still until
# morning, which is the failure this role exists to prevent.

pc_push() {
  local repo_root="$1" remote="$2" refspec="$3"
  local decision_id verdict
  decision_id="$(pc_journal_decision "$repo_root" push "" \
    "work is committed locally and an unpushed commit is not a backup" \
    "asking git-push-check ${remote} ${refspec}" \
    "act on PUSH, escalate and carry on on ASK, stop and report on HOLD")"

  if ! command -v git-push-check >/dev/null 2>&1; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "git-push-check is not on PATH; the controller adds no policy of its own, so it does not push"
    log "push: git-push-check not on PATH; not pushing"
    return 3
  fi
  verdict="$(cd "$repo_root" && git-push-check "$remote" "$refspec" 2>&1 | tail -n1 || true)"
  case "$verdict" in
    PUSH*)
      if ! acquire_repo_lock "$repo_root"; then
        pc_journal_outcome "$repo_root" "$decision_id" held "locked by a live tick; left alone, nothing pushed this pass"
        log "push: ${repo_root} is locked by a live tick; left alone"
        return 1
      fi
      if (cd "$repo_root" && git push "$remote" "$refspec" >/dev/null 2>&1); then
        pc_journal_outcome "$repo_root" "$decision_id" acted "pushed ${remote} ${refspec} on verdict PUSH"
        log "push: ${repo_root} pushed ${remote} ${refspec}"
        release_repo_lock "$repo_root"
        return 0
      fi
      pc_journal_outcome "$repo_root" "$decision_id" failed "verdict was PUSH but the push itself failed"
      log "push: ${repo_root} git-push-check said PUSH but the push failed"
      release_repo_lock "$repo_root"
      return 1
      ;;
    ASK*)
      pc_journal_outcome "$repo_root" "$decision_id" held "verdict ASK: escalated for a human, not pushed, carrying on"
      pc_escalate_nonblocking "$repo_root" "push ${remote} ${refspec} needs a human yes (git-push-check: ${verdict})"
      return 0
      ;;
    HOLD*)
      pc_journal_outcome "$repo_root" "$decision_id" held "verdict HOLD: ${verdict}"
      log "push: ${repo_root} HELD, git-push-check said ${verdict}"
      return 3
      ;;
    NOOP*)
      pc_journal_outcome "$repo_root" "$decision_id" none "verdict NOOP: nothing to send"
      log "push: ${repo_root} nothing to send (${verdict})"
      return 0
      ;;
    *)
      pc_journal_outcome "$repo_root" "$decision_id" refused "unrecognised verdict ${verdict}"
      log "push: ${repo_root} git-push-check verdict unrecognised (${verdict}); not pushing"
      return 3
      ;;
  esac
}

# --- Verb: merge-awaiting ----------------------------------------------------
#
# Merge an already-verified run branch into base without moving repo_root's
# HEAD. Fast-forward when possible. An awaiting record normally means base
# moved after dispatch, so the common path is a clean two-parent merge commit
# in the worktree that already has base checked out, or a commit-tree/update-
# ref transaction when base has no worktree. Prohibition 5 stands: a conflict
# is surfaced, never resolved.

pc_merge_clean() {
  local repo_root="$1" stage_id="$2" base_branch="$3" run_branch="$4" merge_tree="$5"
  local base_tip="$6" run_tip="$7" base_dir author_name author_email
  author_name="${PC_AGENT_IDENTITY% <*}"
  author_email="${PC_AGENT_IDENTITY##*<}"
  author_email="${author_email%>}"
  [[ -n "$base_tip" && -n "$run_tip" && -n "$merge_tree" ]] || return 1

  if git -C "$repo_root" merge-base --is-ancestor "$run_tip" "$base_tip"; then
    return 0
  fi
  if git -C "$repo_root" merge-base --is-ancestor "$base_tip" "$run_tip" 2>/dev/null; then
    [[ "$(finalize_run_worktree "$repo_root" "$stage_id" "$base_branch" "$run_tip")" == "merged" ]]
    return
  fi

  base_dir="$(worktree_dir_for_branch "$repo_root" "$base_branch")"
  if [[ -n "$base_dir" ]]; then
    if [[ -n "$(git -C "$base_dir" status --porcelain -- . ':(exclude)state' 2>/dev/null || true)" ]]; then
      log "merge-awaiting: ${repo_root} ${stage_id} base worktree ${base_dir} is dirty; surfaced, not touched"
      return 1
    fi
    (
      cd "$base_dir"
      GIT_AUTHOR_NAME="$author_name" GIT_AUTHOR_EMAIL="$author_email" \
        git merge --no-ff -m "Merge branch '${run_branch}' into ${base_branch}

$(pc_controller_trailers)" "$run_tip" >/dev/null 2>&1
    )
    return
  fi

  local merge_commit
  merge_commit="$(
    cd "$repo_root"
    GIT_AUTHOR_NAME="$author_name" \
    GIT_AUTHOR_EMAIL="$author_email" \
      git commit-tree "$merge_tree" -p "$base_tip" -p "$run_tip" \
        -m "${stage_id}: phat-controller integrates ${run_branch} into ${base_branch}" \
        -m "$(pc_controller_trailers)"
  )" || return 1
  [[ -n "$merge_commit" ]] || return 1
  git -C "$repo_root" update-ref "refs/heads/${base_branch}" "$merge_commit" "$base_tip"
}

# Read the stored bytes so mailmaps, message recoding and trailing newlines
# cannot hide a change to the author's identity, date, or role trailers.
pc_rebase_metadata_matches() {
  python3 - "$1" "$2" <<'PYTHON'
import subprocess
import sys

def metadata(commit):
    raw = subprocess.check_output(["git", "cat-file", "commit", commit])
    headers, message = raw.split(b"\n\n", 1)
    author, = (line for line in headers.split(b"\n") if line.startswith(b"author "))
    return author, message

sys.exit(metadata(sys.argv[1]) != metadata(sys.argv[2]))
PYTHON
}

# Legacy awaiting records kept only the verified pre-rebase head. Prove each
# replayed commit changed the same paths, modes and exact blob IDs, and that
# the replay started on the recorded base's history.
pc_legacy_rebase_matches() (
  cd "$1" || return 1
  local original="$2" replay="$3" dispatch="$4" base="$5" old_diff new_diff
  [[ "$dispatch" =~ ^[0-9a-f]{40}$ && "$original" != "$dispatch" ]] || return 1
  git merge-base --is-ancestor "$dispatch" "$original" || return 1
  while [[ "$original" != "$dispatch" ]]; do
    if git rev-parse --verify -q "$original^2" >/dev/null ||
       git rev-parse --verify -q "$replay^2" >/dev/null; then
      return 1
    fi
    old_diff="$(git diff-tree --no-ext-diff --no-renames --no-abbrev --ignore-submodules=none -r -z "$original^" "$original" | git hash-object --stdin)" || return 1
    new_diff="$(git diff-tree --no-ext-diff --no-renames --no-abbrev --ignore-submodules=none -r -z "$replay^" "$replay" | git hash-object --stdin)" || return 1
    [[ "$old_diff" == "$new_diff" ]] || return 1
    pc_rebase_metadata_matches "$original" "$replay" || return 1
    original="$(git rev-parse --verify "$original^")" || return 1
    replay="$(git rev-parse --verify "$replay^")" || return 1
  done
  [[ "$replay" != "$dispatch" ]] &&
    git merge-base --is-ancestor "$dispatch" "$replay" &&
    git merge-base --is-ancestor "$replay" "$base"
)

# The shared writer is best-effort. Landing requires the exact record to be
# readable from disk before advancing the base or reporting success.
pc_persist_integration() {
  local state_yaml="$1" stage_id="$2" record="$3"
  record_stage_integration "$state_yaml" "$stage_id" "$record" &&
    state_json "$state_yaml" | jq -e --arg id "$stage_id" --argjson record "$record" \
      'any(.stages[]; .id == $id and .integration == $record)' >/dev/null
}

pc_merge_awaiting_candidate() {
  local repo_root="$1" state_yaml="$2" stage_id="$3"

  if ! acquire_repo_lock "$repo_root"; then
    log "merge-awaiting: ${repo_root} is locked by a live tick; left alone"
    return 1
  fi

  local candidate status base_branch run_branch
  candidate="$(state_json "$state_yaml" | jq -c --arg id "$stage_id" 'first(.stages[] | select(.id == $id)) // {}')" || candidate='{}'
  if ! stacked_refuse_snapshot "$state_yaml" "$stage_id" merge-awaiting; then
    release_repo_lock "$repo_root"
    return 3
  fi
  status="$(jq -r '.status // "missing"' <<<"$candidate")"
  if [[ "$status" != "completed" ]] || ! jq -e '.integration.state == "awaiting"' <<<"$candidate" >/dev/null; then
    log "merge-awaiting: ${repo_root} ${stage_id} refused (status=${status}): requires a completed stage with awaiting integration"
    release_repo_lock "$repo_root"
    return 3
  fi
  base_branch="$(jq -r '.integration.base_branch // ""' <<<"$candidate")"
  run_branch="$(jq -r '.integration.run_branch // ""' <<<"$candidate")"
  if [[ -z "$base_branch" || -z "$run_branch" ]]; then
    log "merge-awaiting: ${repo_root} ${stage_id} has no integration record to act on"
    release_repo_lock "$repo_root"
    return 3
  fi

  # The order link is judged under the lock, against the run branch this call
  # is about to merge, and before any of the three ways pc_merge_clean can
  # advance the base. A held tail is not a failed remediation, so it does not
  # count towards the no-progress cap.
  if git -C "$repo_root" rev-parse -q --verify "refs/heads/${run_branch}" >/dev/null 2>&1; then
    local tail_hold_reason
    tail_hold_reason="$(pipeline_tail_landing_hold_reason "$repo_root" "$state_yaml" "$stage_id" \
      "$base_branch" "$run_branch" || true)"
    if [[ -n "$tail_hold_reason" ]]; then
      log "merge-awaiting: ${repo_root} ${stage_id} stays awaiting: ${tail_hold_reason}"
      release_repo_lock "$repo_root"
      return 3
    fi
  fi

  local cap decision
  cap="$(pc_mandate_get '.escalation.same_remediation_without_progress_cap' 2)"
  decision="$(pc_progress_check "$repo_root" "$stage_id" merge-awaiting "$cap")"
  if [[ "$decision" == "escalate" ]]; then
    pc_escalate_blocking "$repo_root" "${stage_id}: merge-awaiting attempted ${cap} times with no progress"
    release_repo_lock "$repo_root"
    return 3
  fi

  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" merge-awaiting "$stage_id" \
    "the stage is verified and only its integration is outstanding" \
    "integration.state=awaiting ${run_branch} -> ${base_branch}" \
    "a conflict-free merge into ${base_branch}, worktree torn down, record closed to merged")"

  local base_tip run_tip recorded_head vouched_tip
  if ! base_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${base_branch}" 2>/dev/null)"; then
    log "merge-awaiting: ${repo_root} ${stage_id} ${base_branch} or ${run_branch} no longer resolves; surfaced, not touched"
    pc_journal_outcome "$repo_root" "$decision_id" refused "a branch named by the integration record no longer resolves"
    release_repo_lock "$repo_root"
    return 3
  fi

  recorded_head="$(jq -r '.integration.head // empty' <<<"$candidate")"
  local recorded_rebase resolved_tip="" merged_record
  recorded_rebase="$(jq -r '.integration.rebased_tip // empty' <<<"$candidate")"
  vouched_tip="${recorded_rebase:-$recorded_head}"
  if [[ -n "$recorded_head" && "$vouched_tip" =~ ^[0-9a-f]{7,40}$ ]]; then
    resolved_tip="$(git -C "$repo_root" rev-parse "--disambiguate=${vouched_tip}")"
  fi
  merged_record="$(integration_record merged "$base_branch" "$run_branch" "$recorded_head" "" "${recorded_rebase:+true}" "$recorded_rebase")"
  if ! run_tip="$(git -C "$repo_root" rev-parse -q --verify "refs/heads/${run_branch}" 2>/dev/null)"; then
    if [[ "$resolved_tip" =~ ^[0-9a-f]{40}$ ]] \
       && git -C "$repo_root" merge-base --is-ancestor "$resolved_tip" "$base_tip" 2>/dev/null; then
      if ! pc_persist_integration "$state_yaml" "$stage_id" "$merged_record"; then
        pc_journal_outcome "$repo_root" "$decision_id" failed "could not persist merged integration record"
        release_repo_lock "$repo_root"
        return 1
      fi
      pc_progress_clear "$repo_root" "$stage_id" merge-awaiting
      pc_journal_outcome "$repo_root" "$decision_id" acted \
        "${run_branch} no longer resolves, but ${resolved_tip} is already contained in ${base_branch}; record closed"
      log "merge-awaiting: ${repo_root} ${stage_id} closed stale ${run_branch}; ${resolved_tip} is already in ${base_branch}"
      release_repo_lock "$repo_root"
      return 0
    fi
    log "merge-awaiting: ${repo_root} ${stage_id} ${base_branch} or ${run_branch} no longer resolves; surfaced, not touched"
    pc_journal_outcome "$repo_root" "$decision_id" refused "a branch named by the integration record no longer resolves"
    release_repo_lock "$repo_root"
    return 3
  fi

  if [[ "$resolved_tip" != "$run_tip" ]]; then
    if [[ -z "$recorded_rebase" && "$resolved_tip" =~ ^[0-9a-f]{40}$ ]] &&
       pc_legacy_rebase_matches "$repo_root" "$resolved_tip" "$run_tip" \
         "$(jq -r '.dispatch_base_tip // empty' <<<"$candidate")" "$base_tip"; then
      local awaiting_record
      awaiting_record="$(jq -c --arg tip "$run_tip" '.integration + {rebased:true, rebased_tip:$tip}' <<<"$candidate")"
      if ! pc_persist_integration "$state_yaml" "$stage_id" "$awaiting_record"; then
        pc_journal_outcome "$repo_root" "$decision_id" failed "could not persist proven rebased tip before landing"
        release_repo_lock "$repo_root"
        return 1
      fi
      merged_record="$(integration_record merged "$base_branch" "$run_branch" "$recorded_head" "" true "$run_tip")"
    else
      local reason="recorded head ${recorded_head:-missing}, vouched tip ${vouched_tip:-missing}, run tip ${run_tip}"
      log "merge-awaiting: ${repo_root} ${stage_id} refused: ${reason}"
      pc_journal_outcome "$repo_root" "$decision_id" refused "$reason"
      release_repo_lock "$repo_root"
      return 3
    fi
  fi

  local merge_rc=0 merge_tree=""
  merge_tree="$(git -C "$repo_root" merge-tree --write-tree "$base_tip" "$run_tip" 2>/dev/null)" || merge_rc=$?
  if (( merge_rc != 0 )); then
    log "merge-awaiting: ${repo_root} ${stage_id} ${run_branch} conflicts with ${base_branch}; surfaced, never resolved by the controller"
    pc_journal_outcome "$repo_root" "$decision_id" refused "conflict; prohibition 5 forbids resolving it"
    release_repo_lock "$repo_root"
    return 3
  fi

  if ! pc_merge_clean "$repo_root" "$stage_id" "$base_branch" "$run_branch" "$merge_tree" "$base_tip" "$run_tip"; then
    log "merge-awaiting: ${repo_root} ${stage_id} had a clean merge tree but base could not be advanced safely; surfaced"
    pc_journal_outcome "$repo_root" "$decision_id" failed "clean merge tree but base could not be advanced"
    release_repo_lock "$repo_root"
    return 1
  fi

  teardown_run_worktree "$repo_root" "$stage_id"
  if ! pc_persist_integration "$state_yaml" "$stage_id" "$merged_record"; then
    pc_journal_outcome "$repo_root" "$decision_id" failed "could not persist merged integration record"
    release_repo_lock "$repo_root"
    return 1
  fi
  pc_progress_clear "$repo_root" "$stage_id" merge-awaiting
  pc_journal_outcome "$repo_root" "$decision_id" acted "${run_branch} integrated into ${base_branch}"
  log "merge-awaiting: ${repo_root} ${stage_id} merged ${run_branch} into ${base_branch}"
  release_repo_lock "$repo_root"
  return 0
}

pc_merge_awaiting() {
  local repo_root="$1" requested_stage_id="${2:-}"
  local state_yaml="$repo_root/state/state.yaml"
  [[ -f "$state_yaml" ]] || { log "merge-awaiting: ${repo_root} has no state.yaml"; return 1; }
  pc_progress_gc "$repo_root" "$state_yaml"

  local -a candidates=()
  local stage_id
  if [[ -n "$requested_stage_id" ]]; then
    candidates=("$requested_stage_id")
  else
    while IFS= read -r stage_id; do
      [[ -n "$stage_id" ]] && candidates+=("$stage_id")
    done < <(state_json "$state_yaml" | jq -r '.stages[] | select(.integration.state == "awaiting") | .id // empty' 2>/dev/null || true)
    ((${#candidates[@]})) || { log "merge-awaiting: ${repo_root} has no awaiting integration"; return 3; }
  fi

  local candidate_rc=0 worst_rc=0 acted=false
  for stage_id in "${candidates[@]}"; do
    candidate_rc=0
    pc_merge_awaiting_candidate "$repo_root" "$state_yaml" "$stage_id" || candidate_rc=$?
    if (( candidate_rc == 0 )); then
      acted=true
    elif (( candidate_rc > worst_rc )); then
      worst_rc="$candidate_rc"
    fi
  done

  [[ "$acted" == "true" ]] && return 0
  return "$worst_rc"
}

# --- Verb: accept ------------------------------------------------------------

pc_accept_criteria() {
  local report="$1" stage="$2" waiver="$3" card="$4" declared='[]'
  if jq -e 'any(.criteria[]?; .verdict == "OPERATOR")' "$report" >/dev/null 2>&1; then
    declared="$(python3 -B "$script_dir/lib/reassessment.py" operator-criteria "$card")" || return 1
  fi
  jq -ce --arg stage "$stage" --arg waive "$waiver" --argjson declared "$declared" '
    def declared_operator: .verdict == "OPERATOR" and (.id as $id | any($declared[]; . == $id or tonumber == $id));
    select(.stage_id == $stage and .overall == "FAIL" and (.criteria | type) == "array")
    | select(all(.criteria[]; (.id | type | IN("string", "number"))
        and (.id | tostring | test("\\S")) and (.verdict | IN("PASS", "FAIL", "NOT JUDGED", "OPERATOR"))))
    | ([.criteria[] | select(.verdict != "PASS" and (declared_operator | not)) | .id | tostring] | unique) as $open
    | ($waive | split(",") | map(gsub("^\\s+|\\s+$"; ""))) as $named
    | select(($open | length) > 0 and ($open | sort) == ($named | sort))
    | $named' "$report"
}

pc_accept_card_entry() {
  python3 - "$@" <<'PY'
import pathlib, re, sys

card, accepted_at, criteria, candidate, note = sys.argv[1:]
path = pathlib.Path(card)
before = path.read_bytes()
newline = b"\r\n" if b"\r\n" in before else b"\n"
entry = f"- {accepted_at}: operator waived criteria {criteria} and accepted candidate `{candidate}`. Note: {note}"
entry = (newline + b"  ").join(line.encode() for line in entry.splitlines())
logs = list(re.finditer(rb"^## Recovery log[ \t]*\r?$", before, re.M))
if not logs:
    after = before + newline + b"## Recovery log" + newline + newline + entry + newline
else:
    following = re.search(rb"^#{1,2}[ \t]+", before[logs[-1].end():], re.M)
    end = logs[-1].end() + following.start() if following else len(before)
    after = before[:end] + newline + entry + newline + newline + before[end:]
path.write_bytes(after)
PY
}

pc_accept() (
  local repo="$1" stage="$2" waiver="$3" note="$4"
  local yaml="$repo/state/state.yaml" journal reason="acceptance refused" landed=false
  local scratch="" merge_started=false tip="" orig_head="" merge=""
  if ! acquire_repo_lock "$repo"; then
    echo "accept: repo locked; retry after the tick" >&2
    return 3
  fi
  if ! journal="$(pc_journal_decision "$repo" accept "$stage" "$note" "waived criteria: $waiver" \
      "merge the preserved FAIL candidate under operator waiver")"; then
    release_repo_lock "$repo"
    return 3
  fi
  finish_accept() {
    local rc=$?
    if [[ "$landed" == true ]]; then
      pc_journal_outcome "$repo" "$journal" acted "$reason" || rc=1
    else
      if [[ "$merge_started" == true ]]; then
        if git -C "$repo" rev-parse -q --verify MERGE_HEAD >/dev/null; then
          git -C "$repo" merge --abort >&2 || rc=1
        elif [[ "$(git -C "$repo" rev-parse HEAD)" != "$tip" ]]; then
          git -C "$repo" reset --merge "$tip" >&2 || rc=1
        fi
        if [[ -n "$orig_head" ]]; then
          git -C "$repo" update-ref ORIG_HEAD "$orig_head" || rc=1
        else
          git -C "$repo" update-ref -d ORIG_HEAD || rc=1
        fi
        if ! cmp -s "$scratch/state.yaml" "$yaml"; then
          cp -p "$scratch/state.yaml" "$yaml" || rc=1
        fi
        if [[ -f "$scratch/state.yaml.bak" ]]; then
          if ! cmp -s "$scratch/state.yaml.bak" "$yaml.bak"; then
            cp -p "$scratch/state.yaml.bak" "$yaml.bak" || rc=1
          fi
        else
          rm -f "$yaml.bak" || rc=1
        fi
      fi
      echo "accept: $reason" >&2
      pc_journal_outcome "$repo" "$journal" refused "$reason" || rc=1
    fi
    [[ -z "$scratch" ]] || rm -rf "$scratch"
    release_repo_lock "$repo" || rc=1
    if [[ "$landed" == true ]]; then
      request_fleet_tick "$repo" || rc=1
    fi
    exit "$rc"
  }
  trap finish_accept EXIT

  local row pid report_rel report digest ids candidate base branch work card rel hold order_branch
  row="$(fix_loop_row "$yaml" "$stage")" || { reason="stage absent from state"; return 3; }
  if [[ "$(jq -r .status <<<"$row")" != verifier_failed ]]; then
    reason="stage must be verifier_failed"; return 3
  fi
  if jq -e '.fix_loop.state == "open"' <<<"$row" >/dev/null; then
    reason="fix loop is open"; return 3
  fi
  while IFS= read -r pid; do
    if [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null; then
      reason="stage has a live role (pid $pid)"; return 3
    fi
  done < <(jq -r '.worker_pid, .verifier_pid, .fixer_pid, .referee_pid' <<<"$row")
  python3 -B "$script_dir/lib/repair_activity.py" check-owner "$repo" "$stage" || {
    reason="repair claim belongs to another chat"; return 3;
  }
  stacked_refuse_snapshot "$yaml" "$stage" accept || { reason="stage is on a stacked snapshot"; return 3; }

  report_rel="$(jq -r '.verifier_artefact // ("state/verifiers/" + .id + ".json")' <<<"$row")"
  report="$repo/$report_rel"
  [[ -f "$report" ]] || { reason="no FAIL report"; return 3; }
  if jq -e '.verifier_completed_receipt != null' <<<"$row" >/dev/null; then
    digest="$(shasum -a 256 <"$report" | awk '{print $1}')" || { reason="cannot read FAIL report"; return 3; }
    if ! jq -e --arg report "$report_rel" --arg digest "$digest" --arg reported "$(jq -r '.ran_at // empty' "$report")" '
      .verifier_completed_receipt as $receipt
      | $receipt.artefact == $report and $receipt.sha256 == $digest
        and $receipt.dispatch == ((.verifier_attempts // 0 | tostring) + ":" + (.verifier_started_at // ""))
        and ($receipt.reported_at // "") == $reported' <<<"$row" >/dev/null; then
      reason="FAIL report does not match the completion receipt"; return 3
    fi
  fi
  card="$(stage_card_for_id "$repo" "$stage")"
  [[ -f "$card" && ! -L "$card" && "$card" == "$repo/"* ]] || { reason="no tracked stage card"; return 3; }
  rel="${card#"$repo"/}"
  git -C "$repo" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1 || { reason="no tracked stage card"; return 3; }
  ids="$(pc_accept_criteria "$report" "$stage" "$waiver" "$card")" || {
    reason="waived ids must match exactly the FAIL and NOT JUDGED criteria in the bound FAIL report"; return 3;
  }
  waiver="$(jq -r 'join(",")' <<<"$ids")"

  candidate="$(jq -r '.wip_commit // empty' <<<"$row")"
  if [[ ! "$candidate" =~ ^[0-9a-f]{7,40}$ ]] ||
     ! candidate="$(git -C "$repo" rev-parse -q --verify "$candidate^{commit}")"; then
    reason="no preserved commit"; return 3
  fi
  base="$(jq -r '.base_branch // empty' <<<"$row")"
  if [[ -z "$base" || "$(git -C "$repo" symbolic-ref -q --short HEAD)" != "$base" ]] ||
     ! tip="$(git -C "$repo" rev-parse --verify "refs/heads/$base")"; then
    reason="checkout is not on the stage's base branch"; return 3
  fi
  local dirty
  if ! dirty="$(git -C "$repo" status --porcelain --untracked-files=all -- . ':(exclude)state')" || [[ -n "$dirty" ]]; then
    reason="base checkout is dirty"; return 3
  fi
  if git -C "$repo" rev-parse -q --verify MERGE_HEAD >/dev/null; then
    reason="base checkout already has a merge in progress"; return 3
  fi
  if git -C "$repo" merge-base --is-ancestor "$candidate" "$tip"; then
    reason="preserved commit is already in the base"; return 3
  fi

  branch="$(run_branch_for_stage "$stage")"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  if [[ -e "$work" || -L "$work" ]]; then
    reassessment_tree_matches "$repo" "$stage" "$candidate" || {
      reason="run worktree differs from the preserved commit or is dirty"; return 3;
    }
  fi
  local branch_tip
  branch_tip="$(git -C "$repo" rev-parse -q --verify "refs/heads/$branch" || true)"
  order_branch="$branch"
  if [[ "$branch_tip" != "$candidate" ]]; then
    order_branch="$(jq -r '.wip_branch // empty' <<<"$row")"
    if [[ "$(git -C "$repo" rev-parse -q --verify "refs/heads/$order_branch" || true)" != "$candidate" ]]; then
      order_branch="$(git -C "$repo" for-each-ref --points-at "$candidate" --count=1 \
        --format='%(refname:short)' "refs/heads/wip/$stage-attempt-*")"
    fi
  fi
  hold="$(pipeline_tail_landing_hold_reason "$repo" "$yaml" "$stage" "$base" "$order_branch" || true)"
  [[ -z "$hold" ]] || { reason="$hold"; return 3; }

  local merge_tree record accepted_at
  if ! merge_tree="$(git -C "$repo" merge-tree --write-tree "$tip" "$candidate" 2>/dev/null)"; then
    reason="merge conflict or unreadable merge tree"; return 3
  fi
  # Keep the primary card as written by the operator. Only the recovery entry
  # may differ from its pre-merge bytes.
  if [[ "$(git -C "$repo" rev-parse "$merge_tree:$rel" 2>/dev/null)" != "$(git -C "$repo" rev-parse "$tip:$rel")" ]]; then
    reason="candidate would change the primary card"; return 3
  fi
  accepted_at="$(date -u +%FT%TZ)"
  record="$(integration_record merged "$base" "$branch" "$candidate" "" | jq -c \
    --argjson ids "$ids" --arg note "$note" --arg at "$accepted_at" \
    '.operator_accepted = {waived_criteria:$ids,note:$note,accepted_at:$at}')" || { reason="cannot construct integration record"; return 3; }

  scratch="$(mktemp -d)" || { reason="cannot snapshot state"; return 3; }
  cp -p "$yaml" "$scratch/state.yaml" || { reason="cannot snapshot state"; return 3; }
  if [[ -f "$yaml.bak" ]]; then
    cp -p "$yaml.bak" "$scratch/state.yaml.bak" || { reason="cannot snapshot state backup"; return 3; }
  fi
  orig_head="$(git -C "$repo" rev-parse -q --verify ORIG_HEAD || true)"
  pc_use_operator_hooks "$repo" || { reason="cannot resolve operator hooks"; return 3; }
  merge_started=true
  if ! git -C "$repo" merge --no-ff --no-commit --no-overwrite-ignore "$candidate" >&2; then
    reason="could not stage the conflict-free merge"; return 3
  fi
  if ! pc_accept_card_entry "$card" "$accepted_at" "$waiver" "$candidate" "$note" ||
     ! git -C "$repo" add -- "$rel" ||
     ! git -C "$repo" commit --author="$PC_AGENT_IDENTITY" -m "$stage: operator accepts failed candidate" \
       -m "$(pc_controller_trailers)"$'\n'"Autometta-Operator-Waived: $waiver" >&2; then
    reason="could not commit the operator acceptance"; return 3
  fi
  merge="$(git -C "$repo" rev-parse HEAD)" || { reason="cannot resolve accepted merge"; return 3; }
  if [[ "$(git -C "$repo" show -s --format=%P "$merge")" != "$tip $candidate" ]] ||
     [[ "$(git -C "$repo" diff --name-only "$merge_tree" "$merge")" != "$rel" ]]; then
    reason="committed merge differs from the candidate and recovery entry"; return 3
  fi
  if ! state_apply_json "$yaml" '
    (.stages[] | select(.id == $id)) |= (.status = "completed" | .completed_at = $at
      | .commit = $merge | .integration = $record)
      | if .current_stage == $id then .current_stage = null else . end' \
      --arg id "$stage" --arg at "$accepted_at" --arg merge "$merge" --argjson record "$record"; then
    reason="could not persist operator acceptance"; return 3
  fi
  landed=true

  # A surviving branch may contain unpreserved work even when the expected
  # run worktree is absent. Leave it as an explicit cleanup failure.
  if [[ -z "$branch_tip" ]] || git -C "$repo" merge-base --is-ancestor "$branch_tip" "$merge"; then
    teardown_run_worktree "$repo" "$stage"
  fi
  local claim="$repo/state/repair-claims/$stage.json" leftover rc=0
  rm -f "$claim" 2>/dev/null || true
  reason="accepted $candidate as $merge"
  for leftover in "$work" "$branch" "$claim"; do
    if [[ "$leftover" == "$branch" ]]; then
      git -C "$repo" show-ref --verify --quiet "refs/heads/$branch" || continue
    elif [[ ! -e "$leftover" && ! -L "$leftover" ]]; then
      continue
    fi
    echo "accept: could not remove $leftover" >&2
    reason="$reason; could not remove $leftover"
    rc=1
  done
  printf '%s\n' "$merge"
  return "$rc"
)

# --- Verb: queue-card --------------------------------------------------------

pc_queue_card() {
  local repo_root="$1" card_path="$2"
  local stage_id
  stage_id="$(basename "$card_path" .md)"
  local decision_id
  decision_id="$(pc_journal_decision "$repo_root" queue-card "$stage_id" \
    "the queue has room and this card's stated gate is satisfied" \
    "card=${card_path}" \
    "one new pending stage in state.yaml")"
  if [[ ! -f "$card_path" ]]; then
    pc_journal_outcome "$repo_root" "$decision_id" refused "no card file at ${card_path}"
    log "queue-card: ${repo_root} no card at ${card_path}"
    return 3
  fi
  if ! acquire_repo_lock "$repo_root"; then
    pc_journal_outcome "$repo_root" "$decision_id" held "locked by a live tick; left alone, nothing queued this pass"
    log "queue-card: ${repo_root} is locked by a live tick; left alone"
    return 1
  fi
  mkdir -p "$pc_log_dir"
  local add_rc=0
  "$script_dir/add-stage.sh" --locked "$repo_root" "$card_path" >>"$pc_log_dir/phat-controller-$(date +%F).log" 2>&1 || add_rc=$?
  release_repo_lock "$repo_root"
  if (( add_rc == 0 )); then
    request_fleet_tick "$repo_root"
    warn_if_fleet_tick_unloaded "$repo_root" "$stage_id"
    pc_journal_outcome "$repo_root" "$decision_id" acted "queued ${stage_id}"
    log "queue-card: ${repo_root} queued ${stage_id}"
    return 0
  fi
  if (( add_rc == 10 )); then
    pc_journal_outcome "$repo_root" "$decision_id" acted "already queued ${stage_id}"
    log "queue-card: ${repo_root} already queued ${stage_id}"
    return 0
  fi
  pc_journal_outcome "$repo_root" "$decision_id" failed "add-stage.sh returned non-zero"
  log "queue-card: ${repo_root} add-stage.sh failed for ${stage_id}"
  return 1
}

# --- Verb: repoint -----------------------------------------------------------

# Return the new prerequisites and digest only if the committed card differs
# from its queued version solely in the value of its Depends on line. Compare
# blobs as bytes so even changes to whitespace elsewhere are refused.
pc_repoint_card() {
  python3 -I - "$@" <<'PY'
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

repo, card, queued_digest = sys.argv[1:]


def refuse(reason):
    print(f"repoint: {reason}", file=sys.stderr)
    sys.exit(3)


def git(*args):
    return subprocess.run(["git", "-C", repo, "--literal-pathspecs", *args],
                          capture_output=True)


def digest(blob):
    return hashlib.sha256(blob).hexdigest()


try:
    relative = Path(card).absolute().relative_to(repo).as_posix()
    current = Path(card).read_bytes()
except (OSError, ValueError):
    refuse("card is not committed")

head = git("show", f"HEAD:{relative}")
if (head.returncode or head.stdout != current
        or git("diff", "--cached", "--quiet", "HEAD", "--", relative).returncode):
    refuse("card is not committed")

current_digest = digest(current)
queued = current if current_digest == queued_digest else None
if queued is None:
    history = git("log", "--full-history", "--format=%H", "HEAD", "--", relative)
    if history.returncode == 0:
        for commit in history.stdout.decode("ascii").splitlines():
            blob = git("show", f"{commit}:{relative}")
            if blob.returncode == 0 and digest(blob.stdout) == queued_digest:
                queued = blob.stdout
                break
if queued is None:
    refuse("queued card digest is not in its history")

prefix = b"- **Depends on:** "


def dependency_line(blob):
    lines = list(re.finditer(rb"^- \*\*Depends on:[^\r\n]*", blob, re.M))
    if len(lines) != 1 or not lines[0].group().startswith(prefix):
        refuse("expected exactly one Depends on line")
    line = lines[0]
    value_start = line.start() + len(prefix)
    return blob[value_start:line.end()], blob[:value_start] + blob[line.end():]


value, current_rest = dependency_line(current)
_, queued_rest = dependency_line(queued)
if current_rest != queued_rest:
    refuse("card differs from the queued version")

depends = [entry.strip(b" \t") for entry in value.split(b",")]
if any(not re.fullmatch(rb"[0-9]{2,}[a-z]*-[a-z0-9-]+", entry) for entry in depends):
    refuse("invalid Depends on line")

print(json.dumps({"depends_on": [entry.decode("ascii") for entry in depends],
                  "sha256": current_digest}))
PY
}

pc_repoint_locked() {
  local repo="$1" stage="$2" yaml="$1/state/state.yaml"
  local state row card queued_digest base metadata depends digest prospective report change decision_id
  export GIT_OPTIONAL_LOCKS=0

  if ! budget_readable "$repo" || ! budget_hold_in_force "$repo"; then
    echo "repoint: $repo is not held" >&2
    return 3
  fi
  state="$(state_json "$yaml")" || return 3
  if ! row="$(jq -ec --arg id "$stage" '[.stages[] | select(.id == $id)][0]' <<<"$state")"; then
    echo "repoint: $stage is not in the queue" >&2
    return 3
  fi
  if ! jq -e '.status == "pending" and .started_at == null and .worker_pid == null' <<<"$row" >/dev/null; then
    echo "repoint: $stage is not waiting in the queue" >&2
    return 3
  fi
  if ! jq -e '(.depends_on // []) | length > 0' <<<"$row" >/dev/null; then
    echo "repoint: $stage was queued without Depends on" >&2
    return 3
  fi
  card="$(stage_card_for_id "$repo" "$stage")"
  if [[ -z "$card" ]]; then
    echo "repoint: card is not committed" >&2
    return 3
  fi
  queued_digest="$(jq -r '.queued_card_sha256 // empty' <<<"$row")"
  if [[ -z "$queued_digest" ]]; then
    echo "repoint: $stage has no queued card digest" >&2
    return 3
  fi
  metadata="$(pc_repoint_card "$repo" "$card" "$queued_digest")" || return 3
  depends="$(jq -c '.depends_on' <<<"$metadata")"
  digest="$(jq -r '.sha256' <<<"$metadata")"
  if ! base="$(git -C "$repo" symbolic-ref --quiet --short HEAD)"; then
    echo "repoint: cannot resolve the base branch" >&2
    return 3
  fi

  local update='(.stages[] | select(.id == $id)) |= (.depends_on = $depends | .queued_card_sha256 = $digest)'
  prospective="$(mktemp)" || return 1
  if ! jq --arg id "$stage" --argjson depends "$depends" --arg digest "$digest" "$update" <<<"$state" >"$prospective"; then
    rm -f "$prospective"
    echo "repoint: cannot build prospective dependency graph" >&2
    return 3
  fi
  if ! report="$(dependency_graph_report "$repo" "$prospective" "$base")"; then
    rm -f "$prospective"
    echo "repoint: prospective dependency graph is invalid" >&2
    if [[ -n "$report" ]]; then jq -r '.errors[]' <<<"$report" >&2; fi
    return 3
  fi
  rm -f "$prospective"

  if jq -e --argjson depends "$depends" --arg digest "$digest" \
      '.depends_on == $depends and .queued_card_sha256 == $digest' <<<"$row" >/dev/null; then
    return 0
  fi
  change="$(jq -r --argjson depends "$depends" '(.depends_on | join(", ")) + " -> " + ($depends | join(", "))' <<<"$row")"
  decision_id="$(pc_journal_decision "$repo" repoint "$stage" \
    "the committed card changes its prerequisites" "$change" "update queued prerequisites and card digest")" || return 1
  if ! state_apply_json "$yaml" "$update" --arg id "$stage" --argjson depends "$depends" --arg digest "$digest"; then
    pc_journal_outcome "$repo" "$decision_id" failed "could not write the updated queue"
    return 1
  fi
  pc_journal_outcome "$repo" "$decision_id" acted "$change"
  printf 'repointed: %s: %s\n' "$stage" "$change"
}

# --- CLI ---------------------------------------------------------------------

usage() {
  cat <<'USAGE'
Usage: phat-controller.sh <verb> [args]

These are the deterministic verbs operators and the tick use; there is no
controller agent. `picture` reports observations and every other verb performs
exactly what it is asked for.

  picture [<repo>|--all]                the mechanical triage picture as JSON
  preserve <repo> <stage-id>            preserve stranded work to a wip branch
                                        (prints the commit sha)
  rebrief <repo> <stage-id> <file|->    append and commit a re-brief; refuses
                                        one that does not cite the preserved
                                        commit
  propose-amendment <repo> <stage-id> <file|->
                                        append and commit a PROPOSED-AMENDMENT;
                                        requeues nothing
  requeue <repo> <stage-id>             run requeue-stage.sh
  attempts <show|backfill> ...          read or rebuild the stage attempt ledger
  recovery-report <repo> --since DATE   report the first ten recorded failures since DATE
  repair-activity <repo> <stage> <claim|takeover|investigating|fixing|release> <plan.json> [owner]
                                        record who is working a failure
  recovery-plan <repo> <stage-id>       print an episode-bound JSON decision form
  fix <repo> <stage-id> [brief-file]    dispatch a fixer on the preserved commit
  referee <repo> <stage-id> [trigger [verdict]] dispatch or collect a referee ruling
  role-routes <card> [--only codex|claude] show the provider and identity of every role
  accept <repo> <stage-id> --waive IDS --note TEXT
                                        land a failed candidate under an operator waiver
  approve-amendment <repo> <stage-id> <round> --note TEXT
                                        record operator approval of a parked amendment
  referee-flags <repo> [--since TIME]   list flagged rulings as JSON lines
  fix-collect <repo> <stage-id>         collect the finished fixer round
  reassess <repo> <stage-id> <json>     verify a preserved or repaired candidate
  reassess <repo> <stage-id> <json> --when-idle
                                        wait if busy (claim and dispatch_before within 24 hours required)
  resume-to-verifier <repo> <stage-id> [--accept-partial | --dispatch-fault HALTED_AT]
                                        resume a passing (or, with the flag,
                                        partial) envelope to its verifier
  stale-halt <repo>                     clear a provably stale pause or halt
  merge-awaiting <repo> [<stage-id>]    merge a conflict-free awaiting
                                        integration
  smokes <repo> [<log-path>]            run the repo's offline smokes
  push <repo> <remote> <refspec>        push per git-push-check's verdict
  queue-card <repo> <card-path>         add a stage to the queue
  repoint <repo> <stage-id>             update a held queued stage's prerequisites
  escalate <repo> <reason> [--blocking] record an escalation
  journal <repo>                        print the decision journal
  --print-mandate                       print the resolved mandate

Exit codes: 0 acted or nothing needed doing, 1 failed, 2 bad usage,
3 refused or held (a deliberate non-action the caller must respect).
USAGE
}

pc_main() {
  local verb="${1:-}"
  [[ $# -gt 0 ]] && shift || true
  case "$verb" in
    --help|-h|"") usage; [[ -z "$verb" ]] && exit 2 || exit 0 ;;
    --print-mandate)
      pc_mandate_ensure
      cat "$pc_mandate_path"
      ;;
    picture)        pc_picture "${1:---all}" ;;
    preserve)       [[ $# -eq 2 ]] || { usage >&2; exit 2; }; pc_preserve "$(cd "$1" && pwd)" "$2" ;;
    rebrief)        [[ $# -ge 3 ]] || { usage >&2; exit 2; }; pc_rebrief "$(cd "$1" && pwd)" "$2" "$3" "${4:-}" ;;
    propose-amendment) [[ $# -eq 3 ]] || { usage >&2; exit 2; }; pc_propose_amendment "$(cd "$1" && pwd)" "$2" "$3" ;;
    requeue)        [[ $# -eq 2 ]] || { usage >&2; exit 2; }; pc_requeue "$(cd "$1" && pwd)" "$2" ;;
    recovery-report) python3 "$script_dir/lib/recovery_report.py" "$@" ;;
    repair-activity)
      [[ $# -ge 4 && $# -le 5 ]] || return 2
      local claim_repo
      claim_repo="$(cd "$1" && pwd -P)" || return 2
      shift
      pc_repair_activity "$claim_repo" "$@"
      ;;
    fix)
      [[ $# -ge 2 && $# -le 3 ]] || return 2
      local fix_repo
      fix_repo="$(cd "$1" && pwd -P)" || return 2
      shift
      pc_fix "$fix_repo" "$@"
      ;;
    referee)
      [[ $# -ge 2 && $# -le 4 ]] || return 2
      local referee_repo
      referee_repo="$(cd "$1" && pwd -P)" || return 2
      shift
      pc_with_repair_lock pc_referee_locked "$referee_repo" "$@"
      ;;
    role-routes)
      [[ $# == 1 || ( $# == 3 && "$2" == --only && ( "$3" == codex || "$3" == claude ) ) ]] || { usage >&2; return 2; }
      pc_role_routes "$1" "${3:-}"
      ;;
    accept)
      [[ $# == 6 && "$3" == --waive && "$5" == --note && "$6" =~ [^[:space:]] ]] || { usage >&2; return 2; }
      validate_stage_id "$2" || return 2
      local accept_repo
      accept_repo="$(cd "$1" && pwd -P)" || return 2
      pc_accept "$accept_repo" "$2" "$4" "$6"
      ;;
    approve-amendment)
      [[ $# == 5 && "$4" == --note && "$5" =~ [^[:space:]] ]] || { usage >&2; return 2; }
      validate_stage_id "$2" || return 2
      local approval_repo
      approval_repo="$(cd "$1" && pwd -P)" || return 2
      pc_with_repair_lock pc_approve_amendment_locked "$approval_repo" "$2" "$3" "$5"
      ;;
    referee-flags)
      [[ $# == 1 || ( $# == 3 && "$2" == --since ) ]] || return 2
      python3 -B "$script_dir/lib/referee.py" flags "$1" "${@:3}"
      ;;
    fix-collect) [[ $# -eq 2 ]] || return 2; pc_fix_collect "$(cd "$1" && pwd -P)" "$2" ;;
    attempts) "$script_dir/attempts.sh" "$@" ;;
    recovery-plan) [[ $# -eq 2 ]] || return 2; pc_reassessment "$verb" "$(cd "$1" && pwd -P)" "$2" ;;
    reassess)
      [[ $# -eq 3 || ( $# -eq 4 && "$4" == --when-idle ) ]] || return 2
      pc_reassessment "$verb" "$(cd "$1" && pwd -P)" "$2" "$3" "${4:-}"
      ;;
    resume-to-verifier)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      local rtv_repo="$1" rtv_stage="$2" rtv_accept_partial=false
      shift 2
      if [[ "${1:-}" == --dispatch-fault ]]; then
        [[ $# -eq 2 && -n "$2" ]] || { usage >&2; return 2; }
        pc_resume_verifier_fault "$(cd "$rtv_repo" && pwd -P)" "$rtv_stage" "$2"
        return "$?"
      fi
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --accept-partial) rtv_accept_partial=true; shift ;;
          *) usage >&2; exit 2 ;;
        esac
      done
      pc_resume_to_verifier "$(cd "$rtv_repo" && pwd)" "$rtv_stage" "$rtv_accept_partial"
      ;;
    stale-halt)     [[ $# -eq 1 ]] || { usage >&2; exit 2; }; pc_stale_halt "$(cd "$1" && pwd)" ;;
    merge-awaiting) [[ $# -ge 1 ]] || { usage >&2; exit 2; }; pc_merge_awaiting "$(cd "$1" && pwd)" "${2:-}" ;;
    smokes)         [[ $# -ge 1 ]] || { usage >&2; exit 2; }; pc_smokes "$(cd "$1" && pwd)" "${2:-}" ;;
    push)           [[ $# -eq 3 ]] || { usage >&2; exit 2; }; pc_push "$(cd "$1" && pwd)" "$2" "$3" ;;
    queue-card)     [[ $# -eq 2 ]] || { usage >&2; exit 2; }; pc_queue_card "$(cd "$1" && pwd)" "$2" ;;
    repoint)
      [[ $# -eq 2 ]] || { usage >&2; return 2; }
      validate_stage_id "$2" || return 2
      local repoint_repo
      repoint_repo="$(cd "$1" && pwd -P)" || return 2
      pc_with_repair_lock pc_repoint_locked "$repoint_repo" "$2"
      ;;
    escalate)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      local repo="$(cd "$1" && pwd)" reason="$2"
      if [[ "${3:-}" == "--blocking" ]]; then
        pc_escalate_blocking "$repo" "$reason"
      else
        pc_escalate_nonblocking "$repo" "$reason"
      fi
      ;;
    journal)
      [[ $# -eq 1 ]] || { usage >&2; exit 2; }
      local j; j="$(pc_journal_path "$(cd "$1" && pwd)")"
      [[ -f "$j" ]] && cat "$j" || true
      ;;
    *) usage >&2; exit 2 ;;
  esac
}

if [[ "${1:-}" != --tick-repair-library || "${BASH_SOURCE[0]}" == "$0" ]]; then
  main() { pc_main "$@"; }
  if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
  fi
fi
