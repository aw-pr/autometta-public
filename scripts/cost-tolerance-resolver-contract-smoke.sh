#!/usr/bin/env bash
# Contract test for stage-cards/257-cost-tolerance-resolver.md.
# Run one case by passing its name; no argument runs them all.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
case_name=setup
fail() {
  local message="${1:-}"
  printf 'FAIL: 257-cost-tolerance-resolver: %s: %s\n' "$case_name" "${message//$'\n'/ }" >&2
  exit 1
}
unset AUTOMETTA_COST_TOLERANCE AUTOMETTA_HOST_TOKEN_CAP AUTOMETTA_TOKEN_CAP_FLOOR AUTOMETTA_CONTROLLER_MANDATE
command -v jq >/dev/null 2>&1 || fail "jq is required"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/257-cost-tolerance-resolver.md
script="$root/scripts/cost-tolerance.sh"
profiles_file="$root/scripts/lib/cost-tolerance-profiles.json"
launcher="$root/bin/autometta"
home_count=0

profile_rows='token_cap_total 20000000 40000000 90000000
clock_tick_cap 200 400 800
consecutive_failure_cap 2 3 5
worker_attempts 2 4 10
verifier_attempt_cap 2 3 3
fix_rounds 1 2 4
loop_allowance_multiple 1 2 3
referee_auto_starts 0 1 2
worker_wall_minutes 20 35 60
verifier_wall_minutes 15 25 45
referee_wall_minutes 20 30 45
claude_reserve_percent 25 20 5
codex_admit_percent 85 100 100
pace_action hold hold observe
unattended_hours 2 6 12
metered_topup_auto_usd 0 0 0'

# expected_profile <column 1|2|3>: the literal table above as one JSON object.
expected_profile() {
  printf '%s\n' "$profile_rows" | jq -Rn --argjson col "$1" \
    '[inputs | split(" ") | {key: .[0], value: (.[$col] | (tonumber? // .))}] | from_entries'
}

new_home() {
  home_count=$(( home_count + 1 ))
  AUTOMETTA_HOME="$tmp/home.$home_count"
  PHAT_CONTROLLER_HOME="$AUTOMETTA_HOME"
  export AUTOMETTA_HOME PHAT_CONTROLLER_HOME
  mkdir -p "$AUTOMETTA_HOME"
}

write_config() {
  printf '%s\n' "$@" > "$AUTOMETTA_HOME/config.yaml"
}

# make_repo <name> <budget json>: sets REPO.
make_repo() {
  REPO="$tmp/$1"
  mkdir -p "$REPO/state"
  printf '%s\n' "$2" > "$REPO/state/budget.json"
}

# run_show <env value, or - for unset> [show arguments...]
run_show() {
  local envval="$1"
  shift
  [[ -x "$script" ]] || fail "scripts/cost-tolerance.sh is missing or not executable"
  local -a envcmd=(env -u AUTOMETTA_COST_TOLERANCE)
  if [[ "$envval" != "-" ]]; then
    envcmd=(env "AUTOMETTA_COST_TOLERANCE=$envval")
  fi
  TOL_OUT="$("${envcmd[@]}" "$script" show "$@" 2>"$tmp/stderr")"
  TOL_RC=$?
  TOL_ERR="$(cat "$tmp/stderr")"
}

assert_rc() {
  [[ "$TOL_RC" == "$1" ]] || fail "$2 (exit $TOL_RC, wanted $1; stderr: ${TOL_ERR:0:200})"
}

assert_jq() {
  local message="$1" filter="$2"
  shift 2
  printf '%s' "$TOL_OUT" | jq -e "$@" "$filter" >/dev/null 2>&1 \
    || fail "$message (stdout: ${TOL_OUT:0:400})"
}

assert_one_json_object() {
  assert_rc 0 "$1: show --json must exit 0"
  assert_jq "$1: stdout must be exactly one JSON object" 'length == 1 and (.[0] | type == "object")' -s
  assert_jq "$1: version must be 1" '.version == 1'
}

assert_contains() {
  [[ -n "$3" ]] || fail "$1: empty needle"
  printf '%s' "$2" | grep -qF -- "$3" || fail "$1: expected to find '$3' in: ${2:0:300}"
}

assert_setting() {
  assert_one_json_object "$1"
  assert_jq "$1: setting $2 from $3" '.setting == $s and .setting_source == $src' \
    --arg s "$2" --arg src "$3"
}

