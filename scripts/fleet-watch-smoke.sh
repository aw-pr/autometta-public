#!/usr/bin/env bash
# fleet-watch-smoke.sh: the fleet picture reports what is true of a fixture
# fleet, keeps one digest for one signal set, and writes nothing.
#
# Everything runs against a temporary controller home and temporary repos, with
# a saved quota reading, so nothing here reads the live fleet or a provider.
# AUTOMETTA-CONTRACT-NONE reason=regression suite; no stage card freezes it
set -euo pipefail
IFS=$'\n\t'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  printf 'FAIL: fleet-watch: %s\n' "$1" >&2
  exit 1
}

export AUTOMETTA_HOME="$tmp/home"
unset PHAT_CONTROLLER_HOME AUTOMETTA_ESCALATIONS
now="$(date -u +%s)"
iso() { date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ; }

mkdir -p "$AUTOMETTA_HOME"/{subscribers,wakeups,log,escalations/pending}
printf 'version: 1\ntoken_cap_total: 1000\n' > "$AUTOMETTA_HOME/config.yaml"
: > "$AUTOMETTA_HOME/log/tick-fixture.log"

# make_repo <name> <enabled> <state.yaml stages> <budget.json>
make_repo() {
  local name="$1" enabled="$2" stages="$3" budget="$4"
  mkdir -p "$tmp/repos/$name/state"
  printf 'current_stage: null\nstages:%s\n' "$stages" > "$tmp/repos/$name/state/state.yaml"
  printf '%s\n' "$budget" > "$tmp/repos/$name/state/budget.json"
  printf 'repo_path: "%s"\nweight: 100\nenabled: %s\n' "$tmp/repos/$name" "$enabled" \
    > "$AUTOMETTA_HOME/subscribers/$name.yaml"
}
budget() {
  printf '{"token_cap_total":%s,"tokens_spent":%s,"clock_tick_cap":100,"clock_ticks_used":%s,"consecutive_failure_cap":3,"consecutive_failures":%s,"halted":%s,"halt_reason":%s,"paused_until":%s,"paused_reason":%s}' \
    "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8"
}

make_repo quiet true ' []' "$(budget 1000 0 0 0 false null null null)"
make_repo busy true $'\n  - id: 01-a\n    status: in_progress\n  - id: 02-b\n    status: pending' \
  "$(budget null 900 90 2 false null null null)"
make_repo stopped true $'\n  - id: 01-a\n    status: verifier_failed\n  - id: 02-b\n    status: pending' \
  "$(budget 1000 10 1 3 true '"failure-cap"' null null)"
make_repo held true $'\n  - id: 01-a\n    status: pending' \
  "$(budget 1000 10 1 0 false null "$((now + 3600))" '"quota reserve: claude 5-hour; resets soon"')"
make_repo retired false ' []' "$(budget 1000 0 0 0 false null null null)"

mkdir -p "$tmp/repos/busy/state/active-agents"
printf '{}\n' > "$tmp/repos/busy/state/active-agents/1.json"

escalation() {
  printf -- '---\nrepo: "%s"\nstage: "01-a"\nkind: "verifier_failed"\ncreated: "%s"\n---\n\nbody\n' \
    "$tmp/repos/$1" "$(iso "$2")" > "$AUTOMETTA_HOME/escalations/pending/$3.md"
}
escalation stopped "$((now - 3600))" old-stopped
escalation busy "$((now - 60))" fresh-busy
escalation retired "$((now - 7200))" old-retired

cat > "$AUTOMETTA_HOME/wakeups/state.json" <<JSON
{"version": 1, "enabled": true, "attempts": [], "seen_actions": {}, "owners": {
  "fleet": {"family": "claude", "expires_at": $((now + 36000)), "closed": false, "error": null, "pending": null},
  "$tmp/repos/busy": {"family": "codex", "expires_at": $((now + 600)), "closed": false, "error": "queue failed", "pending": null},
  "$tmp/repos/stopped": {"family": "claude", "expires_at": $((now - 60)), "closed": false, "error": null, "pending": null},
  "$tmp/repos/held": {"family": "claude", "expires_at": $((now + 36000)), "closed": true, "error": null, "pending": null},
  "$tmp/repos/quiet": {"family": "claude", "expires_at": $((now + 36000)), "closed": false, "error": null,
    "pending": {"id": "b1", "status": "ready", "created_at": $((now - 1200)), "message": "m", "class": "action"}}
}}
JSON

cat > "$tmp/quota.json" <<JSON
{"families": {
  "claude": {"status": "known", "fetched_at": "$(iso "$now")", "windows": [
    {"key": "5-hour", "utilization": 93.0, "resets_at": "$(iso "$((now + 3600))")"},
    {"key": "weekly", "utilization": 40.0, "resets_at": "$(iso "$((now + 86400))")"}]},
  "codex": {"status": "known", "fetched_at": "$(iso "$((now - 7200))")", "windows": [
    {"key": "primary", "utilization": 100.0, "resets_at": "$(iso "$((now + 86400))")"}]}
}}
JSON

