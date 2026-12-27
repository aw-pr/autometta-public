#!/usr/bin/env bash
# Spawn scripts source the default model ids from this file.
# The tier ids mirror the `claude` and `openai` tiers in mcp-hub's
# `config/models.json`, where newer tier defaults must be set first.
#
# Sourced by spawn-worker.sh, spawn-verifier.sh, and spawn-verifier-panel.sh.

AUTOMETTA_MODEL_OPUS="claude-opus-5-6"
AUTOMETTA_MODEL_SONNET="claude-sonnet-5-6"
AUTOMETTA_MODEL_HAIKU="claude-haiku-4-5-20251001"
# Frontier tier a step above Opus. Opt-in per card only: this default serves
# a Fable identity without a model slug.
AUTOMETTA_MODEL_FABLE="claude-fable-5-2"
# The fallback codex cloud model: what a codex identity dispatches to when it
# names no model of its own. Cards that name Astra, Sol, Terra or Luna resolve
# through codex_cloud_model_for_identity below and reach those weights directly,
# so the identity now drives the model as well as the git attribution and the
# cost tier. An identity that names none of them still lands here.
#
# Astra is an opt-in frontier model. Unnamed Codex roles stay on Sol.
AUTOMETTA_MODEL_CODEX="gpt-6.1-sol"
AUTOMETTA_ASTRA_IDENTITY="GPT-6.3 Astra <gpt-6-3-astra@local>"
# The codex `local` auth route (auth.codex.mode: local) runs this Ollama model
# id via `codex exec --oss --local-provider=ollama -m <id>` instead of the API
# model above. One place to bump when a faster or better-pulled local model
# becomes the default; see codex_local_preflight below for the ollama checks
# that gate a dispatch on this id actually being pulled.
AUTOMETTA_MODEL_CODEX_LOCAL="${AUTOMETTA_MODEL_CODEX_LOCAL:-gpt-oss:120b}"

# Worker and verifier both read the id above, which makes the same weights
# judge their own output. That is not an independent gate, and on one machine
# it is also a scheduling problem: two roles on one model id contend for a
# single loaded copy instead of running side by side. A repo that wants a
# genuinely separate local verifier sets the per-role override. Unset roles
# fall back to the shared default, so a repo that never sets one dispatches
# exactly as it did before.
AUTOMETTA_MODEL_CODEX_LOCAL_WORKER="${AUTOMETTA_MODEL_CODEX_LOCAL_WORKER:-}"
AUTOMETTA_MODEL_CODEX_LOCAL_VERIFIER="${AUTOMETTA_MODEL_CODEX_LOCAL_VERIFIER:-}"

# agent_family_for_identity <identity>
# Map an identity string to the dispatch family, which selects WHICH CLI runs:
# codex exec or claude -p. This is the one copy; spawn-worker.sh, spawn-
# verifier.sh and cost-log.sh all delegate here rather than carrying their own,
# which they did until they disagreed about nothing and duplicated a rule that
# has to stay identical to be correct.
#
# Note what this is not: it is not a statement about the weights. Every local
# Ollama model dispatches through codex exec --oss, so Llama weights are family
# codex too. Anything that needs to tell two local models apart wants
# codex_local_model_for_identity below, not this.
agent_family_for_identity() {
  local identity="$1"
  if [[ "$identity" == *Codex* || "$identity" == *GPT* ]]; then
    printf 'codex\n'
  elif [[ "$identity" == *Claude* ]]; then
    printf 'claude\n'
  else
    printf 'unknown\n'
  fi
}

fixer_step_up_identity() {
  case "$1" in
    Claude*Haiku*) printf '%s\n' 'Claude Sonnet 5.6 <claude-sonnet-5-6@local>' ;;
    Claude*Sonnet*) printf '%s\n' 'Claude Opus 5.6 <claude-opus-5-6@local>' ;;
    Claude*Opus*) printf '%s\n' 'Claude Fable 5.2 <claude-fable-5-2@local>' ;;
    GPT*Luna*|GPT*Terra*) printf '%s\n' 'GPT-6.2 Sol <gpt-6-2-sol@local>' ;;
    GPT*Sol*) printf '%s\n' "$AUTOMETTA_ASTRA_IDENTITY" ;;
  esac
}

