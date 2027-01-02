#!/usr/bin/env bash
# Usage: card-test-replays-criterion-commands-contract-smoke.sh [case]
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/353-card-test-replays-criterion-commands.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-}" <<'PY'
from pathlib import Path
import sys

# Reuse the frozen stage 248 subscriber and its offline seat launcher, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

STAGE = "353-card-test-replays-criterion-commands"
CLAUDE = "Claude Opus 5.5 <claude-opus-5-5@local>"
SOL_WORKER = "GPT-6.2 Sol <gpt-6-2-sol@local>"
SOL_VERIFIER = "GPT-6.1 Sol <gpt-6-1-sol@local>"
DISCOVER = 'XDG_STATE_HOME="$(mktemp -d)" python3 -B -m unittest discover -s tests'
DENIED = "/bin/ps: Operation not permitted"


class Fixture(Subscriber):
    def __init__(self, work):
        super().__init__(work)
        self.log = work / "ran"
        self.env["RAN"] = str(self.log)
        self.file("ok.sh", 'echo "${SEAT:-host} ok $*" >>"$RAN"\n')
        self.file("denied.sh", 'echo "${SEAT:-host} denied $*" >>"$RAN"\n'
                               f'test -z "$SEAT" || {{ echo "{DENIED}" >&2; exit 1; }}\n')
        self.file("host-red.sh", 'echo "${SEAT:-host} host-red $*" >>"$RAN"\ntest -n "$SEAT"\n')
        self.file("slow.sh", 'echo "${SEAT:-host} slow $*" >>"$RAN"\nsleep 60\n')
        self.file("tool", '#!/bin/sh\necho "${SEAT:-host} tool $*" >>"$RAN"\n', 0o755)
        self.file("bin/tool", '#!/bin/sh\necho "${SEAT:-host} bin-tool $*" >>"$RAN"\n', 0o755)
        self.file("bin/plain", '#!/bin/sh\necho "${SEAT:-host} plain $*" >>"$RAN"\n')
        self.file("own.sh", 'test -d "$T" && echo "${SEAT:-host} own-dir" >>"$RAN"\n')
        self.file("fresh.sh", 'test ! -e left && : >left && echo "${SEAT:-host} fresh $*" >>"$RAN"\n')
        self.file("ok.py", "import os, sys\nopen(os.environ['RAN'], 'a').write("
                           "f\"{os.environ.get('SEAT', 'host')} python3 {' '.join(sys.argv[1:])}\\n\")\n")
        (self.repo / "bin/outside").symlink_to("/bin/echo")
        self.file("tests/test_ancestry.py",
                  "import os\nimport unittest\n\n\nclass Ancestry(unittest.TestCase):\n"
                  "    def test_parent(self):\n"
                  f"        self.assertFalse(os.environ.get('SEAT'), '{DENIED}')\n")
        self.git("add", "-A")
        self.git("commit", "-qm", "fixture tools")

    def file(self, name, text, mode=0o644):
        path = self.repo / name
        path.parent.mkdir(exist_ok=True)
        path.write_text(text)
        path.chmod(mode)

    def write(self, stage, criteria, checks=("true",), gaps=(), verifier=SOL_VERIFIER, worker=CLAUDE, metadata=""):
        path = self.card(stage, checks, gaps)
        text = path.read_text()
        for old, new in (
            (f"- **Worker:** {SOL_WORKER}\n- **Verifier:** {CLAUDE}\n",
             f"- **Worker:** {worker}\n- **Verifier:** {verifier}\n{metadata}"),
            ("1. Prose only.\n", criteria),
        ):
            require(text.count(old) == 1, f"fixture no longer holds {old!r}")
            text = text.replace(old, new)
        path.write_text(text)
        self.git("commit", "-qam", f"{stage} criteria")
        return path

    def replay(self, card, timeout=30):
        self.log.write_text("")
        result = self.run([root / "scripts/card-test.sh", self.repo, card, "--timeout", str(timeout)])
        receipt = json.loads((self.repo / f"state/card-tests/{card.stem}.json").read_text())
        require(receipt["results"], f"empty receipt: {result.stderr}")
        rows = {row["check"]: row for row in receipt["results"]}
        require(len(rows) == len(receipt["results"]), f"a check name repeats: {receipt['results']}")
        require(status(rows, "lint") == "PASS", f"the fixture card fails strict lint: {rows['lint']}")
        return result.returncode, rows, self.log.read_text().splitlines()


def criterion_rows(rows):
    return {name: row for name, row in rows.items() if name.startswith("criterion-")}


def has(row, *parts):
    for part in parts:
        require(part in row["reason"], f"reason lacks {part!r}: {row}")


