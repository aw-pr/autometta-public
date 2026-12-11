#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# auth.sh: backs `autometta auth status` and `autometta auth check`.
# Aligned to the auth-route-security skill — surfaces routes and resolves
# refs through op-fetch / op-refs.sh, never reads raw keys here.
#
# Subcommands:
#   status            Per-family table: mode + redacted ref source.
#   check <family> [--role worker|verifier]
#                     Verify the route plumbing without spending a token:
#                     subscription -> "subscription (no key fetch)"
#                     api          -> resolves the ref via op-fetch --print
#                                      and reports whether resolution succeeded.
#                     local        -> codex only; runs the same ollama/model
#                                      preflight the spawn scripts fail closed
#                                      on, no key involved.

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=resolve-root.sh
. "$script_dir/resolve-root.sh"
# Self root, not the resolved root: op-refs.sh sits beside this script in its own tree.
autometta_root="$(autometta_self_root "$script_dir")"
repo_root="${REPO_ROOT:-$PWD}"
manifest="$repo_root/.autometta.local.yaml"

usage() {
  cat <<'USAGE'
Usage:
  autometta auth status
  autometta auth check <family> [--role worker|verifier]

  family: codex | claude
USAGE
  exit 1
}

source_op_refs() {
  if [[ -f "$autometta_root/op-refs.sh" ]]; then
    # shellcheck source=/dev/null
    source "$autometta_root/op-refs.sh"
  fi
}

ref_var_for() {
  case "$1" in
    codex)  printf 'OP_REF_OPENAI_API_KEY' ;;
    claude) printf 'OP_REF_ANTHROPIC_API_KEY' ;;
    *) return 1 ;;
  esac
}

env_var_for() {
  case "$1" in
    codex)  printf 'OPENAI_API_KEY' ;;
    claude) printf 'ANTHROPIC_API_KEY' ;;
    *) return 1 ;;
  esac
}

resolve_mode() {
  REPO_ROOT="$repo_root" "$script_dir/auth-route.sh" "$@" --print-mode-source
}

