#!/usr/bin/env bash
# Frozen contract for stage card 420. The failure report lists a stage that
# landed only after a failure, with its cause and extra spend, and the
# first-attempt report gives one answer in every clone of the same history.
#
# Usage: reports-show-recovered-failures-contract-smoke.sh [CASE...]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/420-reports-show-recovered-failures.md
python3 -IB - "$root" "$scratch" "$@" <<'PY'
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import subprocess
import sys

root, scratch, chosen = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
NOW = datetime.now(timezone.utc)
MIDNIGHT = NOW.replace(hour=0, minute=0, second=0, microsecond=0)


class Wrong(Exception):
    pass


def check(ok, reason):
    if not ok:
        raise Wrong(reason)


def run(*argv):
    done = subprocess.run([str(a) for a in argv], capture_output=True, text=True)
    check(done.returncode == 0, f"{Path(str(argv[0])).name} exited {done.returncode}: {done.stderr[-300:]}")
    return done.stdout


def stamp(minutes, base=None):
    return ((base or NOW - timedelta(hours=1)) + timedelta(minutes=minutes)).strftime("%Y-%m-%dT%H:%M:%SZ")


# --- first-attempt-history.sh -----------------------------------------------

clock = 1790000000


def git(repo, *args):
    global clock
    clock += 60
    env = dict(os.environ, GIT_AUTHOR_DATE=f"@{clock} +0000", GIT_COMMITTER_DATE=f"@{clock} +0000",
               GIT_CONFIG_NOSYSTEM="1")
    done = subprocess.run(["git", "-C", str(repo), "-c", "user.name=Smoke", "-c", "user.email=smoke@local",
                           "-c", "commit.gpgsign=false", *args], capture_output=True, text=True, env=env)
    check(done.returncode == 0, f"fixture git {args[0]}: {done.stderr}")
    return done.stdout.strip()


def commit(repo, subject, *trailers):
    body = ["-m", "\n".join(trailers)] if trailers else []
    git(repo, "commit", "-q", "--allow-empty", "-m", subject, *body)


def land(repo, stage, counts=None, tokens="1000"):
    trailers = ["Autometta-Worker: Worker <worker@local>", "Autometta-Verifier: Verifier <verifier@local>"]
    if counts:
        trailers += [f"Autometta-Tokens: {tokens} ({counts})", "Autometta-Cost-Est: 1.00 USD"]
    commit(repo, f"{stage}: Landed", *trailers)


def ledger(repo, stage, *events):
    path = Path(repo) / "state" / "uat" / stage
    path.mkdir(parents=True)
    path.joinpath("attempts.jsonl").write_text("".join(
        json.dumps(dict(event, v=1, seq=n, stage=stage, source="live")) + "\n"
        for n, event in enumerate(events, 1)))


def started(*roles):
    return [dict(event=f"{role}_started") for role in roles]


def verdict(value, *classes, failed=()):
    rows = [dict(id=n, failure_class=c) for n, c in enumerate(classes, 1)]
    return dict(event="verdict", verdict=value, failed=rows if classes or value == "PASS" else failed)


def side(repo, name, subject):
    git(repo, "checkout", "-q", "-b", name, "dev")
    commit(repo, subject)
    git(repo, "checkout", "-q", "dev")


BORN = {}


def files(repo):
    return {str(path): path.read_bytes() for path in Path(repo).rglob("*") if path.is_file()}


def card(repo, stage, rebriefs=0):
    path = Path(repo) / "stage-cards" / f"{stage}.md"
    path.parent.mkdir(exist_ok=True)
    path.write_text(f"# Stage card: {stage}\n" + "\n## Re-brief\n\nAmended.\n" * rebriefs)


