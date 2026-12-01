#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/223-prep-meter.md
python3 -B - "$root" "${1:-}" <<'PY'
import json
import os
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
        self.env = dict(PATH=os.environ["PATH"], HOME=str(home), AUTOMETTA_HOME=str(home),
                        PHAT_CONTROLLER_HOME=str(home), AUTOMETTA_ROOT=str(ROOT),
                        PROPOSALS_LEDGER_PATH=str(home / "empty.jsonl"), PYTHONDONTWRITEBYTECODE="1",
                        CODEX_SANDBOX_NETWORK_DISABLED="1", GIT_CONFIG_NOSYSTEM="1")
        (home / "empty.jsonl").touch()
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

    def start(self, *args):
        self.call([ROOT / "bin/autometta", "prep-start", self.card, "--checkpoint", "100", *args])

    def hook(self, family="claude", *, path=True, cwd=None, **fields):
        payload = dict(hook_event_name="UserPromptSubmit", session_id="session",
                       cwd=str(cwd or self.repo), transcript_path=str(self.transcript) if path else None)
        raw = self.call([sys.executable, "-B", "-c", WRAPPER, ROOT, family],
                        payload=json.dumps(dict(payload, **fields)), cwd=cwd)
        return json.loads(raw)["hookSpecificOutput"]["additionalContext"] if raw.strip() else ""

    def append(self, record, file=None):
        with (file or self.transcript).open("a") as stream:
            print(json.dumps(record), file=stream)

    def claude(self, key, tokens, file=None, at=None):
        self.append(dict(timestamp=at or now(), type="assistant", requestId=key,
                         message=dict(model="claude-sonnet-5-5",
                                      usage=dict(input_tokens=0, output_tokens=0,
                                                 cache_read_input_tokens=tokens))), file)

    def codex(self, tokens, at=None):
        self.append(dict(type="event_msg", timestamp=at or now(),
                         payload=dict(type="token_count", info=dict(total_token_usage=dict(
                             input_tokens=tokens, cached_input_tokens=tokens, output_tokens=0)))))

def notice(context, percent, tokens):
    import re
    lines = [line for line in context.splitlines() if f"{percent}%" in line]
    values = re.sub(r"\d+%", "", lines[0]) if lines else ""
    require(len(lines) == 1 and "10-meter" in lines[0] and
            re.search(rf"\b{tokens}\b", values) and re.search(r"\b100\b", values),
            f"expected one {percent}% notice for 10-meter, {tokens}/100; got {context!r}")

def thresholds(f):
    f.claude("old", 999, at="2020-01-01T00:00:00Z")
    f.start()
    f.claude("a", 49)
    require(not f.hook(), "early threshold")
    f.claude("b", 1)
    first = f.hook()
    notice(first, 50, 50)
    require("100%" not in first and not f.hook(), "early or repeated notice")
    f.claude("c", 53)
    last = f.hook()
    notice(last, 100, 103)
    require("50%" not in last and not f.hook(), "repeated threshold")

def codex_delta(f):
    old = "2020-01-01T00:00:00Z"
    f.append(dict(type="session_meta", timestamp=old, payload=dict(id="session")))
    f.append(dict(type="turn_context", timestamp=old, payload=dict(model="gpt-6.2-sol")))
    f.codex(900, old)
    f.start()
    f.codex(1006)
    require(not f.hook("codex", path=False), "null path claimed a threshold")
    output = f.hook("codex")
    notice(output, 50, 106)
    notice(output, 100, 106)
    require(not f.hook("codex"), "jump repeated")

def children(f):
    child = f.transcript.parent / "session/subagents/agent-a.jsonl"
    child.parent.mkdir(parents=True)
    cold = f.transcript.parent / "cold.jsonl"
    cold.touch()
    f.start("--source", "cold-read", "claude", cold)
    f.claude("parent", 20)
    f.claude("parent", 20, child)
    f.claude("child", 19, child)
    f.claude("cold", 12, cold)
    f.claude("unrelated", 999, f.transcript.parent / "unrelated.jsonl")
    notice(f.hook(), 50, 51)

def stopping(f):
    f.start()
    f.call([ROOT / "bin/autometta", "prep-stop"])
    f.claude("stopped", 75)
    require(not f.hook(), "notice after prep-stop")
    f.transcript.write_text("")
    f.start()
    other = f.card.with_name("11-other.md")
    other.write_bytes(f.card.read_bytes())
    f.call([ROOT / "scripts/add-stage.sh", f.repo, other])
    f.claude("active", 51)
    notice(f.hook(), 50, 51)
    f.call([ROOT / "scripts/add-stage.sh", f.repo, f.card])
    require("10-meter" in (f.repo / "state/state.yaml").read_text(), "fixture admission missing")
    f.claude("queued", 75)
    require(not f.hook(), "notice after admission of metered card")

def isolation(f):
    f.start()
    f.claude("a", 58)
    other = f.repo.parent / "other"
    other.mkdir()
    require(not f.hook(cwd=other), "meter leaked to another repository")
    require(not f.hook(agent_id="child"), "meter delivered to subagent")
    require(not f.hook(source="fork"), "meter delivered to fork")
    pending = Path(f.env["AUTOMETTA_HOME"]) / "escalations/pending"
    pending.mkdir(parents=True, exist_ok=True)
    (pending / "event.md").write_text(f'---\nrepo: "{f.repo}"\nstage: "12-other"\n'
                                      'kind: "failed"\n---\n\nexisting notice\n')
    unavailable = f.hook(transcript_path=str(f.repo / "missing-transcript"))
    require("existing notice" in unavailable and "50%" not in unavailable, "unavailable receipt displaced the escalation or consumed a threshold")
    second = pending / "second.md"
    second.write_text((pending / "event.md").read_text().replace("12-other", "13-next").replace("existing notice", "next notice"))
    output = f.hook()
    notice(output, 50, 58)
    require("next notice" in output, "healthy meter displaced an escalation")


def inactive(f):
    f.claude("a", 250)
    require(not f.hook(), "unsolicited meter")

cases = dict(thresholds=thresholds, **{"codex-delta": codex_delta}, children=children,
             stopping=stopping, isolation=isolation, inactive=inactive)
selected = sys.argv[2]
if selected and selected not in cases:
    sys.exit("unknown case: " + selected)
for name, run_case in cases.items():
    if selected and selected != name:
        continue
    try:
        with tempfile.TemporaryDirectory() as tmp:
            run_case(Fixture(Path(tmp)))
    except (AssertionError, OSError, ValueError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: 223-prep-meter: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 223-prep-meter\n'
