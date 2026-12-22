#!/usr/bin/env bash
# Usage: batch-preparation-scripts-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/378-batch-preparation-scripts.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import json
import os
import re
import signal
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "378-batch-preparation-scripts"
DESIGN = "skills/autometta-run-design/SKILL.md"
HEADROOM = root / "scripts/readiness-headroom.sh"
BASELINE = root / "scripts/batch-baseline.sh"
PLAIN = dict(cap=1000, spent=10, headroom=990, card_shortfall=0, batch_shortfall=0, with_retry_shortfall=0)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def utc(**delta):
    return (datetime.now(timezone.utc) + timedelta(**delta)).strftime("%Y-%m-%dT%H:%M:%SZ")


# ---- readiness-headroom.sh and an operator hold ------------------------------
def headroom(name, ticks=False, **fields):
    repo = scratch / f"hold-{name}"
    (repo / "state").mkdir(parents=True)
    budget = repo / "state/budget.json"
    data = {**dict(token_cap_total=1000, tokens_spent=10, clock_tick_cap=100, clock_ticks_used=5,
                   window_started_at=utc()[:10]), **fields}
    data = {key: value for key, value in data.items() if value != "OMIT"}
    budget.write_text(json.dumps(data))
    before = budget.read_bytes()
    result = subprocess.run(["bash", str(HEADROOM), str(repo), "10", "20", "5", *(["3"] if ticks else [])],
                            text=True, capture_output=True, timeout=30)
    require(budget.read_bytes() == before, f"{name}: the readiness report changed the budget")
    return result


def report_of(name, result, status=0):
    require(result.returncode == status, f"{name}: exit {result.returncode}, expected {status}")
    try:
        return json.loads(result.stdout)
    except ValueError:
        raise AssertionError(f"{name}: no JSON report") from None


def stored(state, set_at, at=None, held_at=None, cause=None, pause_reason=None):
    return dict(state=state, set_at=set_at, at=at, held_at=held_at, cause=cause, pause_reason=pause_reason)


def case_hold_reported():
    old, due, later = utc(days=-3), utc(hours=-1), utc(hours=5)
    rows = {
        "held": (stored("held", old, held_at=old, cause="operator"),
                 dict(state="held", cause="operator", since=old, at=None)),
        "cutoff": (stored("held", old, at=due, held_at=due, cause="cutoff"),
                   dict(state="held", cause="cutoff", since=due, at=due)),
        "armed": (stored("armed", old), dict(state="armed", cause=None, since=old, at=None)),
        "scheduled": (stored("scheduled", old, at=later), dict(state="scheduled", cause=None, since=old, at=later)),
        "due": (stored("scheduled", old, at=due), dict(state="held", cause="cutoff", since=due, at=due)),
    }
    for name, (hold, want) in rows.items():
        for ticks in (False, True):
            label = f"{name}{'-ticks' if ticks else ''}"
            report = report_of(label, headroom(label, ticks, operator_hold=hold))
            require(report.get("operator_hold") == want, f"{label}: operator_hold is {report.get('operator_hold')}, expected {want}")
            report.pop("operator_hold")
            require(("ticks" in report) is ticks, f"{label}: tick forecast wrong")
            report.pop("ticks", None)
            require(report == PLAIN, f"{label}: the hold changed the token figures: {report}")


def case_hold_with_unknown_spend():
    old = utc(days=-3)
    hold = stored("held", old, held_at=old, cause="operator")
    report = report_of("unknown spend", headroom("unknown", operator_hold=hold, tokens_spent="OMIT"), 1)
    require((report.get("operator_hold") or {}).get("state") == "held" and report["spent"] is None,
            "a hold is not reported when recorded spend is unknown")


def case_no_hold_unchanged():
    for name, fields in (("absent", {}), ("null", dict(operator_hold=None))):
        report = report_of(name, headroom(name, **fields))
        require(report == PLAIN, f"no hold ({name}): the report changed: {report}")