def clones():
    here, there = scratch / "here", scratch / "there"
    if here.exists():
        return here, there
    here.mkdir()
    git(here, "init", "-q", "-b", "dev")
    (here / ".gitignore").write_text("state/\n")
    git(here, "add", ".gitignore")
    commit(here, "start")
    land(here, "19-legacy")
    land(here, "20-clean", "1 attempt")
    commit(here, "21-fixed: record fixer round 1")
    land(here, "21-fixed", "1 attempt, 1 fixer round")
    land(here, "22-again", "3 attempts, 1 unread", tokens="1000+")
    land(here, "23-reverified", "1 attempt")
    commit(here, "24-corrected: referee round 1 (correct)", "Autometta-Referee: Referee <referee@local>")
    land(here, "24-corrected", "1 attempt")
    commit(here, "25-amended: referee round 1 (amend)", "Autometta-Referee: Referee <referee@local>")
    commit(here, "25-amended: referee round 2 (amend)", "Autometta-Referee: Referee <referee@local>")
    land(here, "25-amended", "2 attempts, 2 fixer rounds")
    card(here, "20-clean")
    card(here, "26-rebriefed", rebriefs=1)
    git(here, "add", "stage-cards")
    commit(here, "26-rebriefed: phat-controller re-brief citing abc123")
    land(here, "26-rebriefed", "1 attempt")
    git(scratch, "clone", "-q", str(here), str(there))
    # What only the clone that ran the stages holds.
    side(here, "wip/19-legacy-attempt-1", "wip(19-legacy): attempt 1, verifier FAIL")
    side(here, "wip/21-fixed-attempt-1", "wip(21-fixed): attempt 1, verifier FAIL")
    side(here, "wip/23-reverified-attempt-1", "wip(23-reverified): attempt 1, verifier FAIL")
    side(here, "side/20", "20-clean: referee round 1 (correct)")
    side(here, "side/25", "25-amended: referee round 3 (correct)")
    side(here, "side/20-again", "20-clean: phat-controller re-brief citing abc123")
    card(here, "20-clean", rebriefs=2)
    card(there, "26-rebriefed")
    ledger(here, "20-clean", *started("worker", "verifier", "verifier"), verdict("PASS"))
    ledger(here, "21-fixed", *started("worker", "verifier"), verdict("FAIL", "implementation"),
           dict(event="fixer_round", round=1), *started("verifier"), verdict("PASS"))
    ledger(here, "22-again", *started("worker", "verifier"), verdict("PASS"))
    ledger(here, "23-reverified", *started("worker", "verifier"), verdict("FAIL", "environment"),
           dict(event="referee_dispatched", round=1), *started("verifier"), verdict("PASS"))
    BORN.update({here: files(here), there: files(there)})
    return here, there


def first(repo, *args):
    return run(root / "scripts" / "first-attempt-history.sh", repo, *args)


def stages(repo):
    return {row["stage_id"]: row for row in json.loads(first(repo, "--json"))["stages"]}


LANDING = ("20-clean", "21-fixed", "22-again", "23-reverified", "24-corrected", "25-amended",
           "26-rebriefed")


def agree():
    here, there = clones()
    ours, theirs = stages(here), stages(there)
    for stage in LANDING:
        a, b = ({k: v for k, v in rows[stage].items() if k != "local"} for rows in (ours, theirs))
        check(a == b, f"{stage} differs between two clones of one history: {a} against {b}")


def from_landing():
    here, _ = clones()
    rows = stages(here)
    want = {  # wip_attempts, fixer_rounds, referee_changes, first_attempt_clean
        "20-clean": (0, 0, 0, True),
        "21-fixed": (0, 1, 0, False),
        "22-again": (2, 0, 0, False),
        "23-reverified": (0, 0, 0, True),
        "24-corrected": (0, 0, 1, False),
        "25-amended": (1, 2, 2, False),
        "26-rebriefed": (0, 0, 0, False),
    }
    for stage, expected in (("20-clean", (0, 0)), ("26-rebriefed", (1, 1))):
        got = (rows[stage]["rebriefs"], rows[stage]["controller_rebriefs"])
        check(got == expected, f"{stage} re-briefs read {got} at its landing, expected {expected}")
    for stage, expected in want.items():
        row = rows[stage]
        got = tuple(row.get(k) for k in ("wip_attempts", "fixer_rounds", "referee_changes", "first_attempt_clean"))
        check(got == expected, f"{stage} reads {got}, expected {expected}")
        check(row.get("evidence") == "landing", f"{stage} evidence is {row.get('evidence')!r}")


