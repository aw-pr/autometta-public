#!/usr/bin/env bash
# Usage: fleet-slot-explicit-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/253-fleet-slot-explicit.md
python3 -IB - "$root" "${1:-}" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from unittest.mock import patch

root = Path(sys.argv[1])
only = sys.argv[2]
sys.path.insert(0, str(root / "scripts/lib"))


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Fixture:
    def __init__(self, work):
        self.work = work
        self.home = work / "home"
        self.repo = work / "subscriber"
        self.outside = work / "elsewhere"
        for path in (self.home, self.repo, self.outside):
            path.mkdir()
        os.environ.update(AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                          AUTOMETTA_WAKEUPS="1", HOME=str(self.home))
        import wakeups
        self.w = wakeups
        wakeups.directory().mkdir(parents=True, exist_ok=True)
        state = wakeups.initial()
        state["enabled"] = True
        wakeups.save(state)
        self.now = time.time()

    def state(self):
        return json.loads((self.w.directory() / "state.json").read_text())

    def put(self, state):
        self.w.save(state)

    def observe(self, cwd, session, event="UserPromptSubmit"):
        payload = dict(hook_event_name=event, session_id=session, cwd=str(cwd), prompt="a human prompt")
        if event == "SessionStart":
            payload = dict(payload, source="startup")
            payload.pop("prompt")
        repos = [str(self.repo)]
        with patch.object(self.w, "interactive", return_value=True), \
             patch.object(self.w, "repos", return_value=repos):
            self.w.observe(payload, "claude", blocking=True)

    def cli(self, *args, cwd=None):
        env = dict(os.environ, AUTOMETTA_HOME=str(self.home), PHAT_CONTROLLER_HOME=str(self.home),
                   HOME=str(self.home), AUTOMETTA_WAKEUPS="1")
        env.pop("CLAUDECODE", None)
        env.pop("CODEX_THREAD_ID", None)
        return subprocess.run([str(root / "scripts/wakeups.sh"), *args], cwd=cwd or self.outside,
                              env=env, capture_output=True, text=True, timeout=30)


def owner_sessions(state):
    return {scope: owner["session"] for scope, owner in state["owners"].items()}


def case_observe_outside_repo(f):
    f.observe(f.outside, "stray-chat")
    f.observe(f.outside, "stray-start", event="SessionStart")
    owners = f.state()["owners"]
    require("fleet" not in owners, f"a chat outside any subscriber repo claimed the fleet slot: {owners}")
    require(not owners, f"a chat outside any subscriber repo registered somewhere: {owners}")


def case_observe_inside_repo(f):
    f.observe(f.repo, "repo-chat")
    owners = owner_sessions(f.state())
    require(owners.get(str(f.repo)) == "repo-chat", f"a chat in a subscriber repo did not claim its repo: {owners}")
    require("fleet" not in owners, f"a repo chat also claimed fleet: {owners}")


def case_lapsed_fleet_not_taken(f):
    state = f.state()
    f.w.register(state, "fleet", "claude", "old-fleet", f.now - 10_000)
    state["owners"]["fleet"]["expires_at"] = f.now - 60
    f.put(state)
    f.observe(f.outside, "stray-chat")
    owners = owner_sessions(f.state())
    require(owners.get("fleet") == "old-fleet",
            f"a stray chat took over a lapsed fleet slot: {owners}")


def case_enable_fleet_explicit(f):
    result = f.cli("enable", "claude", "--session", "fleet-chat", "--fleet")
    require(result.returncode == 0, f"enable --fleet failed: {result.stderr}")
    require(owner_sessions(f.state()).get("fleet") == "fleet-chat", "enable --fleet did not claim fleet")


def case_enable_repo_explicit(f):
    result = f.cli("enable", "claude", "--session", "repo-chat", "--repo", str(f.repo))
    require(result.returncode == 0, f"enable --repo failed: {result.stderr}")
    require(owner_sessions(f.state()).get(str(f.repo.resolve())) == "repo-chat", "enable --repo did not claim the repo")


def case_enable_no_scope_outside(f):
    before = f.state()
    result = f.cli("enable", "claude", "--session", "stray", cwd=f.outside)
    after = f.state()
    require(result.returncode != 0, "enable with no --repo or --fleet outside a subscriber repo succeeded")
    require("fleet" not in after["owners"], f"enable with no scope claimed fleet: {after['owners']}")
    require(after["owners"] == before["owners"], "a refused enable changed the owners")
    last = (result.stderr.strip().splitlines() or [""])[-1]
    require(("--fleet" in last) and ("--repo" in last),
            f"the refusal does not name --repo and --fleet: {result.stderr!r}")


