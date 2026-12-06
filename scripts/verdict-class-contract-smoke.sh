#!/usr/bin/env bash
# Frozen contract for stage card 198: a FAIL verdict names its failure class,
# its defect class and what it breaks. Schemas, the prompt, the recovery-plan
# output and the recovery report all carry the fields, and every verdict
# recorded before them stays valid.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
tmp="$(cd "$tmp" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: 198-verdict-failure-class: %s\n' "$1" >&2; exit 1; }

py=""
for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null || true)/libexec/bin/python3"; do
  if "$candidate" -c 'import jsonschema' >/dev/null 2>&1; then py="$candidate"; break; fi
done
[[ -n "$py" ]] || fail "environment: no python with jsonschema (try PATH=\"\$(brew --prefix jupyterlab)/libexec/bin:\$PATH\")"
command -v yq >/dev/null 2>&1 || fail "environment: yq is required by the recovery-plan helper"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/198-verdict-failure-class.md
cat >"$tmp/schema_points.py" <<'PY'
import copy
import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator

root = Path(sys.argv[1])
verifier_schema = json.loads((root / "schemas/verifier.json").read_text())
panel_schema = json.loads((root / "schemas/verifier-panel.json").read_text())


def die(message):
    print(message)
    raise SystemExit(1)


def errors(schema, doc):
    return list(Draft202012Validator(schema).iter_errors(doc))


def accepts(label, schema, doc):
    found = errors(schema, doc)
    if found:
        die(f"{label}: rejected: {found[0].message}")


def rejects_at(label, schema, doc, key):
    found = errors(schema, doc)
    if not found:
        die(f"{label}: accepted")
    stray = [e for e in found if not e.absolute_path or e.absolute_path[-1] != key]
    if stray:
        die(f"{label}: rejected for the wrong reason ({stray[0].message})")


def artefact(criteria, overall="FAIL"):
    return {
        "stage_id": "198-verdict-failure-class",
        "verifier_identity": "Fixture <fixture@local>",
        "verifier_invocation": "fixture",
        "ran_at": "2026-11-30T10:00:00Z",
        "criteria": criteria,
        "additional_findings": "",
        "overall": overall,
    }


def panel(criteria):
    doc = artefact(criteria)
    doc["panellists"] = [
        {"id": 0, "identity": "Fixture A <a@local>", "artefact_path": "state/verifiers/a.json", "overall": "FAIL"},
        {"id": 1, "identity": "Fixture B <b@local>", "artefact_path": "state/verifiers/b.json", "overall": "FAIL"},
        {"id": 2, "identity": "Fixture C <c@local>", "artefact_path": None, "overall": None},
    ]
    doc["quorum"] = {"required": 2, "achieved": 2}
    return doc


classed = {
    "id": 1, "name": "Traversal is refused", "verdict": "FAIL", "evidence": "scripts/example.sh:10",
    "failure_class": "implementation",
    "defect_class": "path traversal through any symlinked ancestor",
    "breaks": "Acceptance criterion 1",
}
legacy = {key: classed[key] for key in ("id", "name", "verdict", "evidence")}
passing = {"id": 2, "name": "Docs agree", "verdict": "PASS", "evidence": "docs/verification.md:1"}

# (a) the fields are accepted, and their absence still is.
accepts("(a) classed FAIL criterion", verifier_schema, artefact([classed, passing]))
accepts("(a) legacy FAIL criterion", verifier_schema, artefact([legacy, passing]))
for name in ("implementation", "oracle", "card", "environment"):
    accepts(f"(a) failure_class {name}", verifier_schema, artefact([{**classed, "failure_class": name}]))
accepts("(a) one field alone", verifier_schema, artefact([{**legacy, "breaks": "Constraint: no network"}]))

# (b) the values are closed and non-empty, and the item stays closed.
for bad in ("implementaton", "", "Implementation", "unclassified", "defect"):
    rejects_at(f"(b) failure_class {bad!r}", verifier_schema,
               artefact([{**classed, "failure_class": bad}]), "failure_class")
rejects_at("(b) empty defect_class", verifier_schema, artefact([{**classed, "defect_class": ""}]), "defect_class")
rejects_at("(b) empty breaks", verifier_schema, artefact([{**classed, "breaks": ""}]), "breaks")
if not errors(verifier_schema, artefact([{**classed, "severity": "high"}])):
    die("(b) an unknown criterion key is accepted: the item must stay closed")
