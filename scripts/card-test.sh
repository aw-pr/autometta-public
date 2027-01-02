#!/usr/bin/env bash
set -eu
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# One queue for heavy test runs across every chat on the host (heavy-slot.sh).
case " $* " in
  *" --help "*|*" -h "*) ;;
  *)
    if [[ -z "${AUTOMETTA_HEAVY_SLOT_HELD:-}" && "${AUTOMETTA_HEAVY_SLOT:-on}" != off ]]; then
      exec "$script_dir/heavy-slot.sh" --kind single --label "card-test ${2:-}" -- "${BASH_SOURCE[0]}" "$@"
    fi
    ;;
esac
source "$script_dir/resolve-root.sh"
exec python3 -I - "$script_dir" "$(autometta_controller_home)" "$@" <<'PY'
import argparse
from contextlib import ExitStack, contextmanager
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

scripts = Path(sys.argv[1])
controller_home = Path(sys.argv[2])
parser = argparse.ArgumentParser(prog="autometta card-test", allow_abbrev=False)
parser.add_argument("repo", type=Path)
parser.add_argument("card", type=Path)
parser.add_argument("--timeout", default=600, type=int, metavar="SECS")
args = parser.parse_args(sys.argv[3:])
if args.timeout <= 0:
    parser.error("--timeout requires a positive integer")

# Git redirection and shell startup files can silently move a command back
# into the caller's checkout, even with cwd set to the disposable clone.
env = {k: v for k, v in os.environ.items()
       if not k.startswith(("GIT_", "BASH_FUNC_", "XDG_", "AUTOMETTA_", "PHAT_CONTROLLER_"))
       and k not in ("BASH_ENV", "ENV", "CDPATH", "OLDPWD", "PWD", "REPO_ROOT",
                     "CODEX_HOME", "ZDOTDIR", "PYTHONPATH", "VIRTUAL_ENV")}
env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, GIT_TERMINAL_PROMPT="0")
# Replayed smokes run card-test on fixtures; they must not queue behind this run.
env["AUTOMETTA_HEAVY_SLOT_HELD"] = os.environ.get("AUTOMETTA_HEAVY_SLOT_HELD") or "card-test"
codex = os.environ.get("AUTOMETTA_CODEX_BIN", "codex")
OUTPUT_TAIL_BYTES = 1000
TMUX_SOCKET_CAUSE = "no tmux socket in the Codex sandbox"


def git(directory, *argv, git_env=env):
    return subprocess.run(["git", *argv], cwd=directory, env=git_env,
                          stdin=subprocess.DEVNULL, capture_output=True)


repo = args.repo.resolve()
if not repo.is_dir():
    parser.error("REPO must be a Git working tree")
root = git(repo, "rev-parse", "--show-toplevel")
if root.returncode or Path(os.fsdecode(root.stdout.rstrip(b"\n"))).resolve() != repo:
    parser.error("REPO must be the root of a Git working tree")
repo_argument = Path(os.path.abspath(args.repo))
card = repo_argument / args.card
if not card.is_file() and args.card.is_file():
    card = args.card.absolute()
card = Path(os.path.abspath(card))
if card.is_relative_to(repo_argument):
    card = repo / card.relative_to(repo_argument)
elif not card.is_relative_to(repo):
    card = card.parent.resolve() / card.name
if not card.is_file() or not card.is_relative_to(repo) or not card.resolve().is_relative_to(repo):
    parser.error("CARD must be a file inside REPO")
relative = card.relative_to(repo).as_posix()
stage = card.name.removesuffix(".md")
if not re.fullmatch(r"[0-9]{2,}[a-z]*-[a-z0-9-]+", stage):
    parser.error("invalid stage id in card filename")
try:
    card_bytes = card.read_bytes()
except OSError as exc:
    parser.error(str(exc))
try:
    subprocess.run([sys.executable, "-B", scripts / "lib/prep-meter.py", "observe", repo, card, "--by", "card-test"],
                   stdin=subprocess.DEVNULL, capture_output=True)
except OSError:
    pass

base = git(repo, "rev-parse", "--verify", "HEAD").stdout.decode().strip()
results = []
outputs = {}
seen_type_errors = set()
# Kept beside the receipt, whose form frozen tests pin.
timings = []
started = last_row = time.monotonic()
# run-checks.sh stops starting Checks after this long in card mode.
CHECKS_BUDGET_SECONDS = 300
frozen_test_file = None
frozen_test_lacked_dependencies = False


def load_now():
    try:
        return round(os.getloadavg()[0], 2)
    except OSError:
        return None


load_at_start = load_now()


def record(status, check, reason):
    global last_row
    reason = " ".join(reason.splitlines()).strip()
    now = time.monotonic()
    results.append(dict(check=check, status=status, reason=reason))
    timings.append(dict(check=check, seconds=round(now - last_row, 1), load_1m=load_now()))
    last_row = now
    print(f"{status} {check} {reason}", flush=True)


class ReplayError(Exception):
    pass


class ImplicitDependenciesUnavailable(ReplayError):
    pass


class SandboxUnavailable(Exception):
    pass