def case_denied(s):
    criteria = ("1. Independent verifier runs the red command from Checks and requires exit 0.\n"
                f"2. Verifier reruns the green command and `{DISCOVER}` including the new cases. Require exit 0.\n")
    card = s.write("10-discovery", criteria)
    rc, rows, _ = s.replay(card)
    found = criterion_rows(rows)
    require(list(found) == ["criterion-2-command-1"],
            f"wanted one row, criterion-2-command-1, for the discovery command: {sorted(rows)}")
    row = found["criterion-2-command-1"]
    require(row["status"] == "FAIL", f"a command the verifier sandbox denies must be FAIL: {row}")
    has(row, DISCOVER, DENIED, "exit 1", "add this command to Checks")
    require(rc != 0, "card-test exit 0 with a denied criterion command")
    require("WARN card-test: 10-discovery" in s.add_stage(card), "add-stage did not warn on the denied command")

    # Listed in Checks, the ordinary rows own the command and its colours.
    card = s.write("11-listed", criteria, checks=[DISCOVER])
    rc, rows, _ = s.replay(card)
    require(not criterion_rows(rows), f"a command listed in Checks was replayed twice: {criterion_rows(rows)}")
    require(status(rows, "check-1") == "PASS" and status(rows, "sandbox-check-1") == "FAIL",
            f"Checks rows changed: {rows}")


def case_sandbox_only(s):
    card = s.write("20-sandbox-only", "1. Run `bash ok.sh one`, then `bash host-red.sh two`.\n", checks=())
    rc, rows, ran = s.replay(card)
    found = criterion_rows(rows)
    require({k: v["status"] for k, v in found.items()} == {"criterion-1-command-1": "PASS", "criterion-1-command-2": "PASS"},
            f"wanted two PASS rows on a card with no Checks: {found}")
    has(found["criterion-1-command-1"], "bash ok.sh one", "exit 0")
    has(found["criterion-1-command-2"], "bash host-red.sh two", "exit 0")
    require(ran == ["sandbox ok one", "sandbox host-red two"], f"criterion prose ran outside the sandbox, or not once: {ran}")
    require(rc == 0, f"card-test exit {rc} with only PASS and WARN rows")


def case_seats(s):
    criteria = "1. Run `bash denied.sh`.\n"
    card = s.write("30-claude-verifier", criteria, verifier=CLAUDE, worker=SOL_WORKER)
    rc, rows, ran = s.replay(card)
    require(status(rows, "sandbox-check-1") == "PASS", f"the Codex worker's Checks replay went missing: {rows}")
    require(not criterion_rows(rows) and not ran and rc == 0,
            f"a Claude verifier's criterion was replayed in the Codex sandbox: {criterion_rows(rows)} {ran}")
    for n, value in enumerate(("true", "True", "TRUE", "yes", "1"), 20):
        card = s.write(f"{n}-gui", criteria, metadata=f"- **Requires GUI:** {value}\n")
        rc, rows, ran = s.replay(card)
        found = criterion_rows(rows)
        require(list(found) == ["criterion-commands"] and found["criterion-commands"]["status"] == "WARN",
                f"Requires GUI: {value}: wanted one criterion-commands WARN: {found}")
        has(found["criterion-commands"], "Requires GUI", "bash denied.sh")
        require(not ran and rc == 0, f"Requires GUI: {value}: exit {rc}, ran {ran}")
    # Dispatch compares the text exactly, so a value it ignores leaves the seat sandboxed.
    # Cat Herdr 84, 85, 87 and 88 all declared Requires network and were still denied ps.
    for n, field, value in ((32, "Requires network", "true"), (33, "Requires agent home", "true"),
                            (34, "Requires GUI", "false"), (35, "Requires network", "false"),
                            (36, "Requires GUI", "YES"), (37, "Requires GUI", "tRUE"), (38, "Requires GUI", "true "),
                            (39, "Requires network", "Yes"), (41, "Requires network", "yes")):
        card = s.write(f"{n}-grant", criteria, metadata=f"- **{field}:** {value}\n")
        rc, rows, ran = s.replay(card)
        row = rows.get("criterion-1-command-1", {})
        require(row.get("status") == "FAIL" and rc != 0, f"{field}: {value}: a denied command must stay FAIL: {rows}")
        require(ran == ["sandbox denied "], f"{field}: {value}: ran {ran}")
        require((f"does not grant {field}" in row["reason"]) == (value in ("true", "yes")),
                f"{field}: {value}: wrong note on the missing grant: {row}")


