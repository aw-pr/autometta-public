#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/302-canonical-ledger.md
fail() { echo "FAIL: 302: $*" >&2; exit 1; }
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
unset AUTOMETTA_ROOT PROPOSALS_LEDGER_PATH GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
export HOME="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null AUTOMETTA_AGENT='Fixture Reviewer <fixture@local>'
main="$tmp/main checkout"
batch="$tmp/batch"
mkdir -p "$AUTOMETTA_HOME" "$tmp/sample"
for tree in "$main" "$batch"; do
  git init -q "$tree"
  mkdir -p "$tree/scripts" "$tree/memory" "$tree/schemas"
  cp "$root/scripts/"{proposals,resolve-root,subscribers,facts-lint}.sh "$tree/scripts/"
  cp "$root/schemas/proposals-ledger.json" "$tree/schemas/"
done
ln -s "$main" "$tmp/alias"
canonical="$main/memory/proposals.jsonl"
local_file="$batch/memory/proposals.jsonl"
writer="$main/scripts/proposals.sh"
other="$batch/scripts/proposals.sh"
add=(add --title Fixture-write --kind script --target scripts/x.sh --change 'Exercise the configured ledger.' --evidence fixture --advice 'Check the chart.' --applies-to src/chart.js --share-advice)
printf '## Inputs\n- `src/chart.js`\n' >"$tmp/card"
id="$("$writer" "${add[@]}")"
[[ -n "$id" && -s "$canonical" ]] || fail "unconfigured checkout add"
open_id="$("$writer" "${add[@]}" --applies-to other/open)"
target="$("$writer" "${add[@]}" --applies-to other/target --repo sample --evidence state/verifiers/cited.json)"
printf 'autometta_root: "%s"\n' "$main" >"$AUTOMETTA_HOME/config.yaml"
AUTOMETTA_ROOT="$tmp/alias" "$writer" approve "$id" --note fixture >/dev/null
[[ "$(jq -sr '.[-1].event' "$canonical")" == approved ]] || fail "physical alias refused"
cp "$canonical" "$tmp/before"
cp "$canonical" "$local_file"
cp "$local_file" "$tmp/local"
assert_match() {
  "$other" match "$tmp/sample" "$tmp/card" --role author --json |
    jq -e --arg want "$1" 'map(.id) == [$want]' >/dev/null || fail "unexpected match source"
}
case "${1:-guard}" in
  guard|env)
    if [[ "${1:-guard}" == env ]]; then
      printf 'autometta_root: "%s"\n' "$batch" >"$AUTOMETTA_HOME/config.yaml"
      export AUTOMETTA_ROOT="$main"
    fi
    export PROPOSALS_LEDGER_PATH=''
    for verb in add approve reject merge card land dismiss; do
      case "$verb" in
        add) args=("${add[@]}") ;;
        approve|reject) args=("$verb" "$open_id" --note fixture) ;;
        merge) args=(merge "$open_id" --into "$target") ;;
        card) args=(card "$id" --stage 01-fixture) ;;
        land) args=(land "$id" --commit abc1234) ;;
        dismiss) args=(dismiss --repo sample --evidence fixture --note fixture) ;;
      esac
      rc=0
      "$other" "${args[@]}" >"$tmp/out" 2>"$tmp/err" || rc=$?
      [[ $rc == 1 ]] || fail "batch $verb exited $rc, expected refusal"
      grep -Fq "$main" "$tmp/err" && grep -Fq "$batch" "$tmp/err" || fail "$verb must name both roots"
      [[ ! -s "$tmp/out" ]] || fail "$verb reported success"
    done ;;
  reads)
    : >"$local_file"
    cp "$local_file" "$tmp/local"
    assert_match "$id"
    "$other" show "$id" | jq -se 'map(.event) == ["proposed","approved"]' >/dev/null || fail "show missed canonical history"
    "$other" list --status approved | grep -Fq "$id" || fail "list missed canonical proposal" ;;
  routes)
    mkdir -p "$batch/bin" "$AUTOMETTA_HOME/subscribers" "$tmp/sample/state/verifiers"
    cp "$root/bin/autometta" "$batch/bin/"
    : >"$local_file"
    cp "$local_file" "$tmp/local"
    "$batch/bin/autometta" proposals show "$id" | jq -se 'map(.event) == ["proposed","approved"]' >/dev/null || fail "launcher missed history"
    "$other" lint "$local_file" | grep -Fq '0 proposals' || fail "explicit lint operand"
    printf 'repo_path: "%s"\nenabled: true\n' "$tmp/sample" >"$AUTOMETTA_HOME/subscribers/sample.yaml"
    for key in cited fresh; do
      printf '{"additional_findings":"HARNESS: %s"}\n' "$key" >"$tmp/sample/state/verifiers/$key.json"
    done
    expected=$'sample\tfresh\tstate/verifiers/fresh.json\tHARNESS: fresh'
    [[ "$("$writer" unlifted)" == "$expected" ]] || fail "canonical citation control"
    missing=""
    [[ "$("$other" unlifted)" == "$expected" ]] || missing="unlifted"
    "$other" lint | grep -Fq '3 proposals' || missing="$missing lint"
    [[ -z "$missing" ]] || fail "batch missed canonical ledger in $missing" ;;
  override)
    export PROPOSALS_LEDGER_PATH="$tmp/override"
    override_id="$("$other" "${add[@]}")"
    [[ -s "$PROPOSALS_LEDGER_PATH" && -n "$override_id" ]] || fail "explicit ledger missing"
    assert_match "$override_id"
    "$other" show "$override_id" | jq -se 'map(.event) == ["proposed"]' >/dev/null || fail "override history" ;;
  *) fail "unknown case" ;;
esac
cmp -s "$canonical" "$tmp/before" && cmp -s "$local_file" "$tmp/local" || fail "checkout ledger changed"
[[ ! -e "$canonical.lock" && ! -e "$local_file.lock" ]] || fail "stray lock"
# AUTOMETTA-CONTRACT-END
echo 'PASS: 302-canonical-ledger'
