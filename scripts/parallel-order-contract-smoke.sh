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
    body = f"- **Worker:** {worker}\n- **Path claims:** {path}\n"
    if mode:
        body += f"- **Dispatch:** {mode}\n"
    if deps:
        body += f"- **Depends on:** {deps}\n"
    return body

def snapshot():
    return {p: p.read_bytes() if p.is_file() else None for p in repo.rglob("*")}

def run(name, cards, order=None, pairs=None):
    paths = []
    for key, body in cards:
        path = repo / (key + ".md")
        path.write_text(body)
        paths.append(path.name)
    before = snapshot()
    outputs = []
    for seed in ("3", "97"):
        p = subprocess.run([sys.executable, str(tool), "--suggest", *paths],
                           cwd=repo, env=dict(env, PYTHONHASHSEED=seed),
                           text=True, capture_output=True, timeout=5)
        if snapshot() != before:
            sys.exit(f"FAIL: 311-parallel-order: {name} wrote to fixture")
        if order is None:
            if p.returncode != 2 or p.stdout or not p.stderr.strip() or "Traceback" in p.stderr:
                sys.exit(f"FAIL: 311-parallel-order: {name} expected refusal")
            continue
        if p.returncode:
            sys.exit(f"FAIL: 311-parallel-order: {name} exit {p.returncode} {p.stderr[-120:]}")
        want = {"runtime":"unchecked", "pair_on":"family", "order":order, "pairs":pairs}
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
    run("no chain", [(A,a),(C,c),(B,b)], [A,C,B], [[A,C,"pipeline"]])
    run("barrier", [(A,a),(B,serial),(C,c)], [A,B,C], [])
    run("ancestor", [(A,a),(B,b),(C,card("Claude","z, b/file")),(D,d)],
        [A,D,B,C], [[A,D,"pipeline"]])
    run("equal", [(A,a),(B,b),(C,card("Claude","b"))], [A,B,C], [])
    run("protected", [(A,a),(B,card("Claude","scripts/tick.sh"))], [A,B], [])
    run("siblings", [(C,card("Claude","c","pipeline",A)),(B,b),(A,a),
                     (D,card("GPT","d","pipeline",A))], [B,A,C,D], [[C,D,"pipeline"]])
    run("two parents", [(C,card("GPT","c","stacked",A+", "+B)),(A,a),(B,b)],
        [A,B,C], [[B,C,"stacked"]])
    head, tail = "310-parallel-plan", "311-parallel-order"
    run("shared file", [(k,(root/"stage-cards"/(k+".md")).read_text()) for k in (head,tail)],
        [head,tail], [[head,tail,"stacked"]])
    run("serial contradiction", [(C,card("GPT","c","stacked",A)),(B,serial),(A,a)])
    run("conflict contradiction", [(C,card("GPT","a/sub","stacked",A)),(A,a)])
    run("missing", [(C,card("GPT","c","pipeline",A))])
print("PASS: 311-parallel-order")
PY
# AUTOMETTA-CONTRACT-END
