#!/usr/bin/env bash
# Frozen contract for stage card 401. docs/dispatch-contract.md records card
# 251's verdicts and Operator criteria as version 7 of the dispatch contract.
#
# Usage: contract-version-seven-contract-smoke.sh [version | additive | history ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/401-contract-version-seven.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import json
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
doc = (root / "docs/dispatch-contract.md").read_text()
section = doc.split("\n## Contract version\n", 1)[1].split("\n## ", 1)[0]
rows = re.findall(r"(?m)^\| (\d+) \| (.*?) \| .* \|$", section)
SEVEN = ("| 7 | 2026-12-08 | A criterion's verdict may also be `NOT JUDGED`, which blocks an overall PASS in a single verifier report, or `OPERATOR`, "
         "for a criterion the card assigns to the operator with the new `Operator criteria` line. Recorded here by card 401. "
         "See [Verdict values](verification.md#verdict-values). |")
ADDITIVE = ("Version 7 is additive. A card without an `Operator criteria` line, and a report with only `PASS` and `FAIL` verdicts, "
            "mean what they did under version 6. There is no migration step.")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def case_version():
    """The stated version is the last row's, and row 7 is card 251's change."""
    stated = re.findall(r"(?m)^\*\*Contract version: (\d+)\*\* \((.*?)\)\.$", doc)
    require(len(stated) == 1, f"the document states the version {len(stated)} times")
    require(int(stated[0][0]) >= 7, f"the document still states version {stated[0][0]}")
    require([int(number) for number, _ in rows] == list(range(1, int(stated[0][0]) + 1)),
            f"version {stated[0][0]} is stated and the table has rows {[n for n, _ in rows]}")
    require(rows[-1] == stated[0], f"the stated version and date {stated[0]} are not the last row's {rows[-1]}")
    require(section.splitlines().count(SEVEN) == 1, "row 7 is not the text on card 401")
    require("\n### Verdict values\n" in (root / "docs/verification.md").read_text(), "row 7 links to a heading that is not there")


def case_additive():
    """The note is there, and the schema bears it out."""
    require(ADDITIVE in " ".join(section.split()), "the section does not say that version 7 is additive")
    criterion = json.loads((root / "schemas/verifier.json").read_text())["properties"]
    require({"PASS", "FAIL"} <= set(criterion["overall"]["enum"]), "a report can no longer say PASS or FAIL")
    verdicts = criterion["criteria"]["items"]["properties"]["verdict"]["enum"]
    require({"PASS", "FAIL", "NOT JUDGED", "OPERATOR"} <= set(verdicts), f"the schema admits only {verdicts}")


def case_history():
    """Control: the rule, rows 1 to 6 and the notes on versions 2 and 3 stay."""
    kept = [line for line in section.splitlines() if re.match(r"\| [1-6] \|", line)]
    kept.append(section[section.index("A change to the shape"):section.index("| Version |")].strip())
    for start in ("Version 2 is additive.", "Version 3 tightens"):
        kept.append(section[section.index(start):].split("\n\n", 1)[0].strip())
    now = hashlib.sha256("\n".join(kept).encode()).hexdigest()
    require(now == "739babcb38f4a81db91c05385b985d7e9c8268c1950d6dc7cfb619c4bed8ce59", f"what the section said about versions 1 to 6 changed: {now}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = []
for name in chosen:
    try:
        cases[name]()
    except (AssertionError, OSError, ValueError, KeyError, IndexError) as err:
        failed.append(name)
        print(f"FAIL: 401-contract-version-seven: {name}: {err}", file=sys.stderr)
        continue
    print("PASS", name)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 401-contract-version-seven\n'