required = verifier_schema["properties"]["criteria"]["items"]["required"]
if sorted(required) != ["evidence", "id", "name", "verdict"]:
    die(f"(b) the required keys of a criterion changed: {required}")

# (c) the panel schema carries them through.
accepts("(c) panel with classed criteria", panel_schema, panel([classed, passing]))
accepts("(c) panel with legacy criteria", panel_schema, panel([legacy, passing]))
accepts("(c) panel with no criteria", panel_schema, panel([]))
rejects_at("(c) panel failure_class", panel_schema, panel([{**classed, "failure_class": "other"}]), "failure_class")
rejects_at("(c) panel empty defect_class", panel_schema, panel([{**classed, "defect_class": ""}]), "defect_class")
rejects_at("(c) panel empty breaks", panel_schema, panel([{**classed, "breaks": ""}]), "breaks")

# (g) a verdict whose criteria all read PASS under overall FAIL, the shape of
# 193 attempts 1 and 2, is valid alongside synthetic verdicts with classed and legacy criteria.
all_pass_fail = artefact([
    {"id": 1, "name": "Receipts are written", "verdict": "PASS", "evidence": "scripts/x.sh:1"},
    {"id": 2, "name": "Lessons are listed", "verdict": "PASS", "evidence": "scripts/y.sh:2"},
], overall="FAIL")
all_pass_fail["additional_findings"] = "Constraint breached: the frozen block moved."
accepts("(g) all-PASS criteria under overall FAIL", verifier_schema, all_pass_fail)
fixture_root = Path(sys.argv[2]) / "verdict-corpus"
corpus = {
    "state/verifiers/classed.json": artefact([classed, passing]),
    "state/verifiers/legacy.json": artefact([legacy, passing]),
    "state/uat/fixture/attempt-1/verifier.json": all_pass_fail,
}
for name, doc in corpus.items():
    path = fixture_root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc))
    accepts(f"(g) {name}", verifier_schema, json.loads(path.read_text()))
print("ok corpus=3")
PY
schema_out="$("$py" "$tmp/schema_points.py" "$root" "$tmp" 2>&1)" || fail "$schema_out"
[[ "$schema_out" == "ok corpus=3" ]] || fail "schema checks printed nothing usable: $schema_out"

cat >"$tmp/reader_points.py" <<'PY'
import json
import os
import hashlib
import subprocess
import sys
from pathlib import Path

root = Path(sys.argv[1])
work = Path(sys.argv[2])
lib = root / "scripts/lib"


def die(message):
    print(message)
    raise SystemExit(1)


repo = work / "subscriber"
(repo / "stage-cards").mkdir(parents=True)
(repo / "state/verifiers").mkdir(parents=True)
(repo / "state/envelopes").mkdir(parents=True)
home = work / "home"
home.mkdir()
env = dict(os.environ, AUTOMETTA_HOME=str(home), PHAT_CONTROLLER_HOME=str(home))

