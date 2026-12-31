#!/usr/bin/env bash
# Usage: card-test-names-type-misuse-contract-smoke.sh [case]
# Frozen contract for stage card 504. A red Check that fails to compile because it
# misuses a type that already exists earns a warning. The compiler output is a
# fixture: no compiler runs, and the sandbox launcher is a stand-in.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/504-card-test-names-type-misuse.md
python3 -IB - "$root" "${1:-}" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
only = sys.argv[2]
LEAD = "compiler errors about types that already exist: "
TAIL = ". Expected only if this card changes that signature"
# Swift 6.4 and TypeScript 5.9.3 wrote every message below. {repo} is the checkout under test.
SWIFT_WARNS = """\
{repo}/Tests/ViewerCoreTests/Parity111ContractTests.swift:226:39: error: missing arguments for parameters 'realSliceOnly', 'bakedRequested', 'gpuSamplerAvailable' in call
{repo}/Tests/T.swift:7:19: error: missing argument for parameter 'c' in call
{repo}/Tests/T.swift:8:30: error: extra argument 'd' in call
{repo}/Tests/T.swift:9:10: error: extra argument in call
{repo}/Tests/T.swift:10:6: error: extra arguments at positions #2, #3 in call
{repo}/Tests/T.swift:18:10: error: argument passed to call that takes no arguments
{repo}/Tests/T.swift:11:8: error: missing argument labels 'a:b:c:' in call
{repo}/Tests/T.swift:12:8: error: missing argument label 'a:' in call
{repo}/Tests/T.swift:14:6: error: incorrect argument label in call (have 'z:y:', expected 'x:y:')
{repo}/Tests/T.swift:15:6: error: incorrect argument labels in call (have 'z:w:', expected 'x:y:')
{repo}/Tests/T.swift:16:6: error: extraneous argument label 'a:' in call
{repo}/Tests/T.swift:17:2: error: extraneous argument labels 'a:b:' in call
{repo}/Tests/T.swift:13:13: error: argument 'x' must precede argument 'y'
{repo}/Tests/T.swift:19:5: error: cannot assign to property: 'k' is a 'let' constant
{repo}/Tests/T.swift:20:5: error: cannot assign to property: 'g' is a get-only property
{repo}/Tests/T.swift:21:5: error: cannot assign to property: 's' setter is inaccessible
{repo}/Tests/T.swift:23:4: error: cannot assign through subscript: subscript is get-only
""".splitlines()
SWIFT_QUIET = """\
{repo}/Tests/T.swift:27:7: error: cannot find 'Missing' in scope
{repo}/Tests/T.swift:28:10: error: cannot find type 'Missing2' in scope
{repo}/Tests/T.swift:25:5: error: value of type 'P' has no member 'zzz'
{repo}/Tests/T.swift:26:9: error: type 'P' has no member 'make'
{repo}/Tests/T.swift:1:8: error: no such module 'NoSuch'
{repo}/Tests/T.swift:22:5: error: 'h' is inaccessible due to 'private' protection level
{repo}/Tests/T.swift:30:10: error: cannot convert value of type 'String' to expected argument type 'Int'
{repo}/Tests/T.swift:7:19: warning: missing argument for parameter 'c' in call
  |                   `- error: missing argument for parameter 'c' in call
XCTAssertEqual failed: error: extra argument 'd' in call
error: Build failed
""".splitlines()
TS_WARNS = """\
src/a.ts(5,1): error TS2554: Expected 2-3 arguments, but got 1.
src/a.ts(5,57): error TS2555: Expected at least 1 arguments, but got 0.
src/a.ts(6,26): error TS2540: Cannot assign to 'r' because it is a read-only property.
src/a.ts(6,83): error TS2542: Index signature in type 'R' only permits reading.
src/a.ts(7,7): error TS2741: Property 'b' is missing in type '{ a: number; }' but required in type 'O'.
src/a.ts(7,31): error TS2739: Type '{}' is missing the following properties from type 'O': a, b
src/a.ts(7,87): error TS2740: Type '{}' is missing the following properties from type 'M': a, b, c, d, and 3 more.
""".splitlines()
TS_QUIET = """\
src/a.ts(8,11): error TS2304: Cannot find name 'missing'.
src/a.ts(8,48): error TS2305: Module '"./b"' has no exported member 'nope'.
src/a.ts(8,60): error TS2307: Cannot find module './gone' or its corresponding type declarations.
src/a.ts(8,3): error TS2339: Property 'nope' does not exist on type 'C'.
src/a.ts(9,12): error TS2551: Property 'maxx' does not exist on type 'Math'. Did you mean 'max'?
src/a.ts(7,72): error TS2353: Object literal may only specify known properties, and 'zz' does not exist in type 'O'.
src/a.ts(8,88): error TS2345: Argument of type 'string' is not assignable to parameter of type 'number'.
src/a.ts(6,44): error TS2341: Property 'p' is private and only accessible within class 'C'.
src/a.ts(8,111): error TS2588: Cannot assign to 'kk' because it is a constant.
src/a.ts(5,1): warning TS2554: Expected 2-3 arguments, but got 1.
src/a.ts:5:1 - warning TS2554: Expected 2-3 arguments, but got 1.
error TS2554: Expected 2-3 arguments, but got 1.
the last run ended with error TS2554: Expected 2-3 arguments, but got 1.
""".splitlines()
PRETTY = "\x1b[96msrc/a.ts\x1b[0m:\x1b[93m5\x1b[0m:\x1b[93m1\x1b[0m - \x1b[91merror\x1b[0m\x1b[90m TS2554: \x1b[0mExpected 2-3 arguments, but got 1."


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Subscriber:
    def __init__(self, work):
        self.work = work
        self.repo = work / "subscriber"
        self.repo.mkdir()
        (self.repo / "stage-cards").mkdir()
        (self.repo / "state").mkdir()
        (self.repo / "AGENTS.md").write_text("# Agents\n")
        (self.repo / "state/state.yaml").write_text("current_stage: null\nstages: []\n")
        (self.repo / ".gitignore").write_text("state/\n")
        stub = work / "codex-seat"
        stub.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\n'
                        'SEAT=sandbox; export SEAT\nexec "$@"\n')
        stub.chmod(0o700)
        home = work / "home"
        home.mkdir()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(home), AUTOMETTA_HOME=str(home),
                        PHAT_CONTROLLER_HOME=str(home), AUTOMETTA_CODEX_BIN=str(stub),
                        PROPOSALS_LEDGER_PATH=str(home / "empty.jsonl"), TMPDIR=str(work),
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        AUTOMETTA_CLAUDE_LIVE_READ="0", AUTOMETTA_CODEX_LIVE_READ="0")
        (home / "empty.jsonl").touch()
        self.git("init", "-q", "-b", "dev")
        self.git("add", "-A")
        self.git("commit", "-qm", "base")

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=fixture", "-c", "user.email=fixture@local",
                        "-c", "core.hooksPath=/dev/null", *args],
                       cwd=self.repo, env=self.env, check=True, capture_output=True)

    def card(self, stage, checks, criterion="Prose only.", codex_verifies=False):
        path = self.repo / f"stage-cards/{stage}.md"
        path.write_text(
            f"# Stage card {stage.split('-')[0]}: fixture\n\n## Metadata\n\n"
            "- **Authored:** 2026-12-31\n"
            "- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>\n"
            "- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
            f"- **Verifier:** {'GPT-6.1 Sol <gpt-6-1-sol@local>' if codex_verifies else 'Claude Opus 5.6 <claude-opus-5-6@local>'}\n"
            f"- **Base branch:** dev\n- **Run branch:** autometta/{stage}\n"
            "- **Path claims:** docs/a.md\n"
            "- **Dispatch:** serial\n- **Pairing rationale:** cross-family fixture.\n"
            "- **Open decisions:** none\n\n"
            "## Surfacing concern\n\nFixture.\n\n## Objective\n\nChange one file.\n\n"
            "## Inputs (read these in your own context)\n\n- `AGENTS.md`\n\n"
            "## Deliverables\n\n1. `docs/a.md`: change it.\n\n## Constraints\n\n- None.\n\n"
            "## Checks\n\n" + "".join(f"- {c}\n" for c in checks) + "\n"
            f"## Acceptance criteria\n\n1. {criterion}\n\n"
            "## Contract test\n\n- **Test file:** None\n- **Assertions digest:** None\n\n"
            "## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n\n"
            f"## Dispatch envelope\n\nWrite `state/envelopes/{stage}.json`.\n")
        self.git("add", "-A")
        self.git("commit", "-qm", stage)
        return path

    def run(self, argv):
        return subprocess.run([str(a) for a in argv], cwd=self.repo, env=self.env,
                              capture_output=True, text=True, timeout=180)

    def card_test(self, card):
        result = self.run([root / "scripts/card-test.sh", self.repo, card, "--timeout", "30"])
        stage = card.stem
        receipt = json.loads((self.repo / f"state/card-tests/{stage}.json").read_text())
        require(all(isinstance(row[key], str) for row in receipt["results"] for key in ("check", "status", "reason")),
                "a receipt row is not three strings")
        require(sorted(receipt) == ["base_commit", "card", "card_sha256", "checked_at", "outputs", "results", "stage_id"]
                and not [name for name in receipt["outputs"] if name.endswith("-types")], f"the receipt's form changed: {sorted(receipt)}, {list(receipt['outputs'])}")
        self.outputs = receipt["outputs"]
        return result.returncode, receipt["results"], result.stdout

    def add_stage(self, card):
        result = self.run([root / "scripts/add-stage.sh", self.repo, card])
        require(result.returncode == 0, f"add-stage refused {card.name}: {result.stderr or result.stdout}")
        return result.stdout + result.stderr

    def compiles(self, name, lines, code=1):
        """A Check that prints LINES, as a compiler would from this checkout, and exits CODE."""
        (self.repo / f"{name}.txt").write_text("\n".join(lines) + "\n")
        (self.repo / f"{name}.sh").write_text(f'sed "s|{{repo}}|$PWD|" {name}.txt\nexit {code}\n')
        return f"bash {name}.sh"


