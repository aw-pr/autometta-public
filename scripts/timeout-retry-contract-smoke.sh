#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/295-timeout-retry.md
python3 -I - <<'PY'
import pathlib, re, sys

def require(ok, reason):
    if not ok:
        sys.exit("FAIL: 295-timeout-retry: " + reason)

prompt = pathlib.Path("templates/verifier-prompt.md").read_text()
method = re.search(r"(?ms)^## Required method\n(.*?)^## Output destination$", prompt)
require(method, "required method missing")
rule = re.search(r"(?ms)^6\. (.*?)^7\. ", method[1])
require(rule, "required check rule missing")
bullets = re.findall(r"(?ms)^    - (.*?)(?=^    - |\Z)", rule[1])
policy = [" ".join(b.lower().replace("**", "").replace("`", "").split())
          for b in bullets if "regression" in b.lower()]
require(len(policy) == 1, "expected one regression retry instruction under item 6")
for phrase in ("may retry a regression test once", "only if the sole failure was a timeout",
               "no assertion failure", "same command", "unchanged candidate",
               "same timeout", "report both runs", "additional_findings",
               "only a passing retry", "otherwise record fail",
               "existing behaviour", "subscriber suite", "test runner",
               "never retry the freeze check", "item 11", "concurrency probes"):
    require(phrase in policy[0], "missing instruction: " + phrase)
require("each failed required check its own extra FAIL entry" in method[1],
        "lost required check verdict rule")
locks = re.search(r"(?ms)^11\. (.*?)^12\. ", method[1])
require(locks and "Retry only diagnosed transient lock contention, with a total lock wait "
        "of at most 10 seconds including all retries." in locks[1],
        "lost item 11 transient lock rule or cumulative limit")
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 295-timeout-retry'
