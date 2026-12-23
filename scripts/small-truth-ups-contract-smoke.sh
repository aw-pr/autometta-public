#!/usr/bin/env bash
# Frozen contract for stage card 338. Five small corrections, one case each
# (hook check and prep-usage carry more than one): the usage text, the
# init-host cap prompt, the setup guide's agent-whoami line, the hook check's
# named entries, the Codex backwards-counter times and the budget schema.
# The attach.sh comment is judged by the verifier reading the diff.
#
# Every case runs in a temporary home. Settings files, controller homes and
# budgets are fixtures; nothing real is read or written.
#
# Usage: small-truth-ups-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 338-small-truth-ups: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/338-small-truth-ups.md
cases="usage init-host-prompt init-host-control setup-doc hook-entries hook-absent hook-tolerated hook-no-content prep-times prep-baseline-time budget-schema budget-schema-negative"
if [[ -n "$only" && " $cases " != *" $only "* ]]; then fail "unknown case: $only"; fi
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
fresh_home() {
  local base="$scratch/$1"
  mkdir -p "$base/home" "$base/claude" "$base/codex" "$base/controller"
  export HOME="$base/home" CLAUDE_CONFIG_DIR="$base/claude" CODEX_HOME="$base/codex"
  export AUTOMETTA_HOME="$base/controller" PHAT_CONTROLLER_HOME="$base/controller"
  export AUTOMETTA_ROOT="$root" PYTHONDONTWRITEBYTECODE=1 AUTOMETTA_NOTIFY=0
  unset AUTOMETTA_HOST_TOKEN_CAP
  case_dir="$base"
}

# 1. Usage text names the wake verbs the launcher already passes through.
if run_case usage; then
  fresh_home usage
  text="$("$root/bin/autometta" --help 2>&1)" || fail "usage: --help exited non-zero"
  wake_lines="$(printf '%s\n' "$text" | grep -E '^[[:space:]]+autometta wake ' || true)"
  [[ -n "$wake_lines" ]] || fail "usage: no 'autometta wake' line in the usage text"
  for verb in enable disable status acknowledge renew release limits; do
    [[ "$wake_lines" == *"$verb"* ]] || fail "usage: the wake usage does not name '$verb'"
  done
  "$root/bin/autometta" wake limits | jq -e '.in_force and .defaults and .allowed' >/dev/null \
    || fail "usage: wake limits does not print the bounds in force"
  printf 'PASS usage\n'
fi

# 2 and 3. init-host asks for the daily cap only when it will use the answer.
init_host_under_pty() {
  # $1 = case dir with a controller home already prepared; $2 = answer to send.
  python3 - "$root" "$1" "$2" <<'PY'
import os, pty, select, sys, time
root, base, answer = sys.argv[1:]
bindir = os.path.join(base, "bin")
os.makedirs(bindir, exist_ok=True)
for name in ("codex", "claude", "op", "op-fetch", "agent-whoami"):
    path = os.path.join(bindir, name)
    with open(path, "w") as stub:
        stub.write("#!/bin/sh\nexit 0\n")
    os.chmod(path, 0o755)
env = dict(os.environ, PATH=bindir + os.pathsep + os.environ["PATH"])
env.pop("AUTOMETTA_HOST_TOKEN_CAP", None)
pid, fd = pty.fork()
if pid == 0:
    os.execvpe("bash", ["bash", os.path.join(root, "scripts/init-host.sh")], env)
seen, answered, deadline = b"", False, time.time() + 90
while time.time() < deadline:
    ready, _, _ = select.select([fd], [], [], 1)
    if ready:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        seen += chunk
        if b"Daily token cap per repo" in seen and not answered:
            answered = True
            os.write(fd, (answer + "\n").encode())
_, status = os.waitpid(pid, 0)
open(os.path.join(base, "pty.out"), "wb").write(seen)
open(os.path.join(base, "pty.prompted"), "w").write("yes" if answered else "no")
open(os.path.join(base, "pty.status"), "w").write(str(os.waitstatus_to_exitcode(status)))
PY
}

