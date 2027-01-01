"""Serve the fleet's dashboard data, agents and escalations over loopback.

Read-only. The payload is built by aggregate-dashboard.sh when a request finds
it older than the interval, so an unwatched server does no work.
"""

import argparse
from datetime import datetime, timezone
import fcntl
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import signal
import socketserver
import subprocess
import sys
import threading
import time
from urllib.parse import unquote
import webbrowser

SCRIPTS = Path(__file__).resolve().parents[1]
PAGES = SCRIPTS.parent / "dashboard"
# Card text sits beside the payload, one file per repo, named as attach-card-text.py names it.
CARD_FILE = re.compile(r"[A-Za-z0-9_-][A-Za-z0-9._-]*\.json")
BUILD_TIMEOUT_SECONDS = 600
FLEET_HEAVY = {"throughput", "by_day", "by_model"}
SANDBOX = "/usr/bin/sandbox-exec"
# macOS refuses a build every write outside web/, whatever the aggregator and
# the programs it starts try. The one gap is the unlinked file Bash 3.2 makes
# for a here-document or here-string, which it keeps in /var/tmp.
SANDBOX_PROFILE = r"""(version 1)
(allow default)
(deny file-write*)
(allow file-write* (subpath (param "WEB")) (subpath "/dev"))
(allow file-write* (literal "/private/var/tmp") (regex #"^/private/var/tmp/sh-thd-[0-9]+$"))
"""
# What the aggregator reads from the controller home. It also retires an
# expired drain there, so a build is given copies and never the home itself.
CONTROLLER_INPUTS = ("config.yaml", "drain.json", "subscribers/*.yaml", "prep-meter/history.jsonl")
# The aggregator writes in two more places of its own choosing. macOS mktemp ignores
# TMPDIR unless it is given a template, and a one-repo walk saves transcript
# offsets in the repo's agent registry. Both are sent to web/ here.
CONFINED_BUILD = r"""
mktemp() {
  if [[ $# -eq 1 && "$1" == -d ]]; then set -- -d "$TMPDIR/tmp.XXXXXX"; fi
  command mktemp "$@"
}
python3() {
  local entry kept
  if [[ "${1:-}" == */transcript-tokens.py ]]; then
    for entry in "$2"/*.json; do
      kept="$WEB_DASH_REGISTRY/${entry##*/}"
      if [[ "$entry" -nt "$kept" ]]; then cp "$entry" "$kept" || return 1; fi
    done
    set -- "$1" "$WEB_DASH_REGISTRY" "$3" "$4"
  fi
  command python3 "$@"
}
export -f mktemp python3
exec bash "$@"
"""
REPO_HEAVY = {"stages", "unqueued_cards", "spend", "history", "heartbeat_baselines"}
CONTENT_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json",
    ".webmanifest": "application/manifest+json",
    ".png": "image/png",
    ".svg": "image/svg+xml",
}


class Unavailable(Exception):
    """The payload could not be built."""


def encode(value):
    return json.dumps(value).encode()


def end_group(process):
    """Stop a build and everything it started; it leads its own process group."""
    for number in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, number)
        except OSError:
            pass
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            pass


def sandbox_prefix(web):
    """The command that confines a build to web/, or nothing where there is none."""
    prefix = [SANDBOX, "-D", f"WEB={web}", "-p", SANDBOX_PROFILE]
    try:
        # It also refuses to start inside another sandbox.
        usable = subprocess.run([*prefix, "/usr/bin/true"], stdin=subprocess.DEVNULL, capture_output=True,
                                timeout=10).returncode == 0
    except (OSError, subprocess.SubprocessError):
        usable = False
    if not usable:
        print("autometta web: sandbox-exec is not usable here, so builds are kept to web/ by private copies alone",
              file=sys.stderr, flush=True)
    return prefix if usable else []