case_default_high() {
  new_home
  run_show - --json
  assert_one_json_object "no file, no env"
  assert_setting "no config file, no env" high default
  assert_jq "default profile token_cap_total is 90000000" \
    '.values.token_cap_total.profile == 90000000'
  write_config 'version: 1' 'token_cap_total: 40000000'
  run_show - --json
  assert_setting "config without cost_tolerance, no env" high default
  write_config '# cost_tolerance: low'
  run_show - --json
  assert_setting "commented-out cost_tolerance line" high default
}

case_config_selects() {
  new_home
  write_config 'version: 1' 'cost_tolerance: low'
  run_show - --json
  assert_setting "plain low in config" low config
  assert_jq "low profile clock_tick_cap is 200" '.values.clock_tick_cap.profile == 200'
  write_config 'cost_tolerance: "low"'
  run_show - --json
  assert_setting "double-quoted low" low config
  write_config "cost_tolerance: 'low'"
  run_show - --json
  assert_setting "single-quoted low" low config
  write_config 'version: 1' 'cost_tolerance: low   # trial week'
  run_show - --json
  assert_setting "low with a trailing comment" low config
  assert_jq "low profile clock_tick_cap is 200 after comment" '.values.clock_tick_cap.profile == 200'
  write_config 'cost_tolerance: medium'
  run_show - --json
  assert_setting "plain medium in config" medium config
  assert_jq "medium profile clock_tick_cap is 400" '.values.clock_tick_cap.profile == 400'
  write_config 'cost_tolerance: high'
  run_show - --json
  assert_setting "plain high in config" high config
}

case_env_wins() {
  new_home
  write_config 'cost_tolerance: low'
  run_show medium --json
  assert_setting "env medium over config low" medium env
  assert_jq "env medium profile fix_rounds is 2" '.values.fix_rounds.profile == 2'
  run_show high --json
  assert_setting "env high over config low" high env
  run_show "" --json
  assert_setting "empty env must not win over config low" low config
  rm -f "$AUTOMETTA_HOME/config.yaml"
  run_show low --json
  assert_setting "env low with no config file" low env
}

case_malformed_refused() {
  new_home
  write_config 'version: 1' 'cost_tolerance: extreme'
  run_show - --json
  assert_rc 2 "cost_tolerance: extreme in the file must exit 2"
  [[ -z "$TOL_OUT" ]] || fail "refusal must print nothing on stdout (got: ${TOL_OUT:0:200})"
  assert_contains "stderr names the file field" "$TOL_ERR" "cost_tolerance"
  assert_contains "stderr names the file value" "$TOL_ERR" "extreme"
  run_show -
  assert_rc 2 "cost_tolerance: extreme must be refused in table mode too"
  [[ -z "$TOL_OUT" ]] || fail "table-mode refusal must print nothing on stdout (got: ${TOL_OUT:0:200})"
  write_config 'cost_tolerance: High'
  run_show - --json
  assert_rc 2 "cost_tolerance: High in the file must exit 2"
  [[ -z "$TOL_OUT" ]] || fail "capital High in the file must print nothing on stdout"
  assert_contains "stderr names the capitalised file value" "$TOL_ERR" "High"
  write_config 'cost_tolerance: low'
  run_show High --json
  assert_rc 2 "AUTOMETTA_COST_TOLERANCE=High must exit 2"
  [[ -z "$TOL_OUT" ]] || fail "env refusal must print nothing on stdout (got: ${TOL_OUT:0:200})"
  assert_contains "stderr names the env field" "$TOL_ERR" "AUTOMETTA_COST_TOLERANCE"
  assert_contains "stderr names the env value" "$TOL_ERR" "High"
  rm -f "$AUTOMETTA_HOME/config.yaml"
  run_show extreme --json
  assert_rc 2 "AUTOMETTA_COST_TOLERANCE=extreme with no file must exit 2"
  [[ -z "$TOL_OUT" ]] || fail "env extreme must print nothing on stdout"
  assert_contains "stderr names the env value extreme" "$TOL_ERR" "extreme"
}

