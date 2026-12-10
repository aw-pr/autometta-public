#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/255-prep-meter-passive.md
python3 -B - "$root" "${1:-}" <<'PY'
import json
import os
import re
from contextlib import ExitStack
from datetime import datetime, timezone
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(sys.argv[1])
WRAPPER = """
import runpy, sys
root, family = sys.argv[1:]
sys.path.insert(0, root + '/scripts/lib')
import session_context
session_context.headless_ancestor = lambda: False
sys.argv = [root + '/scripts/hooks/escalation-context.py', family]
runpy.run_path(sys.argv[0], run_name='__main__')
"""
OLD = "2020-01-01T00:00:00Z"

def require(condition, message):
    if not condition:
        raise AssertionError(message)

def now():
    return datetime.now(timezone.utc).isoformat()

class Fixture:
    def __init__(self, path):
        self.repo = path / "repo"
        self.repo.mkdir()
        self.home = path / "home"
        self.home.mkdir()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.home), AUTOMETTA_HOME=str(self.home),
                        PHAT_CONTROLLER_HOME=str(self.home), AUTOMETTA_ROOT=str(ROOT),
                        PROPOSALS_LEDGER_PATH=str(self.home / "empty.jsonl"), PYTHONDONTWRITEBYTECODE="1",
                        CODEX_SANDBOX_NETWORK_DISABLED="1", GIT_CONFIG_NOSYSTEM="1")
        (self.home / "empty.jsonl").touch()
        self.call(["git", "init", "-q"])
        (self.repo / "stage-cards").mkdir()
        (self.repo / "state").mkdir()
        (self.repo / "state/state.yaml").write_text('{"current_stage":null,"stages":[]}\n')
        self.card = self.repo / "stage-cards/10-meter.md"
        self.card.write_text("# Stage card 10: meter\n\n## Metadata\n\n"
                             "- **Worker:** GPT Fixture <gpt-fixture@local>\n"
                             "- **Verifier:** Claude Fixture <claude-fixture@local>\n"
                             "- **Dispatch:** serial\n")
        self.transcript = path / "session.jsonl"
        self.transcript.touch()

    def call(self, argv, *, payload=None, cwd=None):
        result = subprocess.run(argv, cwd=cwd or self.repo, env=self.env, input=payload,
                                text=True, capture_output=True, timeout=15)
        require(result.returncode == 0, f"{Path(str(argv[0])).name} {argv[1]}: " +
                (result.stderr or result.stdout or f"exit {result.returncode}").splitlines()[0])
        if payload is not None:
            require(not result.stderr, "hook wrote stderr: " + result.stderr)
        return result.stdout

    def start(self, *flags):
        self.call([ROOT / "bin/autometta", "prep-start", self.card, *flags])

    def meters(self):
        return sorted((self.home / "prep-meter").glob("*.json"))

    def hook(self, family="claude", **fields):
        payload = dict(hook_event_name="UserPromptSubmit", session_id="session",
                       cwd=str(self.repo), transcript_path=str(self.transcript))
        raw = self.call([sys.executable, "-B", "-c", WRAPPER, ROOT, family],
                        payload=json.dumps(dict(payload, **fields)))
        return json.loads(raw)["hookSpecificOutput"]["additionalContext"] if raw.strip() else ""

    def append(self, record):
        with self.transcript.open("a") as stream:
            print(json.dumps(record), file=stream)

    def claude(self, key, tokens, at=None):
        self.append(dict(timestamp=at or now(), type="assistant", requestId=key,
                         message=dict(model="claude-sonnet-5-5",
                                      usage=dict(input_tokens=0, output_tokens=0,
                                                 cache_read_input_tokens=tokens))))

    def codex(self, tokens, at=None):
        self.append(dict(type="event_msg", timestamp=at or now(),
                         payload=dict(type="token_count", info=dict(total_token_usage=dict(
                             input_tokens=tokens, cached_input_tokens=tokens, output_tokens=0)))))

    def codex_preamble(self):
        self.append(dict(type="session_meta", timestamp=OLD, payload=dict(id="session")))
        self.append(dict(type="turn_context", timestamp=OLD, payload=dict(model="gpt-6.2-sol")))
        self.codex(900, OLD)

def meter_line(context):
    return [line for line in context.splitlines() if "10-meter" in line or "Preparation" in line]

def active_meter(f):
    meters = f.meters()
    require(len(meters) == 1, f"expected one active meter, found {len(meters)}")
    return json.loads(meters[0].read_text())

def recorded(f):
    state = active_meter(f)
    require(isinstance(state.get("since"), str) and state["since"], "meter has no since")
    require(state.get("card") == "10-meter", f"meter card is {state.get('card')!r}")

def start_without_checkpoint(make):
    f = make()
    f.start()
    recorded(f)

def checkpoint_still_accepted(make):
    f = make()
    f.start("--checkpoint", "100")
    recorded(f)

