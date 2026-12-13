#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/304-claims-lessons.md
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
unset AUTOMETTA_ROOT GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
export HOME="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export PROPOSALS_LEDGER_PATH="$tmp/lessons.jsonl" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$tmp/sample" "$AUTOMETTA_HOME"
for pair in 0001:scripts/proposals.sh 0002:skills/log/SKILL.md 0003:lib/core 0004:wrong/path 0005:scripts 0006:other/entry; do
  jq -nc --arg id "P-20261211-${pair%:*}" --arg path "${pair#*:}" \
    '{id:$id,event:"proposed",agent:"Fixture Reviewer <fixture@local>",recorded_at:"2026-12-11T12:00:00Z",title:"Check claims",kind:"script",target:["scripts/proposals.sh"],change:"Test the lesson lookup behaviour.",evidence:["fixture"],advice:$path,applies_to:$path,share_advice:true}
     + (if $path == "other/entry" then {capability:"orchestration"} else {} end)' >>"$PROPOSALS_LEDGER_PATH"
done
sh="$root/scripts/proposals.sh"
"$sh" lint >/dev/null
want='["P-20261211-0002","P-20261211-0001","P-20261211-0003"]'
case "${1:-paragraph}" in
  paragraph)
    cat >"$tmp/card" <<'CARD'
## Constraints

Path claims: `scripts/proposals.sh`, `skills/log/SKILL.md`.
  Path claims:   lib/core/file.py , scripts/proposals.sh
CARD
    ;;
  punctuation)
    want='["P-20261211-0003"]'
    cat >"$tmp/card" <<'CARD'
## Constraints
        Path claims: lib/core.
CARD
    ;;
  existing)
    cat >"$tmp/card" <<'CARD'
## Metadata
- **Path claims:** scripts/proposals.sh
## Path claims
- `skills/log/SKILL.md`
## Inputs (read these in your own context)
- `lib/core/file.py`
CARD
    ;;
  ignored)
    want='[]'
    cat >"$tmp/card" <<'CARD'
## Constraints
```md
Path claims: wrong/path
```
~~~
Path claims: wrong/path
~~~
<!--
Path claims: wrong/path
-->
Example Path claims: wrong/path
- Path claims: wrong/path
**Path claims:** wrong/path
Path claims: /wrong/path, ../wrong/path, wrong/pathology
## Notes
Path claims: wrong/path
CARD
    ;;
  *) exit 2 ;;
esac
"$sh" match "$tmp/sample" --role orchestrator --json | jq -e 'map(.id) == ["P-20261211-0006"]' >/dev/null ||
  { echo "FAIL: 304: orchestrator must select only its tag" >&2; exit 1; }
for role in author worker verifier; do
  got="$("$sh" match "$tmp/sample" "$tmp/card" --role "$role" --json)"
  jq -e --argjson want "$want" 'type == "array" and map(.id) == $want' <<<"$got" >/dev/null ||
    { echo "FAIL: 304: $role expected $want, got $got" >&2; exit 1; }
done
# AUTOMETTA-CONTRACT-END
echo 'PASS: 304-claims-lessons'