@contextmanager
def replay_phase(phase, executable):
    try:
        yield
    except (ReplayError, OSError) as exc:
        # Keep the exception type and text intact for the existing WARN paths.
        if not hasattr(exc, "replay_phase"):
            exc.replay_phase = (phase, executable)
        raise


@contextmanager
def short_tmpdir(protected):
    error = "no short temporary directory outside the repository and controller homes"
    with replay_phase("clone", "card-test"):
        if any(Path("/tmp").resolve().is_relative_to(path) for path in protected):
            raise ReplayError(error)
        try:
            directory = tempfile.mkdtemp(prefix="ac-", dir="/tmp")
        except OSError as exc:
            raise ReplayError(error) from exc
    try:
        with replay_phase("clone", "card-test"):
            if any(Path(directory).resolve().is_relative_to(path) for path in protected):
                raise ReplayError(error)
        yield directory
    finally:
        with replay_phase("teardown", "card-test"):
            shutil.rmtree(directory)


@contextmanager
def checkout_tmpdir(tmp_root):
    with replay_phase("clone", "card-test"):
        temporary = tempfile.TemporaryDirectory(prefix="autometta-card-test-", dir=tmp_root)
    try:
        yield temporary.name
    finally:
        with replay_phase("teardown", "card-test"):
            temporary.cleanup()


def replay_remote_commands():
    config = git(repo, "config", "--local", "--null", "--list")
    if config.returncode:
        raise ReplayError(config.stderr.decode(errors="replace").strip() or "cannot read remote configuration")
    remotes = {}
    for entry in config.stdout.split(b"\0"):
        key, _, value = entry.partition(b"\n")
        remote, _, field = os.fsdecode(key).rpartition(".")
        if remote.startswith("remote."):
            urls = remotes.setdefault(remote, [])
            if field == "url":
                urls.append(os.fsdecode(value))
    for remote, urls in remotes.items():
        # One explicit push URL prevents Git falling back to any fetch URL.
        yield ["config", "--local", remote + ".pushurl", os.devnull]
        for url in urls:
            yield ["config", "--local", "--add", remote + ".url", url]


def setup_git(where, *argv, local_env):
    proc = git(where, *argv, git_env=local_env)
    if proc.returncode:
        raise ReplayError(proc.stderr.decode(errors="replace").strip() or "clone setup failed")
    return os.fsdecode(proc.stdout.rstrip(b"\n"))


def history_copy(tmp_root, local_env):
    global history, history_error
    if history_error is not None:
        raise ReplayError(history_error)
    if history is not None:
        return history
    directory = Path(run_files.enter_context(checkout_tmpdir(tmp_root)))
    try:
        fmt = setup_git(repo, "rev-parse", "--show-object-format", local_env=local_env)
        head = git(repo, "symbolic-ref", "-q", "HEAD")
        if head.returncode not in (0, 1):
            raise ReplayError(head.stderr.decode(errors="replace").strip() or "cannot read HEAD")
        setup_git(directory, "init", "--quiet", "--bare", "--template=", f"--object-format={fmt}",
                  local_env=local_env)
        # Request HEAD explicitly because a detached commit may have no other ref.
        setup_git(directory, "fetch", "--quiet", "--update-shallow", "--no-tags", "--", str(repo),
                  "HEAD", "refs/heads/*:refs/heads/*", "refs/tags/*:refs/tags/*", local_env=local_env)
        if head.returncode == 0:
            setup_git(directory, "symbolic-ref", "HEAD", os.fsdecode(head.stdout.rstrip(b"\n")), local_env=local_env)
        else:
            setup_git(directory, "update-ref", "--no-deref", "HEAD", base, local_env=local_env)
    except (ReplayError, OSError) as exc:
        # Keep the same failure for later rows without retrying a partial fetch.
        history_error = str(exc)
        raise
    history = directory
    return history


@contextmanager
def checkout():
    # A caller may keep TMPDIR inside the subscriber or its controller home.
    with replay_phase("clone", "card-test"):
        protected = [repo] + [Path(os.environ[k]).resolve() for k in ("AUTOMETTA_HOME", "PHAT_CONTROLLER_HOME")
                             if os.environ.get(k)]
        tmp_root = Path(tempfile.gettempdir()).resolve()
        if any(tmp_root.is_relative_to(path) for path in protected):
            tmp_root = Path("/tmp").resolve()
    with short_tmpdir(protected) as tmpdir, checkout_tmpdir(tmp_root) as tmp:
        with replay_phase("clone", "card-test"):
            work = Path(tmp).resolve()
            clone = work / "repo"
            home = work / "home"
            controller = home / "controller"
            controller.mkdir(parents=True)
            quota = home / "quota"
            quota.mkdir()
        local_env = dict(env, HOME=str(home), AUTOMETTA_HOME=str(controller),
                         AI_QUOTA_DIR=str(quota), AUTOMETTA_CODEX_LIVE_READ="0",
                         AUTOMETTA_CLAUDE_LIVE_READ="0",
                         PHAT_CONTROLLER_HOME=str(controller), PWD=str(clone),
                         TMPDIR=tmpdir, XDG_CONFIG_HOME=str(home / "config"),
                         GIT_CONFIG_GLOBAL=str(home / ".gitconfig"))
        with replay_phase("clone", "git"):
            remote_commands = list(replay_remote_commands())
            source = history_copy(tmp_root, local_env)
        for where, argv in (
            (work, ["clone", "--quiet", "--no-hardlinks", "--no-checkout", "--template=", "--", str(source), str(clone)]),
            (clone, ["checkout", "--quiet", "--detach", base]),
            (clone, ["remote", "remove", "origin"]),
            *((clone, command) for command in remote_commands),
        ):
            with replay_phase("clone", "git"):
                setup_git(where, *argv, local_env=local_env)
        yield clone, local_env


