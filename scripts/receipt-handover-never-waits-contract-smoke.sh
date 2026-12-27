#!/usr/bin/env bash
# Frozen contract for stage card 385. The receipt hand-over of an ordinary
# worker or verifier never waits for the ledger lock or for the launcher's
# pid before it starts the provider, and the exposure is still recorded.
#
# Usage: receipt-handover-never-waits-contract-smoke.sh [controls | CASE...]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'chmod -R u+w "$scratch"; rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_ROOT="$root"
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers"
unset AUTOMETTA_DRY_RUN AUTOMETTA_RECEIPT_LAUNCH_DIR AUTOMETTA_DISPATCH_LESSONS
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/385-receipt-handover-never-waits.md
python3 -IB - "$root" "$scratch" "$@" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
import time

root, scratch, chosen = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
TOOL = str(root / "scripts/lesson-receipts.sh")
LESSON = "P-20261126-b1d0"
ADVICE = "keep the fixture small"
BLOCK = f"\n## Prior lessons (evidence only)\n- {LESSON}: {ADVICE}.\n"
ROLES = ("worker", "verifier")
# Each wait this card removes lasts ten seconds. The allowance is measured
# from a control hand-over in the same run that has nothing to wait for.
ALLOWANCE, TRIES = 5, 2

provider = scratch / "provider"
provider.write_text("""#!/usr/bin/env bash
printf '%s\\n' "${AUTOMETTA_RECEIPT_LAUNCH_DIR-unset}" "$@" >"$PROVIDER_OUT"
cp -R "$PROVIDER_RECEIPTS" "$PROVIDER_OUT.receipts" 2>/dev/null
exit 7
""")
provider.chmod(0o755)


class Wrong(Exception):
    pass


def check(ok, reason):
    if not ok:
        raise Wrong(reason)


class Repo:
    def __init__(self, name):
        self.path = scratch / name
        self.receipts = self.path / "state/lesson-receipts"
        self.events = self.receipts / "events.jsonl"
        self.lock = self.receipts / "events.jsonl.lock"
        self.receipts.mkdir(parents=True)
        self.launches = 0
        self.state("2026-12-22T10:00:00Z", 1, "2026-12-22T10:30:00Z")

    def state(self, started, attempts, verifier_started, pid=None, dispatch=None):
        (self.path / "state/state.yaml").write_text(json.dumps({"stages": [dict(
            id="s1", run_id="run-20261222-100000", status="in_progress", started_at=started, worker_pid=pid,
            worker_dispatch_id=dispatch, verifier_attempts=attempts, verifier_started_at=verifier_started)]}))

    def launch(self):
        self.launches += 1
        path = scratch / f"{self.path.name}-launch-{self.launches}"
        path.mkdir()
        return path

    def handover(self, role, launch, **extra):
        self.out = scratch / f"{self.path.name}-provider-{self.launches}"
        env = dict(os.environ, AUTOMETTA_DISPATCH_LESSONS=BLOCK, AUTOMETTA_RECEIPT_LAUNCH_DIR=str(launch),
                   PROVIDER_OUT=str(self.out), PROVIDER_RECEIPTS=str(self.receipts), **extra)
        began = time.monotonic()
        done = subprocess.run([TOOL, "handover", str(self.path), "s1", role, "--", str(provider), "exec", "two words"],
                              env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True)
        took = time.monotonic() - began
        check(done.returncode == 7 and self.out.is_file(),
              f"the {role} provider did not run (exit {done.returncode}): {done.stderr[-200:]}")
        check(self.out.read_text().splitlines() == ["unset", "exec", "two words"],
              f"the {role} provider got the wrong arguments or launch directory: {self.out.read_text()!r}")
        return took

    def tool(self, *args, stdin="", **extra):
        began = time.monotonic()
        done = subprocess.run([TOOL, *map(str, args)], env=dict(os.environ, **extra), input=stdin,
                              capture_output=True, text=True)
        check(done.returncode == 0, f"{args[0]} exited {done.returncode}: {done.stderr[-200:]}")
        return done.stdout, time.monotonic() - began

    def launched(self, launch, pid):
        # The launcher has the lessons in its own environment, as spawn-worker.sh does.
        return self.tool("launched", launch, pid, AUTOMETTA_DISPATCH_LESSONS=BLOCK,
                         AUTOMETTA_RECEIPT_LAUNCH_DIR=str(launch))[1]

    def rows(self):
        return json.loads(self.tool("outcomes", self.path, "--json")[0])

    def recorded(self, role, dispatches, when):
        got = [row["dispatch_id"] for row in self.rows() if row["role"] == role and row["lesson_id"] == LESSON]
        check(got == dispatches, f"{when}, the {role} exposures are {got}, not {dispatches}")
        counts = [sum(1 for line in self.events.read_text().splitlines()
                      if (event := json.loads(line))["event"] == kind and event["role"] == role)
                  for kind in ("started", "shown")] if self.events.is_file() else [0, 0]
        check(counts == [len(dispatches)] * 2, f"{when}, the ledger holds {counts} {role} started and shown events")


