#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: 297-requeue-finish: $1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/297-requeue-finish.md
tmp="$(cd "$tmp" && pwd -P)"
export HOME="$tmp/home" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_NOTIFY=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
repo="$tmp/repo"
active="$repo/state/active-agents"
events="$AUTOMETTA_HOME/lifecycle-events"
queue="$AUTOMETTA_HOME/tick-requests"
mkdir -p "$HOME" "$active" "$repo/state/verifiers" "$AUTOMETTA_HOME/subscribers" "$events"
mkdir -m 0700 "$queue"
git init -q "$repo"
git -C "$repo" -c user.email=fixture@local -c user.name=Fixture commit --allow-empty -qm base
printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$AUTOMETTA_HOME/subscribers/test.yaml"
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
bash "$root/scripts/requeue-stage.sh" "$repo" 01-target >"$tmp/log" 2>&1 || fail "requeue refused: $(tail -1 "$tmp/log")"
cmp -s "$tmp/sibling" "$active/99999998.json" || fail "changed unrelated registration"
[[ ! -e "$active/99999999.json" && ! -e "$repo/state/verifiers/01-target.json" ]] || fail "stale registration or verdict"
[[ "$(yq -r '.stages[0].status' "$repo/state/state.yaml")" == pending ]] || fail "target was not reset"
shopt -s nullglob
notices=("$events"/*.json)
missing=""
if (( ${#notices[@]} == 0 )) || ! jq -es --arg repo "$repo" '
  map(select(.kind | endswith("_finished"))) |
  length == 1 and (.[0] | .repo == $repo and .stage == "01-target" and
    .agent_id == "target-v" and .kind == "verifier_finished" and .result == "FAIL")
' "${notices[@]}" >/dev/null; then
  missing=" matching verifier_finished with fresh FAIL"
fi
[[ -d "$queue/pending" ]] || missing="$missing pending fleet scan"
[[ -z "$missing" ]] || fail "missing:$missing"
# AUTOMETTA-CONTRACT-END
echo "PASS: 297-requeue-finish"
