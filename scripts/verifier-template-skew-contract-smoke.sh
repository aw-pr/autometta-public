#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 276-verifier-template-skew: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/276-verifier-template-skew.md
export HOME="$tmp/home" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_DRY_RUN=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
repo="$tmp/repo"
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$repo"/{templates,stage-cards,state/envelopes}
cd "$repo"
card=stage-cards/90-example.md
template=templates/verifier-prompt.md
cp "$root/$template" "$template"
cat > "$card" <<'CARD'
# Stage card 90: Example

## Metadata

- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>

## Acceptance criteria

1. The total is correct.

## Contract test

- **Test file:** None
CARD
printf '%s\n' '{"status":"partial","notes":"Quote <<new-field>> in the report."}' > state/envelopes/90-example.json
git init -q -b dev
git add "$card" "$template"
git -c user.name=fixture -c user.email=fixture@local -c core.hooksPath=/dev/null commit -qm base
render() {
  rc=0
  bash "$root/scripts/spawn-verifier.sh" "$repo/$card" "$repo" >"$tmp/out" 2>"$tmp/err" || rc=$?
}
case "${1:-}" in ''|'<<new-field>>'|'<<extra>>') ;; *) fail 'unknown field case';; esac
render
[[ "$rc" == 0 ]] || fail "stock template refused: $(tail -n 3 "$tmp/err")"
grep -Fxq -- '- Evidence directory: `state/uat/90-example/verifier/`' "$tmp/out" || fail "evidence directory missing"
grep -Fq 'Worker notes: Quote <<new-field>> in the report.' "$tmp/out" || fail "worker data lost"
if grep -Fq '<<new-field>>' "$tmp/err"; then fail "worker data treated as a template field"; fi
for field in '<<new-field>>' '<<extra>>'; do
  [[ -z "${1:-}" || "$1" == "$field" ]] || continue
  cp "$root/$template" "$template"
  printf '\n- Additional instruction: %s\n' "$field" >> "$template"
  render
  [[ "$rc" == 1 ]] || fail "$field: expected refusal, got exit $rc"
  grep -F 'verifier-prompt.md' "$tmp/err" | grep -F -- "$field" >/dev/null ||
    fail "$field: diagnostic must name template and unresolved field on the same line"
  if grep -q '[^[:space:]]' "$tmp/out"; then fail "$field: refused render emitted prompt or PID"; fi
done
# AUTOMETTA-CONTRACT-END
printf 'PASS: verifier-template-skew\n'
