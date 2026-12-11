#!/usr/bin/env bash
# Usage: card-digest-at-queue-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/249-card-digest-at-queue.md
python3 -IB - "$root" "${1:-}" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
only = sys.argv[2]
STAGE = "10-fixture"
FLAG = "card changed since queue"
KIND = "card_changed_since_queue"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Subscriber:
    def __init__(self, work, frozen=True):
        self.repo = work / "repo"
        self.home = work / "home"
        (self.repo / "stage-cards").mkdir(parents=True)
        (self.repo / "state").mkdir()
        (self.repo / "scripts").mkdir()
        self.home.mkdir()
        (self.repo / "AGENTS.md").write_text("# Agents\n")
        (self.repo / ".gitignore").write_text("state/\n")
        (self.repo / "state/state.yaml").write_text("current_stage: null\nstages: []\n")
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.home), AUTOMETTA_HOME=str(self.home),
                        PHAT_CONTROLLER_HOME=str(self.home), AUTOMETTA_CLAUDE_LIVE_READ="0",
                        AUTOMETTA_CODEX_LIVE_READ="0", PROPOSALS_LEDGER_PATH=str(self.home / "empty.jsonl"),
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, TMPDIR=str(work))
        (self.home / "empty.jsonl").touch()
        self.card = self.repo / f"stage-cards/{STAGE}.md"
        self.frozen = frozen
        self.write_card(case="exit 1")
        self.git("init", "-q", "-b", "dev")
        self.commit("base")

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=fixture", "-c", "user.email=fixture@local",
                        "-c", "core.hooksPath=/dev/null", *args],
                       cwd=self.repo, env=self.env, check=True, capture_output=True)

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-qm", message)

    def write_card(self, case, extra=""):
        test = "None"
        digest = "None"
        if self.frozen:
            smoke = self.repo / "scripts/fixture-smoke.sh"
            begin = "# AUTOMETTA-CONTRACT-" + "BEGIN card=stage-cards/" + STAGE + ".md"
            end = "# AUTOMETTA-CONTRACT-" + "END"
            smoke.write_text(f"#!/bin/sh\n{begin}\n{case}\n{end}\n")
            digest = subprocess.check_output([str(root / "scripts/check-contract-test-gate.sh"), "print",
                                              str(smoke)], text=True).strip()
            test = "`scripts/fixture-smoke.sh`"
            digest = f"`{digest}`"
        self.card.write_text(
            "# Stage card 10: fixture\n\n## Metadata\n\n"
            "- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
            "- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n"
            "- **Dispatch:** serial\n\n## Objective\n\nFixture.\n\n"
            f"## Contract test\n\n- **Test file:** {test}\n- **Assertions digest:** {digest}\n{extra}")

    def run(self, argv):
        return subprocess.run([str(a) for a in argv], cwd=self.repo, env=self.env,
                              capture_output=True, text=True, timeout=120)

    def queue(self):
        result = self.run([root / "scripts/add-stage.sh", self.repo, self.card])
        require(result.returncode == 0, f"add-stage refused the fixture: {result.stderr or result.stdout}")

    def record(self):
        out = subprocess.check_output(["yq", "-o=json", ".stages[0]", str(self.repo / "state/state.yaml")],
                                      text=True)
        return json.loads(out)

    def spawn(self):
        result = self.run([root / "scripts/spawn-worker.sh", self.card, self.repo, self.repo])
        output = result.stdout + result.stderr
        require("not started" in output,
                f"spawn-worker did not reach quota admission (reachability): exit {result.returncode}: {output[-300:]}")
        return result.returncode, output

    def events(self):
        directory = self.home / "lifecycle-events"
        found = []
        for path in sorted(directory.glob("*.json")) if directory.is_dir() else []:
            record = json.loads(path.read_text())
            if record.get("kind") == KIND:
                found.append(record)
        return found

    def sha(self):
        return hashlib.sha256(self.card.read_bytes()).hexdigest()

    def declared(self):
        match = re.search(r"Assertions digest:\*\* `?(sha256:[0-9a-f]{64})", self.card.read_text())
        return match.group(1) if match else None


