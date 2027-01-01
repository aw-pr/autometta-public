#!/usr/bin/env bash
# Frozen contract test for stage card 438: a busy host and the time of day no
# longer decide three smokes. Offline. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/438-smokes-ignore-load-and-the-clock.md
python3 -I - "$root" "$@" <<'PY'
import hashlib, os, re, shutil, subprocess, sys, tempfile, time
from datetime import datetime, timedelta, timezone
from pathlib import Path

root = Path(sys.argv[1])
case = ""
LIMIT = "limit-refusal-keeps-work-smoke.sh"
ISOLATION = "mcp-isolation-smoke.sh"
CHROME = "claude-chrome-smoke.sh"
OWNER = "168-a-limit-refusal-keeps-the-work.md"
BEFORE = "cc319b2d9266f7ee641145c543fb126b33b8e1d1eab178ae729899af5d5e66eb"
AFTER = "3e6b5ed16b2490878313f7d91cdcaa45c16be706b3e7038eb042d8483a783dda"
OWNER_BEFORE = "298b5c9f02f7f44efc8c9aa2d303151c28b7b05741ed1dd5bc254dcd71e04713"

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 438-smokes-ignore-load-and-the-clock: {case}: {reason}")

class Tree:
    """A copy of the checkout with its own home and a current low-use quota snapshot."""
    def __enter__(self):
        self.tmp = tempfile.TemporaryDirectory()
        top = Path(self.tmp.name).resolve()
        self.path = top / "tree"
        self.path.mkdir()
        for name in ("scripts", "templates", "schemas", "docs"):
            shutil.copytree(root / name, self.path / name, symlinks=True)
        shutil.copy(root / "op-refs.sh", self.path)
        home, quota = top / "home", top / "quota"
        home.mkdir()
        quota.mkdir()
        now = datetime.now(timezone.utc)
        for family, keys in (("claude", ("five_hour", "seven_day")), ("codex", ("primary", "secondary"))):
            windows = ", ".join(
                f'{{"key": "{key}", "label": "{label}", "utilization": 1, "resets_at": "{now + timedelta(days=1):%Y-%m-%dT%H:%M:%SZ}"}}'
                for key, label in zip(keys, ("5-hour", "Weekly")))
            (quota / f"{family}.json").write_text(f'{{"source": "fixture", "fetched_at": "{now:%Y-%m-%dT%H:%M:%SZ}", "windows": [{windows}]}}')
        self.env = {"PATH": os.environ["PATH"], "HOME": str(home), "TMPDIR": str(top), "AUTOMETTA_HOME": str(home),
                    "PHAT_CONTROLLER_HOME": str(home), "AI_QUOTA_DIR": str(quota),
                    "AUTOMETTA_CODEX_LIVE_READ": "0", "AUTOMETTA_CLAUDE_LIVE_READ": "0"}
        self.top = top
        return self

    def __exit__(self, *_):
        self.tmp.cleanup()

    def edit(self, name, old, new):
        path = self.path / name
        text = path.read_text()
        require(text.count(old) == 1, f"{name} holds {text.count(old)} of: {old}")
        path.write_text(text.replace(old, new))

    def run(self, smoke, **env):
        done = subprocess.run(["bash", str(self.path / "scripts" / smoke)], cwd=self.path, env={**self.env, **env},
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=600)
        said = [line.strip() for line in (done.stdout + done.stderr).splitlines() if "FAIL" in line]
        return done.returncode, (said or ["no FAIL line"])[0]

    def passes(self, smoke, when, **env):
        code, said = self.run(smoke, **env)
        require(code == 0, f"{smoke} exits {code} {when}: {said}")

def at(hour, minute):
    """A POSIX zone in which it is now this time of day."""
    now = time.gmtime()
    ahead = (hour * 60 + minute - now.tm_hour * 60 - now.tm_min) % 1440
    return f"LCL-{ahead // 60}:{ahead % 60:02d}"

def pipe():
    """A captured prompt larger than any pipe: a reader that stops at its match always cuts off the writer."""
    with Tree() as tree:
        for name in ("worker-prompt.md", "verifier-prompt.md"):
            with (tree.path / "templates" / name).open("a") as prompt:
                prompt.write("\nThis line only makes the prompt long.\n" * 8000)
        for smoke in (ISOLATION, CHROME):
            tree.passes(smoke, "with a prompt larger than a pipe")

