#!/usr/bin/env bash
# Usage: measured-basis-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/425-measured-basis.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import json
import re
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
LINT = root / "scripts/card-lint.sh"
DESIGN = root / "skills/autometta-run-design/SKILL.md"
KEY = "basis-source"
# The figure that ten cards of one batch shared while they spent 1.9M to 15.8M.
STOCK = ("4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs "
         "within existing caps. Default fix rounds and loop allowance apply.")

repo = scratch / "repo"
cards = repo / "stage-cards"
cards.mkdir(parents=True)
subprocess.run(["git", "init", "-q", str(repo)], check=True)
for name in ("374-run-design-batch-preparation", "207a-attempts-display", "90-subject-two"):
    (cards / f"{name}.md").write_text("# landed\n")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def lint(basis, *flags, authored="2026-12-24", stage="90-subject", decisions="none"):
    path = cards / f"{stage}.md"
    dated = "" if authored is None else f"- **Authored:** {authored}\n"
    row = "" if basis is None else f"- **Spend basis:** {basis}\n"
    path.write_text(f"""# Stage card {stage}: fixture

## Metadata

{dated}- **Orchestrator:** Fixture <owner@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Path claims:** docs/a.md
- **Pairing rationale:** Cross-family.
- **Open decisions:** {decisions}

## Objective

One outcome.

## Deliverables

1. `docs/a.md`: a line.

## Checks

- red: false

## Acceptance criteria

1. The line is there.

## Contract test

- **Test file:** None
- **Assertions digest:** None

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
{row}""")
    result = subprocess.run([str(LINT), *flags, str(path)], cwd=repo, stdin=subprocess.DEVNULL, text=True,
                            capture_output=True, timeout=60)
    path.unlink()
    require("Traceback" not in result.stderr, " ".join(result.stderr.split())[-200:])
    return result


def notes(basis, **kwargs):
    plan = json.loads(lint(basis, "--json", **kwargs).stdout)
    require(not plan["findings"], f"the fixture has findings: {plan['findings']}")
    return [message for key, message in plan["notes"] if key == KEY]


def case_unmeasured():
    for basis in (STOCK,
                  "4M cache-inclusive tokens, for one script and one passage.",
                  "6M cache-inclusive tokens, in line with card 374 on the same script.",
                  "4M cache-inclusive tokens, from 3.6M measured for an earlier card.",
                  "4M cache-inclusive tokens, from 3.6M measured for card 999.",
                  "4M cache-inclusive tokens, from 3.6M measured for card 37.",
                  "4M cache-inclusive tokens, from 3.6M measured for 90-subject.",
                  "4M cache-inclusive tokens, from 3.6M measured for card 374-another-name.",
                  "4M cache-inclusive tokens, from 3.6M in 374 lines of code."):
        got = notes(basis)
        require(len(got) == 1, f"{len(got)} notes, expected 1, for: {basis}")
        require("attempts show" in got[0] and "no comparable card" in got[0], f"the note does not say how to answer it: {got[0]}")


def case_measured():
    for basis in ("4M cache-inclusive tokens, from 3.6M measured for card 374 (same pairing).",
                  "2M tokens, from 1.5M measured for 374-run-design-batch-preparation.",
                  "2.5M cache-inclusive tokens. Wording cards 100, 207a and 374 recorded 0.9M to 2.1M.",
                  "9M cache-inclusive tokens, below card 207a's 10M.",
                  "5M cache-inclusive tokens. No comparable card has landed.",
                  "5M cache-inclusive tokens, with NO COMPARABLE CARD to go by.",
                  "5M cache-inclusive tokens,\n  from 3.6M measured\n  for card 374."):
        require(notes(basis) == [], f"a note for a basis that gives its source: {basis}")


def case_advisory():
    result = lint(STOCK, "--strict")
    require(result.returncode == 0, f"strict lint exits {result.returncode} for a note, expected 0")
    broken = lint(STOCK, "--strict", decisions="which colour?")
    require(broken.returncode == 1, f"strict lint exits {broken.returncode} for a card with a finding and a note, expected 1")
    lines = [line for line in (result.stdout + result.stderr).splitlines() if KEY in line]
    require(len(lines) == 1 and lines[0].startswith("card-lint: NOTE "), f"note lines: {lines}")


def case_older_cards():
    for authored in ("2026-12-23", "2026-08-01", "undated", None):
        require(notes(STOCK, authored=authored) == [], f"a card authored {authored} is noted")
    require(notes(None) == [], "a card with no Spend basis line is noted")
    require(len(notes(STOCK, authored="2027-01-02")) == 1, "a later card is not noted")


def case_receipt():
    text = re.sub(r"<!--.*?-->", "", DESIGN.read_text(encoding="utf-8"), flags=re.S)
    section = re.search(r"^## 5\. Spend plan\n(.*?)(?=^## )", text, re.M | re.S)
    require(section, "run-design lost its Spend plan section")
    blocks = [" ".join(re.sub(r"[*`]", "", b).split()) for b in re.split(r"\n\s*\n", section[1])]
    windows = [" ".join(blocks[n:n + 3]) for n in range(len(blocks))]
    want = (r"autometta prep-usage --since", r"state/prep-receipts/", r"[Bb]efore (?:its|the) first card is queued",
            r"\bpreparation\b[^.]*parent chat|parent chat[^.]*\bpreparation\b", r"each author",
            r"\bcold-read\b[^.]*each cold read|each cold read[^.]*\bcold-read\b", r"\battendance\b", r"subagents/",
            r"(?i)hand-?back[^.]*(?:second|new|another) receipt|(?:second|new|another) receipt[^.]*hand-?back")
    require(any(all(re.search(p, w) for p in want) for w in windows),
            "run-design section 5 does not say when, where and from which transcripts a batch receipt is written")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, ValueError, KeyError, subprocess.SubprocessError) as error:
        sys.exit(f"FAIL: 425-measured-basis: {name}: {' '.join(str(error).split())}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 425-measured-basis\n'