def legacy():
    here, there = clones()
    ours, theirs = stages(here)["19-legacy"], stages(there)["19-legacy"]
    check(ours["wip_attempts"] == 1 and ours["first_attempt_clean"] is False, "a landing without the token trailer lost its wip evidence")
    check(theirs["first_attempt_clean"] is True, "a clone without the wip ref no longer reads clean")
    for row in (ours, theirs):
        check(row.get("evidence") == "wip", "a stage judged from local wip refs does not say so")
        check((row.get("fixer_rounds"), row.get("referee_changes")) == (None, None),
              "a landing with no token trailer claims a fixer or referee count")


def local():
    here, there = clones()
    ours, theirs = stages(here), stages(there)
    want = {"20-clean": (2, 0), "21-fixed": (2, 0), "22-again": (1, 0), "23-reverified": (2, 1)}
    for stage, (verifiers, referees) in want.items():
        got = ours[stage].get("local")
        check(got == dict(verifier_dispatches=verifiers, referee_dispatches=referees),
              f"{stage} local record reads {got}")
    for rows, names in ((ours, ("24-corrected", "19-legacy")), (theirs, tuple(theirs))):
        for stage in names:
            check("local" in rows[stage] and rows[stage]["local"] is None, f"{stage} has no ledger here and does not say null")


def table():
    here, there = clones()
    ours, theirs = first(here).splitlines(), first(there).splitlines()
    check(ours[0] == "stage_id\tlanded_commit\twip_attempts\trebriefs\tcontroller_rebriefs\tfirst_attempt_clean",
          "the column header changed")
    common = "judged from the landing commit: 2 of 7 clean (29%)"
    counts = "landing commits record: 2 stages with a fixer round, 2 with a referee change, 2 with a further worker attempt"
    for lines in (ours, theirs):
        for line in (common, counts):
            check(lines.count(line) == 1, f"missing line: {line}")
    check(ours.count("judged from local wip/ refs: 0 of 1 clean (0%)") == 1, "the older landings are not counted apart")
    check(theirs.count("judged from local wip/ refs: 1 of 1 clean (100%)") == 1, "the older landings are not counted apart in the other clone")
    check(ours.count("this checkout only: 4 stages with an attempt ledger, 3 needed another verifier, 1 a referee") == 1,
          "the local record is not summarised as local")
    check(theirs.count("this checkout only: 0 stages with an attempt ledger, 0 needed another verifier, 0 a referee") == 1,
          "a clone with no ledgers does not say so")
    since = first(here, "--since", "24").splitlines()
    check("judged from the landing commit: 0 of 3 clean (0%)" in since, "--since does not restrict the landing line")
    check("judged from local wip/ refs: 0 of 0 clean (n/a)" in since, "--since does not restrict the wip line")


# --- failures-history.sh ----------------------------------------------------

def cost(stage, role, minute, tokens, result="pass", base=None):
    split = dict(input_tokens=tokens, cached_input_tokens=0, output_tokens=0) if tokens is not None else {}
    return dict(ts=stamp(minute, base), stage_id=stage, role=role, identity="Worker <worker@local>", result=result,
                total_tokens=tokens, usage_status="recorded" if tokens is not None else "unknown",
                cost_usd_est=1.0, **split)


