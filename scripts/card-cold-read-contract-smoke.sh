#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/315-card-cold-read.md
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

tmp="$(cd "$tmp" && pwd -P)"
mkdir "$tmp/home" "$tmp/controller"
env -i PATH="$PATH" HOME="$tmp/home" TMPDIR="$tmp" AUTOMETTA_HOME="$tmp/controller" \
  PHAT_CONTROLLER_HOME="$tmp/controller" PYTHONDONTWRITEBYTECODE=1 \
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
  python3 -B - "$root" "${1:-claude}" <<'PY'
import hashlib, json, os, shutil, subprocess as sp, sys
from pathlib import Path

def check(ok, why):
    if not ok:
        sys.exit("FAIL: 315-card-cold-read: " + why)

root, case = Path(sys.argv[1]), sys.argv[2]
tmp = Path(os.environ["TMPDIR"])
repo, out, tools = tmp/"review tree", tmp/"review output", tmp/"bin"
source, harness = tmp/"source", tmp/"harness"
for directory in [source, out, tools, harness, harness/"scripts"]:
    directory.mkdir()
(tmp/"tree").symlink_to(repo)
(tmp/"alias").symlink_to(out)
for name in ["python3", "yq", "jq", "bash", "git"]:
    binary = shutil.which(name)
    check(binary, "missing fixture tool "+name)
    (tools/name).symlink_to(binary)
for relative in ["op-refs.sh", "scripts/auth-route.sh", "scripts/models.sh"]:
    shutil.copy2(root/relative, harness/relative)
def git(*args):
    sp.run(["git", "-C", source, *args], check=True)

git("init", "-q")
git("-c", "user.name=Fixture", "-c", "user.email=test@invalid", "commit", "-qm", "base", "--allow-empty")
git("worktree", "add", "-q", "--detach", str(repo), "HEAD")
check((repo/".git").is_file(), "expected linked worktree")
cards = ["first card.md", "second.md"]
texts = ["ALPHA $(touch unsafe) 'x'\n", "BETA * $HOME\n"]
for card, content in zip(cards, texts):
    (repo/card).write_text(content)
(repo/"other").write_text("NOT_PROMPT_INPUT")
def commit():
    sp.run(["git", "-C", repo, "add", "-A"], check=True)
    sp.run(["git", "-C", repo, "-c", "user.name=Fixture", "-c", "user.email=test@invalid",
            "commit", "-qm", "cards"], check=True)
    return sp.check_output(["git", "-C", repo, "rev-parse", "HEAD"], text=True).strip()
pinned = commit()
ref = "op://Fake Vault/fixture/credential"
refs = tmp/"refs"
refs.write_text("OP_REF_CLAUDE_CODE_OAUTH_TOKEN='"+ref+"'\n")
os.environ.update(PATH=str(tools)+":/usr/bin:/bin", AUTOMETTA_LOCAL_REFS=str(refs),
                  AUTOMETTA_ROOT=str(harness))