def case_hold_unreadable():
    old = utc(days=-3)
    held = stored("held", old, held_at=old, cause="operator")
    scheduled = stored("scheduled", old, at=utc(hours=5))
    bad = {
        "text": "held", "list": ["held"], "unknown-state": stored("parked", old),
        "no-state": {k: v for k, v in held.items() if k != "state"},
        "held-no-time": {k: v for k, v in held.items() if k != "held_at"},
        "held-null-time": dict(held, held_at=None),
        "held-no-cause": {k: v for k, v in held.items() if k != "cause"},
        "armed-no-time": {k: v for k, v in stored("armed", old).items() if k != "set_at"},
        "cutoff-missing": {k: v for k, v in scheduled.items() if k != "at"},
        "cutoff-null": dict(scheduled, at=None), "cutoff-text": dict(scheduled, at="soon"),
        "cutoff-no-such-day": dict(scheduled, at="2026-02-31T10:00:00Z"),
        "cutoff-number": dict(scheduled, at=1800000000),
    }
    for name, value in bad.items():
        result = headroom(name, operator_hold=value)
        require(result.returncode == 2 and not result.stdout.strip() and "operator_hold" in result.stderr
                and "Traceback" not in result.stderr,
                f"{name}: exit {result.returncode}, expected 2 with no report and a reason naming operator_hold")


# ---- batch-baseline.sh -------------------------------------------------------
ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "GIT_CONFIG_NOSYSTEM": "1",
       "GIT_CONFIG_GLOBAL": "/dev/null"}
HOMES = ("HOME", "AUTOMETTA_HOME", "PHAT_CONTROLLER_HOME", "AI_QUOTA_DIR")


def git(repo, *args):
    return subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@invalid", *args], cwd=repo,
                          env=ENV, text=True, capture_output=True, check=True, timeout=30).stdout.strip()


PREFIX = "AUTOMETTA-" + "CONTRACT-"


def frozen(body, marker="BEGIN card=stage-cards/01-x.md"):
    return f"#!/usr/bin/env bash\n# {PREFIX}{marker}\n{body}\n# {PREFIX}END\n"


def fixture(name, files):
    repo = scratch / name
    (repo / "scripts").mkdir(parents=True)
    git(repo, "init", "-q")
    for path, text in files.items():
        (repo / path).write_text(text)
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", "base")
    return repo


def baseline(repo, *args, timeout=60, **extra):
    require(BASELINE.is_file(), "scripts/batch-baseline.sh is missing")
    return subprocess.run(["bash", str(BASELINE), str(repo), *args], cwd=scratch, text=True, capture_output=True,
                          timeout=timeout, env={**ENV, "AUTOMETTA_HOME": str(scratch / "controller"),
                                                "PHAT_CONTROLLER_HOME": str(scratch / "controller"), **extra})


def table(result):
    require(result.returncode == 0, f"baseline exits {result.returncode}: {result.stderr.strip()[-200:]}")
    return re.findall(r"^\| `([^`]+)` \| (\d+) \|", result.stdout, re.M)


