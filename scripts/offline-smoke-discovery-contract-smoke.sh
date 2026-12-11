#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { echo "FAIL: 240-offline-smoke-discovery: $*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/240-offline-smoke-discovery.md

export AUTOMETTA_HOME="$scratch/outer" PHAT_CONTROLLER_HOME="$scratch/legacy"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$PHAT_CONTROLLER_HOME"
repo="$scratch/repo"
git init -q "$repo"
mkdir "$repo/scripts"
export PROOF="$scratch/ran" OUTER="$AUTOMETTA_HOME" LEGACY="$PHAT_CONTROLLER_HOME"
cat >"$repo/scripts/example-smoke.sh" <<'FIXTURE'
#!/usr/bin/env bash
[[ "$AUTOMETTA_HOME" == "$PHAT_CONTROLLER_HOME" && -d "$AUTOMETTA_HOME" &&
   "$AUTOMETTA_HOME" != "$OUTER" && "$AUTOMETTA_HOME" != "$LEGACY" ]] || exit 99
echo "fixture ran" >>"$PROOF"
exit "${FIXTURE_STATUS:-0}"
FIXTURE
printf '#!/bin/sh\necho live >>"$PROOF"\nexit 98\n' >"$repo/scripts/sdk-cache-smoke.sh"
chmod 755 "$repo/scripts/sdk-cache-smoke.sh"
run_suite() (
  cd "$repo"
  source "$root/scripts/phat-controller.sh"
  pc_run_offline_smokes "$repo" "$scratch/log"
)
for mode in 755 644; do
  chmod "$mode" "$repo/scripts/example-smoke.sh"
  : >"$PROOF"
  run_suite || fail "mode $mode success fixture was refused"
  [[ "$(cat "$PROOF")" == "fixture ran" ]] || fail "mode $mode smoke did not run exactly once, or live smoke ran"
done
: >"$PROOF"
rc=0
FIXTURE_STATUS=7 run_suite || rc=$?
[[ "$rc" == 1 && "$(cat "$PROOF")" == "fixture ran" ]] || fail "non-executable smoke failure was lost"

# Existing linked-worktree config guard and hermetic homes stay binding.
bash "$root/scripts/hermetic-smokes-contract-smoke.sh" guard-clean guard-change guard-other-key guard-homes guard-exit
for fixer_case in s-fresh s-retry; do
  bash "$root/scripts/fixer-role-follow-ups-contract-smoke.sh" "$fixer_case"
done

# The caller of stage 210's gate case is a clean repository.
tree="$scratch/clean"
git init -q "$tree"
mkdir "$tree/scripts"
cp "$root/scripts/red-smokes-green-contract-smoke.sh" "$root/scripts/check-contract-test-gate.sh" "$tree/scripts/"
git -C "$tree" add .
git -C "$tree" -c user.name=Fixture -c user.email=fixture@local -c core.hooksPath=/dev/null commit -qm fixture
bash "$tree/scripts/red-smokes-green-contract-smoke.sh" freeze-gate

# Invalid live artefacts in both original glob locations must be irrelevant.
tree="$scratch/poison"
mkdir "$tree"
cp -R "$root/scripts" "$root/schemas" "$root/templates" "$tree/"
cp "$root/op-refs.sh" "$tree/"
mkdir -p "$tree/state/verifiers" "$tree/state/uat/example/attempt-1"
printf '{"verifier_identity":null}\n' >"$tree/state/verifiers/stale.json"
cp "$tree/state/verifiers/stale.json" "$tree/state/uat/example/attempt-1/verifier.json"
bash "$tree/scripts/verdict-class-contract-smoke.sh"

# AUTOMETTA-CONTRACT-END
echo "PASS: 240-offline-smoke-discovery"
