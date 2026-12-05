#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/235a-archived-dispute-metadata.md
python3 - <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

def require(ok, message):
    if not ok:
        sys.exit("FAIL: 235a-archived-dispute-metadata: " + message)

with tempfile.TemporaryDirectory() as tmp:
    receipt = Path(tmp) / "round.json"
    sha = "b" * 40
    header = dict(stage_id="99-sweep", round=3, fixer_identity="Fixture", started_from=sha)
    cmd = dict(command="check a line", observed="observed result")
    repaired = dict(criterion="5", red=cmd, green=cmd, defect_class="punctuation",
                    swept=[dict(member="other line", **cmd)])
    dispute = dict(criterion="2", claim="scope baseline changed", evidence="two different git diffs")
    legacy = dict(header, status="dispute", disputes=[dispute], criteria=[repaired],
                  validation=[dict(command="check " + str(i), observed="result") for i in range(4)],
                  notes=["criterion 5 repaired", "criterion 2 disputed"])
    plan = dict(episode=dict(stage="99-sweep", preserved=sha), failed_criteria=[dict(id=2),dict(id=5)])
    def inspect(data, stale=False):
        raw = json.dumps(data, indent=2) + "\n"
        receipt.write_text(raw)
        os.utime(receipt,(200,200))
        output = subprocess.check_output([sys.executable,"-B","scripts/lib/reassessment.py","fix-envelope",
                                          str(receipt),"3","201" if stale else "199"],input=json.dumps(plan),text=True)
        require(receipt.read_text()==raw,"reader changed original receipt")
        return json.loads(output)
    maximal = {**legacy, "notes": ["x"*4000]*20,
               "validation": [{"command":"x"*4000, "observed":"y"*4000}]*20}
    result=inspect(legacy)
    require(result==legacy,"archived dispute or its evidence lost; status " + str(result.get("status")))
    require(inspect(maximal)==maximal,"valid 20-entry, 4000-character evidence rejected")
    metadata_only = {key:value for key,value in legacy.items() if key!="criteria"}
    require(inspect(metadata_only)==metadata_only,"metadata requires repaired criteria")
    for field in ("notes","validation"):
        require(inspect({k:v for k,v in legacy.items() if k!=field})["status"]=="dispute",field+" incorrectly required")
    for name, data in [
        ("empty notes",{**legacy,"notes":[]}), ("blank note",{**legacy,"notes":[""]}),
        ("oversize note",{**legacy,"notes":["x"*4001]}), ("too many notes",{**legacy,"notes":["x"]*21}),
        ("missing observation",{**legacy,"validation":[{"command":"x"}]}), ("empty validation",{**legacy,"validation":[]}),
        ("oversize observation",{**legacy,"validation":[{**cmd,"observed":"x"*4001}]}),
        ("too many checks",{**legacy,"validation":[cmd]*21}), ("extra command key",{**legacy,"validation":[{**cmd,"extra":1}]}),
        ("unknown metadata",{**legacy,"other":True}), ("missing dispute",{**legacy,"disputes":[]}),
        ("wrong round",{**legacy,"round":2}), ("wrong commit",{**legacy,"started_from":"c"*40}),
    ]:
        require(inspect(data)["status"] in ("missing","refused"),name+" accepted")
    require(inspect(legacy,stale=True)["status"] in ("missing","refused"),"stale receipt accepted")
    fixed=dict(header,status="fixed",criteria=[{**repaired,"criterion":"2"},repaired])
    blocked=dict(header,status="blocked",blocked_reason="tool unavailable")
    for other in (fixed,blocked):
        require(inspect(other)==other,other["status"]+" control failed")
        for field in ("notes","validation"):
            require(inspect({**other,field:legacy[field]})["status"] in ("missing","refused"),
                    other["status"]+" wrongly accepts "+field)
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 235a-archived-dispute-metadata'
