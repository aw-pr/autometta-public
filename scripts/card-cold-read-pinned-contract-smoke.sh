#!/usr/bin/env bash
# The reader, op-fetch and the repositories are fakes under a temporary directory.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/384-cold-read-pinned-snapshot.md
env -i PATH="$PATH" HOME="$scratch" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null PYTHONDONTWRITEBYTECODE=1 \
  python3 -B - "$root" "$scratch" "$@" <<'PY'
import hashlib, json, os, re, shutil, subprocess as sp, sys
from pathlib import Path

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
CARDS = ["cards/one.md", "cards/two.md"]
TEXTS = ["ALPHA pinned card\n", "BETA pinned card\n"]

class Bad(Exception):
    pass

def need(ok, why):
    if not ok:
        raise Bad(why)

STUB = r'''#!/usr/bin/env python3
import hashlib, json, os, subprocess as sp, sys
from pathlib import Path
base = Path(__file__).resolve().parent.parent
args = sys.argv[1:]
name = Path(sys.argv[0]).name
if name == "op-fetch":
    child = args[args.index("--") + 1:]
    os.execv(str(base / "bin" / child[0]), child)
live = json.loads((base / "live.json").read_text())
def git(where, *rest):
    done = sp.run(["git", "-C", where, *rest], capture_output=True, text=True)
    return done.stdout if done.returncode == 0 else "git failed: " + done.stderr
def state():
    return [git(live["repo"], *a) for a in live["state"]]
def contents(top):
    return {str(p.relative_to(top)): hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else "directory"
            for p in Path(top).rglob("*")}
seen = {"reviewer": name, "argv": args, "cwd": os.getcwd(), "during": state(), "contents": contents(live["common"])}
work = args[args.index("-C") + 1] if name == "codex" and "-C" in args else os.getcwd()
seen["work"] = work
if (base / "move").exists():
    # The author switches the live worktree and deletes a card while the reader works.
    for a in (["checkout", "-q", "elsewhere"], ["branch", "-qD", "lane"]):
        sp.run(["git", "-C", live["repo"], *a], check=True)
    (Path(live["repo"]) / "note.txt").write_text("moved under the reader\n")
def read(path):
    try:
        return (Path(work) / path).read_text()
    except OSError:
        return None
seen["files"] = {p: read(p) for p in live["files"]}
seen["head"] = git(work, "rev-parse", "HEAD").strip()
seen["log"] = git(work, "log", "--format=%s").split("\n")[:-1]
seen["status"] = git(work, "status", "--porcelain", "--untracked-files=all")
seen["shown"] = git(work, "show", "HEAD:cards/one.md")
(base / "seen.json").write_text(json.dumps(seen))
if (base / "error").exists():
    print("partial")
    sys.exit(9)
print(" " if (base / "empty").exists() else "review findings")
'''
STATE = [["for-each-ref"], ["worktree", "list", "--porcelain"], ["status", "--porcelain", "--untracked-files=all"],
         ["rev-parse", "HEAD"], ["symbolic-ref", "-q", "HEAD"], ["config", "--local", "--list"], ["ls-files", "--stage"]]

