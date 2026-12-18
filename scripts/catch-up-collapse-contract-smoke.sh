#!/usr/bin/env bash
# Catch-up collapses the lifecycle history of replaced attempts and of parked
# or superseded stages, and still delivers everything that needs action.
# Run one case with: bash scripts/catch-up-collapse-contract-smoke.sh Collapse.test_<case>
set -euo pipefail
cd "$(dirname "$0")/.."
smoke_home="$(mktemp -d)"
trap 'rm -rf "$smoke_home"' EXIT
export AUTOMETTA_HOME="$smoke_home" PHAT_CONTROLLER_HOME="$smoke_home"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/264-catch-up-collapses-replaced-attempts.md
python3 - "$@" <<'PY'
import hashlib, json, os, re, subprocess, sys, tempfile, unittest, uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path.cwd()
HOOK = ROOT / "scripts/hooks/escalation-context.py"
LIB = ROOT / "scripts/lib"
CARD = "264"

WRAPPER = """import runpy, sys
lib, hook, family = sys.argv[1:]
sys.path.insert(0, lib)
import session_context
session_context.headless_ancestor = lambda: False
sys.argv = [hook, family]
runpy.run_path(hook, run_name="__main__")
"""

STATE = """stages:
  - id: 05-retry
    status: in_progress
    run_id: r1
  - id: 06-parked
    status: verifier_failed
    run_id: r1
  - id: 07-old
    status: superseded
    run_id: r1
  - id: 08-await
    status: completed
    run_id: r1
    commit: abc1234
    integration: {state: awaiting}
  - id: 09-requeued
    status: pending
    run_id: r1
"""

LIVE_STATE = STATE + """  - id: 10-fixing
    status: verifier_failed
    run_id: r1
    fix_loop: {state: open}
  - id: 11-orphan
    status: stalled
    run_id: r1
"""

ROUTINE_REPLACED = [f"{a}-{k}" for a in ("R1", "R2") for k in ("WS", "WF", "VS", "VF", "BL")]
PARKED_ROUTINE = [f"{a}-{k}" for a in ("P1", "P2", "P3") for k in ("WS", "WF", "VS", "VF")] + ["P1-BL", "P2-BL"]
SUPERSEDED = ["S-WS", "S-WF", "S-VS", "S-VF", "S-BL"]
MUST_DELIVER = ["PENDING-ESCALATION", "R3-LIVE", "P-BLOCKED-LATEST", "P-FRESH", "AWAIT-OPEN",
                "Q1-WS", "Q1-VF", "Q1-BL"]


