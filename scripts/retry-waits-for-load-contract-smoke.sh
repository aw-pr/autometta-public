#!/usr/bin/env bash
# Frozen contract test for stage card 417: the verifier's one timeout retry
# waits for a busy host first. Offline; reads templates/verifier-prompt.md.
# Run one case with: $0 <case>.
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/417-retry-waits-for-load.md
python3 -I - "$(dirname "$0")/.." "$@" <<'PY'
import pathlib, re, sys

root = pathlib.Path(sys.argv[1])
case = ""

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 417-retry-waits-for-load: {case}: {reason}")

raw = (root / "templates/verifier-prompt.md").read_text()
prompt = re.sub(r"<!--.*?-->", "", raw, flags=re.S)

def flat(text):
    return " ".join(text.lower().replace("**", "").replace("`", "").split())

def retry_rule():
    item = re.search(r"(?ms)^6\. (.*?)^7\. ", prompt)
    require(item, "item 6 is missing")
    bullets = [flat(b) for b in re.findall(r"(?ms)^    - (.*?)(?=^    - |\Z)", item[1])]
    bullets = [b for b in bullets if "may retry a regression test once" in b]
    require(len(bullets) == 1, f"item 6 holds {len(bullets)} retry rules, want 1")
    return re.split(r"(?<=[.])\s+", bullets[0])

def only(sentences, reason, *patterns):
    found = [s for s in sentences if all(re.search(p, s) for p in patterns)]
    require(len(found) == 1, f"{reason}: {len(found)} sentences, want 1")
    return found[0]

def reads_load():
    only(retry_rule(), "no sentence reads the load before the retry", r"\bbefore\b.*\bretry", r"\buptime\b")

def waits():
    wait = only(retry_rule(), "no sentence waits for a busy host", r"\bone-minute load\b", r"\bcores?\b|\bcore count\b",
                r"\bexceeds\b|\babove\b", r"\bwait\b")
    require(re.search(r"\b(?:at most|up to|no more than) (?:ten|10) minutes\b", wait), "the wait has no ten-minute limit")
    require(re.search(r"\buntil (?:it|the load)\b[^,]*\b(?:no longer (?:does|exceeds)|falls|drops|is at or below)", wait), "it does not wait until the load has fallen")
    require("logical core" in wait, "it does not say which core count")
    require(re.search(r"\bbudget\b.*\bretry\b.*\bthen\b", wait), "the wait may use the budget the retry needs")
    require(re.search(r"\bthen (?:retry|repeat)\b.*\b(?:either way|regardless|whatever)", wait), "it does not say to retry after the wait either way")
    require(not re.search(r"\b(?:not|never|without|unless)\b", wait), "the wait sentence is negated")

def reports():
    only(retry_rule(), "no sentence reports the load before and after the wait", r"\breport\b|\brecord\b", r"\bload\b",
         r"\bfirst and last\b|\bbefore and after\b")

def once():
    """The wait buys no second retry, no longer limit and no new excuse."""
    text = " ".join(retry_rule())
    for kept in ("only if the sole failure was a timeout at the test's or test runner's configured limit",
                 "load, silence, exit 124 alone, an external wrapper deadline", "cannot qualify",
                 "the same timeout and the same tool limits",
                 "repeat only within the remaining verifier budget, with no second retry, raised limit or extra dispatch",
                 "report both runs in additional_findings", "otherwise record fail for the unresolved required check under item 9"):
        require(kept in text, f"the rule lost '{kept}'")
    require(len(raw.encode()) <= 16000, "the template is over card 333's 16000 bytes")

def elsewhere():
    outside = flat(prompt).replace(" ".join(retry_rule()), "")
    require("uptime" not in outside, "a load rule stands outside the retry rule")

cases = [reads_load, waits, reports, once, elsewhere]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    match[0]()
print(f"PASS: 417-retry-waits-for-load ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