def prepare_dependencies(clone, local_env, deadline, *, allow_implicit):
    helper = scripts / "worktree-readiness.sh"
    rc, mode, _, _ = run(
        ["bash", "-c", 'source "$1" && worktree_dependency_mode "$2"',
         "card-test", str(helper), relative],
        clone, local_env, capture=True, deadline=deadline, phase="dependencies")
    if rc:
        raise ReplayError(mode or "could not read worktree dependency mode")
    destination = clone / "node_modules"
    if not mode:
        if destination.is_symlink() and not Path(os.path.realpath(destination)).is_relative_to(clone):
            raise ImplicitDependenciesUnavailable("node_modules in the replay checkout links outside it")
        if not os.path.isdir(repo / "node_modules") or os.path.exists(destination):
            return
        if not allow_implicit:
            global frozen_test_lacked_dependencies
            frozen_test_lacked_dependencies = True
            return

    try:
        rc, detail, _, _ = run(
            ["bash", "-c", '''
source "$1" || exit $?
source_dir=$(worktree_dependency_source "$2") || exit $?
provision_worktree_dependencies "$source_dir" "$3"
''', "card-test", str(helper), str(repo), str(clone)],
            clone, local_env, capture=True, deadline=deadline, phase="dependencies")
        if rc:
            raise ReplayError(detail or "could not provision worktree dependencies")
    except (ReplayError, OSError) as exc:
        if mode:
            raise
        raise ImplicitDependenciesUnavailable(f"could not copy implicit worktree dependencies: {exc}") from exc