def subscriber(name, statuses, rows, ledgers=(), enabled=True):
    repo = scratch / name
    if repo.exists():
        return repo
    (repo / "state").mkdir(parents=True)
    (repo / ".autometta.local.yaml").write_text("version: 1\n")
    (scratch / "controller" / "subscribers" / f"{name}.yaml").write_text(
        f'repo_path: "{repo}"\nmanifest_path: "{repo}/.autometta.local.yaml"\nweight: 100\n'
        f'enabled: {"true" if enabled else "false"}\n')
    (repo / "state" / "state.yaml").write_text(json.dumps(dict(version=1, current_stage=None, stages=[
        dict(id=i, status=s, worker="Worker <worker@local>", verifier="Verifier <verifier@local>")
        for i, s in statuses.items()])))
    (repo / "state" / "cost-log.jsonl").write_text("".join(json.dumps(row) + "\n" for row in rows))
    for stage, *events in ledgers:
        ledger(repo, stage, *events)
    BORN[repo] = files(repo)
    return repo


OLD = MIDNIGHT - timedelta(days=6, minutes=30)
EDGE = MIDNIGHT - timedelta(days=6)


def batch():
    done = "completed"
    return subscriber("batch", {
        "30-fixed": done, "31-reverified": done, "32-aborted": done, "33-clean": done, "34-old": done,
        "35-open": "verifier_failed", "36-mixed": done, "37-bare": done, "38-unrecorded": done,
        "39-refused": done, "40-edge": done, "41-mismatched": done,
    }, [
        cost("41-mismatched", "worker", 29, 1000), cost("41-mismatched", "verifier", 30, 2, "fail"),
        cost("41-mismatched", "verifier", 31, 8000),
        cost("34-old", "worker", 0, 1, base=OLD), cost("34-old", "verifier", 1, 1, "fail", base=OLD),
        cost("34-old", "verifier", 2, 1, base=OLD),
        cost("40-edge", "worker", 0, 1, base=OLD), cost("40-edge", "verifier", 0, 5, "fail", base=EDGE),
        cost("40-edge", "verifier", 1, 1, base=EDGE),
        cost("30-fixed", "worker", 0, 1000), cost("30-fixed", "verifier", 1, 200, "fail"),
        cost("30-fixed", "fixer", 2, 40), cost("30-fixed", "verifier", 3, 8000),
        cost("31-reverified", "worker", 4, 1000), cost("31-reverified", "verifier", 5, 300, "fail"),
        cost("31-reverified", "referee", 6, 60), cost("31-reverified", "verifier", 7, 8000),
        cost("32-aborted", "worker", 8, 1000), cost("32-aborted", "verifier", 9, 7, "aborted"),
        cost("32-aborted", "verifier", 10, 8000),
        cost("33-clean", "worker", 11, 1000), cost("33-clean", "verifier", 12, 8000),
        cost("35-open", "worker", 13, 1000), cost("35-open", "verifier", 14, 500, "fail"),
        cost("36-mixed", "worker", 15, 1000), cost("36-mixed", "verifier", 16, 10, "fail"),
        cost("36-mixed", "worker", 17, 1000), cost("36-mixed", "verifier", 18, 20, "fail"),
        cost("36-mixed", "verifier", 19, 8000),
        cost("37-bare", "worker", 20, 1000), cost("37-bare", "verifier", 21, 3, "fail"),
        cost("37-bare", "verifier", 22, 8000),
        cost("38-unrecorded", "worker", 23, 1000), cost("38-unrecorded", "verifier", 24, None, "fail"),
        cost("38-unrecorded", "verifier", 25, 8000),
        cost("39-refused", "worker", 26, 4, "refused"), cost("39-refused", "worker", 27, 1000),
        cost("39-refused", "verifier", 28, 8000),
    ], [
        ("30-fixed", verdict("FAIL", "implementation", "implementation"), verdict("PASS")),
        ("31-reverified", verdict("FAIL", "environment"), verdict("PASS")),
        ("32-aborted", *started("worker", "verifier", "verifier"), verdict("PASS")),
        ("36-mixed", verdict("FAIL", "oracle", "card"), verdict("FAIL", "card"), verdict("PASS")),
        ("37-bare", verdict("FAIL", failed=None), verdict("PASS")),
        ("40-edge", verdict("FAIL", "implementation"), verdict("PASS")),
        ("41-mismatched", verdict("FAIL", "implementation"), verdict("FAIL", "implementation"), verdict("PASS")),
    ])