CLASSED = "98-classed-fixture"
LEGACY = "97-legacy-fixture"
UNCLASSIFIED = "unclassified"
classed_expected = [
    {"id": 1, "failure_class": "implementation",
     "defect_class": "path traversal through any symlinked ancestor", "breaks": "Acceptance criterion 1"},
    {"id": 2, "failure_class": "card",
     "defect_class": "acceptance commands the seat cannot run", "breaks": "Constraint: no network"},
]
legacy_expected = [
    {"id": 1, "failure_class": UNCLASSIFIED, "defect_class": UNCLASSIFIED, "breaks": UNCLASSIFIED},
    {"id": 2, "failure_class": UNCLASSIFIED, "defect_class": UNCLASSIFIED, "breaks": UNCLASSIFIED},
]
criteria = {
    CLASSED: [
        {"id": 1, "name": "Traversal is refused", "verdict": "FAIL", "evidence": "scripts/example.sh:10",
         "failure_class": "implementation", "defect_class": "path traversal through any symlinked ancestor",
         "breaks": "Acceptance criterion 1"},
        {"id": 2, "name": "Smokes run offline", "verdict": "FAIL", "evidence": "docs/example.md:3",
         "failure_class": "card", "defect_class": "acceptance commands the seat cannot run",
         "breaks": "Constraint: no network"},
        {"id": 3, "name": "Docs agree", "verdict": "PASS", "evidence": "docs/verification.md:1"},
    ],
    LEGACY: [
        {"id": 1, "name": "Receipts are written", "verdict": "FAIL", "evidence": "scripts/legacy.sh:4"},
        {"id": 2, "name": "Lessons are listed", "verdict": "FAIL", "evidence": "scripts/legacy.sh:9"},
        {"id": 3, "name": "Docs agree", "verdict": "PASS", "evidence": "docs/verification.md:1"},
    ],
}
rows = []
for stage in (CLASSED, LEGACY):
    report = repo / "state/verifiers" / (stage + ".json")
    report.write_text(json.dumps({
        "stage_id": stage, "verifier_identity": "Fixture <fixture@local>", "verifier_invocation": "fixture",
        "ran_at": "2026-11-30T10:00:00Z", "criteria": criteria[stage], "additional_findings": "", "overall": "FAIL",
    }))
    (repo / "stage-cards" / (stage + ".md")).write_text(
        "# Stage card\n\n## Metadata\n\n- **Recovery attempt:** 1\n- **Recovery attempts:** 3\n")
    (repo / "state/envelopes" / (stage + ".json")).write_text(json.dumps(
        {"stage_id": stage, "status": "pass", "deliverables": ["x"], "notes": "fixture"}))
    rows.append({
        "id": stage, "status": "verifier_failed", "run_id": "run-20261130-100000",
        "started_at": "2026-11-30T09:00:00Z", "verifier_started_at": "2026-11-30T09:30:00Z",
        "verifier_attempts": 1, "verifier_completed_at": "2026-11-30T10:00:00Z",
        "verifier_completed_receipt": {
            "sha256": hashlib.sha256(report.read_bytes()).hexdigest(),
            "dispatch": "1:2026-11-30T09:30:00Z"},
    })
(repo / "state/state.yaml").write_text(json.dumps({"version": 1, "current_stage": None, "stages": rows}))


def run(*argv):
    done = subprocess.run(list(argv), env=env, text=True, capture_output=True)
    if done.returncode:
        die(f"{argv[1].rsplit('/', 1)[-1]} {argv[2]} exited {done.returncode}: {done.stderr.strip()[:300]}")
    return done.stdout


def project(entries):
    return [{key: e.get(key) for key in ("id", "failure_class", "defect_class", "breaks")} for e in entries]


# (d) the plan the recovery-plan verb prints.
for stage, expected in ((CLASSED, classed_expected), (LEGACY, legacy_expected)):
    plan = json.loads(run("python3", str(lib / "reassessment.py"), "plan", str(repo), stage,
                          str(repo / "stage-cards" / (stage + ".md")),
                          str(repo / "state/envelopes" / (stage + ".json")), "3"))
    failed = plan.get("failed_criteria")
    if not failed or [e.get("id") for e in failed] != [1, 2]:
        die(f"(d) {stage}: failed_criteria ids are {[e.get('id') for e in failed or []]}, expected [1, 2]")
    if project(failed) != expected:
        die(f"(d) {stage}: plan shows {project(failed)}, expected {expected}")
    for entry, source in zip(failed, [c for c in criteria[stage] if c["verdict"] == "FAIL"]):
        if not entry.get("name") or entry.get("evidence") != source["evidence"] or entry.get("verdict") != "FAIL":
            die(f"(d) {stage}: plan lost name, verdict or evidence for criterion {entry.get('id')}")

# (e) the recovery report, stored event and printed entry.
for stage, expected in ((CLASSED, classed_expected), (LEGACY, legacy_expected)):
    run("python3", str(lib / "recovery_report.py"), "observe", str(repo), stage,
        str(repo / "state/verifiers" / (stage + ".json")))
    events = sorted((repo / "state/uat" / stage / "verification-history").glob("*.json"))
    if len(events) != 1:
        die(f"(e) {stage}: expected one stored event, found {len(events)}")
    event = json.loads(events[0].read_text())
    if event.get("failed_criteria") != [1, 2]:
        die(f"(e) {stage}: stored failed_criteria is {event.get('failed_criteria')}, expected ids [1, 2]")
    if event.get("failed_classes") != expected:
        die(f"(e) {stage}: stored failed_classes is {event.get('failed_classes')}, expected {expected}")