# codex_local_model_for_identity <identity>
# The inverse of agent-whoami for the local route: a card's declared identity
# names the weights that role runs on. This is what lets the head and tail of a
# pipeline pair use different local models, which a per-role manifest key
# cannot express, both stages' workers being the same role. Prints nothing for
# an identity that names no local model, which is every cloud identity.
codex_local_model_for_identity() {
  case "$1" in
    *GPT-OSS\ 120B*|*gpt-oss-120b*)   printf 'gpt-oss:120b' ;;
    *GPT-OSS\ 20B*|*gpt-oss-20b*)     printf 'gpt-oss:20b' ;;
    *Llama\ 3.3\ 70B*|*llama-3-3-70b*) printf 'llama3.3:70b' ;;
    *Llama\ 4\ Scout*|*llama-4-scout*) printf 'llama4:scout' ;;
    *)                                 printf '' ;;
  esac
}

# codex_cloud_model_for_identity <identity>
# The cloud counterpart of codex_local_model_for_identity: a card's declared
# identity names the weights that role runs on the API/subscription route.
# Until this existed every codex identity dispatched to AUTOMETTA_MODEL_CODEX,
# so a card naming Luna ran Sol and the cost-log billed a T1 run at the T4 rate
# tier_for_identity read off the identity string. Prints the shared default for
# an identity that names no cloud model, which keeps every card written before
# this dispatching exactly as it did.
codex_cloud_model_for_identity() {
  case "$1" in
    *GPT-6.3\ Astra*|*gpt-6.3-astra*|*gpt-6-3-astra@local*) printf 'gpt-6.3-astra' ;;
    *GPT-6.2\ Astra*|*gpt-6.2-astra*|*gpt-6-2-astra@local*) printf 'gpt-6.2-astra' ;;
    *GPT-6.2\ Sol*|*gpt-6.2-sol*|*gpt-6-2-sol@local*) printf 'gpt-6.2-sol' ;;
    *GPT-6\ Astra*|*gpt-6-astra*)     printf 'gpt-6-astra' ;;
    *GPT-6.1\ Sol*|*gpt-6.1-sol*|*gpt-6-1-sol@local*) printf 'gpt-6.1-sol' ;;
    *GPT-6\ Sol*|*gpt-6-sol*)         printf 'gpt-6-sol' ;;
    *GPT-6\ Luna*|*gpt-6-luna*)       printf 'gpt-6-luna' ;;
    *GPT-5.6\ Sol*|*gpt-5.6-sol*)     printf 'gpt-5.6-sol' ;;
    *GPT-5.6\ Terra*|*gpt-5.6-terra*) printf 'gpt-5.6-terra' ;;
    *GPT-5.6\ Luna*|*gpt-5.6-luna*)   printf 'gpt-5.6-luna' ;;
    *)                                printf '%s' "$AUTOMETTA_MODEL_CODEX" ;;
  esac
}

# codex_local_model_for_role <worker|verifier> [repo-root]
# Resolve the Ollama model id a role dispatches to. Resolution order, most
# specific wins, mirroring resolve_codex_sandbox below:
#   1. AUTOMETTA_MODEL_CODEX_LOCAL_WORKER / _VERIFIER env override
#   2. the identity's own weights, via codex_local_model_for_identity
#   3. codex.local_model.<role> in <repo>/.autometta.local.yaml
#   4. AUTOMETTA_MODEL_CODEX_LOCAL (env, else the built-in default above)
# An unrecognised role gets the shared default rather than failing: a typo
# should cost a role its override, not cost the run its dispatch.
codex_local_model_for_role() {
  local role="$1" repo_root="${2:-}" identity="${3:-}"
  local env_override="" manifest="" model=""

  case "$role" in
    worker)   env_override="${AUTOMETTA_MODEL_CODEX_LOCAL_WORKER:-}" ;;
    verifier) env_override="${AUTOMETTA_MODEL_CODEX_LOCAL_VERIFIER:-}" ;;
    *)        printf '%s' "$AUTOMETTA_MODEL_CODEX_LOCAL"; return 0 ;;
  esac

  if [[ -n "$env_override" ]]; then
    printf '%s' "$env_override"
    return 0
  fi

  # A card that names its weights wins over the repo-wide per-role key: two
  # stages paired in a pipeline are both workers, so the role key alone cannot
  # give them different models.
  if [[ -n "$identity" ]]; then
    model="$(codex_local_model_for_identity "$identity")"
    if [[ -n "$model" ]]; then
      printf '%s' "$model"
      return 0
    fi
  fi

  manifest="$repo_root/.autometta.local.yaml"
  if [[ -n "$repo_root" && -f "$manifest" ]] && command -v yq >/dev/null 2>&1; then
    model="$(yq -r ".codex.local_model.${role} // \"\"" "$manifest" 2>/dev/null || true)"
  fi

  printf '%s' "${model:-$AUTOMETTA_MODEL_CODEX_LOCAL}"
}

