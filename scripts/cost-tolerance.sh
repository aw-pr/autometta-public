#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

usage() {
  printf 'Usage: autometta cost-tolerance show [REPO] [--json]\n' >&2
  exit 2
}

[[ "${1:-}" == show ]] || usage
shift
repo=""
format=table
for arg in "$@"; do
  case "$arg" in
    --json)
      [[ "$format" == table ]] || usage
      format=json
      ;;
    -*|'') usage ;;
    *)
      [[ -z "$repo" ]] || usage
      repo="$arg"
      ;;
  esac
done

script_dir="$(CDPATH= cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./budget.sh
source "$script_dir/budget.sh"

setting=high
setting_source=default
setting_field=cost_tolerance
if [[ -n "${AUTOMETTA_COST_TOLERANCE:-}" ]]; then
  setting="$AUTOMETTA_COST_TOLERANCE"
  setting_source=env
  setting_field=AUTOMETTA_COST_TOLERANCE
else
  config_file="$(autometta_controller_home)/config.yaml"
  if [[ -f "$config_file" ]]; then
    setting_line="$(sed -n '/^cost_tolerance:/{p;q;}' "$config_file")"
    if [[ -n "$setting_line" ]]; then
      setting_source=config
      # A hash inside a quoted value is part of the value.
      setting="$(sed -E \
        -e "s/^([[:space:]]*(\"[^\"]*\"|'[^']*'))[[:space:]]+#.*/\\1/" \
        -e "/^[[:space:]]*['\"]/!s/[[:space:]]+#.*//" \
        -e 's/^[[:space:]]+//; s/[[:space:]]+$//' \
        -e "s/^(\"(.*)\"|'(.*)')$/\\2\\3/" <<< "${setting_line#cost_tolerance:}")"
    fi
  fi
fi

case "$setting" in
  low|medium|high) ;;
  *)
    printf 'cost-tolerance: invalid %s value <%s> (expected low, medium or high)\n' \
      "$setting_field" "$setting" >&2
    exit 2
    ;;
esac

budget_caps='{}'
token_cap=""
token_source=""
if [[ -n "$repo" ]]; then
  repo_root="$(CDPATH= cd -- "$repo" && pwd -P)" || exit 2
  budget_path="$(budget_file "$repo_root")"
  if [[ -e "$budget_path" || -L "$budget_path" ]]; then
    if ! [[ -f "$budget_path" ]] || ! budget_caps="$(python3 - "$budget_path" 2>/dev/null <<'PY'
import json
import sys


def reject_non_json(value):
    raise ValueError(f"Invalid JSON literal {value}")


with open(sys.argv[1], encoding="utf-8") as budget_file:
    budget = json.load(budget_file, parse_constant=reject_non_json)
if not isinstance(budget, dict):
    sys.exit(1)
print(json.dumps({key: budget.get(key) for key in ("clock_tick_cap", "consecutive_failure_cap")}))
PY
    )"; then
      printf 'cost-tolerance: %s must be a readable JSON object\n' "$budget_path" >&2
      exit 1
    fi
  fi
  resolution="$(_budget_resolve_token_cap "$repo_root" --read-only)"
  IFS=' ' read -r token_cap token_source <<< "$resolution"
fi

report="$(jq --arg setting "$setting" --arg setting_source "$setting_source" \
  --arg token_cap "$token_cap" --arg token_source "$token_source" \
  --argjson budget_caps "$budget_caps" '
  ($token_cap | if . == "" then null else tonumber end) as $cap
  | ($budget_caps + {token_cap_total: $cap}) as $caps
  | {
    version,
    setting: $setting,
    setting_source: $setting_source,
    values: (.values | with_entries(
      .key as $key
      | .value = {
        profile: .value[$setting],
        in_force: $caps[$key],
        in_force_source: (if $caps[$key] == null then null
                          elif $key == "token_cap_total" then $token_source
                          else "repo" end),
        wired: false
      }
    ))
  }
' "$script_dir/lib/cost-tolerance-profiles.json")"

if [[ "$format" == json ]]; then
  printf '%s\n' "$report"
else
  printf 'Cost tolerance is %s (%s)\n\n' "$setting" "$setting_source"
  jq -r '
    ["Key", "Profile", "In force", "Source"],
    (.values | to_entries[] |
      [.key, .value.profile, (.value.in_force | tostring), (.value.in_force_source | tostring)])
    | @tsv
  ' <<< "$report" | awk -F '\t' '{printf "%-24s  %10s  %10s  %s\n", $1, $2, $3, $4}'
fi