if run_case init-host-prompt; then
  fresh_home init-host-prompt
  printf 'version: 1\nautometta_root: "%s"\ntoken_cap_total: 4242\n' "$root" > "$AUTOMETTA_HOME/config.yaml"
  init_host_under_pty "$case_dir" 7777
  [[ "$(cat "$case_dir/pty.status")" == 0 ]] || fail "init-host-prompt: init-host exited $(cat "$case_dir/pty.status")"
  [[ "$(cat "$case_dir/pty.prompted")" == no ]] \
    || fail "init-host-prompt: it asked for a cap although config.yaml already holds token_cap_total"
  grep -Eq '^token_cap_total:[[:space:]]*4242$' "$AUTOMETTA_HOME/config.yaml" \
    || fail "init-host-prompt: the existing token_cap_total was changed"
  printf 'PASS init-host-prompt\n'
fi

if run_case init-host-control; then
  fresh_home init-host-control
  printf 'version: 1\nautometta_root: "%s"\n' "$root" > "$AUTOMETTA_HOME/config.yaml"
  init_host_under_pty "$case_dir" 7777
  [[ "$(cat "$case_dir/pty.prompted")" == yes ]] || fail "init-host-control: no prompt when config.yaml lacks token_cap_total"
  grep -Eq '^token_cap_total:[[:space:]]*7777$' "$AUTOMETTA_HOME/config.yaml" \
    || fail "init-host-control: the answer was not written to config.yaml"
  rm -f "$AUTOMETTA_HOME/config.yaml"
  init_host_under_pty "$case_dir" 8888
  [[ "$(cat "$case_dir/pty.prompted")" == yes ]] || fail "init-host-control: no prompt on a fresh host"
  grep -Eq '^token_cap_total:[[:space:]]*8888$' "$AUTOMETTA_HOME/config.yaml" \
    || fail "init-host-control: the answer was not written to a new config.yaml"
  printf 'PASS init-host-control\n'
fi

# 4. The setup guide names who really runs agent-whoami, and not tick.sh.
if run_case setup-doc; then
  bullet="$(grep -E '^- `agent-whoami`' "$root/docs/setup.md" || true)"
  [[ -n "$bullet" ]] || fail "setup-doc: no agent-whoami bullet in docs/setup.md"
  [[ "$bullet" != *tick.sh* ]] || fail "setup-doc: the agent-whoami bullet still names tick.sh"
  callers="$(cd "$root/scripts" && grep -lE '\$\((AGENT_WHOAMI= )?agent-whoami' ./*.sh | sed 's|^\./||' | grep -v 'smoke' | sort)"
  [[ "$callers" == *spawn-verifier-panel.sh* && "$callers" == *facts-backfill.sh* ]] \
    || fail "setup-doc: caller scan found no spawn-verifier-panel.sh or facts-backfill.sh"
  while IFS= read -r caller; do
    [[ -z "$caller" ]] && continue
    [[ "$bullet" == *"$caller"* ]] || fail "setup-doc: the agent-whoami bullet does not name $caller"
  done <<<"$callers"
  printf 'PASS setup-doc\n'
fi

