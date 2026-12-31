#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=made in chat on the operator's word of 31 December 2026, with no stage card
# Card-test runs a Check once where one run settles it, and keeps its timings
# beside the receipt. Offline: the sandbox launcher is a stand-in and every
# repository is temporary.
#
# Usage: card-test-once-contract-smoke.sh [case]
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-}" <<'PY'
from pathlib import Path
import shutil
import sys

# Reuse the frozen stage 248 subscriber and its offline seat launcher, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

NAME = "card-test-once"
SOL_WORKER = "GPT-6.2 Sol <gpt-6-2-sol@local>"
OPUS = "Claude Opus 5.6 <claude-opus-5-6@local>"
REPEATED = "expected red, exit 1 (the frozen-test run above, not repeated)"


class Fixture(Subscriber):
    def __init__(self, work):
        super().__init__(work)
        self.log = work / "ran"
        self.env["RAN"] = str(self.log)
        # Each script leaves one line for each run, outside the clone it runs in.
        for name, verdict in (("both", "true"), ("seat-only", 'test -n "$SEAT"'), ("host-only", 'test -z "$SEAT"'), ("red", "false")):
            (self.repo / f"{name}.sh").write_text(f'echo "${{SEAT:-host}} {name}" >>"$RAN"\n{verdict}\n')
        self.git("add", "-A")
        self.git("commit", "-qm", "scripts")

    def write(self, stage, checks, worker=SOL_WORKER, frozen=None, gaps=()):
        """CHECKS are whole lines. FROZEN names a test that logs each run and exits 1."""
        path = self.card(stage, ["placeholder"], gaps)
        test = digest = "None"
        if frozen:
            body = ('echo "${SEAT:-host} frozen" >>"$RAN"\nexit 1\n' if frozen.endswith(".sh") else
                    "import os\nopen(os.environ['RAN'], 'a').write(os.environ.get('SEAT', 'host') + ' frozen\\n')\n"
                    "raise SystemExit(1)\n")
            (self.repo / frozen).write_text(f"# AUTOMETTA-CONTRACT-""BEGIN card=stage-cards/" + f"{stage}.md\n{body}"
                                            "# AUTOMETTA-CONTRACT-""END\n")
            test = f"`{frozen}`"
            digest = f"`{self.run([root / 'scripts/check-contract-test-gate.sh', 'print', self.repo / frozen]).stdout.strip()}`"
        text = path.read_text()
        for old, new in ((f"- **Worker:** {SOL_WORKER}\n", f"- **Worker:** {worker}\n"),
                         ("cross-family fixture.", "fixture, same-family where both seats are Claude."),
                         ("- green: placeholder\n", "".join(f"- {check}\n" for check in checks)),
                         ("- **Test file:** None\n- **Assertions digest:** None",
                          f"- **Test file:** {test}\n- **Assertions digest:** {digest}")):
            require(text.count(old) == 1, f"fixture no longer holds {old!r}")
            text = text.replace(old, new)
        path.write_text(text)
        self.git("add", "-A")
        self.git("commit", "-qm", f"{stage} checks")
        return path

    def replay(self, card):
        self.log.write_text("")
        code, rows = self.card_test(card)
        for check in ("lint", "contract-gate"):
            require(status(rows, check) == "PASS", f"control: {check}: {rows[check]}")
        return code, rows, self.log.read_text().splitlines()


def check_rows(rows):
    return {name: row["status"] for name, row in rows.items() if "check-" in name}


def expect(label, got, want):
    require(got == want, f"{label}: expected {want}, got {got}")


def case_green_once(s):
    code, rows, ran = s.replay(s.write("10-green", ["green: bash both.sh"]))
    expect("rows", check_rows(rows), {"sandbox-check-1": "PASS"})
    expect("runs", ran, ["sandbox both"])
    expect("exit", code, 0)


def case_green_seat_failure(s):
    code, rows, ran = s.replay(s.write("11-seat", ["green: bash host-only.sh"]))
    expect("rows", check_rows(rows), {"check-1": "PASS", "sandbox-check-1": "FAIL"})
    expect("runs", ran, ["sandbox host-only", "host host-only", "sandbox host-only"])
    expect("exit", code, 1)


def case_declared_gap(s):
    """A green with a declared seat gap runs on the host first, so the gap hides no host failure."""
    checks = ("both", "seat-only")
    for n, script in enumerate(checks, 1):
        code, rows, ran = s.replay(s.write(f"2{n}-gap", [f"green: bash {script}.sh"], gaps=[f"check 1: {CAUSE}"]))
        host = "PASS" if script == "both" else "FAIL"
        expect(f"{script} rows", list(check_rows(rows).items()), [("check-1", host), ("sandbox-check-1", "PASS")])
        expect(f"{script} runs", ran, [f"host {script}", f"sandbox {script}"])
        expect(f"{script} exit", code, int(host == "FAIL"))


def case_red(s):
    code, rows, ran = s.replay(s.write("12-red", ["red: bash red.sh"]))
    expect("rows", check_rows(rows), {"check-1": "PASS", "sandbox-check-1": "PASS"})
    expect("reason", rows["check-1"]["reason"], "expected red, exit 1")
    expect("runs", ran, ["host red", "sandbox red"])
    expect("exit", code, 0)


def case_order(s):
    """The host's reds come before every sandbox row."""
    _, rows, _ = s.replay(s.write("13-order", ["green: bash both.sh", "red: bash red.sh", "green: bash host-only.sh"]))
    expect("order", list(check_rows(rows)), ["check-2", "sandbox-check-1", "sandbox-check-2", "check-3", "sandbox-check-3"])