def not_usage_error(result, why):
    require("invalid choice" not in result.stderr,
            f"{why}: refused as an unknown command, not by release: {result.stderr.strip()[:160]!r}")


def seeded(f):
    state = f.state()
    for scope, session in (("fleet", "chat-a"), ("/repos/x", "chat-a"), ("/repos/y", "chat-b")):
        f.w.register(state, scope, "claude", session, f.now - 100)
    f.put(state)


def case_release(f):
    seeded(f)
    result = f.cli("release", "claude", "--session", "chat-a")
    require(result.returncode == 0, f"release failed: {result.stderr or result.stdout}")
    owners = f.state()["owners"]
    require(owners["fleet"]["closed"] is True and owners["/repos/x"]["closed"] is True,
            f"release did not close every slot the session owns: {owners}")
    require(owners["/repos/y"]["closed"] is False and owners["/repos/y"]["session"] == "chat-b",
            "release touched another session's slot")
    claim = f.cli("enable", "claude", "--session", "new-fleet", "--fleet")
    require(claim.returncode == 0 and owner_sessions(f.state())["fleet"] == "new-fleet",
            f"a released fleet slot could not be claimed with enable --fleet: {claim.stderr}")


def case_release_sticks(f):
    result = f.cli("enable", "claude", "--session", "chat-a", "--repo", str(f.repo))
    require(result.returncode == 0, f"enable --repo failed: {result.stderr}")
    released = f.cli("release", "claude", "--session", "chat-a")
    require(released.returncode == 0, f"release failed: {released.stderr or released.stdout}")
    f.observe(f.repo, "chat-a")
    f.observe(f.repo, "chat-a", event="SessionStart")
    owner = f.state()["owners"][str(f.repo.resolve())]
    require(owner["session"] == "chat-a" and owner["closed"] is True,
            f"a released slot was reopened by the session's next prompt: {owner}")
    f.observe(f.repo, "chat-b")
    owner = f.state()["owners"][str(f.repo.resolve())]
    require(owner["session"] == "chat-b" and owner["closed"] is False,
            f"another chat could not claim a released repo slot automatically: {owner}")


def case_release_unknown(f):
    seeded(f)
    before = f.state()["owners"]
    result = f.cli("release", "claude", "--session", "nobody")
    require(result.returncode != 0, "release of a session that owns no slot succeeded")
    not_usage_error(result, "release_unknown")
    require(f.state()["owners"] == before, "a refused release changed the owners")


def case_release_pending(f):
    seeded(f)
    state = f.state()
    state["owners"]["/repos/x"]["pending"] = dict(id="batch-1", status="delivered", events=["e1"], at=f.now)
    f.put(state)
    before = f.state()["owners"]
    result = f.cli("release", "claude", "--session", "chat-a")
    require(result.returncode != 0, "release closed a slot with an outstanding wake")
    not_usage_error(result, "release_pending")
    last = (result.stderr.strip().splitlines() or [""])[-1]
    require("acknowledge" in last,
            f"refusal does not point at acknowledge: {result.stderr!r}")
    require(f.state()["owners"] == before, "a refused release changed the owners")


cases = dict(observe_outside_repo=case_observe_outside_repo, observe_inside_repo=case_observe_inside_repo,
             lapsed_fleet_not_taken=case_lapsed_fleet_not_taken, enable_fleet_explicit=case_enable_fleet_explicit,
             enable_repo_explicit=case_enable_repo_explicit, enable_no_scope_outside=case_enable_no_scope_outside,
             release=case_release, release_sticks=case_release_sticks, release_unknown=case_release_unknown, release_pending=case_release_pending)
if only and only not in cases:
    sys.exit("unknown case: " + only)
failed = False
for name, run_case in cases.items():
    if only and only != name:
        continue
    with tempfile.TemporaryDirectory() as temp:
        saved = dict(os.environ)
        try:
            for module in ("wakeups", "lifecycle_events"):
                sys.modules.pop(module, None)
            run_case(Fixture(Path(temp).resolve()))
        except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as err:
            sys.exit(f"FAIL: 253-fleet-slot-explicit: {name}: {err}")
        finally:
            os.environ.clear()
            os.environ.update(saved)
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 253-fleet-slot-explicit\n'