def silent_through(f, family):
    active_meter(f)
    previous = 0
    for total in (50, 103, 403):
        if family == "codex":
            f.codex(900 + total)
        else:
            f.claude(f"request-{total}", total - previous)
        previous = total
        lines = meter_line(f.hook(family))
        require(not lines, f"{family} meter line at {total} tokens: {lines!r}")

def hook_silent(make):
    plain = make()
    plain.start("--checkpoint", "100")
    silent_through(plain, "claude")
    late = make()
    late.claude("old", 999, at=OLD)
    late.start("--checkpoint", "100")
    silent_through(late, "claude")
    codex = make()
    codex.codex_preamble()
    codex.start("--checkpoint", "100")
    silent_through(codex, "codex")

def escalation_still_delivered(make):
    f = make()
    f.start("--checkpoint", "100")
    f.claude("a", 58)
    pending = f.home / "escalations/pending"
    pending.mkdir(parents=True, exist_ok=True)
    event = pending / "event.md"
    event.write_text(f'---\nrepo: "{f.repo}"\nstage: "12-other"\n'
                     'kind: "failed"\n---\n\nexisting notice\n')
    first = f.hook()
    require("existing notice" in first, f"escalation not delivered: {first!r}")
    require(not meter_line(first), f"meter line beside escalation: {meter_line(first)!r}")
    event.with_name("second.md").write_text(event.read_text().replace("12-other", "13-next")
                                            .replace("existing notice", "next notice"))
    f.claude("b", 345)
    second = f.hook()
    require("next notice" in second, f"second escalation not delivered: {second!r}")
    require(not meter_line(second), f"meter line beside second escalation: {meter_line(second)!r}")

def stop_and_complete(make):
    f = make()
    f.start("--checkpoint", "100")
    active_meter(f)
    f.call([ROOT / "bin/autometta", "prep-stop"])
    require(not f.meters(), "meter file survived prep-stop")
    f.start("--checkpoint", "100")
    other = f.card.with_name("11-other.md")
    other.write_bytes(f.card.read_bytes())
    f.call([ROOT / "scripts/add-stage.sh", f.repo, other])
    require("11-other" in (f.repo / "state/state.yaml").read_text(), "fixture admission of other card missing")
    require(active_meter(f)["card"] == "10-meter", "inserting a different card removed the meter")
    f.call([ROOT / "scripts/add-stage.sh", f.repo, f.card])
    require("10-meter" in (f.repo / "state/state.yaml").read_text(), "fixture admission missing")
    require(not f.meters(), "meter file survived insertion of the metered card")

def flat(path):
    return " ".join((ROOT / path).read_text().split())

def prose(make):
    review_raw = (ROOT / "skills/autometta-card-review/SKILL.md").read_text()
    require(re.search(r"^### Snapshot preparation usage", review_raw, re.M), "card-review lost its snapshot heading")
    review = flat("skills/autometta-card-review/SKILL.md")
    require("prep-usage" in review, "card-review lost prep-usage")
    require("passive measurement" in review, "card-review does not call the meter passive measurement")
    gone = {
        "skills/autometta-card-review/SKILL.md": [
            "At the checkpoint stop adding preparation",
            "The operator decides how to proceed at the checkpoint",
            "each whole multiple of the checkpoint", "--checkpoint"],
        "skills/autometta-run-design/SKILL.md": ["Use the checkpoint and bounded-attempt rules"],
        "docs/cost-log.md": ["each whole multiple", "checkpoint notice"],
        "MANUAL.md": ["checkpoint notice", "prep-start CARD --checkpoint"],
        "README.md": ["against a checkpoint"],
    }
    for path, phrases in gone.items():
        text = flat(path)
        require(len(text) > 100, f"{path} is empty")
        for phrase in phrases:
            require(phrase not in text, f"{path} still contains {phrase!r}")
    result = subprocess.run([ROOT / "bin/autometta", "--help"], env=make().env, text=True,
                            capture_output=True, timeout=15)
    help_text = result.stdout + result.stderr
    require(result.returncode == 0 and "prep-start" in help_text and "prep-usage" in help_text,
            "help lost prep-start or prep-usage")
    require("50%" not in help_text, "help still names the 50% notice")

cases = dict(start_without_checkpoint=start_without_checkpoint,
             checkpoint_still_accepted=checkpoint_still_accepted, hook_silent=hook_silent,
             escalation_still_delivered=escalation_still_delivered,
             stop_and_complete=stop_and_complete, prose=prose)
selected = sys.argv[2]
if selected and selected not in cases:
    sys.exit("unknown case: " + selected)
for name, run_case in cases.items():
    if selected and selected != name:
        continue
    try:
        with ExitStack() as stack:
            def make(stack=stack):
                return Fixture(Path(stack.enter_context(tempfile.TemporaryDirectory())))
            run_case(make)
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: 255-prep-meter-passive: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 255-prep-meter-passive\n'
