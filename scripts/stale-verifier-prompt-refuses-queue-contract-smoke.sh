#!/usr/bin/env bash
# Frozen contract for stage card 476. `add-stage.sh` refuses a card while the
# subscriber's committed verifier prompt is not Autometta's. Offline.
#
# Usage: stale-verifier-prompt-refuses-queue-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/476-stale-verifier-prompt-refuses-queue.md
python3 -IB - "$root" "$@" <<'PY'
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
STAGE = "01-first"
PROMPT = "templates/verifier-prompt.md"
STAMP = ".autometta-vendor"
CARD = """# Stage card 01

- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Dispatch:** serial

## Contract test

- **Test file:** None
"""
ours = (root / PROMPT).read_text()
RULE = "4. Make no judgement on contract semantics beyond what each criterion literally states.\n"
SLOT = "<<family-specific-notes-or-none>>"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


require(ours.count(RULE) == 1 and SLOT in ours, "fixture: the prompt no longer has the lines this test edits")
STALE = ours.replace(RULE, "4. An older rule.\n")
FILLED = ours.replace(SLOT, "Use the repository's own notes.")


class Subscriber:
    def __init__(self, work, prompt=ours, stamp=True, extra=()):
        self.repo, self.home = work / "repo", work / "controller"
        for path in (self.repo / "stage-cards", self.repo / "state", self.home / "escalations", work / "home"):
            path.mkdir(parents=True)
        self.env = dict(PATH=os.environ["PATH"], HOME=str(work / "home"), TMPDIR=str(work),
                        AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                        AUTOMETTA_ESCALATIONS=str(self.home / "escalations"), AUTOMETTA_NOTIFY="0",
                        GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        for name in ("GIT_AUTHOR_NAME", "GIT_COMMITTER_NAME"):
            self.env[name] = "Fixture"
        for name in ("GIT_AUTHOR_EMAIL", "GIT_COMMITTER_EMAIL"):
            self.env[name] = "fixture@local"
        self.git("init", "-q", "-b", "dev")
        vendored = ("templates/worker-prompt.md", "templates/orchestrator-checklist.md", "templates/stage-card.md",
                    "scripts/check-contract-test-gate.sh", "scripts/autometta-vendor-check.sh")
        for name in vendored:
            self.write(name, (root / name).read_text())
        if prompt is not None:
            self.write(PROMPT, prompt)
        if stamp:
            self.write(STAMP, "source_repo: autometta\nvendored_from: 0000000\n")
        for name, text in extra:
            self.write(name, text)
        self.card = self.write(f"stage-cards/{STAGE}.md", CARD)
        self.write(".gitignore", "state/\n")
        self.commit()
        self.yaml = self.write("state/state.yaml", "version: 1\ncurrent_stage: null\nstages: []\n")
        self.lock = self.repo / "state/.tick.lock"
        self.script = root / "scripts/add-stage.sh"

    def write(self, name, text):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.repo), *args], env=self.env, check=True, stdout=subprocess.DEVNULL)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "fixture")

    def add(self, *before):
        done = subprocess.run([str(self.script), *before, str(self.repo), str(self.card)], env=self.env,
                              cwd=self.repo, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
        return done.returncode, done.stderr

    def queued(self, label, *before):
        code, err = self.add(*before)
        require(code == 0 and f"added: {STAGE}\n" in err, f"{label}: not queued, exit {code}: {err.splitlines()[-1:]}")
        rows = json.loads(subprocess.check_output(["yq", "-o=json", ".stages", str(self.yaml)], env=self.env))
        require([row["id"] for row in rows] == [STAGE], f"{label}: the stage is not queued once")
        return [line for line in err.splitlines() if PROMPT in line]

    def refused(self, label, *before):
        """The lines that name the prompt, after checking that nothing was queued."""
        state = self.yaml.read_bytes()
        code, err = self.add(*before)
        require(code == 1, f"{label}: add-stage exited {code}, not 1: {err.splitlines()[-1:]}")
        require("added:" not in err and self.yaml.read_bytes() == state, f"{label}: the refusal changed the queue")
        require(self.lock.exists() == bool(before), f"{label}: the repository lock was left or taken away")
        lines = [line for line in err.splitlines() if PROMPT in line]
        require(lines, f"{label}: no line names {PROMPT}: {err.splitlines()[-1:]}")
        return "\n".join(lines)


def case_refused_until_refreshed(work):
    """The refusal, then its own advice followed to the letter."""
    s = Subscriber(work, STALE)
    said = s.refused("stale prompt")
    require(f"autometta refresh-repo {s.repo}" in said, f"the refresh command is not named: {said}")
    require("commit" in said, f"nothing says to commit the refreshed files: {said}")
    subprocess.run([str(root / "scripts/refresh-repo.sh"), str(s.repo)], env=s.env, check=True, stdout=subprocess.DEVNULL)
    require((s.repo / PROMPT).read_text() == ours, "fixture: the refresh did not write the prompt")
    said = s.refused("refreshed, not committed")
    require("commit" in said, f"refreshed, not committed: nothing says to commit: {said}")
    require("refresh-repo" not in said, f"refreshed, not committed: a second refresh is advised, which refuses a dirty tree: {said}")
    s.commit()
    require(s.queued("refreshed and committed") == [], "refreshed and committed: the prompt is still mentioned")


def case_locked(work):
    s = Subscriber(work, STALE)
    s.lock.mkdir()
    (s.lock / "pid").write_text(f"{os.getpid()}\n")
    s.refused("--locked", "--locked")
    held = {path.name: path.read_text() for path in s.lock.iterdir()}
    require(held == {"pid": f"{os.getpid()}\n"}, f"--locked: the controller's lock now holds {held}")


def case_stamp_deleted(work):
    """Refresh skips a repository with no stamp on disk, so the stamp comes back first."""
    for label, remove in (("deleted", lambda s: (s.repo / STAMP).unlink()), ("git rm", lambda s: s.git("rm", "-q", STAMP))):
        s = Subscriber(work / label.replace(" ", "-"), STALE)
        remove(s)
        said = s.refused(f"stamp {label}")
        restore = f"git -C {s.repo} restore --staged --worktree {STAMP}"
        refresh = f"autometta refresh-repo {s.repo}"
        require(restore in said and refresh in said and said.index(restore) < said.index(refresh),
                f"stamp {label}: not told to restore the stamp and then refresh: {said}")
        subprocess.run(["bash", "-c", restore], env=s.env, check=True)
        subprocess.run([str(root / "scripts/refresh-repo.sh"), str(s.repo)], env=s.env, check=True, stdout=subprocess.DEVNULL)
        s.commit()
        require(s.queued(f"stamp {label}, advice followed") == [], f"stamp {label}: the prompt is still mentioned")


def case_unreadable(work):
    """The prompt is committed, and Git cannot say what it holds."""
    s = Subscriber(work / "blob")
    blob = subprocess.check_output(["git", "-C", str(s.repo), "rev-parse", f"HEAD:{PROMPT}"], env=s.env, text=True).strip()
    (s.repo / ".git/objects" / blob[:2] / blob[2:]).unlink()
    listed = subprocess.check_output(["git", "-C", str(s.repo), "ls-tree", "HEAD", "--", PROMPT], env=s.env, text=True)
    require(blob in listed, "fixture: Git no longer lists the prompt")
    s.refused("the committed prompt cannot be read")
    s = Subscriber(work / "head")
    (s.repo / ".git/HEAD").write_text("ref: refs/heads/none\n")
    s.refused("a stamped repository with no commit to read")


def case_which_autometta(work):
    """The copy to match is the one refresh-repo would install."""
    other = work / "other"
    shutil.copytree(root / "scripts", other / "scripts", symlinks=True)
    shutil.copytree(root / "templates", other / "templates", symlinks=True)
    (other / PROMPT).write_text(STALE)
    for label, prompt, accepted in (("same as the configured root", STALE, True), ("same as the script's own tree", ours, False)):
        s = Subscriber(work / label.replace(" ", "-"), prompt)
        (s.home / "config.yaml").write_text(f"autometta_root: {other}\n")
        s.queued(label) if accepted else s.refused(label)
    (other / PROMPT).unlink()
    s = Subscriber(work / "nothing-to-compare", ours)
    (s.home / "config.yaml").write_text(f"autometta_root: {other}\n")
    s.refused("no prompt in the configured root")


def case_unstamped(work):
    s = Subscriber(work, STALE, stamp=False)
    said = s.queued("no stamp, own prompt")
    require(len(said) == 1 and said[0].startswith("WARN "), f"no stamp, own prompt: not one WARN line: {said}")


def case_controls(work):
    for label, options in (
        ("current", {}),
        ("filled placeholder", {"prompt": FILLED}),
        ("no prompt committed", {"prompt": None}),
        ("no stamp, current prompt", {"stamp": False}),
        ("another vendored file is stale", {"extra": [("templates/worker-prompt.md", "old\n")]}),
        ("Autometta checkout", {"prompt": STALE, "stamp": False,
                                "extra": [("scripts/vendor-set.sh", (root / "scripts/vendor-set.sh").read_text())]}),
    ):
        said = Subscriber(work / label.replace(" ", "-").replace(",", ""), **options).queued(label)
        require(said == [], f"{label}: the prompt is mentioned: {said}")
    s = Subscriber(work / "worktree-edit")
    (s.repo / PROMPT).write_text(STALE)
    s.queued("committed prompt current, working copy edited")
    s = Subscriber(work / "duplicate")
    s.queued("duplicate")
    (s.repo / PROMPT).write_text(STALE)
    s.commit()
    code, err = s.add()
    require(code == 0 and f"exists: {STAGE}" in err, f"duplicate, prompt since stale: exit {code}: {err.splitlines()[-1:]}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = []
for name in chosen:
    try:
        with tempfile.TemporaryDirectory() as temp:
            cases[name](Path(temp).resolve())
    except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
        failed.append(name)
        print(f"FAIL: 476-stale-verifier-prompt-refuses-queue: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name, flush=True)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 476-stale-verifier-prompt-refuses-queue\n'