# 5 to 8. The hook check names the managed entries that differ.
hook_case() {
  fresh_home "$1"
  python3 - "$root/scripts/install-escalation-hook.sh" "$1" <<'PY'
import copy, json, os, subprocess, sys
from pathlib import Path

installer, case = sys.argv[1:]
paths = {"claude": Path(os.environ["CLAUDE_CONFIG_DIR"]) / "settings.json",
         "codex": Path(os.environ["CODEX_HOME"]) / "hooks.json"}
OTHER = {"type": "command", "command": "other-tool --token CANARYONE"}

def fail(reason):
    sys.exit(f"FAIL: 338-small-truth-ups: {case}: {reason}")

def check(family):
    run = subprocess.run([installer, "--check", "--family", family], capture_output=True, text=True)
    lines = run.stdout.splitlines()
    return run.returncode, lines, run.stdout + run.stderr

def named(lines):
    return sorted(line for line in lines if line.startswith("  "))

def install(family):
    subprocess.run([installer, "--family", family], check=True, stdout=subprocess.DEVNULL)

def write(path, data):
    path.write_text(json.dumps(data))

def mutate(family, name, hooks):
    stop_last = "wake wait" if family == "claude" else "wake hook"
    if name == "missing":
        hooks["SessionEnd"].pop(); return {"  missing: SessionEnd wake hook"}
    if name == "duplicate":
        hooks["PostToolUse"].append(copy.deepcopy(hooks["PostToolUse"][0])); return {"  unexpected: PostToolUse escalation reader"}
    if name == "timeout":
        hooks["Stop"][-1]["hooks"][0]["timeout"] = 1; return {f"  changed: Stop {stop_last}"}
    if name == "matcher":
        hooks["SessionStart"][0]["matcher"] = "restricted"; return {"  changed: SessionStart escalation reader"}
    if name == "mixed":
        hooks["PostToolUse"][0]["hooks"].append(dict(OTHER)); return {"  changed: PostToolUse escalation reader"}
    if name == "command":
        hooks["SessionStart"][0]["hooks"][0]["command"] += " --wrong CANARYTWO"; return {"  changed: SessionStart escalation reader"}
    if name == "marker":
        hooks["PreToolUse"] = [{"hooks": [{"type": "command", "command": "other scripts/wakeups.sh"}]}]
        return {"  unexpected: PreToolUse wake command"}
    if name == "extra":
        hooks["PreToolUse"] = [copy.deepcopy(hooks["SessionStart"][0])]; return {"  unexpected: PreToolUse escalation reader"}
    if name == "two events":
        hooks["Stop"][-1]["hooks"][0]["timeout"] = 1
        hooks["SessionStart"][0]["matcher"] = "restricted"
        return {f"  changed: Stop {stop_last}", "  changed: SessionStart escalation reader"}
    if name == "swap":
        hooks["SessionStart"].reverse(); return {"  reordered: SessionStart"}
    if name == "async":
        hooks["Stop"][-1]["hooks"][0]["asyncRewake"] = False; return {"  changed: Stop wake wait"}
    if name == "merge":
        hooks["Stop"][0]["hooks"].extend(hooks["Stop"].pop()["hooks"])
        return {"  changed: Stop wake hook", "  changed: Stop wake wait"}
    raise SystemExit(name)

COMMON = ["missing", "duplicate", "timeout", "matcher", "mixed", "command", "marker", "extra", "two events"]
CLAUDE_ONLY = ["swap", "async", "merge"]
EXPECTED_ABSENT = {"claude": ["  missing: SessionStart escalation reader", "  missing: SessionStart wake wait",
                              "  missing: UserPromptSubmit escalation reader", "  missing: UserPromptSubmit wake wait",
                              "  missing: PostToolUse escalation reader", "  missing: Stop wake hook",
                              "  missing: Stop wake wait", "  missing: SessionEnd wake hook"],
                   "codex": ["  missing: SessionStart escalation reader", "  missing: UserPromptSubmit escalation reader",
                             "  missing: PostToolUse escalation reader", "  missing: Stop wake hook",
                             "  missing: SessionEnd wake hook"]}

for family, path in paths.items():
    if case == "hook-absent":
        rc, lines, _ = check(family)
        if path.exists():
            fail("the check created a settings file")
        if rc != 1 or f"missing or stale: {family} escalation hooks" not in "\n".join(lines):
            fail(f"{family}: absent file did not report missing or stale (exit {rc})")
        if named(lines) != sorted(EXPECTED_ABSENT[family]):
            fail(f"{family}: absent file named {named(lines)}")
        continue
    install(family)
    rc, lines, _ = check(family)
    if rc != 0 or lines != [f"installed: {family} escalation hooks in {path}"]:
        fail(f"{family}: a fresh install did not print exactly one installed line: {lines}")
    installed = json.loads(path.read_text())
    if case == "hook-tolerated":
        data = copy.deepcopy(installed)
        data["hooks"]["SessionStart"].append({"hooks": [dict(OTHER)]})
        write(path, data)
        rc, lines, _ = check(family)
        if rc != 0 or named(lines):
            fail(f"{family}: an unrelated group after the managed ones was reported: {lines}")
    elif case == "hook-no-content":
        data = copy.deepcopy(installed)
        data["hooks"]["SessionStart"].insert(0, {"hooks": [dict(OTHER)]})
        data["hooks"]["SessionStart"][1]["hooks"][0]["command"] += " --wrong CANARYTWO"
        write(path, data)
        rc, lines, output = check(family)
        if rc != 1 or named(lines) != ["  changed: SessionStart escalation reader"]:
            fail(f"{family}: expected the one changed entry, got {named(lines)} (exit {rc})")
        if "CANARY" in output or "other-tool" in output or "--wrong" in output:
            fail(f"{family}: the check printed settings content")
    else:
        names = COMMON + (CLAUDE_ONLY if family == "claude" else [])
        for name in names:
            data = copy.deepcopy(installed)
            want = mutate(family, name, data["hooks"])
            write(path, data)
            rc, lines, _ = check(family)
            if rc != 1 or f"missing or stale: {family} escalation hooks in {path}" not in lines:
                fail(f"{family}: {name}: status line changed or exit {rc}")
            if named(lines) != sorted(want):
                fail(f"{family}: {name}: named {named(lines)}, wanted {sorted(want)}")
            if name == "two events" and any("UserPromptSubmit" in line for line in lines):
                fail(f"{family}: an untouched event was named")
            write(path, installed)
PY
}
if run_case hook-entries; then hook_case hook-entries; printf 'PASS hook-entries\n'; fi
if run_case hook-absent; then hook_case hook-absent; printf 'PASS hook-absent\n'; fi
if run_case hook-tolerated; then hook_case hook-tolerated; printf 'PASS hook-tolerated\n'; fi
if run_case hook-no-content; then hook_case hook-no-content; printf 'PASS hook-no-content\n'; fi

