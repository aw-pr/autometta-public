#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/315-card-cold-read.md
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
for directory in [repo, out, tools]:
    directory.mkdir()
(tmp/"tree").symlink_to(repo)
(tmp/"alias").symlink_to(out)
sp.run(["git", "init", "-q", repo], check=True)
cards = ["first card.md", "second.md"]
texts = ["ALPHA $(touch unsafe) 'x'\n", "BETA * $HOME\n"]
for card, content in zip(cards, texts):
    (repo/card).write_text(content)
(repo/"other").write_text("NOT_PROMPT_INPUT")
ref = "op://Fake Vault/fixture/credential"
refs = tmp/"refs"
refs.write_text("OP_REF_CLAUDE_CODE_OAUTH_TOKEN='"+ref+"'\n")
for name in ["python3", "yq", "jq", "bash", "git"]:
    (tools/name).symlink_to(shutil.which(name))
os.environ.update(PATH=str(tools)+":/usr/bin:/bin", AUTOMETTA_LOCAL_REFS=str(refs))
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
if (tmp/"error").exists():
    print("partial")
    sys.exit(9)
print(" " if (tmp/"empty").exists() else "review findings")
''')
    exe.chmod(0o755)

def trace():
    return [json.loads(line) for line in (tmp/"trace").read_text().splitlines()]

pair = "CLAUDE_CODE_OAUTH_TOKEN="+ref
if case == "control":
    env = dict(os.environ, REPO_ROOT=str(repo))
    result = sp.check_output(["bash", "-c", 'source "$1"; "$2" claude', "bash",
                              root/"op-refs.sh", root/"scripts/auth-route.sh"], env=env, text=True)
    check(result.strip() == pair, "resolver lost spaced reference")
    reply = sp.check_output(["op-fetch", result.strip(), "--", "claude", "-p", "fixture"],
                            stdin=sp.DEVNULL, text=True)
    check(reply == "review findings\n" and trace()[0][1] == [pair, "--", "claude", "-p", "fixture"]
          and trace()[1][0] == "claude", "fake transport")
    for mode, status, output in [("normal", 0, "review findings"), ("empty", 0, ""), ("error", 9, "partial")]:
        (tmp/mode).touch()
        probe = sp.run(["op-fetch", "--", "codex", "exec"], stdin=sp.DEVNULL, text=True, capture_output=True)
        (tmp/mode).unlink()
        check(probe.returncode == status and probe.stdout.strip() == output, "fake Codex "+mode)
    print("PASS: 315-card-cold-read control")
    sys.exit(0)

helper = root/"scripts/card-cold-read.sh"
check(helper.is_file(), "missing scripts/card-cold-read.sh")
reply = out/"my reply"
receipt = out/"my reply.json"
def run(author, inputs=cards, **env):
    proc = sp.run(["bash", helper, tmp/"tree", author, tmp/"alias/my reply", *inputs],
                  cwd=tmp, env=dict(os.environ, **env), input="must not forward", text=True,
                  capture_output=True, timeout=20)
    check([ (repo/c).read_text() for c in cards ] == texts and not (tmp/"unsafe").exists()
          and not (repo/"unsafe").exists() and not any((tmp/"controller").iterdir()), "side effect")
    check(ref not in proc.stdout+proc.stderr, "reference leaked")
    return proc.returncode

if case == "refuse":
    (repo/".autometta.local.yaml").write_text("auth:\n  claude:\n    mode: api\n")
    check(run("codex") > 0, "manifest API")
    (repo/".autometta.local.yaml").unlink()
    check(run("claude", AUTOMETTA_CODEX_MODE="local") > 0, "local override")
    check(run("claude", AUTOMETTA_CODEX_MODE="api") > 0, "API override")
    check(run("unknown") > 0 and run("codex", ["missing"]) > 0, "bad input")
    check(not reply.exists() and not receipt.exists(), "published refusal")
    reply.write_text("keep")
    check(run("codex") > 0 and reply.read_text() == "keep", "reply clobber")
    reply.unlink()
    receipt.write_text("keep")
    check(run("codex") > 0 and receipt.read_text() == "keep", "receipt clobber")
    check(not (tmp/"trace").exists(), "dispatch on refusal")
elif case in ("error", "empty"):
    (tmp/case).touch()
    check(run("codex") > 0 and not reply.exists() and not receipt.exists(), "false success")
    check([r[0] for r in trace()] == ["op-fetch", "claude"], "wrong attempt count")
elif case in ("claude", "codex"):
    author = "codex" if case == "claude" else "claude"
    check(run(author) == 0, "review failed")
    calls = trace()
    check([r[0] for r in calls] == ["op-fetch", case], "wrong reviewer or bypass")
    _, argv, cwd = calls[1]
    check(calls[0][1] == ([pair] if case == "claude" else []) + ["--", case, *argv], "route argv")
    def option(key):
        return argv[argv.index(key)+1] if key in argv and argv.index(key)+1 < len(argv) else None
    if case == "claude":
        check(cwd == str(repo) and "-p" in argv and option("--tools") == "Read,Glob,Grep"
              and "--strict-mcp-config" in argv and "--dangerously-skip-permissions" not in argv, "Claude tools")
        model = option("--model")
    else:
        check(argv[0] == "exec" and option("-C") == str(repo) and option("--sandbox") == "read-only"
              and "--dangerously-bypass-approvals-and-sandbox" not in argv, "Codex sandbox")
        model = option("-m")
    check(model == ("claude-opus-5-5" if case == "claude" else "gpt-6.1-sol"), "model")
    check(any(all(t.strip() in arg for t in texts) for arg in argv)
          and "NOT_PROMPT_INPUT" not in str(argv), "prompt")
    check(reply.read_bytes() == b"review findings\n" and ref not in receipt.read_text(), "reply or receipt")
    data = json.loads(receipt.read_text())
    def digest(raw):
        return hashlib.sha256(raw).hexdigest()
    expected = dict(author=author, reviewer=case, model=model, route="subscription", repo=str(repo),
                    reply=str(reply), sha256=digest(b"review findings\n"),
                    cards=[dict(path=c, sha256=digest(t.encode())) for c,t in zip(cards,texts)])
    check(data == expected, "receipt mismatch")
else:
    sys.exit("unknown case")
print("PASS: 315-card-cold-read", case)
PY
# AUTOMETTA-CONTRACT-END
