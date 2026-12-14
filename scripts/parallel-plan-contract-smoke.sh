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

def run(name, cards, rows=None, options=(), selected="family", error="card", suffix=()):
    paths = []
    for key, body in cards:
        path = repo / (key + ".md")
        path.write_text(body)
        paths.append(path.name)
    override = "family" if selected == "off" else "off"
    env["AUTOMETTA_PIPELINE_PAIR_ON"] = override
    (repo / ".autometta.local.yaml").write_text(f'pipeline:\n  pair_on: "{override}"\n')
    before = snapshot()
    result = subprocess.run([sys.executable, str(tool), *options, *paths, *suffix], cwd=repo,
                            env=env, capture_output=True, text=True, timeout=5)
    check(snapshot() == before, name + " modified fixture")
    if rows is None:
        prefix = f"parallel-plan: {error}: "
        check(result.returncode == 2 and not result.stdout and result.stderr.startswith(prefix)
              and result.stderr[len(prefix):].strip() and "Traceback" not in result.stderr,
              name + " expected " + prefix)
        return
    check(result.returncode == 0, f"{name} exit {result.returncode} {result.stderr[-120:]}")
    want = {"runtime":"unchecked", "pair_on":selected,
            "order":[k for k, _ in cards], "adjacent":rows}
    check(json.loads(result.stdout) == want, f"{name} expected {want}, got {result.stdout[:300]}")

with tempfile.TemporaryDirectory() as tmp:
    repo = Path(tmp)
    for folder in ("home", "controller", "state"):
        (repo / folder).mkdir()
    (repo / "state/state.yaml").write_text("stages: []\n")
    env = dict(PATH=os.environ["PATH"], HOME=str(repo/"home"), TMPDIR=tmp,
               AUTOMETTA_HOME=str(repo/"controller"), PHAT_CONTROLLER_HOME=str(repo/"controller"),
               PYTHONDONTWRITEBYTECODE="1")
    a, b = card(), card("Claude", "src/ab")
    serial = card(dispatch="serial")
    stack = card(dispatch="stacked", deps=A)
    run("roots", [(A,a),(B,b),(C,a)], [[A,B,"pipeline"],[B,C,"pipeline"]])
    run("field boundaries", [(A,a+"- **Worker effort:** high\n- **Worker wall-clock:** 30 minutes\n")], [])
    run("help guard", [(A,a)], options=("--help",), error="arguments")
    run("empty", [], error="arguments")
    run("missing value", [], options=("--pair-on",), error="arguments")
    run("late option", [(A,a)], suffix=("--pair-on","off"), error="arguments")
    run("absent file", [], suffix=("99-absent.md",))
    (repo / "01-one.txt").write_text(a)
    run("wrong extension", [], suffix=("01-one.txt",))
    before = snapshot()
    help_run = subprocess.run([sys.executable, str(tool), "--help"], cwd=repo, env=env,
                              capture_output=True, text=True, timeout=5)
    check(help_run.returncode == 0 and "--pair-on" in help_run.stdout and not help_run.stderr
          and snapshot() == before, "help")
    same = [(A,a),(B,card("Codex","other"))]
    off = ("--pair-on","off")
    run("explicit family", same, [[A,B,"family"]], ("--pair-on","family"))
    run("off", same, [[A,B,"pipeline"]], off, "off")
    for reason, left, right in [
        ("serial",serial,card(claims="other")),
        ("serial",a,card(claims="other",dispatch="serial")),
        ("overlap",a,card(claims="src/a/file")),
        ("protected",a,card(claims="scripts/tick.sh")),
        ("graph",a,card(claims="other",dispatch="pipeline",deps=A)),
        ("stack-dispatch",a,stack),
        ("stacked",serial,stack),
    ]:
        run("off "+reason, [(A,left),(B,right)], [[A,B,reason]], off, "off")
    for options in [("--pair-on","target"), ("--pair-on","bad"), ("--pair-on",), off+off,
                    ("--pair","off"), ("--pair-on=off",)]:
        run("invalid option", same, options=options, error="arguments")
    for reason, left, right in [
        ("stack-dispatch",a,stack),
        ("stack-dispatch",card(dispatch="pipeline"),stack),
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
    run("serial dependency", [(A,a),(B,card(claims="",dispatch="serial",deps=A))],
        [[A,B,"serial"]])
    run("claimless stacked", [(A,serial),(B,card(claims="",dispatch="stacked",deps=A))],
        [[A,B,"stacked"]])
    run("conditional stack", [(A,a),(B,card(claims="b",dispatch="pipeline",deps=A)),(C,card(dispatch="stacked",deps=A+", "+B))],
        [[A,B,"graph"],[B,C,"stacked"]])
    for name, cards in [
        ("no worker",[(A,"- **Path claims:** src\n")]),
        ("empty claims",[(A,card(claims="")+"- **Path claims:** \n")]),
        ("absolute",[(A,card(claims="/src"))]),
        ("fenced duplicate",[(A,serial+"~~~\n- **Dispatch:** serial\n~~~\n")]),
        ("id",[("bad",a)]), ("self",[(A,stack)]),
        ("worker",[(A,a+"- **Worker:** Claude\n")]),
        ("malformed",[(A,a+"- **Dispatch** serial\n")]),
        ("bad mode",[(A,card(dispatch="auto"))]),
        ("claims",[(A,a+"- **Path claims:** other\n")]),
        ("duplicate dependency",[(A,a),(B,card(dispatch="stacked",deps=A+","+A))]),
        ("serial claims",[(A,a),(B,card(dispatch="serial",deps=A))]),
        ("pipeline claims",[(A,a),(B,card(claims="",dispatch="pipeline",deps=A))]),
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
