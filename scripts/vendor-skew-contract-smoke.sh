#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 306-vendor-skew: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/306-vendor-skew.md
export HOME="$tmp" AUTOMETTA_ROOT="$tmp/upstream" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_DRY_RUN=1 GIT_CEILING_DIRECTORIES="$tmp"
mkdir -p "$AUTOMETTA_ROOT/scripts" "$AUTOMETTA_ROOT/templates"
cp "$root"/scripts/{vendor-set,spawn-verifier,resolve-root,budget,models}.sh "$AUTOMETTA_ROOT/scripts/"
mv "$AUTOMETTA_ROOT/scripts/spawn-verifier.sh" "$AUTOMETTA_ROOT/scripts/renderer.sh"
cat > "$AUTOMETTA_ROOT/scripts/spawn-verifier.sh" <<'GUARD'
#!/usr/bin/env bash
if [[ $# != 1 || "$1" != "--check-template=templates/verifier-prompt.md" ]]; then
  mkdir "$HOME/unsafe-argv"
  exit 90
fi
exec bash "$AUTOMETTA_ROOT/scripts/renderer.sh" "$1"
GUARD
chmod +x "$AUTOMETTA_ROOT/scripts/spawn-verifier.sh"
source "$AUTOMETTA_ROOT/scripts/vendor-set.sh"
mkdir "$tmp/local copy"
cd "$tmp/local copy"
while IFS= read -r f; do
  mkdir -p "$(dirname "$f")"
  cp "$root/$f" "$f"
  cp "$root/$f" "$AUTOMETTA_ROOT/$f"
done < <(autometta_vendored_files)
template=templates/verifier-prompt.md
autometta_write_vendor_stamp .autometta-vendor 0000000
mode="${1:-filled}"
expected=1
field='<<future-proof-slot>>'
case "$mode" in
  filled|batch)
    sed "s/<<stage-id>>/$field/g" "$root/$template" > "$template"
    if [[ "$mode" == batch ]]; then
      rm .autometta-vendor
      expected=2
    fi ;;
  drift) printf '\nExtra %s\n' "$field" >> "$template" ;;
  legacy)
    expected=2
    cat > "$AUTOMETTA_ROOT/scripts/renderer.sh" <<'OLD'
printf 'probe\n' >> "$HOME/probe.log"
printf 'usage: spawn-verifier.sh <stage-card-path> <repo-root> [work-dir]\n' >&2
exit 1
OLD
    ;;
  missing) rm "$template" ;;
  source|both)
    expected=2
    export AUTOMETTA_ROOT="$tmp/absent"
    if [[ "$mode" == both ]]; then rm .autometta-vendor; fi ;;
  stock) expected=0 ;;
  valid) sed 's/<<stage-id>>/example/g' "$root/$template" > "$template"; expected=0 ;;
  prose) printf '\nEditorial change\n' >> "$template" ;;
  *) fail "unknown case" ;;
esac
snapshot() {
  (cd "$tmp" && find . -print && find . -type f -exec shasum -a 256 {} +) | LC_ALL=C sort
}
before="$(snapshot)"
rc=0
out="$(bash scripts/autometta-vendor-check.sh 2>&1)" || rc=$?
if [[ "$mode" == legacy ]]; then
  [[ -f "$tmp/probe.log" ]] && printf 'probe\n' | cmp -s - "$tmp/probe.log" || fail "expected exactly one safe legacy probe"
  rm "$tmp/probe.log"
fi
[[ "$(snapshot)" == "$before" ]] || fail "fixture files or directories changed"
case "$mode" in
  filled|drift|batch)
    grep -Fq "$field" "$template" || fail "fixture missing field"
    hits="$(printf '%s\n' "$out" | grep -F "$template" | grep -F "$field" || true)"
    [[ -n "$hits" && "$hits" != *$'\n'* ]] || fail "$mode: expected one template and field diagnostic (exit $rc)"
    [[ "$out" != *'contract is current'* ]] || fail "false current verdict"
    [[ "$hits" == *'unsupported verifier template field'* ]] || fail "missing guard diagnostic"
    [[ "$out" == *'single verifier'* && "$out" == *'edit templates/verifier-prompt.md'* ]] || fail "missing manual remedy"
    if [[ "$mode" == batch ]]; then
      [[ "$out" == *'no .autometta-vendor'* ]] || fail "lost setup error"
    else
      [[ "$out" == *"DRIFT  $template"* && "$out" == *'5 up to date, 0 filled, 1 drifted, 0 missing locally.'* ]] || fail "wrong drift count"
      [[ "$out" != *"FILLED $template"* ]] || fail "incompatible fill accepted"
    fi ;;
  *)
    [[ "$out" != *'unsupported verifier template field'* && "$out" != *"$field"* ]] || fail "false skew"
    case "$mode" in
      legacy) [[ "$out" == *'single verifier validation unavailable'* && "$out" != *'contract is current'* ]] || fail "legacy probe misclassified" ;;
      missing) [[ "$out" == *"GONE   $template"* ]] || fail "missing template lost" ;;
      source) [[ "$out" == *'canonical Autometta checkout not found'* ]] || fail "missing source lost" ;;
      both) [[ "$out" == *'no .autometta-vendor'* && "$out" != *'checkout not found'* ]] || fail "stamp must take precedence" ;;
      stock) [[ "$out" == *'contract is current'* ]] || fail "stock not current" ;;
      valid) [[ "$out" == *"FILLED $template"* ]] || fail "legitimate fill lost" ;;
      prose) [[ "$out" == *"DRIFT  $template"* ]] || fail "ordinary drift lost" ;;
    esac ;;
esac
[[ "$rc" == "$expected" ]] || fail "$mode: expected $expected, got $rc"
# AUTOMETTA-CONTRACT-END
printf 'PASS: vendor skew\n'