# Both CLIs take the same effort vocabulary, so one card field serves both.
AUTOMETTA_EFFORT_LEVELS="low medium high xhigh max"

# Map a card's declared effort level to the CLI flags for a vendor family.
#
# Prints ONE argv element per line. A caller must never rely on word splitting
# to turn "--effort high" into two arguments: these scripts set IFS=$'\n\t',
# which has no space in it, so an unquoted expansion of a space-joined string
# stays a single argument and the CLI sees an option whose name contains a
# space. Use effort_argv_for_family below rather than reading this directly.
#
# Prints nothing when the card declares no effort, which leaves each CLI on its
# own default: `claude` on its built-in level, `codex` on model_reasoning_effort
# from ~/.codex/config.toml. That keeps every card written before this field
# existed dispatching exactly as it did.
#
# An unrecognised value also prints nothing rather than failing the dispatch: a
# typo should cost a stage its effort override, not its run, and defaulting down
# never silently promotes a cheap stage to max.
effort_flags_for_family() {
  local family="$1"
  local effort="$2"
  [[ -n "$effort" ]] || return 0
  case " $AUTOMETTA_EFFORT_LEVELS " in
    *" $effort "*) ;;
    *)
      printf 'models.sh: ignoring unknown effort level %s (valid: %s)\n' \
        "$effort" "$AUTOMETTA_EFFORT_LEVELS" >&2
      return 0
      ;;
  esac
  case "$family" in
    claude) printf -- '--effort\n%s\n' "$effort" ;;
    codex)  printf -- '-c\nmodel_reasoning_effort=%s\n' "$effort" ;;
  esac
}

# Build the effort argv for one dispatch into the global array
# AUTOMETTA_EFFORT_ARGV, empty when the card declares no usable effort.
#
# A global array is the return channel because a bash function cannot return
# one, and an array is the point: it survives any IFS and cannot silently
# re-collapse into a single argument the way an unquoted string can. Callers
# expand it as ${AUTOMETTA_EFFORT_ARGV[@]+"${AUTOMETTA_EFFORT_ARGV[@]}"} — the
# +alternate guard is needed because bash 3.2 (the system bash on macOS)
# treats "${arr[@]}" on an empty array as unbound under set -u.
effort_argv_for_family() {
  local family="$1"
  local effort="$2"
  local line
  AUTOMETTA_EFFORT_ARGV=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    AUTOMETTA_EFFORT_ARGV+=("$line")
  done < <(effort_flags_for_family "$family" "$effort")
}

# Map a worker/verifier identity string to the model ID it should run on.
# A canonical identity names its weights in the email slug, and for Claude the
# slug IS the API model id ("Claude Opus 5.5 <claude-opus-5-5@local>" runs
# claude-opus-5-5). Routing on the tier word alone ran a card that said Opus 5
# on whatever AUTOMETTA_MODEL_OPUS pointed at, so the commit credited one model
# and the work came from another. The tier defaults below serve only an
# identity with no Claude slug. Falls back to the sonnet alias when no tier
# matches.
claude_model_for_identity() {
  local identity="$1" slug=""
  if [[ "$identity" =~ \<(claude-[a-z0-9-]+)@local\> ]]; then
    slug="${BASH_REMATCH[1]}"
  fi
  if [[ -n "$slug" ]]; then
    printf '%s\n' "$slug"
  elif [[ "$identity" == *Sonnet* ]]; then
    printf '%s\n' "$AUTOMETTA_MODEL_SONNET"
  elif [[ "$identity" == *Fable* ]]; then
    printf '%s\n' "$AUTOMETTA_MODEL_FABLE"
  elif [[ "$identity" == *Opus* ]]; then
    printf '%s\n' "$AUTOMETTA_MODEL_OPUS"
  elif [[ "$identity" == *Haiku* ]]; then
    printf '%s\n' "$AUTOMETTA_MODEL_HAIKU"
  else
    printf 'sonnet\n'
  fi
}

