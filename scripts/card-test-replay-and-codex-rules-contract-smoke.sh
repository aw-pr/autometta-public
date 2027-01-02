#!/usr/bin/env bash
# Frozen contract for stage card 376. Every Codex launch ignores personal rules
# files, a card-test receipt keeps what each command printed, and a private
# dependency copy accepts npm workspace links. Offline: agents and the sandbox
# launcher are stand-ins, and every repository is temporary.
#
# Usage: card-test-replay-and-codex-rules-contract-smoke.sh [case]
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/376-card-test-replay-and-codex-rules.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-}" <<'PY'
from pathlib import Path
import sys

# Reuse the frozen stage 354 subscriber and its recording launchers, without running its cases.
source = Path("scripts/verifier-host-access-contract-smoke.sh").read_text()
setup = source.split("<<'PY'\n", 1)[1].split("\ndef case_verifier(", 1)[0]
exec(compile(setup, "354-subscriber", "exec"))

STAGE = "376-card-test-replay-and-codex-rules"
FLAG = "--ignore-rules"
LOCAL = "- **Worktree dependencies:** local-copy\n"


def ignores_rules(label, argv, policy='approval_policy="never"'):
    require("codex" in argv and argv[argv.index("codex") + 1] == "exec", f"{label}: not a codex exec launch: {argv[:20]}")
    # The launcher records one line per argument, so the prompt spans many: stop where it starts.
    options = argv[argv.index("codex") + 2:]
    options = options[:options.index("<!--")] if "<!--" in options else options
    require(options.count(FLAG) == 1, f"{label}: the launch does not pass {FLAG} once: {options}")
    require([arg for arg in options if "approval_policy" in arg] == [policy] * bool(policy) and options.count("--sandbox") == 1,
            f"{label}: the approval policy or the sandbox changed: {options}")


def codex_home(s, auth_mode):
    path = s.work / f"home-{auth_mode}"
    path.mkdir()
    (path / "auth.json").write_text(json.dumps({"auth_mode": auth_mode}))
    return str(path)


def routes(s):
    s.tool(s.work / "bin/ollama", '[ "$1" = list ] && printf "NAME\\nfixture:latest\\n"\n[ "$1" = show ] && printf "  Capabilities\\n    thinking\\n"\nexit 0\n')
    return [("subscription", {}),
            ("api", dict(AUTOMETTA_CODEX_MODE="api", OP_REF_OPENAI_API_KEY="fixture",
                         AUTOMETTA_CODEX_HOME=codex_home(s, "apikey"))),
            ("local", dict(AUTOMETTA_CODEX_MODE="local", AUTOMETTA_MODEL_CODEX_LOCAL="fixture:latest"))]


def case_rules_worker(s):
    card = s.write("10-worker")
    for route, env in routes(s):
        _, calls = s.dispatch("spawn-worker.sh", card, s.repo, **env)
        ignores_rules(f"worker, {route} route", calls[0])
        require(("--oss" in calls[0]) == (route == "local"), f"worker, {route} route: wrong route: {calls[0][:20]}")
    _, calls = s.dispatch("spawn-worker.sh", "--role", "fixer", card, s.repo)
    ignores_rules("fixer", calls[0])
    ruling = "state/uat/10-worker/referee/1/ruling.json"
    (s.repo / ruling).parent.mkdir(parents=True)
    _, calls = s.dispatch("spawn-worker.sh", "--role", "referee", card, s.repo,
                          AUTOMETTA_REFEREE_IDENTITY=SOL, AUTOMETTA_REFEREE_RULING=ruling,
                          AUTOMETTA_REFEREE_DIGEST="0" * 64, AUTOMETTA_REFEREE_TRIGGER="class",
                          AUTOMETTA_REFEREE_AUTHORITY="park", AUTOMETTA_FIX_BASE="0" * 40, AUTOMETTA_FIX_START="0" * 40,
                          AUTOMETTA_FIX_VERDICT="state/verifiers/10-worker.json", AUTOMETTA_FIX_ROUND="1")
    ignores_rules("referee", calls[0])


def case_rules_verifier(s):
    card = s.write("11-verifier")
    for route, env in routes(s):
        _, calls = s.dispatch("spawn-verifier.sh", card, s.repo, **env)
        ignores_rules(f"verifier, {route} route", calls[0])
    (s.repo / "state/verifiers").mkdir(exist_ok=True)
    (s.repo / "state/logs").mkdir(exist_ok=True)
    (s.repo / "state/verifiers/11-verifier.json").write_text("{}")
    _, calls = s.dispatch("spawn-verifier.sh", "--classify", card, s.repo, s.repo, "state/verifiers/11-verifier.json", "[]")
    ignores_rules("failure classifier", calls[0])


