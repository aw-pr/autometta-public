#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# The stub requeue command shares its directory with the real recovery policy.
mkdir -p "$tmp/bin/lib"
ln -s "$root/scripts/lib/reassessment.py" "$tmp/bin/lib/reassessment.py"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/300-bulk-repair-markers.md
export HOME="$tmp" TMPDIR="$tmp" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
export AUTOMETTA_ROOT="$root" PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
source "$root/scripts/tick.sh"

export AUTOMETTA_REPAIR_ATTEMPT_CAP=2
subscribers_dir="$AUTOMETTA_HOME/subscribers"
repo="$tmp/repo"
mkdir -p "$subscribers_dir" "$repo/state" "$repo/stage-cards" "$tmp/bin"
printf 'enabled: true\nrepo_path: "%s"\n' "$repo" >"$subscribers_dir/test.yaml"
export calls="$tmp/calls"
cat >"$tmp/bin/requeue-stage.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$2" >>"$calls"
STUB
chmod +x "$tmp/bin/requeue-stage.sh"
script_dir="$tmp/bin"
yaml="$repo/state/state.yaml"
python3 -IB - "$repo" "${1:-mixed}" <<'PY'
import json,sys,pathlib
repo=pathlib.Path(sys.argv[1])
rows=[]
def add(stage,status,marker=None,count=0):
    row=dict(id=stage,status=status,repair_attempts=count)
    if marker: row["stall_marker"]=marker
    rows.append(row)
    if stage not in ("64-terminal","85-absent"):
        (repo/"stage-cards"/(stage+".md")).write_text("# Fixture\n")
if sys.argv[2] in ("mixed","automatic"):
    for i,marker in enumerate(["verifier_content_refusal","dispatch_configuration_fault:worker",
                              "dispatch_configuration_fault:verifier","run_worktree_failed",
                              "dispatch_base_tip_unresolved","card_missing"]):
        for j,status in enumerate(["stalled","failed"]):
            add(f"{50+2*i+j}-terminal",status,marker,1)
    add("62-terminal","stalled","card_missing",2)
    add("63-terminal","failed","dispatch_configuration_fault:fixer")
    add("64-terminal","stalled","verifier_content_refusal")
    claims=repo/"state/repair-claims"
    claims.mkdir()
    (claims/"63-terminal.json").write_text("{}")
elif sys.argv[2]!="controls": sys.exit(2)
add("81-transient","stalled","worker_envelope_missing_after_exit",1)
add("82-unmarked","failed")
add("83-capped","stalled",count=2)
add("84-verdict","verifier_failed")
add("85-absent","failed")
add("86-space","stalled","verifier_content_refusal ")
add("87-suffix","failed","card_missing_x")
add("88-bare","stalled","dispatch_configuration_fault")
(repo/"state/state.yaml").write_text(json.dumps(dict(stages=rows)))
PY
if [[ "${1:-mixed}" == automatic ]]; then
  repair_worktree_available() { echo "$2" >>"$tmp/auto"; return 1; }
  auto_retry_dead_workers "$repo" "$yaml"
  [[ "$(sort "$tmp/auto")" == $'81-transient\n83-capped\n86-space\n88-bare' ]] ||
    { echo "FAIL: 300: automatic retry selection" >&2; exit 1; }
  echo 'PASS: 300 automatic retry'
  exit 0
fi
for helper in repair_worktree_available stage_card_for_id; do
  eval "$(declare -f "$helper" | sed "1s/^$helper/original_$helper/")"
done
repair_worktree_available() {
  echo "$2" >>"$tmp/probes"
  [[ "$2" != 63-terminal ]] || return 1
  original_repair_worktree_available "$@"
}
stage_card_for_id() {
  echo "$2" >>"$tmp/probes"
  original_stage_card_for_id "$@"
}
cp "$yaml" "$tmp/before"
( repair_mode ) >"$tmp/log" 2>&1
state_json "$yaml" >"$tmp/after"
python3 -IB - "$tmp" <<'PY'
import json,sys,pathlib,re
p=pathlib.Path(sys.argv[1])
def check(ok,reason):
    if not ok: sys.exit("FAIL: 300: "+reason)
rows=json.loads((p/"before").read_text())["stages"]
calls=(p/"calls").read_text().splitlines()
log=(p/"log").read_text().splitlines()
eligible=["81-transient","82-unmarked","86-space","87-suffix","88-bare"]
probes=(p/"probes").read_text().splitlines()
for row in rows:
    stage=row["id"]
    if stage.endswith("-terminal"):
        check(stage not in calls,stage+" reached requeue: "+row["stall_marker"])
        check(stage not in probes,stage+" reached worktree or card lookup")
        check(any(stage in line and row["stall_marker"] in line and
                  sum(other["id"] in line for other in rows)==1 and
                  re.search(r"skip|held|hold",line,re.I) for line in log),stage+" missing skip report")
    elif stage in eligible:
        row["repair_attempts"]+=1
    elif stage=="85-absent":
        row["stall_marker"]="card_missing"
check(sorted(calls)==eligible,"wrong requeues "+str(calls))
check(json.loads((p/"after").read_text())["stages"]==rows,"stage or counter drift")
check(any("repair summary:" in line and all(x in line.split() for x in
          ["requeued=5","card_missing=1","capped=1","blocked=0"]) for line in log),"summary")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 300 bulk repair'
