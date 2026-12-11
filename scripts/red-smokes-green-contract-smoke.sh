#!/usr/bin/env bash
# Frozen contract for stage card 210. gate-smoke, escalations-smoke,
# outlier-warning-smoke and state-schema-smoke exit 0 on a clean dev checkout
# from a worker seat, and state-schema-smoke reads no file outside its own
# fixtures.
#
# The causes are pinned apart from the smokes themselves:
#   - process-repo-status: process_repo returns the status of the locked
#     tick body whether or not the caller's errexit is suspended (the
#     escalations smoke calls it as `( ... ) || rc=$?`).
#   - schema-fixtures-only: a copy of state-schema-smoke runs in a temporary
#     tree whose live state files are poisoned, and still passes.
# The four smoke cases then run each real smoke under three ambients, so a
# smoke cannot pass merely because this machine happens to hold a quota
# reading, a controller home or a state file.
#
# Nothing here starts a Claude or Codex agent: the ambients switch the live
# quota reads off.
#
# Usage: red-smokes-green-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 210-red-smokes-green: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/210-red-smokes-green.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }

# ambient KIND CMD...: run CMD in one of three hostile environments.
#   bare  no controller home variable, empty HOME, empty quota directory
#   hot   as bare, but fresh Claude and Codex snapshots saying 99% used
#   seat  one empty controller home exported under both names, and the
#         network-disabled marker a Codex seat carries
# Every ambient puts resolvers that never answer first on PATH, as a seat
# with no network has, so a fixture that reaches the real network preflight
# is deferred instead of passing on this machine's DNS.
ambient() {
  local kind="$1"; shift
  local resolver d="${AMB_DIR:-$scratch/amb-$kind}"
  mkdir -p "$d/home" "$d/quota" "$d/ctl" "$d/nodns"
  for resolver in dig getent host; do
    printf '#!/bin/sh\nexit 1\n' > "$d/nodns/$resolver"
    chmod +x "$d/nodns/$resolver"
  done
  if [[ "$kind" == hot ]]; then
    python3 - "$d/quota" <<'PY'
import json, sys, time
stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
reset = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 86400))
windows = [{"key": "5-hour", "label": "5-hour", "utilization": 99, "resets_at": reset},
           {"key": "weekly", "label": "Weekly", "utilization": 99, "resets_at": reset}]
for family in ("claude", "codex"):
    json.dump({"fetched_at": stamp, "observed_at": stamp, "source": "contract-fixture",
               "windows": windows}, open(sys.argv[1] + "/" + family + ".json", "w"))
PY
  fi
  case "$kind" in
    bare|hot)
      env -u AUTOMETTA_HOME -u PHAT_CONTROLLER_HOME -u CODEX_SANDBOX_NETWORK_DISABLED \
        HOME="$d/home" AI_QUOTA_DIR="$d/quota" AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0 PATH="$d/nodns:$PATH" "$@" ;;
    seat)
      env AUTOMETTA_HOME="$d/ctl" PHAT_CONTROLLER_HOME="$d/ctl" CODEX_SANDBOX_NETWORK_DISABLED=1 \
        HOME="$d/home" AI_QUOTA_DIR="$d/quota" AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0 PATH="$d/nodns:$PATH" "$@" ;;
  esac
}

# smoke_green NAME SMOKE: the real smoke exits 0 under every ambient.
smoke_green() {
  local name="$1" smoke="$2" kind out="$scratch/out-$1" rc
  for kind in bare hot seat; do
    rm -rf "$scratch/amb-$kind"
    rc=0
    ambient "$kind" timeout 240 bash "$root/scripts/$smoke" >"$out" 2>&1 </dev/null || rc=$?
    if (( rc != 0 )); then
      fail "$name: $smoke exited $rc under the $kind ambient; first failing line: $(grep -m1 -E 'FAIL|rror|Terminated' "$out" || tail -n1 "$out")"
    fi
  done
}

if run_case process-repo-status; then
  cat > "$scratch/process-repo.sh" <<'FIXTURE'
