#!/usr/bin/env bash
# Usage: verifier-host-access-contract-smoke.sh [case]
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/354-verifier-host-access.md
cd "$(dirname "$0")/.."
python3 -IB - "$PWD" "${1:-}" <<'PY'
from pathlib import Path
import sys
import time

# Reuse the frozen stage 248 subscriber, without running its cases.
fixture = Path("scripts/declared-seat-gaps-contract-smoke.sh").read_text()
setup = fixture.split("<<'PY'\n", 1)[1].split("\ndef case_declared_gap(", 1)[0]
exec(compile(setup, "248-subscriber", "exec"))

STAGE = "354-verifier-host-access"
CLAUDE = "Claude Opus 5.6 <claude-opus-5-6@local>"
SOL = "GPT-6.1 Sol <gpt-6-1-sol@local>"
LINE = "- **Requires host access:** verifier\n"
REASON = "- **Host access reason:** The suite reads the process table through ps.\n"
GRANT = LINE + REASON
FULL, WORKSPACE, READ = "danger-full-access", "workspace-write", "read-only"
LOCKED, BROKEN = "no read permission", "["
MESSAGE = "verifier runs codex unsandboxed: card declares Requires host access"


class Fixture(Subscriber):
    def __init__(self, work):
        super().__init__(work)
        self.calls = work / "calls"
        self.calls.mkdir()
        self.profiles = work / "profiles"
        bin_dir = work / "bin"
        bin_dir.mkdir()
        # The agent stand-in records its argv, one argument per line, and exits.
        self.tool(bin_dir / "op-fetch", 'for a in "$@"; do printf "%s\\n" "$a"; done >"$CALLS/$$.tmp"\n'
                                        'mv "$CALLS/$$.tmp" "$CALLS/$$.argv"\n')
        self.tool(bin_dir / "codex", "exit 0\n")
        self.tool(bin_dir / "claude", "exit 0\n")
        # The launcher stand-in denies only under the profile that denies ps.
        launcher = work / "launcher"
        self.tool(launcher, 'profile=\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do\n'
                            '  [ "$1" != -P ] || profile=$2\n  shift\ndone\nshift\n'
                            'printf "%s\\n" "$profile" >>"$PROFILES"\nPROFILE=$profile; export PROFILE\nexec "$@"\n')
        self.env.update(PATH=f"{bin_dir}:{self.env['PATH']}", CALLS=str(self.calls), PROFILES=str(self.profiles),
                        AUTOMETTA_CODEX_BIN=str(launcher), AUTOMETTA_ROOT=str(root), AUTOMETTA_NOTIFY="0",
                        AUTOMETTA_CODEX_MODE="subscription", AUTOMETTA_CLAUDE_MODE="subscription",
                        AUTOMETTA_CODEX_TRANSPORT="cli", AUTOMETTA_CLAUDE_TRANSPORT="cli",
                        AUTOMETTA_RESERVE_GATED="1", AUTOMETTA_IGNORE_RESERVE="1", AUTOMETTA_IGNORE_PACE="1",
                        AUTOMETTA_PANEL_POLL_INTERVAL="1", AUTOMETTA_WAKEUPS="0")
        (self.repo / "ps.sh").write_text('[ "$PROFILE" != :workspace ] || '
                                         '{ echo "/bin/ps: Operation not permitted" >&2; exit 1; }\n')
        (self.repo / "red.sh").write_text('[ -z "$PROFILE" ]\n')
        self.git("add", "-A")
        self.git("commit", "-qm", "tools")

    def tool(self, path, body):
        path.write_text("#!/bin/sh\n" + body)
        path.chmod(0o700)

    def write(self, stage, metadata="", worker=SOL, verifier=SOL, criteria="1. Prose only.\n", checks=("true",)):
        path = self.card(stage, checks)
        text = path.read_text()
        for old, new in (
            ("- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n",
             f"- **Worker:** {worker}\n- **Verifier:** {verifier}\n{metadata}"),
            ("cross-family fixture.", "same-family fixture."),
            ("1. Prose only.\n", criteria),
        ):
            require(text.count(old) == 1, f"fixture no longer holds {old!r}")
            text = text.replace(old, new)
        path.write_text(text)
        self.git("commit", "-qam", f"{stage} metadata")
        return path

    def dispatch(self, script, *args, want=1, **env):
        """Run a real spawn script and return its log and the argv of each agent it started."""
        for call in self.calls.iterdir():
            call.unlink()
        result = subprocess.run([str(root / "scripts" / script), *map(str, args)], cwd=self.repo,
                                env=dict(self.env, **env), stdin=subprocess.DEVNULL,
                                capture_output=True, text=True, timeout=60)
        deadline = time.monotonic() + 20
        while len(found := list(self.calls.glob("*.argv"))) < want and time.monotonic() < deadline:
            time.sleep(0.05)
        require(len(found) == want, f"{script} started {len(found)} agents, not {want}: {result.stderr[-600:]}")
        return result.stdout + result.stderr, [call.read_text().splitlines() for call in found]

    def sandbox(self, script, *args, **env):
        log, calls = self.dispatch(script, *args, **env)
        return log, mode(calls[0])

    def replay(self, card, **env):
        self.profiles.write_text("")
        before, self.env = self.env, dict(self.env, **env)
        code, rows = self.card_test(card)
        self.env = before
        require(status(rows, "lint") == "PASS", f"{card.name} fails strict lint: {rows['lint']}")
        return code, rows, self.profiles.read_text().splitlines()


