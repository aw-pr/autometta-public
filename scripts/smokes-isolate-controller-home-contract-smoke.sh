#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/258-smokes-isolate-controller-home.md
fail() { echo "FAIL: 258-smokes-isolate-controller-home: $1: $2" >&2; exit 1; }

# Smokes that build their own controller home and must ignore a foreign AUTOMETTA_HOME.
isolated_smokes=(
  scripts/adjudicated-spend-smoke.sh
  scripts/alerts-table-smoke.sh
  scripts/cap-resolution-smoke.sh
  scripts/fleet-ticker-smoke.sh
  scripts/installed-build-warning-smoke.sh
  scripts/live-share-smoke.sh
  tests/drain-scope-smoke.sh
)

# Frozen blocks hold the only offending export; a worker may not edit them.
frozen_exempt=(
  scripts/agent-activity-smoke.sh
  scripts/agent-burn-smoke.sh
)

tree_digest() {
  ( cd "$1" && find . | LC_ALL=C sort && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 cksum 2>/dev/null )
}

case_decoy_home() {
  local tmp decoy before smoke out status
  tmp="$(mktemp -d)"
  decoy="$tmp/decoy"
  mkdir -p "$decoy"
  printf 'version: 1\ntoken_cap_total: 7\n' > "$decoy/config.yaml"
  before="$(tree_digest "$decoy")"
  for smoke in "${isolated_smokes[@]}"; do
    [[ -f "$root/$smoke" ]] || fail decoy_home "$smoke is missing"
    out="$tmp/out.log"
    status=0
    ( cd "$root" && env -u PHAT_CONTROLLER_HOME AUTOMETTA_HOME="$decoy" timeout 300 bash "$smoke" </dev/null >"$out" 2>&1 ) || status=$?
    if [[ $status -ne 0 ]]; then
      fail decoy_home "$smoke exited $status under a foreign AUTOMETTA_HOME: $(grep -m1 -E 'FAIL|rror' "$out" | cut -c1-160)"
    fi
    [[ "$(tree_digest "$decoy")" == "$before" ]] || fail decoy_home "$smoke read or wrote the foreign controller home"
  done
  rm -rf "$tmp"
}

case_static() {
  local f code offenders=()
  shopt -s nullglob
  for f in "$root"/scripts/*-smoke.sh "$root"/tests/*-smoke.sh; do
    local rel="${f#"$root"/}" skip=""
    [[ "$rel" == scripts/smokes-isolate-controller-home-contract-smoke.sh ]] && continue
    for e in "${frozen_exempt[@]}"; do [[ "$rel" == "$e" ]] && skip=1; done
    [[ -n "$skip" ]] && continue
    code="$(grep -vE '^[[:space:]]*#' "$f" || true)"
    grep -qE '(^|[^A-Za-z_])PHAT_CONTROLLER_HOME=' <<<"$code" || continue
    grep -qE '(^|[^A-Za-z_$"{])AUTOMETTA_HOME=' <<<"$code" || offenders+=("$rel")
  done
  [[ ${#offenders[@]} -eq 0 ]] || fail static "PHAT_CONTROLLER_HOME set without AUTOMETTA_HOME in: ${offenders[*]}"
}

cases=(decoy_home static)
if [[ $# -gt 0 ]]; then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "$1" "unknown case"
  cases=("$1")
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 258-smokes-isolate-controller-home"