checksum() { (cd "$tmp" && find home repos -type f -exec shasum {} + | sort -k2 | shasum); }
before="$(checksum)"

watch="$script_dir/fleet-watch.sh"
picture="$("$watch" --json --quota-json "$tmp/quota.json" --now "$now")" || fail "fleet-watch.sh exited non-zero"
has() { printf '%s' "$picture" | jq -e --arg scope "$1" --arg signal "$2" --arg subject "${3:-}" \
  '.signals | any(.scope == $scope and .signal == $signal and ($subject == "" or .subject == $subject))' >/dev/null; }
want() { has "$@" || fail "missing signal: $1 $2 ${3:-}"; }
refuse() { ! has "$@" || fail "unexpected signal: $1 $2 ${3:-}"; }

[[ "$(printf '%s' "$picture" | jq -r '[.repos[].name] | join(",")')" == "busy,held,quiet,stopped" ]] \
  || fail "the rows are not the enabled subscribers"
[[ "$(printf '%s' "$picture" | jq -r '.disabled_subscribers')" == "1" ]] || fail "the retired subscriber was not counted"

want quiet queue-empty
refuse busy queue-empty
refuse held queue-empty
want stopped halted failure-cap
want held paused "quota reserve"
want busy one-failure-from-halt
refuse stopped one-failure-from-halt
want busy token-cap-near
want busy tick-cap-near
refuse quiet token-cap-near
[[ "$(printf '%s' "$picture" | jq -r '.repos[] | select(.name == "busy") | .token_cap')" == "1000" ]] \
  || fail "a repo without its own token cap did not take the host cap"

want stopped no-live-owner
want held no-live-owner
refuse quiet no-live-owner
want busy lease-ending
want busy delivery-latched
refuse busy wake-unclaimed
want quiet wake-unclaimed
refuse quiet delivery-latched
refuse fleet fleet-owner-missing

want stopped escalation-waiting old-stopped
refuse busy escalation-waiting
want fleet escalation-on-disabled-repo old-retired

want fleet quota-above-admit-line claude:5-hour
refuse fleet quota-above-admit-line claude:weekly
want fleet quota-exhausted codex:primary
want fleet quota-reading-stale codex
refuse fleet quota-reading-stale claude
refuse fleet tick-stale

watched() { printf '%s' "$picture" | jq -e --arg signal "$1" --argjson watch "$2" \
  '[.signals[] | select(.signal == $signal)] | length > 0 and all(.watch == $watch)' >/dev/null \
  || fail "$1 is ${3:-not} in the digest"; }
watched paused false "wrongly"
watched quota-above-admit-line false "wrongly"
watched quota-exhausted true
watched halted true
watched escalation-waiting true

digest="$(printf '%s' "$picture" | jq -r '.digest')"
jq '.families.claude.windows[0].utilization = 20' "$tmp/quota.json" > "$tmp/quota-reset.json"
[[ "$("$watch" --json --quota-json "$tmp/quota-reset.json" --now "$now" | jq -r '.digest')" == "$digest" ]] \
  || fail "a session window coming back changed the digest"
later="$("$watch" --json --quota-json "$tmp/quota.json" --now "$((now + 120))" | jq -r '.digest')"
[[ "$digest" == "$later" ]] || fail "the digest moved though no signal changed"
quiet_line="$("$watch" --since-digest "$digest" --quota-json "$tmp/quota.json" --now "$now")"
[[ "$quiet_line" == "unchanged $digest at "* && "$(printf '%s\n' "$quiet_line" | wc -l | tr -d ' ')" == "1" ]] \
  || fail "an unchanged signal set printed more than one line"

"$watch" --quota-json "$tmp/quota.json" --now "$now" | grep -q '^stopped .*HALT failure-cap' \
  || fail "the table does not show the halt"
[[ "$(checksum)" == "$before" ]] || fail "fleet-watch.sh changed a file"

escalation held "$((now - 3600))" old-held
changed="$("$watch" --since-digest "$digest" --quota-json "$tmp/quota.json" --now "$now")"
[[ "$changed" != unchanged* ]] || fail "a new signal kept the old digest"
printf '%s\n' "$changed" | grep -q 'held: escalation-waiting old-held' || fail "the new signal is not listed"

stale="$("$watch" --json --quota-json "$tmp/quota.json" --now "$((now + 7200))")"
printf '%s' "$stale" | jq -e '.signals | any(.scope == "fleet" and .signal == "tick-stale")' >/dev/null \
  || fail "an old tick log was not reported"

printf 'fleet-watch-smoke: PASS\n'
