#!/usr/bin/env bash
# Frozen contract for stage card 511. The worker and verifier prompts carry the
# plain rm rule, the verifier's ancestry check fits the kind of dispatch, and
# item 6 covers both spellings of the check runner, and Requires GUI yields to a
# card that says nothing is driven. The cases name required elements in the
# place their reader meets them, not sentences.
#
# Usage: prompt-rules-for-removals-ancestry-and-gui-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/511-prompt-rules.md
python3 -I - "$root" "$@" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
WORKER = "templates/worker-prompt.md"
VERIFIER = "templates/verifier-prompt.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def prefix(name):
    """What every dispatch shares: the text above the one variable block."""
    parts = re.split(r"(?m)^## This dispatch$", (root / name).read_text(encoding="utf-8"))
    require(len(parts) == 2, f"{name}: expected one '## This dispatch' heading")
    return parts[0]


def flat(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def units(text):
    """List items and paragraphs of the visible text, each on one lower-case line without markup."""
    visible = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    return [flat(part) for part in re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", visible) if part.strip()]


def sentences(unit):
    return re.split(r"(?<=[.;:])\s+", unit)


def carried(where, candidates, *patterns):
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in candidates),
               key=len, default=list(patterns))
    require(not best, f"{where}: no single list item or paragraph carries the rule; the closest lacks {best}")


REMOVAL = (r"\brm\b", r"\bplain\b", r"\bexplicit path\b", r"\binside the (?:run )?(?:checkout|worktree)\b",
           r"\b(?:never|not)\b[^.]*\bsh -c\b", r"\bbash -c\b", r"\binline script\b",
           r"\bprompts?\b", r"\bno\b[^.]*\brule\b|\brule\b[^.]*\b(?:cannot|can't|never)\b",
           r"\b(?:temporary|scratch|disposable)\b[^.]*\b(?:left|leave|stay|remain|optional)\b"
           r"|\b(?:leave|left|optional)\b[^.]*\b(?:temporary|scratch|disposable)\b")


def case_worker_removal():
    carried(WORKER, units(prefix(WORKER)), *REMOVAL)


def case_verifier_removal():
    carried(VERIFIER, units(prefix(VERIFIER)), *REMOVAL)


def reassessment():
    found = [unit for unit in units(prefix(VERIFIER)) if "in a reassessment dispatch" in unit]
    require(len(found) == 1, f"{VERIFIER}: expected one paragraph on a reassessment dispatch, found {len(found)}")
    return found[0]


ON_BASE = r"\bancestor of (?:the|its) base branch\b"


def case_ancestry_dirty_tree():
    """Each sentence that asks for HEAD on the base branch says which dispatch it is for."""
    asked = [s for unit in units(prefix(VERIFIER)) for s in sentences(unit) if re.search(ON_BASE, s)]
    require(asked, f"{VERIFIER}: the dirty-tree check that HEAD is an ancestor of the base branch is gone")
    loose = [s for s in asked if not re.search(r"\bdirty\b|\buncommitted\b|\breassessment\b", s)]
    require(not loose, f"{VERIFIER}: asked of every dispatch, a reassessment's unmerged commit included: {loose}")
    require(any(re.search(r"\bdirty\b|\buncommitted\b", s) and re.search(r"\bhead\b", s) for s in asked),
            f"{VERIFIER}: no sentence ties the check to a dirty-tree dispatch: {asked}")


def case_ancestry_reassessment():
    """The dispatch base is an ancestor of HEAD, in that direction, and nothing there asks the reverse."""
    text = reassessment()
    require(re.search(r"\bdispatch[ _]base[^.]*\bis an ancestor of\b[^.]*\b(?:head|candidate)\b", text)
            or re.search(r"--is-ancestor <?dispatch_base_tip>? (?:head|<?candidate>?)", text),
            f"{VERIFIER}: the reassessment paragraph does not ask that the dispatch base is an ancestor of HEAD")
    wrong = [s for s in sentences(text) if re.search(ON_BASE, s) and not re.search(r"\b(?:not|never|no)\b", s)]
    require(not wrong, f"{VERIFIER}: the reassessment paragraph still asks for HEAD on the base branch: {wrong}")


