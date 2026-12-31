#!/usr/bin/env bash
# web-dash-server-contract-smoke.sh: `autometta web` serves the fleet's data
# over loopback, read-only. Offline, in a throwaway controller home.
set -euo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC PYTHONDONTWRITEBYTECODE=1

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for dependency in jq yq python3; do
  command -v "$dependency" >/dev/null 2>&1 || {
    printf 'ENV %s: required command not found (%s)\n' "${0##*/}" "$dependency" >&2
    exit 3
  }
done

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/520-web-dash-server.md
python3 -IB - "$root" "${1:-all}" <<'PY'
import http.client
import json
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time

root, only = Path(sys.argv[1]), sys.argv[2]
failures = []


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Fleet:
    """A controller home with two subscribers, and one server over it."""

    def __init__(self, tmp, *, interval="1"):
        self.tmp = Path(tmp).resolve()
        self.home = self.tmp / "controller"
        (self.home / "subscribers").mkdir(parents=True)
        (self.home / "escalations" / "pending").mkdir(parents=True)
        (self.home / "config.yaml").write_text("version: 1\n")
        (self.tmp / "home").mkdir()
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.tmp / "home"), AUTOMETTA_HOME=str(self.home),
                        PHAT_CONTROLLER_HOME=str(self.home), LC_ALL="C", TZ="UTC", PYTHONDONTWRITEBYTECODE="1",
                        AUTOMETTA_HEAVY_SLOT="off")
        for name in ("alpha", "beta"):
            repo = self.tmp / name
            (repo / "state" / "active-agents").mkdir(parents=True)
            (repo / "stage-cards").mkdir()
            (self.home / "subscribers" / f"{name}.yaml").write_text(
                f"enabled: true\nrepo_path: {repo}\nmanifest_path: \n")
            self.stages(name, [{"id": "01-first", "status": "completed", "started_at": "2026-12-30T10:00:00Z",
                                "completed_at": "2026-12-30T10:20:00Z"}])
            (repo / "state" / "cost-log.jsonl").write_text(json.dumps({
                "ts": "2026-12-30T10:10:00Z", "stage_id": "01-first", "role": "worker", "wall_clock_s": 600,
                "identity": "GPT-6.1 Sol <gpt-6-1-sol@local>", "total_cost_usd_est": 1.0, "cost_usd_est": 1.0,
                "result": "pass", "input_tokens": 1, "output_tokens": 1}) + "\n")
        self.interval, self.process, self.port = interval, None, None

    def stages(self, name, rows):
        (self.tmp / name / "state" / "state.yaml").write_text(
            json.dumps({"version": 1, "current_stage": None, "stages": rows}))

    def start(self, *extra, launcher=None):
        argv = [*(launcher or ["bash", str(root / "scripts/web-dash.sh")]),
                "--port", "0", "--interval", self.interval, *extra]
        self.process = subprocess.Popen(argv, env=self.env, cwd=self.tmp, stdin=subprocess.DEVNULL,
                                        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                                        start_new_session=True)
        deadline = time.time() + 60
        line = ""
        while time.time() < deadline and self.process.poll() is None:
            line = self.process.stdout.readline()
            if line.startswith("Serving http://127.0.0.1:"):
                self.port = int(line.rstrip().rstrip("/").rsplit(":", 1)[1])
                return self
        raise AssertionError(f"the server never printed 'Serving http://127.0.0.1:PORT/': {line!r} "
                             f"{self.process.stderr.read() if self.process.poll() is not None else ''}")

    def get(self, path, *, method="GET", headers=None, body=None):
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=60)
        try:
            connection.request(method, path, body=body, headers=headers or {})
            response = connection.getresponse()
            return response.status, {k.lower(): v for k, v in response.getheaders()}, response.read()
        finally:
            connection.close()

    def json(self, path):
        status, headers, body = self.get(path)
        require(status == 200, f"GET {path}: status {status}")
        require(headers.get("content-type", "").startswith("application/json"), f"GET {path}: not JSON: {headers}")
        require(headers.get("cache-control") == "no-store", f"GET {path}: Cache-Control is {headers.get('cache-control')}")
        return json.loads(body)

    def stop(self):
        if self.process is None or self.process.poll() is not None:
            return
        os.killpg(self.process.pid, signal.SIGKILL)
        self.process.wait()


def case_fleet(f):
    f.start()
    fleet = f.json("/api/fleet")
    require(sorted(repo["name"] for repo in fleet["repos"]) == ["alpha", "beta"], f"repos: {list(fleet)}")
    require(fleet["generated_at"].endswith("Z"), "the payload has no generated_at")
    require(f.json("/api/throughput") == fleet["throughput"], "/api/throughput is not the payload's throughput object")
    status, _, body = f.get("/data.json")
    require(status == 200 and json.loads(body)["generated_at"] == fleet["generated_at"],
            "/data.json is not the same payload, so the existing pages cannot read it")
    runs = f.json("/api/runs")
    heavy = {"stages", "unqueued_cards", "spend", "history", "heartbeat_baselines"}
    require(not {"throughput", "by_day", "by_model"} & set(runs), f"/api/runs carries the heavy fleet keys: {sorted(runs)}")
    require(runs["repos"] == [{key: value for key, value in repo.items() if key not in heavy} for repo in fleet["repos"]],
            "/api/runs is not each repo of the payload less its stages, unqueued cards, spend, history and baselines")
    require({key: value for key, value in fleet.items() if key not in ("repos", "throughput", "by_day", "by_model")}
            == {key: value for key, value in runs.items() if key != "repos"}, "/api/runs changed a fleet key it keeps")
    health = f.json("/api/health")
    require(health["ok"] is True and health["generated_at"] == fleet["generated_at"]
            and isinstance(health["age_seconds"], (int, float)) and 0 <= health["age_seconds"] < 60,
            f"health: {health}")