# Resolve the codex sandbox for one dispatch, honouring a card's GUI need.
#
# A browser cannot start under seatbelt: Playwright's chromium, firefox and
# WebKit all abort in NSApplication init / _RegisterApplication because the
# sandbox denies WindowServer access. `headless: true` does not avoid it — the
# abort happens before any page loads. Verified 2026-08-14 on stage
# 33-markus-lyapunov-interaction, where all three browsers died in 38 seconds
# under --sandbox workspace-write.
#
# The launchd tick already runs in the gui/<uid> domain, so the GUI session is
# present and the sandbox is the only thing in the way. Claude roles are
# unsandboxed and need nothing; only codex roles have to opt out.
#
# So a card that drives a browser, screenshots, or otherwise needs the window
# server declares `- **Requires GUI:** true` and its codex roles run
# unsandboxed. Declare it only when the acceptance criteria genuinely need a
# browser: it hands that agent full machine access.
# A run worktree gets its state/ as a symlink to the subscriber's real state
# dir (tick.sh ensure_run_worktree), so every role shares one set of envelopes,
# logs and budget rather than a per-worktree copy. That target sits outside the
# worktree, and codex's workspace-write sandbox makes only the -C root writable.
# So a sandboxed codex role can read its card but cannot write the handoff or
# verifier envelope that the loop uses as its sole completion signal.
#
# The failure is silent in the worst way: the role does the work, reports its
# verdict in prose, and exits clean. tick.sh sees no artefact, reads that as a
# failed attempt, and burns a retry. Three of those stall the stage and discard
# the work. Stage 31 passed verification three times this way and lost 8.8M
# tokens of merged-nowhere output before the cause was found.
#
# --add-dir widens the sandbox to the symlink's real target and nothing else.
# Emitting the resolved physical path matters: codex resolves the symlink when
# it checks a write, so naming the worktree-relative path would not help.
codex_state_argv_for_repo() {
  local repo_root="$1"
  local state_dir
  AUTOMETTA_CODEX_STATE_ARGV=()
  state_dir="$(cd "$repo_root/state" 2>/dev/null && pwd -P)" || return 0
  [[ -n "$state_dir" ]] || return 0
  AUTOMETTA_CODEX_STATE_ARGV=(--add-dir "$state_dir")
}

# claude with no MCP configuration of its own loads the operator's user-level
# servers: tool definitions in every prompt's context, a process per server
# per dispatch, and access no card asked for. Card 120's surfacing incident
# was a stage 75 worker whose only child process was an Obsidian vault MCP
# server. Every claude dispatch therefore pins its own MCP config explicitly
# rather than inheriting whatever the operator's machine happens to have
# configured.
#
# Resolution order:
#   1. dispatch.claude.mcp_config in <repo>/.autometta.local.yaml, used as-is.
#   2. default: an empty server list, written to the repo's state/ scratch
#      area (state/mcp-config-empty.json) and reused across dispatches.
#
# --strict-mcp-config makes --mcp-config authoritative rather than additive,
# so the operator's project/user-level servers never merge in underneath it.
#
# Claude in Chrome is not an MCP server in that file: a headless `claude -p`
# gets its browser tools only from --chrome, even with
# claudeInChromeDefaultEnabled set (probed 2026-09-27: no chrome tools without
# the flag, the full set with it). A card that declares Requires GUI in a repo
# whose manifest sets dispatch.claude.chrome: true gets the flag; every other
# dispatch stays browserless. The browser still has to be running and paired.
claude_mcp_config_argv_for_repo() {
  local repo_root="$1"
  local requires_gui="${2:-}"
  local manifest="$repo_root/.autometta.local.yaml"
  local mcp_config="" chrome=""
  AUTOMETTA_CLAUDE_MCP_ARGV=()

  if [[ -f "$manifest" ]] && command -v yq >/dev/null 2>&1; then
    mcp_config="$(yq -r '.dispatch.claude.mcp_config // ""' "$manifest" 2>/dev/null || true)"
    chrome="$(yq -r '.dispatch.claude.chrome // ""' "$manifest" 2>/dev/null || true)"
  fi

  if [[ -z "$mcp_config" ]]; then
    mcp_config="$repo_root/state/mcp-config-empty.json"
    mkdir -p "$repo_root/state"
    printf '{"mcpServers":{}}\n' >"$mcp_config"
  fi

  AUTOMETTA_CLAUDE_MCP_ARGV=(--strict-mcp-config --mcp-config "$mcp_config")

  case "$requires_gui" in
    true|True|TRUE|yes|1) ;;
    *) return 0 ;;
  esac
  [[ "$chrome" == "true" ]] && AUTOMETTA_CLAUDE_MCP_ARGV+=(--chrome)
  return 0
}