case_profile_table() {
  new_home
  local level col expected
  col=0
  for level in low medium high; do
    col=$(( col + 1 ))
    expected="$(expected_profile "$col")"
    [[ "$(printf '%s' "$expected" | jq 'length')" == 16 ]] || fail "literal table must hold 16 keys"
    run_show "$level" --json
    assert_setting "$level selected by env" "$level" env
    assert_jq "$level: values must hold exactly the 16 keys" '.values | keys | length == 16'
    assert_jq "$level: profile values must match the card table" \
      '(.values | map_values(.profile)) == $exp' --argjson exp "$expected"
    assert_jq "$level: every entry carries exactly the four fields" \
      '.values | to_entries | length == 16 and all(.value | keys == ["in_force","in_force_source","profile","wired"])'
  done
  [[ -f "$profiles_file" ]] || fail "scripts/lib/cost-tolerance-profiles.json is missing"
  jq -e '.version == 1' "$profiles_file" >/dev/null 2>&1 \
    || fail "profiles file must be valid JSON with top-level version 1"
  local exp_low exp_medium exp_high
  exp_low="$(expected_profile 1)"
  exp_medium="$(expected_profile 2)"
  exp_high="$(expected_profile 3)"
  jq -e --argjson lo "$exp_low" --argjson me "$exp_medium" --argjson hi "$exp_high" '
    ([.. | objects | select(has("low") and has("medium") and has("high"))
        | select(.low == $lo and .medium == $me and .high == $hi)] | length > 0)
    or
    ([.. | objects | select(length == 16)
        | select(([to_entries[] | select(.value | type == "object" and has("low") and has("medium") and has("high"))] | length) == 16)
        | select((map_values(.low) == $lo) and (map_values(.medium) == $me) and (map_values(.high) == $hi))] | length > 0)
  ' "$profiles_file" >/dev/null 2>&1 \
    || fail "profiles file must hold the same 16 keys and values as the card table"
}

case_in_force_shown() {
  new_home
  write_config 'version: 1' 'token_cap_total: 40000000'
  make_repo repo_a '{"version":1,"tokens_spent":0,"clock_tick_cap":100,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0}'
  local repo_a="$REPO"
  run_show - "$repo_a" --json
  assert_one_json_object "repo without its own token cap"
  assert_setting "repo without its own token cap" high default
  assert_jq "token_cap_total comes from the host default" \
    '.values.token_cap_total | .in_force == 40000000 and .in_force_source == "host-default"'
  assert_jq "clock_tick_cap comes from the repo budget" \
    '.values.clock_tick_cap | .in_force == 100 and .in_force_source == "repo"'
  assert_jq "consecutive_failure_cap comes from the repo budget" \
    '.values.consecutive_failure_cap | .in_force == 3 and .in_force_source == "repo"'
  assert_jq "profile values stay beside the in-force ones" \
    '.values.clock_tick_cap.profile == 800 and .values.token_cap_total.profile == 90000000'
  assert_jq "fix_rounds has no in-force value" \
    '.values.fix_rounds | has("in_force") and has("in_force_source") and .in_force == null and .in_force_source == null'
  assert_jq "the other thirteen keys have null in-force value and source" \
    '[.values | to_entries[]
       | select(.key | IN("token_cap_total","clock_tick_cap","consecutive_failure_cap") | not)
       | select(.value.in_force == null and .value.in_force_source == null)] | length == 13'
  assert_jq "wired is false for every one of the 16 keys" \
    '(.values | length) == 16 and ([.values[] | select(.wired == false)] | length) == 16'

  make_repo repo_b '{"version":1,"token_cap_total":8000000,"tokens_spent":0}'
  local repo_b="$REPO"
  run_show - "$repo_b" --json
  assert_one_json_object "repo with its own token cap"
  assert_jq "own token cap wins over the host default" \
    '.values.token_cap_total | .in_force == 8000000 and .in_force_source == "repo"'
  assert_jq "a budget without clock_tick_cap shows null" \
    '.values.clock_tick_cap | .in_force == null and .in_force_source == null'
  assert_jq "a budget without consecutive_failure_cap shows null" \
    '.values.consecutive_failure_cap | .in_force == null and .in_force_source == null'
  assert_jq "wired stays false with a repo" \
    '(.values | length) == 16 and ([.values[] | select(.wired == false)] | length) == 16'

  local expires
  expires=$(( $(date +%s) + 3600 ))
  printf '{"repos":[],"expires_at":%s,"token_cap_total":400000000}\n' "$expires" > "$AUTOMETTA_HOME/drain.json"
  run_show - "$repo_a" --json
  assert_one_json_object "active drain"
  assert_jq "an active drain is the in-force token cap" \
    '.values.token_cap_total | .in_force == 400000000 and .in_force_source == "drain"'
  rm -f "$AUTOMETTA_HOME/drain.json" "$AUTOMETTA_HOME/config.yaml"
  run_show - "$repo_a" --json
  assert_one_json_object "no host cap"
  assert_jq "with no repo cap and no host cap the floor is in force" \
    '.values.token_cap_total | .in_force == 20000000 and .in_force_source == "floor"'

  write_config 'token_cap_total: 40000000'
  run_show - --json
  assert_one_json_object "no repo argument"
  assert_jq "without a repo every in-force value and source is null" \
    '(.values | length) == 16 and ([.values[] | select(.in_force == null and .in_force_source == null)] | length) == 16'
  assert_jq "without a repo wired is still false everywhere" \
    '[.values[] | select(.wired == false)] | length == 16'
}

