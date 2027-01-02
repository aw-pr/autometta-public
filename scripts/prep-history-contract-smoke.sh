#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=regression suite for kept preparation intervals; no stage card freezes it
#
# Drives the real meter, card-lint, card-test and add-stage against disposable
# repositories and a disposable controller home. Offline; no agent starts.
#
# Usage: prep-history-contract-smoke.sh [case ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
python3 -I -B - "$root" "$@" <<'PY'
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import time

ROOT = Path(sys.argv[1])
METER = ROOT / "scripts/lib/prep-meter.py"
CARD = "10-meter"
FIELDS = {"repo", "card", "since", "until", "seconds", "opened_by", "closed_by", "sources", "route"}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def ago(seconds):
    return (datetime.now(timezone.utc) - timedelta(seconds=seconds)).isoformat()


class Fixture:
    def __init__(self, path):
        self.path = path.resolve()
        self.home = self.path / "controller"
        self.home.mkdir()
        (self.home / "config.yaml").write_text("version: 1\n")
        (self.path / "home").mkdir()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.path / "home"), AUTOMETTA_HOME=str(self.home),
                        PHAT_CONTROLLER_HOME=str(self.home), AUTOMETTA_ROOT=str(ROOT), AUTOMETTA_WAKEUPS="0",
                        AUTOMETTA_NOTIFY="0", PYTHONDONTWRITEBYTECODE="1", GIT_CONFIG_NOSYSTEM="1",
                        GIT_CONFIG_GLOBAL=os.devnull)
        self.cards = self.home / "prep-meter/cards"
        self.repo = self.clone("repo")
        self.card = self.repo / f"stage-cards/{CARD}.md"

    def clone(self, name):
        repo = self.path / name
        (repo / "stage-cards").mkdir(parents=True)
        (repo / "state").mkdir()
        (repo / "state/state.yaml").write_text("current_stage: null\nstages: []\n")
        (repo / f"stage-cards/{CARD}.md").write_text(
            f"# Stage card {CARD}: meter\n\n## Metadata\n\n"
            "- **Worker:** GPT Fixture <gpt-fixture@local>\n"
            "- **Verifier:** Claude Fixture <claude-fixture@local>\n"
            "- **Preparation:** small change\n- **Dispatch:** serial\n")
        self.ok(["git", "init", "-qb", "dev", repo])
        self.ok(["git", "-C", repo, "add", "stage-cards"])
        self.ok(["git", "-C", repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@local",
                 "commit", "-qm", "base"])
        return repo

    def call(self, argv, **env):
        return subprocess.run([str(a) for a in argv], cwd=self.repo, env={**self.env, **env},
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)

    def ok(self, argv, **env):
        done = subprocess.run([str(a) for a in argv], cwd=self.path, env={**self.env, **env},
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        require(done.returncode == 0, f"{argv}: {done.stderr or done.stdout}")
        return done

    def meter(self, *args, cwd=None):
        done = subprocess.run([sys.executable, "-B", str(METER), *map(str, args)], cwd=cwd or self.repo, env=self.env,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        require(done.returncode == 0, f"meter {args}: {done.stderr}")
        return done

    def observe(self, repo=None, by="card-lint"):
        done = self.meter("observe", repo or self.repo, f"stage-cards/{CARD}.md", "--by", by)
        require(not done.stdout and not done.stderr, f"observe printed {done.stdout + done.stderr!r}")

    def markers(self):
        return sorted(self.cards.glob("*.json"))

    def backdate(self, seconds):
        path, = self.markers()
        marker = json.loads(path.read_text())
        marker["first_seen"] = ago(seconds)
        path.write_text(json.dumps(marker))
        return marker["first_seen"]

    def backdate_start(self, seconds):
        path, = (self.home / "prep-meter").glob("*.json")
        state = json.loads(path.read_text())
        state["since"] = ago(seconds)
        path.write_text(json.dumps(state))
        return state["since"]

    def history(self):
        path = self.home / "prep-meter/history.jsonl"
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def only(self, **expected):
        rows = self.history()
        require(len(rows) == 1, f"expected one history line, found {len(rows)}")
        require(set(rows[0]) == FIELDS, f"history fields {sorted(rows[0])}")
        for key, value in expected.items():
            require(rows[0][key] == value, f"{key} is {rows[0][key]!r}, expected {value!r}")
        return rows[0]


def observe_then_complete(f):
    f.observe()
    path, = f.markers()
    marker = json.loads(path.read_text())
    common = str((f.repo / ".git").resolve())
    require(path.stem == hashlib.sha256(f"{common}\0{CARD}".encode()).hexdigest(), "marker key differs")
    require({k: marker[k] for k in ("repo", "common_dir", "card", "by")} ==
            dict(repo=str(f.repo), common_dir=common, card=CARD, by="card-lint"), f"marker is {marker}")
    since = f.backdate(90)
    f.observe(by="card-test")
    require(json.loads(path.read_text())["first_seen"] == since, "a later sighting replaced the first")
    f.meter("complete", f.repo, CARD)
    row = f.only(repo=str(f.repo), card=CARD, since=since, opened_by="card-lint", closed_by="queued",
                 sources=[], route=None)
    elapsed = datetime.fromisoformat(row["until"]) - datetime.fromisoformat(since)
    require(row["seconds"] == int(elapsed.total_seconds()) and 90 <= row["seconds"] < 150, f"seconds {row['seconds']}")
    require(not f.markers(), "marker survived completion")
    modes = [stat.S_IMODE((f.home / "prep-meter" / name).stat().st_mode) for name in ("history.jsonl", "cards", ".")]
    require(modes == [0o600, 0o700, 0o700], f"modes {list(map(oct, modes))}")
    f.observe()
    f.meter("complete", f.repo, CARD)
    require(len(f.history()) == 2, "a second interval did not append")


def worktrees_share_a_marker(f):
    f.observe()
    tree = f.path / "tree"
    f.ok(["git", "-C", f.repo, "worktree", "add", "-qb", "side", tree])
    f.observe(tree)
    require(len(f.markers()) == 1, "a worktree made its own marker")
    f.meter("complete", tree, CARD)
    f.only(repo=str(tree))


def fallback_by_stem(f):
    since = (f.observe(), f.backdate(60))[1]
    other = f.clone("other")
    f.meter("complete", other, "11-unrelated")
    require(not f.history(), "an unrelated card used the marker")
    f.meter("complete", other, CARD)
    f.only(repo=str(other), since=since)
    require(not f.markers(), "fallback marker survived")
    f.observe()
    f.observe(other)
    f.meter("complete", f.clone("third"), CARD)
    require(len(f.history()) == 1 and len(f.markers()) == 2, "an ambiguous stem was matched")


def earlier_start_wins(f):
    source = f.path / "session.jsonl"
    f.meter("prep-start", CARD, "--source", "preparation", "claude", source)
    f.observe()
    started = f.backdate_start(300)
    f.backdate(100)
    f.meter("complete", f.repo, CARD)
    f.only(since=started, opened_by="prep-start", sources=[["preparation", "claude", str(source)]])
    f.meter("prep-start", CARD)
    f.observe(by="card-test")
    f.backdate_start(100)
    seen = f.backdate(300)
    f.meter("complete", f.repo, CARD)
    row = f.history()[1]
    require((row["since"], row["opened_by"]) == (seen, "card-test"), f"later start won: {row}")
    require(not f.markers() and not list((f.home / "prep-meter").glob("*.json")), "markers survived")


def prep_stop_keeps_the_interval(f):
    f.meter("prep-stop")
    require(not f.history(), "prep-stop with nothing open wrote a line")
    f.meter("prep-start", CARD)
    since = f.backdate_start(45)
    f.meter("prep-stop")
    f.only(since=since, card=CARD, opened_by="prep-start", closed_by="prep-stop", route=None)


def no_marker_no_line(f):
    f.meter("complete", f.repo, CARD)
    require(not (f.home / "prep-meter").exists(), "completion with no meter created files")
    f.meter("prep-start", "11-other")
    f.meter("complete", f.repo, CARD)
    require(not f.history(), "a line was written without a marker")
    require(list((f.home / "prep-meter").glob("*.json")), "another card's interval was closed")


def observe_never_fails(f):
    plain = f.path / "plain"
    plain.mkdir()
    f.observe(plain)
    f.observe(f.path / "absent")
    f.env["PATH"] = str(plain)
    f.observe()
    f.env["PATH"] = os.environ["PATH"]
    require(not f.markers(), "a card outside Git was recorded")
    for home in (f.path / "missing", f.card):
        f.env["AUTOMETTA_HOME"] = str(home)
        f.observe()
    require(not (f.path / "missing").exists(), "observe created a controller home")
    bare = f.path / "bare-home"
    bare.mkdir()
    f.env["AUTOMETTA_HOME"] = str(bare)
    f.observe()
    require(not list(bare.iterdir()), "observe wrote into a home init-host has not set up")


def old_markers_are_pruned(f):
    f.observe()
    old, = f.markers()
    stamp = time.time() - 15 * 86400
    os.utime(old, (stamp, stamp))
    f.observe(f.clone("other"))
    require(len(f.markers()) == 1 and not old.exists(), "a 15-day marker survived")


def lint_and_card_test_observe(f):
    lint = [ROOT / "scripts/card-lint.sh", f.card]
    plain = f.call(lint, AUTOMETTA_HOME=str(f.path / "missing"))
    seen = f.call(lint)
    require((plain.returncode, plain.stdout, plain.stderr) == (seen.returncode, seen.stdout, seen.stderr),
            "observing changed card-lint's result")
    path, = f.markers()
    require(json.loads(path.read_text())["by"] == "card-lint", "card-lint left no marker")
    path.unlink()
    f.call([ROOT / "scripts/card-test.sh", f.repo, f"stage-cards/{CARD}.md", "--timeout", "30"])
    path, = f.markers()
    marker = json.loads(path.read_text())
    require((marker["by"], marker["repo"]) == ("card-test", str(f.repo)), f"card-test marker is {marker}")


def add_stage_records(f):
    f.observe()
    since = f.backdate(120)
    before = datetime.now(timezone.utc).replace(microsecond=0)
    f.ok([ROOT / "scripts/add-stage.sh", f.repo, f.card])
    out = f.ok(["yq", "-o=json", ".stages[0].queued_at", f.repo / "state/state.yaml"]).stdout
    queued = json.loads(out)
    parsed = datetime.strptime(queued, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    require(before <= parsed <= datetime.now(timezone.utc), f"queued_at is {queued}")
    stage = json.loads((ROOT / "schemas/state.yaml.json").read_text())["properties"]["stages"]["items"]
    require("queued_at" in stage["properties"], "the state schema rejects queued_at")
    f.only(repo=str(f.repo), since=since, closed_by="queued", route="small change")


cases = {case.__name__: case for case in (
    observe_then_complete, worktrees_share_a_marker, fallback_by_stem, earlier_start_wins,
    prep_stop_keeps_the_interval, no_marker_no_line, observe_never_fails, old_markers_are_pruned,
    lint_and_card_test_observe, add_stage_records)}
unknown = set(sys.argv[2:]) - set(cases)
if unknown:
    sys.exit(f"unknown case: {', '.join(sorted(unknown))}")
for name in sys.argv[2:] or cases:
    with tempfile.TemporaryDirectory() as scratch:
        try:
            cases[name](Fixture(Path(scratch)))
        except (AssertionError, OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
            sys.exit(f"FAIL: prep-history: {name}: {error}")
    print("PASS", name)
PY
printf 'PASS: prep-history\n'
