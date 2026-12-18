#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/303-shared-recovery-default.md
export HOME="$tmp" TMPDIR="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_ROOT="$root" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
source "$root/scripts/tick.sh"

card="$tmp/card.md"
mode="${1:-retry}"
if [[ "$mode" == lookup ]]; then
  script_dir="$tmp/scripts"
  mkdir -p "$script_dir/lib"
  cat >"$script_dir/lib/reassessment.py" <<'STUB'
import os,sys
if sys.argv[1:] != ["recovery-default"]: sys.exit(2)
print(os.environ["ANSWER"])
sys.exit(int(os.environ["RESULT"]))
STUB
  probe() {
    export ANSWER="$1" RESULT="$2"
    local got=no
    if recovery_attempt_available "$3"; then got=yes; fi
    [[ "$got" == "$4" ]] || { echo "FAIL: 303: $5 expected $4 got $got" >&2; exit 1; }
  }
  echo '# Legacy' >"$card"
  probe 10 1 "$card" no 'failed lookup'
  probe invalid 0 "$card" no 'invalid lookup'
  probe 10 1 "$tmp/missing" yes 'missing file'
  printf -- '- **Recovery attempts:** 2\n' >"$card"
  probe 10 1 "$card" yes 'explicit cap'
  printf -- '- **Recovery attempt:** 4\n' >"$card"
  probe 5 0 "$card" yes 'injected five'
  probe 4 0 "$card" no 'injected four'
  [[ "$(python3 "$root/scripts/lib/reassessment.py" recovery-default)" == 10 ]] ||
    { echo 'FAIL: 303: real recovery-default' >&2; exit 1; }
elif [[ "$mode" == retry ]]; then
  for n in 10 9 3; do
    printf -- '- **Recovery attempt:** %s\n' "$n" >"$card"
    allowed=no
    if recovery_attempt_available "$card"; then allowed=yes; fi
    expected=yes
    if [[ "$n" == 10 ]]; then expected=no; fi
    [[ "$allowed" == "$expected" ]] || { echo "FAIL: 303: retry at $n expected $expected" >&2; exit 1; }
  done
else
python3 -IB - "$root/scripts/lib" "$tmp" "$mode" <<'PY'
import json,sys,subprocess
from pathlib import Path
lib,folder,mode=sys.argv[1:]
sys.path.insert(0,lib)
import reassessment as r
repo=Path(folder).resolve()
card=repo/"card.md"
stage="99-example"
evidence="state/uat/99-example/index.md"
(repo/evidence).parent.mkdir(parents=True)
(repo/evidence).write_text("fixture evidence")
base,wip,candidate=("a"*40,"b"*40,"c"*40)
row=dict(id=stage,status="stalled",started_at="2026-01-01T00:00:00Z",
         verifier_attempts=1,wip_commit=wip,wip_branch="wip/example",dispatch_base_tip=base)
state=dict(stages=[row])
(repo/"state/state.yaml").write_text(json.dumps(state))
def check(ok,reason):
    if not ok: sys.exit("FAIL: 303: "+reason)
def metadata(attempt,cap):
    return "# Fixture\n\n## Metadata\n\n"+"".join(
        f"- **{name}:** {value}\n" for name,value in
        [("Recovery attempts",cap),("Recovery attempt",attempt)] if value is not None)
def plan(attempt,cap,expected):
    card.write_text(metadata(attempt,cap))
    data=json.loads(subprocess.check_output([sys.executable,"-B",r.__file__,"plan",repo,stage,card,repo/"unused","3"]))
    actual=[data[k] for k in ("implementation_attempt","implementation_cap","verifier_cap","verifier_attempts_left")]
    check(actual==expected,f"plan {actual} expected {expected}")
def decision(used,cap,allow):
    previous=metadata(used,cap)
    card.write_text(metadata(used+1,cap))
    def history(root,*args):
        replies={("rev-parse",sha+"^{commit}"):sha.encode() for sha in (base,wip,candidate)}
        replies.update({
            ("rev-parse","refs/heads/wip/example"):wip.encode(),
            ("merge-base","--is-ancestor",base,wip):b"",
            ("diff","--no-renames","--name-only","-z",wip,candidate):b"output\0",
            ("show",base+":card.md"):previous.encode(),
            ("show","-s","--format=%ct",wip):b"1800000000",
            ("show","-s","--format=%P",candidate):wip.encode()})
        if args not in replies: sys.exit(f"FAIL: 303: unsupported Git fixture request {args!r}, review fixture coverage")
        return replies[args]
    r.git=history
    r.declared_contract_tests=lambda *args:set()
    archive=r.receipt_path(repo,stage,row)
    binding=r.episode(repo,stage,row,archive)
    request=dict(episode=binding,route="repair",diagnosis="fixture",evidence=evidence,candidate=candidate)
    try:
        record=r.validate_decision(repo,stage,card,state,row,request,binding,archive)
    except ValueError as exc:
        check(not allow and str(exc)=="implementation attempt cap reached",f"repair after {used}: {exc}")
    else:
        check(allow and record["implementation_attempt"]==used+1,f"wrong repair result after {used}")
if mode=="controls":
    plan(2,3,[2,3,3,2])
    for attempt,cap,left in [(None,None,9),(3,None,7),(2,3,1)]:
        check(r.fixer_round_limit(metadata(attempt,cap))==left,f"expected {left} fix rounds")
    decision(2,3,True)
    decision(3,3,False)
    decision(10,None,False)
elif mode=="plan": plan(None,None,[1,10,3,2])
elif mode=="decision":
    decision(3,None,True)
    decision(9,None,True)
else: sys.exit(2)
PY
fi
# AUTOMETTA-CONTRACT-END
echo "PASS: 303 $mode"