# 9 and 10. The backwards Codex counter names the two samples that bound it.
prep_case() {
  fresh_home "$1"
  python3 - "$root" "$case_dir" "$1" <<'PY'
import json, os, re, subprocess, sys
root, base, case = sys.argv[1:]

def fail(reason):
    sys.exit(f"FAIL: 338-small-truth-ups: {case}: {reason}")

def sample(at, inp, cached, out):
    return json.dumps({"type": "event_msg", "timestamp": at, "payload": {"type": "token_count", "info": {
        "total_token_usage": {"input_tokens": inp, "cached_input_tokens": cached, "output_tokens": out,
                              "total_tokens": inp + out}}}})

head = [json.dumps({"type": "session_meta", "timestamp": "2026-11-24T22:00:00Z", "payload": {"id": "example"}}),
        json.dumps({"type": "turn_context", "timestamp": "2026-11-24T22:00:01Z", "payload": {"model": "gpt-6.2-sol"}}),
        sample("2026-11-24T23:59:59Z", 100, 90, 10)]
if case == "prep-times":
    body = [sample("2026-11-25T00:01:00Z", 210, 190, 15), sample("2026-11-25T00:02:30Z", 150, 100, 12)]
    want = ["2026-11-25T00:01:00Z", "2026-11-25T00:02:30Z"]
    outside = "2026-11-24T23:59:59Z"
else:
    body = [sample("2026-11-25T00:01:00Z", 80, 70, 8)]
    want = ["2026-11-24T23:59:59Z", "2026-11-25T00:01:00Z"]
    outside = None
source = os.path.join(base, "codex-transcript.jsonl")
open(source, "w").write("\n".join(head + body) + "\n")
run = subprocess.run([os.path.join(root, "bin/autometta"), "prep-usage", "--since", "2026-11-25T00:00:00Z",
                      "--until", "2026-11-25T00:05:00Z", "--source", "preparation", "codex", source],
                     capture_output=True, text=True)
if run.returncode != 1:
    fail(f"exit {run.returncode}, wanted 1 for an incomplete receipt")
receipt = json.loads(run.stdout)
if receipt["complete"] is not False:
    fail("the receipt claims to be complete")
if case == "prep-times" and receipt["totals"]["known_subtotal"]["total_tokens"] != 115:
    fail("the known subtotal changed")
found = [d for d in receipt["diagnostics"] if "Codex cumulative usage went backwards" in d]
if len(found) != 1:
    fail(f"expected one backwards diagnostic, got {receipt['diagnostics']}")
stamp = r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"
bounds = re.search(rf"Codex cumulative usage went backwards between ({stamp}) and ({stamp})(?!\S)", found[0])
if bounds is None:
    fail(f"the diagnostic lacks 'between <T1> and <T2>' with YYYY-MM-DDTHH:MM:SSZ stamps: {found[0]}")
if list(bounds.groups()) != want:
    fail(f"the diagnostic names {list(bounds.groups())}, wanted {want} in that order: {found[0]}")
if outside and outside in found[0]:
    fail(f"the diagnostic names the pre-interval sample {outside}")
PY
}
if run_case prep-times; then prep_case prep-times; printf 'PASS prep-times\n'; fi
if run_case prep-baseline-time; then prep_case prep-baseline-time; printf 'PASS prep-baseline-time\n'; fi