def warned(rows, check="check-1"):
    """The reason of CHECK's warning, or None. It follows the Check's own row and is a WARN."""
    names = [row["check"] for row in rows]
    require(names.count(check) == 1, f"no single {check} row: {names}")
    found = [row for row in rows if row["check"] == f"{check}-types"]
    require(len(found) < 2, f"{check}: {len(found)} warnings")
    if not found:
        return None
    require(names.index(f"{check}-types") == names.index(check) + 1, f"the warning does not follow {check}: {names}")
    require(found[0]["status"] == "WARN" and found[0]["reason"].startswith(LEAD) and found[0]["reason"].endswith(TAIL), f"{check}: {found[0]}")
    return found[0]["reason"]


def result(rows, check):
    return next(row for row in rows if row["check"] == check)


def each(s, prefix, lines, wanted):
    """One card with a Check per line, so that no line answers for another."""
    card = s.card(prefix, ["red: " + s.compiles(f"{prefix}-{n}", [line]) for n, line in enumerate(lines)])
    code, rows, _ = s.card_test(card)
    for n, line in enumerate(lines, 1):
        require(result(rows, f"check-{n}")["status"] == "PASS", f"the expected red is not PASS: {result(rows, f'check-{n}')}")
        reason = warned(rows, f"check-{n}")
        text = line.replace("{repo}/", "")
        require((reason is not None) == wanted, f"{'no warning' if wanted else 'a warning'} for {text!r}")
        require(not wanted or text in reason, f"the warning does not give {text!r}: {reason}")
    require(code == 0, f"{prefix}: exit {code}")


