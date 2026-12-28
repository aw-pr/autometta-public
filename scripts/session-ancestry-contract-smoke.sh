#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d /tmp/ancestry.XXXXXXXX)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
fail() { echo "FAIL: 240b-session-ancestry: $*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/240b-session-ancestry.md

PYTHONDONTWRITEBYTECODE=1 python3 - "$root/scripts/lib" <<'PY' || fail 'process ancestry fixture failed'
import sys
from unittest.mock import patch

sys.path.insert(0, sys.argv[1])
import session_context

payload = {"session_id": "fixture"}
malformed = "/bin/printf unbalanced'"
for label, commands, expected in (
    ("quoted interactive command", ['/bin/claude --model "test model"'], True),
    ("malformed Claude print", ["/bin/claude -p what's next"], False),
    ("malformed Claude long print", ["/bin/claude --print what's next"], False),
    ("malformed Codex execution", ["/bin/codex exec what's next"], False),
    ("malformed interactive Claude", ["/bin/claude --model 'unfinished"], True),
    ("unparseable unrelated command", [malformed, "/bin/claude"], True),
    ("unparseable parent before Codex exec", [malformed, "/bin/codex exec fixture"], False),
    ("unparseable parent before Claude print", [malformed, "/bin/claude --print fixture"], False),
):
    with patch.dict("os.environ", {"AUTOMETTA_ESCALATION_HOOK": "1"}):
        with patch.object(session_context, "ancestors", return_value=list(enumerate(commands, 2))):
            try:
                delivered = session_context.interactive(payload)
            except ValueError as exc:
                raise SystemExit(f"{label}: {exc}")
            assert delivered is expected, (label, delivered)

with patch.object(session_context, "ancestors", return_value=[(2, malformed), (3, "/bin/codex app-server")]):
    result = type("Result", (), {"stdout": "n/fixture.sock\n"})()
    with patch.object(session_context.subprocess, "run", return_value=result) as query:
        with patch.object(session_context.Path, "stat", return_value=type("Stat", (), {"st_mode": 0o140000})()):
            assert session_context.codex_socket() == ("/fixture.sock", 3)
        assert query.call_args.args[0] == ["lsof", "-a", "-p", "3", "-U", "-Fn"]
PY

mkdir "$scratch/bin"
cat >"$scratch/bin/ps" <<'FIXTURE'
#!/bin/sh
echo '1 /bin/codex exec ambient'
echo read >>"$PS_PROBE"
FIXTURE
chmod +x "$scratch/bin/ps"
PATH="$scratch/bin:$PATH" PS_PROBE="$scratch/ps-read" \
  python3 "$root/scripts/lib/test_wakeups.py" WakeupTests.test_native_claude_waiter_exits_two_with_one_reminder \
  >"$scratch/native" 2>&1 || fail "native waiter fixture: $(tail -8 "$scratch/native")"
grep -q 'Ran 1 test' "$scratch/native" && grep -qx OK "$scratch/native" || fail 'native waiter test did not pass'
[[ ! -e "$scratch/ps-read" ]] || fail 'native waiter fixture consulted ambient ancestry'

# AUTOMETTA-CONTRACT-END
echo "PASS: 240b-session-ancestry"