def case_rules_panel(s):
    card = s.write("12-panel", "- **Verifier panel:** true\n")
    (s.repo / "state/state.yaml").write_text("current_stage: 12-panel\nstages:\n  - id: 12-panel\n    status: in_progress\n")
    _, calls = s.dispatch("spawn-verifier.sh", card, s.repo, want=3,
                          AUTOMETTA_CLAUDE_MODE_VERIFIER="api", OP_REF_ANTHROPIC_API_KEY="fixture")
    # The panel ends in the background; let it finish before its directory goes.
    deadline = time.monotonic() + 20
    while not (s.repo / "state/verifiers/12-panel.json").exists() and time.monotonic() < deadline:
        time.sleep(0.05)
    codex = [argv for argv in calls if "codex" in argv]
    require(len(codex) == 1, f"the panel started {len(codex)} Codex members, not one")
    ignores_rules("panel member", codex[0])


def case_rules_without_policy(s):
    # An operator who drops the approval override does not get the rules back.
    _, calls = s.dispatch("spawn-worker.sh", s.write("13-no-policy"), s.repo, AUTOMETTA_CODEX_APPROVAL_POLICY="")
    ignores_rules("no approval policy", calls[0], policy="")


def case_rules_claude(s):
    _, calls = s.dispatch("spawn-worker.sh", s.write("14-claude", worker=CLAUDE), s.repo)
    require("claude" in calls[0] and FLAG not in calls[0], f"a Claude launch carries a Codex flag: {calls[0][:20]}")


def receipt(s, card):
    code, rows = s.card_test(card)
    return code, rows, json.loads((s.repo / f"state/card-tests/{card.stem}.json").read_text())


def kept(data, check):
    require(isinstance(data.get("outputs"), dict), "the receipt has no outputs object")
    require(check in data["outputs"], f"the receipt keeps no output for {check}: {sorted(data['outputs'])}")
    return data["outputs"][check]


def seat_only(rows, data, *numbers):
    for n in numbers:
        require(status(rows, f"sandbox-check-{n}") == "PASS", f"control: {rows[f'sandbox-check-{n}']}")
        require(f"check-{n}" not in rows and f"check-{n}" not in data["outputs"],
                f"check-{n} repeats a green that passed in the seat")


def case_outputs(s):
    (s.repo / "assert.sh").write_text('echo "3 failed, 2 passed"\necho "AssertionError: drop is not hybrid" >&2\nexit 1\n')
    (s.repo / "ok.sh").write_text('echo "7 passed"\n')
    (s.repo / "long.sh").write_text('i=0\nwhile [ $i -lt 400 ]; do echo "line $i"; i=$((i+1)); done\necho "last line"\n')
    s.git("add", "-A")
    s.git("commit", "-qm", "scripts")
    card = s.write("20-outputs", criteria="1. Verifier: `bash ok.sh extra` exits 0.\n",
                   checks=("bash assert.sh", "bash ok.sh", "true", "bash long.sh"))
    card.write_text(card.read_text().replace("- green: bash assert.sh", "- red: bash assert.sh"))
    s.git("commit", "-qam", "red check")
    code, rows, data = receipt(s, card)
    require(code == 0, f"control: card-test failed: {[row for row in rows.values() if row['status'] == 'FAIL']}")
    red = "3 failed, 2 passed\nAssertionError: drop is not hybrid"
    for prefix in ("check-", "sandbox-check-"):
        require(rows[prefix + "1"] == dict(check=prefix + "1", status="PASS", reason="expected red, exit 1"),
                f"the row itself changed: {rows[prefix + '1']}")
        require(kept(data, prefix + "1") == red, f"{prefix}1: the red's own words are not kept: {data['outputs'][prefix + '1']!r}")
    require(kept(data, "sandbox-check-2") == "7 passed", f"a pass keeps no output: {data['outputs']['sandbox-check-2']!r}")
    require(status(rows, "sandbox-check-3") == "PASS" and "sandbox-check-3" not in data["outputs"],
            "a silent command has an output entry")
    tail = kept(data, "sandbox-check-4")
    require(tail.endswith("\nlast line") and len(tail.encode()) <= 1000, f"not a bounded tail: {len(tail)} characters")
    seat_only(rows, data, 2, 3, 4)
    require(kept(data, "criterion-1-command-1") == "7 passed", "a criterion command keeps no output")
    require(set(data["outputs"]) <= set(rows), f"outputs name checks with no row: {sorted(set(data['outputs']) - set(rows))}")
    require(all(set(row) == {"check", "status", "reason"} for row in data["results"]), "a results row gained or lost a field")


