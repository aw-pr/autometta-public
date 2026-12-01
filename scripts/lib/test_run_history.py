"""Retry and opt-in cases exercised against temporary repositories only."""

import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import run_history as history


A = "run-20261122-080000"
B = "run-20261122-090000"


class BoundaryTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        self.state = self.repo / "state"
        self.state.mkdir()
        self.git("init", "-q", "-b", "dev")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@local")
        self.store = self.repo / ".git" / "autometta-run-history"
        self.store.mkdir()

    def git(self, *args):
        return subprocess.check_output(["git", "-C", self.repo, *args], text=True).strip()

    def observe(self, rows, *, enabled=True, halted=False, failures=0):
        budget = {"halted": halted, "halt_reason": "failure-cap", "consecutive_failures": failures,
                  "halted_at": "2026-11-22T10:00:00Z"}
        (self.state / "budget.json").write_text(json.dumps(budget))
        (self.state / "state.yaml").write_text(json.dumps({"stages": [
            {"id": name, "run_id": run, "status": status} for run, name, status in rows]}))
        history.observe(self.repo, self.store, enabled)

    def cursor(self):
        return json.loads((self.store / "cursor.json").read_text())

    def report(self, run):
        return json.loads(self.git("show", f"{history.REF}:runs/{run}.json"))

    def test_transient_render_failure_retains_original_boundaries(self):
        rows = [(A, "stageA", "in_progress")]
        self.observe(rows)
        with patch.object(history, "render", side_effect=ValueError("temporarily unavailable")):
            self.observe(rows, halted=True)
            self.observe([(B, "stageB", "pending")], halted=True)
            self.assertEqual([e["run"] for e in self.cursor()["pending"]], [A])
        self.observe([(B, "stageB", "pending")])
        self.assertEqual(self.report(A)["stages"][0]["id"], "stageA")
        self.assertEqual(self.git("rev-list", "--count", history.REF), "1")

    def test_ambiguous_halt_does_not_become_attributable_later(self):
        both = [(A, "a", "pending"), (B, "b", "pending")]
        self.observe(both)
        self.observe(both, halted=True)
        self.observe(both[:1], halted=True)
        self.assertEqual(self.git("for-each-ref", history.REF), "")

    def test_failure_cap_after_last_worker_exits(self):
        rows = [(B, "historical", "verifier_failed"), (A, "a", "in_progress")]
        self.observe(rows)
        rows[-1] = (A, "a", "verifier_failed")
        self.observe(rows, failures=3)
        self.observe(rows, failures=3, halted=True)
        self.assertEqual(self.report(A)["outcome"], "halted")

    def test_one_failed_capture_does_not_block_other_runs(self):
        self.observe([(A, "invalid/id", "pending"), (B, "ok", "pending")])
        self.observe([(A, "invalid/id", "completed"), (B, "ok", "completed")])
        self.assertEqual(self.report(B)["outcome"], "finished")
        self.assertEqual([e["run"] for e in self.cursor()["parked"]], [A])
        self.assertEqual(self.cursor()["pending"], [])

    def test_incomplete_halt_capture_leaves_later_finish_deliverable(self):
        self.observe([(A, "invalid/id", "pending")])
        self.observe([(A, "invalid/id", "pending")], halted=True)
        self.observe([(A, "valid", "completed")])
        self.assertEqual(self.report(A)["outcome"], "finished")
        self.assertEqual(len(self.cursor()["parked"]), 1)

    def test_replay_after_git_commit_before_ack(self):
        rows = [(A, "a", "in_progress")]
        self.observe(rows)
        write = history.atomic_json
        def crash_before_ack(path, value):
            if value["finished"] and not value["pending"]:
                raise OSError("simulated interruption")
            write(path, value)
        with self.assertRaises(OSError), patch.object(history, "atomic_json", crash_before_ack):
            self.observe([(A, "a", "completed")])
        head = self.git("rev-parse", history.REF)
        self.observe([(A, "a", "completed")])
        self.assertEqual(self.git("rev-parse", history.REF), head)
        self.assertEqual(self.cursor()["pending"], [])


if __name__ == "__main__":
    unittest.main()