def mode(argv):
    require("codex" in argv and argv.count("--sandbox") == 1, f"not one codex sandbox flag: {argv[:30]}")
    return argv[argv.index("--sandbox") + 1]


def manifest(s, value):
    path = s.repo / ".autometta.local.yaml"
    if value is None:
        path.unlink()
        return
    path.write_text(f"codex:\n  sandbox: {READ if value == LOCKED else value}\n")
    if value == LOCKED:
        path.chmod(0)


def case_verifier(s):
    log, got = s.sandbox("spawn-verifier.sh", s.write("10-granted", GRANT, worker=CLAUDE), s.repo)
    require(got == FULL, f"a Codex verifier with the line got {got}, not {FULL}")
    require(f"{MESSAGE} (10-granted)" in log, f"the dispatch log does not name the grant: {log[-600:]}")
    require("Requires GUI" not in log, f"the dispatch log blames Requires GUI: {log[-600:]}")


def case_next_stage(s):
    granted, plain = s.write("11-granted", GRANT), s.write("12-plain")
    require(s.sandbox("spawn-verifier.sh", granted, s.repo)[1] == FULL, "control: the granted stage is not granted")
    log, got = s.sandbox("spawn-verifier.sh", plain, s.repo)
    require(got == WORKSPACE and "host access" not in log, f"the stage after a grant got {got}: {log[-300:]}")


def case_other_values(s):
    for n, value in enumerate(("true", "worker", "Verifier", "verifier ", "verifier, worker"), 20):
        card = s.write(f"{n}-value", f"- **Requires host access:** {value}\n{REASON}")
        log, got = s.sandbox("spawn-verifier.sh", card, s.repo)
        require(got == WORKSPACE and MESSAGE not in log, f"value {value!r} got {got}")


def case_worker(s):
    require(s.sandbox("spawn-worker.sh", s.write("13-worker", GRANT), s.repo)[1] == WORKSPACE,
            "the grant reached the worker")


def case_fixer(s):
    require(s.sandbox("spawn-worker.sh", "--role", "fixer", s.write("14-fixer", GRANT), s.repo)[1] == WORKSPACE,
            "the grant reached the fixer")


def case_referee(s):
    card = s.write("15-referee", GRANT)
    ruling = "state/uat/15-referee/referee/1/ruling.json"
    (s.repo / ruling).parent.mkdir(parents=True)
    _, got = s.sandbox("spawn-worker.sh", "--role", "referee", card, s.repo,
                       AUTOMETTA_REFEREE_IDENTITY=SOL, AUTOMETTA_REFEREE_RULING=ruling,
                       AUTOMETTA_REFEREE_DIGEST="0" * 64, AUTOMETTA_REFEREE_TRIGGER="class",
                       AUTOMETTA_REFEREE_AUTHORITY="park", AUTOMETTA_FIX_BASE="0" * 40, AUTOMETTA_FIX_START="0" * 40,
                       AUTOMETTA_FIX_VERDICT="state/verifiers/15-referee.json", AUTOMETTA_FIX_ROUND="1")
    require(got == WORKSPACE, "the grant reached the referee")


def case_classify(s):
    card = s.write("16-classify", GRANT)
    (s.repo / "state/verifiers").mkdir()
    (s.repo / "state/logs").mkdir()
    (s.repo / "state/verifiers/16-classify.json").write_text("{}")
    _, got = s.sandbox("spawn-verifier.sh", "--classify", card, s.repo, s.repo,
                       "state/verifiers/16-classify.json", "[]")
    require(got == WORKSPACE, "the grant reached the failure classifier")


