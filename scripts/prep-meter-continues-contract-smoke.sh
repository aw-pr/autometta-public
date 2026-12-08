#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/245-prep-meter-continues.md
python3 -B - "$root" "${1:-}" <<'PY'
import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(sys.argv[1])
CARD = "10-meter"
EARLY = "2020-01-01T00:00:00"
WRAPPER = """
import runpy, sys
root, family = sys.argv[1:]
sys.path.insert(0, root + '/scripts/lib')
import session_context
session_context.headless_ancestor = lambda: False
sys.argv = [root + '/scripts/hooks/escalation-context.py', family]
runpy.run_path(sys.argv[0], run_name='__main__')
"""
THRESHOLD = re.compile(r"\b(\d+)%")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def now():
    return datetime.now(timezone.utc).isoformat()


class Fixture:
    def __init__(self, path):
        self.repo = path / "repo"
        self.repo.mkdir()
        home = path / "home"
        home.mkdir()
        self.home = home
        self.env = dict(PATH=os.environ["PATH"], HOME=str(home), AUTOMETTA_HOME=str(home),
                        PHAT_CONTROLLER_HOME=str(home), AUTOMETTA_ROOT=str(ROOT),
                        PROPOSALS_LEDGER_PATH=str(home / "empty.jsonl"), PYTHONDONTWRITEBYTECODE="1",
                        CODEX_SANDBOX_NETWORK_DISABLED="1", GIT_CONFIG_NOSYSTEM="1")
        (home / "empty.jsonl").touch()
        self.call(["git", "init", "-q"])
        (self.repo / "stage-cards").mkdir()
        (self.repo / "state").mkdir()
        (self.repo / "state/state.yaml").write_text('{"current_stage":null,"stages":[]}\n')
        self.card = self.repo / f"stage-cards/{CARD}.md"
        self.card.write_text("# Stage card 10: meter\n\n## Metadata\n\n"
                             "- **Worker:** GPT Fixture <gpt-fixture@local>\n"
                             "- **Verifier:** Claude Fixture <claude-fixture@local>\n"
                             "- **Dispatch:** serial\n")
        self.transcript = path / "session.jsonl"
        self.transcript.touch()
        self.since = None

    def call(self, argv, *, payload=None, cwd=None):
        result = subprocess.run(argv, cwd=cwd or self.repo, env=self.env, input=payload,
                                text=True, capture_output=True, timeout=15)
        require(result.returncode == 0, f"{Path(str(argv[0])).name} {argv[1]}: " +
                (result.stderr or result.stdout or f"exit {result.returncode}").splitlines()[0])
        if payload is not None:
            require(not result.stderr, "hook wrote stderr: " + result.stderr)
        return result.stdout

    def start(self):
        self.call([ROOT / "bin/autometta", "prep-start", self.card, "--checkpoint", "100"])
        meters = list((self.home / "prep-meter").glob("*.json"))
        require(len(meters) == 1, "prep-start recorded no meter")
        self.since = json.loads(meters[0].read_text())["since"]
        require(self.since, "meter has no start instant")

    def stop(self):
        self.call([ROOT / "bin/autometta", "prep-stop"])

    def hook(self, family="claude", session="session"):
        payload = dict(hook_event_name="UserPromptSubmit", session_id=session,
                       cwd=str(self.repo), transcript_path=str(self.transcript))
        raw = self.call([sys.executable, "-B", "-c", WRAPPER, ROOT, family],
                        payload=json.dumps(payload))
        if not raw.strip():
            return []
        context = json.loads(raw)["hookSpecificOutput"]["additionalContext"]
        return [line for line in context.splitlines() if line.strip()]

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


def threshold_lines(lines):
    return [line for line in lines if THRESHOLD.search(line) and CARD in line]


def notice(lines, percent, tokens):
    hits = [line for line in lines if f"{percent}%" in line]
    values = THRESHOLD.sub("", hits[0]) if hits else ""
    require(len(hits) == 1 and CARD in hits[0] and re.search(rf"\b{tokens}\b", values)
            and re.search(r"\b100\b", values),
            f"expected one {percent}% notice for {CARD}, {tokens}/100; got {lines!r}")


def only_thresholds(lines, percents, why):
    require(len(lines) == len(percents), f"{why}: expected only {percents} notices, got {lines!r}")
    for percent in percents:
        require(any(f"{percent}%" in line for line in lines), f"{why}: missing {percent}% in {lines!r}")


def late_line(f, lines, why):
    extra = [line for line in lines if line not in threshold_lines(lines)]
    require(len(extra) == 1, f"{why}: expected one late-start line, got {lines!r}")
    line = extra[0]
    require(CARD in line, f"{why}: late-start line does not name the card: {line!r}")
    require(EARLY in line, f"{why}: late-start line does not name the chat's first record {EARLY}: {line!r}")
    require(f.since[:19] in line,
            f"{why}: late-start line does not name the prep-start instant {f.since[:19]}: {line!r}")


def multiples(f):
    f.start()
    f.claude("a", 103)
    first = f.hook()
    only_thresholds(first, (50, 100), "in-time start crossing 50 and 100")
    notice(first, 100, 103)
    f.claude("b", 50)
    require(not f.hook(), "notice below 200% after 100%")
    f.claude("c", 50)
    second = f.hook()
    only_thresholds(second, (200,), "crossing 200%")
    notice(second, 200, 203)
    require(not f.hook(), "200% notice repeated")
    f.claude("d", 200)
    third = f.hook()
    only_thresholds(third, (300, 400), "jump across 300% and 400%")
    notice(third, 300, 403)
    notice(third, 400, 403)
    require(not f.hook(), "300%/400% notices repeated")
    f.stop()
    f.claude("e", 500)
    require(not f.hook(), "notice after prep-stop past 400%")


def late_claude(f):
    f.claude("before", 999, at=EARLY + "Z")
    f.claude("before-2", 5, at="2020-01-01T00:05:00Z")
    f.start()
    f.claude("a", 50)
    first = f.hook()
    notice(first, 50, 50)
    late_line(f, first, "claude late start")
    require(len(first) == 2, f"claude late start: expected 50% plus one late line, got {first!r}")
    f.claude("b", 50)
    second = f.hook()
    only_thresholds(second, (100,), "late-start line repeated in the same chat")


def late_codex(f):
    f.append(dict(type="session_meta", timestamp=EARLY + "Z", payload=dict(id="session")))
    f.append(dict(type="turn_context", timestamp=EARLY + "Z", payload=dict(model="gpt-6.2-sol")))
    f.codex(900, EARLY + "Z")
    f.start()
    f.codex(960)
    first = f.hook("codex")
    notice(first, 50, 60)
    late_line(f, first, "codex late start")
    require(len(first) == 2, f"codex late start: expected 50% plus one late line, got {first!r}")


def in_time(f):
    f.start()
    f.claude("a", 50)
    only_thresholds(f.hook(), (50,), "in-time start has no late-start line")


cases = dict(multiples=multiples, **{"late-claude": late_claude, "late-codex": late_codex,
                                     "in-time": in_time})
selected = sys.argv[2]
if selected and selected not in cases:
    sys.exit("unknown case: " + selected)
for name, run_case in cases.items():
    if selected and selected != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as tmp:
            run_case(Fixture(Path(tmp)))
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: 245-prep-meter-continues: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 245-prep-meter-continues\n'
