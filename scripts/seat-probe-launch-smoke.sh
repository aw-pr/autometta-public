#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=Integration regression for the installed sandbox launcher and its scratch layout.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cat >"$tmp/launcher" <<'FAKE'
#!/usr/bin/env bash
set -eu
[[ -d "$CODEX_HOME" && "$CODEX_HOME" == "$HOME/.codex" && "$HOME" == "${5%/work}/home" ]] || exit 1
cd "$5"
shift 6
# A workspace root can have protected Git metadata.
echo protected >.git
exec "$@"
FAKE
chmod +x "$tmp/launcher"
report="$(AUTOMETTA_CODEX_BIN="$tmp/launcher" bash "$root/scripts/seat-probe.sh")"
jq -e '.codex.write=="ok" and .codex.git=="ok"' <<<"$report" >/dev/null ||
  { echo "FAIL: sandbox home or scratch Git repository: $report" >&2; exit 1; }
echo 'PASS: isolated launcher home and scratch repository'