set -uo pipefail
root="$1"; repo="$2"; mode="$3"; stub_rc="$4"
source "$root/scripts/tick.sh"
set +e
run_heartbeat() { :; }
warn_if_vendor_stale() { :; }
ensure_tmux_viewer() { :; }
sweep_repo_retention() { :; }
_process_repo_locked() {
  if [[ "$STUB_RC" == internal-failure ]]; then
    false
    touch "$repo/body-continued"
    return 0
  fi
  return "$STUB_RC"
}
export STUB_RC="$stub_rc"
rc=0
case "$mode" in
  suspended) process_repo "$repo" "" >/dev/null 2>&1 || rc=$? ;;
  live) ( set -e; process_repo "$repo" "" >/dev/null 2>&1 ); rc=$? ;;
esac
[[ ! -d "$repo/state/.tick.lock" ]] || { echo "lock left behind" >&2; exit 99; }
exit "$rc"
FIXTURE
  repo="$scratch/pr-repo"
  mkdir -p "$repo/state"
  printf 'stages: []\n' > "$repo/state/state.yaml"
  printf '{"halted":false}\n' > "$repo/state/budget.json"
  for mode in suspended live; do
    for stub_rc in 0 1; do
      rc=0
      ambient bare bash "$scratch/process-repo.sh" "$root" "$repo" "$mode" "$stub_rc" >/dev/null 2>&1 || rc=$?
      [[ "$rc" == "$stub_rc" ]] || fail "process-repo-status: with the locked body returning $stub_rc and errexit $mode, process_repo returned $rc"
    done
  done
  rc=0
  ambient bare bash "$scratch/process-repo.sh" "$root" "$repo" live internal-failure || rc=$?
  [[ "$rc" == 1 && ! -e "$repo/body-continued" ]] || fail "process-repo-status: live tick continued after a failing command inside the locked body"
  printf 'PASS process-repo-status\n'
fi

if run_case schema-fixtures-only; then
  tree="$scratch/schema-tree"
  mkdir -p "$tree/scripts" "$tree/schemas" "$tree/state"
  cp "$root/scripts/state-schema-smoke.sh" "$tree/scripts/"
  cp "$root/schemas/state.yaml.json" "$tree/schemas/"
  export AMB_DIR="$scratch/amb-schema"
  home="$AMB_DIR/home"
  mkdir -p "$home/repos/emergence-lab/state"
  poison='stages: not-a-list
unknown_top_level_field: true
'
  printf '%s' "$poison" > "$tree/state/state.yaml"
  printf '%s' "$poison" > "$home/repos/emergence-lab/state/state.yaml"
  rc=0
  ambient bare bash "$tree/scripts/state-schema-smoke.sh" >"$scratch/schema-poisoned" 2>&1 </dev/null || rc=$?
  (( rc == 0 )) || fail "schema-fixtures-only: with poisoned live state files the smoke exited $rc; first failing line: $(grep -m1 -E 'FAIL|rror' "$scratch/schema-poisoned" || tail -n1 "$scratch/schema-poisoned")"
  rm -rf "$tree/state" "$home/repos"
  rc=0
  ambient bare bash "$tree/scripts/state-schema-smoke.sh" >"$scratch/schema-absent" 2>&1 </dev/null || rc=$?
  (( rc == 0 )) || fail "schema-fixtures-only: with no live state files at all the smoke exited $rc; first failing line: $(grep -m1 -E 'FAIL|rror' "$scratch/schema-absent" || tail -n1 "$scratch/schema-absent")"
  unset AMB_DIR
  printf 'PASS schema-fixtures-only\n'
fi

if run_case schema-rejections-kept; then
  grep -q 'verifer_tokens' "$root/scripts/state-schema-smoke.sh" || fail "schema-rejections-kept: the misspelled-field rejection fixture is gone"
  grep -q 'made_up_integration_field' "$root/scripts/state-schema-smoke.sh" || fail "schema-rejections-kept: the integration-level rejection fixture is gone"
  rc=0
  ambient bare bash -c '
    cd "$1"
    printf "version: 1\ncurrent_stage: null\nstages: []\nbogus_field: 1\n" > "$2/bogus.yaml"
    for py in python3 "$(brew --prefix jupyterlab 2>/dev/null || true)/libexec/bin/python3"; do
      if "$py" -c "import jsonschema, yaml" 2>/dev/null; then
        "$py" -c "