claude_role_settings() {
  export CLAUDE_CODE_DISABLE_ADVISOR_TOOL=1
  export CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY=1
  AUTOMETTA_CLAUDE_SETTINGS_ARGV=(
    --pass CLAUDE_CODE_DISABLE_ADVISOR_TOOL
    --pass CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY
  )
  printf '%s\n' 'claude-role settings: advisor=off tool-calls=one-at-a-time' >&2
}

# Claude in Chrome needs the claude.ai login, and a setup-token session
# silently has none: with CLAUDE_CODE_OAUTH_TOKEN set, `claude -p --chrome`
# exposes zero browser tools (probed 2026-09-27; 22 on the keychain login,
# including from launchd through op-fetch). A --chrome dispatch therefore
# drops the token pair and authenticates from the keychain login instead.
# Operator-approved for opted-in GUI cards only; every other claude dispatch
# keeps the pinned token. Call after claude_mcp_config_argv_for_repo.
claude_dispatch_auth_pairs() {
  local auth_pairs="$1" pair
  local has_chrome=false
  for pair in ${AUTOMETTA_CLAUDE_MCP_ARGV[@]+"${AUTOMETTA_CLAUDE_MCP_ARGV[@]}"}; do
    [[ "$pair" == "--chrome" ]] && has_chrome=true
  done
  if [[ "$has_chrome" != "true" ]]; then
    printf '%s' "$auth_pairs"
    return 0
  fi
  printf '%s\n' "$auth_pairs" | grep -v '^CLAUDE_CODE_OAUTH_TOKEN=' || true
}

# Codex's workspace-write sandbox denies network to every model-generated
# shell command. That is the right default: a worker editing files has no
# business reaching the internet, and the loopback denial is what stopped a
# sandboxed role dialling ollama. But a stage whose deliverable is itself an
# agent session cannot run at all under it -- card 23's SDK experiment died on
# "API Error: Unable to connect to API (FailedToOpenSocket)" before its Bash
# tool ever executed, on both of its synthetic stages.
#
# A card declares `- **Requires network:** true` to lift it. This is
# deliberately not the same grant as Requires GUI: that one drops to
# danger-full-access and hands the agent the whole machine, where this keeps
# workspace-write's filesystem confinement and opens only the socket. Measured
# on 2026-09-01 with codex-cli 0.150.1: a sandboxed `curl https://example.com`
# returns exit 6 "Could not resolve host" without it and HTTP 200 with it.
#
# Emits nothing under danger-full-access, which already has network, and
# nothing for a card that does not ask.
# A headless dispatch has nobody to answer an approval prompt.
#
# `codex exec` is the non-interactive entry point, but the approval policy
# still comes from config, and there is no `--ask-for-approval` flag on exec
# to override it. A host whose ~/.codex/config.toml carries the interactive
# default (`approval_policy = "on-request"`) therefore hits a request no one
# can answer: the run does not fail, it sits there. What reaches the log is
# `codex_core::tools::router: error=timed out negotiating with the code-mode
# host`, repeated, which reads like a broken helper process and is in fact a
# silent permission prompt. Observed 2026-09-06 on codex-cli 0.150.1, where
# it cost a verifier dispatch that read no files and correctly declined to
# write a verdict.
#
# So every dispatch pins the policy explicitly rather than inheriting the
# operator's. This is the Codex twin of the `claude -p
# --dangerously-skip-permissions` requirement in lessons.md gotcha 7.
#
# The sandbox is deliberately untouched.
# `--dangerously-bypass-approvals-and-sandbox` would also stop the prompt and
# must never be used here: the sandbox is the role boundary that makes worker
# self-verification structurally impossible, and dropping it to silence a
# prompt would trade the repo's load-bearing property for a config default.
# Under `never` a command that would need escalation simply fails inside the
# sandbox, which is the correct outcome for a role that was never meant to
# have it.
#
# Ignore personal and project rules so commands face the same sandbox
# restrictions as card-test's replay, regardless of the host's rules files.
# AUTOMETTA_CODEX_APPROVAL_POLICY overrides the value for an operator who
# needs a different one; set it to empty to omit the approval override.
codex_approval_argv() {
  AUTOMETTA_CODEX_APPROVAL_ARGV=(--ignore-rules)
  local policy="${AUTOMETTA_CODEX_APPROVAL_POLICY-never}"
  [[ -n "$policy" ]] || return 0
  AUTOMETTA_CODEX_APPROVAL_ARGV+=(-c "approval_policy=\"$policy\"")
}

