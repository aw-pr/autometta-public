#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./budget.sh
# shellcheck source=resolve-root.sh
source "$script_dir/resolve-root.sh"
source "$script_dir/budget.sh"
# shellcheck source=./models.sh
source "$script_dir/models.sh"
# shellcheck source=./quota-window.sh
source "$script_dir/quota-window.sh"

# Token-usage accounting (stage 10).
#
# Worker dispatch is fire-and-forget: this script backgrounds the worker
# CLI and exits immediately so the cron-driven tick loop is not blocked
# by a 30-minute run. Post-exit token parsing therefore lives in tick.sh,
# which reaps the worker via kill -0 on the recorded worker_pid and calls
# budget_account_tokens_from_log on the captured log.
#
# The parser implementation (budget_parse_tokens_from_log in budget.sh,
# sourced above) recognises both formats produced by the supported
# families:
#   - Codex two-line:  `tokens used` then a digit run (commas tolerated)
#   - Claude inline:   `Total tokens: <N>`
# grep tokens: "tokens used" "Total tokens:"
#
# Exit codes: 1 is a dispatch configuration fault (bad card, missing tool,
# unresolved auth route). 4 is the provider-window reserve refusing to start
# a new card because this family's window is past the reserve line; nothing
# was spawned and no stage state was written. A tick never sees 4 (it applies the
# gate itself and marks its spawns AUTOMETTA_RESERVE_GATED=1); a manual
# orchestrator does, and may override with AUTOMETTA_IGNORE_RESERVE=1.
# Exit 5 means a resume's launch signature changed after tick's preflight.

log_msg() {
  printf '%s\n' "$1" >&2
}

extract_worker_identity() {
  local card_path="$1"
  sed -n 's/^- \*\*Worker:\*\* //p' "$card_path" | head -n1
}

extract_worker_effort() {
  local card_path="$1"
  sed -n 's/^- \*\*Worker effort:\*\* //p' "$card_path" | head -n1
}

extract_requires_gui() {
  local card_path="$1"
  sed -n 's/^- \*\*Requires GUI:\*\* //p' "$card_path" | head -n1
}

extract_requires_network() {
  local card_path="$1"
  sed -n 's/^- \*\*Requires network:\*\* //p' "$card_path" | head -n1
}

extract_requires_agent_home() {
  local card_path="$1"
  sed -n 's/^- \*\*Requires agent home:\*\* //p' "$card_path" | head -n1
}

extract_stage_id() {
  local card_path="$1"
  local base
  base="$(basename "$card_path")"
  base="${base%.md}"
  if [[ ! "$base" =~ ^[0-9]{2,}[a-z]*-[a-z0-9-]+$ ]]; then
    log_msg "rejecting malformed stage id derived from ${card_path}: ${base}"
    exit 1
  fi
  printf '%s\n' "$base"
}

worker_family() {
  local identity="$1"
  agent_family_for_identity "$identity"
}

# sed_replacement_escape <value>: the value escaped for the replacement side
# of an `s|...|...|` expression, so a backslash, an ampersand or the `|`
# delimiter in an identity or path reaches the prompt verbatim.
sed_replacement_escape() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//&/\\&}"
  value="${value//|/\\|}"
  printf '%s' "$value"
}

