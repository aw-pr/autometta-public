#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/279-usage-smoke-declaration.md
python3 -I - "$root/scripts/claude-usage-segments-smoke.sh" <<'PY'
from hashlib import sha256
from pathlib import Path
import sys

lines = Path(sys.argv[1]).read_bytes().splitlines(keepends=True)
marker = b"AUTOMETTA-CONTRACT-" + b"NONE"
def check(rows):
    if len(rows) < 2 or rows[1] != b"# " + marker + b" reason=standalone quota parser regression, no stage card freezes this file\n":
        return "missing regression declaration and reason after the shebang"
    if sha256(b"".join(rows[:1] + rows[2:])).hexdigest() != "81df24a79d762c27a7d03da4c9d0a4bd71de397954edc599ebb5cb7e997d1d2c":
        return "unexpected edit to the usage regression"

reason = check(lines)
if reason:
    sys.exit("FAIL: 279-usage-smoke-declaration: " + reason)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: usage-smoke-declaration\n'