cmd_status() {
  source_op_refs
  printf 'Auth routes for repo: %s\n' "$repo_root"
  printf 'Manifest: %s\n' "$([[ -f $manifest ]] && printf '%s' "$manifest" || printf '(none)')"
  # Where the local override actually lives (mirror op-refs.sh resolution).
  local local_refs=""
  local xdg_candidate="${XDG_CONFIG_HOME:-$HOME/.config}/autometta/op-refs.local.sh"
  if [[ -n "${AUTOMETTA_LOCAL_REFS:-}" && -f "${AUTOMETTA_LOCAL_REFS}" ]]; then
    local_refs="$AUTOMETTA_LOCAL_REFS (AUTOMETTA_LOCAL_REFS)"
  elif [[ -f "$xdg_candidate" ]]; then
    local_refs="$xdg_candidate"
  elif [[ -f "$autometta_root/op-refs.local.sh" ]]; then
    local_refs="$autometta_root/op-refs.local.sh (script dir)"
  fi
  if [[ -n "$local_refs" ]]; then
    printf 'op-refs:  %s\n' "$autometta_root/op-refs.sh"
    printf '          + local override: %s\n' "$local_refs"
  else
    printf 'op-refs:  %s (placeholders only; no local override found)\n' "$autometta_root/op-refs.sh"
  fi
  printf 'op-fetch: %s\n' "$(command -v op-fetch || printf 'MISSING (api mode will fail)')"
  local codex_home="${AUTOMETTA_CODEX_HOME:-$HOME/.codex-api-only}"
  if [[ -f "$codex_home/auth.json" ]]; then
    local sibling_mode
    sibling_mode="$(jq -r '.auth_mode // "?"' "$codex_home/auth.json" 2>/dev/null || echo '?')"
    printf 'codex-api home: %s (auth_mode: %s)\n' "$codex_home" "$sibling_mode"
  else
    printf 'codex-api home: %s (NOT initialised — codex api dispatches will fail until set up)\n' "$codex_home"
  fi
  printf '\n'
  printf '%-7s  %-13s  %-10s  %s\n' "Family" "Mode" "Provenance" "Ref / status"
  printf '%-7s  %-13s  %-10s  %s\n' "------" "-------------" "----------" "-------------"
  for family in codex claude; do
    local result mode provenance
    if ! result="$(resolve_mode "$family")"; then
      printf '%-7s  %-13s  %-10s  %s\n' "$family" "invalid" "-" "-"
      continue
    fi
    IFS=$'\t' read -r mode provenance <<<"$result"
    provenance="${provenance%%:*}"
    local ref_status
    if [[ "$mode" == "subscription" ]]; then
      ref_status="-"
    elif [[ "$mode" == "local" ]]; then
      ref_status="- (no key; run 'autometta auth check $family' to verify ollama)"
    else
      local ref_var
      ref_var="$(ref_var_for "$family")"
      local ref_value="${!ref_var:-}"
      if [[ -z "$ref_value" ]]; then
        ref_status="$ref_var unset"
      elif [[ "$ref_value" == op://YOUR_VAULT/* ]]; then
        ref_status="$ref_var = placeholder (set op-refs.local.sh)"
      else
        ref_status="$ref_var set (op:// redacted)"
      fi
    fi
    printf '%-7s  %-13s  %-10s  %s\n' "$family" "$mode" "$provenance" "$ref_status"
  done
}

cmd_check() {
  [[ $# -ge 1 ]] || usage
  local family="$1" role=""
  local -a route_args=( "$family" )
  shift
  if (( $# > 0 )); then
    [[ $# -eq 2 && "$1" == "--role" ]] || usage
    case "$2" in worker|verifier) role="$2" ;; *) usage ;; esac
    route_args+=( --role "$role" )
  fi
  local env_var
  if ! env_var="$(env_var_for "$family")"; then
    usage
  fi

  local result mode provenance label="$family${role:+/$role}"
  if ! source_op_refs >/dev/null 2>&1; then
    printf 'FAIL          %s  could not load the op-refs configuration\n' "$label" >&2
    return 1
  fi
  if ! result="$(resolve_mode "${route_args[@]}" 2>&1)"; then
    printf 'FAIL          %s  %s\n' "$label" "$result" >&2
    return 1
  fi
  IFS=$'\t' read -r mode provenance <<<"$result"

  if [[ "$mode" == "subscription" ]]; then
    printf 'subscription  %s  (no key fetch; op-fetch will sanitise env)\n' "$label"
    return 0
  fi

  if [[ "$mode" == "local" ]]; then
    # shellcheck source=./models.sh
    source "$script_dir/models.sh"
    local seat role_model preflight_msg
    local -a seats=( worker verifier ) checked=()
    [[ -z "$role" ]] || seats=( "$role" )
    for seat in "${seats[@]}"; do
      # Tick supplies the card identity because it can select local weights.
      preflight_msg=""
      if ! role_model="$(codex_local_model_for_role "$seat" "$repo_root" "${AUTOMETTA_AUTH_CHECK_IDENTITY:-}" 2>/dev/null)" ||
         ! preflight_msg="$(codex_local_preflight "$role_model" 2>&1)"; then
        if [[ -z "$role" && -n "$preflight_msg" ]]; then
          printf 'FAIL          %s  %s (%s role)\n' "$family" "$preflight_msg" "$seat" >&2
          return 1
        fi
        printf 'FAIL          %s/%s  %s: local Ollama preflight failed (check Ollama, model availability and thinking support)\n' \
          "$family" "$seat" "$provenance" >&2
        return 1
      fi
      checked+=( "$role_model" )
    done
    if [[ -n "$role" || "${checked[0]}" == "${checked[1]}" ]]; then
      printf 'PASS          %s  local -> ollama serving %s (no key fetch)\n' \
        "$label" "${checked[0]}"
    else
      printf 'PASS          %s  local -> ollama serving worker=%s, verifier=%s (no key fetch)\n' \
        "$family" "${checked[0]}" "${checked[1]}"
    fi
    return 0
  fi

  local ref_var ref_value
  ref_var="$(ref_var_for "$family")"
  ref_value="${!ref_var:-}"
  if [[ -z "$ref_value" || "$ref_value" == op://YOUR_VAULT/* ]]; then
    printf 'FAIL          %s  %s: %s unset or placeholder (set op-refs.local.sh)\n' "$label" "$provenance" "$ref_var" >&2
    return 1
  fi
  if ! command -v op-fetch >/dev/null 2>&1; then
    printf 'FAIL          %s  %s: op-fetch not on PATH (api mode requires it)\n' "$label" "$provenance" >&2
    return 1
  fi
  # op-fetch --print resolves via the service-account token; if that succeeds,
  # the dispatch path will too. Only report whether resolution succeeded.
  local resolved
  if ! resolved="$(op-fetch --print "$ref_value" 2>/dev/null)" || [[ -z "$resolved" ]]; then
    printf 'FAIL          %s  %s: op-fetch could not resolve %s (check the helper, ref and service account)\n' \
      "$label" "$provenance" "$ref_var" >&2
    return 1
  fi
  # For codex+api, an OPENAI_API_KEY env var alone is not enough — codex
  # prefers ~/.codex/auth.json over the env. Confirm a sibling CODEX_HOME
  # with auth_mode: apikey exists.
  if [[ "$family" == "codex" ]]; then
    local codex_home="${AUTOMETTA_CODEX_HOME:-$HOME/.codex-api-only}"
    if [[ ! -f "$codex_home/auth.json" ]]; then
      printf 'FAIL          %s  %s: sibling CODEX_HOME is missing auth.json\n' \
        "$label" "$provenance" >&2
      if [[ -z "$role" ]]; then
        printf '              sibling CODEX_HOME: %q\n' "$codex_home" >&2
        printf '              one-time setup: see docs/setup.md, section 7 (Codex API mode)\n' >&2
      fi
      return 1
    fi
    local sibling_mode
    sibling_mode="$(jq -r '.auth_mode // "?"' "$codex_home/auth.json" 2>/dev/null || echo '?')"
    if [[ "$sibling_mode" != "apikey" ]]; then
      case "$sibling_mode" in
        chatgpt) ;;
        *) sibling_mode=unknown ;;
      esac
      printf 'FAIL          %s  %s: sibling CODEX_HOME has auth_mode=%s (need apikey)\n' \
        "$label" "$provenance" "$sibling_mode" >&2
      return 1
    fi
  fi
  if [[ -z "$role" ]]; then
    printf 'PASS          %s  %s -> **** (env %s)\n' "$family" "$ref_var" "$env_var"
  else
    printf 'PASS          %s  api (%s resolved for %s)\n' "$label" "$ref_var" "$env_var"
  fi
}

[[ $# -ge 1 ]] || usage
sub="$1"
shift
case "$sub" in
  status) cmd_status "$@" ;;
  check)  cmd_check "$@" ;;
  -h|--help|help) usage ;;
  *) printf 'unknown subcommand: %s\n' "$sub" >&2; usage ;;
esac
