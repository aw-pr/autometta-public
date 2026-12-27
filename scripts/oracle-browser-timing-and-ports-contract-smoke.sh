#!/usr/bin/env bash
# Usage: oracle-browser-timing-and-ports-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/373-oracle-browser-timing-and-ports.md
python3 -I - "${1:-all}" <<'PYTHON'
from pathlib import Path
import re
import sys

STAGE = "373-oracle-browser-timing-and-ports"
skill = Path("skills/autometta-oracle/SKILL.md").read_text()


def section(text, heading):
    """Body of the one level-2 heading matching the pattern."""
    found = [part for part in re.split(r"(?m)^## ", text)[1:]
             if re.search(heading, part.split("\n", 1)[0], re.I)]
    if len(found) != 1:
        raise ValueError(f"{len(found)} sections have a heading matching '{heading}', want 1")
    return found[0].split("\n", 1)[1]


def step(number):
    """Numbered step of the Procedure, up to the next step."""
    parts = re.split(r"(?m)^(\d+)\. ", section(skill, r"^procedure$"))
    bodies = [body for key, body in zip(parts[1::2], parts[2::2]) if key == str(number)]
    if len(bodies) != 1:
        raise ValueError(f"the Procedure has {len(bodies)} steps numbered {number}, want 1")
    return bodies[0]


def rules(text):
    """List items and paragraphs, each on one line without markup."""
    units = re.split(r"\n\s*\n|\n(?=\s*(?:[-*]|\d+\.)\s)", text)
    return [" ".join(re.sub(r"[*`]", "", unit).lower().split()) for unit in units if unit.strip()]


def one_rule(text, where, *patterns):
    """One list item or paragraph states every part of the rule."""
    best = min(([p for p in patterns if not re.search(p, unit)] for unit in rules(text)),
               key=len, default=list(patterns))
    if best:
        raise ValueError(f"{where} has no single rule covering all parts; the closest lacks {best}")


def in_order(*headings):
    """The sections with these headings follow one another in this order."""
    titles = re.findall(r"(?m)^## (.*)$", skill)
    places = [next((n for n, title in enumerate(titles) if re.search(h, title, re.I)), -1) for h in headings]
    if -1 in places or places != sorted(places):
        raise ValueError(f"the sections {headings} are missing or out of order")


def linked(text, where, heading):
    """A Markdown link in text resolves to the one section with that heading."""
    section(skill, heading)
    title = next(line[3:] for line in skill.splitlines()
                 if line.startswith("## ") and re.search(heading, line[3:], re.I))
    slug = re.sub(r"[^\w\- ]", "", title.strip().lower()).replace(" ", "-")
    if f"](#{slug})" not in text:
        raise ValueError(f"{where} does not link to #{slug}")


def case_sections_linked():
    for heading in (r"^browser cases$", r"^timed cases$", r"^reference builds$"):
        linked(step(4), "step 4", heading)
        in_order(r"^procedure$", heading, r"disputes the test$")


def browser(*patterns):
    one_rule(section(skill, r"^browser cases$"), "Browser cases", *patterns)


def timed(*patterns):
    one_rule(section(skill, r"^timed cases$"), "Timed cases", *patterns)


def reference(*patterns):
    one_rule(section(skill, r"^reference builds$"), "Reference builds", *patterns)


def case_observer_first():  # P-20261117-1d0f
    browser(r"listener", r"wait", r"before", r"navigation|reload|click", r"trigger")


def case_fragment_reload():  # P-20261113-8b8f
    browser(r"goto", r"fragment", r"\b(no|not|never)\b", r"about:blank|page\.reload", r"every load|each load")


def case_first_match():  # P-20261124-1453
    browser(r"first-match|first match", r"queryselector", r"grep", r"frozen", r"class", r"order")


def case_shadow_roots():  # P-20261219-5460
    browser(r"shadow", r"count", r"after", r"mount", r":visible")


def case_rendered_pixels():  # P-20261124-83fa
    browser(r"computed style", r"\bnot\b", r"pixels", r"webkit", r"chromium", r"lit", r"siblings", r"ancestors")


