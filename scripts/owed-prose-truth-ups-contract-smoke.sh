#!/usr/bin/env bash
# Frozen contract for stage card 447: passages in the dispatch contract, the
# tick loop design and two orchestration skills that the code contradicts or
# that leave out something a reader needs at that step. Each case reads one
# passage where a reader meets it.
#
# Usage: owed-prose-truth-ups-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/447-owed-prose-truth-ups.md
python3 -I - "$root" "${1:-}" <<'PY'
import re
import sys
from pathlib import Path

root, only = Path(sys.argv[1]), sys.argv[2]
CARD = "447-owed-prose-truth-ups"
CONTRACT = "docs/dispatch-contract.md"
LOOP = "docs/tick-loop.md"
ESCALATIONS = "skills/autometta-escalations/SKILL.md"
REQUEUE = "skills/autometta-requeue/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return re.sub(r"<!--.*?-->", "", (root / rel).read_text(encoding="utf-8"), flags=re.S)


def section(rel, heading):
    """From a heading to the next heading of the same or a higher level."""
    level = len(heading) - len(heading.lstrip("#"))
    kept, fenced, on = [], False, False
    for line in read(rel).splitlines():
        if on and not fenced and re.match(r"#{1,%d} " % level, line):
            break
        on = on or line == heading
        if on:
            kept.append(line)
            fenced ^= line.startswith("```")
    require(kept, f"{rel}: no heading '{heading}'")
    return "\n".join(kept)


def paragraph(rel, heading, marker):
    found = [p for p in re.split(r"\n\s*\n|\n(?=- )", section(rel, heading)) if marker in p]
    require(len(found) == 1, f"{rel}: expected one passage with '{marker}', found {len(found)}")
    return " ".join(found[0].split())


