#!/usr/bin/env bash
# Usage: card-test-phase-and-tmux-gap-contract-smoke.sh [tmux|phases|clone|dependencies]
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/332-card-test-phase-and-tmux-gap.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-}" <<'PY'
from pathlib import Path
import re
import shlex
import shutil
import sys

# Reuse the frozen stage 248 subscriber and its offline seat launcher, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

STAGE = "332-card-test-phase-and-tmux-gap"
TMUX = "no tmux socket in the Codex sandbox"
NOTE = "sandbox red is the tmux socket refusal, not the assertion"
# Both refusal lines were taken from real card-test replays in the Codex sandbox.
CREATED = "error creating /tmp/ac-7r6qpxye/s (Operation not permitted)"
CONNECTING = "error connecting to /private/tmp/tmux-501/cardtest (Operation not permitted)"
PS = "/bin/ps: Operation not permitted"
PS_CAUSE = f"Codex workspace-write denied `{PS}`"
PHASE = re.compile(r"(clone|dependencies|syntax check|launch|wait|teardown) phase, executable (.+?): (.+)")


def seat_error(*lines, code=1):
    args = " ".join(map(shlex.quote, lines))
    return f'test -z "$SEAT" || {{ printf \'%s\\n\' {args} >&2; exit {code}; }}'


def phase_row(rows, check, phase, executable, original):
    row = rows.get(check)
    require(row is not None, f"receipt has no {check} row: {sorted(rows)}")
    require(row["status"] == "FAIL", f"{check}: a replay failure must stay FAIL: {row}")
    match = PHASE.fullmatch(row["reason"])
    require(match is not None, f"{check}: reason does not name the phase and executable: {row}")
    require(match[1] == phase, f"{check}: wanted phase {phase}: {row}")
    require(match[2] == executable, f"{check}: wanted executable {executable}: {row}")
    require(original in match[3], f"{check}: lost the original error {original!r}: {row}")


def case_tmux(s):
    cases = [
        (seat_error(CREATED), TMUX, "GAP", True, CREATED),
        (seat_error(CONNECTING), TMUX, "GAP", True, CONNECTING),
        ('test -z "$SEAT"', TMUX, "GAP", False, None),
        ("true", TMUX, "PASS", False, None),
        (seat_error(PS), PS_CAUSE, "GAP", False, PS),
        (seat_error(CREATED, "FAIL: wrong assertion"), TMUX, "FAIL", False, None),
        (seat_error("FAIL: wrong assertion"), TMUX, "FAIL", False, None),
        (seat_error("error creating /tmp/ac-x/s (Permission denied)"), TMUX, "FAIL", False, None),
        (seat_error("error connecting to /tmp/ac-x/s (No such file or directory)"), TMUX, "FAIL", False, None),
        (seat_error("no server running on /tmp/ac-x/s"), TMUX, "FAIL", False, None),
        (seat_error("Operation not permitted"), TMUX, "FAIL", False, None),
        (seat_error(PS), TMUX, "FAIL", False, None),
        (seat_error(CREATED), PS_CAUSE, "FAIL", True, None),
        (seat_error(CREATED), None, "FAIL", True, None),
        (seat_error(CREATED), "ollama is not serving locally", "FAIL", True, None),
        (seat_error(CREATED), TMUX + " and " + PS, "FAIL", True, None),
        (seat_error(CREATED), "tmux socket", "FAIL", True, None),
        (seat_error(CREATED), ".*", "FAIL", True, None),
        (seat_error("error creating tmp/ac-x/s (Operation not permitted)"), TMUX, "FAIL", False, None),
        (seat_error(CREATED + " "), TMUX, "FAIL", False, None),
        (seat_error(" " + CREATED), TMUX, "FAIL", False, None),
        (seat_error(CREATED, CREATED), TMUX, "FAIL", False, None),
        (seat_error("card-test-started-" + "a" * 32, CREATED), TMUX, "FAIL", False, None),
        (seat_error("x" * 1100, CREATED), TMUX, "FAIL", False, None),
        (seat_error(CREATED, code=2), TMUX, "FAIL", False, None),
        (f"printf '%s\\n' {shlex.quote(CREATED)} >&2; exit 1", TMUX, "FAIL", True, None),
    ]
    host_fail = len(cases)
    gaps = [f"check {n}: {cause}" for n, (_, cause, *_) in enumerate(cases, 1) if cause]
    card = s.card("90-tmux", [command for command, *_ in cases], gaps)
    rc, rows = s.card_test(card)
    for key in ("lint", "contract-gate"):
        require(status(rows, key) == "PASS", str(rows[key]))
    for n, (command, cause, want, note, witness) in enumerate(cases, 1):
        host = rows[f"check-{n}"]
        require(host["status"] == ("FAIL" if n == host_fail else "PASS"), f"host check {n}: {host}")
        require(NOTE not in host["reason"], f"host check {n} carries the socket note: {host}")
        row = rows[f"sandbox-check-{n}"]
        require(row["status"] == want, f"sandbox check {n}: wanted {want}, got {row}")
        require((NOTE in row["reason"]) == note,
                f"sandbox check {n}: socket note {'missing' if note else 'unexpected'}: {row}")
        if want == "GAP":
            require(cause in row["reason"], f"sandbox check {n}: GAP lost its cause: {row}")
            if witness:
                require(witness in row["reason"], f"sandbox check {n}: GAP lost its witness: {row}")
        if want != "PASS" and command != 'test -z "$SEAT"':
            exit_code = 2 if "exit 2" in command else 1
            require(f"expected green, exit {exit_code}" in row["reason"], f"sandbox check {n}: lost the mismatch: {row}")
    require(rc != 0, f"receipt exit {rc} with FAIL rows")


