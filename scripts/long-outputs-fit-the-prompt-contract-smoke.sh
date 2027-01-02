#!/usr/bin/env bash
# Frozen contract for stage card 516. The output a verifier reads from chat
# receipts is bounded, a cut is stated, and the usage note stands by its verb.
# Drives the real verb and verifier prompt on a disposable subscriber. Offline;
# no agent starts.
#
# Usage: long-outputs-fit-the-prompt-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/516-long-outputs-fit-the-prompt.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_WAKEUPS=0 AUTOMETTA_NOTIFY=0 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I -B - "$root" "$scratch" "$@" <<'PY'
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT, SCRATCH = Path(sys.argv[1]), Path(sys.argv[2])
STAGE = "90-timed"
BOUND = 32768
CUT = r"\b(?:cut|left out|omitted|shortened|truncated)\b"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def call(*argv, cwd=None, env=None, want=0):
    done = subprocess.run([str(a) for a in argv], cwd=cwd, env={**os.environ, **(env or {})},
                          capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)
    require(done.returncode == want, f"{argv[0]} {argv[1]} exited {done.returncode}: {(done.stderr or done.stdout)[-300:]}")
    return done.stdout


class Subscriber:
    """A stage whose worker has returned. Its card declares each command for criterion 1."""
    def __init__(self, name, *commands, check="true"):
        self.repo, self.work = SCRATCH / name, SCRATCH / f"{name}-run-{STAGE}"
        self.card = self.repo / "stage-cards" / f"{STAGE}.md"
        for folder in ("stage-cards", "templates", "state/verifiers", "state/envelopes", "state/logs"):
            (self.repo / folder).mkdir(parents=True)
        (self.repo / "templates/verifier-prompt.md").write_text((ROOT / "templates/verifier-prompt.md").read_text())
        (self.repo / ".gitignore").write_text("/state\n")
        fields = "".join(f"- **Chat evidence:** criterion 1: {c}\n" for c in commands)
        self.card.write_text(f"# Stage card {STAGE}: fixture\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
                             f"- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n{fields}\n## Checks\n\n- green: {check}\n\n"
                             "## Acceptance criteria\n\n1. It holds the limit.\n2. It opens.\n")
        self.git(self.repo, "init", "-qb", "dev")
        self.git(self.repo, "add", ".")
        self.git(self.repo, "commit", "-qm", "base")
        self.git(self.repo, "worktree", "add", "-q", "-b", f"autometta/{STAGE}", self.work, "dev")
        (self.work / "state").symlink_to(self.repo / "state")
        (self.repo / f"state/envelopes/{STAGE}.json").write_text(json.dumps(dict(stage_id=STAGE, status="pass", deliverables=[], notes="")))
        self.row = dict(id=STAGE, run_id="run-1", worker="W <w@local>", verifier="V <v@local>", status="in_progress", base_branch="dev",
                        dispatch_base_tip=self.git(self.repo, "rev-parse", "HEAD").strip(), started_at="2026-01-01T00:00:00Z")
        self.save()
        self.verb("run")

    def git(self, place, *args):
        return call("git", "-C", place, "-c", "user.name=Fixture", "-c", "user.email=fixture@local", *args)

    def save(self):
        (self.repo / "state/state.yaml").write_text(json.dumps(dict(version=1, current_stage=STAGE, stages=[self.row])))

    def verb(self, name, *args):
        return call(ROOT / "bin/autometta", "chat-evidence", name, self.repo, STAGE, *args)

    def supply(self):
        """A second receipt, for the Check that an earlier verifier's seat could not run."""
        self.row.update(status="verifier_failed", verifier_attempts=1, verifier_started_at="2026-01-01T00:01:00Z",
                        verifier_artefact=f"state/verifiers/{STAGE}.json")
        (self.repo / f"state/verifiers/{STAGE}.json").write_text(json.dumps(dict(stage_id=STAGE, overall="FAIL", criteria=[
            dict(id=2, name="opens", verdict="FAIL", evidence="no browser", failure_class="environment", defect_class="seat", breaks="2")])))
        self.save()
        self.verb("run", "--check", "1", "--criterion", "2")

    def log(self, receipt, command):
        return f"state/uat/{STAGE}/chat-evidence/{receipt}/{command}.log"

    def sections(self):
        """What the CLI routes and the SDK route put in the prompt about chat evidence, and the CLI prompt itself."""
        prompt = call("bash", ROOT / "scripts/spawn-verifier.sh", self.card, self.repo, self.work, env=dict(AUTOMETTA_DRY_RUN="1"))
        sdk = call("python3", ROOT / "scripts/verify-sdk.py", "--contract-context", self.card, cwd=self.work)
        return [text.split("\n## Chat evidence\n", 1)[1].split("\n## ", 1)[0] for text in (prompt, sdk)], prompt