def plain(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def sentences(text):
    return re.split(r"(?<=\.)\s+", " ".join(text.split()))


def scoped(rel, text):
    """A reset command names one repo, or its sentence says it covers them all."""
    seen = 0
    for sentence in sentences(text):
        for command in re.findall(r"`([^`]*--reset-halt[^`]*)`", sentence):
            seen += 1
            require(command.startswith("autometta tick "), f"{rel}: not the installed command: {command}")
            require(command == "autometta tick --reset-halt <repo-path>" or "every enabled subscriber" in plain(sentence),
                    f"{rel}: resets every subscriber without saying so: {sentence}")
    require("autometta tick --reset-halt <repo-path>" in text and seen, f"{rel}: no per-repo reset: {text[:160]}")


def keeps_spent_halt(rel, text):
    require(any("token cap" in plain(s) and re.search(r"\b(?:keeps?|stays?|remains?|latched)\b", plain(s)) for s in sentences(text)),
            f"{rel}: does not say that an exhausted token cap keeps the halt: {text[:160]}")


RETIRE = (CONTRACT, "### Retiring a card in a running subscriber", "**4. Clear the failure")
CLEAR = (CONTRACT, "### Canonical `halt_reason` values", "`budget_ensure_window` is the only thing")
DRAIN = (CONTRACT, "### Drain mode: the deliberate overnight run", "**Not a halt clearer.**")
WORKER = (CONTRACT, "### Separation of powers", "**Worker satisfies the assertions")
FIXER = (CONTRACT, "### Fixer after a verifier FAIL", "can dispatch a fixer on the preserved commit")


def case_retire_halt():
    text = paragraph(*RETIRE)
    scoped(CONTRACT, text)
    keeps_spent_halt(CONTRACT, text)


def case_clear_halt():
    text = paragraph(*CLEAR)
    scoped(CONTRACT, text)
    keeps_spent_halt(CONTRACT, text)
    tokens = [s for s in sentences(text) if "--reset-tokens" in s]
    require(tokens and all(re.search(r"\bno path\b|\bevery enabled subscriber\b", plain(s)) for s in tokens),
            f"{CONTRACT}: does not tie --reset-tokens to the form that resets every subscriber: {tokens}")
    require(any("--keep-budget" in s and "requeue" in s for s in sentences(text)),
            f"{CONTRACT}: says a requeue clears a halt without the flag that stops it: {text[:200]}")


def case_drain_halt():
    scoped(CONTRACT, paragraph(*DRAIN))


def amended_block(text):
    return re.search(r"\bearlier card's\b[^.]*\bamends by name\b", plain(text))


def case_worker_amendment():
    text = paragraph(*WORKER)
    require(amended_block(text), f"{CONTRACT}: the worker bullet has no named amendment: {text}")


def case_fixer_amendment():
    text = paragraph(*FIXER)
    words = plain(text)
    require("the card and frozen assertion blocks are outside" not in words, f"{CONTRACT}: still closes every frozen block to the fixer")
    require(amended_block(text) and "only the assertions the amendment lists" in words,
            f"{CONTRACT}: the fixer's named amendment, limited to the listed assertions, is missing")
    require(re.search(r"\bown frozen\b", words), f"{CONTRACT}: does not say that the fixer's own frozen block stays closed")


def case_own_block_closed():
    """Control: what was closed to both roles stays closed."""
    worker, fixer = plain(paragraph(*WORKER)), plain(paragraph(*FIXER))
    require("without editing them" in worker and "read-only" in worker and "surfaces a blocker" in worker,
            f"{CONTRACT}: the worker bullet lost its limit")
    require(re.search(r"\bgit metadata\b[^.]*\bcard\b[^.]*\boutside its write authority\b", fixer),
            f"{CONTRACT}: the fixer may now write Git metadata or the card")


def case_receipt_outputs():
    text = paragraph(CONTRACT, "## Contract tests: freezing acceptance as executable assertions", "state/card-tests/<stage-id>.json")
    require(any("`outputs`" in s and re.search(r"\bprint", plain(s)) for s in sentences(text)),
            f"{CONTRACT}: the receipt passage does not say that printed output is kept under `outputs`")


def case_when_idle():
    body = section(ESCALATIONS, "## Choose a recovery route before spending an attempt")
    found = [" ".join(p.split()) for p in re.split(r"\n\s*\n", body) if "--when-idle" in p and not p.lstrip().startswith("|")]
    require(len(found) == 1, f"{ESCALATIONS}: the route section names --when-idle in {len(found)} passages")
    words = plain(found[0])
    for element in ("phat-controller reassess", "another stage", "claim", "dispatch_before", "24 hours", "deadline"):
        require(element in words, f"{ESCALATIONS}: the --when-idle passage does not give '{element}'")
    require(re.search(r"\bno (?:pending|new|other) (?:card|stage|work)\b|\bholds? back\b", words),
            f"{ESCALATIONS}: the --when-idle passage does not say that it holds back other starts")


def case_episode_facts():
    body = section(ESCALATIONS, "## Procedure")
    step = body[body.index("2. **Read each one"):body.index("3. **Classify.")]
    for label in ("`Attempt:`", "`Worker starts:`", "`Fixer rounds used:`", "`Pinned:`", "`Spent:`", "`Failed criteria:`"):
        require(label in " ".join(step.split()), f"{ESCALATIONS}: step 2 does not name {label}")
    for label in ("`Worker starts:`", "`Fixer rounds used:`"):
        require(any(label in s and re.search(r"\b(?:when|where|if)\b", plain(s)) for s in sentences(step)),
                f"{ESCALATIONS}: step 2 gives {label} as a line every escalation has")


def case_requeue_keeps_budget():
    body = section(REQUEUE, "## Procedure")
    blocks = [(body[:m.start()].rstrip().split("\n\n")[-1], m[1]) for m in re.finditer(r"(?ms)^```sh\n(.*?)^```", body)
              if "requeue-stage.sh" in m[1]]
    require(blocks and "--keep-budget" in blocks[0][1], f"{REQUEUE}: the first requeue command clears the halt: {blocks[:1]}")
    clears = r"\bwithout --keep-budget\b[^.]*\bclears\b[^.]*\bhalt\b[^.]*\bconsecutive failures\b"
    for before, command in blocks:
        require("--keep-budget" in command or re.search(clears, plain(before)),
                f"{REQUEUE}: a command clears the halt unannounced: {command.strip()}")
        require("--discard" not in command or "--keep-budget" in command, f"{REQUEUE}: the discard command clears the halt: {command.strip()}")
    for sentence in sentences(body):
        if "clears the repo's halt" in plain(sentence):
            require(re.search(r"\bwithout --keep-budget\b|\bplain form\b", plain(sentence)),
                    f"{REQUEUE}: says every requeue clears the halt: {sentence}")
    lines = [line.strip() for _, block in blocks for line in block.splitlines() if "requeue-stage.sh" in line]
    for line in lines:
        require(re.fullmatch(r"\S*requeue-stage\.sh(?: --[a-z-]+)* <repo-root> <stage-id>", line),
                f"{REQUEUE}: a flag does not precede both positional arguments: {line}")
    require("autometta/scripts/requeue-stage.sh <repo-root> <stage-id>" in lines, f"{REQUEUE}: the plain requeue command is gone")
    require("re-run the plain command" not in plain(body), f"{REQUEUE}: 'the plain command' now reads as the form that clears the halt")


def period():
    return plain(section(LOOP, "### The effective period, and why the plist interval is not the whole story"))


def case_effective_period():
    words = period()
    for wrong in ("max(plist_interval, fire_duration)", "longer of the two", "once the interval is shorter than the fire duration"):
        require(wrong not in words, f"{LOOP}: still says '{wrong}'")
    require(not re.search(r"\blaunchd\b[^.]*\bcounts\b", words), f"{LOOP}: states a scheduling rule that the logs do not prove")

    def one(pattern, *others):
        return any(re.search(pattern, s) and all(re.search(o, s) for o in others) for s in sentences(words))

    require(one(r"\bone interval after\b", r"\babout\b", r"\bend"),
            f"{LOOP}: does not say that the next fire starts about one interval after the last one ends")
    require(re.search(r"\blogs\b", words) and re.search(r"\bcard 391\b|\bp-20261224-0b70\b", words),
            f"{LOOP}: does not give the timing as a measurement and name where it was made")
    require(one(r"\bshorter gaps\b", r"\bslow\b", r"\bunexplained\b|\bnot explained\b|\bnot established\b"),
            f"{LOOP}: does not say that the shorter gaps after slow fires are unexplained")
    require(one(r"\bfire_duration \+ plist_interval\b|\bplist_interval \+ fire_duration\b", r"\babout\b", r"\bshort fire"),
            f"{LOOP}: does not limit the sum, as an approximation, to a short fire")
    require(re.search(r"\bsooner\b", words), f"{LOOP}: does not say that a queued scan can start a fire sooner")


def case_snapshot_window():
    text = paragraph(LOOP, "## (j) The state snapshot, and keeping out of the shared tree", "**The snapshot never checks anything out.**")
    words = plain(text)
    require("288" not in words and "opens it" not in words, f"{LOOP}: still counts visits to a window that the code no longer opens, at the old period")
    for kept in ("window", "opened", "2d4dc08", "1efd82a"):
        require(kept in words, f"{LOOP}: the snapshot history lost '{kept}'")


def case_period_keeps_measurements():
    """Control: the facts and the measurement beside the formula stay."""
    words = period()
    for kept in ("does not overlap fires", "300 seconds", "46 seconds", "2026-09-06", "three to five fires"):
        require(kept in words, f"{LOOP}: the section lost '{kept}'")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run in cases.items():
    if only and only != name:
        continue
    try:
        run()
    except (AssertionError, ValueError) as error:
        print(f"FAIL: {CARD}: {name}: {error}", file=sys.stderr)
        failed = True
    else:
        print("PASS", name)
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 447-owed-prose-truth-ups\n'