codex_network_argv_for_card() {
  local requires_network="$1"
  local codex_sandbox="$2"
  AUTOMETTA_CODEX_NETWORK_ARGV=()
  [[ "$codex_sandbox" == "workspace-write" ]] || return 0
  case "$requires_network" in
    true|True|TRUE|yes|1)
      AUTOMETTA_CODEX_NETWORK_ARGV=(-c sandbox_workspace_write.network_access=true)
      ;;
  esac
}

# workspace-write confines writes to the workspace, so an agent session
# spawned inside a dispatched role cannot create the per-session directory
# Claude Code wants under $HOME. Card 98's SDK worker died on
# `EPERM ... mkdir '~/.claude/session-env/<session-id>'`, and card 23's before
# it.
#
# A card declares `- **Requires agent home:** true` to add that one directory
# to the sandbox's writable set, through the same --add-dir mechanism the
# shared state dir already uses.
#
# Measured on 2026-09-01, codex-cli 0.150.1, both runs under workspace-write:
#
#           without --add-dir            with --add-dir
#   read    READABLE                     READABLE
#   mkdir   Operation not permitted      MKDIR_OK
#
# Reads of $HOME are already permitted, so this grants no new sight of
# ~/.claude/.credentials.json: a sandboxed role could always read it. What it
# adds is write access, and only to that directory.
#
# The grant is <agent home>/session-env, not the whole agent home: its
# settings.json hooks run in every later Claude session and its CLAUDE.md
# steers the stage's own Claude verifier, so writing either is code execution
# and verifier steering outside the sandbox.
#
# Emits nothing under danger-full-access, which can already write anywhere, and
# nothing for a card that does not ask.
codex_agent_home_argv_for_card() {
  local requires_agent_home="$1"
  local codex_sandbox="$2"
  AUTOMETTA_CODEX_AGENT_HOME_ARGV=()
  [[ "$codex_sandbox" == "workspace-write" ]] || return 0
  case "$requires_agent_home" in
    true|True|TRUE|yes|1)
      local agent_home="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
      [[ -d "$agent_home" ]] || return 0
      local session_env="$agent_home/session-env"
      mkdir -p "$session_env" || return 0
      AUTOMETTA_CODEX_AGENT_HOME_ARGV=(--add-dir "$session_env")
      ;;
  esac
}

resolve_codex_sandbox_for_card() {
  local decision
  decision="$(resolve_codex_sandbox_decision "$1" "$2")"
  printf '%s\n' "${decision%% *}"
}

# Resolve the codex CLI sandbox mode for dispatches into a repo. The default
# (workspace-write) exposes no Metal/GPU device on macOS, so repos whose
# acceptance criteria require GPU work (Metal renderers, CUDA, etc.) can widen
# it.
resolve_codex_sandbox() {
  resolve_codex_sandbox_for_card "$1" ""
}