class Fixture:
    def __init__(self, name):
        self.base = scratch / name
        self.repo, self.out, self.temp = self.base / "lane", self.base / "out", self.base / "temp"
        tools, harness = self.base / "bin", self.base / "harness"
        for path in (self.out, self.temp, tools, harness / "scripts"):
            path.mkdir(parents=True)
        for relative in ("op-refs.sh", "scripts/auth-route.sh", "scripts/models.sh", "scripts/card-cold-read.sh"):
            shutil.copy2(root / relative, harness / relative)
        self.helper = harness / "scripts/card-cold-read.sh"
        for tool in ("op-fetch", "claude", "codex"):
            (tools / tool).write_text(STUB)
            (tools / tool).chmod(0o755)
        self.env = dict(os.environ, PATH=f"{tools}:{os.environ['PATH']}", TMPDIR=str(self.temp),
                        HOME=str(self.base), AUTOMETTA_HOME=str(self.base), PHAT_CONTROLLER_HOME=str(self.base), GIT_OPTIONAL_LOCKS="0",
                        AUTOMETTA_LOCAL_REFS=os.devnull, AUTOMETTA_ROOT=str(harness))
        # The lane is a linked worktree, as an author's lane is.
        self.source = self.base / "source"
        self.source.mkdir()
        self.git("init", "-qb", "dev", where=self.source)
        self.git("commit", "-q", "--allow-empty", "-m", "base", where=self.source)
        self.git("branch", "elsewhere", where=self.source)
        self.git("worktree", "add", "-q", "-b", "lane", str(self.repo), where=self.source)
        self.write("note.txt", "pinned note\n")
        for card, text in zip(CARDS, TEXTS):
            self.write(card, text)
        self.pinned = self.commit("cards")
        (self.base / "live.json").write_text(json.dumps(
            {"repo": str(self.repo), "common": str(self.source / ".git"), "state": STATE, "files": ["note.txt", "draft.txt", *CARDS]}))

    def git(self, *args, where=None):
        return sp.run(["git", "-C", str(where or self.repo), "-c", "user.name=Fixture", "-c", "user.email=fixture@local",
                       *args], check=True, capture_output=True, text=True).stdout

    def write(self, name, text):
        (self.repo / name).parent.mkdir(exist_ok=True)
        (self.repo / name).write_text(text)

    def commit(self, subject):
        self.git("add", "-A")
        self.git("commit", "-qm", subject)
        return self.git("rev-parse", "HEAD").strip()

    def state(self):
        return [sp.run(["git", "-C", str(self.repo), *a], env=self.env, capture_output=True, text=True).stdout for a in STATE]

    def read(self, author="claude", cards=CARDS):
        (self.base / "seen.json").unlink(missing_ok=True)
        done = sp.run(["bash", str(self.helper), str(self.repo), author, str(self.out / "reply"), *cards],
                      env=self.env, stdin=sp.DEVNULL, capture_output=True, text=True, timeout=60)
        need("Traceback" not in done.stderr, "a traceback reached the caller")
        seen = self.base / "seen.json"
        return done, json.loads(seen.read_text()) if seen.exists() else None

    def receipt(self):
        return json.loads((self.out / "reply.json").read_text())

    def cleared(self, seen, label):
        need(not Path(seen["work"]).exists(), f"{label}: the snapshot was left behind")
        need(not any(self.temp.iterdir()), f"{label}: temporary files were left behind")

def outside(fixture, seen):
    for key in ("cwd", "work"):
        path = Path(seen[key])
        need(path != fixture.repo and fixture.repo not in path.parents and fixture.source not in path.parents,
             f"the reader's {key} is the live worktree")
    need(seen["cwd"] == seen["work"], "the reader's directory and its -C argument differ")

def pinned(author):
    f = Fixture("pinned-" + author)
    (f.base / "move").touch()
    done, seen = f.read(author)
    need(done.returncode == 0, f"{author} author: exit {done.returncode}: {done.stderr.strip()[-200:]}")
    need(f.git("rev-parse", "HEAD").strip() != f.pinned, "fixture: the live worktree did not move")
    need(seen["files"]["note.txt"] == "pinned note\n", f"{author} author: the reader saw note.txt as {seen['files']['note.txt']!r}")
    need([seen["files"][c] for c in CARDS] == TEXTS, f"{author} author: a card vanished or changed under the reader")
    need(seen["head"] == f.pinned, f"{author} author: the reader's HEAD is {seen['head']}, not the pinned commit")
    need(seen["shown"] == TEXTS[0], f"{author} author: the pinned commit cannot be read with git")
    need(seen["log"] == ["cards", "base"], f"{author} author: the snapshot has history {seen['log']}")
    need(f.receipt().get("commit") == f.pinned, f"{author} author: REPLY.json records commit {f.receipt().get('commit')!r}")
    outside(f, seen)
    f.cleared(seen, f"{author} author")

