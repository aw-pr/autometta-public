#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: 297-requeue-finish: $1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/297-requeue-finish.md
tmp="$(cd "$tmp" && pwd -P)"
controller="$tmp/controller"
mkdir -p "$tmp/home" "$tmp/scratch" "$controller/subscribers"
isolated() {
  env -i PATH="$PATH" HOME="$tmp/home" TMPDIR="$tmp/scratch" \
    AUTOMETTA_HOME="$controller" PHAT_CONTROLLER_HOME="$controller" \
    AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1 \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "$@"
}
mode="${1:-enabled}"
case "$mode" in
  reset) isolated bash "$root/scripts/requeue-reset-smoke.sh"; exit 0 ;;
  ledger) isolated bash "$root/scripts/attempt-ledger-contract-smoke.sh" requeue; exit 0 ;;
  enabled|disabled|unmatched|capped) ;;
  *) fail "unknown case" ;;
esac
repo="$tmp/repo"
active="$repo/state/active-agents"
events="$controller/lifecycle-events"
queue="$controller/tick-requests"
mkdir -p "$active" "$repo/state/verifiers" "$events"
mkdir -m 0700 "$queue"
isolated git init -q "$repo"
isolated git -C "$repo" -c user.email=fixture@local -c user.name=Fixture commit --allow-empty -qm base
enabled=true
[[ "$mode" != disabled ]] || enabled=false
printf 'enabled: %s\nrepo_path: "%s"\n' "$enabled" "$repo" >"$controller/subscribers/test.yaml"
# Outside the host PID range. No observer can race the requeue to publish a scan.
cat >"$repo/state/state.yaml" <<'YAML'
version: 1
stages:
  - id: 01-target
    status: verifier_failed
    verifier_pid: 99999999
  - id: 02-other
    status: failed
YAML
printf '{"overall":"FAIL"}\n' >"$repo/state/verifiers/01-target.json"
cat >"$active/99999999.json" <<'JSON'
{"pid":99999999,"role":"verifier","card_path":"stage-cards/01-target.md","agent_id":"target-v","started_at":"2020-01-01T00:00:00Z"}
JSON
printf '{"pid":99999998,"role":"worker","card_path":"stage-cards/02-other.md","agent_id":"other-w"}\n' >"$active/99999998.json"
cp "$active/99999998.json" "$tmp/sibling"
expected=0
case "$mode" in
  unmatched) rm "$active/99999999.json" ;;
  capped)
    expected=3
    printf '%s\n' '{"halted":true,"tokens_spent":0,"token_cap_total":1000,"clock_ticks_used":5,"clock_tick_cap":5}' >"$repo/state/budget.json"
    ;;
esac
rc=0
isolated bash "$root/scripts/requeue-stage.sh" "$repo" 01-target >"$tmp/log" 2>&1 || rc=$?
[[ "$rc" == "$expected" ]] || fail "unexpected requeue exit $rc: $(tail -1 "$tmp/log")"
if [[ "$mode" == capped ]]; then
  jq -e '.halted == true' "$repo/state/budget.json" >/dev/null || fail "lost spend halt"
fi
cmp -s "$tmp/sibling" "$active/99999998.json" || fail "changed unrelated registration"
[[ ! -e "$active/99999999.json" && ! -e "$repo/state/verifiers/01-target.json" ]] || fail "stale registration or verdict"
[[ "$(yq -r '.stages[0].status' "$repo/state/state.yaml")" == pending ]] || fail "target was not reset"
shopt -s nullglob
notices=("$events"/*.json)
if [[ "$mode" != enabled ]]; then
  [[ ! -e "$queue/pending" && ! -L "$queue/pending" ]] || fail "$mode requested a scan"
fi
if [[ "$mode" == unmatched ]]; then
  if (( ${#notices[@]} )); then
    jq -es 'all(.[]; .kind | endswith("_finished") | not)' "${notices[@]}" >/dev/null || fail "spurious finish"
  fi
  echo "PASS: 297-requeue-finish unmatched"
  exit 0
fi
missing=""
if (( ${#notices[@]} == 0 )) || ! jq -es --arg repo "$repo" '
  map(select(.kind | endswith("_finished"))) |
  length == 1 and (.[0] | .repo == $repo and .stage == "01-target" and
    .agent_id == "target-v" and .kind == "verifier_finished" and .result == "FAIL")
' "${notices[@]}" >/dev/null; then
  missing=" matching verifier_finished with fresh FAIL"
fi
[[ "$mode" != enabled || ( -d "$queue/pending" && ! -L "$queue/pending" ) ]] || missing="$missing pending fleet scan"
[[ -z "$missing" ]] || fail "missing:$missing"
# AUTOMETTA-CONTRACT-END
echo "PASS: 297-requeue-finish"