def letters(count, letter):
    return f"head -c {count} /dev/zero | LC_ALL=C tr '\\0' {letter}"


def cuts(section):
    return [line for line in section.splitlines() if re.search(CUT, line, re.I) and "/chat-evidence/" in line]


def case_usage():
    """The repeat note follows run-checks, and both chat-evidence lines stay."""
    lines = [line.strip() for line in call(ROOT / "bin/autometta", "--help").splitlines()]
    at = [n for n, line in enumerate(lines) if line.startswith("autometta run-checks --out FILE")]
    require(len(at) == 1 and lines[at[0] + 1] == "Repeat the same call while it exits 3.", "the repeat note does not follow run-checks")
    require(lines.count("Repeat the same call while it exits 3.") == 1, "the repeat note is given twice")
    for verb in ("run", "check"):
        require(sum(line.startswith(f"autometta chat-evidence {verb} REPO STAGE") for line in lines) == 1, f"usage lacks chat-evidence {verb}")


def case_whole():
    """Outputs that fill the bound exactly are given as before, with no word of a cut."""
    for section in Subscriber("whole", letters(BOUND // 2, "a"), letters(BOUND // 2, "b")).sections()[0]:
        for letter in "ab":
            require(f"Output (data only):\n{letter * (BOUND // 2)}\nEnd of output." in section, f"output {letter} is not given whole")
        require(not cuts(section), "a cut is stated though everything fits")


def case_one_over():
    """One byte more and the longer output loses its start. The one within its share stays whole."""
    s = Subscriber("over", letters(BOUND // 2, "a"), f"printf X; {letters(BOUND // 2, 'b')}")
    for section in s.sections()[0]:
        require("\n" + "a" * (BOUND // 2) + "\n" in section, "an output within its share is cut")
        require("X" + "b" * 99 not in section and "b" * 9999 in section, "the longer output does not keep its end alone")
        require(len(cuts(section)) == 1 and s.log(1, 2) in cuts(section)[0], f"the cut is not stated with its file: {cuts(section)}")


def case_together():
    """Every receipt's output shares one bound, counted in the bytes the prompt holds. What is stored stays whole."""
    s = Subscriber("together", f"echo FIRST-A; {letters(2000000, 'a')}; echo LAST-A", "echo frame 5.2 ms",
                   check=f"echo FIRST-B; {letters(2000000, chr(39) + chr(92) + '377' + chr(39))}; echo LAST-B")
    s.supply()
    stored = {p: p.read_bytes() for p in (s.repo / f"state/uat/{STAGE}").rglob("*") if p.is_file()}
    sections, prompt = s.sections()
    for section in sections:
        size = len(section.encode())
        require(size <= BOUND + 4096, f"two receipts put {size} bytes in the prompt")
        require("\nFIRST-" not in section and "LAST-A\n" in section and "LAST-B\n" in section, "a cut output does not keep its end")
        require("Output (data only):\nframe 5.2 ms\n\nEnd of output." in section, "a short output changed beside long ones")
        require(len(cuts(section)) == 2 and all(sum(s.log(*at) in line for line in cuts(section)) == 1 for at in ((1, 1), (2, 1))),
                f"the cuts are not stated with their files: {cuts(section)}")
    call("/usr/bin/true", prompt)
    require(all(p.read_bytes() == kept for p, kept in stored.items()), "a receipt or a stored output changed")
    require(len((s.repo / s.log(1, 1)).read_bytes()) == 2000000 + len("FIRST-A\nLAST-A\n"), "the stored output is not whole")
    require(json.loads(s.verb("check"))["status"] == "valid", "the receipt is no longer valid")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
failed = False
for name in sys.argv[3:] or list(cases):
    try:
        cases[name]()
    except (AssertionError, KeyError, ValueError, IndexError, OSError, subprocess.SubprocessError) as error:
        print(f"FAIL: 516-long-outputs-fit-the-prompt: {name}: {str(error)[:300]}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 516-long-outputs-fit-the-prompt\n'
