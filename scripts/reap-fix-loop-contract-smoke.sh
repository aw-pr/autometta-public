#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/227-reaper-spares-fix-loop.md
python3 -IB - "$root" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

scripts = Path(sys.argv[1]) / "scripts"
stage = "99-fixture"
branch = "autometta/" + stage
pin = "wip/99-fixture-attempt-1"
failures = []
def expect(case, ok, detail):
    if not ok:
        print(f"FAIL: 227: {case}: {detail}",file=sys.stderr)
        failures.append(case)

def write(path, data):
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_text(json.dumps(data)+"\n")

def scenario(label, *, loop="closed", process=None, envelope=None, action="reap"):
    with tempfile.TemporaryDirectory() as temp:
        home = Path(temp).resolve()
        repo = home/"subscriber"
        tree = home/("subscriber-run-"+stage)
        repo.mkdir()
        state = repo/"state"
        env = dict(os.environ, HOME=str(home),AUTOMETTA_HOME=str(home/"control"),
                   PHAT_CONTROLLER_HOME=str(home/"control"),GIT_CONFIG_GLOBAL=os.devnull,
                   GIT_CONFIG_NOSYSTEM="1",AUTOMETTA_CLAUDE_LIVE_READ="0",AUTOMETTA_CODEX_LIVE_READ="0")
        def call(*args, cwd=repo):
            return subprocess.run(args,cwd=cwd,env=env,capture_output=True,text=True)
        def git(*args,cwd=repo):
            res = call("git","-c","core.hooksPath=/dev/null","-c","user.name=fixture",
                       "-c","user.email=fixture@local",*args,cwd=cwd)
            res.check_returncode()
            return res.stdout.strip()
        git("init","-qb","dev")
        git("commit","--allow-empty","-qm","base")
        git("worktree","add","-qb",branch,str(tree))
        git("commit","--allow-empty","-qm","candidate",cwd=tree)
        tip = git("rev-parse","HEAD",cwd=tree)
        git("branch",pin,tip)
        row=dict(id=stage,status="verifier_failed",base_branch="dev",wip_branch=pin,
                 wip_commit=tip,fix_loop=dict(state=loop))
        sleeper=None
        registry=state/"active-agents"/"fixture.json"
        try:
            if process:
                sleeper=subprocess.Popen(["sleep","120"],env=env)
                if process=="dead":
                    sleeper.terminate()
                    sleeper.wait()
                if process=="row":
                    row["referee_pid"]=sleeper.pid
                else:
                    entry=dict(pid=sleeper.pid,role="referee" if process in ("dead","referee") else "fixer")
                    entry["card_path" if process=="fixer" else "stage_id"] = (
                        f"stage-cards/{stage}.md" if process=="fixer" else stage)
                    write(registry,entry)
            write(state/"state.yaml",dict(version=1,current_stage=None,stages=[row]))
            fixer=state/"fixers"/(stage+".json")
            archive=state/"uat"/stage/"fix"/"3"/"envelope-before-reap.json"
            ref=f"refs/autometta/fixes/{stage}/reaped-3"
            if envelope:
                write(fixer,dict(round=3,stage_id=stage,fixture=True))
                t=int(git("show","-s","--format=%ct",tip))+(10 if envelope!="older" else -10)
                os.utime(fixer,(t,t))
                if envelope=="collected":
                    archive.parent.mkdir(parents=True)
                    archive.with_name("envelope.json").write_bytes(fixer.read_bytes())
                if envelope=="collision":
                    archive.parent.mkdir(parents=True)
                    archive.write_text("earlier evidence")
            held=loop=="open" or process in ("fixer","referee","row")
            why=("open fix loop" if loop=="open" else "live referee" if process=="row" else f"live {process}")
            guard=call(sys.executable,scripts/"lib/repair_activity.py","check-housekeeping",repo,stage)
            expect(label+"-guard",guard.returncode==(3 if held else 0) and (not held or guard.stderr.strip()),guard.stderr)
            if label=="closed":
                dry=call(scripts/"reap-worktrees.sh",repo,"--dry-run")
                pinned=f"reap: {stage}: {branch} is pinned at {tip} on {pin}; safe to reap\n"
                expect("closed-dry",dry.returncode==0 and dry.stdout==pinned+
                       f"reap: {stage}: would reap {tree} (status=verifier_failed)\n" and tree.is_dir(),dry.stdout)
            if action=="reap":
                result=call(scripts/"reap-worktrees.sh",repo)
            else:
                args=["--worktree-only"] if action=="worktree-only" else ["--keep-budget"]
                result=call(scripts/"requeue-stage.sh",*args,repo,stage)
            log=result.stdout+result.stderr
            has_branch=call("git","show-ref","--verify","--quiet","refs/heads/"+branch).returncode==0
            keep=(held and action!="full") or envelope=="collision"
            expect(label+"-tree",tree.is_dir()==keep and has_branch==keep,log)
            if held and action!="full":
                expect(label+"-reason","held for "+why in log and
                       (result.returncode!=0 if action=="worktree-only" else result.returncode==0),log)
            elif not keep:
                expect(label+"-exit",result.returncode==0,log)
            if label=="closed":
                expect("closed-output",result.stdout==pinned+
                       f"reap: {stage}: reaped {tree} (status=verifier_failed)\n",result.stdout)
            if envelope=="fresh":
                actual=call("git","rev-parse","--verify",ref)
                expect(label+"-evidence",archive.is_file() and archive.read_bytes()==fixer.read_bytes()
                       and actual.stdout.strip()==tip and "fixer envelope preserved" in log,log)
            elif envelope=="collision":
                expect(label+"-retained",archive.read_text()=="earlier evidence",log)
            elif envelope:
                expect(label+"-no-extra-copy",not archive.exists() and
                       call("git","rev-parse","--verify",ref).returncode!=0,log)
            if registry.exists() and process:
                expect(label+"-registry", json.loads(registry.read_bytes())==entry,"registry changed")
            elif process and process!="row":
                expect(label+"-registry",False,"registry removed")
        finally:
            if sleeper and sleeper.poll() is None:
                sleeper.terminate()
                sleeper.wait()

scenario("open-loop",loop="open")
scenario("open-loop-direct",loop="open",action="worktree-only")
for role in ("referee","fixer","row","dead"):
    scenario("live-agent-"+role,process=role)
for kind in ("fresh","older","collected","collision"):
    scenario("envelope-"+kind,envelope=kind)
scenario("closed")
scenario("closed-direct",action="worktree-only")
scenario("unchanged-full",loop="open",action="full")
sys.exit(bool(failures))
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 227 reaper fix loop'