def case_grammar(s):
    criteria = """The verifier runs `bash ok.sh preamble` never.

1. Run `bash ok.sh wrapped
   span` and ``bash ok.sh double`` and `A=1 B="x y" C='z' bash ok.sh env`.
   - A nested bullet runs `bash ok.sh nested`.
2. Run `./tool`, `./tool dot`, `bin/tool arg` and `T="$(mktemp -d)" bash own.sh`.
3. Read `git diff "$dispatch_base" HEAD`, `nl -ba ok.sh`, `bin/tool`, `bin/plain arg`, `bin/absent arg`,
   `bin/outside arg`, `../../../../../../../../../../../../bin/echo arg`,
   `bash`, `/bin/sh ok.sh absolute`, `ok.sh`, `additional_findings` and `PASS 40-grammar`.
4. Run `bash ok.sh wrapped span` again, and `true && bash ok.sh compound`.
5. Run `bash ok.sh <case>`, `bash ok.sh ...`, `bash ok.sh \u2026` and `bash ok.sh "$T/unset"`.
   Run `T=x bash ok.sh "$T/late"`, `bash ok.sh ${T:-default}` and `bash ok.sh "it's $T"`.
6. The operator runs `bash ok.sh operator`.
7. Redirect: `bash ok.sh redirected < ok.sh > "$TMPDIR/out"`.
   Literal: `bash ok.sh '$T' \\$T ./...`.

   ```
   bash ok.sh indented-fence
   ```
8. The operator also runs `bash ok.sh operator-too`.
9. The blocks below belong to this item, which the verifier judges.

```
Run `bash ok.sh fenced`.
```

~~~
Run `bash ok.sh tilde-fenced`.
~~~

<!-- `bash ok.sh comment` -->
"""
    card = s.write("40-grammar", criteria, checks=["bash ok.sh nested"],
                   metadata="- **Operator criteria:** 6, 8\n")
    rc, rows, ran = s.replay(card)
    found = criterion_rows(rows)
    want = [
        ("criterion-1-command-1", "PASS", "bash ok.sh wrapped span"),
        ("criterion-1-command-2", "PASS", "bash ok.sh double"),
        ("criterion-1-command-3", "PASS", "A=1 B=\"x y\" C='z' bash ok.sh env"),
        ("criterion-2-command-1", "PASS", "./tool"),
        ("criterion-2-command-2", "PASS", "./tool dot"),
        ("criterion-2-command-3", "PASS", "bin/tool arg"),
        ("criterion-2-command-4", "PASS", 'T="$(mktemp -d)" bash own.sh'),
        ("criterion-5-command-1", "WARN", "bash ok.sh <case>"),
        ("criterion-5-command-2", "WARN", "bash ok.sh ..."),
        ("criterion-5-command-3", "WARN", "bash ok.sh \u2026"),
        ("criterion-5-command-4", "WARN", 'bash ok.sh "$T/unset"'),
        ("criterion-5-command-5", "WARN", 'T=x bash ok.sh "$T/late"'),
        ("criterion-5-command-6", "WARN", "bash ok.sh ${T:-default}"),
        ("criterion-5-command-7", "WARN", 'bash ok.sh "it\'s $T"'),
        ("criterion-7-command-1", "PASS", 'bash ok.sh redirected < ok.sh > "$TMPDIR/out"'),
        ("criterion-7-command-2", "PASS", "bash ok.sh '$T' \\$T ./..."),
    ]
    require([(k, v["status"]) for k, v in found.items()] == [(k, v) for k, v, _ in want],
            f"wrong commands picked from criteria: {[(k, v['status'], v['reason']) for k, v in found.items()]}")
    for name, state, command in want:
        has(found[name], command)
        if state == "WARN":
            has(found[name], "not replayed")
    seen = [line for line in ran if "ok nested" not in line]
    require(seen == ["sandbox ok wrapped span", "sandbox ok double", "sandbox ok env", "sandbox tool ",
                     "sandbox tool dot", "sandbox bin-tool arg", "sandbox own-dir", "sandbox ok redirected",
                     "sandbox ok $T $T ./..."],
            f"the commands that ran differ from the rows, or an assignment did not reach its command: {ran}")
    require(sorted(line for line in ran if "ok nested" in line) == ["sandbox ok nested"],
            f"the listed command did not run once, in the seat: {ran}")
    require(status(rows, "sandbox-check-1") == "PASS" and "check-1" not in rows, f"the listed command's rows: {rows}")
    require(rc == 0, f"card-test exit {rc} with only PASS and WARN rows")
    code, out = s.lint(card)
    require(code == 0 and out.strip() == f"card-lint: OK {card}", f"plain strict lint output changed: {out}")


def case_operator(s):
    # The verifier side reads only comma-separated positive integers on one line; anything else assigns nothing.
    for n, line in ((42, "1-2"), (43, "1 2"), (44, "01"), (45, "1\n- **Operator criteria:** 2")):
        card = s.write(f"{n}-operator", "1. Run `bash ok.sh one`.\n2. Run `bash ok.sh two`.\n", checks=(),
                       metadata=f"- **Operator criteria:** {line}\n")
        _, rows, _ = s.replay(card)
        require(list(criterion_rows(rows)) == ["criterion-1-command-1", "criterion-2-command-1"],
                f"Operator criteria {line!r} hid a command: {criterion_rows(rows)}")