snapshot_tree() {
  ( cd "$1" && find . | LC_ALL=C sort && find . -type f -exec cksum {} + | LC_ALL=C sort )
}

case_read_only() {
  local base="$tmp/ro"
  mkdir -p "$base/home"
  AUTOMETTA_HOME="$base/home"
  PHAT_CONTROLLER_HOME="$AUTOMETTA_HOME"
  export AUTOMETTA_HOME PHAT_CONTROLLER_HOME
  printf 'version: 1\ncost_tolerance: medium\ntoken_cap_total: 40000000\n' > "$AUTOMETTA_HOME/config.yaml"
  printf '{"repos":[],"expires_at":1,"token_cap_total":400000000}\n' > "$AUTOMETTA_HOME/drain.json"
  mkdir -p "$base/repo/state"
  printf '{"version":1,"tokens_spent":5,"clock_tick_cap":100,"clock_ticks_used":0,"consecutive_failure_cap":3,"consecutive_failures":0}\n' \
    > "$base/repo/state/budget.json"
  local repo="$base/repo" before after
  before="$(snapshot_tree "$base")"
  assert_contains "fixture holds the expired drain" "$before" "drain.json"
  assert_contains "fixture holds the repo budget" "$before" "state/budget.json"

  run_show - "$repo" --json
  assert_one_json_object "read-only run with repo"
  assert_jq "expired drain is ignored, not applied" \
    '.values.token_cap_total | .in_force == 40000000 and .in_force_source == "host-default"'
  run_show - "$repo"
  assert_rc 0 "table run with repo must exit 0"
  run_show - --json
  assert_one_json_object "read-only run without repo"
  run_show low "$repo" --json
  assert_one_json_object "read-only run with env override"

  after="$(snapshot_tree "$base")"
  [[ "$before" == "$after" ]] || fail "show changed the controller home or the repo state (checksums or listing differ)"
  [[ -f "$AUTOMETTA_HOME/drain.json" ]] || fail "show retired the expired drain.json"
  [[ ! -e "$AUTOMETTA_HOME/drain.expired.json" ]] || fail "show created drain.expired.json"
  [[ -z "$(find "$base" -name '*.lock' -o -name '*.tmp')" ]] || fail "show left a lock or temp file behind"

  # Control: the budget library does retire an expired drain on a mutating read,
  # so the comparison above is able to see a retirement.
  local control="$tmp/ro-control"
  mkdir -p "$control/home"
  cp "$AUTOMETTA_HOME/drain.json" "$control/home/drain.json"
  ( AUTOMETTA_HOME="$control/home" PHAT_CONTROLLER_HOME="$control/home" \
      && export AUTOMETTA_HOME PHAT_CONTROLLER_HOME \
      && source "$root/scripts/budget.sh" >/dev/null 2>&1 \
      && budget_drain_active "$repo" >/dev/null 2>&1 ) || true
  [[ -f "$control/home/drain.expired.json" && ! -e "$control/home/drain.json" ]] \
    || fail "control: a mutating read did not retire the expired drain, so the fixture cannot detect retirement"
}

case_topup_stays_manual() {
  new_home
  local level
  for level in low medium high; do
    run_show "$level" --json
    assert_setting "$level selected" "$level" env
    assert_jq "$level: metered_topup_auto_usd profile is the number 0" \
      '.values.metered_topup_auto_usd.profile | type == "number" and . == 0'
  done
}