def case_fresh(f):
    f.start()
    first = f.json("/api/fleet")
    require(f.json("/api/fleet")["generated_at"] == first["generated_at"],
            "two requests inside the interval rebuilt the payload")
    f.stages("alpha", [{"id": "01-first", "status": "completed"}, {"id": "02-new", "status": "pending"}])
    deadline = time.time() + 30
    while time.time() < deadline:
        ids = [stage["id"] for repo in f.json("/api/fleet")["repos"] if repo["name"] == "alpha" for stage in repo["stages"]]
        if "02-new" in ids:
            return
        time.sleep(0.5)
    raise AssertionError(f"a stage queued after the start never appeared: {ids}")


def case_agents(f):
    live = dict(pid=os.getpid(), role="verifier", family="claude", identity="Claude Opus 5.6 <claude-opus-5-6@local>",
                card_path=str(f.tmp / "alpha/stage-cards/02-new.md"), started_at="2026-12-31T10:00:00Z",
                log_path=str(f.tmp / "alpha/state/logs/02-new-verifier.log"),
                activity=dict(last_at="2026-12-31T10:05:00Z", last_tool="exec", last_detail="SECRET-DETAIL"))
    gone = dict(live, pid=2 ** 22 + 12345, role="worker")
    for name, row in (("live", live), ("gone", gone)):
        (f.tmp / "alpha/state/active-agents" / f"{name}.json").write_text(json.dumps(row))
    (f.tmp / "beta/state/active-agents/broken.json").write_text("{not json")
    f.start()
    agents = f.json("/api/agents")["agents"]
    require(len(agents) == 1, f"expected the one live agent, got {agents}")
    agent = agents[0]
    require((agent["repo"], agent["role"], agent["family"], agent["stage"], agent["started_at"], agent["last_at"])
            == ("alpha", "verifier", "claude", "02-new", "2026-12-31T10:00:00Z", "2026-12-31T10:05:00Z"), f"agent: {agent}")
    require("SECRET-DETAIL" not in json.dumps(agents) and str(f.tmp) not in json.dumps(agents),
            "an agent row carries tool detail or an absolute path")


def case_escalations(f):
    pending = f.home / "escalations" / "pending"
    (pending / "20261231T100000Z-alpha-01-first-stalled.md").write_text(
        f'---\nrepo: "{f.tmp / "alpha"}"\nstage: "01-first"\nkind: "stalled"\ncreated: "2026-12-31T10:00:00Z"\n---\n\n'
        "The worker went quiet\n\nmore detail\n")
    (pending / "notes.txt").write_text("not an escalation")
    f.start()
    rows = f.json("/api/escalations")["pending"]
    require(rows == [dict(id="20261231T100000Z-alpha-01-first-stalled", repo="alpha", stage="01-first", kind="stalled",
                          created="2026-12-31T10:00:00Z", summary="The worker went quiet")], f"escalations: {rows}")


def case_pages(f):
    f.start()
    for path, marker in (("/", "<html"), ("/index.html", "<html"), ("/throughput.html", "Throughput"),
                         ("/dashboard.js", "function"), ("/dashboard.css", "{")):
        status, headers, body = f.get(path)
        require(status == 200 and marker in body.decode(), f"GET {path}: status {status}")
    status, headers, _ = f.get("/dashboard.js")
    require("javascript" in headers.get("content-type", ""), f"dashboard.js is served as {headers.get('content-type')}")
    status, _, body = f.get("/api/health", method="HEAD")
    require(status == 200 and body == b"", f"HEAD /api/health: {status} with {len(body)} bytes")


def case_read_only(f):
    f.start()
    for method in ("POST", "PUT", "DELETE", "PATCH"):
        for path in ("/api/fleet", "/data.json", "/", "/api/escalations"):
            status, headers, _ = f.get(path, method=method, body=b"{}")
            require(status == 405, f"{method} {path}: status {status}, expected 405")
            require({part.strip() for part in headers.get("allow", "").split(",")} == {"GET", "HEAD"},
                    f"{method} {path}: Allow is {headers.get('allow')!r}")
    before = sorted(str(path) for path in f.tmp.rglob("*") if "controller/web" not in str(path))
    f.json("/api/fleet"), f.json("/api/agents"), f.json("/api/escalations")
    after = sorted(str(path) for path in f.tmp.rglob("*") if "controller/web" not in str(path))
    require(before == after, f"serving wrote outside controller/web: {sorted(set(after) ^ set(before))}")


