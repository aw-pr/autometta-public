#!/usr/bin/env bash
# Usage: shared-files-between-clones-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/423-shared-files-between-clones.md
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
TOOL = root / "scripts/card-lanes.sh"
DESIGN = root / "skills/autometta-run-design/SKILL.md"

# The lines of the two cards that met on 23 December 2026, as they were written.
ACCESS = """# Stage card 354: The one verifier that must read the process table can

## Metadata

- **Dispatch:** serial
- **Scope:** scripts/models.sh, scripts/spawn-verifier.sh, scripts/card-lint.sh, scripts/card-test.sh, docs/dispatch-contract.md, templates/stage-card.md, scripts/verifier-host-access-contract-smoke.sh

## Inputs (read these in your own context)

- `scripts/models.sh` (`resolve_codex_sandbox_for_card`, `resolve_codex_sandbox`)
- `scripts/spawn-verifier.sh` (`main`, `classify_verifier_failure`)

Read only: `scripts/spawn-worker.sh` and `scripts/spawn-verifier-panel.sh` call the same resolver and must keep their behaviour. Do not read anything else unless you need to; keep your context lean.

## Checks

- red: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh

## Budget
"""
PANEL = """# Stage card 394: A panel stops what it started, without a process listing

## Metadata

- **Path claims:** scripts/spawn-verifier-panel.sh, scripts/panel-run-tree-smoke.sh, docs/verifier-panel.md, scripts/panel-cleanup-contract-smoke.sh

## Inputs (read these in your own context)

- `docs/verifier-panel.md`

## Checks

- red: bash scripts/panel-cleanup-contract-smoke.sh

## Budget
"""


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def write(clone, stage, text):
    path = scratch / clone / "stage-cards" / f"{stage}.md"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    return path


def card(claims="docs/none.md", inputs="", checks="- red: true", field="Path claims"):
    return (f"# Stage card\n\n## Metadata\n\n- **{field}:** {claims}\n\n## Inputs (read these)\n\n{inputs}\n\n"
            f"## Deliverables\n\n1. `scripts/only-a-deliverable.sh`\n\n## Checks\n\n{checks}\n\n## Out of scope\n\n"
            "`scripts/out-of-scope.sh`\n")


def shared(path, *clones, code=0):
    def snapshot():
        return {p: (p.stat().st_mode, p.stat().st_mtime_ns, p.read_bytes() if p.is_file() else None) for p in scratch.rglob("*")}
    before = snapshot()
    result = subprocess.run(["bash", str(TOOL), "--shared", str(path), *(str(scratch / c) for c in clones)], cwd=scratch,
                            stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=60)
    require(before == snapshot(), "the comparison wrote something")
    require(result.returncode == code and "Traceback" not in result.stderr,
            f"exit {result.returncode}, expected {code}: {' '.join(result.stderr.split())[-160:]}")
    if code:
        require(result.stderr.strip() and not result.stdout.strip(), "a refusal gives its reason and no rows")
        return None
    report = json.loads(result.stdout)
    require(report["mode"] == "shared" and report["card"] == path.stem, f"report header: {report}")
    return [(row["file"], row["where"], row["changed_by"], row["used_by"]) for row in report["rows"]]


def expect(got, want, label):
    require(sorted(got) == sorted(want), f"{label}: got {sorted(got)}, expected {sorted(want)}")


ONE, TWO = "354-verifier-host-access", "394-panel-cleanup-without-process-listing"


def case_the_real_pair():
    write("real-a", ONE, ACCESS)
    write("real-b", TWO, PANEL)
    want = [("scripts/spawn-verifier-panel.sh", "Inputs", [TWO], [ONE]),
            ("scripts/panel-run-tree-smoke.sh", "Checks", [TWO], [ONE])]
    expect(shared(scratch / f"real-b/stage-cards/{TWO}.md", "real-a"), want, "394 admitted beside 354")
    expect(shared(scratch / f"real-a/stage-cards/{ONE}.md", "real-b"), want, "354 admitted beside 394")


def case_both_change():
    mine = write("both-a", "50-one", card("docs/lessons.md, scripts/a.sh"))
    write("both-b", "60-two", card("scripts/b.sh, docs/lessons.md", field="Scope"))
    expect(shared(mine, "both-b"), [("docs/lessons.md", "Path claims", ["50-one"], ["60-two"])], "a file that both change")