case_launcher_and_table() {
  new_home
  write_config 'version: 1' 'cost_tolerance: low' 'token_cap_total: 40000000'
  make_repo repo_l '{"version":1,"tokens_spent":0,"clock_tick_cap":100,"consecutive_failure_cap":3}'
  [[ -x "$script" ]] || fail "scripts/cost-tolerance.sh is missing or not executable"
  [[ -x "$launcher" ]] || fail "bin/autometta is missing or not executable"
  local direct launched help_text table key value line count level_col
  direct="$("$script" show "$REPO" --json 2>/dev/null)"
  [[ -n "$direct" ]] || fail "direct script printed nothing for show REPO --json"
  launched="$(env AUTOMETTA_ROOT="$root" "$launcher" cost-tolerance show "$REPO" --json 2>"$tmp/stderr")"
  TOL_RC=$?
  TOL_ERR="$(cat "$tmp/stderr")"
  assert_rc 0 "launcher form must exit 0"
  [[ "$launched" == "$direct" ]] || fail "launcher JSON differs from the direct script's JSON"
  printf '%s' "$launched" | jq -e '.setting == "low" and .setting_source == "config"' >/dev/null 2>&1 \
    || fail "launcher JSON does not report low from config"

  env AUTOMETTA_COST_TOLERANCE=extreme AUTOMETTA_ROOT="$root" "$launcher" cost-tolerance show "$REPO" --json >/dev/null 2>&1
  TOL_RC=$?
  assert_rc 2 "launcher must pass the exit status 2 refusal through"

  run_show - "$REPO"
  assert_rc 0 "table form with a repo must exit 0"
  run_show -
  assert_rc 0 "table form must exit 0"
  table="$TOL_OUT"
  [[ -n "$table" ]] || fail "table form printed nothing"
  printf '%s' "$table" | jq -e . >/dev/null 2>&1 && fail "table form must be human text, not JSON"
  printf '%s\n' "$table" | grep -qw 'low' || fail "table must name the setting low"
  printf '%s\n' "$table" | grep -qw 'config' || fail "table must name the setting source config"
  level_col=1
  while read -r key _ _ _; do
    value="$(printf '%s\n' "$profile_rows" | awk -v k="$key" -v c="$(( level_col + 1 ))" '$1 == k {print $c}')"
    [[ -n "$value" ]] || fail "internal: no low value for $key"
    count="$(printf '%s\n' "$table" | grep -cw -- "$key")"
    [[ "$count" == 1 ]] || fail "table must have exactly one line for $key (found $count)"
    line="$(printf '%s\n' "$table" | grep -w -- "$key")"
    printf '%s\n' "$line" | grep -qw -- "$value" || fail "table line for $key must show profile value $value (line: $line)"
  done <<< "$profile_rows"

  help_text="$(env AUTOMETTA_ROOT="$root" "$launcher" --help 2>&1)"
  assert_contains "launcher --help" "$help_text" "cost-tolerance"
}

case_docs() {
  [[ -f "$root/docs/tick-loop.md" ]] || fail "docs/tick-loop.md is missing"
  [[ -f "$root/MANUAL.md" ]] || fail "MANUAL.md is missing"
  grep -qF 'cost_tolerance' "$root/docs/tick-loop.md" || fail "docs/tick-loop.md must mention cost_tolerance"
  grep -qF 'cost-tolerance show' "$root/docs/tick-loop.md" || fail "docs/tick-loop.md must mention cost-tolerance show"
  grep -qF 'cost-tolerance show' "$root/MANUAL.md" || fail "MANUAL.md must mention cost-tolerance show"
}

all_cases="default_high config_selects env_wins malformed_refused profile_table in_force_shown read_only topup_stays_manual launcher_and_table docs"

run_cases() {
  local name
  if [[ $# -gt 0 ]]; then
    name="$1"
    case_name="$name"
    declare -F "case_$name" >/dev/null || fail "unknown case"
    "case_$name"
    return 0
  fi
  for name in $all_cases; do
    case_name="$name"
    "case_$name"
  done
}
# AUTOMETTA-CONTRACT-END

run_cases "$@"
if [[ $# -gt 0 ]]; then
  printf 'PASS: 257-cost-tolerance-resolver: %s\n' "$1"
else
  printf 'PASS: 257-cost-tolerance-resolver\n'
fi
