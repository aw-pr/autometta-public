#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/289-requeue-handoff-guidance.md
python3 -IB - "$root" <<'PY'
from pathlib import Path
import re
import sys

guide = (Path(sys.argv[1]) / "skills/autometta-requeue/SKILL.md").read_text()
start = guide.index("## Procedure")
end = guide.index("## Before re-queuing a verifier FAIL", start)
procedure = guide[start:end]
repair = guide[end:guide.index("## Related unhalt-only case", end)]
first_command = procedure.index("requeue-stage.sh <repo-root> <stage-id>")
normalise = lambda value: " ".join(value.lower().replace("**", "").replace("`", "").split())
before_command = normalise(procedure[:first_command])
body = normalise(procedure)
repair = normalise(repair)


def need(condition, detail):
    if not condition:
        sys.exit(f"FAIL: 289-requeue-handoff-guidance: {detail}")


need(re.search(r"(commit|committed).{0,140}(re-brief|rebrief).{0,160}base branch", before_command)
     and re.search(r"pairing", before_command)
     and re.search(r"before.{0,80}(requeue|re-queue|dispatch)", before_command),
     "procedure lacks a committed re-brief and pairing step before requeue")
need("dispatch_base_tip" in body and "reassess" in body, "reassessment provenance rationale missing")
need(not re.search(r"after running it:.{0,160}append the re-brief", body),
     "post-requeue instructions still defer the re-brief")
need(re.search(r"(scheduled|launchd) tick", body) and re.search(r"(detach|separate session)", body)
     and "process group" in body and re.search(r"disown.{0,130}(alone|insufficient)", body),
     "tick guidance lacks process group survival")
need(re.search(r"worker.{0,80}(exit|complete)", body) and "final envelope" in body
     and re.search(r"(interim|passing test).{0,110}(not enough|insufficient|does not)", body)
     and re.search(r"(hash|checksum).{0,100}(before|prior).{0,80}(rehears|measur)", body),
     "rehearsal guidance lacks final handoff and source binding")
need(re.search(r"(hash|checksum).{0,180}(compare|check|match|verify).{0,80}after", body),
     "remeasure the source after rehearsal")
need("state/.tick.lock" in repair and "requeue-stage.sh" in repair and "--keep-budget" in normalise(guide),
     "existing lock, repair or budget guidance disappeared")
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 289 requeue handoff guidance'