def case_confined(f):
    secret = f.tmp / "secret.txt"
    secret.write_text("TOP-SECRET")
    f.start()
    for path in ("/../secret.txt", "/..%2f..%2f..%2fsecret.txt", "/%2e%2e/%2e%2e/secret.txt", "//etc/passwd",
                 "/../../../../../../etc/passwd", "/no-such-page", "/api/no-such"):
        status, _, body = f.get(path)
        require(status == 404 and b"TOP-SECRET" not in body and b"root:" not in body, f"GET {path}: status {status}")
    for path in ("/api/fleet", "/", "/data.json"):
        status, headers, _ = f.get(path, headers={"Origin": "https://example.com"})
        require("access-control-allow-origin" not in headers, f"GET {path} answers another site's page: {headers}")
        status, _, body = f.get(path, headers={"Host": "example.com"})
        require(status == 403 and b"generated_at" not in body, f"GET {path} with another Host: status {status}")
    for host in (f"localhost:{f.port}", f"127.0.0.1:{f.port}"):
        require(f.get("/api/health", headers={"Host": host})[0] == 200, f"Host {host} was refused")
    listening = subprocess.run(["lsof", "-nP", f"-iTCP:{f.port}", "-sTCP:LISTEN"], capture_output=True, text=True)
    if listening.returncode == 0:
        rows = [line.split()[8] for line in listening.stdout.splitlines()[1:]]
        require(rows and all(row == f"127.0.0.1:{f.port}" for row in rows), f"the server listens on {rows}")


def case_stops(f):
    f.start()
    f.json("/api/fleet")
    group = f.process.pid
    os.killpg(group, signal.SIGTERM)
    try:
        code = f.process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        raise AssertionError("SIGTERM did not stop the server within 10 seconds")
    require(code in (0, 143, -15), f"the server exited {code} on SIGTERM")
    time.sleep(0.5)
    left = subprocess.run(["pgrep", "-g", str(group)], capture_output=True, text=True).stdout.split()
    require(not left, f"processes survived the server: {left}")
    with socket.socket() as probe:
        require(probe.connect_ex(("127.0.0.1", f.port)) != 0, "the port is still open after the server stopped")


def case_port_in_use(f):
    f.start()
    second = subprocess.run(["bash", str(root / "scripts/web-dash.sh"), "--port", str(f.port)], env=f.env, cwd=f.tmp,
                            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
    require(second.returncode == 1 and str(f.port) in second.stderr and "Traceback" not in second.stderr,
            f"a taken port: exit {second.returncode}: {second.stderr[-300:]}")
    require(f.json("/api/health")["ok"] is True, "the first server stopped answering")


def case_verb(f):
    launcher = ["bash", str(root / "bin/autometta"), "web"]
    f.env["AUTOMETTA_ROOT"] = str(root)
    f.start(launcher=launcher)
    require(f.json("/api/health")["ok"] is True, "autometta web did not serve")
    f.stop()
    usage = subprocess.run(["bash", str(root / "bin/autometta"), "--help"], env=f.env, capture_output=True, text=True)
    require("autometta web" in usage.stdout + usage.stderr, "usage does not list autometta web")
    helped = subprocess.run([*launcher, "--help"], env=f.env, capture_output=True, text=True, timeout=30)
    require(helped.returncode == 0 and all(word in helped.stdout for word in ("--port", "--interval", "--open")),
            f"autometta web --help: exit {helped.returncode}")
    for bad in (["--port", "70000"], ["--port", "x"], ["--interval", "0"], ["--bogus"]):
        refused = subprocess.run([*launcher, *bad], env=f.env, capture_output=True, text=True, timeout=30)
        require(refused.returncode == 2 and "Traceback" not in refused.stderr, f"{bad}: exit {refused.returncode}")


def case_docs(_f):
    manual = (root / "MANUAL.md").read_text()
    guide = (root / "docs/dashboard.md").read_text()
    require("autometta web" in manual, "MANUAL.md has no row for autometta web")
    for term in ("autometta web", "/api/fleet", "/api/runs", "/api/agents", "/api/escalations", "127.0.0.1", "read-only"):
        require(term in guide, f"docs/dashboard.md does not mention {term}")


cases = {name[5:]: function for name, function in list(globals().items()) if name.startswith("case_")}
if only != "all":
    require(only in cases, f"unknown case {only}")
for name, function in cases.items():
    if only not in ("all", name):
        continue
    with tempfile.TemporaryDirectory() as tmp:
        fleet = Fleet(tmp)
        try:
            function(fleet)
            print(f"PASS {name}")
        except (AssertionError, OSError, KeyError, ValueError, TypeError, IndexError, subprocess.SubprocessError,
                http.client.HTTPException) as error:
            failures.append(name)
            print(f"FAIL: 520-web-dash-server: {name}: {type(error).__name__}: {error}", file=sys.stderr)
        finally:
            fleet.stop()
sys.exit(1 if failures else 0)
PY
# AUTOMETTA-CONTRACT-END