# 11 and 12. schemas/budget.json accepts a budget the runtime wrote.
budget_fixture() {
  # Build a budget with the runtime's own writers: the seed subscribe-repo.sh
  # writes, a dispatch charge from costlog_append, a pause from tick.sh.
  fresh_home "$1"
  local repo="$case_dir/repo" wd="$case_dir/wd" sessions="$case_dir/sessions"
  mkdir -p "$repo/state/logs" "$wd" "$sessions"
  awk '/^[[:space:]]*cat > "\$budget_file" <<.JSON.$/{p=1; next} p && /^JSON$/{exit} p' "$root/scripts/subscribe-repo.sh" \
    > "$repo/state/budget.json"
  jq -e 'has("clock_tick_cap")' "$repo/state/budget.json" >/dev/null || fail "$1: could not read the seed budget"
  printf '%s\n' "{\"timestamp\":\"2026-08-25T00:00:00Z\",\"type\":\"session_meta\",\"payload\":{\"timestamp\":\"2026-08-25T00:00:00Z\",\"cwd\":\"$wd\"}}" \
    '{"timestamp":"2026-08-25T00:05:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1200,"cached_input_tokens":900,"output_tokens":300,"total_tokens":1500}}}}' \
    > "$sessions/worker.jsonl"
  printf 'tokens used\n1\n' > "$repo/state/logs/worker.log"
  awk 'index($0,"record_pause_window() {")==1{p=1} p{print} p&&$0=="}"{exit}' "$root/scripts/tick.sh" > "$case_dir/pause.sh"
  AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$sessions" bash -c '
    source "$1/scripts/cost-log.sh"; source "$3/pause.sh"
    costlog_append "$2" 00-fixture worker "GPT-5.6 Sol <gpt-5-6-sol@local>" "$2/state/logs/worker.log" 5 pass "$4" 0 fixture-dispatch >/dev/null 2>&1
    record_pause_window "$2" 1000 2000 "fixture limit"
  ' _ "$root" "$repo" "$case_dir" "$wd"
  jq -e '(.dispatch_charges | has("fixture-dispatch")) and (.pause_windows | length == 1)' "$repo/state/budget.json" >/dev/null \
    || fail "$1: the runtime writers did not produce a dispatch charge and a pause window"
  budget_file="$repo/state/budget.json"
}
validate_budget() {
  # $1 = budget file. Prints each schema error; empty output means valid.
  python3 - "$root/schemas/budget.json" "$1" <<'PY'
import json, sys
schema, data = (json.load(open(path)) for path in sys.argv[1:])
KINDS = {"object": dict, "array": list, "string": str, "boolean": bool, "null": type(None)}

def kind_ok(value, kind):
    if kind == "integer":
        return isinstance(value, int) and not isinstance(value, bool)
    if kind == "number":
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    return isinstance(value, KINDS[kind])

def walk(value, node, where, errors):
    if "$ref" in node:
        node = schema["$defs"][node["$ref"].rsplit("/", 1)[1]]
    if "anyOf" in node:
        trial = [[] for _ in node["anyOf"]]
        for branch, bucket in zip(node["anyOf"], trial):
            walk(value, branch, where, bucket)
        if all(trial):
            errors.append(f"{where}: no anyOf branch accepts it")
        return
    kinds = node.get("type")
    if kinds is not None:
        kinds = kinds if isinstance(kinds, list) else [kinds]
        if not any(kind_ok(value, k) for k in kinds):
            errors.append(f"{where}: wrong type")
            return
    if "enum" in node and value not in node["enum"]:
        errors.append(f"{where}: not in enum")
    if "minimum" in node and isinstance(value, (int, float)) and not isinstance(value, bool) and value < node["minimum"]:
        errors.append(f"{where}: below minimum")
    if isinstance(value, dict):
        for key in node.get("required", []):
            if key not in value:
                errors.append(f"{where}: missing {key}")
        props = node.get("properties", {})
        for key, item in value.items():
            if key in props:
                walk(item, props[key], f"{where}.{key}", errors)
            elif node.get("additionalProperties") is False:
                errors.append(f"{where}: {key} is not declared")
            elif isinstance(node.get("additionalProperties"), dict):
                walk(item, node["additionalProperties"], f"{where}.{key}", errors)
    if isinstance(value, list) and "items" in node:
        for index, item in enumerate(value):
            walk(item, node["items"], f"{where}[{index}]", errors)

errors = []
walk(data, schema, "budget", errors)
print("\n".join(errors))
PY
}