# Print the mode and its source. Only the single Codex verifier CLI path
# supplies the third argument. A manifest we cannot read may restrict it.
resolve_codex_sandbox_decision() {
  local repo_root="$1"
  local requires_gui="$2" requires_host_access="${3:-}"
  local manifest="$repo_root/.autometta.local.yaml"
  local mode="" source=default

  case "$requires_gui" in
    true|True|TRUE|yes|1)
      printf 'danger-full-access gui\n'
      return 0
      ;;
  esac

  if [[ -n "${AUTOMETTA_CODEX_SANDBOX:-}" ]]; then
    mode="${AUTOMETTA_CODEX_SANDBOX}"
    source=env
  elif [[ -f "$manifest" ]]; then
    # Preserve the existing manifest resolution for dispatches without a
    # host access request. The grant must distinguish absent from unreadable.
    if [[ "$requires_host_access" != verifier ]]; then
      if command -v yq >/dev/null 2>&1; then
        mode="$(yq -r '.codex.sandbox // ""' "$manifest" 2>/dev/null || true)"
      fi
    elif [[ ! -r "$manifest" ]] || ! command -v yq >/dev/null 2>&1 \
      || ! mode="$(yq -r '.codex.sandbox | select(. != null)' "$manifest" 2>/dev/null)"; then
      mode=workspace-write
    fi
    [[ -z "$mode" ]] || source=manifest
  fi

  if [[ -z "$mode" && "$requires_host_access" == verifier ]]; then
    printf 'danger-full-access host-access\n'
    return 0
  fi

  case "$mode" in
    read-only|workspace-write|danger-full-access) ;;
    "")
      mode=workspace-write
      ;;
    *)
      printf 'codex-sandbox: invalid mode %s; using workspace-write\n' "$mode" >&2
      mode=workspace-write
      ;;
  esac
  printf '%s %s\n' "$mode" "$source"
}

# codex_local_preflight: fail closed, before spawning anything, when the
# codex `local` auth route cannot actually serve the requested Ollama model.
#
# A dispatch that only discovers a missing model or a dead server after codex
# has already negotiated with Ollama burns a worker or verifier attempt on
# infrastructure rather than on the stage, the same cost the sibling-CODEX_HOME
# gate exists to avoid for api mode. No daemon management here: this checks
# and reports, it never runs `ollama serve`.
#
# Prints nothing on success (return 0). On failure, prints one line naming the
# missing piece to stderr and returns 1; the caller must not spawn.
codex_local_preflight() {
  local model="$1"
  if ! command -v ollama >/dev/null 2>&1; then
    printf 'codex-local: ollama not found on PATH; install it or set auth.codex.mode to subscription/api\n' >&2
    return 1
  fi
  local listing
  if ! listing="$(ollama list 2>&1)"; then
    printf 'codex-local: ollama is not serving locally (ollama list failed); start it with '\''ollama serve'\'' before dispatching, not from an autometta spawn script\n' >&2
    return 1
  fi
  if ! printf '%s\n' "$listing" | awk '{print $1}' | grep -qxF "$model"; then
    printf 'codex-local: model %s is not pulled; run '\''ollama pull %s'\'' before dispatching\n' "$model" "$model" >&2
    return 1
  fi
  # Pulled is not the same as usable. codex exec --oss refuses any model
  # without reasoning support, dying mid-run with `"<model>" does not support
  # thinking` after the stage is already marked in_progress, which spends a
  # worker attempt on a fact knowable before the spawn. `ollama show` reports
  # the capability locally and for free, so ask it.
  #
  # Deliberately fail-open on an unreadable capability block: a future ollama
  # that renames or drops the section must not ground every local dispatch. The
  # cost of guessing wrong here is one failed attempt, the same as before this
  # check existed; the cost of a false negative is a route that cannot run at
  # all.
  local capabilities
  if capabilities="$(ollama show "$model" 2>/dev/null)" \
     && printf '%s\n' "$capabilities" | grep -qiE '^[[:space:]]*capabilities[[:space:]]*$'; then
    if ! printf '%s\n' "$capabilities" | grep -qiE '^[[:space:]]*thinking[[:space:]]*$'; then
      printf 'codex-local: model %s is pulled but has no thinking capability, which codex exec --oss requires; pick a model whose `ollama show` lists thinking (the gpt-oss family does) or set auth.codex.mode to subscription/api\n' "$model" >&2
      return 1
    fi
  fi
  return 0
}