def case_swift(s):
    each(s, "10-warns", SWIFT_WARNS, True)


def case_swift_quiet(s):
    each(s, "11-quiet", SWIFT_QUIET, False)


def case_typescript(s):
    each(s, "12-warns", TS_WARNS, True)


def case_typescript_quiet(s):
    each(s, "13-quiet", TS_QUIET, False)


def case_pretty(s):
    _, rows, _ = s.card_test(s.card("14-pretty", ["red: " + s.compiles("pretty", [PRETTY])]))
    reason = warned(rows)
    require(reason and "src/a.ts:5:1 - error TS2554: Expected 2-3 arguments, but got 1." in reason and "\x1b" not in reason,
            f"coloured output: {reason!r}")


def case_beyond_the_tail(s):
    """The error stands early in a long build log, as on emergence-viewer card 111, where the receipt's tail missed it."""
    noise = ["builtin-Swift-Compilation -- " + "x" * 400] * 2000
    _, rows, _ = s.card_test(s.card("15-long", ["red: " + s.compiles("long", noise[:900] + SWIFT_WARNS[:1] + noise + ["error: Build failed"])]))
    reason = warned(rows)
    require(reason and "Parity111ContractTests.swift:226:39: error: missing arguments for parameters 'realSliceOnly'" in reason,
            f"an error before the last 1,000 bytes: {reason!r}")