class Payload:
    """The aggregator's payload, rebuilt on request and shared by all askers."""

    def __init__(self, home, repo, interval):
        self.home = home
        self.directory = home / "web"
        self.arguments = []
        if repo:
            self.directory = self.directory / "repos" / repo.name
            self.arguments = ["--only", str(repo)]
        self.scratch = self.directory / ".scratch"
        self.private_home = self.scratch / "home"
        self.registry = self.directory / ".agents"
        self.sandbox = None
        self.environment = dict(os.environ, AUTOMETTA_HOME=str(self.private_home), PYTHONDONTWRITEBYTECODE="1",
                                GIT_OPTIONAL_LOCKS="0", TMPDIR=str(self.scratch),
                                WEB_DASH_REGISTRY=str(self.registry))
        self.interval = interval
        self.building = threading.Lock()
        self.starting = threading.Lock()
        self.stopping = False
        self.process = None
        self.checked = None
        self.error = None
        self.answers = {}
        self.generated_at = None

    def refresh(self):
        """Return (answers, generated_at, error), building first if they are old."""
        with self.building:
            if self.checked is None or time.monotonic() - self.checked > self.interval:
                try:
                    self.build()
                    self.error = None
                except (Unavailable, OSError, ValueError, KeyError, TypeError, AttributeError) as error:
                    print(f"autometta web: could not build the payload: {error}", file=sys.stderr, flush=True)
                    self.error = "the payload could not be built; the server's terminal has the reason"
                self.checked = time.monotonic()
            return self.answers, self.generated_at, self.error

    def build(self):
        self.directory.mkdir(parents=True, exist_ok=True)
        # The aggregator writes data.json twice, so a second server over the
        # same controller home must not read between the two.
        with open(self.directory / ".build.lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.clear_scratch()
            self.scratch.mkdir()
            self.copy_controller_inputs()
            self.registry.mkdir(exist_ok=True)
            try:
                self.aggregate()
            finally:
                self.clear_scratch()
            body = (self.directory / "data.json").read_bytes()
        fleet = json.loads(body)
        runs = {key: value for key, value in fleet.items() if key not in FLEET_HEAVY}
        runs["repos"] = [{key: value for key, value in repo.items() if key not in REPO_HEAVY}
                         for repo in fleet["repos"]]
        answers = {"fleet": body, "runs": encode(runs), "throughput": encode(fleet["throughput"])}
        self.answers, self.generated_at = answers, fleet["generated_at"]

    def card_file(self, path):
        """The bytes of the card file a request path names, or None."""
        name = path[len("/cards/"):]
        if not CARD_FILE.fullmatch(name):
            return None
        try:
            return (self.directory / "cards" / name).read_bytes()
        except OSError:
            return None

    def copy_controller_inputs(self):
        (self.private_home / "subscribers").mkdir(parents=True)
        for pattern in CONTROLLER_INPUTS:
            for source in self.home.glob(pattern):
                copy = self.private_home / source.relative_to(self.home)
                copy.parent.mkdir(exist_ok=True)
                try:
                    shutil.copyfile(source, copy)
                except FileNotFoundError:
                    # The tick can retire a drain between the listing and the copy.
                    pass

    def clear_scratch(self):
        shutil.rmtree(self.scratch, ignore_errors=True)

    def aggregate(self):
        if self.sandbox is None:
            self.sandbox = sandbox_prefix(self.directory.resolve())
        with self.starting:
            if self.stopping:
                raise Unavailable("the server is stopping")
            self.process = process = subprocess.Popen(
                [*self.sandbox, "bash", "-c", CONFINED_BUILD, "web-dash-build", str(SCRIPTS / "aggregate-dashboard.sh"),
                 *self.arguments, "--out-dir", str(self.directory)],
                env=self.environment, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE, start_new_session=True)
        try:
            _, problem = process.communicate(timeout=BUILD_TIMEOUT_SECONDS)
        except subprocess.TimeoutExpired:
            end_group(process)
            raise Unavailable(f"no result after {BUILD_TIMEOUT_SECONDS} seconds") from None
        if process.returncode != 0:
            detail = problem.decode(errors="replace").strip()
            raise Unavailable(f"aggregate-dashboard.sh exited {process.returncode}: {detail}")

    def stop(self):
        with self.starting:
            self.stopping = True
            process = self.process
        if process is not None and process.poll() is None:
            end_group(process)
            # The process exits before the request thread can clear this.
            self.clear_scratch()


def age_seconds(stamp):
    if stamp is None:
        return None
    made = datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    return round(max(0.0, time.time() - made.timestamp()), 1)


def flat_fields(lines):
    """Subscriber files and escalation front matter are flat `key: value` lines."""
    fields = {}
    for line in lines:
        key, separator, value = line.partition(":")
        if separator:
            fields.setdefault(key, re.sub(r"""^["']|["']$""", "", value.strip()))
    return fields


def read_lines(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return None


def enabled_repos(home):
    repos = []
    for path in sorted((home / "subscribers").glob("*.yaml")):
        if path.stem == "template":
            continue
        fields = flat_fields(read_lines(path) or [])
        if fields.get("enabled") == "true" and fields.get("repo_path"):
            repos.append(Path(fields["repo_path"]))
    return repos


def is_alive(pid):
    if type(pid) is not int or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except PermissionError:
        return True
    except (OSError, OverflowError):
        return False
    return True


def without_path(value):
    """A registry value fit to publish: text that holds no absolute path."""
    return value if isinstance(value, str) and not re.search(r"(^|[\s\"'=:(])[/~]", value) else None


def live_agents(home, only):
    rows = []
    for repo in [only] if only else enabled_repos(home):
        for path in sorted((repo / "state" / "active-agents").glob("*.json")):
            try:
                entry = json.loads(path.read_bytes())
            except (OSError, ValueError, RecursionError):
                continue
            if not isinstance(entry, dict) or not is_alive(entry.get("pid")):
                continue
            activity = entry.get("activity")
            activity = activity if isinstance(activity, dict) else {}
            card = entry.get("card_path")
            stage = re.sub(r"\.md$", "", os.path.basename(card)) if isinstance(card, str) else None
            rows.append({
                "repo": repo.name,
                **{key: without_path(entry.get(key)) for key in ("role", "family", "identity")},
                "stage": stage,
                "started_at": without_path(entry.get("started_at")),
                "last_at": without_path(activity.get("last_at")),
                "last_tool": without_path(activity.get("last_tool")),
            })
    return rows


def pending_escalations(home, only):
    rows = []
    for path in sorted((home / "escalations" / "pending").glob("*.md")):
        lines = read_lines(path)
        if lines is None:
            continue
        fields = {}
        if lines and lines[0] == "---" and "---" in lines[1:]:
            end = lines.index("---", 1)
            fields, lines = flat_fields(lines[1:end]), lines[end + 1:]
        repo = fields.get("repo", "")
        if only and (not repo or Path(repo).resolve() != only):
            continue
        rows.append({
            "id": path.stem,
            "repo": Path(repo).name,
            **{key: fields.get(key, "") for key in ("stage", "kind", "created")},
            "summary": next((line.strip() for line in lines if line.strip()), ""),
        })
    return rows


def page_file(path):
    """The file under dashboard/ that a decoded request path names, or None."""
    root = PAGES.resolve()
    try:
        # Resolved before the check, so neither `..` nor a symlink leads out.
        target = (root / (path.lstrip("/") or "live.html")).resolve()
        target.relative_to(root)
        return target if target.is_file() else None
    except (OSError, ValueError, RuntimeError):
        return None


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_port = False

    def __init__(self, port, home, repo, interval):
        self.home, self.repo = home, repo
        self.payload = Payload(home, repo, interval)
        super().__init__(("127.0.0.1", port), Handler)

    def server_bind(self):
        # HTTPServer's own version looks the host name up, which can go to DNS.
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]

    def handle_error(self, request, client_address):
        if not isinstance(sys.exc_info()[1], (ConnectionError, TimeoutError)):
            super().handle_error(request, client_address)


class Handler(BaseHTTPRequestHandler):
    timeout = 30

    def __getattr__(self, name):
        # The base class looks up do_<METHOD>; every method not defined is refused.
        if name.startswith("do_"):
            return self.refuse_method
        raise AttributeError(name)

    def log_message(self, *_arguments):
        pass

    def do_GET(self):
        port = self.server.server_port
        hosts = self.headers.get_all("Host") or []
        if len(hosts) != 1 or hosts[0].strip().lower() not in (f"127.0.0.1:{port}", f"localhost:{port}"):
            self.reply_json(403, {"error": "unknown host"})
            return
        path = unquote(self.path.partition("?")[0])
        if path in ("/api/fleet", "/data.json", "/api/runs", "/api/throughput", "/api/health"):
            self.reply_payload(path)
        elif path == "/api/agents":
            self.reply_json(200, {"agents": live_agents(self.server.home, self.server.repo)})
        elif path == "/api/escalations":
            self.reply_json(200, {"pending": pending_escalations(self.server.home, self.server.repo)})
        elif path.startswith("/cards/"):
            self.reply_cards(path)
        else:
            self.reply_page(path)

    do_HEAD = do_GET

    def refuse_method(self):
        # Closing with a small body unread can reset the connection before the
        # client has the answer.
        length = self.headers.get("Content-Length", "")
        if length.isdecimal():
            self.rfile.read(min(int(length), 65536))
        self.reply_json(405, {"error": "read-only"}, {"Allow": "GET, HEAD"})

    def reply_payload(self, path):
        answers, generated_at, error = self.server.payload.refresh()
        if path == "/api/health":
            health = {"ok": error is None, "generated_at": generated_at, "age_seconds": age_seconds(generated_at)}
            self.reply_json(200 if error is None else 503, health)
        elif error is not None:
            self.reply_json(503, {"error": error})
        else:
            name = "fleet" if path == "/data.json" else path.rpartition("/")[2]
            self.reply(200, "application/json", answers[name])

    def reply_cards(self, path):
        _, _, error = self.server.payload.refresh()
        body = None if error is not None else self.server.payload.card_file(path)
        if body is None:
            self.reply_json(404, {"error": "not found"})
        else:
            self.reply(200, "application/json", body)

    def reply_page(self, path):
        target = page_file(path) if path.startswith("/") else None
        try:
            body = target.read_bytes() if target else None
        except OSError:
            body = None
        if body is None:
            self.reply_json(404, {"error": "not found"})
        else:
            self.reply(200, CONTENT_TYPES.get(target.suffix, "application/octet-stream"), body)

    def reply_json(self, status, value, headers=None):
        self.reply(status, "application/json", encode(value), headers)

    def reply(self, status, content_type, body, headers=None):
        self.send_response(status)
        for name, value in {"Content-Type": content_type, "Content-Length": str(len(body)),
                            "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
                            "Cross-Origin-Resource-Policy": "same-origin", **(headers or {})}.items():
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)