class Collapse(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.home = self.root / "home"
        pending = self.home / "escalations/pending"
        pending.mkdir(parents=True)
        (self.home / "subscribers").mkdir()
        self.events = self.home / "lifecycle-events"
        self.events.mkdir()
        self.repo = self.root / "alpha"
        self.other = self.root / "beta"
        for repo in (self.repo, self.other):
            (repo / "state").mkdir(parents=True)
            (self.home / "subscribers" / (repo.name + ".yaml")).write_text(
                f'repo_path: "{repo}"\nweight: 1\nenabled: true\n')
        (self.repo / "state/state.yaml").write_text(STATE)
        (pending / "001.md").write_text(
            f'---\nrepo: "{self.repo}"\nstage: "06-parked"\nkind: "failed"\n---\n\nPENDING-ESCALATION\n')
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        (bin_dir / "ps").write_text("#!/bin/sh\nprintf '1 interactive-fixture\\n'\n")
        (bin_dir / "ps").chmod(0o755)
        self.env = dict(os.environ, AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(pending.parent),
                        PATH=str(bin_dir) + os.pathsep + os.environ["PATH"])
        self.env.pop("AUTOMETTA_ESCALATION_HOOK", None)
        ledger = self.root / "proposals.jsonl"
        ledger.write_text("")
        self.env["PROPOSALS_LEDGER_PATH"] = str(ledger)
        self.env.pop("CLAUDE_PROJECT_DIR", None)
        self.base = datetime.now(timezone.utc) - timedelta(days=1)
        self.clock = 0
        # 05-retry: two failed attempts, then a third that is still running.
        for attempt in ("R1", "R2"):
            self.attempt("05-retry", attempt, "FAIL", blocked=True)
        self.notice("05-retry", "worker_started", "R3-LIVE", "started", agent="R3-w")
        # 06-parked: three failed attempts, the stage left at verifier_failed.
        for attempt in ("P1", "P2", "P3"):
            self.attempt("06-parked", attempt, "FAIL", blocked=attempt != "P3")
        self.notice("06-parked", "stage_blocked", "P-BLOCKED-LATEST", "verifier_failed")
        self.notice("06-parked", "referee_finished", "P-FRESH", "park", fresh=True)
        # 07-old: one attempt, then superseded by the operator.
        self.attempt("07-old", "S", "FAIL", blocked=True)
        # 08-await: passed and waiting to be integrated.
        self.notice("08-await", "stage_awaiting_integration", "AWAIT-OPEN", "awaiting")
        # 09-requeued: failed once and requeued, not dispatched again yet.
        self.notice("09-requeued", "worker_started", "Q1-WS", "started", agent="Q1-w")
        self.notice("09-requeued", "verifier_finished", "Q1-VF", "FAIL", agent="Q1-v")
        self.notice("09-requeued", "stage_blocked", "Q1-BL", "verifier_failed")
        # The same stage id dispatched later in another project replaces nothing here.
        self.notice("09-requeued", "worker_started", "BETA-WS", "started", repo=self.other, agent="B-w")

    def attempt(self, stage, label, verdict, blocked):
        self.notice(stage, "worker_started", f"{label}-WS", "started", agent=f"{label}-w")
        self.notice(stage, "worker_finished", f"{label}-WF", "pass", agent=f"{label}-w")
        self.notice(stage, "verifier_started", f"{label}-VS", "started", agent=f"{label}-v")
        self.notice(stage, "verifier_finished", f"{label}-VF", verdict, agent=f"{label}-v",
                    evidence=f"state/verifiers/{stage}.json")
        if blocked:
            self.notice(stage, "stage_blocked", f"{label}-BL", "verifier_failed")

    def notice(self, stage, kind, marker, result, repo=None, agent=None, fresh=False, evidence=None):
        self.clock += 60
        created = datetime.now(timezone.utc) if fresh else self.base + timedelta(seconds=self.clock)
        key = hashlib.sha256(uuid.uuid4().bytes).hexdigest()
        record = dict(id=key, repo=str((repo or self.repo).resolve()), kind=kind, stage=stage,
                      created_at=created.isoformat(), summary=marker, result=result, run_id="r1",
                      evidence=evidence or "state/state.yaml")
        if agent:
            record["agent_id"] = agent
        (self.events / (key + ".json")).write_text(json.dumps(record))

    def invoke(self, event="UserPromptSubmit", family="claude", session="s1", **extra):
        payload = dict(session_id=session, hook_event_name=event, cwd=str(self.root), **extra)
        result = subprocess.run([sys.executable, "-c", WRAPPER, str(LIB), str(HOOK), family],
                                input=json.dumps(payload), env=self.env, text=True,
                                capture_output=True, timeout=20)
        self.assertEqual((result.returncode, result.stderr), (0, ""), f"{CARD}: the hook failed")
        if not result.stdout.strip():
            return ""
        return json.loads(result.stdout)["hookSpecificOutput"]["additionalContext"]

    def drain(self, family="claude", session="s1", source="startup"):
        pages = [self.invoke("SessionStart", family, session, source=source)]
        for _ in range(12):
            page = self.invoke("UserPromptSubmit", family, session)
            if not page:
                return pages
            pages.append(page)
        self.fail(f"{CARD}: delivery never went quiet")

    @staticmethod
    def stage_lines(text, stage):
        return [line for line in text.splitlines()
                if not line.lstrip().startswith("{") and re.search(rf"\b{re.escape(stage)}\b", line)]

    def absent(self, text, markers, why):
        leaked = [m for m in markers if f'"summary": "{m}"' in text]
        self.assertEqual(leaked, [], f"{CARD}: {why}: delivered in full {leaked}")

    def present(self, text, markers, why):
        missing = [m for m in markers if f'"summary": "{m}"' not in text]
        self.assertEqual(missing, [], f"{CARD}: {why}: missing {missing}")

    def test_replaced_attempts(self):
        for family in ("claude", "codex"):
            for source in ("startup", "compact", "clear"):
                text = "\n".join(self.drain(family, f"replaced-{family}", source))
                self.absent(text, ROUTINE_REPLACED, f"{family} {source}: attempts a later dispatch replaced")
                self.present(text, ["R3-LIVE"], f"{family} {source}: the running attempt")

    def test_parked_collapses(self):
        text = "\n".join(self.drain())
        self.absent(text, PARKED_ROUTINE, "a parked stage's routine notices")
        lines = self.stage_lines(text, "06-parked")
        self.assertEqual(len(lines), 1, f"{CARD}: parked stage summary lines: got {lines}")
        line = lines[0]
        for token in ("verifier_failed", "3 attempt", "last verdict FAIL"):
            self.assertIn(token, line, f"{CARD}: parked summary line lacks [{token}]: {line}")
        self.present(text, ["P-BLOCKED-LATEST"], "a parked stage's newest actionable notice")

    def test_superseded_collapses(self):
        text = "\n".join(self.drain())
        self.absent(text, SUPERSEDED, "a superseded stage's notices")
        lines = self.stage_lines(text, "07-old")
        self.assertEqual(len(lines), 1, f"{CARD}: superseded stage summary lines: got {lines}")
        self.assertIn("superseded", lines[0], f"{CARD}: superseded summary line: {lines[0]}")

    def test_live_kept(self):
        first = self.invoke("SessionStart", source="startup")
        self.present(first, MUST_DELIVER + ["BETA-WS"], "first catch-up delivery")
        self.assertNotRegex(first, r"\+\d+ more", f"{CARD}: catch-up still pages over several hooks")

    def test_live_agent_not_collapsed(self):
        (self.repo / "state/state.yaml").write_text(LIVE_STATE)
        self.attempt("10-fixing", "F", "FAIL", blocked=True)
        self.notice("10-fixing", "fixer_started", "F-FIX", "started", agent="F-f")
        self.notice("10-fixing", "fixer_finished", "F-FIX-DONE", "fixed", agent="F-f")
        self.attempt("11-orphan", "O", "FAIL", blocked=False)
        self.notice("11-orphan", "verifier_started", "O-VS-LIVE", "started", agent="O-v2")
        text = "\n".join(self.drain())
        self.present(text, ["F-VF", "F-BL", "F-FIX-DONE"], "a blocked stage with its fix loop open")
        self.present(text, ["O-VF", "O-VS-LIVE"], "a blocked stage whose agent has not finished")
        self.assertEqual(self.stage_lines(text, "10-fixing") + self.stage_lines(text, "11-orphan"), [],
                         f"{CARD}: a stage with a live agent was summarised")
        self.absent(text, ROUTINE_REPLACED + PARKED_ROUTINE + SUPERSEDED, "collapsed history beside live stages")

    def test_store_untouched_and_quiet(self):
        def snapshot():
            return {p.name: p.read_bytes() for p in sorted(self.events.iterdir())}
        before = snapshot()
        self.assertEqual(len(before), 37, f"{CARD}: fixture size")
        self.drain()
        self.assertEqual(snapshot(), before, f"{CARD}: catch-up changed the lifecycle event store")
        self.assertEqual(len(self.drain(session="second")), 1, f"{CARD}: a second chat was paged")
        self.assertEqual(self.invoke(session="second"), "", f"{CARD}: delivery not quiet after catch-up")

    def test_open_chat_upgrade(self):
        cache = self.home / "hook-delivery"
        cache.mkdir()
        key = hashlib.sha256(json.dumps(["claude", "open", str(self.root)]).encode()).hexdigest()
        seen = {}
        for path in self.events.iterdir():
            if json.loads(path.read_text())["summary"] in ("P1-WS", "P2-WS"):
                seen[str(path)] = hashlib.sha256(path.read_bytes()).hexdigest()
        self.assertEqual(len(seen), 2, f"{CARD}: upgrade fixture")
        (cache / (key + ".json")).write_text(json.dumps(dict(checked_at=0, seen=seen, history_version=1)))
        pages = [self.invoke("UserPromptSubmit", session="open")]
        while pages[-1] and len(pages) < 12:
            pages.append(self.invoke("UserPromptSubmit", session="open"))
        text = "\n".join(pages)
        self.absent(text, ROUTINE_REPLACED, "an already-open chat at its first prompt after the upgrade")
        self.present(text, ["R3-LIVE", "P-BLOCKED-LATEST"], "an already-open chat after the upgrade")
        lines = self.stage_lines(text, "06-parked")
        self.assertEqual(len(lines), 1, f"{CARD}: parked summary after the upgrade: got {lines}")
        self.assertIn("3 attempt", lines[0], f"{CARD}: attempts count every retained start, seen or not: {lines[0]}")

    def test_replacement_beats_parked_exception(self):
        (self.repo / "state/state.yaml").write_text(STATE + "  - id: 12-stalled\n    status: stalled\n    run_id: r1\n")
        self.attempt("12-stalled", "T1", "FAIL", blocked=True)
        self.notice("12-stalled", "worker_started", "T2-WS", "started", agent="T2-w")
        self.notice("12-stalled", "worker_finished", "T2-WF", "pass", agent="T2-w")
        text = "\n".join(self.drain())
        self.absent(text, ["T1-WS", "T1-WF", "T1-VS", "T1-VF", "T1-BL", "T2-WS", "T2-WF"],
                    "a parked stage whose newest actionable notice a later dispatch replaced")
        lines = self.stage_lines(text, "12-stalled")
        self.assertEqual(len(lines), 1, f"{CARD}: stalled stage summary lines: got {lines}")
        for token in ("stalled", "2 attempt", "last verdict FAIL"):
            self.assertIn(token, lines[0], f"{CARD}: stalled summary line lacks [{token}]: {lines[0]}")

    def test_state_unreadable(self):
        for content in (None, "stages: [unclosed\n"):
            path = self.repo / "state/state.yaml"
            if content is None:
                path.unlink(missing_ok=True)
            else:
                path.write_text(content)
            session = f"unreadable-{content is None}"
            text = "\n".join(self.drain(session=session))
            self.absent(text, ROUTINE_REPLACED, "replaced attempts with no readable state")
            self.present(text, ["PENDING-ESCALATION", "R3-LIVE", "P3-VF", "S-BL"],
                         "notices of stages whose state cannot be read")
            self.assertEqual(self.stage_lines(text, "06-parked") + self.stage_lines(text, "07-old"), [],
                             f"{CARD}: a stage was summarised without a readable status")

    def test_docs(self):
        text = (ROOT / "docs/tick-loop.md").read_text()
        start = text.index("On first delivery, startup, compaction or clear")
        end = text.index("Pending escalations take priority", start)
        paragraph = " ".join(text[start:end].split())
        for phrase in ("later dispatch", "superseded", "one line"):
            self.assertIn(phrase, paragraph, f"{CARD}: tick-loop catch-up text lacks [{phrase}]")


unittest.main(argv=[sys.argv[0], *sys.argv[1:]], verbosity=1)
PY
# AUTOMETTA-CONTRACT-END
echo "PASS catch-up-collapse-contract-smoke"
