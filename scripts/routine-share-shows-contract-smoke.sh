#!/usr/bin/env bash
# Frozen contract test for stage card 419: a chat can see its routine wake
# share, and the wake that spends it says so. Offline, private controller home.
# Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/419-routine-share-shows.md
python3 -IB - "$root" "$@" <<'PY'
import json, os, re, subprocess, sys, tempfile, time
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

root = Path(sys.argv[1])
sys.path.insert(0, str(root / "scripts/lib"))
import lifecycle_events
import wakeups

DAY = 24 * 3600
case = ""

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 419-routine-share-shows: {case}: {reason}")

def utc(stamp):
    return datetime.fromtimestamp(stamp, timezone.utc).strftime("%Y-%m-%dT%H:%M")

class Fleet:
    """Chats `one` and `two`, a repo each, with the fleet bounds raised as an operator does for a run."""
    def __init__(self, tmp, **limits):
        self.home = Path(tmp).resolve()
        os.environ.update(AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home), HOME=str(self.home),
                          AUTOMETTA_CLAUDE_LIVE_READ="0", AUTOMETTA_CODEX_LIVE_READ="0")
        os.environ.pop("AUTOMETTA_WAKEUPS", None)
        self.now = int(time.time())
        self.repos = [self.home / "one", self.home / "two"]
        self.state = wakeups.initial()
        self.state["enabled"] = True
        (self.home / "subscribers").mkdir()
        wakeups.directory().mkdir(parents=True)
        for repo in self.repos:
            (repo / "state").mkdir(parents=True)
            (repo / "state/state.yaml").write_text('{"stages":[]}')
            (self.home / "subscribers" / f"{repo.name}.yaml").write_text(f'repo_path: "{repo}"\nenabled: true\n')
            wakeups.register(self.state, str(repo), "claude", repo.name, self.now - 3500)
        chosen = dict(hourly_cap=200, daily_cap=2000, routine_hourly_cap=120, routine_daily_cap=1500, card_hourly_cap=20)
        (wakeups.directory() / "limits.json").write_text(json.dumps(dict(chosen, **limits)))
        self.save()

    def save(self):
        wakeups.save(self.state)

    def spent(self, count, session="one", first=80000, **extra):
        """COUNT attempts, the oldest FIRST seconds old and each next one a minute younger."""
        self.state["attempts"] += [dict(dict(at=self.now - first + 60 * i, scope=session, session=session, family="claude",
                                             batch=f"{session}{first}-{i}", cards=[]), **extra) for i in range(count)]
        self.save()

    def status(self):
        def tree():
            return {str(p): p.read_bytes() for p in self.home.rglob("*") if p.is_file()}
        before = tree()
        done = subprocess.run([root / "scripts/wakeups.sh", "status"], capture_output=True, text=True)
        require(done.returncode == 0, f"status exits {done.returncode}: {done.stderr.strip()[-200:]}")
        changed = sorted(p for p in {**before, **tree()} if before.get(p) != tree().get(p))
        require(not changed, f"status wrote {changed}")
        return json.loads(done.stdout)

    def rows(self):
        rows = self.status().get("routine_share")
        require(isinstance(rows, list), "status has no routine_share list")
        for row in rows:
            require(set(row) == {"family", "session", "used", "cap", "next_free_at"}, f"a row holds {sorted(row)}")
        require(len({(r["family"], r["session"]) for r in rows}) == len(rows), "a chat has two rows")
        return {row["session"]: row for row in rows}

    def wake(self, index=0, cards=1, action=False, first=10, later=0):
        """Deliver what the broker reserves for one new event, and return the pending wake."""
        repo = self.repos[index]
        if action:
            row = dict(id="02-failed", status="in_progress", run_id="run-20261126-000100",
                       started_at="2026-11-26T00:01:00Z", verifier_started_at="2026-11-26T00:02:00Z")
            after = {"stages": [dict(row, status="verifier_failed")]}
            (repo / "state/state.yaml").write_text(json.dumps(after))
            lifecycle_events.stage_changes(repo, {"stages": [row]}, after)
        for i in range(0 if action else cards):
            lifecycle_events.emit(repo, "worker_started", f"{first + i}-card", f"{first + i}-card", summary="Worker started " + "x" * 150,
                                  evidence=str(repo / "state/logs/worker.log") + "y" * 200, run_id="run-20261126-000100")
        with patch.object(wakeups, "repos", return_value=[str(r) for r in self.repos]), \
             patch.object(wakeups.time, "time", return_value=self.now + 25 + later), \
             patch.object(wakeups, "native_queue", side_effect=AssertionError("unexpected delivery")):
            wakeups.flush()
        self.state = wakeups.load()
        return self.state["owners"][str(repo)]["pending"]

    def acknowledged(self, index=0):
        """The chat has taken its wake, so only the share can hold the next one."""
        self.state["owners"][str(self.repos[index])]["pending"] = None
        self.save()