def case_queue_records(work):
    s = Subscriber(work)
    s.queue()
    record = s.record()
    require(record.get("queued_card_sha256") == s.sha(),
            f"queued_card_sha256 {record.get('queued_card_sha256')!r} != sha256 of the card {s.sha()}")
    require(s.declared() and record.get("queued_assertions_digest") == s.declared(),
            f"queued_assertions_digest {record.get('queued_assertions_digest')!r} != {s.declared()!r}")


def case_queue_records_no_test(work):
    s = Subscriber(work, frozen=False)
    s.queue()
    record = s.record()
    require(record.get("queued_card_sha256") == s.sha(), "card sha not recorded for a card with no frozen test")
    require("queued_assertions_digest" in record and record["queued_assertions_digest"] is None,
            f"a card with Test file None must record queued_assertions_digest null: {record}")


def case_unchanged_quiet(work):
    s = Subscriber(work)
    s.queue()
    code, out = s.spawn()
    require(FLAG not in out, f"unchanged card flagged: {out[-300:]}")
    require(not s.events(), "unchanged card raised a notice")


def case_changed_flags(work):
    s = Subscriber(work)
    s.queue()
    old_sha = s.sha()
    baseline_code, _ = s.spawn()
    s.write_card(case="exit 1", extra="\n## Re-brief\n\nA peer session edited this card after queueing.\n")
    s.commit("revise card")
    code, out = s.spawn()
    lines = [line for line in out.splitlines() if FLAG in line]
    require(len(lines) == 1, f"expected one '{FLAG}' line, got: {out[-400:]}")
    require(STAGE in lines[0] and old_sha[:12] in lines[0] and s.sha()[:12] in lines[0],
            f"flag line does not name the stage and the old and new card digests: {lines[0]}")
    require(code == baseline_code, f"the flag changed the dispatch outcome: exit {code}, unchanged exit {baseline_code}")
    record = s.record()
    require(record["status"] == "pending", f"the flag held or moved the stage: {record['status']}")
    require(record.get("queued_card_sha256") == old_sha, "the queue-time digest was overwritten at dispatch")
    events = s.events()
    require(len(events) == 1 and events[0].get("stage") == STAGE,
            f"expected one {KIND} notice for {STAGE}, got {events}")
    s.spawn()
    require(len(s.events()) == 1, "the same revision raised a second notice")
    s.write_card(case="exit 1", extra="\n## Re-brief\n\nA second edit.\n")
    s.commit("second revision")
    s.spawn()
    require(len(s.events()) == 2, "a further revision did not raise its own notice")


def case_assertions_changed(work):
    s = Subscriber(work)
    s.queue()
    old = s.declared()
    s.write_card(case="exit 2")
    s.commit("re-freeze")
    new = s.declared()
    require(old != new, "fixture did not change the assertions digest")
    _, out = s.spawn()
    lines = [line for line in out.splitlines() if FLAG in line]
    require(len(lines) == 1, f"expected one '{FLAG}' line, got: {out[-400:]}")
    strip = lambda d: d.split(":", 1)[1][:12]
    require(strip(old) in lines[0] and strip(new) in lines[0],
            f"flag line does not name the old and new assertions digests: {lines[0]}")


def case_legacy_record(work):
    s = Subscriber(work)
    s.queue()
    subprocess.run(["yq", "-i", "del(.stages[0].queued_card_sha256) | del(.stages[0].queued_assertions_digest)",
                    str(s.repo / "state/state.yaml")], check=True)
    s.write_card(case="exit 1", extra="\n## Re-brief\n\nEdited.\n")
    s.commit("revise legacy")
    _, out = s.spawn()
    require(FLAG not in out and not s.events(), "a stage queued before this change was flagged")


def case_schema(work):
    schema = json.loads((root / "schemas/state.yaml.json").read_text())
    text = json.dumps(schema)
    require('"queued_card_sha256"' in text and '"queued_assertions_digest"' in text,
            "schemas/state.yaml.json does not admit the two queue-time digest fields")


cases = dict(queue_records=case_queue_records, queue_records_no_test=case_queue_records_no_test,
             unchanged_quiet=case_unchanged_quiet, changed_flags=case_changed_flags,
             assertions_changed=case_assertions_changed, legacy_record=case_legacy_record, schema=case_schema)
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as temp:
            run_case(Path(temp).resolve())
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: 249-card-digest-at-queue: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 249-card-digest-at-queue\n'