for name in ["op-fetch", "claude", "codex"]:
    exe = tools/name
    exe.write_text(r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
tmp = Path(__file__).resolve().parent.parent
args = sys.argv[1:]
name = Path(sys.argv[0]).name
with (tmp/"trace").open("a") as log:
    print(json.dumps([name, args, os.getcwd()]), file=log)
if name == "op-fetch":
    child = args[args.index("--")+1:]
    if child[0] not in ("claude", "codex"):
        sys.exit(12)
    os.execv(str(tmp/"bin"/child[0]), child)
if sys.stdin.read():
    sys.exit(11)
print("fixture diagnostic", file=sys.stderr)
if (tmp/"error").exists():
    print("partial")
    sys.exit(9)
print(" " if (tmp/"empty").exists() else "review findings")
''')
    exe.chmod(0o755)
    check(shutil.which(name) == str(exe), "fixture PATH for "+name)
os.chdir(tmp)

def trace():
    return [json.loads(line) for line in (tmp/"trace").read_text().splitlines()]

pair = "CLAUDE_CODE_OAUTH_TOKEN="+ref
if case == "control":
    env = dict(os.environ, REPO_ROOT=str(repo))
    result = sp.check_output(["bash", "-c", 'source "$1"; "$2" claude', "bash",
                              harness/"op-refs.sh", harness/"scripts/auth-route.sh"], env=env, text=True)
    check(result.strip() == pair, "resolver lost spaced reference")
    reply = sp.check_output(["op-fetch", result.strip(), "--", "claude", "-p", "fixture"],
                            stdin=sp.DEVNULL, stderr=sp.PIPE, text=True, cwd=tmp)
    check(reply == "review findings\n" and trace()[0][1] == [pair, "--", "claude", "-p", "fixture"]
          and trace()[1][0] == "claude", "fake transport")
    for mode, status, output in [("normal", 0, "review findings"), ("empty", 0, ""), ("error", 9, "partial")]:
        (tmp/mode).touch()
        probe = sp.run(["op-fetch", "--", "codex", "exec"], stdin=sp.DEVNULL, text=True, capture_output=True)
        (tmp/mode).unlink()
        check(probe.returncode == status and probe.stdout.strip() == output and "fixture diagnostic" in probe.stderr, "fake Codex "+mode)
    print("PASS: 315-card-cold-read control")
    sys.exit(0)

relative = "scripts/card-cold-read.sh"
check((root/relative).is_file(), "missing scripts/card-cold-read.sh")
helper = harness/relative
shutil.copy2(root/relative, helper)
check(os.access(helper, os.X_OK), "helper must be executable")
reply = out/"my reply"
receipt = out/"my reply.json"
def run(author, inputs=cards, target=tmp/"alias/my reply", **env):
    proc = sp.run(["bash", helper, tmp/"tree", author, target, *inputs],
                  cwd=tmp, env=dict(os.environ, **env), input="must not forward", text=True,
                  capture_output=True, timeout=20)
    check([ (repo/c).read_text() for c in cards ] == texts and not (tmp/"unsafe").exists()
          and not (repo/"unsafe").exists() and not any((tmp/"controller").iterdir()), "side effect")
    check(ref not in proc.stdout+proc.stderr, "reference leaked")
    return proc.returncode

def outputs():
    return {p.name: ("link", os.readlink(p)) if p.is_symlink() else ("file", p.read_bytes())
            for p in out.iterdir()}

def refuse(label, author="codex", **kwargs):
    before = outputs()
    check(run(author, **kwargs) > 0 and not (tmp/"trace").exists() and outputs() == before, label)

if case == "routes":
    refuse("local override", "claude", AUTOMETTA_CODEX_MODE="local")
    refuse("API override", "claude", AUTOMETTA_CODEX_MODE="api")
    manifest = repo/".autometta.local.yaml"
    manifest.write_text("auth:\n  claude:\n    mode: api\n")
    refuse("manifest API")
    manifest.write_text("auth: [\n")
    refuse("invalid YAML")
    manifest.write_text("auth:\n  claude:\n    mode: subscription\n")
    manifest.chmod(0)
    if not os.access(manifest, os.R_OK):
        refuse("unreadable manifest")
    else:
        print("NOTE: mode 000 remains readable, criterion 3 requires verifier inspection")
    manifest.chmod(0o600)
    (tools/"yq").unlink()
    check(not shutil.which("yq"), "yq still visible")
    refuse("manifest without yq")
elif case == "refuse":
    refuse("unknown author", "unknown")
    refuse("no cards", inputs=[])
    refuse("missing card", inputs=["missing"])
    (repo/"blank").touch()
    commit()
    refuse("empty card", inputs=["blank"])
    (repo/"external").symlink_to(refs)
    commit()
    refuse("escaping link", inputs=["external"])
    refuse("in-tree output", target=tmp/"tree/result")
    check(not (repo/"result").exists() and not (repo/"result.json").exists(), "in-tree write")
    for path in [reply, receipt]:
        path.write_text("keep")
        refuse("existing "+path.name)
        path.unlink()
        path.symlink_to(tmp/"absent")
        refuse("dangling "+path.name)
        check(not (tmp/"absent").exists(), "followed dangling link")
        path.unlink()
elif case in ("error", "empty"):
    (tmp/case).touch()
    for author, reviewer in [("codex", "claude"), ("claude", "codex")]:
        check(run(author) > 0 and not outputs(), "false success or leftover files for "+reviewer)
        check([r[0] for r in trace()] == ["op-fetch", reviewer], "wrong attempt count")
        (tmp/"trace").unlink()
elif case in ("claude", "codex"):
    author = "codex" if case == "claude" else "claude"
    if case == "claude":
        (repo/".autometta.local.yaml").write_text(f"auth:\n  {case}:\n    mode: subscription\n")
    check(run(author) == 0, "review failed")
    check(set(outputs()) == {reply.name, receipt.name} and not reply.is_symlink()
          and not receipt.is_symlink(), "unexpected output entries")
    calls = trace()
    check([r[0] for r in calls] == ["op-fetch", case], "wrong reviewer or bypass")
    _, argv, cwd = calls[1]
    check(calls[0][1] == ([pair] if case == "claude" else []) + ["--", case, *argv], "route argv")
    def option(key):
        return argv[argv.index(key)+1] if key in argv and argv.index(key)+1 < len(argv) else None
    check(Path(cwd) != repo and repo not in Path(cwd).parents and not Path(cwd).exists(), "snapshot")
    if case == "claude":
        check("-p" in argv and option("--tools") == "Read,Glob,Grep"
              and "--strict-mcp-config" in argv and "--dangerously-skip-permissions" not in argv, "Claude tools")
        model = option("--model")
    else:
        check(argv[0] == "exec" and option("-C") == cwd and option("--sandbox") == "read-only"
              and "--dangerously-bypass-approvals-and-sandbox" not in argv, "Codex sandbox")
        check(any(a == "-c" and b == "model_reasoning_effort=medium"
                  for a, b in zip(argv, argv[1:])), "Codex effort argv")
        model = option("-m")
    check(model == ("claude-opus-5-6" if case == "claude" else "gpt-6.1-sol"), "model")
    prompts = [arg for arg in argv if any(t.strip() in arg for t in texts)]
    check(len(prompts) == 1 and all(prompts[0].count(t.strip()) == 1 for t in texts)
          and prompts[0].index("ALPHA") < prompts[0].index("BETA")
          and "NOT_PROMPT_INPUT" not in str(argv), "ordered literal prompt")
    for phrase in ["unanswered questions", "evidence gaps", "contradictions"]:
        check(phrase in prompts[0].lower(), "missing prompt topic "+phrase)
    check(reply.read_bytes() == b"review findings\n" and ref not in receipt.read_text(), "reply or receipt")
    data = json.loads(receipt.read_text())
    def digest(raw):
        return hashlib.sha256(raw).hexdigest()
    expected = dict(author=author, reviewer=case, model=model, route="subscription", repo=str(repo), commit=pinned,
                    reply=str(reply), sha256=digest(b"review findings\n"),
                    cards=[dict(path=c, sha256=digest(t.encode())) for c,t in zip(cards,texts)])
    check(data == expected, "receipt mismatch")
else:
    sys.exit("unknown case")
print("PASS: 315-card-cold-read", case)
PY
# AUTOMETTA-CONTRACT-END
