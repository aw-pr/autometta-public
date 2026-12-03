#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/225-card-lint-gaps.md
python3 -IB - "$root" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
sys.path.insert(0, str(root / "scripts/lib"))
from reassessment import fix_loop_settings

base = """# Stage card 90: fixture

## Metadata

- **Worker:** Codex Fixture
- **Verifier:** Claude Fixture
- **Open decisions:** none
{meta}

## Objective

Count fixtures.

## Inputs

{inputs}

## Deliverables

1. Count fixtures.

## Acceptance criteria

1. Count fixtures.

## Contract test

- **Test file:** None

## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
{budget}
"""
serial = "- **Dispatch:** serial"
stack = "- **Dispatch:** stacked"
pipe = "- **Dispatch:** pipeline"
claims = "- **Path claims:** src/a"
dep = "- **Depends on:** 89-first"
gate = "- **Gate:** queue-empty"
bad_gate = "- **Gate:** nonsense"
bad_claim = "- **Path claims:**"
bad_dep = "- **Depends on:**"
failed = []

def check(label, ok, detail):
    if not ok:
        print(f"FAIL: 225: {label}: {detail}", file=sys.stderr)
        failed.append(label)

def call(*argv):
    return subprocess.run(argv, text=True, capture_output=True)

with tempfile.TemporaryDirectory() as temp:
    repo = Path(temp) / "repo"
    repo.mkdir()
    os.chdir(repo)
    for name in ("state", "stage-cards", "src"):
        Path(name).mkdir()
    os.environ.update(AUTOMETTA_HOME=temp+"/autometta", PHAT_CONTROLLER_HOME=temp+"/controller")
    subprocess.run(["git", "init", "-q", "-b", "dev"], check=True)
    path = Path("stage-cards/90-example.md")
    lint = root / "scripts/card-lint.sh"

    def fixture(meta=serial, inputs="", budget=""):
        source = base.format(meta=meta, inputs=inputs, budget=budget)
        path.write_text(source)
        return source

    def findings():
        proc = call(lint, "--json", path)
        return json.loads(proc.stdout)["findings"]

    def input_message(name):
        return ["inputs", f"add the input '{name}' under the repository root or correct its path"]

    Path("src/present.txt").touch()
    for label, spans, missing in [
        ("I1", "`src/a.md:1` `src/present.txt` `src/b.md:2-5` `src/c/`", ["src/a.md","src/b.md","src/c/"]),
        ("I2", "`README.md` `cat-herdr.1`", []),
        ("I3", "`/absent/a.md` `~/a.md`", []),
        ("I4", " ".join(f"`a/{x}b.md`" for x in " *<>$("), []),
        ("I5", "`bin/autometta`", []),
        ("I6", "```sh\n`src/not.md`\n```\n``src/no.md``", []),
        ("I7", "`src/a.md` `src/b.md` `src/a.md`", ["src/a.md","src/b.md"]),
    ]:
        fixture(inputs=spans)
        expected = [input_message(p) for p in missing]
        got = findings()
        check(label, got == expected, got)
        if label == "I1":
            for args, level, rc in [([], "WARN", 0), (["--strict"], "ERROR", 1)]:
                proc = call(lint, *args, path)
                want = [f"card-lint: {level} {path}: {k}: {v}" for k, v in expected]
                check(label+level, proc.returncode == rc and proc.stdout.splitlines() == want, proc.stdout)

    cases = [
        ("A1", [serial], None),
        ("A2", [serial, gate+". additional text"], None),
        ("A3", [serial, "- **Gate:** stage-completed: 89-first"], None),
        ("A4", [serial, bad_gate, bad_claim], "refusing unparseable Gate line: "+bad_gate),
        ("A5", [serial], None),
        ("A6", [serial,bad_claim], "refusing unparseable Path claims line: "+bad_claim),
        ("A8", [serial], None),
        ("A9", [serial,dep,dep], f"refusing duplicate Depends on metadata lines in {path}"),
        ("A10", [serial,bad_dep], "refusing unparseable Depends on line: "+bad_dep),
        ("A11", [serial,dep+", invalid"], "refusing unparseable Depends on line: "+dep+", invalid"),
        ("A12", [serial,dep+", 89-first"], "refusing unparseable or duplicate Depends on line: "+dep+", 89-first"),
        ("newline-only", [serial, "example\v- **Dispatch:** stacked"], None),
        ("fenced-duplicate", [serial, "```", serial, "```"], "refusing card with more than one Dispatch line"),
        ("A13", [serial,serial], "refusing card with more than one Dispatch line"),
        ("A14", [stack], f'refusing card with "{stack}" and no Depends on'),
        ("A15", [dep,serial,gate], "refusing dependency card with Gate metadata; Depends on replaces legacy gates"),
        ("A16", [dep,pipe], f'refusing dependency card with "{pipe}" and no Path claims'),
        ("A17-pipeline", [dep,pipe,claims], None),
        ("A17-stacked", [dep,stack], None),
        ("A17-stacked-claims", [dep,stack,claims], None),
        ("A18", [dep,serial,claims], "refusing dependency card with Path claims and no explicit pipeline or stacked dispatch"),
        ("A19", [dep,serial+" "], "refusing dependency card without explicit serial, pipeline or stacked dispatch"),
        ("A20", [dep,serial], None),
        ("A21", [], 'refusing card without a dispatch declaration: add "- **Path claims:** path/to/file" or "- **Dispatch:** serial"'),
        ("A22", [pipe,claims], None),
    ]
    for invalid in (",src/a", "/src", "src/./a", "src/../a", "src//a", "`src/a`"):
        line = "- **Path claims:** "+invalid
        cases.append(("A7", [serial,line], "refusing unparseable Path claims line: "+line))
    for label, lines, refusal in cases:
        fixture(meta="\n".join(lines))
        Path("state/state.yaml").write_text(json.dumps({"current_stage":None, "stages":[{"id":"89-first","status":"pending"}]}))
        added = call(root / "scripts/add-stage.sh", repo, path)
        got = findings()
        expected = [["admission", refusal]] if refusal else []
        check(label+"-lint", got == expected, got)
        if refusal:
            check(label+"-add", added.returncode != 0 and refusal in added.stderr.splitlines(), added.stderr)
        else:
            check(label+"-add", added.returncode == 0 or
                  "refusing dependency card: prospective dependency graph is invalid" in added.stderr, added.stderr)

    key = "- **Spend basis:** "
    spend_cases = [
        ("S1",key+"4M cache-inclusive tokens",4000000), ("S2",key+"1.5M",1500000),
        ("S3",key+"0.0005M",500), ("S4",key+"4000000 tokens",4000000),
        ("S4-spaced",key+"4 M tokens",4), ("S5",key+"`4M` for one attempt",4000000),
        ("S6",key+"`4M cache-inclusive tokens`",4000000),
        ("S9",key+"0.0000005M","invalid Spend basis: fractional token"),
        ("S10",key,"invalid Spend basis"), ("S11",key+"4M\n"+key+"4M","duplicate Spend basis"),
        ("S12","- **Loop allowance:** 3M",None),
    ]
    for label, values in [("S7",["about 4M","~4M","up to 4M","One attempt is estimated at 4M"]),
                          ("S8","4m 4MB 4M, 4M. 4_000M 4e6 -4M 1,000,000 .5M".split())]:
        spend_cases.extend((label,key+value,"invalid Spend basis") for value in values)
    for label, line, expected in spend_cases:
        source = fixture(budget=line)
        try:
            allowance = fix_loop_settings(source)["allowance_tokens"]
            result = allowance // 3 if expected is not None else None
        except ValueError as exc:
            result = str(exc)
        check(label+"-parser", result == expected, result)
        want = [["spend-basis", expected+"; begin Spend basis with a token figure such as 4M or 1.5M, then the reasoning"]] if isinstance(expected,str) else []
        got = findings()
        check(label+"-lint", got == want, got)

template = (root / "templates/stage-card.md").read_text()
for term in ("token figure","4M","exact path","index staging","stacked replay","base"):
    check("template", term.lower() in template.lower(), term)
check("template-one-basis", sum(line.startswith(key.rstrip()) for line in template.splitlines()) == 1, "Spend basis declarations")
sys.exit(bool(failed))
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 225 card lint gaps'
