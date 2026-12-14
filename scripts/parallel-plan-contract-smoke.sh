#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/310-parallel-plan.md
root="$(cd "$(dirname "$0")/.." && pwd -P)"
python3 -I - "$root/scripts/parallel-plan.py" <<'PY'
import json, os, subprocess, sys, tempfile
from pathlib import Path

def check(ok, detail):
    if not ok:
        sys.exit(f"FAIL: 310-parallel-plan: {detail}")

tool = Path(sys.argv[1])
A, B, C, D = "01-one", "02-two", "03-three", "04-four"
def card(worker="GPT", claims="src/a", dispatch="", deps=""):
    fields = [("Worker", worker), ("Path claims", claims),
              ("Dispatch", dispatch), ("Depends on", deps)]
    return "".join(f"- **{k}:** {v}\n" for k, v in fields if v)

def snapshot():
    return {p: p.read_bytes() if p.is_file() else None for p in repo.rglob("*")}

def run(name, cards, rows=None):
    paths = []
    for key, body in cards:
        path = repo / (key + ".md")
        path.write_text(body)
        paths.append(path.name)
    before = snapshot()
    result = subprocess.run([sys.executable, str(tool), *paths], cwd=repo,
                            env=env, capture_output=True, text=True, timeout=5)
    check(snapshot() == before, name + " modified fixture")
    if rows is None:
        check(result.returncode == 2 and not result.stdout and result.stderr.strip()
              and "Traceback" not in result.stderr, name + " expected input error")
        return
    check(result.returncode == 0, f"{name} exit {result.returncode} {result.stderr[-120:]}")
    want = {"runtime":"unchecked", "pair_on":"family",
            "order":[k for k, _ in cards], "adjacent":rows}
    check(json.loads(result.stdout) == want, f"{name} expected {want}, got {result.stdout[:300]}")

with tempfile.TemporaryDirectory() as tmp:
    repo = Path(tmp)
    for folder in ("home", "controller", "state"):
        (repo / folder).mkdir()
    (repo / "state/state.yaml").write_text("stages: []\n")
    env = dict(PATH=os.environ["PATH"], HOME=str(repo/"home"), TMPDIR=tmp,
               AUTOMETTA_HOME=str(repo/"controller"), PHAT_CONTROLLER_HOME=str(repo/"controller"),
               AUTOMETTA_PIPELINE_PAIR_ON="off", PYTHONDONTWRITEBYTECODE="1")
    a, b = card(), card("Claude", "src/ab")
    serial = card(dispatch="serial")
    stack = card(dispatch="stacked", deps=A)
    run("roots", [(A,a),(B,b),(C,a)], [[A,B,"pipeline"],[B,C,"pipeline"]])
    for reason, left, right in [
        ("serial",serial,b), ("serial",b,serial),
        ("serial",card(claims="",dispatch="serial"),b),
        ("family",a,card("Codex","other")),
        ("overlap",a,card("Claude","src/a")),
        ("overlap",card(claims="doc, src/"),b),
        ("overlap",a,card("Claude","src")),
        ("protected",card(claims="scripts/lib/a"),b),
        ("protected",a,card("Claude","scripts/lib")),
        ("protected",a,card("Claude","scripts/tick.sh")),
        ("pipeline",card(claims="scripts/tick.sh"),b),
        ("stacked",serial,stack),
    ]:
        run(reason, [(A,left),(B,right)], [[A,B,reason]])
    sibling = card("Claude","other","pipeline",A)
    run("siblings", [(A,a),(B,card(dispatch="pipeline",deps=A)),(C,sibling)],
        [[A,B,"graph"],[B,C,"pipeline"]])
    run("referenced root", [(A,a),(B,b),(C,stack)], [[A,B,"graph"],[B,C,"stack-head"]])
    run("different sets", [(A,a),(B,b),(C,sibling),(D,card(dispatch="pipeline",deps=B))],
        [[A,B,"graph"],[B,C,"graph"],[C,D,"graph"]])
    run("conditional stack", [(A,a),(B,b),(C,card(dispatch="stacked",deps=A+", "+B))],
        [[A,B,"graph"],[B,C,"stacked"]])
    for name, cards in [
        ("duplicate",[(A,a),(A,a)]), ("missing",[(B,stack)]),
        ("cycle",[(A,card(dispatch="stacked",deps=B)),(B,stack)]),
        ("unsafe",[(A,card(claims="../src"))]), ("undeclared",[(A,card(claims=""))]),
        ("root stack",[(A,card(dispatch="stacked"))]),
        ("implicit dependency",[(A,a),(B,card(deps=A))]),
        ("duplicate dispatch",[(A,serial+"- **Dispatch:** serial\n")]),
        ("legacy gate",[(A,a+"- **Gate:** queue-empty\n")]),
        ("unknown",[(A,card("Other"))]),
    ]:
        run(name, cards)
print("PASS: 310-parallel-plan")
PY
# AUTOMETTA-CONTRACT-END