def failures(*args):
    return run(root / "scripts" / "failures-history.sh", *args)


def recovered(repo):
    payload = json.loads(failures(repo, "--json"))
    check("recovered_stages" in payload, "the JSON has no recovered_stages")
    return payload, {row["id"]: row for row in payload["recovered_stages"]}


def fail(*classes):
    return dict(role="verifier", result="fail", classes=list(classes))


def shapes():
    _, rows = recovered(batch())
    want = {  # failures, fixer_rounds, referee_rounds, extra_tokens
        "30-fixed": ([fail("implementation")], 1, 0, 240),
        "31-reverified": ([fail("environment")], 0, 1, 360),
        "32-aborted": ([dict(role="verifier", result="aborted", classes=None)], 0, 0, 7),
        "39-refused": ([dict(role="worker", result="refused", classes=None)], 0, 0, 4),
    }
    for stage, expected in want.items():
        check(stage in rows, f"{stage} landed after a failure and is not listed")
        row = rows[stage]
        got = tuple(row.get(k) for k in ("failures", "fixer_rounds", "referee_rounds", "extra_tokens"))
        check(got == expected, f"{stage} reads {got}, expected {expected}")


def classes():
    _, rows = recovered(batch())
    check(rows["36-mixed"]["failures"] == [fail("card", "oracle"), fail("card")],
          f"36-mixed causes read {rows['36-mixed']['failures']}")
    check(rows["36-mixed"]["extra_tokens"] == 1030, "36-mixed does not count its first worker attempt")
    check(rows["37-bare"]["failures"] == [fail("unclassified")], "a FAIL with no class is not unclassified")
    check(rows["38-unrecorded"]["failures"] == [fail("unrecorded")], "a FAIL with no ledger is not unrecorded")
    check(rows["41-mismatched"]["failures"] == [fail("unrecorded")],
          "a ledger with more FAIL verdicts than failed rows is matched anyway")
    unread = {stage: row.get("unread_rows") for stage, row in rows.items()}
    check(unread == {stage: int(stage == "38-unrecorded") for stage in rows}, f"unread_rows reads {unread}")


def scope():
    payload, rows = recovered(batch())
    for stage, why in (("33-clean", "landed first time"), ("34-old", "failed before the six-day window"),
                       ("35-open", "has not landed")):
        check(stage not in rows, f"{stage} {why} and is listed as recovered")
    check("40-edge" in rows, "a failure at the first second of the window is left out")
    order = [row["id"] for row in payload["recovered_stages"]]
    check(order == ["41-mismatched", "39-refused", "38-unrecorded", "37-bare", "36-mixed", "32-aborted", "31-reverified",
                    "30-fixed", "40-edge"], f"not newest first: {order}")
    check(rows["30-fixed"]["event_at"] == stamp(2), "event_at is not the last extra dispatch")
    check([row["id"] for row in payload["stage_failures"]] == ["35-open"], "stage_failures changed")
    check([(row["stage_id"], row["tokens_lost"]) for row in payload["dispatch_failures"]] == [("35-open", 500)],
          "dispatch_failures changed")