def published(repo, pid=111):
    launch = repo.launch()
    (launch / "pid").write_text(f"{pid}\n")
    return launch


def first_dispatch(role):
    return "worker:2026-12-22T10:00:00Z:111" if role == "worker" else "1:2026-12-22T10:30:00Z"


def quick(what, control, measure):
    readings = []
    for _ in range(TRIES):
        base = control()
        readings.append(measure() - base)
        if readings[-1] < ALLOWANCE:
            return
    check(False, f"{what} added {min(readings):.1f} seconds before the provider started")


def lock_wait():
    for role in ROLES:
        repo = Repo("lock-wait-" + role)

        def held():
            repo.lock.mkdir()
            try:
                return repo.handover(role, published(repo))
            finally:
                repo.lock.rmdir()
        quick(f"a held ledger lock at the {role} hand-over", lambda: repo.handover(role, published(repo)), held)


def pid_wait():
    for role in ROLES:
        repo = Repo("pid-wait-" + role)
        quick(f"an unpublished pid at the {role} hand-over", lambda: repo.handover(role, published(repo)),
              lambda: repo.handover(role, repo.launch()))


def lock_kept():
    for role in ROLES:
        repo = Repo("lock-kept-" + role)
        repo.lock.mkdir()
        repo.handover(role, published(repo))
        seen = Path(str(repo.out) + ".receipts")
        check(any(LESSON in path.read_text() for path in seen.rglob("*") if path.is_file()),
              f"under a held lock, no {role} receipt was on disk when the provider started")
        leaked = [path.name for path in repo.receipts.rglob("*") if path.is_file() and ADVICE in path.read_text()]
        check(not leaked, f"the set-aside {role} receipt holds advice text: {leaked}")
        repo.state("2026-12-22T12:00:00Z", 2, "2026-12-22T12:30:00Z")
        repo.lock.rmdir()
        repo.recorded(role, [first_dispatch(role)], "after a hand-over under a held lock, with the stage since moved on")


def pid_late():
    for role in ROLES:
        repo = Repo("pid-late-" + role)
        launch = repo.launch()
        repo.handover(role, launch)
        # The launcher records the new dispatch on the stage, then publishes the pid.
        repo.state("2026-12-22T12:00:00Z", 2, "2026-12-22T12:30:00Z")
        repo.launched(launch, 222)
        repo.recorded(role, ["worker:2026-12-22T12:00:00Z:222" if role == "worker" else "2:2026-12-22T12:30:00Z"],
                      "after a pid published behind the hand-over")
        check(not launch.exists(), f"the {role} launch directory was left behind")


def launcher_under_lock():
    repo = Repo("launcher-lock")

    def late(held):
        launch = repo.launch()
        repo.handover("worker", launch)
        if held:
            repo.lock.mkdir()
        try:
            return repo.launched(launch, 300 + repo.launches)
        finally:
            if held:
                repo.lock.rmdir()
    quick("a held ledger lock at the launcher", lambda: late(False), lambda: late(True))
    got = sorted(row["dispatch_id"] for row in repo.rows())
    want = [f"worker:2026-12-22T10:00:00Z:{300 + number}" for number in range(1, repo.launches + 1)]
    check(got == want, f"exposures recorded by the launcher are {got}, not one for each launch: {want}")


def attempt_order():
    repo = Repo("order")
    repo.lock.mkdir()
    repo.handover("worker", published(repo))
    repo.lock.rmdir()
    repo.state("2026-12-22T12:00:00Z", 0, "")
    repo.handover("worker", published(repo, 222))
    got = {row["dispatch_id"]: row["attempt"] for row in repo.rows()}
    check(got == {"worker:2026-12-22T10:00:00Z:111": 1, "worker:2026-12-22T12:00:00Z:222": 2},
          f"attempt numbers after a held lock are {got}")


def two_set_aside():
    repo = Repo("two")
    repo.lock.mkdir()
    repo.handover("worker", published(repo, 333))
    repo.state("2026-12-22T11:00:00Z", 0, "")
    repo.handover("worker", published(repo, 222))
    repo.lock.rmdir()
    repo.state("2026-12-22T12:00:00Z", 0, "")
    repo.handover("worker", published(repo, 111))
    got = {row["dispatch_id"]: row["attempt"] for row in repo.rows()}
    check(got == {"worker:2026-12-22T10:00:00Z:333": 1, "worker:2026-12-22T11:00:00Z:222": 2,
                  "worker:2026-12-22T12:00:00Z:111": 3}, f"attempt numbers after two set-aside receipts are {got}")


def late_pid_order():
    repo = Repo("late-order")
    early = repo.launch()
    repo.handover("worker", early)
    repo.handover("worker", published(repo, 222))
    repo.launched(early, 111)
    got = {row["dispatch_id"]: row["attempt"] for row in repo.rows()}
    check(got == {"worker:2026-12-22T10:00:00Z:222": 1, "worker:2026-12-22T10:00:00Z:111": 2},
          f"attempt numbers in the order of recording are {got}")