def case_moving_codex():
    pinned("claude")

def case_moving_claude():
    pinned("codex")

def case_head_moves():
    """The author commits after HEAD is resolved and before the copy is made."""
    f = Fixture("head_moves")
    real = shutil.which("git")
    (f.base / "bin/git").write_text(f'''#!/bin/bash
for word in "$@"; do
  if [ "$word" = clone ] && [ ! -e "{f.base}/fired" ]; then
    : >"{f.base}/fired"
    echo "committed too late" >"{f.repo}/note.txt"
    "{real}" -C "{f.repo}" -c user.name=Fixture -c user.email=fixture@local commit -qam late
  fi
done
exec "{real}" "$@"
''')
    (f.base / "bin/git").chmod(0o755)
    done, seen = f.read()
    need((f.base / "fired").exists(), "the copy was not made with git clone")
    need(f.git("rev-parse", "HEAD").strip() != f.pinned, "fixture: HEAD did not move")
    need(done.returncode == 0, f"exit {done.returncode}: {done.stderr.strip()[-200:]}")
    need(seen["head"] == f.pinned and seen["files"]["note.txt"] == "pinned note\n", "the reader got the later commit")
    need(f.receipt().get("commit") == f.pinned, "REPLY.json records the later commit")

def case_temp_inside():
    f = Fixture("temp_inside")
    inside = f.repo / "scratch"
    inside.mkdir()
    link = f.base / "link"
    link.symlink_to(inside)
    for where in (inside, link):
        f.env["TMPDIR"] = str(where)
        before = f.state()
        done, seen = f.read()
        need(done.returncode != 0 and seen is None, "a temporary directory inside REPO was accepted")
        need("TMPDIR" in done.stderr, f"the refusal does not name TMPDIR: {done.stderr.strip()}")
        need(not any(inside.iterdir()) and not any(f.out.iterdir()) and f.state() == before, "the refusal left something behind")

def case_uncommitted():
    """Work that is not in the commit is not in the review, and does not stop it."""
    f = Fixture("uncommitted")
    f.write("note.txt", "edited, not committed\n")
    f.write("draft.txt", "untracked\n")
    before = f.state()
    done, seen = f.read()
    need(done.returncode == 0, f"unrelated uncommitted work stopped the read: {done.stderr.strip()[-200:]}")
    need(seen["files"]["note.txt"] == "pinned note\n" and seen["files"]["draft.txt"] is None and seen["status"] == "",
         "the reader saw uncommitted work")
    need(f.state() == before and (f.repo / "note.txt").read_text() == "edited, not committed\n",
         "the author's uncommitted work changed")

def case_refuse():
    def edited(f):
        f.write(CARDS[1], "BETA edited\n")
    def staged(f):
        edited(f)
        f.git("add", "-A")
    def index_only(f):
        staged(f)
        f.write(CARDS[1], TEXTS[1])
    def untracked(f):
        f.write("cards/new.md", "NEW\n")
        return ["cards/one.md", "cards/new.md"]
    def deleted(f):
        (f.repo / CARDS[1]).unlink()
    def unborn(f):
        f.git("checkout", "-q", "--orphan", "fresh")
    for change in (edited, staged, index_only, untracked, deleted, unborn):
        f = Fixture("refuse-" + change.__name__)
        cards = change(f) or CARDS
        before = f.state()
        done, seen = f.read(cards=cards)
        label = change.__name__
        need(done.returncode != 0, f"{label}: the read went ahead")
        need(seen is None, f"{label}: a reader was started")
        need(not any(f.out.iterdir()) and not any(f.temp.iterdir()), f"{label}: files were left behind")
        need(f.state() == before, f"{label}: the live repository changed")
        if change is not deleted:
            need("commit" in done.stderr.lower(), f"{label}: the refusal does not mention the commit: {done.stderr.strip()}")