def item_five():
    found = [part for part in re.split(r"(?m)^(?=\d+\. )", prefix(VERIFIER)) if part.startswith("5. ")]
    require(len(found) == 1, f"{VERIFIER}: expected one item 5")
    return units(found[0])


def case_gui_defers():
    """Only a card that says so is exempt, and only from what the grant alone would ask."""
    carried(f"{VERIFIER}, item 5", [s for unit in item_five() for s in sentences(unit)], r"\brequires gui\b",
            r"\bunless\b|\bexcept\b|\bnot\b", r"\bcard\b[^.]*\b(?:says?|states?)\b",
            r"\bno\b[^.]*\bwindow\b[^.]*\bor\b[^.]*\bbrowser\b|\bno\b[^.]*\bbrowser\b[^.]*\bor\b[^.]*\bwindow\b"
            r"|\bneither\b[^.]*\bwindow\b[^.]*\bbrowser\b|\bneither\b[^.]*\bbrowser\b[^.]*\bwindow\b",
            r"\bdriven?\b|\bdrives\b")


def case_gui_visual_criterion():
    """On such a card a stated visual criterion keeps its check."""
    carried(f"{VERIFIER}, item 5", [s for unit in item_five() for s in sentences(unit)],
            r"\bvisual criteri(?:on|a)\b", r"\bstill\b|\beven (?:then|on|when|if)\b|\bregardless\b|\balways\b",
            r"\bcheck\b|\brequire[sd]?\b|\bneeds?\b")


def case_runner_either_form():
    """Item 6 covers a card that names the script or the installed verb, and still says which copy to pass and why."""
    found = [part for part in re.split(r"(?m)^(?=\d+\. )", prefix(VERIFIER)) if part.startswith("6. ")]
    require(len(found) == 1, f"{VERIFIER}: expected one item 6")
    carried(f"{VERIFIER}, item 6", [s for unit in units(found[0]) for s in sentences(unit)], r"\bcard names\b",
            r"\bscripts/run-checks\.sh\b", r"\bautometta run-checks\b", r"\bor\b",
            r"\brun worktree's copy of the card\b", r"\bcan test the base\b")


def case_prefix():
    """The cached prefix stays the same for every dispatch: no value of one dispatch above the block."""
    for name, allowed in ((WORKER, []), (VERIFIER, ["established-facts-section"])):
        found = re.findall(r"<<([^<>]+)>>", re.sub(r"<!--.*?-->", "", prefix(name), flags=re.S))
        block = (root / name).read_text(encoding="utf-8").split("\n## This dispatch\n", 1)[1]
        require(found == allowed, f"{name}: placeholders above the dispatch block are {found}")
        require("<<stage-id>>" in block and "<<stage-card-path>>" in block, f"{name}: the dispatch block lost its values")


def case_kept():
    """Present before and after."""
    for name, phrase in (
        (VERIFIER, "a browser check is required only when the card declares requires gui"),
        (VERIFIER, "browser unavailability does not affect the overall verdict"),
        (VERIFIER, "never attach to or reuse the operator's running browser"),
        (VERIFIER, "mark the affected criterion fail and record a failed required check entry under item 9"),
        (VERIFIER, "files changed only by the landed head of a pipeline pair are not candidate changes"),
        (VERIFIER, "judge scope on git diff <dispatch_base_tip> <candidate>"),
        (VERIFIER, "check that head is the named candidate and that the worktree is clean of any changes you made"),
        (VERIFIER, "you may create disposable temporary directories outside the repository with mktemp -d"),
        (WORKER, "do not run git commit, git add, or any other git mutation"),
        (WORKER, "any clean-up is optional and runs beforehand in separate commands"),
        (WORKER, "never remove or replace it."),
    ):
        require(phrase in flat(prefix(name)), f"{name} lost: {phrase}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
chosen = sys.argv[2:] or list(cases)
for name in chosen:
    if name not in cases:
        sys.exit("unknown case: " + name)
failed = False
for name in chosen:
    try:
        cases[name]()
    except AssertionError as error:
        print(f"FAIL: 511-prompt-rules: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 511-prompt-rules\n'