def case_panel(s):
    card = s.write("17-panel", GRANT + "- **Verifier panel:** true\n")
    # No panellist starts until the stage record names the panel.
    (s.repo / "state/state.yaml").write_text("current_stage: 17-panel\nstages:\n  - id: 17-panel\n    status: in_progress\n")
    _, calls = s.dispatch("spawn-verifier.sh", card, s.repo, want=3,
                          AUTOMETTA_CLAUDE_MODE_VERIFIER="api", OP_REF_ANTHROPIC_API_KEY="fixture")
    # The panel ends in the background; let it finish before its directory goes.
    deadline = time.monotonic() + 20
    while not (s.repo / "state/verifiers/17-panel.json").exists() and time.monotonic() < deadline:
        time.sleep(0.05)
    codex = [argv for argv in calls if "codex" in argv]
    require(len(codex) == 1 and mode(codex[0]) == WORKSPACE, f"the grant reached the Codex panel member: {codex}")


def case_claude(s):
    seen = []
    for metadata in ("", GRANT):
        log, calls = s.dispatch("spawn-verifier.sh", s.write("18-claude", metadata, verifier=CLAUDE), s.repo)
        require("claude" in calls[0] and "codex" not in calls[0], f"not a claude dispatch: {calls[0][:20]}")
        require("host access" not in log, f"a Claude dispatch reports the grant: {log[-300:]}")
        seen.append(calls[0][:calls[0].index("-p")])
    require(seen[0] == seen[1], f"the line changed a Claude verifier's flags: {seen}")


def codex_home(path, auth_mode):
    path.mkdir()
    (path / "auth.json").write_text(json.dumps({"auth_mode": auth_mode}))
    return str(path)


def case_routes(s):
    card = s.write("34-routes", GRANT)
    s.tool(s.work / "bin/ollama", 'echo "fixture:latest 1 GB"\n')
    for route, env in (
        ("api", dict(AUTOMETTA_CODEX_MODE="api", OP_REF_OPENAI_API_KEY="fixture",
                     AUTOMETTA_CODEX_HOME=codex_home(s.work / "api-home", "apikey"))),
        ("local", dict(AUTOMETTA_CODEX_MODE="local", AUTOMETTA_MODEL_CODEX_LOCAL_VERIFIER="fixture:latest")),
    ):
        _, calls = s.dispatch("spawn-verifier.sh", card, s.repo, **env)
        require(mode(calls[0]) == FULL and ("--oss" in calls[0]) == (route == "local"),
                f"the {route} route got {calls[0][:30]}")
    # The SDK route has its own program, which takes no sandbox flag.
    _, calls = s.dispatch("spawn-verifier.sh", card, s.repo, AUTOMETTA_CODEX_TRANSPORT="sdk",
                          AUTOMETTA_CODEX_SUBSCRIPTION_HOME=codex_home(s.work / "sdk-home", "chatgpt"))
    require(any(arg.endswith("/verify-sdk-openai.py") for arg in calls[0]) and "--sandbox" not in calls[0]
            and FULL not in calls[0], f"the line reached the SDK route: {calls[0][:30]}")


def without_yq(work, path):
    """A PATH that holds every program on this one except yq."""
    mirror = work / "no-yq"
    mirror.mkdir()
    for directory in path.split(":"):
        for program in Path(directory).iterdir() if Path(directory).is_dir() else ():
            link = mirror / program.name
            if program.name != "yq" and not link.is_symlink():
                link.symlink_to(program)
    return str(mirror)


def case_precedence(s):
    plain, line = s.write("30-plain"), s.write("31-line", GRANT)
    gui, both = s.write("32-gui", "- **Requires GUI:** true\n"), s.write("33-both", GRANT + "- **Requires GUI:** true\n")
    # card, environment, manifest, expected sandbox
    for card, variable, setting, want in (
        (plain, None, None, WORKSPACE), (plain, READ, None, READ), (plain, None, READ, READ),
        (plain, FULL, None, FULL), (plain, None, FULL, FULL), (plain, WORKSPACE, FULL, WORKSPACE),
        (plain, "bogus", None, WORKSPACE),
        (gui, READ, READ, FULL), (both, READ, READ, FULL),
        (line, None, None, FULL), (line, WORKSPACE, None, WORKSPACE), (line, READ, FULL, READ),
        (line, None, WORKSPACE, WORKSPACE), (line, None, READ, READ), (line, "bogus", None, WORKSPACE),
        # A manifest with no sandbox value restricts nothing; one that cannot be read may.
        (line, None, '""', FULL),
        (line, None, BROKEN, WORKSPACE), (line, None, LOCKED, WORKSPACE),
        # An empty variable counts as absent.
        (line, "", None, FULL), (line, "", READ, READ), (plain, "", None, WORKSPACE),
    ):
        env = {} if variable is None else {"AUTOMETTA_CODEX_SANDBOX": variable}
        if setting:
            manifest(s, setting)
        log, got = s.sandbox("spawn-verifier.sh", card, s.repo, **env)
        if setting:
            manifest(s, None)
        label = f"{card.stem} with environment {variable!r} and manifest {setting}"
        require(got == want, f"{label} got {got}, not {want}")
        if card == line and want != FULL:
            require(MESSAGE not in log and "Requires host access has no effect" in log,
                    f"{label}: the log does not say the line was overruled: {log[-400:]}")