def case_baseline_selects_and_isolates():
    seen = scratch / "seen"
    seen.mkdir()
    probe = (f'printf "%s\\n" "$HOME" "$AUTOMETTA_HOME" "$PHAT_CONTROLLER_HOME" "$AI_QUOTA_DIR" '
             f'"$AUTOMETTA_CODEX_LIVE_READ" "$AUTOMETTA_CLAUDE_LIVE_READ" "$PWD" >"{seen}/$(basename "$0")"\n'
             'for dir in "$HOME" "$AUTOMETTA_HOME" "$PHAT_CONTROLLER_HOME" "$AI_QUOTA_DIR"; do [ -d "$dir" ] || exit 9; done\n')
    repo = fixture("select", {
        "scripts/b-smoke.sh": frozen(probe + "exit 3"),
        "scripts/a-smoke.sh": frozen(probe + "exit 0"),
        "scripts/plain-smoke.sh": frozen(probe, "NONE reason=fixture"),
        "scripts/card-lint.sh": frozen(probe + "exit 5"),
    })
    (repo / "scripts/a-smoke.sh").write_text(frozen("exit 7"))
    (repo / "scripts/loose-smoke.sh").write_text(frozen("exit 0"))
    head, before = git(repo, "rev-parse", "HEAD"), git(repo, "status", "--porcelain")
    result = baseline(repo, "--jobs", "2", AUTOMETTA_CODEX_LIVE_READ="1", AUTOMETTA_CLAUDE_LIVE_READ="1")
    require(table(result) == [("scripts/a-smoke.sh", "0"), ("scripts/b-smoke.sh", "3")],
            f"wrong rows (committed frozen smokes only, in name order): {table(result)}")
    require(head in result.stdout, "the report does not name the full base commit")
    require(sorted(p.name for p in seen.iterdir()) == ["a-smoke.sh", "b-smoke.sh"], "a script that is not a frozen smoke ran")
    rows = [(seen / n).read_text().splitlines() for n in ("a-smoke.sh", "b-smoke.sh")]
    for row in rows:
        require(row[4:6] == ["0", "0"], "live quota reads are not switched off")
        for value, live in zip(row[:4], (ENV["HOME"], str(scratch / "controller"), str(scratch / "controller"), "")):
            require(value and value != live, "a smoke ran with the caller's home, controller or quota directory")
        require(Path(row[6]).resolve() != repo.resolve(), "a smoke ran inside the source checkout")
    require(all(a != b for a, b in zip(rows[0][:4], rows[1][:4])), "two smokes shared a home, controller or quota directory")
    require(Path(rows[0][6]) != Path(rows[1][6]), "two smokes shared a checkout")
    require(not any(Path(value).exists() for row in rows for value in row[:4] + row[6:]), "the baseline left its temporary homes behind")
    require(git(repo, "rev-parse", "HEAD") == head and git(repo, "status", "--porcelain") == before
            and "worktree" not in git(repo, "worktree", "list", "--porcelain").replace("worktree " + str(repo), "", 1),
            "the baseline changed the source checkout")


def case_baseline_bounds_jobs():
    marks = scratch / "marks"
    marks.mkdir()
    body = f'echo "+ $(basename "$0")" >>"{marks}/log"\nsleep 2\necho "- $(basename "$0")" >>"{marks}/log"'
    repo = fixture("jobs", {f"scripts/s{n}-smoke.sh": frozen(body) for n in range(6)})
    for jobs, args in ((1, ("--jobs", "1", "--timeout", "30")), (2, ("--jobs", "2")), (4, ())):
        (marks / "log").write_text("")
        result = baseline(repo, *args)
        rows = table(result)
        require(len(rows) == 6 and all(code == "0" for _, code in rows), f"{args}: rows {rows}")
        limits = f"Jobs: {jobs}. Timeout: {30 if jobs == 1 else 600} seconds."
        require(limits in result.stdout, f"{args}: the report does not state [{limits}]")
        live = peak = 0
        for line in (marks / "log").read_text().splitlines():
            live += 1 if line[0] == "+" else -1
            peak = max(peak, live)
        require(peak == jobs, f"{args or 'default'}: {peak} smokes ran at once, expected {jobs}")


def late_child(mark):
    return f"(trap '' TERM INT HUP; sleep 9; echo late >\"{mark}\") &\nwait"


def case_baseline_times_out():
    late = scratch / "late"
    repo = fixture("slow", {
        "scripts/quick-smoke.sh": frozen("exit 0"),
        "scripts/slow-smoke.sh": frozen(late_child(late)),
    })
    started = time.monotonic()
    rows = table(baseline(repo, "--timeout", "4"))
    require(rows == [("scripts/quick-smoke.sh", "0"), ("scripts/slow-smoke.sh", "124")], f"timeout rows: {rows}")
    time.sleep(max(0.0, 15 - (time.monotonic() - started)))
    require(not late.exists(), "a timed-out smoke's child that ignores TERM survived")


def case_baseline_reports_a_signal():
    repo = fixture("signal", {"scripts/a-smoke.sh": frozen("kill -KILL $$"), "scripts/b-smoke.sh": frozen("exit 0")})
    rows = table(baseline(repo))
    require(rows == [("scripts/a-smoke.sh", "137"), ("scripts/b-smoke.sh", "0")], f"a smoke killed by a signal: rows {rows}")


