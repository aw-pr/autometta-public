#!/usr/bin/env bash
# Frozen contract for stage card 371. Each rule the card names must sit in the
# section, interview step or prompt step a reader is in when the rule applies, whole within
# three consecutive sentences. The cases name required elements, not sentences.
#
# Usage: card-review-claims-scope-and-replay-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/371-card-review-claims-scope-and-replay.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "371-card-review-claims-scope-and-replay"
SKILL = (root / "skills/autometta-card-review/SKILL.md").read_text(encoding="utf-8")
SKILL = re.sub(r"<!--.*?-->", "", SKILL, flags=re.S)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def section(start):
    """Body of the one level-2 section whose heading starts with `start`."""
    parts = re.split(r"(?m)^(?=## )", SKILL)
    found = [part for part in parts if part.startswith("## " + start)]
    require(len(found) == 1, f"expected one section headed '{start}', found {len(found)}")
    return found[0]


def items():
    """Interview items as {number: (bold title, text)}."""
    found = {}
    for part in re.split(r"(?m)^(?=\d+\. )", section("1. Interview"))[1:]:
        lines = part.splitlines()
        kept = [lines[0]]
        for line in lines[1:]:
            if line.strip() and not line.startswith("   "):
                break
            kept.append(line)
        text = "\n".join(kept)
        head = re.match(r"(\d+)\. \*\*(.+?)\*\*", text, re.S)
        require(head, "an interview item has no bold title: " + lines[0])
        found[int(head[1])] = (" ".join(head[2].split()), text)
    return found


def item(title):
    found = [text for name, text in items().values() if name.startswith(title)]
    require(len(found) == 1, f"expected one interview item titled '{title}', found {len(found)}")
    return found[0]


def prompt(rel, start=None):
    """The part of a prompt template every role receives: no HTML comment, no
    per-dispatch block. With `start`, only that level-2 section."""
    text = re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)
    text = re.split(r"(?m)^## This dispatch$", text)[0]
    if start is None:
        return text
    found = [part for part in re.split(r"(?m)^(?=## )", text) if part.startswith("## " + start)]
    require(len(found) == 1, f"{rel}: expected one section headed '{start}'")
    return found[0]


def sentences(text):
    flat = " ".join(re.sub(r"[*`]", "", text).split())
    return [part.lower() for part in re.split(r"(?<=[.!?])\s+(?=[A-Z\"'(])", flat)]


def rule(text, where, *patterns):
    parts = sentences(text)
    for index in range(len(parts)):
        window = " ".join(parts[index:index + 3])
        if all(re.search(pattern, window) for pattern in patterns):
            return
    raise AssertionError(f"{where}: no three consecutive sentences carry all of {list(patterns)}")


NOT = r"\b(?:never|not|no|cannot|without|must not)\b"


def case_long_regression_pass():  # P-20261219-5370
    rule(item("Seat per criterion"), "Seat item", r"foreground", r"worker", NOT + r"[^.]*(?:background|sleep)",
         r"background", r"sleep", r"tool call|tool timeout|command timeout|per-command", r"\bcard\b")


def case_documented_commands():  # P-20261123-a56f
    rule(item("Baseline"), "Baseline item", r"fixture", r"captur",
         r"(?:as written|literal|exact)[^.]*\bseat\b|\bseat\b[^.]*(?:as written|literal|exact)", r"\bcard\b",
         r"card-test[^.]*\b(?:only|not|never|cannot)\b", r"other command|outside (?:the )?(?:## )?checks|every (?:documented )?command")


def case_reference_path():  # P-20261207-8288, merged into P-20261123-a56f
    rule(item("Baseline"), "Baseline item", r"clean (?:\w+ )?shell", r"reference", r"path", r"\bpin", r"before")


def case_exact_output_tests():  # P-20261117-4295
    rule(item("Claims closure"), "Claims item", r"grep|search|find", r"tests?", r"function", r"exact output",
         r"permitted edit|allowed edit|may edit", r"default")


def case_whole_output_across_runs():  # P-20261112-fcf8
    rule(item("Claims closure"), "Claims item", r"timestamp|time field", r"random|uuid", r"tests?",
         r"whole|byte-identical", r"(?:across|between|separate|two) (?:\w+ )?runs", r"exempt|permitted edit")