render_prompt() {
  local work_dir="$1"
  local card_path="$2"
  local worker_identity="$3"
  local stage_id="$4"
  local project_name="$5"
  local family_notes="${6:-None}"
  local template_name="${role}-prompt.md"
  local template_path="$work_dir/templates/$template_name"
  local orchestrator=phat-controller
  local -a role_fields=()
  if [[ "$role" == fixer ]]; then
    orchestrator="$(sed -n 's/^- \*\*Orchestrator:\*\* //p' "$card_path" | head -n1)"
    role_fields=(
      -e "s|<<verdict>>|$(sed_replacement_escape "$AUTOMETTA_FIX_VERDICT")|g"
      -e "s|<<brief>>|$(sed_replacement_escape "${AUTOMETTA_FIX_BRIEF:-none}")|g"
      -e "s|<<base>>|$(sed_replacement_escape "$AUTOMETTA_FIX_BASE")|g"
      -e "s|<<start>>|$(sed_replacement_escape "$AUTOMETTA_FIX_START")|g"
      -e "s|<<round>>|$(sed_replacement_escape "$AUTOMETTA_FIX_ROUND")|g"
    )
  fi

  if [[ "$role" == referee ]]; then
    template_path="$script_dir/../templates/referee-prompt.md"
    role_fields=(
      -e "s|<<base>>|$AUTOMETTA_FIX_BASE|g"
      -e "s|<<candidate>>|$AUTOMETTA_FIX_START|g"
      -e "s|<<verdict>>|$(sed_replacement_escape "$AUTOMETTA_FIX_VERDICT")|g"
      -e "s|<<digest>>|$AUTOMETTA_REFEREE_DIGEST|g"
      -e "s|<<round>>|$AUTOMETTA_FIX_ROUND|g"
      -e "s|<<trigger>>|$AUTOMETTA_REFEREE_TRIGGER|g"
      -e "s|<<authority>>|$AUTOMETTA_REFEREE_AUTHORITY|g"
    )
  fi
  if [[ ! -f "$template_path" ]]; then
    template_path="$script_dir/../templates/$template_name"
  fi

  family_notes="${family_notes//$'\n'/ }"
  sed \
    -e "s|<<worker-tier>>|$(sed_replacement_escape "$worker_identity")|g" \
    -e "s|<<project-name>>|$(sed_replacement_escape "$project_name")|g" \
    -e "s|<<orchestrator-identity>>|$(sed_replacement_escape "$orchestrator")|g" \
    -e "s|<<stage-card-path>>|$(sed_replacement_escape "$card_path")|g" \
    -e "s|<<stage-id>>|$(sed_replacement_escape "$stage_id")|g" \
    -e "s|<<family-specific-notes-or-none>>|$(sed_replacement_escape "$family_notes")|g" \
    ${role_fields[@]+"${role_fields[@]}"} "$template_path"
}

update_stage_worker_pid() {
  local state_path="$1"
  local stage_id="$2"
  local pid="$3"

  if ! command -v yq >/dev/null 2>&1; then
    log_msg "yq missing during worker dispatch; tick should have halted before reaching here"
    exit 1
  fi
  if [[ ! "$pid" =~ ^[0-9]+$ ]]; then
    log_msg "refusing to write non-numeric worker_pid: ${pid}"
    exit 1
  fi
  STAGE_ID="$stage_id" PID="$pid" yq -i \
    '(.stages[] | select(.id == strenv(STAGE_ID))).worker_pid = (strenv(PID) | tonumber) | (.stages[] | select(.id == strenv(STAGE_ID))).worker_dispatch_id = ("worker:" + ((.stages[] | select(.id == strenv(STAGE_ID))).started_at | tostring) + ":" + strenv(PID)) | .current_stage = strenv(STAGE_ID)' \
    "$state_path"
}

