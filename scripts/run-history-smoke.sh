#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=regression for the opt-in checkout-independent run history ref
set -euo pipefail
unset GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_HOME="$tmp/host" PHAT_CONTROLLER_HOME="$tmp/host"
source "$root/scripts/tick.sh"

repo="$tmp/subscriber"
ref=refs/autometta/run-history
run=run-20261122-080000
second=run-20261122-090000
git init -qb dev "$repo"
g() { git -C "$repo" "$@"; }
g config user.name Fixture
g config user.email fixture@local
printf 'state/\n' > "$repo/.gitignore"
g add .gitignore
g commit -qm base
g branch publish
g config publishguard.publishbranch publish
g switch -q publish
printf 'staged\n' > "$repo/mine"
g add mine
printf 'unstaged\n' >> "$repo/mine"
mkdir -p "$repo/state" "$tmp/outside" "$repo/.git/refs/autometta"
ln -s "$tmp/outside" "$repo/runs"
base="$(g rev-parse HEAD)"
index="$(cksum "$repo/.git/index")"
printf '{"halted":false}\n' > "$repo/state/budget.json"
printf '{"stages":[{"id":"01-test","status":"pending","run_id":"%s"}]}\n' "$run" > "$repo/state/state.yaml"
run_heartbeat() { :; }
warn_if_vendor_stale() { :; }
escalations_scan() { :; }
ensure_tmux_viewer() { :; }
sweep_repo_retention() { :; }
_process_repo_locked() {
  case "$transition" in
    halt) budget_halt "$repo" token-cap ;;
    finish)
      printf '{"halted":false}\n' > "$repo/state/budget.json"
      state_apply_json "$repo/state/state.yaml" '.stages[0].status="completed" | .stages[0].integration={state:"merged",head:$sha}' --arg sha "$base" ;;
  esac
  return 0
}
fire() { transition="$1"; process_repo "$repo" ""; }
fire idle
! g show-ref --verify --quiet "$ref" || exit 1
[[ ! -e "$repo/.git/autometta-run-history" ]]

# Force a transient Git failure after evidence capture on the first opted-in tick.
g config --local autometta.runHistory true
touch "$repo/.git/refs/autometta/run-history.lock"
fire halt
[[ -s "$repo/.git/autometta-run-history/cursor.json" ]]
jq -e '(.pending|length)==1' "$repo/.git/autometta-run-history/cursor.json" >/dev/null
printf '{"stages":[{"id":"other","status":"pending","run_id":"%s"}]}\n' "$second" > "$repo/state/state.yaml"
rm "$repo/.git/refs/autometta/run-history.lock"
fire idle
g show "$ref:runs/$run.json" | jq -e '.outcome=="halted" and .stages[0].id=="01-test"' >/dev/null
[[ "$(g rev-list --count "$ref")" == 1 ]]
printf '{"stages":[{"id":"01-test","status":"pending","run_id":"%s"}]}\n' "$run" > "$repo/state/state.yaml"
fire finish
fire idle
g show "$ref:runs/$run.json" | jq -e --arg sha "$base" '.outcome=="finished" and .stages[0].landed_commit==$sha' >/dev/null
[[ "$(g rev-list --count "$ref")" == 2 && "$(g rev-list --parents --max-parents=0 "$ref" | wc -w | tr -d ' ')" == 1 ]]
g show "$ref~1:runs/$run.json" | jq -e '.outcome=="halted"' >/dev/null
[[ "$(g rev-parse dev)" == "$base" && "$(g rev-parse publish)" == "$base" && "$(g symbolic-ref HEAD)" == refs/heads/publish ]]
[[ "$(cksum "$repo/.git/index")" == "$index" && "$(g show :mine)" == staged && "$(tail -1 "$repo/mine")" == unstaged ]]
[[ -L "$repo/runs" && -z "$(ls -A "$tmp/outside")" ]]

# Cycling opt-in must leave earlier history untouched, including large input sets.
g config --local autometta.runHistory false
fire idle
python3 - "$repo/state/state.yaml" <<'PY'
import json,sys
with open(sys.argv[1],"w") as f:
    json.dump({"stages":[{"id":f"s{i}","run_id":f"run-20261122-{i//60:04d}{i%60:02d}",
                          "status":"completed","integration":{"state":"merged"}} for i in range(501)]},f)
PY
g config --local autometta.runHistory true
fire idle
fire idle
[[ "$(g rev-list --count "$ref")" == 2 ]]
git init -q --bare "$tmp/backup.git"
g push -q "$tmp/backup.git" "$ref:$ref"
git init -q "$tmp/reader"
git -C "$tmp/reader" fetch -q "$tmp/backup.git" "$ref:$ref"
[[ "$(git -C "$tmp/reader" rev-parse "$ref")" == "$(g rev-parse "$ref")" ]]
python3 -B "$root/scripts/lib/test_run_history.py"
echo 'PASS: private run history, captured retries, opt-in boundaries, isolated refs/index/checkout and transfer'
