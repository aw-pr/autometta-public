#!/usr/bin/env python3
"""Offline proofs for wake-up bounds, ownership and native hook delivery."""

from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import socket
import stat
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import lifecycle_events
import session_context
import wakeups


class WakeupTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.other = self.root / "other"
        self.other.mkdir()
        self.now = time.time()
        self.env = patch.dict(os.environ, AUTOMETTA_HOME=str(self.root / "home"), AUTOMETTA_WAKEUPS="1")
        self.env.start()
        self.addCleanup(self.env.stop)
        wakeups.directory().mkdir(parents=True)
        self.socket = socket.socket(socket.AF_UNIX)
        self.addCleanup(self.socket.close)
        self.socket_path = str(self.root / "server.sock")
        try:
            self.socket.bind(self.socket_path)
        except PermissionError:
            # Sandboxed workers cannot bind AF_UNIX. Model only the fixture
            # inode; the real socket validation and native argv still run.
            fixture, real_stat = Path(self.socket_path), Path.stat

            def socket_stat(path, *args, **kwargs):
                if path == fixture:
                    return SimpleNamespace(st_mode=stat.S_IFSOCK)
                return real_stat(path, *args, **kwargs)

            socket_fixture = patch.object(Path, "stat", socket_stat)
            socket_fixture.start()
            self.addCleanup(socket_fixture.stop)
        self.state = wakeups.initial()
        self.state["enabled"] = True
        self.owner = wakeups.register(self.state, str(self.repo), "codex", "chat", self.now - 100,
                                      self.socket_path)
        wakeups.save(self.state)

    def event(self, n=0, at=None, repo=None, stage="01-test", kind="worker_started"):
        return dict(id=str(n), repo=str(repo or self.repo), stage=stage, kind=kind,
                    created_at=datetime.fromtimestamp(at or self.now - 20, timezone.utc).isoformat(),
                    summary="Lifecycle event", evidence="state/state.yaml")

    def dispatch(self, events, now=None):
        jobs = wakeups.dispatch(self.state, events, now or self.now)
        wakeups.save(self.state)
        return jobs

    def observe(self, event="Stop", prompt=None, family="codex", **extra):
        payload = dict(session_id="chat", cwd=str(self.repo), hook_event_name=event, **extra)
        if prompt is not None:
            payload["prompt"] = prompt
        with patch.object(wakeups, "interactive", return_value=True), \
             patch.object(wakeups, "codex_socket", return_value=(self.socket_path, None)):
            wakeups.observe(payload, family)
        self.state = wakeups.load()
        self.owner = self.state["owners"][str(self.repo)]

    def test_thousand_events_become_one_bounded_digest_without_replay(self):
        events = [self.event(n, stage=f"{n:02}-card") for n in range(1000)]
        jobs = self.dispatch(events)
        self.assertEqual(len(jobs), 1)
        self.assertLessEqual(len(jobs[0]["text"]), wakeups.MAX_MESSAGE)
        self.assertIn("other cards coalesced", jobs[0]["text"])
        self.assertEqual(len(self.owner["seen"]), 1000)
        self.assertEqual(self.dispatch(events, self.now + 3600), [])
        self.assertEqual(len(self.state["attempts"]), 1)

    def test_busy_stop_does_not_acknowledge_a_queued_wake(self):
        self.dispatch([self.event()])
        batch = self.owner["pending"]["id"]
        expires = self.owner["expires_at"]
        self.observe()
        self.assertEqual(self.owner["pending"]["status"], "queued")
        self.observe("UserPromptSubmit", f"{wakeups.PREFIX}{batch}] update")
        self.assertIsNone(self.owner["pending"])
        self.assertEqual(self.owner["last_received"]["id"], batch)
        self.assertEqual(self.owner["expires_at"], expires)
        self.observe()
        self.assertIsNone(self.owner["pending"])

    def test_one_outstanding_per_chat_even_when_it_owns_multiple_scopes(self):
        wakeups.register(self.state, "fleet", "codex", "chat", self.now - 100, self.socket_path)
        events = [self.event(), self.event(1, repo=self.other)]
        self.assertEqual(len(self.dispatch(events)), 1)
        self.assertEqual(self.dispatch([self.event(2)], self.now + 200), [])

    def test_repository_owner_takes_priority_over_fleet_without_fanout(self):
        fleet = wakeups.register(self.state, "fleet", "claude", "fleet-chat", self.now - 100)
        self.dispatch([self.event()])
        self.assertIsNone(fleet["pending"])
        self.assertIsNotNone(self.owner["pending"])
        self.dispatch([self.event(1, at=self.now + 100, repo=self.other)], self.now + 120)
        self.assertIsNotNone(fleet["pending"])
        self.assertEqual(len(self.state["attempts"]), 2)

    def test_quota_broadcast_reaches_each_chat_once_within_fleet_limits(self):
        wakeups.register(self.state, "fleet", "codex", "chat", self.now - 100, self.socket_path)
        other = wakeups.register(self.state, str(self.other), "claude", "other-chat", self.now - 100)
        event = self.event(repo="fleet", kind="quota_window_cleared", stage="")
        jobs = self.dispatch([event])
        self.assertEqual([job["session"] for job in jobs], ["chat"])
        self.assertIsNone(other["pending"])
        self.owner["pending"] = None
        self.dispatch([event], self.now + wakeups.COOLDOWN)
        self.assertIn("quota_window_cleared", other["pending"]["message"])
        other["pending"] = None
        self.dispatch([event], self.now + 2 * wakeups.COOLDOWN)
        self.assertEqual(len(self.state["attempts"]), 2)

    def test_coalescing_keeps_role_transitions_and_latest_card_outcome(self):
        events = [self.event(), self.event(1, at=self.now - 15, kind="stage_landed"),
                  self.event(2, kind="verifier_started"), self.event(3, kind="worker_finished")]
        job = self.dispatch(events)[0]
        self.assertIn("stage_landed", job["text"])
        self.assertNotIn('"kind": "worker_started"', job["text"])
        self.assertEqual(set(self.owner["seen"]), {"0", "1", "2", "3"})
        for kind in ("worker_started", "worker_finished", "verifier_started"):
            self.assertIn(kind, job["text"])

    def test_worker_verifier_stalled_and_failed_outcomes_each_qualify(self):
        for n, (kind, result) in enumerate([
                ("fixer_started", "started"), ("fixer_finished", "dispute"),
                ("worker_finished", "pass"), ("worker_finished", "fail"),
                ("verifier_started", "started"), ("verifier_finished", "FAIL"),
                ("stage_blocked", "stalled"), ("stage_blocked", "verifier_failed"),
                ("stage_blocked", "failed")]):
            state = wakeups.initial()
            state["enabled"] = True
            wakeups.register(state, str(self.repo), "codex", "chat", self.now - 100, self.socket_path)
            event = dict(self.event(n, kind=kind), result=result)
            jobs = wakeups.dispatch(state, [event], self.now)
            self.assertEqual(len(jobs), 1, (kind, result))
            self.assertIn(kind + (":" + result if result != "started" else ""), jobs[0]["text"])

    def test_failure_transition_remains_visible_when_a_retry_starts(self):
        failed = dict(self.event(kind="stage_blocked"), result="stalled")
        retry = self.event(1, kind="worker_started", at=self.now - 15)
        text = self.dispatch([failed, retry])[0]["text"]
        self.assertIn("stage_blocked:stalled", text)
        self.assertIn("worker_started", text)

    def test_no_backlog_future_events_expired_lease_or_closed_session(self):
        self.assertEqual(self.dispatch([self.event(at=self.now - 200)]), [])
        self.assertEqual(self.dispatch([self.event(at=self.now + 20)]), [])
        self.assertEqual(self.dispatch([self.event(at=self.now - wakeups.MAX_AGE - 1)]), [])
        self.owner["expires_at"] = self.now - 1
        self.assertEqual(self.dispatch([self.event()]), [])
        self.owner["expires_at"] = self.now + 1000
        self.owner["closed"] = True
        self.assertEqual(self.dispatch([self.event()]), [])

    def test_debounce_is_not_extended_by_continuous_events_and_cooldown_binds(self):
        self.assertEqual(self.dispatch([self.event(at=self.now - 5)]), [])
        events = [self.event(at=self.now - 11), self.event(1, at=self.now - 1)]
        self.assertEqual(len(self.dispatch(events)), 1)
        self.owner["pending"] = None
        self.assertEqual(self.dispatch([self.event(2)], self.now + 119), [])
        self.assertEqual(len(self.dispatch([self.event(2)], self.now + 120)), 1)

    def test_hourly_and_daily_caps_persist_across_restart_and_owner_changes(self):
        for n in range(wakeups.ROUTINE_HOURLY_CAP):
            self.owner["pending"] = None
            self.assertEqual(len(self.dispatch([self.event(n, at=self.now + n * 121 - 20,
                                                          stage=f"{n:02}-card")], self.now + n * 121)), 1)
        self.owner["pending"] = None
        wakeups.save(self.state)
        self.state = wakeups.load()
        self.owner = self.state["owners"][str(self.repo)]
        self.assertEqual(self.dispatch([self.event(999)], self.now + 1000), [])
        self.state["attempts"] = [dict(at=self.now - 4000 - n, cards=[], session="old", scope="old", batch=str(n))
                                  for n in range(wakeups.ROUTINE_DAILY_CAP)]
        self.owner["closed"] = True
        self.owner = wakeups.register(self.state, str(self.repo), "codex", "new-chat", self.now,
                                      self.socket_path)
        self.assertEqual(self.dispatch([self.event(888, at=self.now + 10)], self.now + 30), [])
        self.assertEqual(len(self.state["attempts"]), wakeups.ROUTINE_DAILY_CAP)

    def test_retry_storm_has_a_per_card_cap(self):
        for n in range(wakeups.CARD_HOURLY_CAP):
            self.owner["pending"] = None
            self.assertEqual(len(self.dispatch([self.event(n, at=self.now + n * 121 - 20)],
                                               self.now + n * 121)), 1)
        self.owner["pending"] = None
        self.assertEqual(self.dispatch([self.event(999, at=self.now + 500)], self.now + 600), [])
        self.assertEqual(len(self.dispatch([self.event(1000, at=self.now + 500, stage="02-next")],
                                           self.now + 600)), 1)

    def set_limits(self, chosen):
        (wakeups.directory() / "limits.json").write_text(json.dumps(chosen))

    def test_chat_share_counts_only_matching_routine_attempts_in_the_last_day(self):
        self.set_limits(dict(chat_routine_daily_cap=1))
        older = self.now - wakeups.HOUR
        self.state["attempts"] = [
            dict(at=self.now - wakeups.DAY, session="chat"),
            dict(at=older, session="chat", family="claude"),
            dict(at=older, session="other", family="codex"),
            {"at": older, "session": "chat", "class": "action"},
        ]
        jobs = wakeups.reserve_next(self.state, [self.event()], self.now, wakeups.limits(),
                                   in_flush=False, ready=lambda owner: True)
        self.assertEqual(len(jobs), 1)
        self.assertEqual(self.state["attempts"][-1]["family"], "codex")
        self.owner["pending"] = None
        now = self.now + wakeups.COOLDOWN
        event = self.event(1, at=now - 20)
        self.assertEqual(self.dispatch([event], now), [])
        self.assertEqual(wakeups.held_routine(self.state, [event], now)[0]["reason"], "chat routine daily cap")

    def test_held_broadcast_counts_once_and_uses_first_scope_with_a_held_event(self):
        fleet = wakeups.register(self.state, "fleet", "codex", "chat", self.now - 100, self.socket_path)
        fleet["error"] = "delivery failed"
        broadcast = self.event(repo="fleet", kind="quota_window_cleared")
        later = self.event(1, at=self.now - 15, repo=self.other)
        before = json.dumps(self.state)
        rows = wakeups.held_routine(self.state, [later, broadcast], self.now)
        self.assertEqual(len(rows), 1)
        self.assertEqual((rows[0]["scope"], rows[0]["events"], rows[0]["reason"]),
                         (str(self.repo), 2, "delivery error latched"))
        self.assertEqual(json.dumps(self.state), before)
        self.owner["seen"][broadcast["id"]] = self.now
        rows = wakeups.held_routine(self.state, [later, broadcast], self.now)
        self.assertEqual((rows[0]["scope"], rows[0]["events"]), ("fleet", 2))

    def test_held_reasons_follow_the_fleet_limits_in_priority_order(self):
        event = self.event()
        self.state["attempts"] = [dict(at=self.now - 200, session="chat", cards=[wakeups.card_key(event)])]
        chosen = dict(hourly_cap=1, daily_cap=1, routine_hourly_cap=1, routine_daily_cap=1,
                      chat_routine_daily_cap=1, card_hourly_cap=1, cooldown_seconds=201)
        for key, reason in (("cooldown_seconds", "fleet cooldown"), ("hourly_cap", "fleet hourly cap"),
                            ("daily_cap", "fleet daily cap"), ("routine_hourly_cap", "fleet routine hourly cap"),
                            ("routine_daily_cap", "fleet routine daily cap"),
                            ("chat_routine_daily_cap", "chat routine daily cap"), ("card_hourly_cap", "card hourly cap")):
            with self.subTest(key=key):
                self.set_limits(chosen)
                self.assertEqual(wakeups.held_routine(self.state, [event], self.now)[0]["reason"], reason)
                del chosen[key]
        self.set_limits(chosen)
        self.assertEqual(wakeups.held_routine(self.state, [event], self.now), [])

    def test_held_cards_and_debounce_exclude_events_ready_for_reservation(self):
        self.set_limits(dict(card_hourly_cap=1))
        capped = self.event()
        self.state["attempts"] = [dict(at=self.now - 200, cards=[wakeups.card_key(capped)])]
        young = self.event(1, at=self.now - 3, stage="02-next")
        mature = self.event(2, stage="03-ready")
        held, = wakeups.held_routine(self.state, [capped, young], self.now)
        self.assertEqual((held["events"], held["reason"]), (2, "debounce"))
        held, = wakeups.held_routine(self.state, [capped, young, mature], self.now)
        self.assertEqual((held["events"], held["reason"]), (1, "card hourly cap"))

    def test_status_reports_unknown_when_the_event_store_cannot_be_read(self):
        events = wakeups.home() / "lifecycle-events"
        events.mkdir()
        (events / "unreadable.json").write_text("{")
        state_path = wakeups.directory() / "state.json"
        before = state_path.read_bytes()
        result = subprocess.check_output([wakeups.SCRIPTS / "wakeups.sh", "status"], text=True)
        self.assertIsNone(json.loads(result)["held_routine"])
        self.assertEqual(before, state_path.read_bytes())

    def test_operator_limits_replace_the_defaults_only_while_the_file_is_valid(self):
        defaults = {key: getattr(wakeups, name) for key, (name, _, _) in wakeups.LIMITS.items()}
        self.assertEqual(wakeups.limits(), defaults)
        self.set_limits(dict(routine_hourly_cap=2, cooldown_seconds=30))
        for n in range(2):
            self.owner["pending"] = None
            self.assertEqual(len(self.dispatch([self.event(n, at=self.now + n * 31 - 20, stage=f"{n:02}-card")],
                                               self.now + n * 31)), 1)
        self.owner["pending"] = None
        self.assertEqual(self.dispatch([self.event(9, at=self.now + 80, stage="09-card")], self.now + 100), [])
        for bad in (dict(hourly_cap=100000), dict(cooldown_seconds=0), dict(daily_cap="many"),
                    dict(per_flush=2, no_such_limit=1), [1]):
            self.set_limits(bad)
            self.assertEqual(wakeups.limits(), defaults)
        (wakeups.directory() / "limits.json").write_text("{not json")
        self.assertEqual(wakeups.limits(), defaults)

    def test_one_flush_wakes_one_chat_unless_the_operator_allows_more(self):
        other = wakeups.register(self.state, str(self.other), "claude", "other-chat", self.now - 100)
        self.dispatch([self.event(1), self.event(2, repo=self.other, stage="02-other")])
        self.assertEqual(len(self.state["attempts"]), 1)
        self.assertIsNone(other["pending"])
        self.owner["pending"] = None
        self.set_limits(dict(per_flush=3))
        later = self.now + 2 * wakeups.COOLDOWN
        jobs = self.dispatch([self.event(3, at=later - 20, stage="03-card"),
                              self.event(4, at=later - 20, repo=self.other, stage="04-other")], later)
        self.assertEqual([job["session"] for job in jobs], ["chat"])
        self.assertEqual(other["pending"]["status"], "ready")
        self.assertEqual(len({attempt["batch"] for attempt in self.state["attempts"]}), 3)
        self.assertEqual(self.dispatch([self.event(5, at=later - 20, stage="05-card")], later), [])

    def test_limits_verb_refuses_a_value_outside_its_range_and_changes_nothing(self):
        wakeups.set_limits(["hourly_cap=60", "per_flush=4"], False)
        self.assertEqual((wakeups.limits()["hourly_cap"], wakeups.limits()["per_flush"]), (60, 4))
        for refused in ("cooldown_seconds=1", "hourly_cap=lots", "lease_hours=48"):
            with self.assertRaises(ValueError):
                wakeups.set_limits([refused], False)
        self.assertEqual((wakeups.limits()["cooldown_seconds"], wakeups.limits()["hourly_cap"]),
                         (wakeups.COOLDOWN, 60))
        wakeups.set_limits([], True)
        self.assertEqual(wakeups.limits()["hourly_cap"], wakeups.HOURLY_CAP)

    def test_ambiguous_native_failure_is_latched_and_never_retried(self):
        with patch.object(wakeups, "repos", return_value=[str(self.repo)]), \
             patch.object(wakeups, "records", return_value=[self.event()]), \
             patch.object(wakeups, "native_queue", side_effect=TimeoutError) as send:
            wakeups.flush()
            wakeups.flush()
        self.assertEqual(send.call_count, 1)
        self.state = wakeups.load()
        self.owner = self.state["owners"][str(self.repo)]
        batch = self.owner["pending"]["id"]
        self.assertEqual(self.owner["pending"]["status"], "failed")
        self.observe("UserPromptSubmit", "human prompt")
        self.assertEqual(self.owner["error"], "TimeoutError")
        self.assertEqual(self.owner["pending"]["id"], batch)
        self.assertEqual(len(self.state["attempts"]), 1)

    def test_transport_does_not_hold_the_hook_lock_during_native_delivery(self):
        def receive(owner, text):
            self.observe("UserPromptSubmit", text)
        with patch.object(wakeups, "repos", return_value=[str(self.repo)]), \
             patch.object(wakeups, "records", return_value=[self.event()]), \
             patch.object(wakeups, "native_queue", side_effect=receive):
            wakeups.flush()
        owner = wakeups.load()["owners"][str(self.repo)]
        self.assertIsNone(owner["pending"])
        self.assertTrue(owner["last_received"]["id"])

    def test_parallel_tick_flushes_reserve_only_one_delivery(self):
        sent = []
        def flush():
            try:
                wakeups.flush()
            except BlockingIOError:
                pass
        with patch.object(wakeups, "repos", return_value=[str(self.repo)]), \
             patch.object(wakeups, "records", return_value=[self.event()]), \
             patch.object(wakeups, "native_queue", side_effect=lambda *args: sent.append(args)):
            with ThreadPoolExecutor(max_workers=6) as pool:
                list(pool.map(lambda _: flush(), range(6)))
        self.assertEqual(len(sent), 1)
        self.assertEqual(len(wakeups.load()["attempts"]), 1)

    def test_claude_native_reminder_is_taken_once_and_disabled_or_expired_stays_quiet(self):
        self.state["owners"] = {}
        owner = wakeups.register(self.state, str(self.repo), "claude", "claude-chat", self.now - 100)
        self.assertEqual(self.dispatch([self.event()]), [])
        text = wakeups.take_claude(self.state, "claude-chat", self.now)
        self.assertTrue(text.startswith(wakeups.PREFIX))
        self.assertIsNone(wakeups.take_claude(self.state, "claude-chat", self.now))
        owner["pending"]["status"] = "ready"
        self.assertIsNone(wakeups.take_claude(self.state, "claude-chat", self.now + wakeups.MAX_AGE + 1))
        self.assertIsNone(owner["pending"])
        self.state["enabled"] = False
        self.assertIsNone(wakeups.take_claude(self.state, "claude-chat", self.now))

    def test_native_claude_waiter_exits_two_with_one_reminder(self):
        self.state["owners"] = {}
        wakeups.register(self.state, str(self.repo), "claude", "chat", self.now - 100)
        self.dispatch([self.event()])
        payload = dict(session_id="chat", hook_event_name="Stop", cwd=str(self.repo))
        command = [sys.executable, "-c", """
from pathlib import Path
import runpy
import sys
sys.argv = sys.argv[1:]
sys.path.insert(0, str(Path(sys.argv[0]).parent))
import session_context
session_context.ancestors = lambda: iter([(2, '/bin/claude --model fixture')])
runpy.run_path(sys.argv[0], run_name='__main__')
""", str(Path(wakeups.__file__).resolve())]
        result = subprocess.run(command + ["wait", "claude"],
                                input=json.dumps(payload), text=True, capture_output=True, timeout=5)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertIn(wakeups.PREFIX, result.stderr)
        self.assertEqual(wakeups.load()["owners"][str(self.repo)]["pending"]["status"], "delivered")
        payload["hook_event_name"] = "SessionEnd"
        subprocess.run(command + ["hook", "claude"],
                       input=json.dumps(payload), text=True, capture_output=True, check=True)
        result = subprocess.run(command + ["wait", "claude"],
                                input=json.dumps(payload), text=True, capture_output=True, timeout=5)
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))

    def test_same_stop_boundary_cannot_acknowledge_its_own_async_reminder(self):
        self.state["owners"] = {}
        owner = wakeups.register(self.state, str(self.repo), "claude", "chat", self.now - 100)
        self.dispatch([self.event()])
        payload = dict(session_id="chat", hook_event_name="Stop", cwd=str(self.repo),
                       last_assistant_message="Original response")
        wakeups.take_claude(self.state, "chat", self.now, wakeups.boundary(payload))
        wakeups.save(self.state)
        with patch.object(wakeups, "interactive", return_value=True):
            wakeups.observe(payload, "claude")
            self.assertIsNotNone(wakeups.load()["owners"][str(self.repo)]["pending"])
            wakeups.observe(dict(payload, last_assistant_message="Wake-up handled"), "claude")
        self.assertIsNone(wakeups.load()["owners"][str(self.repo)]["pending"])

    def test_native_queue_targets_owning_socket_and_preserves_model_and_permissions(self):
        with patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as run:
            wakeups.native_queue(self.owner, "message")
        argv = run.call_args.args[0]
        self.assertEqual(argv, ["codex", "queue", "--remote", "unix://" + self.socket_path,
                                "--thread", "chat", "--message", "message"])
        self.assertEqual(run.call_args.kwargs["timeout"], 8)
        self.assertEqual(run.call_args.kwargs["stdin"], subprocess.DEVNULL)

    def test_scope_registration_is_exclusive_and_requires_a_real_socket(self):
        self.assertIsNone(wakeups.register(self.state, str(self.repo), "claude", "other-chat", self.now))
        self.assertEqual(self.owner["session"], "chat")
        with self.assertRaises((OSError, ValueError)):
            wakeups.register(self.state, "fleet", "codex", "bad", self.now, str(self.root / "missing"))
        with patch.object(session_context, "ancestors", return_value=[(os.getpid(), "/bin/codex app-server")]), \
             patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 0, "n" + self.socket_path + "\n")):
            self.assertEqual(session_context.codex_socket(), (self.socket_path, os.getpid()))

    def test_synthetic_prompts_workers_and_corrupt_state_cannot_register_or_reset_caps(self):
        self.state["owners"] = {}
        wakeups.save(self.state)
        payload = dict(session_id="synthetic", cwd=str(self.repo), hook_event_name="UserPromptSubmit",
                       prompt=wakeups.PREFIX + "unknown] update")
        with patch.object(wakeups, "interactive", return_value=True):
            wakeups.observe(payload, "codex")
        self.assertEqual(wakeups.load()["owners"], {})
        with patch.object(session_context, "headless_ancestor", return_value=False):
            self.assertFalse(session_context.interactive(dict(payload, agent_id="worker")))
            self.assertFalse(session_context.interactive(dict(payload, source="fork")))
        path = wakeups.directory() / "state.json"
        path.write_text("broken")
        result = subprocess.run([str(wakeups.SCRIPTS / "wakeups.sh"), "flush"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(path.read_text(), "broken")
        with self.assertRaises(ValueError):
            wakeups.load()

    def test_only_claude_gets_async_rewake_and_install_preserves_other_hooks(self):
        spec = importlib.util.spec_from_file_location("installer", wakeups.SCRIPTS / "lib/install-escalation-hook.py")
        installer = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(installer)
        for family in ("claude", "codex"):
            current = {"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "keep"}]}]}}
            expected = installer.expected_settings(current, wakeups.SCRIPTS / "hooks/session-start-escalations.sh", family)
            self.assertEqual(expected, installer.expected_settings(expected, wakeups.SCRIPTS / "hooks/session-start-escalations.sh", family))
            self.assertEqual(expected["hooks"]["Stop"][0]["hooks"][0]["command"], "keep")
            waits = [hook for groups in expected["hooks"].values() for group in groups for hook in group["hooks"]
                     if hook.get("asyncRewake")]
            self.assertEqual(len(waits), 3 if family == "claude" else 0)

    def test_installer_upgrades_all_old_waiters_once(self):
        settings = self.root / "settings.json"
        command = [str(wakeups.SCRIPTS / "install-escalation-hook.sh"), "--settings", str(settings)]
        def install(*args):
            return subprocess.run(command + list(args), capture_output=True, text=True)
        self.assertEqual(install().returncode, 0)
        current = json.loads(settings.read_text())
        for groups in current["hooks"].values():
            for group in groups:
                for hook in group["hooks"]:
                    if hook.get("asyncRewake"):
                        hook["timeout"] = wakeups.LEASE
        settings.write_text(json.dumps(current))
        self.assertEqual(install("--check").returncode, 1)
        self.assertEqual(install().returncode, 0)
        self.assertEqual(install("--check").returncode, 0)
        waits = [hook["timeout"] for groups in json.loads(settings.read_text())["hooks"].values()
                 for group in groups for hook in group["hooks"] if hook.get("asyncRewake")]
        self.assertEqual(len(waits), 3)
        self.assertTrue(all(timeout > wakeups.LEASE_MAX for timeout in waits))

    def test_broker_recognises_an_already_running_legacy_waiter(self):
        self.state["owners"].clear()
        owner = wakeups.register(self.state, str(self.repo), "claude", "old-chat", self.now - 100)
        wakeups.save(self.state)
        key = hashlib.sha256(b"old-chat").hexdigest()
        path = wakeups.directory() / (key + ".waiter.lock")
        with subprocess.Popen([sys.executable, "-c", """
import fcntl, sys
with open(sys.argv[1], 'a') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    print('armed', flush=True)
    sys.stdin.read()
""", str(path)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as old:
            try:
                self.assertEqual(old.stdout.readline().strip(), "armed")
                with patch.object(sys, "argv", ["wakeups", "flush"]), patch.object(wakeups, "repos", return_value=[]), \
                     patch.object(wakeups, "records", return_value=[self.event()]):
                    self.assertEqual(wakeups.main(), 0)
                self.assertEqual(wakeups.load()["owners"][str(self.repo)]["pending"]["status"], "ready")
            finally:
                old.terminate()
        self.assertFalse(wakeups.transport_ready(owner))

    def test_idle_delivery_after_renewal_and_native_waiter_loss(self):
        self.state["owners"].clear()
        owner = wakeups.register(self.state, str(self.repo), "claude", "chat", self.now)
        owner["expires_at"] = owner["lease_until"] = self.now + wakeups.LEASE_MAX
        wakeups.save(self.state)
        clock = self.root / "clock"
        clock.write_text(str(self.now))
        def start():
            proc = subprocess.Popen([sys.executable, "-c", """
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import wakeups
wakeups.time.time = lambda: float(Path(sys.argv[2]).read_text())
wakeups.interactive = lambda _: True
sys.exit(wakeups.wait(dict(session_id="chat", hook_event_name="Stop")))
""", str(wakeups.SCRIPTS / "lib"), str(clock)], stderr=subprocess.PIPE, text=True)
            self.addCleanup(proc.communicate)
            self.addCleanup(proc.kill)
            deadline = time.monotonic() + 5
            while not wakeups.transport_ready(owner):
                self.assertIsNone(proc.poll())
                self.assertLess(time.monotonic(), deadline)
                time.sleep(.01)
            return proc

        def flush(at):
            with patch.object(sys, "argv", ["wakeups", "flush"]), patch.object(wakeups, "repos", return_value=[]), \
                 patch.object(wakeups, "records", return_value=[self.event(at=at - 20)]), \
                 patch.object(wakeups.time, "time", return_value=at):
                self.assertEqual(wakeups.main(), 0)

        first = start()
        late = self.now + 13 * wakeups.HOUR
        clock.write_text(str(late))
        flush(late)
        self.assertIn(wakeups.PREFIX, first.communicate(timeout=5)[1])
        self.assertEqual(first.returncode, 2)
        with patch.object(wakeups, "interactive", return_value=True):
            wakeups.observe(dict(session_id="chat", hook_event_name="Stop", turn_id="ack"), "claude")
        old = start()
        old.kill()
        old.wait(timeout=5)
        state = wakeups.load()
        at = self.now + wakeups.LEASE_MAX - 3600
        for _ in range(3):
            wakeups.renew(state, at)
            at += 6 * wakeups.HOUR
        wakeups.save(state)
        clock.write_text(str(at))
        flush(at)
        self.assertEqual(wakeups.load()["attempts"], [])
        self.assertIsNone(wakeups.load()["owners"][str(self.repo)]["pending"])
        replacement = start()
        flush(at)
        self.assertIn(wakeups.PREFIX, replacement.communicate(timeout=5)[1])
        self.assertEqual(replacement.returncode, 2)
        self.assertEqual(wakeups.load()["owners"][str(self.repo)]["pending"]["status"], "delivered")

    def test_disable_enable_and_explicit_acknowledgement_preserve_spend_limits(self):
        self.dispatch([self.event()])
        batch = self.owner["pending"]["id"]
        script = str(wakeups.SCRIPTS / "wakeups.sh")
        subprocess.run([script, "disable"], check=True, capture_output=True)
        env = dict(os.environ)
        env.pop("CODEX_THREAD_ID", None)
        subprocess.run([script, "enable"], check=True, capture_output=True, env=env)
        state = wakeups.load()
        self.assertEqual(len(state["attempts"]), 1)
        self.assertEqual(state["owners"][str(self.repo)]["pending"]["id"], batch)
        wrong = subprocess.run([script, "acknowledge", "--session", "chat", "--batch", "wrong"], capture_output=True)
        self.assertEqual(wrong.returncode, 1)
        subprocess.run([script, "acknowledge", "--session", "chat", "--batch", batch],
                       check=True, capture_output=True)
        state = wakeups.load()
        self.assertIsNone(state["owners"][str(self.repo)]["pending"])
        self.assertEqual(len(state["attempts"]), 1)

    def test_busy_fleet_and_repo_take_turns_across_restarts(self):
        fleet = wakeups.register(self.state, "fleet", "claude", "fleet-chat", self.now - 100)
        self.state["owners"] = {"fleet": fleet, str(self.repo): self.owner}
        for n, expected in enumerate(["fleet", str(self.repo), "fleet", str(self.repo)]):
            now = self.now + n * 121
            events = [self.event(f"repo-{n}", at=now - 20),
                      self.event(f"fleet-{n}", at=now - 20, repo=self.other)]
            self.dispatch(events, now)
            self.assertEqual(self.state["attempts"][-1]["scope"], expected)
            self.assertEqual(len(self.state["attempts"]), n + 1)
            self.state["owners"][expected]["pending"] = None
            wakeups.save(self.state)
            self.state = wakeups.load()

    def test_multiple_scopes_do_not_give_one_chat_extra_priority(self):
        self.owner["last_sent"] = self.now - 121
        wakeups.register(self.state, "fleet", "codex", "chat", self.now - 100,
                         self.socket_path)
        other = wakeups.register(self.state, str(self.other), "claude", "other-chat", self.now - 100)
        events = [self.event(), self.event(1, repo=self.root / "third"),
                  self.event(2, repo=self.other)]
        self.dispatch(events)
        self.assertEqual(self.state["attempts"][-1]["scope"], str(self.other))
        self.assertIsNotNone(other["pending"])
        self.assertIsNone(self.owner["pending"])

    def test_global_cooldown_prevents_a_fleet_wide_burst(self):
        other = wakeups.register(self.state, str(self.other), "claude", "other-chat", self.now - 100)
        self.dispatch([self.event(), self.event(1, repo=self.other)])
        self.assertIsNotNone(self.owner["pending"])
        self.assertIsNone(other["pending"])
        self.assertEqual(len(self.state["attempts"]), 1)

    def test_long_paths_keep_whole_rows_and_material_outcomes_ahead_of_starts(self):
        events = [self.event(n, stage=f"{n:02}-card") for n in range(30)]
        events[-1]["kind"] = "run_blocked"
        for event in events:
            event.update(repo="/" + "r" * 1000, evidence="e" * 1000, summary="s" * 1000)
        text = wakeups.message("batch", events)
        self.assertLessEqual(len(text), wakeups.MAX_MESSAGE)
        rows = [json.loads(line) for line in text.splitlines() if line.startswith("{")]
        self.assertEqual(rows[0]["kind"], "run_blocked")
        self.assertIn("other cards coalesced", text)


class WakeupPolicyTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.now = int(time.time())
        self.repos = [self.root / name for name in ("first", "second")]
        env = patch.dict(os.environ, AUTOMETTA_HOME=str(self.root / "controller"), AUTOMETTA_WAKEUPS="1")
        env.start()
        self.addCleanup(env.stop)
        wakeups.directory().mkdir(parents=True)
        state = wakeups.initial()
        state["enabled"] = True
        for repo in self.repos:
            (repo / "state").mkdir(parents=True)
            self.set_stages(repo, [])
            wakeups.register(state, str(repo), "claude", repo.name, self.now - 100)
        wakeups.save(state)

    def iso(self, offset):
        return datetime.fromtimestamp(self.now + offset, timezone.utc).isoformat()

    def set_stages(self, repo, stages):
        (repo / "state/state.yaml").write_text(json.dumps(dict(stages=stages)))

    def stage(self, stage_id="01-card", started=-80):
        return dict(id=stage_id, run_id="run-20261126-010203", status="in_progress", started_at=self.iso(started))

    def transition(self, repo, before, after, kind):
        self.set_stages(repo, after)
        lifecycle_events.stage_changes(repo, dict(stages=before), dict(stages=after))
        stages = {row["id"] for row in after}
        return {record["id"] for record in lifecycle_events.records([repo])
                if record["kind"] == kind and record["stage"] in stages}

    def block(self, repo, started=-80):
        row = self.stage(started=started)
        return self.transition(repo, [row], [dict(row, status="failed")], "stage_blocked")

    def routine(self, repo, stage="01-card"):
        return lifecycle_events.emit(repo, "worker_started", stage, stage, summary="Worker started").stem

    def history(self, count, age, *, routine=0, same_card=0):
        state = wakeups.load()
        card = wakeups.card_key(dict(repo=str(self.repos[0]), stage="01-card"))
        state["attempts"] = [dict(at=self.now - age - i, cards=[card] if i < same_card else [],
                                  batch=f"historical-{i}") for i in range(count)]
        for attempt in state["attempts"][routine:]:
            attempt["class"] = "action"
        wakeups.save(state)

    def flush(self, offset):
        with patch.object(wakeups, "repos", return_value=self.repos), \
             patch.object(wakeups.time, "time", return_value=self.now + offset), \
             patch.object(wakeups, "native_queue", side_effect=AssertionError("unexpected native queue")) as send:
            wakeups.flush(ready=lambda owner: True)
        send.assert_not_called()
        return wakeups.load()

    def clear(self, state, repo):
        state["owners"][str(repo)]["pending"] = None
        wakeups.save(state)

    def test_pending_contains_only_the_escalation_and_ack_removes_its_binding(self):
        repo = self.repos[0]
        self.block(repo)
        directory = self.root / "escalations"
        script = wakeups.SCRIPTS / "escalations.sh"
        with patch.dict(os.environ, AUTOMETTA_ESCALATIONS=str(directory), AUTOMETTA_NOTIFY="0"):
            subprocess.run(["bash", "-c", 'source "$1"; escalation_write "$2" 01-card failed fixture',
                            "test", script, repo], check=True, capture_output=True)
            pending = directory / "pending"
            document, = pending.glob("*.md")
            self.assertEqual([p for p in pending.rglob("*") if p.is_file()], [document])
            binding = directory / ".episodes" / (document.name + ".json")
            episode = json.loads(binding.read_text())

            def eligible():
                return wakeups.aged_escalations([repo], set(), {}, self.now + 3600)

            self.assertIn(episode, eligible())
            binding.write_text(json.dumps("previous episode"))
            self.assertFalse(eligible())
            legacy = pending / ".episodes" / binding.name
            legacy.parent.mkdir(exist_ok=True)
            binding.rename(legacy)
            self.assertFalse(eligible())
            legacy.write_text(json.dumps(episode))
            binding.write_text(json.dumps(episode))
            self.assertIn(episode, eligible())
            subprocess.run([script, "ack", document.stem], check=True, capture_output=True)
            self.assertFalse(binding.exists())
            self.assertFalse(legacy.exists())
            self.assertFalse(eligible())

    def test_held_routine_reports_a_live_action_on_another_scope_of_the_chat(self):
        routine, action = self.repos
        self.routine(routine)
        action_ids = self.block(action)
        self.assertTrue(action_ids)
        state = wakeups.load()
        state["owners"][str(action)]["session"] = routine.name
        state["owners"][str(action)]["error"] = "queue failed"
        events = lifecycle_events.records(self.repos)
        held, = wakeups.held_routine(state, events, self.now + 20)
        self.assertEqual((held["scope"], held["reason"], held["action_waiting"]),
                         (str(routine), "delivery error latched", True))
        state["seen_actions"].update(dict.fromkeys(action_ids, self.now))
        held, = wakeups.held_routine(state, events, self.now + 20)
        self.assertFalse(held["action_waiting"])

    def test_mixed_history_action_wins_last_slot_and_hour_releases(self):
        routine, action = self.repos
        self.history(14, 1300, routine=5)
        self.routine(routine)
        first = self.block(action)
        state = self.flush(20)
        self.assertEqual(len(state["attempts"]), 15)
        self.assertEqual(state["attempts"][-1]["class"], "action")
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), first)
        self.assertIsNone(state["owners"][str(routine)]["pending"])
        self.clear(state, action)
        newer = self.block(action, started=-50) - first
        self.assertEqual(len(self.flush(150)["attempts"]), 15)
        state = self.flush(2300)
        self.assertEqual(len(state["attempts"]), 16)
        self.assertEqual(sum(self.now + 2300 - row["at"] < wakeups.HOUR for row in state["attempts"]), 2)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), newer)
        self.assertIsNone(state["owners"][str(routine)]["pending"])

    def test_new_attempt_cannot_revive_old_failure_or_spend_routine_card_capacity(self):
        repo = self.repos[0]
        self.history(6, 250, routine=6, same_card=4)
        self.routine(repo)
        old = self.block(repo)
        new = self.block(repo, started=-70) - old
        state = self.flush(20)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), new)
        self.assertIn("stage_blocked", state["owners"][str(repo)]["pending"]["message"])
        self.assertNotIn("worker_started", state["owners"][str(repo)]["pending"]["message"])
        self.clear(state, repo)
        newer = self.block(repo, started=-60) - old - new
        state = self.flush(145)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), newer)
        self.assertEqual(len(state["attempts"]), 8)
        self.clear(state, repo)
        self.assertEqual(len(self.flush(270)["attempts"]), 8)

    def test_actions_take_turns_and_outstanding_chat_blocks_its_other_scope(self):
        first, second = self.repos
        state = wakeups.load()
        wakeups.register(state, "fleet", "claude", first.name, self.now - 100)
        wakeups.save(state)
        outside = self.root / "outside"
        (outside / "state").mkdir(parents=True)
        self.repos.append(outside)
        first_ids = self.block(first)
        second_ids = self.block(second)
        fleet_ids = self.block(outside)
        state = self.flush(20)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), first_ids)
        state = self.flush(145)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), second_ids)
        self.assertEqual(len(self.flush(270)["attempts"]), 2)
        self.clear(state, first)
        state = self.flush(395)
        self.assertEqual(state["attempts"][-1]["scope"], "fleet")
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), fleet_ids)

    def test_less_recent_chat_wins_when_both_have_eligible_actions(self):
        first, second = self.repos
        first_ids = self.block(first)
        second_ids = self.block(second)
        state = self.flush(20)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), first_ids)
        self.clear(state, first)
        newest = self.block(first, started=-60) - first_ids
        state = self.flush(145)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), second_ids)
        self.assertIsNone(state["owners"][str(first)]["pending"])
        state = self.flush(270)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), newest)

    def test_capacity_release_rechecks_active_cleared_halt_and_integration(self):
        first, second = self.repos
        command = '''source "$1/budget.sh"
budget_halt "$2" state-corrupt
budget_halt "$2" state-corrupt
budget_halt "$3" state-corrupt
'''
        for repo in self.repos:
            (repo / "state/budget.json").write_text('{"halted":false}')
        subprocess.run(["bash", "-c", command, "test", str(wakeups.SCRIPTS), str(first), str(second)],
                       check=True, capture_output=True)
        halts = {row["repo"]: row["id"] for row in lifecycle_events.records(self.repos)}
        self.assertEqual(len(lifecycle_events.records(self.repos)), 2)
        row = self.stage()
        awaiting = dict(row, status="completed", completed_at=self.iso(-20),
                        integration=dict(state="awaiting", head="a" * 40))
        first_awaiting = self.transition(first, [row], [awaiting], "stage_awaiting_integration")
        second_awaiting = self.transition(second, [row], [awaiting], "stage_awaiting_integration")
        self.history(72, wakeups.DAY - 1000, routine=24)
        self.assertEqual(len(self.flush(20)["attempts"]), 72)
        (second / "state/budget.json").write_text('{"halted":false}')
        landed = dict(awaiting, integration=dict(state="merged", head="a" * 40))
        self.transition(first, [awaiting], [landed], "stage_landed")
        state = self.flush(1050)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), {halts[str(first)]})
        self.assertTrue(first_awaiting.isdisjoint(state["seen_actions"]))
        state = self.flush(1175)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), second_awaiting)
        self.assertNotIn(halts[str(second)], state["seen_actions"])

    def test_setup_stall_without_worker_start_has_new_identity_after_retry(self):
        repo = self.repos[0]
        self.set_stages(repo, [dict(self.stage(), status="pending", started_at=None)])
        command = '''source "$1/tick.sh"
state_apply_json "$2/state/state.yaml" '.stages[0].status = "stalled"'
state_apply_json "$2/state/state.yaml" '.stages[0].status = "pending"'
state_apply_json "$2/state/state.yaml" '.stages[0].status = "stalled"'
'''
        subprocess.run(["bash", "-c", command, "test", str(wakeups.SCRIPTS), str(repo)],
                       check=True, capture_output=True)
        events = lifecycle_events.records([repo])
        self.assertEqual([row["kind"] for row in events], ["stage_blocked", "stage_blocked"])
        state = self.flush(20)
        self.assertEqual(state["attempts"][-1]["event_ids"], [events[-1]["id"]])
        self.assertNotIn(events[0]["id"], state["seen_actions"])

    def test_omitted_action_rows_remain_eligible_and_each_is_reserved_once(self):
        repo = self.repos[0]
        rows = [self.stage(f"{i:02d}-card") for i in range(12)]
        event_ids = self.transition(repo, rows, [dict(row, status="stalled") for row in rows], "stage_blocked")
        state = self.flush(20)
        sent = set(state["attempts"][-1]["event_ids"])
        self.assertLess(len(sent), len(event_ids))
        self.assertLessEqual(len(sent), wakeups.MAX_ROWS)
        self.assertIn("other decisions waiting", state["owners"][str(repo)]["pending"]["message"])
        self.clear(state, repo)
        state = self.flush(145)
        remaining = set(state["attempts"][-1]["event_ids"])
        self.assertEqual(remaining, event_ids - sent)
        self.clear(state, repo)
        self.assertEqual(len(self.flush(1050)["attempts"]), 2)

    def test_deferred_actions_respect_owner_replacement_and_lease_expiry(self):
        first, second = self.repos
        self.history(72, wakeups.DAY - 1000)
        self.block(first)
        self.block(second)
        state = self.flush(20)
        wakeups.register(state, str(first), "claude", "replacement", self.now + 30, replace=True)
        state["owners"][str(second)]["expires_at"] = self.now + 30
        wakeups.save(state)
        with patch.object(wakeups.time, "time", return_value=self.now + 40), \
             patch.object(wakeups, "interactive", return_value=True):
            wakeups.observe(dict(cwd=str(second), session_id=second.name, hook_event_name="UserPromptSubmit"), "claude")
        state = self.flush(1050)
        self.assertEqual(state["attempts"], [])
        self.assertEqual(state["owners"][str(second)]["registered_at"], self.now + 40)

    def test_unclaimed_action_rechecked_after_listener_returns(self):
        repo = self.repos[0]
        self.block(repo)
        state = self.flush(20)
        first = state["owners"][str(repo)]["pending"]["id"]
        now = self.now + wakeups.MAX_AGE + 21
        self.assertIsNone(wakeups.take_claude(state, repo.name, now))
        wakeups.save(state)
        state = self.flush(now - self.now)
        pending = state["owners"][str(repo)]["pending"]
        self.assertNotEqual(first, pending["id"])
        self.assertEqual(len(state["attempts"]), 2)
        self.assertEqual(wakeups.take_claude(state, repo.name, now), pending["message"])
        self.assertIsNone(wakeups.take_claude(state, repo.name, now))

    def test_original_action_can_wait_a_full_daily_window_under_a_renewed_lease(self):
        repo = self.repos[0]
        self.history(72, 150)
        episodes = self.block(repo)
        state = self.flush(20)
        self.assertEqual(len(state["attempts"]), 72)
        original = state["owners"][str(repo)]["registered_at"]
        for offset in (40000, 80000):
            wakeups.register(state, str(repo), "claude", repo.name, self.now + offset)
        wakeups.save(state)
        state = self.flush(wakeups.DAY)
        self.assertEqual(state["owners"][str(repo)]["registered_at"], original)
        self.assertEqual(len(state["attempts"]), 1)
        self.assertEqual(set(state["attempts"][-1]["event_ids"]), episodes)


if __name__ == "__main__":
    unittest.main()