def run(argv, clone, local_env, capture=False, start_marker=None, *, deadline=None, phase=None,
        absence_marker=None, inspect_failure=None):
    executable = argv[0]
    with replay_phase(phase or "launch", executable):
        log = tempfile.TemporaryFile()
    with replay_phase(phase or "teardown", executable), log:
        with replay_phase(phase or "wait", executable):
            timeout = args.timeout if deadline is None else deadline - time.monotonic()
            if timeout <= 0:
                raise ReplayError(f"timed out after {args.timeout} seconds")
        with replay_phase(phase or "launch", executable):
            proc = subprocess.Popen(argv, cwd=clone, env=local_env, stdin=subprocess.DEVNULL,
                                    stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            with replay_phase(phase or "wait", executable):
                try:
                    rc = proc.wait(timeout=timeout)
                except subprocess.TimeoutExpired:
                    raise ReplayError(f"timed out after {args.timeout} seconds")
        finally:
            # The foreground process may leave a sleeping descendant behind.
            with replay_phase(phase or "teardown", executable):
                teardown_deadline = None
                while True:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                        break
                    except ProcessLookupError:
                        break
                    except PermissionError:
                        # macOS can refuse a signal to a group of unreaped zombies.
                        if teardown_deadline is None:
                            teardown_deadline = time.monotonic() + 5
                        proc.poll()
                        time.sleep(0.05)
                        if time.monotonic() >= teardown_deadline:
                            raise
                proc.wait()
        with replay_phase(phase or "wait", executable):
            if start_marker:
                log.seek(0)
                if not any(line == start_marker for line in iter(lambda: log.readline(65536), b"")):
                    log.seek(0)
                    raise SandboxUnavailable(log.read(OUTPUT_TAIL_BYTES).decode(errors="replace").strip()
                                             or f"sandbox exited {rc} before command start")
            end = log.seek(0, os.SEEK_END)
            log.seek(0 if capture else max(0, end - OUTPUT_TAIL_BYTES))
            output = log.read()
            witness = None
            if start_marker and end <= OUTPUT_TAIL_BYTES and output.startswith(start_marker):
                witness = output.removeprefix(start_marker)
            markers = [marker for marker in (start_marker, absence_marker) if marker]
            tail = output
            if markers:
                # Leave enough room to remove entire marker lines before taking the byte tail.
                log.seek(max(0, end - OUTPUT_TAIL_BYTES - sum(map(len, markers))))
                tail = log.read()
                for marker in markers:
                    tail = tail.replace(marker, b"", 1)
            receipt_output = tail[-OUTPUT_TAIL_BYTES:].decode(errors="replace").strip()
            if (inspect_failure is not None and rc > 0 and rc not in (126, 127)
                    and not server_start_failure(receipt_output)):
                try:
                    log.seek(0)
                    inspect_failure(log)
                except OSError:
                    # The extra scan is advisory; the replay result is already captured.
                    pass
            return rc, output.decode(errors="replace").strip(), witness, receipt_output


def copy_lint_seating(controller):
    try:
        with (controller_home / "config.yaml").open("rb") as config:
            line = next((line for line in config if line.startswith(b"seating:")), None)
    except OSError:
        return
    if line is not None:
        (controller / "config.yaml").write_bytes(line)


def tool_result(check, argv, *, lint=False, quiet_success=False):
    try:
        with checkout() as (clone, local_env):
            if lint:
                copy_lint_seating(Path(local_env["AUTOMETTA_HOME"]))
            rc, output, _, _ = run(argv, clone, local_env, capture=True)
        if not rc and quiet_success:
            return None
        if lint:
            plan = json.loads(output)
            reasons = [f"{key}: {message}" for key, message in plan["findings"]]
            reasons.extend(f"NOTE {key}: {message}" for key, message in plan["notes"])
            reason = " | ".join(reasons)
        else:
            plan = None
            reason = output
        record("FAIL" if rc else "PASS", check, reason or "strict lint passed")
        return plan
    except (ReplayError, OSError, ValueError) as exc:
        record("FAIL", check, f"could not complete check: {exc}")
        return None


def check_command(command, gap_cause):
    argv = ["bash", "-c", command]
    if not gap_cause:
        return argv, None

    # A literal command and arguments let the probe identify the executable
    # without interpreting shell syntax or expansions.
    word = r"""(?:[A-Za-z0-9_./,:=@%+-]|'[^'\n]*'|"[^"$`\\\n]*")+"""
    match = re.fullmatch(rf"[ \t]*([A-Za-z0-9_./+-]+)(?:[ \t]+{word})*[ \t]*", command)
    if not match:
        return argv, None

    executable = match[1]
    marker = "card-test-absent-" + os.urandom(16).hex()
    probe = """
import os
import sys

name = sys.argv[1]
paths = [name] if "/" in name else [os.path.join(p, name) for p in os.get_exec_path()]
for path in paths:
    try:
        os.lstat(path)
    except FileNotFoundError:
        continue
    except OSError:
        sys.exit(1)
    else:
        sys.exit(1)
"""
    wrapper = r"""
if ! command -v -- "$1" >/dev/null && python3 -I -c "$2" "$1"; then
    printf '%s\n' "$3"
fi
exec bash -c "$4"
"""
    argv = ["bash", "-c", wrapper, "card-test", executable, probe, marker, command]
    return argv, (executable, marker)


def matches_tmux_refusal(witness):
    if witness is None:
        return False
    try:
        line = witness.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return re.fullmatch(r"error (?:creating|connecting to) /[^\x00\r\n]* \(Operation not permitted\)\n?", line) is not None


def matches_gap(cause, command, witness):
    if not cause or witness is None:
        return False
    if cause == TMUX_SOCKET_CAUSE and matches_tmux_refusal(witness):
        return True
    if command.strip() == 'test -z "$SEAT"':
        return witness == b"" and cause in (TMUX_SOCKET_CAUSE, "no PyPI access")

    ps_denial = "/bin/ps: Operation not permitted"
    ps_cause = (ps_denial in cause or ("/bin/ps" in cause and "denies" in cause)
                or ("ps -o pgid=" in cause and "was denied" in cause))
    ollama_cause = "ollama is not serving locally" in cause
    if ps_cause == ollama_cause:
        return False
    try:
        first, separator, followup = witness.decode("utf-8").removesuffix("\n").partition("\n")
    except UnicodeDecodeError:
        return False

    if ollama_cause:
        diagnostic = ("codex-local: ollama is not serving locally (ollama list failed); "
                      "start it with 'ollama serve' before dispatching, not from an autometta spawn script")
        return first == diagnostic and (not separator or followup == "FAIL: local worker did not start")

    positive_decimal = r"0*[1-9][0-9]*"
    shell_prefix = rf"(?:[^:\x00\r\n]*\.sh: line {positive_decimal}: )?"
    if not re.fullmatch(shell_prefix + re.escape(ps_denial), first):
        return False
    panel_failure = (r"FAIL: 170-the-panel-verifies-the-run-tree: 70-panel-(?:pass|fail|noquorum|tie): "
                     rf"the panel process {positive_decimal} does not lead its own process group")
    return not separator or re.fullmatch(panel_failure, followup) is not None


def server_start_failure(output):
    for line in re.sub(r"\x1b\[[0-9;]*m", "", output).splitlines():
        if re.fullmatch(
            r"Error: (?:Timed out waiting [0-9]+ms from config\.webServer\."
            r"|Process from config\.webServer was not able to start\. Exit code: [0-9]+"
            r"|Process from config\.webServer exited early\."
            r"|\S+ is already used, make sure that nothing is running on the port/url "
            r"or set reuseExistingServer:true in config\.webServer\.)", line
        ):
            return line
    return None


COLOUR_CODE = re.compile(r"\x1b\[[0-9;:]*m")
DIAGNOSTIC_PATH = r"(?:[A-Za-z]:)?[^\s:\x00][^:\x00]*"
SWIFT_ERROR = re.compile(rf"{DIAGNOSTIC_PATH}\.swift:[0-9]+:[0-9]+: error: (.*)")
SWIFT_TYPE_MISUSE = re.compile(
    r"missing (?:argument for parameter|arguments for parameters) .+ in call"
    r"|extra argument(?: .+)? in call"
    r"|extra arguments at positions .+ in call"
    r"|argument passed to call that takes no arguments"
    r"|(?:missing|extraneous) argument labels? .+ in call"
    r"|incorrect argument labels? in call \(have .+, expected .+\)"
    r"|argument .+ must precede argument .+"
    r"|cannot assign to property: .+ (?:is a 'let' constant|is a get-only property|setter is inaccessible)"
    r"|cannot assign through subscript: subscript is get-only"
)
TYPESCRIPT_TYPE_MISUSE = re.compile(
    rf"{DIAGNOSTIC_PATH}(?:\([0-9]+,[0-9]+\):|:[0-9]+:[0-9]+ -)"
    r" error TS(?:2554|2555|2540|2542|2739|2740|2741): .+"
)


def type_errors(log, clone):
    checkout_prefix = f"{clone}/"
    for raw_line in log:
        line = COLOUR_CODE.sub("", raw_line.decode(errors="replace").rstrip("\r\n"))
        swift = SWIFT_ERROR.fullmatch(line)
        if (swift and SWIFT_TYPE_MISUSE.fullmatch(swift[1])) or TYPESCRIPT_TYPE_MISUSE.fullmatch(line):
            yield line.replace(checkout_prefix, "")


def warn_type_errors(check, errors):
    named = []
    count = 0
    for error in errors:
        if error in seen_type_errors:
            continue
        seen_type_errors.add(error)
        count += 1
        if len(named) < 3:
            named.append(error[:300])
    if count:
        reason = "compiler errors about types that already exist: " + "; ".join(named)
        if count > len(named):
            reason += f"; and {count - len(named)} more"
        record("WARN", f"{check}-types", reason + ". Expected only if this card changes that signature")


def replay(check, colour, command=None, *, test_file=None, sandbox=None, gap_cause=None, host_pass=False,
           grants=(), record_result=record):
    criterion = colour is None
    errors = []

    def inspect_failure(log):
        errors.extend(dict.fromkeys(type_errors(log, clone)))

    def report(status, reason, *, dependency_failure=False):
        if sandbox == "danger-full-access":
            reason = f"{reason} (danger-full-access)"
        if criterion:
            reason = f"{command}: {reason}"
            if status == "FAIL":
                if not dependency_failure:
                    reason += "; add this command to Checks"
                if sandbox != "danger-full-access":
                    for field in grants:
                        reason += f"; replay sandbox does not grant {field}"
        record_result(status, check, reason)

    try:
        with checkout() as (clone, local_env):
            deadline = time.monotonic() + args.timeout
            with replay_phase("dependencies", "bash"):
                prepare_dependencies(clone, local_env, deadline, allow_implicit=test_file is None)
            absence = None
            if test_file is not None:
                with replay_phase("clone", "card-test"):
                    path = (clone / test_file).resolve()
                    invalid_path = Path(test_file).is_absolute() or not path.is_relative_to(clone) or not path.is_file()
                if invalid_path:
                    raise ReplayError(f"invalid frozen test path: {test_file}")
                if path.suffix == ".sh":
                    with replay_phase("syntax check", "bash"):
                        syntax, detail, _, _ = run(["bash", "-n", str(path)], clone, local_env,
                                                   deadline=deadline, phase="syntax check")
                        if syntax:
                            raise ReplayError(f"invalid frozen shell test: {detail}")
                    argv = ["bash", str(path)]
                elif path.suffix == ".py":
                    try:
                        with replay_phase("launch", "python3"):
                            source = path.read_bytes()
                        compile(source, str(path), "exec")
                    except (SyntaxError, ValueError) as exc:
                        raise ReplayError(f"invalid frozen Python test: {exc}") from exc
                    argv = ["python3", str(path)]
                elif os.access(path, os.X_OK):
                    argv = [str(path)]
                else:
                    report("WARN", f"{test_file} has no replay runner (only .sh, .py or an executable file are run); "
                           "its red proof rests on the card's red Checks")
                    return
            else:
                with replay_phase("syntax check", "bash"):
                    syntax, detail, _, _ = run(["bash", "-n", "-c", command], clone, local_env,
                                               deadline=deadline, phase="syntax check")
                    if syntax:
                        raise ReplayError(f"invalid shell command: {detail}")
                with replay_phase("launch", codex if sandbox else "bash"):
                    argv, absence = check_command(command, gap_cause)
            absence_marker = (absence[1] + "\n").encode() if absence else None
            if sandbox:
                # A launcher refusal and a failing assertion can have the same
                # exit code. Only the child inside the seat can attest it ran.
                with replay_phase("launch", codex):
                    marker = "card-test-started-" + os.urandom(16).hex()
                wrapper = 'echo "$1"; shift; exec "$@"'
                seat = [codex, "sandbox", "-P", f":{sandbox}", "-C", str(clone), "--",
                        "bash", "-c", wrapper, "card-test", marker, *argv]
                try:
                    rc, detail, witness, receipt_output = run(
                        seat, clone, local_env, start_marker=(marker + "\n").encode(),
                        deadline=deadline, absence_marker=absence_marker)
                except (FileNotFoundError, PermissionError) as exc:
                    raise SandboxUnavailable(str(exc))
            else:
                rc, detail, witness, receipt_output = run(
                    argv, clone, local_env, deadline=deadline, absence_marker=absence_marker,
                    inspect_failure=inspect_failure if colour == "red" else None)
            if rc >= 0 and receipt_output:
                outputs[check] = receipt_output
        runner = codex if sandbox else argv[0]
        if rc == 127 and absence:
            executable, marker = absence
            if marker in detail.splitlines():
                report("GAP", f"top-level executable {executable} absent "
                       f"(exit 127, declared seat gap: {gap_cause})")
                return
        if rc in (126, 127) or rc < 0:
            with replay_phase("wait", runner):
                raise ReplayError(f"could not complete command (exit {rc}): {detail}")
        matched = (rc == 0) == (colour in ("green", None))
        reason = f"exit {rc}" if criterion else f"expected {colour}, exit {rc}"
        if not matched and detail:
            reason += f": {detail}"
        if sandbox and not matched and rc == 1 and matches_tmux_refusal(witness):
            reason += " (sandbox red is the tmux socket refusal, not the assertion)"
        if matched and colour == "red" and (failure := server_start_failure(receipt_output)):
            report("GAP" if sandbox and host_pass else "WARN",
                   f"server start-up failure, not the expected red: {failure}")
        elif matched:
            report("PASS", reason)
            warn_type_errors(check, errors)
        elif sandbox and colour == "green" and host_pass and rc == 1 and matches_gap(gap_cause, command, witness):
            report("GAP", f"{reason} (declared seat gap: {gap_cause})")
        else:
            report("FAIL", reason)
    except ImplicitDependenciesUnavailable as exc:
        report("WARN", str(exc))
    except (ReplayError, OSError) as exc:
        reason = str(exc)
        phase = None
        if hasattr(exc, "replay_phase"):
            phase, executable = exc.replay_phase
            reason = f"{phase} phase, executable {executable}: {reason}"
        report("FAIL", reason, dependency_failure=phase == "dependencies")


def seat_families(plan):
    families = subprocess.run(
        ["bash", "-c", 'source "$1"; agent_family_for_identity "$2"; agent_family_for_identity "$3"',
         "card-test", str(scripts / "models.sh"), plan["worker"] or "", plan["verifier"] or ""],
        check=True, capture_output=True, text=True, env=env)
    return families.stdout.splitlines()


def verifier_replay_profile(plan, verifier_family, *, include_gui=False):
    if verifier_family != "codex":
        return "workspace"
    if include_gui and replay_profile("spawn-verifier.sh", "--print-gui-access") == "danger-full-access":
        return "danger-full-access"
    if plan["host_access"]:
        return replay_profile("spawn-verifier.sh", "--print-host-access")
    return "workspace"


def replay_profile(script, option):
    # Resolve the grant in the author's environment, before the replay strips
    # dispatch settings and replaces HOME with a disposable directory.
    probe_env = {k: v for k, v in os.environ.items()
                 if not k.startswith(("GIT_", "BASH_FUNC_"))
                 and k not in ("BASH_ENV", "ENV", "CDPATH")}
    result = subprocess.run([scripts / script, option, card, repo],
                            cwd=repo, env=probe_env, check=True, capture_output=True, text=True)
    return "danger-full-access" if result.stdout.strip() == "danger-full-access" else "workspace"


def check_inputs(rows):
    identifier = r"`[a-zA-Z_]\w*`"
    row = re.compile(r"- `([^`]+)` \((" + identifier + r"(?:,\s*" + identifier + r")*)\)")
    missing = False
    with checkout() as (clone, _):
        for line in rows:
            match = row.fullmatch(line)
            if not match:
                continue
            name, symbols = match.groups()
            path = (clone / name).resolve()
            if Path(name).is_absolute() or not path.is_relative_to(clone) or not path.is_file():
                record("WARN", "inputs", f"{name}: file unavailable")
                missing = True
                continue
            try:
                content = path.read_text(errors="replace")
            except OSError as exc:
                record("WARN", "inputs", f"{name}: {exc.strerror}")
                missing = True
                continue
            for symbol in re.findall(identifier, symbols):
                if not re.search(r"\b" + re.escape(symbol[1:-1]) + r"\b", content):
                    record("WARN", "inputs", f"{name}: missing {symbol}")
                    missing = True
    if not missing:
        record("PASS", "inputs", "declared input symbols checked")


def read_dependency_state():
    path = repo / "state" / "state.yaml"
    if not path.is_file():
        raise ReplayError("state/state.yaml is missing or unreadable")
    proc = subprocess.run(["yq", "-o=json", ".", str(path)], cwd=repo, env=env,
                          stdin=subprocess.DEVNULL, capture_output=True, timeout=args.timeout)
    if proc.returncode:
        raise ReplayError("state/state.yaml could not be read or parsed")
    state = json.loads(proc.stdout)
    if not isinstance(state, dict) or not isinstance(state.get("stages"), list):
        raise ReplayError("state/state.yaml has no stages list")
    return state["stages"]


def dependency_landed(stages, dependency):
    matches = [row for row in stages if isinstance(row, dict) and row.get("id") == dependency]
    if len(matches) != 1:
        raise ReplayError("no stage record" if not matches else "multiple stage records")
    row = matches[0]
    status = row.get("status")
    if status in ("pending", "in_progress", "failed", "stalled", "verifier_failed"):
        return False
    if status != "completed":
        raise ReplayError("missing or invalid stage status")

    integration = row.get("integration")
    if integration is None:
        integration = {}
    if not isinstance(integration, dict) or integration.get("state") not in (None, "awaiting", "merged"):
        raise ReplayError("invalid integration record")
    if integration.get("state") == "awaiting":
        return False

    # Match the dispatch inspector's precedence. The original verified
    # commit may remain off-base when the integrated tip was rebased.
    for tip in (integration.get("rebased_tip"), row.get("commit"), integration.get("head")):
        if tip is not None and tip != "":
            break
    else:
        raise ReplayError("missing landing commit")
    if not isinstance(tip, str) or not re.fullmatch(r"[0-9a-f]{7,64}", tip):
        raise ReplayError("invalid landing commit ID")
    evidence_env = dict(env, GIT_NO_REPLACE_OBJECTS="1", GIT_OPTIONAL_LOCKS="0")
    resolved = git(repo, "rev-parse", "--verify", "--quiet", f"{tip}^{{commit}}", git_env=evidence_env)
    full = resolved.stdout.decode().strip()
    if resolved.returncode or not full.startswith(tip):
        raise ReplayError(f"landing commit {tip} does not resolve")
    ancestry = git(repo, "merge-base", "--is-ancestor", full, base, git_env=evidence_env)
    if ancestry.returncode not in (0, 1):
        raise ReplayError(f"cannot check ancestry of {full} against {base}")
    return ancestry.returncode == 0


def replay_checks(checks):
    dependencies = {entry[2][1] for entry in checks if len(entry) == 3}
    landings = {}
    if dependencies:
        try:
            stages = read_dependency_state()
        except (ReplayError, OSError, ValueError, subprocess.TimeoutExpired) as exc:
            landings = dict.fromkeys(dependencies, str(exc))
        else:
            for dependency in dependencies:
                try:
                    landings[dependency] = dependency_landed(stages, dependency)
                except (ReplayError, OSError) as exc:
                    landings[dependency] = str(exc)

    for before, command, *qualifier in checks:
        if not qualifier:
            yield before, command, None
            continue
        after, dependency = qualifier[0]
        landed = landings[dependency]
        if isinstance(landed, str):
            yield None, command, f"dependency {dependency}: {landed}; command skipped"
        else:
            yield after if landed else before, command, None


def frozen_test_row(command):
    """The frozen test's own row, when a red Check is that same run again."""
    test = frozen_test_file
    if test is None or frozen_test_lacked_dependencies:
        return None
    runner = {".sh": "bash ", ".py": "python3 "}.get(Path(test).suffix)
    same = [runner + test] if runner else [test, "./" + test]
    if " ".join(command.split()) not in same:
        return None
    return next((row for row in results if row["check"] == "frozen-test" and row["status"] == "PASS"), None)


def run_checks(checks, *, sandbox=None, seat_gaps=(), host_passes=(), only=None, record_result=record):
    prefix = "sandbox-check-" if sandbox else "check-"
    gap_causes = {gap["check"]: gap["cause"] for gap in seat_gaps}
    for number, (colour, command, warning) in enumerate(checks, 1):
        if only is not None and number not in only:
            continue
        check = f"{prefix}{number}"
        if warning:
            record_result("WARN", check, warning)
        elif not sandbox and colour == "red" and (row := frozen_test_row(command)):
            if "frozen-test" in outputs:
                outputs[check] = outputs["frozen-test"]
            record_result("PASS", check, f"{row['reason']} (the frozen-test run above, not repeated)")
        else:
            replay(check, colour, command, sandbox=sandbox, gap_cause=gap_causes.get(number),
                   host_pass=f"check-{number}" in host_passes, record_result=record_result)


def run_checks_in_seat(checks, profile, seat_gaps):
    """Run each Check once where one run settles it.

    A green that passes in the Codex seat is not replayed on the host: across
    some 3,500 recorded pairs no green passed in the seat and failed on the
    host. A red runs on the host first, because a command can fail in the
    seat for the seat's own reasons. So does a green with a declared seat gap:
    the gap must never hide a failure on the host.
    """
    numbers = range(1, len(checks) + 1)
    hosted = {number for number in numbers if checks[number - 1][0] != "green" or checks[number - 1][2]}
    hosted |= {gap["check"] for gap in seat_gaps}
    run_checks(checks, seat_gaps=seat_gaps, only=hosted)
    try:
        for number in numbers:
            if number not in hosted:
                rows = []
                run_checks(checks, sandbox=profile, seat_gaps=seat_gaps, only={number},
                           record_result=lambda *row: rows.append(row))
                if [status for status, _, _ in rows] == ["PASS"]:
                    record(*rows[0])
                    continue
                outputs.pop(f"sandbox-check-{number}", None)
                run_checks(checks, seat_gaps=seat_gaps, only={number})
                hosted.add(number)
            host_passes = {row["check"] for row in results if row["status"] == "PASS"}
            run_checks(checks, sandbox=profile, seat_gaps=seat_gaps, host_passes=host_passes, only={number})
    except SandboxUnavailable:
        run_checks(checks, seat_gaps=seat_gaps, only=set(numbers) - hosted)
        checks_time("check-")
        raise


def checks_time(prefix):
    spent = sum(row["seconds"] for row in timings if row["check"].startswith(prefix))
    if spent > CHECKS_BUDGET_SECONDS:
        record("WARN", "checks-time", f"the Checks took {int(spent)} s here; run-checks stops starting Checks "
               f"after {CHECKS_BUDGET_SECONDS} s, so a verifier may not reach the last of them")


def run_criterion_commands(commands, grants, sandbox):
    if "Requires GUI" in grants:
        record("WARN", "criterion-commands", "Requires GUI: verifier seat is unsandboxed; not replayed: "
               + " | ".join(row["command"] for row in commands))
        return

    # Keep the criterion rows together so a launcher refusal leaves only the
    # existing sandbox WARN, even if earlier spans were nonliteral.
    rows = []

    def collect(status, check, reason):
        rows.append((status, check, reason))

    for row in commands:
        check, command = row["check"], row["command"]
        if not row["literal"]:
            collect("WARN", check, f"{command}: not replayed (nonliteral command)")
        else:
            replay(check, None, command, sandbox=sandbox, grants=grants, record_result=collect)
    for status, check, reason in rows:
        record(status, check, reason)


def check_card():
    blob = git(repo, "cat-file", "blob", f"{base}:{relative}") if base else None
    if not blob or blob.returncode or blob.stdout != card_bytes:
        record("FAIL", "card", "current card bytes are absent at HEAD")
        return
    record("PASS", "card", f"{relative} matches {base}")
    plan = tool_result("lint", [scripts / "card-lint.sh", "--strict", "--json", relative], lint=True)
    tool_result("contract-gate", [scripts / "check-contract-test-gate.sh", "--verify-card", relative, "--base", base])
    tool_result("contract-claims", [scripts / "check-contract-test-gate.sh", "--check-claims", relative],
                quiet_success=True)
    if plan is None:
        return
    global frozen_test_file
    checks = list(replay_checks(plan["checks"]))
    test_file = plan["test_file"]
    if test_file:
        replay("frozen-test", "red", test_file=test_file)
        frozen_test_file = test_file
    else:
        record("WARN", "frozen-test", "no frozen test named")
    commands = plan["criterion_commands"]
    worker_family = verifier_family = None
    if checks or commands:
        worker_family, verifier_family = seat_families(plan)
    seated = bool(checks) and "codex" in (worker_family, verifier_family)
    if not seated:
        run_checks(checks, seat_gaps=plan["seat_gaps"])
        checks_time("check-")
    if checks or commands:
        try:
            if seated:
                try:
                    if worker_family == "codex":
                        check_profile = replay_profile("spawn-worker.sh", "--print-gui-access")
                    else:
                        check_profile = verifier_replay_profile(plan, verifier_family, include_gui=True)
                except (subprocess.CalledProcessError, OSError):
                    run_checks(checks, seat_gaps=plan["seat_gaps"])
                    checks_time("check-")
                    raise
                run_checks_in_seat(checks, check_profile, plan["seat_gaps"])
                checks_time("sandbox-check-")
            if commands and verifier_family == "codex":
                verifier_profile = verifier_replay_profile(plan, verifier_family)
                run_criterion_commands(commands, plan["requires_fields"], verifier_profile)
        except SandboxUnavailable as exc:
            record("WARN", "sandbox", str(exc))
    check_inputs(plan["inputs"])


history = history_error = None
try:
    with ExitStack() as run_files:
        check_card()
except (OSError, ReplayError, subprocess.CalledProcessError) as exc:
    record("FAIL", "replay", str(exc))

receipt = dict(stage_id=stage, card=relative, card_sha256=hashlib.sha256(card_bytes).hexdigest(),
               base_commit=base, checked_at=datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
               results=results, outputs={row["check"]: outputs[row["check"]] for row in results
                                         if row["check"] in outputs})
directory = repo / "state" / "card-tests"
directory.mkdir(parents=True, exist_ok=True)
timing = dict(stage_id=stage, checked_at=receipt["checked_at"], total_seconds=round(time.monotonic() - started, 1),
              load_1m_at_start=load_at_start, rows=timings)
for folder, name, content in ((directory, f"{stage}.json", receipt), (directory / "timing", f"{stage}.json", timing)):
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=folder, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            json.dump(content, stream, indent=2)
            stream.write("\n")
            stream.close()
            os.replace(temporary, folder / name)
        finally:
            temporary.unlink(missing_ok=True)
sys.exit(int(any(result["status"] == "FAIL" for result in results)))
PY