def replay(s, card, timeout):
    result = s.run([root / "scripts/card-test.sh", s.repo, card, "--timeout", str(timeout)])
    receipt = json.loads((s.repo / f"state/card-tests/{card.stem}.json").read_text())
    return result.returncode, {row["check"]: row for row in receipt["results"]}


def case_phases(s):
    ledger = s.work / "teardown-dirs"
    seat = s.env["AUTOMETTA_CODEX_BIN"]
    checks = [
        "if then",
        "sleep 30",
        "exit 126",
        f'mkdir "$TMPDIR/locked" && touch "$TMPDIR/locked/file" && '
        f'printf "%s\\n" "$TMPDIR" >> {shlex.quote(str(ledger))} && chmod 500 "$TMPDIR/locked"',
        "true",
        "false",
    ]
    card = s.card("91-phases", checks)
    try:
        rc, rows = replay(s, card, 8)
    finally:
        for line in ledger.read_text().splitlines() if ledger.exists() else ():
            if re.fullmatch(r"/tmp/ac-[A-Za-z0-9_]+", line) and Path(line, "locked").is_dir():
                Path(line, "locked").chmod(0o700)
                shutil.rmtree(line, ignore_errors=True)
    for prefix, executable in (("check-", "bash"), ("sandbox-check-", seat)):
        phase_row(rows, prefix + "1", "syntax check", "bash", "invalid shell command")
        phase_row(rows, prefix + "2", "wait", executable, "timed out after 8 seconds")
        phase_row(rows, prefix + "3", "wait", executable, "could not complete command (exit 126)")
        phase_row(rows, prefix + "4", "teardown", "card-test", "Permission denied")
        mismatch = rows[prefix + "6"]
        require(mismatch["status"] == "FAIL" and mismatch["reason"].startswith("expected green, exit 1")
                and " phase, executable " not in mismatch["reason"],
                f"an ordinary colour mismatch changed: {mismatch}")
    require(rows["sandbox-check-5"] == dict(check="sandbox-check-5", status="PASS", reason="expected green, exit 0"),
            f"a passing Check changed: {rows.get('sandbox-check-5')}")
    require("check-5" not in rows, f"a green that passed in the seat ran again on the host: {rows.get('check-5')}")
    require(rc != 0, f"receipt exit {rc} with FAIL rows")


def case_clone(s):
    card = s.card("92-clone", ["true"])
    fake = s.work / "fake-bin"
    fake.mkdir()
    counter = s.work / "clones"
    real_git = shutil.which("git", path=s.env["PATH"])
    script = fake / "git"
    script.write_text(
        "#!/bin/sh\n"
        f'if [ "$1" = clone ]; then\n'
        f"  echo x >> {shlex.quote(str(counter))}\n"
        f'  if [ "$(wc -l < {shlex.quote(str(counter))})" -ge 3 ]; then\n'
        "    echo 'fatal: could not create work tree dir: Operation not permitted' >&2\n"
        "    exit 128\n"
        "  fi\n"
        "fi\n"
        f'exec {shlex.quote(real_git)} "$@"\n')
    script.chmod(0o700)
    s.env["PATH"] = f"{fake}:{s.env['PATH']}"
    rc, rows = replay(s, card, 30)
    for key in ("lint", "contract-gate"):
        require(status(rows, key) == "PASS", f"{key} lost its clone: {rows.get(key)}")
    for check in ("check-1", "sandbox-check-1"):
        phase_row(rows, check, "clone", "git", "fatal: could not create work tree dir: Operation not permitted")
    require(rc != 0, f"receipt exit {rc} with FAIL rows")


def case_dependencies(s):
    card = s.card("93-dependencies", ["true"])
    card.write_text(card.read_text().replace("- **Dispatch:** serial\n",
                                             "- **Worktree dependencies:** local-copy\n- **Dispatch:** serial\n"))
    s.git("commit", "-qam", "declare local-copy")
    rc, rows = replay(s, card, 30)
    for check in ("check-1", "sandbox-check-1"):
        phase_row(rows, check, "dependencies", "bash", "Restore a readable node_modules directory")
    require(rc != 0, f"receipt exit {rc} with FAIL rows")


cases = dict(tmux=case_tmux, phases=case_phases, clone=case_clone, dependencies=case_dependencies)
if only and only not in cases:
    sys.exit(f"FAIL: {STAGE}: unknown case: {only}")
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as temp:
            run_case(Subscriber(Path(temp).resolve()))
    except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: {STAGE}: {name}: {err}")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 332-card-test-phase-and-tmux-gap"