def case_frozen(s):
    for n, (test, command) in enumerate((("red-test.sh", "bash red-test.sh"), ("red-test.py", "python3 red-test.py")), 14):
        code, rows, ran = s.replay(s.write(f"{n}-frozen", [f"red: {command}"], frozen=test))
        expect(f"{test} rows", check_rows(rows), {"check-1": "PASS", "sandbox-check-1": "PASS"})
        expect(f"{test} frozen-test", rows["frozen-test"]["reason"], "expected red, exit 1")
        expect(f"{test} reason", rows["check-1"]["reason"], REPEATED)
        expect(f"{test} runs", ran, ["host frozen", "sandbox frozen"])
        expect(f"{test} exit", code, 0)
    # One case of the test is a different command.
    _, rows, ran = s.replay(s.write("16-one-case", ["red: bash red-test.sh one"], frozen="red-test.sh"))
    expect("one case, reason", rows["check-1"]["reason"], "expected red, exit 1")
    expect("one case, runs", ran, ["host frozen", "host frozen", "sandbox frozen"])


def case_frozen_dependencies(s):
    """The frozen test ran without the dependencies that the Check gets, so the Check still runs."""
    (s.repo / ".gitignore").write_text("state/\nnode_modules\n")
    (s.repo / "node_modules").mkdir()
    _, rows, ran = s.replay(s.write("17-dependencies", ["red: bash red-test.sh"], frozen="red-test.sh"))
    expect("reason", rows["check-1"]["reason"], "expected red, exit 1")
    expect("runs", ran, ["host frozen", "host frozen", "sandbox frozen"])


def case_no_codex_seat(s):
    code, rows, ran = s.replay(s.write("18-claude", ["green: bash both.sh", "red: bash red.sh"], worker=OPUS))
    expect("rows", check_rows(rows), {"check-1": "PASS", "check-2": "PASS"})
    expect("runs", ran, ["host both", "host red"])
    require("sandbox" not in rows, f"a card with no Codex seat has a sandbox row: {rows}")
    expect("exit", code, 0)


def case_no_launcher(s):
    s.env["AUTOMETTA_CODEX_BIN"] = str(s.work / "missing-codex")
    code, rows, ran = s.replay(s.write("19-missing", ["green: bash both.sh", "red: bash red.sh", "green: bash host-only.sh"]))
    expect("rows", check_rows(rows), {"check-1": "PASS", "check-2": "PASS", "check-3": "PASS"})
    expect("sandbox row", status(rows, "sandbox"), "WARN")
    expect("runs", sorted(ran), ["host both", "host host-only", "host red"])
    expect("exit", code, 0)


def case_checks_time(s):
    """The warning follows the Checks to whichever seat ran them, with the limit lowered to zero."""
    global root
    shipped, root = root, s.work / "tree"
    try:
        for name in ("scripts", "templates", "schemas"):
            shutil.copytree(shipped / name, root / name, symlinks=True)
        script = root / "scripts/card-test.sh"
        text = script.read_text()
        require(text.count("CHECKS_BUDGET_SECONDS = 300\n") == 1, "fixture: the limit is not 300 seconds")
        script.write_text(text.replace("CHECKS_BUDGET_SECONDS = 300\n", "CHECKS_BUDGET_SECONDS = 0\n"))
        launcher = s.env["AUTOMETTA_CODEX_BIN"]
        for n, (label, worker, seat) in enumerate((("in the seat", SOL_WORKER, launcher), ("no Codex seat", OPUS, launcher),
                                                   ("no launcher", SOL_WORKER, str(s.work / "missing-codex"))), 30):
            s.env["AUTOMETTA_CODEX_BIN"] = seat
            _, rows, _ = s.replay(s.write(f"{n}-time", ["green: bash both.sh", "red: bash red.sh"], worker=worker))
            require("checks-time" in rows and rows["checks-time"]["status"] == "WARN", f"{label}: no warning: {sorted(rows)}")
    finally:
        root = shipped


def keys(value):
    if isinstance(value, dict):
        return set(value).union(*map(keys, value.values()))
    return set().union(*map(keys, value)) if isinstance(value, list) else set()


def case_timing(s):
    _, rows, _ = s.replay(s.write("20-timing", ["green: bash both.sh", "red: bash red.sh"]))
    receipt = json.loads((s.repo / "state/card-tests/20-timing.json").read_text())
    path = s.repo / "state/card-tests/timing/20-timing.json"
    require(path.is_file(), "there is no timing sidecar")
    timing = json.loads(path.read_text())
    expect("stage", timing["stage_id"], "20-timing")
    for key in ("total_seconds", "load_1m_at_start"):
        require(isinstance(timing.get(key), (int, float)), f"{key}: {timing.get(key)!r}")
    expect("one entry for each row", [row["check"] for row in timing["rows"]], [row["check"] for row in receipt["results"]])
    for row in timing["rows"]:
        require(set(row) == {"check", "seconds", "load_1m"} and row["seconds"] >= 0, f"a timing entry changed: {row}")
    leaked = keys(receipt) & {"seconds", "total_seconds", "load_1m", "load_1m_at_start"}
    require(not leaked, f"the receipt gained {sorted(leaked)}")
    require("checks-time" not in rows, f"a short replay warns about its time: {rows.get('checks-time')}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit(f"FAIL: {NAME}: unknown case {only}; choose from {' '.join(cases)}")
failed = False
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as temp:
            run_case(Fixture(Path(temp).resolve()))
    except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
        print(f"FAIL: {NAME}: {name}: {err}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(failed)
PY
echo "PASS: card-test-once"