def case_directories():
    mine = write("dir-a", "50-one", card("scripts/lib/, docs/a.md", "- `templates/`\n- `docs/b.md:12-40` (the table)"))
    write("dir-b", "60-two", card("templates/stage-card.md, docs/b.md", "- `scripts/lib/wakeups.py`\n- scripts/library.sh"))
    expect(shared(mine, "dir-b"), [("scripts/lib/wakeups.py", "Inputs", ["50-one"], ["60-two"]),
                                   ("templates/stage-card.md", "Inputs", ["60-two"], ["50-one"]),
                                   ("docs/b.md", "Inputs", ["60-two"], ["50-one"])], "directories and line numbers")


def case_groups_cards():
    mine = write("many-a", "50-one", card("scripts/a.sh", "- `scripts/tick.sh`"))
    for clone, stage in (("many-b", "61-x"), ("many-b", "60-w"), ("many-c", "62-y")):
        write(clone, stage, card("scripts/tick.sh"))
    expect(shared(mine, "many-b", "many-c"), [("scripts/tick.sh", "Inputs", ["60-w", "61-x", "62-y"], ["50-one"])],
           "one row for a file that several cards change")


def case_overlap():
    mine = write("over-a", "50-one", card("scripts/a.sh, ./scripts/tick.sh", "- `scripts/a.sh`"))
    path = write("over-b", "60-two", card("scripts/a.sh", "- `./scripts/tick.sh`\n- `scripts/lib`", "- green: bash scripts/tick.sh"))
    path.write_text(path.read_text().replace("- **Path claims:** scripts/a.sh\n", "- **Path claims:** scripts/a.sh\n- **Scope:** scripts/lib/x.py\n"))
    expect(shared(mine, "over-b"), [("scripts/a.sh", "Path claims", ["50-one"], ["60-two"]), ("scripts/a.sh", "Inputs", ["60-two"], ["50-one"]),
                                    ("scripts/tick.sh", "Inputs", ["50-one"], ["60-two"]), ("scripts/tick.sh", "Checks", ["50-one"], ["60-two"])],
           "a file in several places has a row for each")
    third = write("over-c", "70-three", card("docs/a.md", "- `scripts/lib`"))
    expect(shared(third, "over-b"), [("scripts/lib/x.py", "Inputs", ["60-two"], ["70-three"])], "Path claims and Scope on one card, a directory without its slash")


def case_silent():
    mine = write("quiet-a", "50-one", card("scripts/a.sh, scripts/only-a-deliverable.sh, scripts/out-of-scope.sh", "- `scripts/read.sh`"))
    both = card("scripts/a.sh", "- `scripts/a.sh`")
    write("quiet-a", "49-shared", both)
    write("quiet-b", "49-shared", both)
    write("quiet-b", "60-two", card("scripts/b.sh", "- `scripts/read.sh`\n<!-- `scripts/a.sh` -->\n- `scripts/a.sh.txt`"))
    expect(shared(mine, "quiet-b"), [], "nothing is shared: a file that both only read, a card that both clones hold, "
           "a comment, a longer name, other sections")


def case_refuses():
    mine = write("bad-a", "50-one", card())
    (scratch / "bad-empty").mkdir()
    shared(mine, code=2)
    for path, clone in ((scratch / "bad-a/stage-cards/99-absent.md", "bad-a"), (mine, "bad-absent"), (mine, "bad-empty")):
        shared(path, clone, code=1)
    (scratch / "bad-bytes/stage-cards").mkdir(parents=True)
    broken = scratch / "bad-bytes/stage-cards/61-broken.md"
    broken.write_bytes(b"# Stage card \xff\n")
    shared(mine, "bad-bytes", code=1)
    shared(broken, "bad-a", code=1)


def case_skill():
    text = re.sub(r"<!--.*?-->", "", DESIGN.read_text(encoding="utf-8"), flags=re.S)
    section = re.search(r"^## 4\. .*?(?=^## )", text, re.M | re.S)
    require(section, "run-design lost section 4")
    blocks = [" ".join(re.sub(r"[*`]", "", b).split()) for b in re.split(r"\n\s*\n", section[0])]
    want = (r"scripts/card-lanes\.sh --shared", r"[Bb]efore (?:a card is queued|queueing|admi)", r"both change[^.]*one clone",
            r"Checks of the card that relies")
    require(any(all(re.search(p, b) for p in want) for b in blocks),
            "run-design section 4 does not compare a card with the other clone before it is queued, or does not say what to do with a row")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, ValueError, KeyError, subprocess.SubprocessError) as error:
        sys.exit(f"FAIL: 423-shared-files-between-clones: {name}: {' '.join(str(error).split())}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 423-shared-files-between-clones\n'