def case_untouched():
    f = Fixture("untouched")
    common = f.source / ".git"
    def layout():
        return {str(p.relative_to(common)): hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else "directory"
                for p in common.rglob("*")}
    for label, flag, wanted in (("success", None, 0), ("transport error", "error", 1), ("empty reply", "empty", 1)):
        for author in ("claude", "codex"):
            for old in f.out.iterdir():
                old.unlink()
            if flag:
                (f.base / flag).touch()
            before, files = f.state(), layout()
            done, seen = f.read(author)
            need((done.returncode != 0) == bool(wanted), f"{label}: exit {done.returncode}: {done.stderr.strip()[-200:]}")
            need(seen is not None, f"{label}: no reader was started")
            need(seen["during"] == before and seen["contents"] == files, f"{label}: the live repository changed during the read")
            need(f.state() == before and layout() == files, f"{label}: the live repository changed")
            outside(f, seen)
            f.cleared(seen, label)
            if flag:
                (f.base / flag).unlink()
                need(not any(f.out.iterdir()), f"{label}: a reply or receipt was left behind")

def case_links():
    f = Fixture("links")
    for author in ("claude", "codex"):
        for old in f.out.iterdir():
            old.unlink()
        done, seen = f.read(author)
        need(done.returncode == 0, f"exit {done.returncode}")
        prompts = [a for a in seen["argv"] if "ALPHA" in a]
        need(len(prompts) == 1, "one prompt holds the cards")
        asked = " ".join(prompts[0].split("BEGIN CARD")[0].lower().split())
        need("relative to the repository root" in asked, "the prompt does not ask for links relative to the repository root")
        need(re.search(r"\b(?:no|not|never)\b[^.]*\babsolute\b", asked), "the prompt does not rule out absolute paths")

def case_usage():
    done = sp.run(["bash", str(root / "scripts/card-cold-read.sh"), "--help"], capture_output=True, text=True)
    text = " ".join(done.stdout.split())
    need(done.returncode == 0 and "HEAD" in text and re.search(r"\bcommit", text), "--help does not say the read is of the commit at HEAD")

def case_owners():
    before = "sha256:95cf8ac394c3fad91983abb248d03f138d77e5d44871f8c65717915c1e521ec0"
    after = "sha256:00a0359094aa3fded50337aa6470645801e17b8806117f8c765c4c4254d773d1"
    gate, card = root / "scripts/check-contract-test-gate.sh", root / "stage-cards/315-card-cold-read.md"
    printed = sp.run(["bash", str(gate), "print", str(root / "scripts/card-cold-read-contract-smoke.sh")],
                     check=True, capture_output=True, text=True).stdout.strip()
    need(printed != before, "the frozen block of card 315 is not amended")
    need(printed == after, f"card 315's smoke is not the block this card authorises: {printed}")
    text = card.read_text()
    declared = re.findall(r"^- \*\*Assertions digest:\*\* `(sha256:[0-9a-f]{64})`$", text, re.M)
    need(declared == [printed], f"card 315 declares {declared}")
    note = re.search(r"^## Amendment for card 384, \d+ [A-Z][a-z]+ \d{4}\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    need(note, "card 315 has no dated amendment section for card 384")
    for want in ("P-20261219-e3f6", "P-20261222-5153", "Approve non-policy, report after", before, after):
        need(want in note[1], f"card 315's amendment does not name {want}")

ALL = ["moving_codex", "moving_claude", "head_moves", "temp_inside", "uncommitted", "refuse", "untouched", "links", "usage", "owners"]
names = sys.argv[3:] or ALL
reasons = []
for name in names:
    try:
        globals()["case_" + name]()
    except Bad as why:
        reasons.append(f"{name}: {why}")
if reasons:
    sys.exit("FAIL: 384-cold-read-pinned-snapshot: " + "; ".join(reasons))
print(f"PASS: 384-cold-read-pinned-snapshot ({len(names)} cases)")
PY
# AUTOMETTA-CONTRACT-END