if run_case budget-schema; then
  budget_fixture budget-schema
  errors="$(validate_budget "$budget_file")"
  [[ -z "$errors" ]] || fail "budget-schema: the schema refuses a budget the runtime wrote: $errors"
  for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null || true)/libexec/bin/python3"; do
    if "$candidate" -c 'import jsonschema' >/dev/null 2>&1; then
      "$candidate" - "$root/schemas/budget.json" "$budget_file" <<'PY' || fail "budget-schema: jsonschema refuses the runtime budget"
import json, sys
from jsonschema import Draft202012Validator
schema, data = (json.load(open(path)) for path in sys.argv[1:])
errors = [e.message for e in Draft202012Validator(schema).iter_errors(data)]
sys.exit("\n".join(errors) if errors else 0)
PY
      break
    fi
  done
  printf 'PASS budget-schema\n'
fi

if run_case budget-schema-negative; then
  budget_fixture budget-schema-negative
  for mutation in \
    '.pause_windows[0].started_at = "soon"' \
    '.pause_windows[0].reason = 7' \
    'del(.pause_windows[0].reason)' \
    'del(.pause_windows[0].until)' \
    'del(.pause_windows[0].started_at)' \
    '.pause_windows = {}' \
    '.dispatch_charges = []' \
    '.dispatch_charges["fixture-dispatch"] = "paid"' \
    '.dispatch_charges["fixture-dispatch"].total_tokens = -1'; do
    jq "$mutation" "$budget_file" > "$case_dir/mutant.json"
    [[ -n "$(validate_budget "$case_dir/mutant.json")" ]] || fail "budget-schema-negative: the schema accepts the corrupt budget made by: $mutation"
  done
  printf 'PASS budget-schema-negative\n'
fi
# AUTOMETTA-CONTRACT-END
[[ -n "$only" ]] || printf 'PASS: 338-small-truth-ups: seven corrections hold\n'
