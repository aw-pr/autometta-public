#!/usr/bin/env bash
# Usage: yolo-start-checks-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
export AUTOMETTA_HOME="$home" PHAT_CONTROLLER_HOME="$home"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/271-yolo-start-checks.md
python3 -IB - "$root" "${1:-}" <<'PY'
import hashlib
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
only = sys.argv[2]
SKILL = "skills/yolo/SKILL.md"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def flat(text):
    return " ".join(text.replace("**", "").split())


def section(text, heading):
    match = re.search(rf"^## {re.escape(heading)}[^\n]*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return match.group(1) if match else ""


def items(sec):
    """Top-level numbered items, each with its nested lines."""
    found = re.split(r"(?m)^(?=\d+\. )", sec)
    return [flat(part) for part in found if re.match(r"\d+\. ", part)]


def step(sec, number):
    return [item for item in items(sec) if item.startswith(f"{number}. ")]


def item_numbers(sec):
    return [int(n) for n in re.findall(r"(?m)^(\d+)\. ", sec)]


def bullets(sec):
    """Bullets at any indent; a bullet runs to the next bullet, item or blank line."""
    out, current = [], None
    for line in sec.splitlines():
        if re.match(r"\s*- ", line):
            if current is not None:
                out.append(current)
            current = line
        elif current is not None and line.strip() and not re.match(r"\d+\. ", line) and not line.startswith("|"):
            current += " " + line
        else:
            if current is not None:
                out.append(current)
            current = None
    if current is not None:
        out.append(current)
    return [flat(b) for b in out]


def paragraphs(sec):
    """Prose blocks only: no list, table or fenced block."""
    blocks = [block for block in re.split(r"\n\s*\n", sec) if block.strip()]
    keep = []
    for block in blocks:
        first = block.lstrip().splitlines()[0]
        if re.match(r"(- |\d+\. |\||```)", first):
            continue
        keep.append(flat(block))
    return keep


def need(units, anchor, terms, where):
    anchored = [u for u in units if re.search(anchor, u, re.I)]
    require(anchored, f"{where}: no single passage names /{anchor}/")
    best = None
    for unit in anchored:
        missing = [t for t in terms if not re.search(t, unit, re.I)]
        if not missing:
            return
        if best is None or len(missing) < len(best):
            best = missing
    raise AssertionError(f"{where}: the passage naming /{anchor}/ lacks /{best[0]}/")


def rejects(check, near_miss, label):
    try:
        check(near_miss)
    except AssertionError:
        return
    raise AssertionError(f"negative control accepted: {label}")


def doc(*parts):
    return "\n".join(f"## {heading}\n\n{body}\n" for heading, body in parts)


# --- per-proposal checks ---------------------------------------------------

def check_power(text):
    sec = section(text, "Before the operator leaves")
    need(step(sec, 4), r"pmset", [r"pmset -g assertions", r"\blid\b", r"idle[- ]sleep", r"awake",
                                r"stop time", r"operator", r"caffeinate -s"], "Before the operator leaves, step 4 power check")
    held = [s for s in re.split(r"(?<=[.;:])\s+", " ".join(step(sec, 4))) if "caffeinate -s" in s]
    require(any(re.search(r"(?<![\w-])-t\b", s) for s in held),
            "step 4: no sentence naming caffeinate -s bounds it with -t")
    require(any(re.search(r"start prompt", s, re.I) for s in held),
            "step 4: no sentence naming caffeinate -s limits it to agreement at the start prompt")
    require(any(re.search(r"stop time", s, re.I) for s in held),
            "step 4: no sentence naming caffeinate -s bounds it to the stop time")
    require(re.search(r"\blog", " ".join(step(sec, 4)), re.I), "step 4 does not say the held assertion is logged")


def check_ask_timing(text):
    sec = section(text, "Before the operator leaves")
    need(step(sec, 2), r"start questions", [r"before[^.]{0,40}queu", r"recomput|recalculat", r"stop time",
                                          r"passed|stale", r"confirm"], "Before the operator leaves, step 2")


def check_failure_cap(text):
    sec = section(text, "Before the operator leaves")
    need(bullets(sec), r"consecutive_failure_cap", [r"consecutive_failures\b", r"run sheet", r"failure-cap", r"how many|absorb",
                                                    r"start report|warn"], "start questions, failure cap")


def check_scheduled_job(text):
    sec = section(text, "Before the operator leaves")
    need(bullets(sec), r"scheduled", [r"session", r"stop time", r"autometta hold", r"--at"],
         "start questions, scheduled job")


def check_template_run(text):
    sec = section(text, "Recording what the run taught")
    blocks = [b for b in re.findall(r"```sh\n(.*?)```", sec, re.S) if "proposals.sh add" in b]
    require(len(blocks) == 1, f"expected one proposals.sh add template, got {len(blocks)}")
    block = blocks[0]
    require("--evidence" in block, "the template lost --evidence")
    require("--run <run-id>" not in block, "the template still passes --run <run-id>")
    if "--run" in block:
        require("run-YYYYMMDD-HHMMSS" in sec, "the template keeps --run without naming the run-YYYYMMDD-HHMMSS form")


def check_one_shot_timer(text):
    units = []
    for heading in ("Before the operator leaves", "Session holds"):
        sec = section(text, heading)
        units += items(sec) + bullets(sec) + paragraphs(sec)
    need(units, r"launchctl submit", [r"restart", r"\bonce\b|single", r"remov|clean", r"fire time", r"operator"],
         "timer outside the harness")


def check_temporary_runner(text):
    units = []
    for heading in ("Before the operator leaves", "Standing authority", "Deciding alone"):
        sec = section(text, heading)
        units += items(sec) + bullets(sec) + paragraphs(sec)
    need(units, r"runner", [r"harmless", r"child", r"parent (job )?(exits|ends)|parent has (exited|ended)|outliv",
                            r"AbandonProcessGroup", r"tick"],
         "temporary runner")


def check_evidence_index(text):
    sec = section(text, "Standing authority")
    need(paragraphs(sec) + bullets(sec), r"evidence index",
         [r"verifier is running|verifier runs|running verifier|while a verifier|while verification|"
          r"verification is running|verifier[^.]{0,20}in flight", r"state/uat/", r"criterion",
          r"`evidence` route|evidence route|reassess", r"implementation attempt"],
         "Standing authority, evidence index")


# --- regression checks -----------------------------------------------------

STEP_LEADS = {1: r"Take the picture", 2: r"Ask the start questions", 3: r"Apply the answers",
              4: r"Check that events can reach you", 5: r"Arm the backstop", 6: r"Open the run log"}


def check_steps(text):
    sec = section(text, "Before the operator leaves")
    require(item_numbers(sec) == [1, 2, 3, 4, 5, 6], f"steps are numbered {item_numbers(sec)}, want 1 to 6")
    found = items(sec)
    for number, lead in STEP_LEADS.items():
        require(re.match(rf"{number}\. {lead}", found[number - 1]), f"step {number} no longer starts '{lead}'")
    require("wakeups.sh enable" in found[3], "step 4 no longer holds the wakeups.sh enable command")


NEVER_SHA = "79f41fe06e3e448091d29953c68b41731a0eccfa5c987ca257d888fbbfeb600f"
DECIDING_ROWS_SHA = "af73d7a1e919399d946be62e1f3bf7e6425bf58b95bcaa286c6772e991802c3a"
HALT_ROWS_SHA = "984c5048970f94468b1363bec1123120af96f20f276c3b266bb18355c391b08b"
AUTHORITY_SHA = "00cb804331d114d3c6b63ad2098bef70e285a26496c529458f0d82c016a42005"
AUTHORITY_LEADS = ["Choose the recovery route autonomously.", "Act first, report in the log.",
                   "Clear a halt on the attended repo", "Land clean work."]


def sha(text):
    return hashlib.sha256(text.encode()).hexdigest()


def never_list(text):
    sec = section(text, "Hard stops")
    match = re.search(r"Never, whatever the evidence says:\n(.*?)\n\s*\n(?=End the run)", sec, re.S)
    return flat(match.group(1)) if match else ""


def table_rows(text, heading):
    return flat("\n".join(line for line in section(text, heading).splitlines() if line.startswith("|")))


def authority_bullets(text):
    sec = section(text, "Standing authority")
    return " ".join(b for b in bullets(sec) if b.startswith("- "))


def check_scope(text):
    require(never_list(text), "Hard stops lost its 'Never, whatever the evidence says' list")
    require(sha(never_list(text)) == NEVER_SHA, "the Hard stops 'Never' list changed")
    require(sha(table_rows(text, "Deciding alone")) == DECIDING_ROWS_SHA, "the Deciding alone table changed")
    require(sha(table_rows(text, "Halts")) == HALT_ROWS_SHA, "the Halts table changed")
    leads = re.findall(r"(?m)^- \*\*(.+?)\*\*", section(text, "Standing authority"))
    require(leads == AUTHORITY_LEADS, f"the Standing authority bullets changed: {leads}")
    require(sha(authority_bullets(text)) == AUTHORITY_SHA, "the Standing authority bullet text changed")
    front = text.split("\n---", 1)[0]
    require("with a run already queued" in flat(front), "the description no longer needs a run already queued")


# --- near-miss fixtures (each must be rejected) ------------------------------

BEFORE = "Before the operator leaves"
NEAR = {
    "power": doc((BEFORE, "4. **Check that events can reach you.** Read `pmset -g assertions`; tell the operator.\n"
                          "5. **Arm.** A lid close beats an idle-sleep assertion; keep the host awake to the stop time.")),
    "ask_timing": doc((BEFORE, "2. **Ask the start questions.** Ask before queueing the run.\n"
                               "3. **Apply.** Recompute the stop time if it has passed and confirm it.")),
    "failure_cap": doc((BEFORE, "2. **Ask.** Questions:\n   - **Failures:** read `consecutive_failure_cap` and `consecutive_failures`; say how many\n"
                                "     the queue can absorb.\n   - **Run sheet:** compare with the run sheet; a failure-cap\n"
                                "     mismatch is a warning in the start report.")),
    "scheduled_job": doc((BEFORE, "2. **Ask.** Questions:\n   - **Scheduled work:** name a scheduled job before the stop time.\n"
                                  "   - **Hold:** offer `autometta hold <repo> --at` ahead of the session use.")),
    "template_run": doc(("Recording what the run taught",
                         "Use run-YYYYMMDD-HHMMSS.\n\n```sh\nscripts/proposals.sh add --evidence <log id>#<n> \\\n"
                         "  --run <run-id>\n```")),
    "template_run_bare": doc(("Recording what the run taught",
                              "```sh\nscripts/proposals.sh add --evidence <log id>#<n> --run <log id>\n```")),
    "one_shot_timer": doc((BEFORE, "5. **Arm the backstop.** A `launchctl submit` job set up by the operator restarts "
                                   "after it exits.\n6. **Open.** Check it ran once, remove it and log its fire time.")),
    "temporary_runner": doc(("Deciding alone", "- **Runner.** A runner the operator set up, not the tick.\n"
                                               "- **Child.** Show a harmless child writes after its parent exits.")),
    "evidence_index": doc(("Standing authority", "- **Land clean work.** Merge."),
                          ("Deciding alone", "Write an evidence index under `state/uat/<stage>/` naming each criterion "
                                             "while a verifier is running; use the `evidence` route, not an implementation attempt.")),
}


CAFFEINATE_NEAR = {
    "unbounded": "Read `pmset -g` and `pmset -g assertions`. A lid close beats an idle-sleep assertion; tell the operator "
                 "and agree how the host stays awake to the stop time. If agreed at the start prompt, hold "
                 "`caffeinate -s` until the stop time and log it.",
    "not agreed": "Read `pmset -g` and `pmset -g assertions`. A lid close beats an idle-sleep assertion; tell the operator "
                  "and agree how the host stays awake to the stop time. If the host sleeps, hold `caffeinate -s -t "
                  "<seconds>` until the stop time and log it.",
}


def case_power_check():
    check_power((root / SKILL).read_text())
    rejects(check_power, NEAR["power"], "power terms split across two items")
    for label, body in CAFFEINATE_NEAR.items():
        rejects(check_power, doc((BEFORE, "4. **Check that events can reach you.** " + body)), f"caffeinate {label}")


def case_ask_before_queueing():
    check_ask_timing((root / SKILL).read_text())
    rejects(check_ask_timing, NEAR["ask_timing"], "timing terms split across two items")


def case_failure_cap_at_admission():
    check_failure_cap((root / SKILL).read_text())
    rejects(check_failure_cap, NEAR["failure_cap"], "failure cap terms split across two bullets")


def case_scheduled_job_question():
    check_scheduled_job((root / SKILL).read_text())
    rejects(check_scheduled_job, NEAR["scheduled_job"], "scheduled job terms split across two bullets")


def case_proposal_template_run():
    check_template_run((root / SKILL).read_text())
    rejects(check_template_run, NEAR["template_run"], "--run <run-id> kept beside the named form")
    rejects(check_template_run, NEAR["template_run_bare"], "--run kept with no valid form named")


def case_one_shot_timer():
    check_one_shot_timer((root / SKILL).read_text())
    rejects(check_one_shot_timer, NEAR["one_shot_timer"], "timer terms split across two items")


def case_temporary_runner():
    check_temporary_runner((root / SKILL).read_text())
    rejects(check_temporary_runner, NEAR["temporary_runner"], "runner terms split across two bullets")


def case_evidence_index():
    check_evidence_index((root / SKILL).read_text())
    rejects(check_evidence_index, NEAR["evidence_index"], "evidence index outside Standing authority")


def case_steps_kept():
    text = (root / SKILL).read_text()
    check_steps(text)
    rejects(check_steps, text.replace("\n5. **Arm the backstop.**", "\n6. **Arm the backstop.**"), "a renumbered step")


def case_scope_unchanged():
    text = (root / SKILL).read_text()
    check_scope(text)
    rejects(check_scope, text.replace("- clear a delivery error;\n", ""), "a Never bullet removed")
    rejects(check_scope, text.replace("| Evidence does not settle it | Park. |",
                                      "| Evidence does not settle it | Decide. |"), "a Deciding alone row changed")
    rejects(check_scope, text.replace("and `HOLD` stands.", "and `HOLD` waits."), "a Standing authority bullet body changed")


cases = dict(power_check=case_power_check, ask_before_queueing=case_ask_before_queueing,
             failure_cap_at_admission=case_failure_cap_at_admission,
             scheduled_job_question=case_scheduled_job_question,
             proposal_template_run=case_proposal_template_run,
             one_shot_timer=case_one_shot_timer, temporary_runner=case_temporary_runner,
             evidence_index=case_evidence_index, steps_kept=case_steps_kept, scope_unchanged=case_scope_unchanged)
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = []
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, OSError) as err:
        print(f"FAIL: 271-yolo-start-checks: {name}: {err}", file=sys.stderr)
        failed.append(name)
        continue
    print("PASS", name)
sys.exit(1 if failed else 0)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 271-yolo-start-checks\n'
