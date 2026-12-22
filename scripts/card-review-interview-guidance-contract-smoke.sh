#!/usr/bin/env bash
# Frozen contract for stage card 370. Each rule the card names must sit in the
# section or interview step a reader is in when the rule applies, whole within
# three consecutive sentences. The cases name required elements, not sentences.
#
# Usage: card-review-interview-guidance-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/370-card-review-interview-guidance.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "370-card-review-interview-guidance"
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


def after_authority():
    """Every interview item that follows Amendment authority."""
    table = items()
    numbers = [n for n, (name, _) in table.items() if name.startswith("Amendment authority")]
    require(len(numbers) == 1, "the interview lost its Amendment authority item")
    later = [text for n, (_, text) in table.items() if n > numbers[0]]
    require(later, "no interview item follows Amendment authority")
    return "\n\n".join(later)


def intro():
    text = SKILL.split("# Card interview and readiness review", 1)
    require(len(text) == 2, "the skill lost its title")
    return re.split(r"(?m)^## ", text[1])[0]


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


NOT = r"\b(?:never|not|no|cannot|without|must not|forbid\w*|ban\w*)\b"


def case_delegated_brief():  # P-20261220-ee7e
    rule(intro(), "opening guidance", r"brief", r"agent-whoami", NOT + r"[^.]*(?:hook|--no-verify)",
         r"--no-verify", r"core\.hookspath", r"uncommitted", r"\bpids?\b", r"started", r"pattern|by name|pkill")


def case_named_reuse():  # P-20261216-077e
    rule(item("Outcome"), "Outcome item", r"objective", r"helper|function|reader", r"existing",
         r"constraints?", r"before (?:freez|the freeze|the (?:test|oracle|card) is frozen)")


def case_reseated_worker():  # P-20261130-58c5
    rule(item("Seat per criterion"), "Seat item", r"reseat|seat change|change of seat|changes? seat",
         r"prob(?:e|ed|ing)\b[^.]*\bworker|\bworker[^.]*\bprob(?:e|ed|ing)\b", r"hardware|gpu", r"network", r"package")


def case_index_steps():  # P-20261115-0221
    rule(item("Seat per criterion"), "Seat item", r"git rm|git mv|update-index", r"index", r"orchestrator",
         r"before (?:queue|the card is queued)", r"worker")


def case_server_ports():  # P-20261221-cb41
    rule(item("Seat per criterion"), "Seat item", r"regression", r"server", r"\bports?\b", r"listen",
         r"\bown (?:\w+ ){0,3}(?:port|config)", r"green|passes|pass once")


def case_traced_interaction():  # P-20261130-d6c3
    rule(item("Seat per criterion"), "Seat item", r"\bui\b|interface", r"interaction", r"oracle", r"worker",
         r"captur|screenshot", r"verifier")


def case_operator_browser():  # P-20261124-83fa
    rule(item("Seat per criterion"), "Seat item", r"\bui\b", r"browser", r"operator", r"review", r"render", r"chromium")


def case_timed_verdict():  # P-20261219-6e84
    rule(item("Seat per criterion"), "Seat item", r"wall-clock|wall clock", r"frame[- ]time", r"verifier's (?:own )?run",
         r"decid", r"worker", r"reading|evidence", NOT + r"[^.]*(?:each|both)")


def case_gpu_quiet_check():  # P-20261220-ab19
    rule(item("Seat per criterion"), "Seat item", r"quiet", r"timed|timing|frame[- ]time", r"process", r"\bgpu\b",
         r"training", r"\bnam(?:e|es|ing)\b|\blists?\b")


def case_pending_claims():  # P-20261124-31a4
    rule(item("Baseline"), "Baseline item", r"pending", r"evidence", r"oracle proof", r"cold read",
         r"baseline|count", r"only (?:once|after|when)|until")


def case_parameter_range():  # P-20261110-2c5b
    rule(item("Baseline"), "Baseline item", r"max[^.]*clamp|clamp[^.]*max", r"minimum|\bmin\b", r"maximum|\bmax\b", r"swept|sweep",
         r"preset", r"manual", r"effective|runtime value", r"read\w*[^.]* back|read[- ]?back")


