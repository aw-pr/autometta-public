#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/242-preparation-launcher.md
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/installed/bin" "$tmp/installed/scripts" "$tmp/source/scripts" "$tmp/controller"
cp bin/autometta "$tmp/installed/bin/"
cp scripts/resolve-root.sh "$tmp/installed/scripts/"
printf 'a11ce01\n' > "$tmp/installed/VERSION"
printf 'decaf02\n' > "$tmp/source/VERSION"
version() { AUTOMETTA_HOME="$tmp/controller" AUTOMETTA_ROOT="$tmp/source" "$tmp/installed/bin/autometta" --version; }
result="$(version)"
grep -Eq '^autometta decaf02$' <<<"$result"
if ! grep -Eq '^[[:space:]]*launcher:[[:space:]]+a11ce01([[:space:]]|$)' <<<"$result"; then
  echo 'launcher revision is missing or came from the scripts checkout' >&2
  exit 1
fi
rm "$tmp/installed/VERSION"
version | grep -Eq '^[[:space:]]*launcher:[[:space:]]+unknown([[:space:]]|$)'
# AUTOMETTA-CONTRACT-END
