#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/188-live-lesson-lookup.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export PROPOSALS_LEDGER_PATH="$tmp/proposals.jsonl"
mkdir -p "$tmp/controller" "$tmp/sample/stage-cards" "$tmp/sample/src"
mkdir -p "$tmp/controller/subscribers" "$tmp/else/sample"
printf 'repo_path: "%s"\nenabled: true\n' "$tmp/sample" >"$tmp/controller/subscribers/sample.yaml"
touch "$tmp/sample/src/chart.js"
card="$tmp/sample/stage-cards/04-chart.md"
cat >"$card" <<'CARD'
# Stage card 04-chart

## Inputs

- `src/chart.js`

## Deliverables

1. Keep the chart accessible.
CARD
export AUTOMETTA_AGENT='Fixture Reviewer <fixture@local>'
add() {
  "$root/scripts/proposals.sh" add --title "$1" --kind skill --target templates/verifier-prompt.md --applies-to "$2" \
    --change 'Scoped fixture details' --evidence 'private-note#123' --repo "$3" --advice "$4"
}
relevant="$(add 'Check the role that saves the capture' src/chart.js sample 'The worker saves the capture. The verifier inspects it.')"
other="$(add 'Other subscriber' src/chart.js elsewhere 'Private subscriber text.')"
closed="$(add 'Retired workaround' src/chart.js sample 'Retired advice.')"
"$root/scripts/proposals.sh" reject "$closed" --note 'No longer relevant.' >/dev/null
match() { "$root/bin/autometta" lessons match "$tmp/sample" "$card" --role "$1" "${@:2}"; }
match author --json >"$tmp/first"
jq -e --arg id "$relevant" 'type=="array" and length==1 and .[0].id==$id and (.[0].advice|contains("worker saves"))' "$tmp/first" >/dev/null
match worker >"$tmp/hint"
grep -Fq "$relevant" "$tmp/hint"
if grep -Fq -e "$other" -e "$closed" -e 'Private subscriber text' -e 'private-note#123' "$tmp/hint"; then exit 1; fi
cp "$card" "$tmp/else/sample/card.md"
"$root/bin/autometta" lessons match "$tmp/else/sample" "$tmp/else/sample/card.md" --role worker >"$tmp/collision"
if grep -Fq "$relevant" "$tmp/collision"; then echo 'FAIL: unrelated same-basename checkout received private advice' >&2; exit 1; fi
for n in 1 2 3 4; do add "Lesson $n" src/chart.js sample "Brief check $n." >/dev/null; done
match worker --json >"$tmp/a"
match worker --json >"$tmp/b"
cmp "$tmp/a" "$tmp/b"
match worker >"$tmp/bounded"
test "$(wc -c <"$tmp/bounded")" -le 300
jq -e 'length==3 and ([.[].id]|unique|length)==3' "$tmp/a" >/dev/null
printf '# Unrelated card\n\n## Inputs\n\n- `src/other.js`\n' >"$card"
match verifier >"$tmp/empty"
test ! -s "$tmp/empty"
shared="$("$root/scripts/proposals.sh" add --title 'Source repo private context' --kind skill --target templates/verifier-prompt.md --capability browser-evidence --share-advice --advice 'Check which role owns the screenshots.' --change 'Private description.' --evidence 'private/source#45' --repo elsewhere)"
printf '%s\n' '- **Capabilities:** browser-evidence' >>"$card"
match verifier >"$tmp/shared"
grep -Fq "$shared" "$tmp/shared"
grep -Fq 'Check which role owns' "$tmp/shared"
if grep -Fq -e 'Source repo private' -e 'Private description' -e 'private/source' "$tmp/shared"; then exit 1; fi
"$root/scripts/proposals.sh" lint >/dev/null
# AUTOMETTA-CONTRACT-END
echo 'PASS: scoped, bounded live lesson selection'