notice_changed_card() {
  local repo_root="$1" state_path="$2" stage_id="$3" card_path="$4"
  local queued queued_card queued_assertions run_id current_card test_file current_assertions changes=""
  [[ -f "$state_path" ]] || return 0
  queued="$(STAGE_ID="$stage_id" yq -r '
    .stages[] | select(.id == strenv(STAGE_ID) and .queued_card_sha256 != null) |
    [.queued_card_sha256, (.queued_assertions_digest // "null"), (.run_id // "")] | @tsv
  ' "$state_path" 2>/dev/null)" || return 0
  [[ -n "$queued" ]] || return 0
  IFS=$'\t' read -r queued_card queued_assertions run_id <<<"$queued"

  current_card="$(python3 -I -c 'import hashlib, sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())' <"$card_path")" || return 0
  test_file="$(sed -n 's/^- \*\*Test file:\*\* //p' "$card_path" | head -n1)" || return 0
  test_file="${test_file#\`}"
  test_file="${test_file%\`}"
  current_assertions=null
  if [[ -n "$test_file" && "$test_file" != "None" ]]; then
    current_assertions="$(sed -n 's/^- \*\*Assertions digest:\*\* //p' "$card_path" | head -n1)" || return 0
    current_assertions="${current_assertions#\`}"
    current_assertions="${current_assertions%\`}"
    [[ "$current_assertions" =~ ^sha256:[0-9a-f]{64}$ ]] || current_assertions=null
  fi

  if [[ "$queued_card" != "$current_card" ]]; then
    changes=" card sha256 ${queued_card:0:12} -> ${current_card:0:12}"
  fi
  if [[ "$queued_assertions" != "$current_assertions" ]]; then
    queued_assertions="${queued_assertions#sha256:}"
    current_assertions="${current_assertions#sha256:}"
    changes+=" assertions digest ${queued_assertions:0:12} -> ${current_assertions:0:12}"
  fi
  [[ -n "$changes" ]] || return 0
  local summary="card changed since queue: ${stage_id}:${changes}"
  log_msg "$summary"
  python3 -B "$script_dir/lib/lifecycle_events.py" card-changed "$repo_root" \
    "$current_card" "$stage_id" "$run_id" "$summary" "$card_path" 2>/dev/null || true
}

claude_launch_argv() {
  CLAUDE_LAUNCH_ARGV=(--model "$(claude_model_for_identity "$1")"
    ${AUTOMETTA_EFFORT_ARGV[@]+"${AUTOMETTA_EFFORT_ARGV[@]}"}
    ${AUTOMETTA_CLAUDE_MCP_ARGV[@]+"${AUTOMETTA_CLAUDE_MCP_ARGV[@]}"}
    --dangerously-skip-permissions --output-format stream-json --verbose)
}

# Compare the actual argv as well as the MCP file it names. The auth route
# is resolved separately and does not form part of the session's launch flags.
claude_launch_signature() {
  local card_path="$1" work_dir="$2"
  python3 - "$card_path" "$work_dir" "${CLAUDE_LAUNCH_ARGV[@]}" -p <<'PY'
import hashlib
import json
from pathlib import Path
import sys

card, work, *flags = sys.argv[1:]
mcp = Path(work) / flags[flags.index("--mcp-config") + 1]
try:
    card_sha = hashlib.sha256(Path(card).read_bytes()).hexdigest()
    mcp_sha = hashlib.sha256(mcp.read_bytes()).hexdigest()
except OSError:
    sys.exit(1)
flags_sha = hashlib.sha256(json.dumps([flags, mcp_sha]).encode()).hexdigest()
print(json.dumps({"card_sha256": card_sha, "flags_sha256": flags_sha}))
PY
}

main() {
  local role=worker auth_role=worker resume_session="" signature_only=false
  case "${1:-}" in
    --print-gui-access)
      [[ $# -eq 3 ]] || return 2
      local gui_request decision
      gui_request="$(extract_requires_gui "$2")"
      decision="$(resolve_codex_sandbox_decision "$3" "$gui_request")"
      if [[ "$decision" == 'danger-full-access gui' ]]; then
        printf 'danger-full-access\n'
      fi
      return 0
      ;;
    --resume-signature) signature_only=true; shift ;;
    --resume-session) resume_session="${2:?session ID required}"; shift 2 ;;
  esac
  if [[ "${1:-}" == --role && ( "${2:-}" == fixer || "${2:-}" == referee ) ]]; then
    role="$2"
    shift 2
  fi
  [[ -z "$resume_session" || "$role" == worker ]] || return 1
  if [[ $# -lt 2 || $# -gt 3 ]]; then
    log_msg "usage: $0 [--role fixer|referee | --resume-session ID | --resume-signature] <stage-card-path> <repo-root> [work-dir]"
    log_msg "       $0 --print-gui-access <stage-card-path> <repo-root>"
    exit 1
  fi

  local card_path="$1"
  local repo_root="$2"
  # work_dir is where the worker actually reads/writes code -- an ephemeral
  # run worktree under worktree-per-run dispatch, or repo_root itself for a
  # caller that has not adopted it yet. state/logs always stay anchored to
  # repo_root; only the agent's CWD moves.
  local work_dir="${3:-$repo_root}"
  local state_path="$repo_root/state/state.yaml"
  local logs_dir="$repo_root/state/logs"

  if [[ "$signature_only" == true ]]; then
    [[ "$role" == worker ]] || return 1
    local identity
    identity="$(extract_worker_identity "$card_path")"
    [[ "$(worker_family "$identity")" == claude ]] || return 1
    effort_argv_for_family claude "$(extract_worker_effort "$card_path")"
    claude_mcp_config_argv_for_repo "$repo_root" "$(extract_requires_gui "$card_path")"
    claude_launch_argv "$identity"
    claude_launch_signature "$card_path" "$work_dir"
    return
  fi

  mkdir -p "$logs_dir"

  local worker_identity stage_id family prompt log_path pid effort
  worker_identity="$(extract_worker_identity "$card_path")"
  stage_id="$(extract_stage_id "$card_path")"
  if [[ "$role" == worker ]]; then
    notice_changed_card "$repo_root" "$state_path" "$stage_id" "$card_path"
  fi
  family="$(worker_family "$worker_identity")"
  if [[ "$role" == fixer ]]; then
    local fixer
    fixer="$(sed -n 's/^- \*\*Fixer:\*\* //p' "$card_path" | head -n1)"
    local stepped
    stepped="$(STAGE_ID="$stage_id" yq -r '.stages[] | select(.id == strenv(STAGE_ID)) | .fixer_step_up.to // ""' "$state_path")"
    worker_identity="${stepped:-${fixer:-$worker_identity}}"
    if [[ "$family" != "$(worker_family "$worker_identity")" ]]; then
      log_msg "Fixer must belong to the Worker family"
      return 1
    fi
  fi
  if [[ "$role" == referee ]]; then
    worker_identity="${AUTOMETTA_REFEREE_IDENTITY:?referee identity required}"
    family="$(worker_family "$worker_identity")"
    auth_role=verifier
  fi
  if ! quota_spawn_permits "$repo_root" "$family" "$card_path"; then
    log_msg "$role ${stage_id} (${family}) not started: ${QUOTA_GATE_REASON}"
    log_msg "  no new card starts past its quota gate; AUTOMETTA_IGNORE_RESERVE=1 overrides only the legacy reserve"
    exit 4
  fi
  if [[ "$role" == fixer ]]; then
    effort="$(sed -n 's/^- \*\*Fixer effort:\*\* //p' "$card_path" | head -n1)"
    effort="${effort:-medium}"
  elif [[ "$role" == referee ]]; then
    effort="$(sed -n 's/^- \*\*Referee effort:\*\* //p' "$card_path" | head -n1)"
    effort="${effort:-high}"
  else
    effort="$(extract_worker_effort "$card_path")"
  fi
  effort_argv_for_family "$family" "$effort"
  if [[ ${#AUTOMETTA_EFFORT_ARGV[@]} -gt 0 ]]; then
    log_msg "$role effort: ${effort} (${stage_id})"
  fi
  local requires_gui codex_sandbox requires_network requires_agent_home
  if [[ "$role" == referee ]]; then
    requires_gui=""; requires_network=""; requires_agent_home=""
  else
    requires_gui="$(extract_requires_gui "$card_path")"
    requires_network="$(extract_requires_network "$card_path")"
    requires_agent_home="$(extract_requires_agent_home "$card_path")"
  fi
  codex_sandbox="$(resolve_codex_sandbox_for_card "$repo_root" "$requires_gui")"
  if [[ "$codex_sandbox" == "danger-full-access" ]]; then
    log_msg "$role runs codex unsandboxed: card declares Requires GUI (${stage_id})"
  fi
  [[ "$role" != referee ]] || codex_sandbox=workspace-write
  codex_network_argv_for_card "$requires_network" "$codex_sandbox"
  codex_approval_argv
  if [[ ${#AUTOMETTA_CODEX_NETWORK_ARGV[@]} -gt 0 ]]; then
    log_msg "$role keeps workspace-write but opens the network: card declares Requires network (${stage_id})"
  fi
  codex_agent_home_argv_for_card "$requires_agent_home" "$codex_sandbox"
  if [[ ${#AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]} -gt 0 ]]; then
    log_msg "$role may write the agent home dir: card declares Requires agent home (${stage_id})"
  fi
  if [[ "$role" == referee ]]; then
    local referee_dir
    referee_dir="$(cd "$repo_root/$(dirname "$AUTOMETTA_REFEREE_RULING")" && pwd -P)" || return 1
    AUTOMETTA_CODEX_STATE_ARGV=(--add-dir "$referee_dir")
  else
    codex_state_argv_for_repo "$repo_root"
  fi
  claude_mcp_config_argv_for_repo "$repo_root" "$requires_gui"
  local session_record="$repo_root/state/worker-sessions/$stage_id.json"
  local launch_signature="" session_id
  local -a session_argv=()
  if [[ "$family" == claude ]]; then
    claude_launch_argv "$worker_identity"
    if [[ "$role" == worker ]]; then
      launch_signature="$(claude_launch_signature "$card_path" "$work_dir")" || launch_signature=""
      if [[ -n "$resume_session" ]]; then
        # A change after tick's preflight must not open an old session with
        # different flags. Exit 5 asks tick to start afresh on its next fire.
        if [[ -z "$launch_signature" ]] || ! jq -e --arg session "$resume_session" --argjson sig "$launch_signature" '
          .session_id == $session and .card_sha256 == $sig.card_sha256 and .flags_sha256 == $sig.flags_sha256
        ' "$session_record" >/dev/null 2>&1; then
          return 5
        fi
        session_argv=(--resume "$resume_session")
      else
        session_id="$(python3 -c 'import uuid; print(uuid.uuid4())')"
        session_argv=(--session-id "$session_id")
      fi
    fi
  elif [[ -n "$resume_session" ]]; then
    return 5
  fi
  # Codex registers apply_patch from per-model metadata fetched from OpenAI's
  # model catalogue. A local Ollama model is not in that catalogue, so it falls
  # back to metadata carrying no apply_patch_tool_type and the tool is never
  # registered -- while the harness prompt still instructs the model to use it.
  # Unsaid, the model spends its entire budget guessing at the schema of a tool
  # that does not exist: three stages stalled that way with
  # worker_envelope_missing_after_exit on 2026-08-28, one of them after 681k
  # tokens. exec_command works on this route, so name the edit path that does.
  worker_family_notes="Repository worktree: ${work_dir}. Use it as the working directory for every repository-relative command. The stage card may live in another checkout; reading it must not change the repository root."
  if [[ "$family" == codex ]]; then
    worker_route_mode="$(REPO_ROOT="$repo_root" "$script_dir/auth-route.sh" codex --print-mode --role "$auth_role" 2>/dev/null || printf '')"
    if [[ "$worker_route_mode" == local ]]; then
      worker_family_notes="${worker_family_notes} The apply_patch tool is NOT registered on this local route. Do not call it; every call fails with \"unsupported call: apply_patch\". Create and edit files with shell commands through exec_command instead, for example a python3 heredoc, or a shell heredoc that writes the file. Read each file back after writing it to confirm the change landed."
    fi
  fi
  local lessons=""
  if [[ -n "$resume_session" ]]; then
    prompt="A usage limit stopped you. Carry on with the stage card at $card_path in the same worktree at $work_dir. Ignored files that are not deliverables may be gone, and nothing you left running survived. When finished, write your dispatch envelope to state/envelopes/$stage_id.json."
  else
    prompt="$(render_prompt "$work_dir" "$card_path" "$worker_identity" "$stage_id" "$(basename "$repo_root")" "$worker_family_notes")"
    if [[ "$role" == worker ]] && lessons="$("$script_dir/proposals.sh" match "$work_dir" "$card_path" --role worker 2>/dev/null)"; then
      prompt+="$lessons"
    fi
    if [[ "$role" == worker && -f "$state_path" ]]; then
      local retry_commit
      retry_commit="$(STAGE_ID="$stage_id" yq -r '.stages[] | select(.id == strenv(STAGE_ID)) | .retry_commit // ""' "$state_path")"
      if [[ "$retry_commit" =~ ^[0-9a-f]{40}$ ]]; then
        prompt+=$'\n\n'"Commit $retry_commit holds the previous worker's unverified work."
      fi
    fi
  fi
  log_path="$logs_dir/${stage_id}-${role}.log"

  # Resolve auth route via the canonical op-fetch pattern (auth-route-security
  # skill). Subscription mode emits no pairs; api mode emits NAME=$OP_REF_NAME
  # for op-fetch to resolve via the service-account token. op-fetch sanitises
  # the child env (env -i with an allowlist) so any inherited OPENAI_API_KEY /
  # ANTHROPIC_API_KEY cannot redirect billing accidentally.
  local autometta_root_local
  # Self root: op-refs.sh sits beside this script, in whichever tree it is.
  autometta_root_local="$(autometta_self_root "$script_dir")"
  if [[ -f "$autometta_root_local/op-refs.sh" ]]; then
    # shellcheck source=/dev/null
    source "$autometta_root_local/op-refs.sh"
  fi
  local auth_pairs
  if ! auth_pairs="$(REPO_ROOT="$repo_root" "$script_dir/auth-route.sh" "$family" --role "$auth_role")"; then
    log_msg "auth-route resolver failed for family=$family"
    exit 1
  fi
  if ! command -v op-fetch >/dev/null 2>&1; then
    log_msg "op-fetch not on PATH; required for the auth-route wrapper"
    exit 1
  fi

  # When codex is in api mode, point CODEX_HOME at a sibling auth dir whose
  # auth.json has auth_mode: "apikey". Codex prefers its auth.json over the
  # OPENAI_API_KEY env var; without this isolation, an OPENAI_API_KEY pair
  # passed via op-fetch is silently overridden by the chatgpt-mode auth at
  # ~/.codex/auth.json and the dispatch still bills the subscription. See
  # docs/lessons.md gotcha #8. auth_pairs is empty for both subscription and
  # local, so this gate naturally never fires on the local route without a
  # separate check: local needs no key, and demanding one here would fail a
  # route whose whole point is that it needs no key.
  local codex_home_override=""
  if [[ "$family" == "codex" && -n "$auth_pairs" ]]; then
    codex_home_override="${AUTOMETTA_CODEX_HOME:-$HOME/.codex-api-only}"
    if [[ ! -f "$codex_home_override/auth.json" ]]; then
      log_msg "codex api dispatch requires a sibling CODEX_HOME with auth_mode: apikey at $codex_home_override"
      log_msg "  one-time setup: mkdir -p '$codex_home_override' && chmod 700 '$codex_home_override' && \\"
      log_msg "  CODEX_HOME='$codex_home_override' codex login --with-api-key  (paste the key)"
      exit 1
    fi
  fi

  local codex_mode=""
  if [[ "$family" == "codex" ]]; then
    if ! codex_mode="$(REPO_ROOT="$repo_root" "$script_dir/auth-route.sh" codex --print-mode --role "$auth_role")"; then
      log_msg "auth-route mode resolution failed for family=codex"
      exit 1
    fi
  fi

  if [[ "$role" == worker ]]; then
    if [[ "$family" != claude || -z "$launch_signature" ]]; then
      rm -f "$session_record"
    else
      mkdir -p "$(dirname "$session_record")"
      local record_tmp
      record_tmp="$(mktemp "$session_record.XXXXXX")"
      if [[ -n "$resume_session" ]]; then
        jq '.resuming = true' "$session_record" >"$record_tmp"
      else
        jq --arg id "$session_id" '. + {session_id:$id, resuming:false}' <<<"$launch_signature" >"$record_tmp"
      fi
      mv -f "$record_tmp" "$session_record"
    fi
  fi

  local cloud_model="$AUTOMETTA_MODEL_CODEX"
  if [[ "$family" == "codex" ]]; then
    cloud_model="$(codex_cloud_model_for_identity "$worker_identity")"
  fi

  # Non-interactive bash otherwise leaves background jobs in the tick's
  # process group. Job control gives each worker wrapper its own group, led by
  # the PID recorded below, while disown still protects it when the tick exits.
  local receipt_launch_dir
  local -a receipt_handover=() receipt_env=()
  if [[ "$role" == worker ]]; then
    receipt_launch_dir="$(mktemp -d 2>/dev/null || true)"
    receipt_handover=("$script_dir/lesson-receipts.sh" handover "$repo_root" "$stage_id" worker --)
    export AUTOMETTA_DISPATCH_LESSONS="${lessons-}" AUTOMETTA_RECEIPT_LAUNCH_DIR="$receipt_launch_dir"
    receipt_env=(--pass AUTOMETTA_DISPATCH_LESSONS --pass AUTOMETTA_RECEIPT_LAUNCH_DIR)
  fi
  set -m
  case "$family" in
    codex)
      if [[ "$codex_mode" == "local" ]]; then
        # Fail closed before spawn: a dispatch that dies after model
        # negotiation with Ollama burns a worker attempt on infrastructure.
        local_model="$(codex_local_model_for_role "$auth_role" "$repo_root" "$worker_identity")"
        if ! codex_local_preflight "$local_model"; then
          exit 1
        fi
        # shellcheck disable=SC2086
        op-fetch $auth_pairs ${receipt_env[@]+"${receipt_env[@]}"} -- ${receipt_handover[@]+"${receipt_handover[@]}"} codex exec --oss --local-provider=ollama -m "$local_model" -C "$work_dir" ${AUTOMETTA_EFFORT_ARGV[@]+"${AUTOMETTA_EFFORT_ARGV[@]}"} --sandbox "$codex_sandbox" ${AUTOMETTA_CODEX_APPROVAL_ARGV[@]+"${AUTOMETTA_CODEX_APPROVAL_ARGV[@]}"} ${AUTOMETTA_CODEX_NETWORK_ARGV[@]+"${AUTOMETTA_CODEX_NETWORK_ARGV[@]}"} ${AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]+"${AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]}"} ${AUTOMETTA_CODEX_STATE_ARGV[@]+"${AUTOMETTA_CODEX_STATE_ARGV[@]}"} "$prompt" </dev/null >"$log_path" 2>&1 &
      elif [[ -n "$codex_home_override" ]]; then
        # shellcheck disable=SC2086
        CODEX_HOME="$codex_home_override" op-fetch $auth_pairs --pass CODEX_HOME ${receipt_env[@]+"${receipt_env[@]}"} -- ${receipt_handover[@]+"${receipt_handover[@]}"} codex exec -C "$work_dir" --model "$cloud_model" ${AUTOMETTA_EFFORT_ARGV[@]+"${AUTOMETTA_EFFORT_ARGV[@]}"} --sandbox "$codex_sandbox" ${AUTOMETTA_CODEX_APPROVAL_ARGV[@]+"${AUTOMETTA_CODEX_APPROVAL_ARGV[@]}"} ${AUTOMETTA_CODEX_NETWORK_ARGV[@]+"${AUTOMETTA_CODEX_NETWORK_ARGV[@]}"} ${AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]+"${AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]}"} ${AUTOMETTA_CODEX_STATE_ARGV[@]+"${AUTOMETTA_CODEX_STATE_ARGV[@]}"} "$prompt" </dev/null >"$log_path" 2>&1 &
      else
        # shellcheck disable=SC2086
        op-fetch $auth_pairs ${receipt_env[@]+"${receipt_env[@]}"} -- ${receipt_handover[@]+"${receipt_handover[@]}"} codex exec -C "$work_dir" --model "$cloud_model" ${AUTOMETTA_EFFORT_ARGV[@]+"${AUTOMETTA_EFFORT_ARGV[@]}"} --sandbox "$codex_sandbox" ${AUTOMETTA_CODEX_APPROVAL_ARGV[@]+"${AUTOMETTA_CODEX_APPROVAL_ARGV[@]}"} ${AUTOMETTA_CODEX_NETWORK_ARGV[@]+"${AUTOMETTA_CODEX_NETWORK_ARGV[@]}"} ${AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]+"${AUTOMETTA_CODEX_AGENT_HOME_ARGV[@]}"} ${AUTOMETTA_CODEX_STATE_ARGV[@]+"${AUTOMETTA_CODEX_STATE_ARGV[@]}"} "$prompt" </dev/null >"$log_path" 2>&1 &
      fi
      ;;
    claude)
      claude_role_settings
      # Stream JSON + claude-token-log.sh forward progress and restore the
      # "Total tokens:" line budget_parse_tokens_from_log needs. stderr goes
      # straight to the log so errors are never filtered.
      # Redirect the wrapper so it cannot hold open the caller's PID pipe.
      # shellcheck disable=SC2086
      ( cd "$work_dir" && op-fetch $(claude_dispatch_auth_pairs "$auth_pairs") "${AUTOMETTA_CLAUDE_SETTINGS_ARGV[@]}" ${receipt_env[@]+"${receipt_env[@]}"} -- ${receipt_handover[@]+"${receipt_handover[@]}"} claude "${CLAUDE_LAUNCH_ARGV[@]}" ${session_argv[@]+"${session_argv[@]}"} -p "$prompt" | "$script_dir/claude-token-log.sh" ) </dev/null >"$log_path" 2>&1 &
      ;;
    *)
      log_msg "unsupported $role family for identity: ${worker_identity}"
      exit 1
      ;;
  esac

  pid="$!"
  # LaunchAgent tick exits after dispatch; disown prevents that SIGHUP reaching the worker subshell.
  disown "$pid" 2>/dev/null || true
  if [[ "$role" == worker ]]; then
    update_stage_worker_pid "$state_path" "$stage_id" "$pid"
    "$script_dir/lesson-receipts.sh" launched "$receipt_launch_dir" "$pid" >/dev/null 2>&1 || true
  fi

  # Register into the per-agent liveness registry so the heartbeat watchdog
  # and the agent ticker can see this worker. Best-effort; never fatal.
  local budget_secs=0
  local budget_line
  if [[ "$role" == referee ]]; then
    budget_secs="${AUTOMETTA_REFEREE_BUDGET_SECONDS:?referee wall-clock required}"
  else
    budget_line="$(grep -E 'Worker wall-clock' "$card_path" 2>/dev/null | head -n1 || true)"
    if [[ "$budget_line" =~ ([0-9]+)[[:space:]]*(minutes?|mins?|m)([^[:alpha:]]|$) ]]; then
      budget_secs=$((${BASH_REMATCH[1]} * 60))
    elif [[ "$budget_line" =~ ([0-9]+)[[:space:]]*(seconds?|secs?|s)([^[:alpha:]]|$) ]]; then
      budget_secs="${BASH_REMATCH[1]}"
    fi
  fi
  local registration_status=0
  if [[ "$family" == "claude" ]]; then
    AUTOMETTA_LOG_STREAMS=1 "$script_dir/register-agent.sh" "$repo_root" "$pid" "$role" "$family" \
      "$worker_identity" "$card_path" "$log_path" "$budget_secs" "$work_dir" >/dev/null 2>&1 || registration_status=$?
  else
    "$script_dir/register-agent.sh" "$repo_root" "$pid" "$role" "$family" \
      "$worker_identity" "$card_path" "$log_path" "$budget_secs" "$work_dir" >/dev/null 2>&1 || registration_status=$?
  fi
  if [[ "$role" != worker && "$registration_status" != 0 ]]; then
    kill -TERM -- "-$pid" 2>/dev/null || true
    log_msg "could not register $role $pid"
    return 1
  fi

  printf '%s\n' "$pid"
}

main "$@"
