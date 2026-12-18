#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/318-card-test-gap-proof.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-mixed}" <<'PY'
from pathlib import Path
import sys
import shlex

# Reuse the frozen subscriber, including its local seat launcher, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

ps = "/bin/ps: Operation not permitted"
cause = f"Codex workspace-write denied `{ps}`"
ollama = "ollama is not serving locally"

panel = ("FAIL: 170-the-panel-verifies-the-run-tree: 70-panel-pass: "
         "the panel process 1234 does not lead its own process group")
local = ("codex-local: ollama is not serving locally (ollama list failed); "
         "start it with 'ollama serve' before dispatching, not from an autometta spawn script")
denied = "scripts/panel-run-tree-smoke.sh: line 38: " + ps

def seat_error(*lines):
    args = " ".join(map(shlex.quote, lines))
    return f'test -z "$SEAT" || {{ printf \'%s\\n\' {args} >&2; exit 1; }}'

def exercise(s):
    s.env.pop("SEAT", None)
    cases = [
        (seat_error(denied, panel), cause, "GAP", (denied, panel)),
        (seat_error(ps), "sandbox denies `/bin/ps`", "GAP", (ps,)),
        (seat_error(denied), "`ps -o pgid=` was denied", "GAP", (denied,)),
        (seat_error(ps, panel), f"failed at `{ps}`", "GAP", (ps, panel)),
        (seat_error(local), ollama, "GAP", (local,)),
        (seat_error(local, "FAIL: local worker did not start"), f'"{ollama}"',
         "GAP", (local, "FAIL: local worker did not start")),
        ('test -z "$SEAT"', CAUSE, "GAP", ()),
        ("true", cause, "PASS", ()),
    ]
    surprise = 'test -n "$SEAT"'
    if only == "mixed":
        negatives = [
            (seat_error("FAIL: wrong vote"), cause),
            (seat_error("/bin/ls: Operation not permitted"), cause),
            (seat_error(ps), ollama),
            (seat_error(ps), ".*Operation.*"),
            ('test -z "$SEAT" || exit 1', cause),
            (seat_error(ps), None),
            (seat_error(ps + " (simulated)"), cause),
            (seat_error(ps, "FAIL: wrong vote"), cause),
            (seat_error(denied, panel, "FAIL: wrong vote"), cause),
            (seat_error("Operation not permitted"), cause),
            (seat_error(local.split(";")[0]), ollama),
            (seat_error("card-test-started-" + "a"*32, ps), cause),
            (seat_error("FAIL: wrong vote", " "*1100, ps), cause),
            (surprise, cause),
        ]
        cases.extend((cmd, why, "FAIL", ()) for cmd, why in negatives)
    else:
        require(only == "valid", "unknown case")
    gaps = [f"check {n}: {why}" for n, (_, why, _, _) in enumerate(cases, 1) if why]
    card = s.card("90-proof", [cmd for cmd, *_ in cases], gaps)
    if only == "mixed":
        card.write_text(card.read_text().replace("- green: " + surprise, "- red: " + surprise))
        s.git("commit", "-qam", "red expectation")
    rc, rows = s.card_test(card)
    for key in ("lint", "contract-gate"):
        require(status(rows, key) == "PASS", str(rows[key]))
    for n, (cmd, why, want, evidence) in enumerate(cases, 1):
        require(status(rows, f"check-{n}") == "PASS", f"host check {n}")
        row = rows[f"sandbox-check-{n}"]
        require(row["status"] == want, f"wanted {want}, got {row}")
        if want == "GAP":
            require(all(item in row["reason"] for item in (why, *evidence)), f"lost evidence: {row}")
        if want != "PASS":
            reason = "expected red, exit 0" if cmd == surprise else "expected green, exit 1"
            require(reason in row["reason"], f"lost mismatch: {row}")
    require((rc == 0) == (only == "valid"), f"receipt exit {rc}")

try:
    with tempfile.TemporaryDirectory() as temp:
        exercise(Subscriber(Path(temp).resolve()))
except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
    sys.exit(f"FAIL: 318-card-test-gap-proof: {err}")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 318-card-test-gap-proof"