def port_number(text):
    if not re.fullmatch(r"[0-9]{1,5}", text) or int(text) > 65535:
        raise argparse.ArgumentTypeError("must be a port number from 0 to 65535")
    return int(text)


def whole_seconds(text):
    if not re.fullmatch(r"[0-9]{1,9}", text) or int(text) < 1:
        raise argparse.ArgumentTypeError("must be a positive whole number of seconds")
    return int(text)


def parse_arguments(home):
    parser = argparse.ArgumentParser(
        prog="autometta web", allow_abbrev=False,
        description="Serve the fleet's dashboard, agents and escalations on 127.0.0.1, read-only. A prototype.")
    parser.add_argument("--port", type=port_number, default=8788, metavar="N",
                        help="port to listen on (default 8788; 0 picks a free port)")
    parser.add_argument("--interval", type=whole_seconds, default=5, metavar="SECS",
                        help="rebuild the data when a request finds it older than this (default 5)")
    parser.add_argument("--repo", metavar="PATH", help="show one subscribed repo instead of the fleet")
    parser.add_argument("--open", action="store_true", help="open the page in the default browser")
    options = parser.parse_args()
    if options.repo is not None:
        wanted = Path(options.repo).resolve()
        if wanted not in [repo.resolve() for repo in enabled_repos(home)]:
            parser.error(f"argument --repo: no enabled subscriber at {options.repo}")
        options.repo = wanted
    return options


def interrupted(_number, _frame):
    raise SystemExit(0)


def main():
    home = Path(os.environ["AUTOMETTA_HOME"]).absolute()
    options = parse_arguments(home)
    stop_signals = (signal.SIGTERM, signal.SIGINT)
    for number in stop_signals:
        signal.signal(number, interrupted)
    try:
        server = Server(options.port, home, options.repo, options.interval)
    except OSError as error:
        print(f"autometta web: cannot listen on 127.0.0.1 port {options.port}: {error.strerror}", file=sys.stderr)
        return 1
    try:
        url = f"http://127.0.0.1:{server.server_port}/"
        print(f"Serving {url}", flush=True)
        if options.open:
            threading.Thread(target=webbrowser.open, args=(url,), daemon=True).start()
        server.serve_forever()
    except SystemExit:
        pass
    finally:
        for number in stop_signals:
            signal.signal(number, signal.SIG_IGN)
        server.server_close()
        server.payload.stop()
    # Request threads may still be waiting on the build that was stopped.
    os._exit(0)


if __name__ == "__main__":
    sys.exit(main())