def case_written_fields_in_schema():  # P-20261201-46da
    rule(item("Claims closure"), "Claims item", r"field", r"decision", r"writes?|written", r"schema", r"declar", r"deliverable")


def case_derived_consumers():  # P-20261218-b4b0
    rule(item("Claims closure"), "Claims item", r"derived|projection|built from", r"search", r"graph|index",
         r"consumer|call sites?", r"claim")


def case_uncommitted_scope():  # P-20261214-8dc9
    text = item("Claims closure")
    rule(text, "Claims item", r"working tree", r"uncommitted", r"git status --short --untracked-files=all",
         r"new files?|untracked files?|each new|read each|inspect")
    rule(text, "Claims item", r"(?:" + NOT + r"[^.]*\bworker\b|\bworker\b[^.]*" + NOT + r")[^.]*\bcommit\b")
    for sentence in sentences(text):
        if re.search(r"git diff[^`]*dispatch_base\"? head\b", sentence):
            require(re.search(r"\bcommitted\b|replay|reassess", sentence),
                    "Claims item: a sentence still gives the dispatch-base-to-HEAD diff without limiting it to committed work: " + sentence)
        require(not re.search(r"prefer the recorded dispatch sha", sentence),
                "Claims item: the skill still prefers the dispatch SHA for every scope check")


def live_scope_base(text, where):
    """A live candidate is measured from the run worktree's HEAD, checked to be
    an ancestor of the base branch. The stage row's pair_rebased_onto is not that base: it
    can hold the landed head's commit from before its own rebase."""
    rule(text, where, r"git diff (?:--[\w-]+ )*head(?![\w/])")
    rule(text, where, r"\bhead\b[^.]*(?:ancestor of|reachable from) the base branch",
         r"confirm|check|make sure|verify")
    rule(text, where, r"\btail\b", r"rebased", r"dispatch base", r"landed", r"\bfiles?\b|\bpaths?\b")
    require("pair_rebased_onto" not in text, where + ": names pair_rebased_onto, which is not always the rebased base")


def case_rebased_scope_base():  # P-20261219-be81, card-review half
    live_scope_base(item("Claims closure"), "Claims item")


def case_verifier_scope_base():  # P-20261219-be81, verifier prompt half
    text = prompt("templates/verifier-prompt.md")
    live_scope_base(text, "verifier prompt")
    rule(text, "verifier prompt", r"git diff (?:--[\w-]+ )*head(?![\w/])", r"git status --short --untracked-files=all", r"new files?|untracked files?|each new|read each|inspect")
    rule(text, "verifier prompt", r"landed", r"\btail\b|\bpair\b", NOT + r"[^.]*candidate(?:'s)?\b")


def case_provided_inputs():  # P-20261218-cbf3
    lines = [line for line in prompt("templates/worker-prompt.md", "Step 5: Check your own output").splitlines()
             if line.startswith("- ")]
    require(lines, "the worker's self-check list is empty")
    wanted = (r"constraint", r"\binputs?\b", r"\btests?\b", NOT)
    require(any(all(re.search(p, line.lower()) for p in wanted) for line in lines),
            "worker prompt Step 5: no self-check line covers a card's limit on where test inputs come from")


def case_card_read_first():  # control: green on the base, the prompt trim removes no rule
    rules = prompt("templates/worker-prompt.md", "Hard rules for every dispatch").splitlines()
    require("- Read the card before writing anything." in rules,
            "worker prompt hard rules: 'Read the card before writing anything.' is gone")


def case_oracle_pointer():  # P-20261221-5428, 1453, 1d0f, 700d, 575b
    text = section("2. The oracle")
    rule(text, "oracle section", r"autometta-oracle", r"browser cases", r"timed cases", r"reference builds")
    rule(text, "oracle section", r"step 4", r"band|threshold|bound", r"outside the (?:repository|repo)")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run in cases.items():
    if only and only != name:
        continue
    try:
        run()
    except AssertionError as error:
        print(f"FAIL: {CARD}: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 371-card-review-claims-scope-and-replay\n'