def case_lint(s):
    code, out = s.lint(s.write("40-good", GRANT))
    require(code == 0 and "host-access" not in out, f"lint refused a valid line: {out}")
    bad = [f"- **Requires host access:** {value}\n{REASON}" for value in
           ("true", "worker", "Verifier", "verifier ", "verifier, worker")]
    bad += [f"- **Requires host access:**\n{REASON}", LINE + GRANT, LINE, LINE + "- **Host access reason:**\n",
            LINE + "- **Host access reason:**   \n"]
    cards = [s.write(f"{n}-bad", text) for n, text in enumerate(bad, 41)]
    # Dispatch reads the first such line anywhere in the file, so a stray one is refused too.
    for n, stray in enumerate((f"```\n{LINE}```\n", f"<!--\n{LINE}-->\n", LINE), 60):
        cards.append(s.write(f"{n}-stray", REASON, criteria="1. Prose only.\n\n" + stray))
    for card in cards:
        code, out = s.lint(card)
        errors = [line for line in out.splitlines() if line.startswith("card-lint: ERROR")]
        require(code != 0 and len(errors) == 1 and ": host-access: " in errors[0],
                f"{card.stem}: wanted exactly one host-access error: {out}")


def case_card_test(s):
    criteria = "1. Run `bash ps.sh` and `bash red.sh`.\n"
    network = "- **Requires network:** true\n"
    # Without the line, card 353's behaviour.
    _, rows, used = s.replay(s.write("50-plain", network, worker=CLAUDE, criteria=criteria))
    require(status(rows, "criterion-1-command-1") == "FAIL" and set(used) == {":workspace"},
            f"a card without the line changed: {rows} {used}")
    # With it, the verifier's real sandbox for its criteria and, as the only Codex seat, for Checks.
    code, rows, used = s.replay(s.write("51-line", GRANT + network, worker=CLAUDE, criteria=criteria,
                                        checks=("bash ./ps.sh",)))
    require(used == [":danger-full-access"] * 3, f"the line did not choose the verifier's sandbox: {used}")
    for check, want in (("sandbox-check-1", "PASS"), ("criterion-1-command-1", "PASS"), ("criterion-1-command-2", "FAIL")):
        require(status(rows, check) == want and FULL in rows[check]["reason"],
                f"{check}: wanted {want} naming {FULL}: {rows[check]}")
    require("does not grant" not in rows["criterion-1-command-2"]["reason"] and code != 0,
            f"a full-access replay reports a missing grant: {rows['criterion-1-command-2']}")
    # A Codex worker still runs the Checks in its own narrower sandbox, where this one fails before and after its host run.
    _, rows, used = s.replay(s.write("52-two-codex", GRANT, criteria=criteria, checks=("bash ./ps.sh",)))
    require(used == [":workspace"] * 2 + [":danger-full-access"] * 2,
            f"the Codex worker's Checks left its sandbox: {used}")
    require(status(rows, "sandbox-check-1") == "FAIL" and status(rows, "criterion-1-command-1") == "PASS",
            f"wrong seats: {rows}")
    # Whatever stops the grant at dispatch stops it here.
    card, panel = (s.write("53-stopped", GRANT, worker=CLAUDE, criteria=criteria),
                   s.write("56-panel", GRANT + "- **Verifier panel:** true\n", worker=CLAUDE, criteria=criteria))
    for stopped, setting, env in (
        (card, WORKSPACE, {}), (card, BROKEN, {}), (card, LOCKED, {}),
        (card, None, {"AUTOMETTA_CODEX_SANDBOX": WORKSPACE}),
        (panel, None, {}), (card, None, {"AUTOMETTA_VERIFIER_PANEL": "1"}),
        (card, None, {"AUTOMETTA_CODEX_TRANSPORT": "sdk"}),
    ):
        if setting:
            manifest(s, setting)
        _, rows, used = s.replay(stopped, **env)
        if setting:
            manifest(s, None)
        label = f"{stopped.stem} with manifest {setting} and {env}"
        require(status(rows, "criterion-1-command-1") == "FAIL" and set(used) == {":workspace"},
                f"{label} still replayed with full access: {used}")
    # The transport is dispatch's own choice: the manifest's, else the SDK where its packages and
    # its sign-in are present, else codex exec. An empty variable counts as unset.
    chosen = s.repo / ".autometta.local.yaml"
    packages, broken = s.work / "packages", s.work / "no-packages"
    for directory, body in ((packages, ""), (broken, None)):
        directory.mkdir()
        for name in ("openai_codex", "jsonschema"):
            if body is not None:
                (directory / f"{name}.py").write_text(body)
    (broken / "sitecustomize.py").write_text(
        "import importlib.util\nfind = importlib.util.find_spec\n"
        "importlib.util.find_spec = lambda name, *rest: None if name == 'openai_codex' else find(name, *rest)\n")
    signed_in = codex_home(s.work / "signed-in", "chatgpt")
    auto = dict(AUTOMETTA_CODEX_TRANSPORT="", AUTOMETTA_CODEX_SUBSCRIPTION_HOME=signed_in)
    for label, transport, env, want in (
        ("manifest SDK", "sdk", dict(auto, PYTHONPATH=str(broken)), ":workspace"),
        ("automatic SDK", None, dict(auto, PYTHONPATH=str(packages)), ":workspace"),
        ("manifest CLI over automatic SDK", "cli", dict(auto, PYTHONPATH=str(packages)), ":danger-full-access"),
        ("CLI fallback", None, dict(auto, PYTHONPATH=str(broken)), ":danger-full-access"),
    ):
        if transport:
            chosen.write_text(f"verifier:\n  codex:\n    transport: {transport}\n")
        _, rows, used = s.replay(card, **env)
        chosen.unlink(missing_ok=True)
        require(set(used) == {want}, f"{label}: replayed under {used}, not {want}")
    # Without yq nobody can tell what the manifest says.
    manifest(s, WORKSPACE)
    _, rows, used = s.replay(card, PATH=without_yq(s.work, s.env["PATH"]))
    manifest(s, None)
    require(set(used) == {":workspace"}, f"a manifest nobody could read did not stop the line: {used}")
    # An empty variable does not.
    _, rows, used = s.replay(card, AUTOMETTA_CODEX_SANDBOX="")
    require(set(used) == {":danger-full-access"}, f"an empty environment value overruled the line: {used}")
    # Requires GUI still wins, with card 353's single warning and no replay.
    _, rows, used = s.replay(s.write("55-gui", GRANT + "- **Requires GUI:** true\n", worker=CLAUDE, criteria=criteria))
    require(status(rows, "criterion-commands") == "WARN" and "Requires GUI" in rows["criterion-commands"]["reason"]
            and not [name for name in rows if name.startswith("criterion-1")], f"Requires GUI lost to the line: {rows}")
    # The line does nothing for a Claude verifier.
    _, rows, used = s.replay(s.write("54-claude", GRANT, verifier=CLAUDE, criteria=criteria))
    require(used == [":workspace"] and not [name for name in rows if name.startswith("criterion-")],
            f"a Claude verifier's card changed: {used} {sorted(rows)}")


def case_docs(s):
    for name in ("templates/stage-card.md", "docs/dispatch-contract.md"):
        text = (root / name).read_text()
        for part in ("Requires host access", "Host access reason", "process table"):
            require(part in text, f"{name} does not mention {part!r}")
        # Copied as it stands, neither file may carry a live grant.
        require(LINE not in text, f"{name} holds a live grant line")


cases = dict(verifier=case_verifier, next_stage=case_next_stage, other_values=case_other_values, worker=case_worker,
             fixer=case_fixer, referee=case_referee, classify=case_classify, panel=case_panel, claude=case_claude,
             routes=case_routes, precedence=case_precedence, lint=case_lint, card_test=case_card_test, docs=case_docs)
if only and only not in cases:
    sys.exit(f"FAIL: {STAGE}: unknown case: {only}")
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temp:
            run_case(Fixture(Path(temp).resolve()))
    except (AssertionError, OSError, KeyError, ValueError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: {STAGE}: {name}: {err}")
PY
# AUTOMETTA-CONTRACT-END
echo "PASS: 354-verifier-host-access"