def case_outputs_kept(s):
    """A replay that earns the warning keeps the end of its own output on the receipt, byte for byte."""
    short = SWIFT_WARNS[1].replace("{repo}/", "") + "\n  two  spaces\tand a tab\nerror: Build failed"
    long = short + "\n" + "".join(f"line {number} of the log\n" for number in range(200)) + "error: Build failed"
    (s.repo / "short.txt").write_text(short + "\n")
    (s.repo / "long.txt").write_text(long + "\n")
    _, rows, _ = s.card_test(s.card("24-outputs", ["red: cat short.txt; false", "red: cat long.txt; echo more; false", "red: cat long.txt; false"]))
    require(warned(rows) and warned(rows, "check-2") is None, f"control: {rows}")
    for check, wanted in (("check-1", short), ("check-2", (long + "\nmore\n")[-1000:].strip()), ("check-3", (long + "\n")[-1000:].strip())):
        require(s.outputs.get(check) == wanted, f"{check}: the receipt holds {s.outputs.get(check)!r}")


def case_bounded(s):
    """Three are named, in the order printed, and the rest counted. A repeat counts once."""
    checks = []
    for count, first in ((3, 1), (4, 4), (5, 8)):
        lines = SWIFT_WARNS[first:first + count]
        checks.append((lines, "red: " + s.compiles(f"many-{count}", lines + lines)))
    _, rows, _ = s.card_test(s.card("16-many", [check for _, check in checks]))
    for number, (lines, _) in enumerate(checks, 1):
        reason, texts = warned(rows, f"check-{number}"), [line.replace("{repo}/", "") for line in lines]
        more = f"; and {len(texts) - 3} more" if len(texts) > 3 else ""
        require(reason == LEAD + "; ".join(texts[:3]) + more + TAIL and not any(text in reason for text in texts[3:]), f"{len(texts)} errors: {reason!r}")


def case_long_line(s):
    """An error of 300 characters is given whole. A longer one ends after 300."""
    def error(name, size):
        start, end = f"Tests/{name}.swift:1:1: error: missing argument for parameter '", "' in call"
        return start + "z" * (size - len(start) - len(end)) + end
    whole, longer = error("A", 300), error("B", 301)
    _, rows, _ = s.card_test(s.card("20-long", ["red: " + s.compiles("whole", ["{repo}/" + whole]), "red: " + s.compiles("longer", ["{repo}/" + longer])]))
    require(whole in (warned(rows) or ""), "an error of 300 characters is cut")
    reason = warned(rows, "check-2") or ""
    require(longer[:300] in reason and longer not in reason, f"an error of 301 characters: {len(reason)} characters in all")


def case_frozen_test(s):
    """The frozen test's own replay is read too, and comes first."""
    s.compiles("frozen", SWIFT_WARNS[:1])
    card = s.card("21-frozen", ["red: bash frozen.sh"])
    card.write_text(card.read_text().replace("**Test file:** None", "**Test file:** `frozen.sh`"))
    s.git("commit", "-qam", "names its test")
    _, rows, _ = s.card_test(card)
    require("226:39" in (warned(rows, "frozen-test") or ""), f"frozen-test: {warned(rows, 'frozen-test')}")
    require(warned(rows) is None, "check-1 repeats what the frozen test's row names")


def case_odd_output(s):
    """Bytes that are not text, and a server that never started, whose own warning stands alone."""
    (s.repo / "raw.txt").write_bytes(b"\xff\xfe\x00\n" + SWIFT_WARNS[1].replace("{repo}/", "").encode() + b"\r\n\xff")
    server = "Error: Process from config.webServer was not able to start. Exit code: 1"
    _, rows, _ = s.card_test(s.card("22-odd", ["red: cat raw.txt; false", "red: " + s.compiles("server", [SWIFT_WARNS[2], server])]))
    require("T.swift:7:19" in (warned(rows) or ""), f"beside raw bytes: {warned(rows)}")
    require(result(rows, "check-2")["status"] == "WARN" and warned(rows, "check-2") is None, "a server that never started")


def case_said_once(s):
    """An error already named or counted under an earlier Check is left out."""
    first, second = s.compiles("one", SWIFT_WARNS[:1]), s.compiles("two", SWIFT_WARNS[:2])
    _, rows, _ = s.card_test(s.card("17-once", [f"red: {first}", f"red: {second}", f"red: {first} again"]))
    require(warned(rows) and "226:39" in warned(rows), f"check-1: {warned(rows)}")
    again = warned(rows, "check-2")
    require(again and "T.swift:7:19" in again and "226:39" not in again, f"check-2: {again}")
    require(warned(rows, "check-3") is None, f"check-3 repeats: {warned(rows, 'check-3')}")
    five = SWIFT_WARNS[1:6]
    _, rows, _ = s.card_test(s.card("25-counted", ["red: " + s.compiles(name, lines) for name, lines in (
        ("five", five), ("fifth", five[4:]), ("fourth-and-new", [five[3], SWIFT_WARNS[7]]))]))
    require("; and 2 more" in (warned(rows) or ""), f"control: {warned(rows)}")
    require(warned(rows, "check-2") is None, f"an error only counted before: {warned(rows, 'check-2')}")
    require(warned(rows, "check-3") == LEAD + SWIFT_WARNS[7].replace("{repo}/", "") + TAIL, f"beside one only counted before: {warned(rows, 'check-3')}")