import json, sys, yaml, jsonschema
schema = json.load(open(sys.argv[1])); data = yaml.safe_load(open(sys.argv[2]))
sys.exit(0 if list(jsonschema.Draft202012Validator(schema).iter_errors(data)) else 1)" \
          "$1/schemas/state.yaml.json" "$2/bogus.yaml"
        exit $?
      fi
    done
    exit 2' _ "$root" "$scratch" || rc=$?
  [[ "$rc" != 2 ]] || fail "schema-rejections-kept: no python on this host has jsonschema and yaml; the smoke must find one or fail with an environment message"
  (( rc == 0 )) || fail "schema-rejections-kept: the real schema accepted a document with an unknown top-level field"
  printf 'PASS schema-rejections-kept\n'
fi

if run_case gate-smoke; then smoke_green gate-smoke gate-smoke.sh; printf 'PASS gate-smoke\n'; fi
if run_case escalations-smoke; then smoke_green escalations-smoke escalations-smoke.sh; printf 'PASS escalations-smoke\n'; fi
if run_case outlier-warning-smoke; then smoke_green outlier-warning-smoke outlier-warning-smoke.sh; printf 'PASS outlier-warning-smoke\n'; fi
if run_case state-schema-smoke; then smoke_green state-schema-smoke state-schema-smoke.sh; printf 'PASS state-schema-smoke\n'; fi

if run_case outlier-defaults-kept; then
  grep -q 'outlier_kill_multiple="${AUTOMETTA_OUTLIER_KILL_MULTIPLE:-15}"' "$root/scripts/heartbeat.sh" \
    || fail "outlier-defaults-kept: the default outlier kill multiple is no longer 15"
  grep -q 'outlier_total_kill_multiple="${AUTOMETTA_OUTLIER_TOTAL_KILL_MULTIPLE:-40}"' "$root/scripts/heartbeat.sh" \
    || fail "outlier-defaults-kept: the default total-token kill multiple is no longer 40"
  printf 'PASS outlier-defaults-kept\n'
fi

if run_case freeze-gate; then
  tree="$scratch/freeze-tree"
  git init -q "$tree"
  git -C "$tree" -c user.name=Fixture -c user.email=fixture@local -c core.hooksPath=/dev/null commit -q --allow-empty -m fixture
  mkdir -p "$tree/scripts" "$tree/stage-cards"
  smoke=scripts/fixture-smoke.sh
  card=stage-cards/01-fixture.md
  marker=AUTOMETTA-CONTRACT-
  printf '# %sBEGIN card=%s\ntrue\n# %sEND\n' "$marker" "$card" "$marker" >"$tree/$smoke"
  digest="$(bash "$root/scripts/check-contract-test-gate.sh" print "$tree/$smoke")"
  printf '## Contract test\n\n- **Test file:** `%s`\n- **Assertions digest:** `%s`\n' "$smoke" "$digest" >"$tree/$card"
  (cd "$tree" && ambient bare bash "$root/scripts/check-contract-test-gate.sh" --worktree >"$scratch/gate" 2>&1) ||
    fail "freeze-gate: matched fixture refused: $(head -n1 "$scratch/gate")"
  printf '# %sBEGIN card=%s\nfalse\n# %sEND\n' "$marker" "$card" "$marker" >"$tree/$smoke"
  rc=0
  (cd "$tree" && ambient bare bash "$root/scripts/check-contract-test-gate.sh" --worktree >"$scratch/gate" 2>&1) || rc=$?
  [[ "$rc" == 1 ]] && grep -Fq 'frozen assertions changed' "$scratch/gate" ||
    fail "freeze-gate: changed assertions with a stale digest were not refused"
  printf 'PASS freeze-gate\n'
fi
# AUTOMETTA-CONTRACT-END