def case_outputs_fail_and_gap(s):
    (s.repo / "assert.sh").write_text('echo "3 failed"\nexit 1\n')
    s.git("add", "-A")
    s.git("commit", "-qm", "script")
    _, rows, data = receipt(s, s.write("22-rows", "- **Seat gap:** check 2: not installed on this seat\n",
                                       checks=("bash assert.sh", "no-such-tool --version")))
    require(status(rows, "check-1") == "FAIL" and status(rows, "check-2") == "GAP", f"control: {rows}")
    require(kept(data, "check-1") == "3 failed", f"a failed row keeps the wrong words: {data['outputs']['check-1']!r}")
    for check in ("check-2", "sandbox-check-2"):
        text = kept(data, check)
        require("no-such-tool" in text and "card-test-" not in text, f"{check}: card-test's own marker is kept: {text!r}")


def case_outputs_edges(s):
    (s.repo / "wide.sh").write_text('i=0\nwhile [ $i -lt 400 ]; do printf "\\342\\202\\254"; i=$((i+1)); done\n')
    (s.repo / "bytes.sh").write_text('printf "  \\377 7 passed  \\n\\n"\n')
    (s.repo / "blank.sh").write_text('printf "  \\n\\n"\n')
    s.git("add", "-A")
    s.git("commit", "-qm", "scripts")
    _, rows, data = receipt(s, s.write("23-edges", checks=("bash wide.sh", "bash bytes.sh", "bash blank.sh",
                                                           "no-such-tool --version", "if then")))
    seat_only(rows, data, 1, 2, 3)
    # 1,000 bytes hold 333 three-byte characters and the last byte of one more.
    require(kept(data, "sandbox-check-1") == "\ufffd" + "\u20ac" * 333, f"a cut character: {data['outputs']['sandbox-check-1'][:9]!r}")
    require(kept(data, "sandbox-check-2") == "\ufffd 7 passed", f"an invalid byte: {data['outputs']['sandbox-check-2']!r}")
    require("sandbox-check-3" not in data["outputs"], "white space alone has an output entry")
    for prefix in ("check-", "sandbox-check-"):
        got = [status(rows, f"{prefix}{n}") for n in (4, 5)]
        require(got == ["FAIL", "FAIL"], f"control: {prefix}rows read {got}")
        require("no-such-tool" in kept(data, prefix + "4"), f"{prefix}4: the shell's own diagnostic is lost")
        require(prefix + "5" not in data["outputs"], f"{prefix}5: a command that never started has an output entry")


def case_outputs_frozen_test(s):
    test = s.repo / "red.sh"
    test.write_text("#!/usr/bin/env bash\n# AUTOMETTA-CONTRACT-""BEGIN card=stage-cards/21-frozen.md\n"
                    'echo "FAIL: 21: the count is wrong" >&2\nexit 1\n# AUTOMETTA-CONTRACT-""END\n')
    s.git("add", "-A")
    s.git("commit", "-qm", "test")
    digest = s.run([root / "scripts/check-contract-test-gate.sh", "print", test]).stdout.strip()
    card = s.write("21-frozen")
    card.write_text(card.read_text().replace("- **Test file:** None\n- **Assertions digest:** None",
                                             f"- **Test file:** red.sh\n- **Assertions digest:** {digest}"))
    s.git("commit", "-qam", "name the test")
    _, rows, data = receipt(s, card)
    require(status(rows, "frozen-test") == "PASS", f"control: the frozen test is not red: {rows['frozen-test']}")
    require(kept(data, "frozen-test") == "FAIL: 21: the count is wrong", f"wrong words: {data['outputs']['frozen-test']!r}")


def workspace(s):
    """An npm workspaces checkout: tracked packages, and node_modules that links to them."""
    for name in ("packages/lib", "apps/web", "packages/bare"):
        (s.repo / name).mkdir(parents=True)
    (s.repo / "packages/lib/package.json").write_text('{"name":"@app/lib"}\n')
    (s.repo / "packages/lib/value").write_text("original\n")
    (s.repo / "packages/lib/cli.sh").write_text('#!/bin/sh\ncat node_modules/@app/lib/value\necho changed >node_modules/@app/lib/value\n')
    (s.repo / "packages/lib/cli.sh").chmod(0o755)
    (s.repo / "apps/web/package.json").write_text('{"name":"web"}\n')
    (s.repo / "packages/bare/value").write_text("no package.json\n")
    (s.repo / "packages/away").symlink_to("/usr")
    (s.repo / "fixture.txt").write_text("a file\n")
    (s.repo / ".gitignore").write_text("state/\nnode_modules\npackages/untracked\n")
    s.git("add", "-A")
    s.git("commit", "-qm", "workspace")
    modules = s.repo / "node_modules"
    for name in ("@app", ".bin", "plain"):
        (modules / name).mkdir(parents=True)
    (modules / "plain/value").write_text("a dependency\n")
    (modules / "@app/lib").symlink_to("../../packages/lib")
    (modules / "web").symlink_to("../apps/web")
    (modules / ".bin/lib").symlink_to("../@app/lib/cli.sh")
    return modules


