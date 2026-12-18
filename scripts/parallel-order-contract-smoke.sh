#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/311-parallel-order.md
root="$(cd "$(dirname "$0")/.." && pwd -P)"
python3 -I - "$root" <<'PY'
import json, os, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1])
tool = root / "scripts/parallel-plan.py"
A, B, C, D = "41-a", "42-b", "43-c", "44-d"

def card(worker, path, mode="", deps=""):
    body = f"- **Worker:** {worker}\n"
    if path:
        body += f"- **Path claims:** {path}\n"
    if mode:
        body += f"- **Dispatch:** {mode}\n"
    if deps:
        body += f"- **Depends on:** {deps}\n"
    return body

def snapshot():
    return {p: p.read_bytes() if p.is_file() else None for p in repo.rglob("*")}

def run(name, cards, order=None, pairs=None, options=(), selected="family", error="order", argv=None):
    paths = []
    for key, body in cards:
        path = repo / (key + ".md")
        path.write_text(body)
        paths.append(path.name)
    override = "family" if selected == "off" else "off"
    env["AUTOMETTA_PIPELINE_PAIR_ON"] = override
    (repo / ".autometta.local.yaml").write_text(f'pipeline:\n  pair_on: "{override}"\n')
    before = snapshot()
    args = ["--suggest", *options, *paths] if argv is None else argv
    outputs = []
    for seed in ("3", "97"):
        p = subprocess.run([sys.executable, str(tool), *args],
                           cwd=repo, env=dict(env, PYTHONHASHSEED=seed),
                           text=True, capture_output=True, timeout=5)
        if snapshot() != before:
            sys.exit(f"FAIL: 311-parallel-order: {name} wrote to fixture")
        if order is None:
            prefix = f"parallel-plan: {error}: "
            if (p.returncode != 2 or p.stdout or not p.stderr.startswith(prefix)
                    or not p.stderr[len(prefix):].strip() or "Traceback" in p.stderr):
                sys.exit(f"FAIL: 311-parallel-order: {name} expected {prefix}")
            continue
        if p.returncode:
            sys.exit(f"FAIL: 311-parallel-order: {name} exit {p.returncode} {p.stderr[-120:]}")
        want = {"runtime":"unchecked", "pair_on":selected, "order":order, "pairs":pairs}
        if json.loads(p.stdout) != want:
            sys.exit(f"FAIL: 311-parallel-order: {name} expected {want}, got {p.stdout[:300]}")
        outputs.append(p.stdout)
    if len(set(outputs)) > 1:
        sys.exit(f"FAIL: 311-parallel-order: {name} unstable output")

with tempfile.TemporaryDirectory() as tmp:
    repo = Path(tmp)
    for folder in ("home", "controller", "state"):
        (repo / folder).mkdir()
    (repo / "state/state.yaml").write_text("stages: []\n")
    env = dict(PATH=os.environ["PATH"], HOME=str(repo/"home"), TMPDIR=tmp,
               AUTOMETTA_HOME=str(repo/"controller"), PHAT_CONTROLLER_HOME=str(repo/"controller"),
               PYTHONDONTWRITEBYTECODE="1")
    a, b = card("GPT","a"), card("Codex","b")
    c, d = card("Claude","c"), card("Claude","d")
    serial = card("GPT","b","serial")
    run("tie", [(A,a),(B,b),(D,d),(C,c)], [A,D,B,C], [[A,D,"pipeline"],[B,C,"pipeline"]])
    off = ("--pair-on","off")
    batch = [(A,a),(B,b),(D,d),(C,c)]
    run("explicit family", batch, [A,D,B,C], [[A,D,"pipeline"],[B,C,"pipeline"]],
        ("--pair-on","family"))
    run("off", batch, [A,B,D,C], [[A,B,"pipeline"],[D,C,"pipeline"]], off, "off")
    for name, left, right in [
        ("serial head",serial,a), ("serial tail",a,serial),
        ("overlap",a,card("GPT","a/file")), ("protected",a,card("GPT","scripts/lib/a")),
        ("graph",a,card("GPT","b","pipeline",A)),
        ("no stored dispatch",a,card("GPT","b","stacked",A)),
        ("root pipeline",card("GPT","a","pipeline"),card("GPT","b","stacked",A)),
    ]:
        run("off "+name, [(A,left),(B,right)], [A,B], [], off, "off")
    for options in [("--pair-on","target"), ("--pair-on","bad"), ("--pair-on",), off+off]:
        run("invalid option", batch, options=options, error="arguments")
    for argv in [("--suggest","--suggest",A+".md"), (*off,"--suggest",A+".md"),
                 (A+".md","--suggest"), ("--suggest","--pair-on"), ("--suggest",)]:
        run("syntax", [(A,a)], argv=argv, error="arguments")
    run("no chain", [(A,a),(C,c),(B,b)], [A,C,B], [[A,C,"pipeline"]])
    run("barrier", [(A,a),(B,serial),(C,c)], [A,B,C], [])
    run("ancestor", [(A,a),(B,b),(C,card("Claude","z, b/file")),(D,d)],
        [A,D,B,C], [[A,D,"pipeline"]])
    run("equal", [(A,a),(B,b),(C,card("Claude","b"))], [A,B,C], [])
    run("protected", [(A,a),(B,card("Claude","scripts/tick.sh"))], [A,B], [])
    run("siblings", [(C,card("Claude","c","pipeline",A)),(B,b),(A,a),
                     (D,card("GPT","d","pipeline",A))], [B,A,C,D], [[C,D,"pipeline"]])
    run("two parents", [(C,card("GPT","c","stacked",A+", "+B)),(A,a),(B,b)],
        [A,B,C], [])
    run("stored dispatch", [(A,a),(B,serial),(C,card("GPT","c","stacked",A+", "+B))],
        [A,B,C], [[B,C,"stacked"]], off, "off")
    head, tail = "310-parallel-plan", "311-parallel-order"
    shared = "scripts/parallel-plan.py"
    run("shared file", [(head,card("GPT",shared,"serial")),(tail,card("GPT",shared,"stacked",head))],
        [head,tail], [[head,tail,"stacked"]])
    run("other prerequisite", [(A,serial),(B,a),(C,card("GPT","c","stacked",A+", "+B))],
        [A,B,C], [])
    empty = card("GPT","","stacked",A)
    run("claimless", [(A,serial),(C,empty)], [A,C], [[A,C,"stacked"]])
    run("claimless barrier", [(C,empty),(A,a)])
    run("serial contradiction", [(C,card("GPT","c","stacked",A)),(B,serial),(A,a)])
    run("conflict contradiction", [(C,card("GPT","a/sub","stacked",A)),(A,a)])
    run("missing", [(C,card("GPT","c","pipeline",A))], error="card")
print("PASS: 311-parallel-order")
PY
# AUTOMETTA-CONTRACT-END