def text():
    out = failures(batch())
    lines = out.splitlines()
    heading = "RECOVERED FAILURES (landed later, last 6 days, extra tokens)"
    check(lines.count(heading) == 1, "no RECOVERED FAILURES section")
    section = lines[lines.index(heading) + 1:]
    row = {line.split()[0]: " ".join(line.split()[1:]) for line in section if line.startswith("  ")}
    want = {
        "30-fixed": f"verifier fail (implementation) fixer:1 referee:0 tokens:240 {stamp(2)}",
        "31-reverified": f"verifier fail (environment) fixer:0 referee:1 tokens:360 {stamp(6)}",
        "32-aborted": f"verifier aborted fixer:0 referee:0 tokens:7 {stamp(9)}",
        "36-mixed": f"verifier fail (card+oracle), verifier fail (card) fixer:0 referee:0 tokens:1030 {stamp(18)}",
        "38-unrecorded": f"verifier fail (unrecorded) fixer:0 referee:0 tokens:0+ {stamp(24)}",
    }
    for stage, expected in want.items():
        check(row.get(stage) == expected, f"{stage} prints {row.get(stage)!r}, expected {expected!r}")
    check("Failed verdicts by cause: card 1, card+oracle 1, environment 1, implementation 2, unclassified 1, unrecorded 2" in lines,
          "the causes are not totalled")
    check("Total tokens spent on recovered failures (6d): 1651+" in lines, "the extra spend is not totalled")
    check("Total tokens lost (6d): 500" in lines, "the lost total changed")


def none():
    repo = subscriber("quiet", {"50-clean": "completed"},
                      [cost("50-clean", "worker", 0, 10), cost("50-clean", "verifier", 1, 10)])
    lines = failures(repo).splitlines()
    at = lines.index("RECOVERED FAILURES (landed later, last 6 days, extra tokens)") if any(
        line.startswith("RECOVERED FAILURES") for line in lines) else -1
    check(at >= 0 and lines[at + 1] == "  (none)", "an empty recovered section does not say (none)")
    check("Total tokens spent on recovered failures (6d): 0" in lines, "an empty section has no zero total")
    check(not any(line.startswith("Failed verdicts by cause") for line in lines), "an empty section totals causes")


def fleet():
    batch()
    rows = [cost("60-fixed", "worker", 0, 10), cost("60-fixed", "verifier", 40, 5, "fail"),
            cost("60-fixed", "verifier", 41, 10)]
    events = [("60-fixed", verdict("FAIL", "oracle"), verdict("PASS"))]
    subscriber("second", {"60-fixed": "completed"}, rows, events)
    subscriber("disabled", {"60-fixed": "completed"}, rows, events, enabled=False)
    payload = json.loads(failures("--fleet", "--json"))
    got = [(row.get("repo"), row["id"]) for row in payload.get("recovered_stages", ())]
    check(("second", "60-fixed") in got and ("batch", "30-fixed") in got, f"the fleet view lacks a repo: {got}")
    check(not any(repo == "disabled" for repo, _ in got), "the fleet view reads a disabled repo")
    check(got[0] == ("second", "60-fixed"), "the fleet view is not newest first across repos")
    line = f"  second 60-fixed verifier fail (oracle) fixer:0 referee:0 tokens:5 {stamp(40)}"
    check(line.split() in [text.split() for text in failures("--fleet").splitlines()], "the fleet row has no repo column")


def read_only():
    fleet()
    for repo in clones():
        first(repo, "--json")
        first(repo)
    recovered(batch())
    failures(batch())
    check(len(BORN) == 5 + ("quiet" in {repo.name for repo in BORN}), "the fixture lost a repo")
    for repo, before in BORN.items():
        after = files(repo)
        changed = sorted(name for name in before.keys() | after.keys() if before.get(name) != after.get(name))
        check(not changed, f"a report wrote in a repo: {changed}")


CASES = dict(agree=agree, from_landing=from_landing, legacy=legacy, local=local, table=table, shapes=shapes,
             classes=classes, scope=scope, text=text, none=none, fleet=fleet,
             read_only=read_only)
wrong = 0
for name in chosen or CASES:
    try:
        CASES[name]()
    except Wrong as reason:
        wrong += 1
        print(f"FAIL: 420-reports-show-recovered-failures: {name}: {reason}")
if wrong:
    sys.exit(1)
print("PASS: 420 recovered failures are listed and first attempts agree across clones")
PY
# AUTOMETTA-CONTRACT-END