def case_workspace_links(s):
    workspace(s)
    use = 'test ! -L node_modules && test "$(node_modules/.bin/lib)" = original && test -f node_modules/web/package.json && grep -q changed packages/lib/value'
    for stage, metadata in (("30-declared", LOCAL), ("31-implicit", "")):
        code, rows, data = receipt(s, s.write(stage, metadata, checks=(use,)))
        require(status(rows, "sandbox-check-1") == "PASS",
                f"{stage}: sandbox-check-1 cannot use the workspace packages: {rows['sandbox-check-1']}")
        seat_only(rows, data, 1)
    require((s.repo / "packages/lib/value").read_text() == "original\n", "the replay wrote through a link into the subscriber")


def provision(s, name):
    work = s.work / name
    s.git("worktree", "add", "-q", "--detach", str(work), "HEAD")
    result = s.run(["bash", "-c", 'source "$1"; provision_worktree_dependencies "$2" "$3"', "provision",
                    root / "scripts/worktree-readiness.sh", s.repo / "node_modules", work])
    return work, result


def case_workspace_worktree(s):
    workspace(s)
    work, result = provision(s, "accepted")
    require(result.returncode == 0, f"the run worktree got no dependency copy: {result.stderr.strip()}")
    reached = (work / "node_modules/@app/lib").resolve()
    require(reached == (work / "packages/lib").resolve(), f"the link reaches {reached}, not the run worktree's own package")
    require((work / "node_modules/plain/value").read_text() == "a dependency\n", "an ordinary dependency was not copied")


def case_links_still_refused(s):
    modules = workspace(s)
    (s.repo / "packages/untracked").mkdir()
    (s.repo / "packages/untracked/package.json").write_text("{}\n")
    outside = s.work / "outside"
    outside.mkdir()
    (outside / "package.json").write_text("{}\n")
    (modules / "plain/node_modules").mkdir()
    for n, (label, link, target) in enumerate([
        ("a file of the checkout", "bad", "../fixture.txt"),
        ("a directory with no package.json", "@app/bad", "../../packages/bare"),
        ("a package the worktree lacks", "@app/bad", "../../packages/untracked"),
        ("the checkout itself", "bad", ".."),
        ("a directory outside the checkout", "bad", "../../outside"),
        ("an absolute path", "@app/bad", str(s.repo / "packages/lib")),
        ("a package reached through a link that leaves", "@app/bad", "../../packages/away/lib"),
        ("a nested entry", "plain/node_modules/bad", "../../../packages/lib"),
        ("a command that leaves on its own", ".bin/bad", "../../packages/lib/cli.sh"),
        ("a command that climbs out through a package", ".bin/bad", "../@app/lib/../../../outside/package.json"),
    ]):
        entry = modules / link
        entry.symlink_to(target)
        work, result = provision(s, f"refused-{n}")
        entry.unlink()
        require(result.returncode != 0 and f"Unsafe node_modules symlink {link} " in result.stderr,
                f"{label} was not refused by name: exit {result.returncode}: {result.stderr.strip()}")
        require("workspace link" in result.stderr, f"{label}: the refusal does not name the workspace form: {result.stderr.strip()}")
        require(not (work / "node_modules").exists() and not list(work.glob(".autometta-node-modules.*")),
                f"{label}: the refusal left a dependency copy behind")


def case_docs(s):
    text = (root / "docs/setup.md").read_text()
    section = " ".join(text.split("### Worktree dependencies", 1)[1].split("\n### ", 1)[0].split())
    for old in ("checks that relative symlinks stay inside the copy.", "files or relative links that stay inside `node_modules`."):
        require(old not in section, f"the section still says that every link must stay inside: {old}")
    for term in ("workspace link", "package.json", "run worktree's own"):
        require(term in section, f"the section does not say: {term}")


cases = [(name, value) for name, value in list(globals().items()) if name.startswith("case_")]
only = sys.argv[2]
if only and f"case_{only}" not in dict(cases):
    sys.exit(f"FAIL: {STAGE}: no case {only}")
failed = False
for name, case in cases:
    if only and name != f"case_{only}":
        continue
    with tempfile.TemporaryDirectory() as directory:
        try:
            case(Fixture(Path(directory).resolve()))
        except AssertionError as exc:
            print(f"FAIL: {STAGE}: {name[5:]}: {exc}", file=sys.stderr)
            failed = True
        else:
            print(f"ok {name[5:]}")
sys.exit(failed)
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 376-card-test-replay-and-codex-rules"