def case_baseline_clone_fails():
    repo = fixture("noclone", {"scripts/a-smoke.sh": frozen("exit 0")})
    real = subprocess.run(["bash", "-c", "command -v git"], env=ENV, text=True, capture_output=True, check=True).stdout.strip()
    stub = scratch / "stub"
    stub.mkdir()
    (stub / "git").write_text(f'#!/bin/bash\nfor a in "$@"; do [ "$a" != clone ] || {{ echo "no space" >&2; exit 128; }}; done\nexec "{real}" "$@"\n')
    (stub / "git").chmod(0o755)
    result = baseline(repo, PATH=f"{stub}:{ENV['PATH']}")
    require(result.returncode == 1 and "no space" in result.stderr and "| `" not in result.stdout
            and "Traceback" not in result.stderr,
            f"a failed clone: exit {result.returncode}, expected 1 with Git's reason and no table")


def case_baseline_interrupted():
    for number, code in ((signal.SIGINT, 130), (signal.SIGTERM, 143)):
        name = number.name.lower()
        seen, late = scratch / f"{name}-seen", scratch / f"{name}-late"
        repo = fixture(name, {"scripts/slow-smoke.sh": frozen(
            f'printf "%s\\n" "$HOME" "$AI_QUOTA_DIR" "$PWD" >"{seen}.part"; mv "{seen}.part" "{seen}"\n' + late_child(late))})
        require(BASELINE.is_file(), "scripts/batch-baseline.sh is missing")
        run = subprocess.Popen(["bash", str(BASELINE), str(repo)], cwd=scratch, env=ENV, text=True, start_new_session=True,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
        deadline = time.monotonic() + 30
        while not seen.exists() and time.monotonic() < deadline:
            time.sleep(0.1)
        require(seen.exists(), f"{name}: the smoke never started")
        started = time.monotonic()
        os.killpg(run.pid, number)
        try:
            out, _ = run.communicate(timeout=8)
        except subprocess.TimeoutExpired:
            os.killpg(run.pid, signal.SIGKILL)
            raise AssertionError(f"{name}: the baseline did not stop") from None
        require(run.returncode in (code, -number), f"{name}: exit {run.returncode}, expected {code}")
        require("| `" not in out, f"{name}: an interrupted baseline printed a table")
        left = [value for value in seen.read_text().splitlines() if Path(value).exists()]
        require(not left, f"{name}: temporary paths were left behind")
        time.sleep(max(0.0, 11 - (time.monotonic() - started)))
        require(not late.exists(), f"{name}: the running smoke's child survived")


def case_baseline_refuses():
    empty = fixture("none", {"scripts/plain-smoke.sh": "#!/bin/sh\n"})
    good = fixture("good", {"scripts/a-smoke.sh": frozen("exit 0")})
    for label, args in (("no repository", (scratch / "absent",)), ("no frozen smoke", (empty,)),
                        ("zero jobs", (good, "--jobs", "0")), ("text timeout", (good, "--timeout", "soon")),
                        ("unknown option", (good, "--force"))):
        result = baseline(*args)
        require(result.returncode == 2 and result.stderr.strip() and "| `" not in result.stdout,
                f"{label}: exit {result.returncode}, expected 2 with a reason and no table")


# ---- the run-design skill ----------------------------------------------------
def blocks(heading):
    text = (root / DESIGN).read_text(encoding="utf-8")
    match = re.search(rf"^## {heading}\. .*?(?=^## |\Z)", text, re.M | re.S)
    require(match, f"run-design lost section {heading}")
    return [" ".join(re.sub(r"[*`]", "", b).lower().split())
            for b in re.split(r"\n(?=\s*(?:[-*]|\d+\.)\s)|\n\s*\n", match[0]) if b.strip()]


def case_skill_names_both():
    require(any("scripts/batch-baseline.sh" in b and "baseline once" in b for b in blocks(1)),
            "run-design section 1 does not name scripts/batch-baseline.sh where the parent runs the common baseline once")
    require(any(re.search(r"operator[_ ]hold", b) and re.search(r"held|in force", b) and "armed" in b and "scheduled" in b
                and "before queue review" in b and "autometta release" in b
                and re.search(r"operator'?s?[^.]*(?:word|yes|approv|authoris|say)", b) for b in blocks(5)),
            "run-design section 5 does not report an operator hold before queue review and say who may release it")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except AssertionError as error:
        sys.exit(f"FAIL: {CARD}: {name}: {error}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 378-batch-preparation-scripts\n'