report = json.loads(run("python3", str(lib / "recovery_report.py"), str(repo), "--since", "2026-01-01"))
if sorted(e["stage"] for e in report) != [LEGACY, CLASSED]:
    die(f"(e) report lists {[e['stage'] for e in report]}")
for entry in report:
    expected = classed_expected if entry["stage"] == CLASSED else legacy_expected
    if entry.get("failed_criteria") != [1, 2]:
        die(f"(e) {entry['stage']}: report failed_criteria is {entry.get('failed_criteria')}, expected ids [1, 2]")
    if entry.get("failed_classes") != expected:
        die(f"(e) {entry['stage']}: report failed_classes is {entry.get('failed_classes')}, expected {expected}")
print("ok")
PY
reader_out="$("$py" "$tmp/reader_points.py" "$root" "$tmp/readers" 2>&1)" || fail "$reader_out"
[[ "$reader_out" == ok ]] || fail "reader checks printed nothing usable: $reader_out"

# (f) the prompt, as the SDK route renders it and as the CLI route reads it.
( cd "$root" && python3 -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("verify_sdk", "scripts/verify-sdk.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
sys.stdout.write(module.build_static_block())
' ) >"$tmp/static-block.txt" 2>"$tmp/static-block.err" \
  || fail "(f) build_static_block() failed: $(head -c 300 "$tmp/static-block.err")"

cat >"$tmp/prompt_points.py" <<'PY'
import re
import sys
from pathlib import Path

root, static_path = Path(sys.argv[1]), Path(sys.argv[2])
template = (root / "templates/verifier-prompt.md").read_text()
static = static_path.read_text()


def die(message):
    print(message)
    raise SystemExit(1)


RULE = re.compile(r"overall[^.\n]{0,80}FAIL[^.\n]{0,60}(exactly when|if and only if)[^.\n]{0,120}"
                  r"(criteria|criterion)[^.\n]{0,60}FAIL", re.I)
CLASSES = ("implementation", "oracle", "card", "environment")
FIELDS = ("failure_class", "defect_class", "breaks")


def named(text, word):
    return re.search(r"[`\"']" + re.escape(word) + r"[`\"']", text) is not None


def prompt_points(label, text):
    if not text.strip():
        die(f"(f) {label}: empty text")
    for word in CLASSES + FIELDS:
        if not named(text, word):
            die(f"(f) {label}: does not name `{word}`")
    if not RULE.search(text):
        die(f"(f) {label}: lacks the rule that overall is FAIL exactly when a criteria entry is FAIL")


# The CLI route fills only <<placeholders>> in the template, so the file is the prompt.
prompt_points("templates/verifier-prompt.md", template)
head = static.split("## Artefact output schema", 1)
if len(head) != 2:
    die("(f) SDK static block has no schema section")
prompt_points("SDK static block rubric", head[0])
tail = static.split("## Dispatch contract reminders", 1)
if len(tail) != 2:
    die("(f) SDK static block has no dispatch contract reminders")
prompt_points("SDK dispatch contract reminders (plus rubric)", head[0] + tail[1])
reminders = tail[1]
for word in FIELDS:
    if not named(reminders, word):
        die(f"(f) SDK dispatch contract reminders do not name `{word}`")
if not RULE.search(reminders):
    die("(f) SDK dispatch contract reminders lack the overall-FAIL needs a FAIL-criterion rule")

# The output contract example shows a FAIL entry carrying all three fields.
section = template.split("## Output contract", 1)[1].split("<<established-facts-section>>", 1)[0]
if '"verdict": "FAIL"' not in section:
    die('(f) the Output contract example shows no FAIL entry ("verdict": "FAIL")')
for word in FIELDS:
    if f'"{word}"' not in section:
        die(f'(f) the Output contract example does not show "{word}"')
print("ok")
PY
prompt_out="$("$py" "$tmp/prompt_points.py" "$root" "$tmp/static-block.txt" 2>&1)" || fail "$prompt_out"
[[ "$prompt_out" == ok ]] || fail "prompt checks printed nothing usable: $prompt_out"
# AUTOMETTA-CONTRACT-END

printf 'PASS: 198-verdict-failure-class\n'