def says_spent(text, used, cap, free):
    """One line that gives the count, the cap and the minute the next wake is free."""
    return [line for line in text.splitlines() if re.search(rf"\b{used} of {cap}\b", line) and utc(free) in line]

def status_share(tmp):
    fleet = Fleet(tmp)
    fleet.spent(5)
    fleet.spent(3, **{"class": "action"})
    fleet.spent(4, first=DAY + 5000)
    fleet.spent(24, session="gone")
    rows = fleet.rows()
    require(set(rows) == {"one", "two"}, f"rows for {sorted(rows)}, want each live chat")
    require(rows["one"] == dict(family="claude", session="one", used=5, cap=24, next_free_at=None),
            f"five routine wakes in the day read as {rows['one']}")
    require(rows["two"]["used"] == 0 and rows["two"]["next_free_at"] is None, f"an unused share reads as {rows['two']}")

def status_spent(tmp):
    fleet = Fleet(tmp)
    fleet.spent(24)
    row = fleet.rows()["one"]
    require(row["used"] == 24 and str(row["next_free_at"]).startswith(utc(fleet.now - 80000 + DAY)),
            f"a spent share reads as {row}, want it free when the oldest wake is a day old")
    require(re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", row["next_free_at"]), "next_free_at is not a UTC time ending in Z")

def lowered_cap(tmp):
    # With 24 used and a cap of 10, fifteen wakes must age out before one is free.
    fleet = Fleet(tmp, chat_routine_daily_cap=10)
    fleet.spent(24)
    row = fleet.rows()["one"]
    require(row["cap"] == 10 and str(row["next_free_at"]).startswith(utc(fleet.now - 80000 + 60 * 14 + DAY)),
            f"a lowered cap reads as {row}")

def zero_cap(tmp):
    row = Fleet(tmp, chat_routine_daily_cap=0).rows()["one"]
    require((row["used"], row["cap"], row["next_free_at"]) == (0, 0, None), f"a cap of 0 reads as {row}")

    fleet = Fleet(tempfile.mkdtemp(dir=tmp), chat_routine_daily_cap=0)
    fleet.spent(3)
    row = fleet.rows()["one"]
    require((row["used"], row["cap"], row["next_free_at"]) == (3, 0, None), f"a cap of 0 after three wakes reads as {row}")

def ended_and_namesake(tmp):
    fleet = Fleet(tmp)
    fleet.state["owners"][str(fleet.repos[1])]["expires_at"] = fleet.now - 10
    fleet.spent(2)
    require(set(fleet.rows()) == {"one"}, "a chat whose lease has ended still has a row")
    fleet = Fleet(tempfile.mkdtemp(dir=tmp))
    fleet.state["owners"][str(fleet.repos[1])].update(family="codex", session="one")
    fleet.spent(2)
    fleet.spent(3, first=70000, family="codex")
    used = {row["family"]: row["used"] for row in fleet.status()["routine_share"]}
    require(used == {"claude": 2, "codex": 3}, f"two families with one session id read as {used}")

def shared_chat(tmp):
    fleet = Fleet(tmp)
    fleet.state["owners"][str(fleet.repos[1])]["session"] = "one"
    fleet.spent(2)
    rows = fleet.rows()
    require(set(rows) == {"one"} and rows["one"]["used"] == 2, f"a chat with two repos reads as {rows}")

def last_wake(tmp):
    fleet = Fleet(tmp)
    fleet.spent(23)
    pending = fleet.wake()
    require(pending and pending["class"] == "routine", f"no routine wake was reserved: {pending}")
    require(len(says_spent(pending["message"], 24, 24, fleet.now - 80000 + DAY)) == 1,
            "the wake that spends the share does not say '24 of 24' and when the next is free")
    require(len(fleet.state["attempts"]) == 24, "the notice cost a wake of its own")
    line = says_spent(pending["message"], 24, 24, fleet.now - 80000 + DAY)[0].lower()
    require("backstop" in line and re.search(r"\bcheck-in\b|\bnext turn\b", line), "the notice assumes that every chat has a backstop")
    require(re.search(r"\bconfirmed actions?\b.*\bstill\b", line), "the notice does not say that actions still wake the chat")
    require(re.search(r"\bshare\b", line), "the notice does not say that the time is when the share has room")
    fleet.acknowledged()
    require(fleet.wake(first=40, later=300) is None and len(fleet.state["attempts"]) == 24, "a chat past its share was woken again")

def last_wake_fits(tmp):
    fleet = Fleet(tmp, chat_routine_daily_cap=3)
    fleet.spent(2)
    text = fleet.wake(cards=12)["message"]
    require(says_spent(text, 3, 3, fleet.now - 80000 + DAY), "a full digest drops the notice")
    require(len(text) <= 3500, f"the wake is {len(text)} characters, over 3500")
    require("10-card" in text or "21-card" in text, "the notice crowded out every card")

def quiet_before(tmp):
    fleet = Fleet(tmp)
    fleet.spent(22)
    text = fleet.wake()["message"]
    require(" of 24" not in text and "routine wake" not in text.lower(), "a wake that leaves room mentions the share")
    fleet.acknowledged()
    later = fleet.wake(first=40, later=300)
    require(later and says_spent(later["message"], 24, 24, fleet.now - 80000 + DAY), "the next wake, which spends the share, does not say so")

def action_quiet(tmp):
    fleet = Fleet(tmp)
    fleet.spent(24)
    pending = fleet.wake(action=True)
    require(pending and pending["class"] == "action", "a spent share stopped an action wake")
    require(" of 24" not in pending["message"], "an action wake carries the notice")

def yolo_check(tmp):
    text = (root / "skills/yolo/SKILL.md").read_text()
    text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    step = re.search(r"(?ms)^4\. \*\*Check that events can reach you\.\*\*(.*?)^5\. ", text)
    require(step, "step 4 of the start check is missing")
    flat = " ".join(step[1].replace("`", "").split())
    sentences = re.split(r"(?<=[.])\s+", flat)
    def has(*patterns):
        return any(all(re.search(p, s) for p in patterns) for s in sentences)
    require(has(r"\broutine_share\b"), "step 4 does not read routine_share")
    require(has(r"(?i)\bcompare\b", r"\bthree times\b.*\bqueued stages\b"),
            "step 4 does not compare the share with three times the queued stages")
    require(has(r"\bfix loop\b", r"\bmore\b"), "step 4 leaves out fix loops")
    require(has(r"\bshort\b", r"\btell the operator\b"), "step 4 does not report a short share")
    require(has(r"\bchat_routine_daily_cap\b", r"\boperator\b"), "step 4 does not leave the cap to the operator")

cases = [status_share, status_spent, lowered_cap, zero_cap, ended_and_namesake, shared_chat, last_wake, last_wake_fits,
         quiet_before, action_quiet, yolo_check]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    with tempfile.TemporaryDirectory() as tmp:
        match[0](tmp)
print(f"PASS: 419-routine-share-shows ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
