#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
fail() { printf 'FAIL: 272: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/272-status-loop-label.md
mkdir -p "$fixture/bin" "$fixture/home" "$fixture/controller/subscribers"
for tool in bash dirname grep python3; do
  ln -s "$(command -v "$tool")" "$fixture/bin/$tool"
done
# The empty subscriber directory needs only the dependency presence checks.
cat > "$fixture/bin/unused-reader" <<'READER'
#!/usr/bin/env bash
exit 99
READER
chmod +x "$fixture/bin/unused-reader"
ln -sf unused-reader "$fixture/bin/jq"
ln -sf unused-reader "$fixture/bin/yq"

cat > "$fixture/bin/launchctl" <<'LAUNCHCTL'
#!/usr/bin/env python3
import os
import signal
import sys

if sys.argv[1:] != ["list"]:
    sys.exit(64)
signal.signal(signal.SIGPIPE, signal.SIG_DFL)
case = os.environ["STATUS_FIXTURE"]
sys.stdout.write("PID\tStatus\tLabel\n")
if case in ("long", "long-failed"):
    sys.stdout.write("123\t0\tcom.example.before\n" * 4096)
if case != "absent":
    sys.stdout.write("123\t0\tcom.autometta.tick.fleet\n")
if case in ("long", "long-failed"):
    sys.stdout.flush()
    # Several MiB after the match exceed pipe capacity even if the reader pauses.
    for _ in range(131072):
        sys.stdout.write("456\t0\tcom.example.after\n")
    sys.stdout.write("789\t0\tcom.example.end\n")
sys.exit(1 if case in ("failed", "long-failed") else 0)
LAUNCHCTL
chmod +x "$fixture/bin/launchctl"

fixture_run() {
  env -i PATH="$fixture/bin" HOME="$fixture/home" \
    AUTOMETTA_HOME="$fixture/controller" AUTOMETTA_TICKER_COLUMNS=120 \
    STATUS_FIXTURE="$1" "${@:2}"
}

assert_status() {
  local case="$1" expected="$2" output line
  output="$(fixture_run "$case" bash "$repo_root/scripts/status.sh" 2>"$fixture/stderr")" ||
    fail "$case: status.sh exited nonzero"
  [[ ! -s "$fixture/stderr" ]] || fail "$case: unexpected stderr"
  line="$(grep '^loop:' <<< "$output")" || fail "$case: missing loop line"
  [[ "$line" == "$expected" ]] || fail "$case: expected [$expected], got [$line]"
}

loaded='loop: loaded (com.autometta.tick.fleet, last fire unknown)'
not_loaded='loop: NOT LOADED -- run: autometta install-launchagent'
assert_status short "$loaded"
assert_status absent "$not_loaded"
assert_status failed "$not_loaded"
mv "$fixture/bin/launchctl" "$fixture/launchctl"
assert_status unavailable 'loop: unknown (launchctl unavailable)'
mv "$fixture/launchctl" "$fixture/bin/launchctl"

fixture_run long bash -o pipefail -c 'launchctl list | grep -F com.example.end' >/dev/null ||
  fail 'fixture: a draining reader must receive the end of the listing'
rc=0
fixture_run long bash -o pipefail -c 'launchctl list | grep -Fq com.autometta.tick.fleet' || rc=$?
[[ "$rc" -eq 141 ]] || fail "fixture: early reader must cause SIGPIPE (got $rc)"
assert_status long "$loaded"
assert_status long-failed "$not_loaded"
# AUTOMETTA-CONTRACT-END

printf 'PASS: 272: status loop label\n'
