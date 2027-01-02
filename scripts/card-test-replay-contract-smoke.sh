#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/226-card-test-replay.md
python3 -IB - "$root" <<'PY'
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
failed = []
def expect(case, condition, detail):
    if not condition:
        print(f"FAIL: 226: {case}: {detail}", file=sys.stderr)
        failed.append(case)

with tempfile.TemporaryDirectory() as temp:
    work = Path(temp).resolve()
    repo = work / "subscriber"
    card = Path("stage-cards/90-replay.md")
    repo.mkdir()
    os.chdir(repo)
    card.parent.mkdir()
    (work/"long-parent-for-replay").mkdir()
    stub = work / "codex-seat"
    stub.write_text('#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n')
    stub.chmod(0o700)
    env = dict(os.environ, HOME=str(work/"home"), PHAT_CONTROLLER_HOME=str(work/"control"),
               AUTOMETTA_HOME=str(work/"control"), TMPDIR=str(work/"long-parent-for-replay"),
               AUTOMETTA_CODEX_BIN=str(stub), GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
    def git(*args):
        subprocess.run(["git","-c","user.name=fixture","-c","user.email=fixture@local",
                        "-c","core.hooksPath=/dev/null",*args],check=True,env=env,capture_output=True)
    git("init","-q","-b","dev")
    begin = "# AUTOMETTA-CONTRACT-" + "BEGIN card=" + str(card)
    end = "# AUTOMETTA-CONTRACT-" + "END"
    def replay(*, mode="", kind=".sh", execute=False, checks=(), path_override=None, protect=False, deny_short=False, timeout=5):
        path = Path("red"+kind)
        script = "raise SystemExit(1)" if kind == ".py" else "exit 1"
        path.write_text("#!/bin/sh\n"+begin+"\n"+script+"\n"+end+"\n")
        path.chmod(0o755 if execute else 0o644)
        digest = subprocess.check_output([root/"scripts/check-contract-test-gate.sh","print",path],text=True).strip()
        card.write_text(f"""# Stage card 90: replay

## Metadata

- **Worker:** Codex Fixture <codex-fixture@local>
- **Verifier:** Claude Fixture <claude-fixture@local>
- **Dispatch:** serial
- **Open decisions:** none
{mode}

## Objective

Replay a fixture check.

## Deliverables

1. Run the fixture.

## Acceptance criteria

1. Read the fixture receipt.

## Contract test

- **Test file:** `{path_override or path}`
- **Assertions digest:** `{digest}`

## Inputs

- `probe.py` (`inspect_replay`)

## Checks

"""+ "".join("- green: "+s+"\n" for s in checks) + """
## Budget

- **Worker wall-clock:** 5 minutes
- **Verifier wall-clock:** 5 minutes
""")
        git("add","--",str(card),str(path),"probe.py")
        git("commit","--allow-empty","-qm","fixture")
        child_env = dict(env, AUTOMETTA_HOME="/tmp") if protect else env
        if deny_short:
            # Inject a failed short-directory creation without changing permissions on the host.
            shim_dir=work/"fault-bin"
            shim_dir.mkdir(exist_ok=True)
            shim=shim_dir/"python3"
            shim.write_text("#!"+sys.executable+"\n"+"""import os, sys, tempfile
from unittest.mock import patch
if sys.argv[1:3] != ['-I','-']:
    os.execv(sys.executable,[sys.executable,*sys.argv[1:]])
original=tempfile.mkdtemp
def make(*args,**kwargs):
    if kwargs.get('dir') is not None and str(kwargs['dir'])=='/tmp' and kwargs.get('prefix')=='ac-':
        raise PermissionError('fixture denies short directory creation')
    return original(*args,**kwargs)
sys.argv=['-',*sys.argv[3:]]
with patch.object(tempfile,'mkdtemp',make):
    exec(compile(sys.stdin.read(),'<card-test fixture>','exec'),{'__name__':'__main__'})
""")
            shim.chmod(0o700)
            child_env=dict(child_env,PATH=str(shim_dir)+os.pathsep+child_env["PATH"])
        subprocess.run([root/"scripts/card-test.sh",repo,card,"--timeout",str(timeout)],
                       env=child_env,stdout=subprocess.DEVNULL,check=False)
        receipt = json.loads(Path("state/card-tests/90-replay.json").read_text())
        return {v["check"]:v for v in receipt["results"]}

    Path("probe.py").write_text("""import json, os, stat, subprocess, sys, time
from pathlib import Path
def inspect_replay():
    tmp = os.environ['TMPDIR']
    base = Path.cwd().parent
    dep = Path('node_modules')
    info = dict(tmp=tmp, mode=stat.S_IMODE(os.stat(tmp).st_mode), length=len(os.fsencode(tmp)),
                clone=str(Path.cwd()), env={k:os.environ[k] for k in
                ('HOME','XDG_CONFIG_HOME','AUTOMETTA_HOME','PHAT_CONTROLLER_HOME','AI_QUOTA_DIR')},
                real=dep.is_dir() and not dep.is_symlink(),
                files=sorted(p.name for p in dep.iterdir()) if dep.is_dir() else [],
                clean=not subprocess.check_output(['git','status','--porcelain']),
                excluded=Path('.git/info/exclude').is_file() and '/node_modules' in Path('.git/info/exclude').read_text().splitlines())
    with Path(os.environ['FIXTURE_RECEIPTS']).open('a') as stream:
        print(json.dumps(info),file=stream)
    if sys.argv[1] == 'timeout': time.sleep(5)
    return int(sys.argv[1] == 'fail')
raise SystemExit(inspect_replay())
""")
    evidence = work/"observations"
    env["FIXTURE_RECEIPTS"] = str(evidence)
    def samples():
        return [json.loads(line) for line in evidence.read_text().splitlines()]
    results = replay(checks=["python3 probe.py "+k for k in ("pass","fail","timeout")],timeout=2)
    if not evidence.exists():
        raise SystemExit(f"FAIL: 226: observation fixture did not run: {results}")
    observations = samples()
    # The pass runs once, in the seat. The fail and the timeout run in the seat, on the host and in the seat again.
    expect("host-and-seat", len(observations)==7, len(observations))
    expect("T1-fresh", len({v["tmp"] for v in observations})==7, [v["tmp"] for v in observations])
    for v in observations:
        tmp = Path(v["tmp"])
        expect("T1-short", bool(re.fullmatch(r"/tmp/ac-[^/]{8}",v["tmp"])) and v["length"]<=24,v["tmp"])
        expect("T2-private", v["mode"]==0o700 and not tmp.exists(), (v["mode"],str(tmp)))
        long_parent = (work/"long-parent-for-replay").resolve()
        clone = Path(v["clone"])
        expect("T4", clone.is_relative_to(long_parent) and
               all(Path(p).is_relative_to(clone.parent) for p in v["env"].values()) and
               all(not tmp.is_relative_to(Path(v["env"][k])) for k in ("AUTOMETTA_HOME","PHAT_CONTROLLER_HOME")) and
               not tmp.is_relative_to(clone), v)
        expect("D1", not v["real"] and not v["files"], v)
    for prefix, passed in (("check-",None),("sandbox-check-","PASS")):
        expect("T2-outcomes", [results.get(prefix+str(i),{}).get("status") for i in (1,2,3)] ==
               [passed,"FAIL","FAIL"] and "timed out" in results.get(prefix+"3",{}).get("reason",""),prefix)
    expect("T2-outcomes", "check-1" not in results, results.get("check-1"))
    if not work.is_relative_to(Path("/tmp").resolve()):
        rows = replay(protect=True)
    else:
        # Protect the short-root candidate while placing the ordinary clone in the platform temp root.
        parent = Path(subprocess.check_output(["getconf","DARWIN_USER_TEMP_DIR"],text=True).strip()) if sys.platform=="darwin" else Path("/var/tmp")
        with tempfile.TemporaryDirectory(dir=parent) as long_parent:
            original = env["TMPDIR"]
            env["TMPDIR"] = long_parent
            rows = replay(protect=True)
            env["TMPDIR"] = original
    expect("T3", any(r["status"]=="FAIL" and "no short temporary directory outside the repository and controller homes" in r["reason"]
                     for r in rows.values()), rows.get("lint"))
    denied = replay(deny_short=True)
    expect("T3-create", any(r["status"]=="FAIL" and "no short temporary directory outside the repository and controller homes" in r["reason"]
                            for r in denied.values()), denied.get("lint"))
    local = "- **Worktree dependencies:** local-copy"
    for label, mode, message in (("D3",local,"Restore a readable node_modules directory"),
                                  ("D4","- **Worktree dependencies:** unknown","Invalid Worktree dependencies")):
        rows = replay(mode=mode,checks=["true"])
        for k in ("frozen-test","check-1","sandbox-check-1"):
            row=rows.get(k,{})
            expect(label,row.get("status")=="FAIL" and message in row.get("reason",""),(k,row))
        expect("D6",all(rows.get(k,{}).get("status")=="PASS" for k in ("lint","contract-gate","inputs")), rows)
    dep=Path("node_modules")
    dep.mkdir()
    (dep/"package.txt").write_text("fixture")
    evidence.write_text("")
    rows=replay(mode=local,checks=["python3 probe.py pass"])
    expect("D2-receipt", rows.get("sandbox-check-1",{}).get("status")=="PASS" and "check-1" not in rows,rows)
    got=samples()
    expect("D2-copy",len(got)==1 and all(v["real"] and v["files"]==["package.txt"] and v["clean"]
                                          and v["excluded"] for v in got),got)
    expect("D2-source", (dep/"package.txt").read_text()=="fixture" and list(dep.iterdir())==[dep/"package.txt"],"source contents")
    (dep/"invalid").symlink_to("../fixture.txt")
    rows=replay(mode=local,checks=["true"])
    expect("D5",all(rows.get(k,{}).get("status")=="FAIL" and "Unsafe node_modules symlink" in rows[k]["reason"]
                    for k in ("frozen-test","check-1","sandbox-check-1")),rows.get("frozen-test"))
    for label, suffix, executable in [("R1",".sh",False),("R2",".py",False),("R3",".tool",True),("R4",".ts",False)]:
        record=replay(kind=suffix,execute=executable,checks=["false"])["frozen-test"]
        if label=="R4":
            expect(label,record["status"]=="WARN" and record["reason"]==
                   "red.ts has no replay runner (only .sh, .py or an executable file are run); its red proof rests on the card's red Checks",record)
        else:
            expect(label,record["status"]=="PASS" and record["reason"]=="expected red, exit 1",record)
    for path in ("absent.sh","../outside.sh",str(repo/"red.sh")):
        record=replay(path_override=path)["frozen-test"]
        expect("R5",record["status"]=="FAIL" and record["reason"]=="invalid frozen test path: "+path,record)
sys.exit(bool(failed))
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 226 card-test replay'