def merged_twice():
    # A crash after the merge and before the clean-up leaves the set-aside file in place.
    for role in ROLES:
        repo = Repo("twice-" + role)
        repo.lock.mkdir()
        repo.handover(role, published(repo))
        repo.lock.rmdir()
        aside = {path: path.read_bytes() for path in repo.receipts.rglob("*") if path.is_file()}
        check(aside, f"no {role} receipt was set aside")
        repo.recorded(role, [first_dispatch(role)], "after the merge")
        for path, data in aside.items():
            if not path.exists():
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
        repo.tool("reconcile", repo.path)
        repo.recorded(role, [first_dispatch(role)], "after a second merge of the same receipt")


def verdict_joins():
    repo = Repo("verdict")
    worker = first_dispatch("worker")
    repo.state("2026-12-22T10:00:00Z", 0, "", 111, worker)
    repo.lock.mkdir()
    repo.handover("worker", published(repo))
    repo.lock.rmdir()
    repo.tool("bind-worker", repo.path, "s1", 111)
    repo.state("2026-12-22T10:00:00Z", 1, "2026-12-22T10:30:00Z", None, worker)
    repo.lock.mkdir()
    repo.handover("verifier", published(repo, 444))
    repo.lock.rmdir()
    (repo.path / "verdict.json").write_text('{"overall":"PASS","additional_findings":""}\n')
    repo.tool("consume", repo.path, "s1", repo.path / "verdict.json")
    got = sorted((row["role"], row["dispatch_id"], row["attempt"], row["verdict"]) for row in repo.rows())
    want = [("verifier", "1:2026-12-22T10:30:00Z", 1, "PASS"), ("worker", worker, 1, "PASS")]
    check(got == want, f"a verdict joined {got}, not {want}")


def before_provider():
    for role in ROLES:
        repo = Repo("before-" + role)
        launch = published(repo)
        repo.handover(role, launch)
        seen = Path(str(repo.out) + ".receipts") / "events.jsonl"
        check(seen.is_file() and '"shown"' in seen.read_text(),
              f"with nothing to wait for, the {role} exposure was not on the ledger when the provider started")
        repo.recorded(role, [first_dispatch(role)], "after an ordinary hand-over")
        check(not launch.exists(), f"the {role} launch directory was left behind")


def refused_launch():
    repo = Repo("refused")
    repo.launched(repo.launch(), 111)
    check(repo.rows() == [] and not repo.events.exists(), "a launch refused before the hand-over recorded an exposure")


def fail_open():
    repo = Repo("fail-open")
    repo.receipts.chmod(0o500)
    repo.handover("worker", published(repo))
    repo.handover("worker", scratch / "no-such-launch-directory")
    repo.receipts.chmod(0o700)


def dry_run():
    repo = Repo("dry-run")
    repo.handover("worker", published(repo), AUTOMETTA_DRY_RUN="1")
    check(repo.rows() == [] and list(repo.receipts.iterdir()) == [], "a dry run left a receipt")


def later_verbs_wait():
    repo = Repo("later-verbs")
    worker = first_dispatch("worker")

    def briefly_locked(*args):
        repo.lock.mkdir()
        release = threading.Timer(1.5, repo.lock.rmdir)
        release.start()
        repo.tool(*args)
        release.join()

    repo.state("2026-12-22T10:00:00Z", 0, "", 111, worker)
    repo.handover("worker", published(repo))
    briefly_locked("bind-worker", repo.path, "s1", 111)
    check('"bound"' in repo.events.read_text(), "bind-worker gave up on a lock held for 1.5 seconds")
    repo.state("2026-12-22T10:00:00Z", 1, "2026-12-22T10:30:00Z", None, worker)
    repo.handover("verifier", published(repo, 444))
    (repo.path / "verdict.json").write_text('{"overall":"PASS","additional_findings":""}\n')
    briefly_locked("consume", repo.path, "s1", repo.path / "verdict.json")
    got = sorted((row["role"], row["verdict"]) for row in repo.rows())
    check(got == [("verifier", "PASS"), ("worker", "PASS")], f"consume gave up on a lock held for 1.5 seconds: {got}")


changed = [lock_wait, pid_wait, lock_kept, pid_late, launcher_under_lock, attempt_order,
           two_set_aside, late_pid_order, merged_twice, verdict_joins]
controls = [before_provider, refused_launch, fail_open, dry_run, later_verbs_wait]
cases = {case.__name__: case for case in changed + controls}
if chosen == ["controls"]:
    chosen = [case.__name__ for case in controls]
unknown = [name for name in chosen if name not in cases]
if unknown:
    sys.exit("no such case: " + ", ".join(unknown))
chosen = chosen or list(cases)
failures = []
for name in chosen:
    try:
        cases[name]()
    except Wrong as wrong:
        failures.append(f"{name}: {wrong}")
if failures:
    sys.exit("FAIL: 385-receipt-handover-never-waits: " + "; ".join(failures))
print(f"PASS: 385-receipt-handover-never-waits ({len(chosen)} cases)")
PY
# AUTOMETTA-CONTRACT-END
