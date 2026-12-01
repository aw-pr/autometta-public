#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/185-shared-card-preflight.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root" PHAT_CONTROLLER_HOME="$tmp/controller" AUTOMETTA_HOME="$tmp/controller"
mkdir -p "$tmp/controller" "$tmp/repo/state" "$tmp/repo/stage-cards" "$tmp/repo/tests"
repo="$tmp/repo"
git -C "$repo" init -qb dev
printf 'exit 0\n' >"$repo/tests/regression.sh"
fixture() {
  cat >"$repo/stage-cards/02-feature.md" <<'CARD'
# Stage card 02-feature

## Metadata

- **Worker:** GPT-6.2 Sol
- **Verifier:** Claude Sonnet 5.5
- **Dispatch:** serial
- **Open decisions:** none
- **Pairing rationale:** Cross-family inspection.

## Objective

Repair rendered output.

## Inputs

- `tests/regression.sh`

## Deliverables

1. Repair the output.

## Acceptance criteria

1. Both seats run `bash tests/regression.sh`.
2. The worker saves screenshots under the stage UAT directory. The verifier independently inspects the screenshots.

## Constraints

Keep the independent evidence.

## Contract test

- **Test file:** None

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 20 minutes
CARD
  printf '{"stages":[{"id":"01-parent","status":"pending"}]}\n' >"$repo/state/state.yaml"
}
check_refusal() {
  local complaint="$1" card="$repo/stage-cards/02-feature.md"
  cp "$repo/state/state.yaml" "$tmp/before"
  for validator in lint queue; do
    if [[ "$validator" == lint ]]; then args=("$root/scripts/card-lint.sh" --strict "$card")
    else args=("$root/scripts/add-stage.sh" "$repo" "$card"); fi
    if "${args[@]}" >"$tmp/output" 2>&1; then
      echo "FAIL: $validator accepted $complaint" >&2; return 1
    fi
    grep -Eiq "$complaint" "$tmp/output" || { cat "$tmp/output" >&2; return 1; }
    cmp "$tmp/before" "$repo/state/state.yaml"
  done
}
fixture
"$root/scripts/card-lint.sh" --strict "$repo/stage-cards/02-feature.md"
"$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/02-feature.md"
fixture
printf '\n%s\n' '- **Gate:** queue-empty' '- **Depends on:** 01-parent' >>"$repo/stage-cards/02-feature.md"
check_refusal '([Gg]ate.*[Dd]epends on|[Dd]epends on.*[Gg]ate)'
fixture
sed -i.bak 's/The worker saves screenshots/The verifier saves screenshots/' "$repo/stage-cards/02-feature.md"
check_refusal '(verifier.*(screenshot|persist|write)|screenshot.*verifier)'
fixture
sed -i.bak 's/bash tests\/regression.sh/bash tests\/missing.sh/' "$repo/stage-cards/02-feature.md"
check_refusal 'tests/missing.sh'
# AUTOMETTA-CONTRACT-END
echo 'PASS: preflight findings match queue admission'