def slow():
    """The stub waits a tenth of a second before each argument, so a reader can arrive half way."""
    with Tree() as tree:
        for smoke in (ISOLATION, CHROME):
            tree.edit(f"scripts/{smoke}", """for a in "$@"; do printf '%s\\n' "$a\"""", """for a in "$@"; do sleep 0.1; printf '%s\\n' "$a\"""")
            tree.passes(smoke, "with a slow capture")

def clock():
    """Just after the old fixed reset, and late enough that the new one falls on the next day."""
    with Tree() as tree:
        for hour, minute in ((15, 50), (23, 30)):
            tree.passes(LIMIT, f"at {hour}:{minute} local time", TZ=at(hour, minute))

def bites():
    """Each smoke still fails when the behaviour it covers is gone."""
    with Tree() as tree:
        for smoke, name, old, new, want in (
            (ISOLATION, "scripts/models.sh", "(--strict-mcp-config --mcp-config", "(--mcp-config", "worker dispatch carries --strict-mcp-config"),
            (CHROME, "scripts/models.sh", '[[ "$chrome" == "true" ]] && AUTOMETTA_CLAUDE_MCP_ARGV+=(--chrome)', "AUTOMETTA_CLAUDE_MCP_ARGV+=(--chrome)", ""),
            (LIMIT, "scripts/tick.sh", '  budget_pause_until "$repo_root" "$reset_epoch" "$hit" true "$window"\n', "", "did not pause dispatch"),
        ):
            tree.edit(name, old, new)
            code, said = tree.run(smoke)
            require(code != 0 and "FAIL" in said and want in said, f"{smoke} exits {code} without the behaviour it covers: {said}")
            shutil.copy(root / name, tree.path / name)

def amended():
    """Card 168's block is the one card 438 records, and card 168 says so and keeps its history."""
    done = subprocess.run([root / "scripts/check-contract-test-gate.sh", "print", root / "scripts" / LIMIT], capture_output=True, text=True)
    require(done.returncode == 0, f"cannot digest {LIMIT}")
    printed = done.stdout.strip().removeprefix("sha256:")
    require(printed != BEFORE, f"{LIMIT} is not amended")
    text = (root / "stage-cards" / OWNER).read_text()
    line = "- **Assertions digest:** sha256:"
    require(text.count(line + printed + "\n") == 1, f"{OWNER} does not declare the digest {printed}")
    notes = list(re.finditer(r"\n## Amendment, \d{1,2} [A-Z][a-z]+ \d{4}\n(?:(?!\n#).)*", text, flags=re.S))
    require(notes and notes[-1].end() == len(text), f"{OWNER} does not end with a dated Amendment section")
    steps = [re.findall(r"Digest before `sha256:(\w+)`\. Digest after `sha256:(\w+)`\.", entry[0]) for entry in notes]
    require(all(len(step) == 1 for step in steps), f"an Amendment on {OWNER} does not name one digest before and one after")
    steps = [step[0] for step in steps]
    require(steps[0] == (BEFORE, AFTER) and all(a[1] == b[0] for a, b in zip(steps, steps[1:])) and steps[-1][1] == printed,
            f"{LIMIT} is not amended as card 438 and the Amendments after it say: {printed}")
    note = notes[0]
    for want in ("ard 438", "P-20261223-5577", "approced all you list", LIMIT, "3:49 PM", "No assertion changes.",
                 "This supersedes the statement in the Oracle proof above that the refusal lines carry no reset clock.", BEFORE, AFTER):
        require(want in note[0], f"the Amendment on {OWNER} does not name {want}")
    earlier = text[:note.start()].replace(line + printed, line + BEFORE).rstrip("\n")
    require(hashlib.sha256(earlier.encode()).hexdigest() == OWNER_BEFORE, f"{OWNER} changed outside its digest line and new Amendment")

cases = [pipe, slow, clock, amended, bites]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    match[0]()
print(f"PASS: 438-smokes-ignore-load-and-the-clock ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
