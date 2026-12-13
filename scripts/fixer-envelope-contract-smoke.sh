#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
fail() { printf 'FAIL: stage-cards/308-fixer-envelope.md: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/308-fixer-envelope.md
script_dir="$root/scripts"
role=fixer
AUTOMETTA_FIX_VERDICT=fixture
AUTOMETTA_FIX_BASE=base
AUTOMETTA_FIX_START=start
AUTOMETTA_FIX_ROUND=3
eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/; /^render_prompt\(\) \{/,/^\}/' "$script_dir/spawn-worker.sh")"
prompt="$(render_prompt "$root" "$root/stage-cards/308-fixer-envelope.md" fixture 90-fixture fixture None)" || fail "render failed"
[[ "$prompt" == *$'\n## This dispatch\n'* ]] || fail "missing dispatch heading"
case "${1:-guidance}" in
  guidance)
    prefix="${prompt%%$'\n## This dispatch\n'*}"
    rule='Skip refused clean-up and proceed to the envelope. Write the envelope with a command of its own. Never chain it after another command. If the write is refused, retry the write alone once immediately. If that fails, report the missing envelope and stop. Never ask for approval.'
    [[ "$prefix" == *$'\n\n'"$rule"$'\n\nAs your final action, write the JSON envelope at the path below.'* ]] ||
      fail "missing standalone envelope instruction before the final action" ;;
  dispatch)
    dispatch="${prompt#*$'\n## This dispatch\n'}"
    for line in '- Round: 3' '- Envelope: state/fixers/90-fixture.json'; do
      grep -Fxq -- "$line" <<<"$dispatch" || fail "missing $line"
    done ;;
  *) fail "unknown case" ;;
esac
# AUTOMETTA-CONTRACT-END
printf 'PASS fixer envelope\n'