def case_only_an_expected_red(s):
    """A green Check says what it always said, and a red that passes is a FAIL with no warning beside it."""
    card = s.card("18-colours", ["green: " + s.compiles("chatty", SWIFT_WARNS[:1], 0), "green: " + s.compiles("broken", SWIFT_WARNS[:1]),
                                 "red: " + s.compiles("passes", SWIFT_WARNS[:1], 0), "red: " + s.compiles("bad", SWIFT_WARNS[:1])])
    code, rows, _ = s.card_test(card)
    # A green that passes in the seat is not run on the host again, so its only row is the seat's.
    require([result(rows, name)["status"] for name in ("sandbox-check-1", "check-2", "check-3", "check-4")]
            == ["PASS", "FAIL", "FAIL", "PASS"] and code == 1, f"exit {code}: {rows}")
    require(not any(row["check"] == "check-1" for row in rows), f"the passing green ran on the host as well: {rows}")
    require([row["check"] for row in rows if row["check"].endswith("-types")] == ["check-4-types"],
            f"only the fourth Check is an expected red with an error to name: {rows}")


def case_criterion_command(s):
    """A Codex verifier's criterion command that prints such an error is reported as before."""
    s.compiles("criterion", SWIFT_WARNS[:1])
    _, rows, _ = s.card_test(s.card("23-criterion", ["green: true"], "Run `bash criterion.sh`.", codex_verifies=True))
    found = [row for row in rows if row["check"].startswith("criterion-1")]
    require([(row["check"], row["status"]) for row in found] == [("criterion-1-command-1", "FAIL")], f"the criterion's rows: {found}")
    require(not [row for row in rows if row["check"].endswith("-types")], f"a criterion command earned a warning: {rows}")


def case_advisory(s):
    """The exit status, the Check's own row, the sandbox rows and the queue are as they were."""
    (s.repo / "seat.txt").write_text(SWIFT_WARNS[1].replace("{repo}/", "") + "\n")
    card = s.card("19-advisory", ["red: " + s.compiles("bad", SWIFT_WARNS[:1]),
                                   'red: [ -z "${SEAT:-}" ] || cat seat.txt; false'])
    code, rows, printed = s.card_test(card)
    require(code == 0, f"a warning made card-test exit {code}")
    require(result(rows, "check-1")["reason"] == "expected red, exit 1", f"the Check's row: {result(rows, 'check-1')}")
    require(result(rows, "sandbox-check-1")["status"] == "PASS" and warned(rows, "sandbox-check-1") is None,
            "the sandbox replay of the same Check is not a plain PASS")
    require(result(rows, "sandbox-check-2")["status"] == "PASS" and [row["check"] for row in rows if row["check"].endswith("-types")] == ["check-1-types"],
            f"what only the sandbox replay printed earned a row: {rows}")
    reason = warned(rows)
    require(reason and f"WARN check-1-types {reason}" in printed.splitlines(), "the warning is not printed as its row")
    out = s.add_stage(card)
    require("WARN card-test" not in out, f"add-stage does not take the receipt as passing: {out}")


def case_docs(s):
    """The replay's reference section says what the row means."""
    text = (root / "docs/dispatch-contract.md").read_text()
    text = " ".join(text.split("\nCommit the card and test on the intended dispatch base", 1)[1].split("### When a contract test is not", 1)[0].split())
    require("-types`" in text, "docs/dispatch-contract.md: the card-test section does not name the row")
    require(any("`check-N-types`" in part and "WARN" in part and "already exist" in part for part in text.split(". ")),
            "docs/dispatch-contract.md: no sentence says what a `check-N-types` WARN reports")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run_case in cases.items():
    if only and only != name:
        continue
    with tempfile.TemporaryDirectory() as work:
        try:
            run_case(Subscriber(Path(work).resolve()))
            print("PASS", name)
        except (AssertionError, KeyError, OSError, ValueError, StopIteration, subprocess.SubprocessError) as error:
            failed = True
            print(f"FAIL: 504-card-test-names-type-misuse: {name}: {' '.join(str(error).split())[:600]}", file=sys.stderr)
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 504-card-test-names-type-misuse\n'