def case_runners(s):
    real = ["bash ok.sh real", "sh ok.sh real", "python3 ok.py real"]
    stubs = "zsh python node npm npx pnpm yarn pytest make swift cargo go uv deno bun ruby perl".split()
    fake = s.work / "fake-bin"
    fake.mkdir()
    for name in stubs:
        (fake / name).write_text(f'#!/bin/sh\necho "${{SEAT:-host}} {name} $*" >>"$RAN"\n')
        (fake / name).chmod(0o700)
    s.env["PATH"] = f"{fake}:{s.env['PATH']}"
    commands = real + [f"{name} arg" for name in stubs]
    card = s.write("46-runners", "1. Run " + ", ".join(f"`{c}`" for c in commands) + ".\n", checks=())
    rc, rows, ran = s.replay(card)
    found = criterion_rows(rows)
    require([row["status"] for row in found.values()] == ["PASS"] * len(commands) and rc == 0,
            f"wanted {len(commands)} PASS rows, one per runner: {found}")
    require(ran == ["sandbox ok real", "sandbox ok real", "sandbox python3 real"] + [f"sandbox {n} arg" for n in stubs],
            f"a runner did not run once in the sandbox: {ran}")


def case_clones(s):
    card = s.write("47-clones", "1. Run `bash fresh.sh one` and `bash fresh.sh two`.\n", checks=())
    rc, rows, ran = s.replay(card)
    require(rc == 0 and ran == ["sandbox fresh one", "sandbox fresh two"],
            f"a command saw a file an earlier command left: {criterion_rows(rows)} {ran}")


def case_dependencies(s):
    ignore = s.repo / ".gitignore"
    ignore.write_text(ignore.read_text() + "node_modules\n")
    modules = s.repo / "node_modules"
    for n, line, state, reason in (
        (48, "", "WARN", "could not copy implicit worktree dependencies"),
        (49, "- **Worktree dependencies:** local-copy\n", "FAIL", "dependencies phase, executable bash"),
    ):
        if state == "WARN":
            modules.mkdir()
            (modules / "escape").symlink_to(s.work)
        else:
            (modules / "escape").unlink()
            modules.rmdir()
        card = s.write(f"{n}-dependencies", "1. Run `bash ok.sh dependent`.\n", checks=(), metadata=line)
        rc, rows, ran = s.replay(card)
        row = rows.get("criterion-1-command-1", {})
        require(row.get("status") == state, f"unprepared dependencies: wanted {state}: {rows}")
        has(row, "bash ok.sh dependent", reason)
        require(not ran and rc == (state == "FAIL"), f"unprepared dependencies: exit {rc}, ran {ran}")


def case_unavailable(s):
    s.env["AUTOMETTA_CODEX_BIN"] = str(s.work / "absent-codex")
    for stage, checks in (("50-absent", ("true",)), ("51-absent-no-checks", ())):
        rc, rows, ran = s.replay(s.write(stage, "1. Run `bash denied.sh`.\n", checks=checks))
        require(status(rows, "sandbox") == "WARN", f"{stage}: wanted one sandbox WARN: {rows}")
        require(not criterion_rows(rows) and not ran and rc == 0,
                f"{stage}: an absent launcher must not judge or run a criterion command: {rows} {ran}")
    require(status(rows, "inputs") == "PASS", f"the inputs row went missing: {sorted(rows)}")


def case_timeout(s):
    card = s.write("60-timeout", "1. Run `bash slow.sh`, then `bash ok.sh after`.\n", checks=())
    rc, rows, _ = s.replay(card, 3)
    row = rows.get("criterion-1-command-1", {})
    require(row.get("status") == "FAIL", f"a command that never ends must be FAIL: {row}")
    has(row, "bash slow.sh", "wait phase, executable ", "timed out after 3 seconds", "add this command to Checks")
    require(status(rows, "criterion-1-command-2") == "PASS", f"a timeout stopped the later command: {rows}")
    require(rc != 0, "card-test exit 0 with a timed out criterion command")


cases = dict(denied=case_denied, sandbox_only=case_sandbox_only, seats=case_seats, grammar=case_grammar,
             operator=case_operator, runners=case_runners, clones=case_clones, dependencies=case_dependencies,
             unavailable=case_unavailable, timeout=case_timeout)
if only and only not in cases:
    sys.exit(f"FAIL: {STAGE}: unknown case: {only}")
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as temp:
            run_case(Fixture(Path(temp).resolve()))
    except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: {STAGE}: {name}: {err}")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 353-card-test-replays-criterion-commands"