# The Claude verifier's three surfaces, and the credential each one accepts.
#
# "SDK" named two different products for a day and cost a fleet-wide outage.
# They are both valid; what is not valid is crossing a surface with the other's
# credential:
#
#   surface     package             ANTHROPIC_API_KEY   CLAUDE_CODE_OAUTH_TOKEN
#   cli         the `claude` binary        yes                    yes
#   api-sdk     anthropic                  yes                    NO
#   agent-sdk   claude-agent-sdk           yes                    yes
#
# api-sdk calls the raw Messages API, which does not accept a Claude Code
# subscription token: measured 2026-09-01, a max_tokens=4 request returned 429
# rate_limit_error on the OAuth token and 200 on the API key, same model and
# minute. agent-sdk is Claude Code as a library, so it takes the subscription
# token the way the CLI does, and scripts/verify-sdk-agent.py is the
# entrypoint that targets it, so declaring it dispatches that script rather
# than being refused.
#
# `sdk` is the legacy spelling of `api-sdk`. It is what every existing manifest
# says and it keeps working; new config should name the surface it means.
claude_surface_for_transport() {
  case "$1" in
    sdk|api-sdk) printf 'api-sdk\n' ;;
    agent-sdk)   printf 'agent-sdk\n' ;;
    cli)         printf 'cli\n' ;;
    *)           printf 'unknown\n' ;;
  esac
}

# claude_entrypoint_for_surface <surface>
# The script that implements one claude verifier surface, kept next to the
# surface-to-credential matrix above so there is one source of truth for both
# what a surface is and what runs it. spawn-verifier.sh dispatches through
# this rather than hard-coding a script name per transport branch. Prints
# nothing for `cli` (the `claude` binary itself, not a script this repo
# ships) or an unrecognised surface.
claude_entrypoint_for_surface() {
  case "$1" in
    api-sdk)   printf 'verify-sdk.py\n' ;;
    agent-sdk) printf 'verify-sdk-agent.py\n' ;;
    *)         printf '\n' ;;
  esac
}

# claude_route_refusal <surface> <auth_pairs>
# Print why this surface cannot run on this credential, or nothing when it can.
# Exit 0 when the pairing is refused, 1 when it is fine, so the caller reads it
# as "if a refusal was printed".
claude_route_refusal() {
  local surface="$1" auth_pairs="${2:-}"
  local has_key=false has_oauth=false
  [[ "$auth_pairs" == *ANTHROPIC_API_KEY* ]] && has_key=true
  [[ "$auth_pairs" == *CLAUDE_CODE_OAUTH_TOKEN* ]] && has_oauth=true

  case "$surface" in
    api-sdk)
      if [[ "$has_key" == false && "$has_oauth" == true ]]; then
        printf 'the api-sdk calls the raw Messages API, which does not accept a subscription OAuth token; set auth.claude.mode=api or use the cli\n'
        return 0
      fi
      ;;
    unknown)
      printf 'unrecognised transport; expected cli, api-sdk (legacy: sdk) or agent-sdk\n'
      return 0
      ;;
  esac
  return 1
}

# claude_route_guard <family> <transport> <provenance> <auth_pairs>
# Print the resolution, downgraded to the cli when the surface cannot run on
# the credential this route carries. A surface and its credential are one
# route: models.sh holds the matrix, this is the only place a resolution is
# allowed to cross it, and it refuses rather than dispatching into a failure
# an operator then has to diagnose from a provider error code.
#
# Applied to every provenance on purpose. An explicit `transport: sdk` in a
# manifest is a statement of preference, not a licence to mix -- the manifest
# that had it plus auth.claude.mode: subscription is exactly what dispatched
# into an instant 429 on every subscriber for a day.
claude_route_guard() {
  local family="$1" transport="$2" provenance="$3" auth_pairs="${4:-}"
  if [[ "$family" != claude ]]; then
    printf '%s %s\n' "$transport" "$provenance"
    return 0
  fi
  local surface refusal
  surface="$(claude_surface_for_transport "$transport")"
  if refusal="$(claude_route_refusal "$surface" "$auth_pairs")"; then
    printf 'cli route-guard %s\n' "$refusal"
    return 0
  fi
  printf '%s %s\n' "$transport" "$provenance"
}
