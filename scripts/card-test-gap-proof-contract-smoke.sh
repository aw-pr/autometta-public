#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/318-card-test-gap-proof.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-mixed}" <<'PY'
from pathlib import Path
import sys

# Reuse the frozen subscriber, including its local seat launcher, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

ps = "/bin/ps: Operation not permitted"
cause = f"Codex workspace-write denied `{ps}`"
ollama = "ollama is not serving locally"

def seat_error(text):
    return f'test -z "$SEAT" || {{ echo "{text}" >&2; exit 1; }}'

def exercise(s):
    s.env.pop("SEAT", None)
    cases = [
        (seat_error("panel.sh: line 38: " + ps), cause, "GAP"),
        (seat_error("codex-local: " + ollama + " (ollama list failed)"), ollama, "GAP"),
        ('test -z "$SEAT"', CAUSE, "GAP"),
        ("true", cause, "PASS"),
    ]
    if only == "mixed":
        cases.extend([
            (seat_error("FAIL: wrong vote"), cause, "FAIL"),
            (seat_error("/bin/ls: Operation not permitted"), cause, "FAIL"),
            (seat_error(ps), ollama, "FAIL"),
            (seat_error(ps), ".*Operation.*", "FAIL"),
            ('test -z "$SEAT" || exit 1', cause, "FAIL"),
            (seat_error(ps), None, "FAIL"),
            (seat_error(ps + " (simulated)"), cause, "FAIL"),
            (seat_error(ps + '" >&2; echo "FAIL: wrong vote'), cause, "FAIL"),
        ])
    else:
        require(only == "valid", "unknown case")
    gaps = [f"check {n}: {why}" for n, (_, why, _) in enumerate(cases, 1) if why]
    card = s.card("90-proof", [cmd for cmd, _, _ in cases], gaps)
    rc, rows = s.card_test(card)
    for key in ("lint", "contract-gate"):
        require(status(rows, key) == "PASS", str(rows[key]))
    for n, (_, why, want) in enumerate(cases, 1):
        require(status(rows, f"check-{n}") == "PASS", f"host check {n}")
        row = rows[f"sandbox-check-{n}"]
        require(row["status"] == want, f"wanted {want}, got {row}")
        if want == "GAP":
            require(why in row["reason"], f"lost cause: {row}")
        if want == "FAIL":
            require("expected green, exit 1" in row["reason"], f"lost mismatch: {row}")
    require((rc == 0) == (only == "valid"), f"receipt exit {rc}")

try:
    with tempfile.TemporaryDirectory() as temp:
        exercise(Subscriber(Path(temp).resolve()))
except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
    sys.exit(f"FAIL: 318-card-test-gap-proof: {err}")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 318-card-test-gap-proof"