def case_promised_runtime():  # P-20261218-60df
    rule(item("Baseline"), "Baseline item", r"\bnode\b", r"\bimports?\b", r"prerequisite", r"resolv",
         r"runtime|native")


def case_preserve_or_green():  # P-20261215-99fc
    rule(item("Baseline"), "Baseline item", r"preserv|keep", r"frozen", r"unchanged bytes|bytes? (?:stay |are )?unchanged|byte-identical",
         r"green|passing", r"regression", r"## checks")


def case_iteration_and_matrix():  # P-20261214-daab
    rule(item("Baseline"), "Baseline item", r"sample", r"iterat", r"final", r"matrix", r"runtime", r"seat",
         r"invalidat")


def case_before_subscription():  # P-20261218-43ca
    rule(item("Baseline"), "Baseline item", r"state/state\.yaml|subscri", r"first batch", r"red/green after",
         r"skip", r"autometta init", r"rerun|run (?:it |card-test )?again|re-run", r"before (?:queue|the \w+ is queued)")


def case_reused_engine():  # P-20261122-602f
    rule(item("Surfaces"), "Surfaces item", r"mode|view", r"existing", r"engine", r"reus", r"behaviour",
         r"motion", r"precision", r"controls?\b", r"charts?\b",
         r"assertion")


def case_format_change():  # P-20261214-506b
    rule(item("Restore and re-brief"), "Restore item", r"format", r"source|input", r"manual", r"dependent|depend on",
         r"representation|format (?:the verifier|to expect)")


def case_diff_scoped_absence():  # P-20261208-3e94
    rule(after_authority(), "item after Amendment authority", r"absence|adds? no|contains? no|names? no",
         r"(?:change|diff) adds", r"files?", r"existing|already")


def case_named_triggers():  # P-20261220-4125
    rule(after_authority(), "item after Amendment authority", r"trigger", r"frozen", r"display|control",
         r"(?:kind|type)s? of (?:failure|error)", r"applies", r"falls? back|fallback", r"out of scope")


def case_keyboard_modifiers():  # P-20261219-8f03, merged into P-20261220-4125
    rule(after_authority(), "item after Amendment authority", r"keyboard|key rule", r"modifier", r"focus",
         r"text", r"range")


def case_failure_looks():  # P-20261130-8771
    rule(after_authority(), "item after Amendment authority", r"default", r"fixed (?:\w+ )?(?:range|value)",
         r"look|visual fail", r"fail", r"avoid|can(?:not)? both hold|contradict")


def case_reference_frames():  # P-20261221-c871
    rule(after_authority(), "item after Amendment authority", r"frames?", r"\bbase\b", r"passing build|reference build",
         r"before (?:queue|the card is queued)", r"criterion", r"defect", r"\bboth\b", r"mistaken|confused|taken for|read as")


def case_non_interference():  # P-20261126-e4a4
    rule(after_authority(), "item after Amendment authority", r"non-interference|never (?:change|affect|interfere)", r"paths?",
         r"\bmay\b|allowed", r"delay", r"failure", r"unchanged|identical")


def case_numeric_prose():  # P-20261220-f711
    rule(after_authority(), "item after Amendment authority", r"prose", r"worker", r"changed sentence",
         r"number", r"rate|probabilit", r"code line|line of code", r"verifier")


def case_phase_by_actor():  # P-20261127-75a5
    rule(section("2. The oracle"), "oracle section", r"state machine|state-machine", r"grid|table", r"phase",
         r"actor", r"may move|can move|allowed to move", r"re-?read|read again")


def case_folded_requirement():  # P-20261125-60d2
    rule(section("3. Cold read"), "cold-read section", r"fold", r"criterion", r"requires|required|requirement",
         r"assertion|re-?freez|freeze", r"verifier")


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
printf 'PASS: 370-card-review-interview-guidance\n'