def case_layout_position():  # P-20261124-8f85
    browser(r"layout", r"steady|stable|jump", r"position", r"state", r"width")


def case_range_fill():  # P-20261124-f642
    browser(r"fill\(", r"range", r"round", r"step")


def case_keyboard_start():  # P-20261214-1c7a
    browser(r"keyboard", r"before", r"click", r"\btab\b", r"enter", r"skipped", r"invisible")


def case_no_js_pointer():  # P-20261214-2bf7
    browser(r"no-javascript|no-js|javascript (disabled|off)", r"banner", r"scroll", r"\b(never|not)\b[^.]*forc", r"hid")


def case_gpu_hash():  # P-20261220-1086
    browser(r"hash", r"gpu", r"\bten\b", r"cold loads", r"before", r"any of three", r"tolerance", r"record")


def case_same_run_base():  # P-20261219-f0ab
    timed(r"\bbase\b", r"same run", r"\bratio (to|against)\b", r"baseline", r"literal on the card", r"\b(never|not)\b", r"absolute", r"seat priority", r"taskpolicy -c utility")
    timed(r"fixed wait", r"state", r"timing literal")
    timed(r"passing reference", r"browser contract", r"seat priority", r"before")


def case_idle_wait():  # P-20261220-8d9e
    timed(r"five[- ]minute", r"idle", r"before every|before each", r"first", r"reading", r"wait alone", r"end of a long")


def case_verifier_decides():  # P-20261219-6e84
    timed(r"verifier", r"decide", r"worker", r"readings", r"\bnever\b|\bnot\b", r"both|each")


def case_gpu_holders():  # P-20261220-ab19
    timed(r"before", r"uptime", r"ioreg -r -c agxdeviceuserclient -d 1", r"twice", r"ten seconds", r"accumulatedgputime",
          r"idle", r"window server", r"one second", r"training", r"\bname\b", r"paused", r"docs/lessons\.md")
    timed(r"seat that runs", r"workspace-write", r"ioreg", r"\b(not|cannot|never)\b[^.]*\bps\b", r"process table", r"host seat")
    lessons = Path("docs/lessons.md").read_text()
    body = section(lessons, r"shared-host")
    if re.search(r"headless gotcha", next(line for line in lessons.splitlines()
                                          if re.match(r"## .*shared-host", line, re.I)), re.I):
        raise ValueError("the shared-host lesson is numbered as a headless gotcha")
    one_rule(body, "the shared-host lesson", r"2026-12-20", r"15:22z", r"17:31z", r"1\.9", r"training", r"load", r"\bpaus")
    one_rule(body, "the shared-host lesson", r"before", r"gpu", r"\bname\b", r"timed cases")


def case_served_worktree():  # P-20261221-0ecf
    reference(r"worktree", r"read-only", r"served", r"mutation|bite", r"scratch copy")


def case_every_tier():  # P-20261221-4f70
    reference(r"before drafting", r"counter", r"\bbase\b", r"every tier|each tier", r"unexplained")


def case_bounded_review():  # P-20261221-5428
    reference(r"cross-family", r"before", r"reachable", r"shipped", r"accepted limits", r"incidence", r"named fixes")


def case_independent_value():  # P-20261221-5428, P-20261221-c871
    reference(r"region", r"maths", r"independently continued", r"any exact solution")


cases = {name.removeprefix("case_"): run for name, run in list(globals().items())
         if name.startswith("case_")}
selected = sys.argv[1]
if selected != "all" and selected not in cases:
    sys.exit(f"unknown case {selected}")
failed = False
for name, run in cases.items():
    if selected in ("all", name):
        try:
            run()
        except ValueError as error:
            print(f"FAIL: {STAGE}: {name}: {error}", file=sys.stderr)
            failed = True
        else:
            print(f"PASS {name}")
sys.exit(int(failed))
PYTHON
# AUTOMETTA-CONTRACT-END

printf 'PASS: 373-oracle-browser-timing-and-ports\n'
