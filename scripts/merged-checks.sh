#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# One queue for heavy test runs across every chat on the host (heavy-slot.sh).
case " $* " in
  *" --help "*|*" -h "*) ;;
  *)
    if [[ -z "${AUTOMETTA_HEAVY_SLOT_HELD:-}" && "${AUTOMETTA_HEAVY_SLOT:-on}" != off ]]; then
      exec "$script_dir/heavy-slot.sh" --kind sweep --label "merged-checks" -- "${BASH_SOURCE[0]}" "$@"
    fi
    ;;
esac
exec python3 -I - "$script_dir/run-checks.sh" "$@" <<'PY'
import argparse
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile


class Refusal(Exception):
    pass


class Interrupted(Exception):
    pass


interrupted = None
runner = sys.argv[1]


def interrupt(number, _frame):
    global interrupted
    if interrupted is None:
        interrupted = number


def check_running():
    if interrupted is not None:
        raise Interrupted


def positive_integer(value):
    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return int(value)


def run_child(argv, cwd, env, *, is_runner=False):
    check_running()
    process = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               text=True, errors="replace", start_new_session=True)
    while True:
        if interrupted is not None:
            # Both runners own separate process groups for their tests.
            # Let their interrupt handlers stop them before removing the checkout.
            try:
                os.killpg(process.pid, interrupted if is_runner else signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.communicate()
            raise Interrupted
        try:
            stdout, stderr = process.communicate(timeout=0.1)
            check_running()
            return subprocess.CompletedProcess(argv, process.returncode, stdout, stderr)
        except subprocess.TimeoutExpired:
            continue


def reason(result):
    return "\n".join(part.strip() for part in (result.stdout, result.stderr) if part.strip()) or str(result.returncode)


def git(directory, env, *args):
    result = run_child(["git", *args], directory, env)
    if result.returncode:
        raise RuntimeError(f"Git {args[0]} failed: {reason(result)}")
    return result.stdout


def git_environment():
    env = {name: value for name, value in os.environ.items() if not name.startswith("GIT_TRACE")}
    for name in git(None, env, "rev-parse", "--local-env-vars").splitlines():
        env.pop(name, None)
    env.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1",
               GIT_OPTIONAL_LOCKS="0", GIT_NO_REPLACE_OBJECTS="1", GIT_TERMINAL_PROMPT="0")
    return env


def source_snapshots(arguments, out, env):
    snapshots = []
    for argument in arguments:
        try:
            path = Path(argument).resolve(strict=True)
        except (OSError, RuntimeError):
            raise Refusal(f"not a checkout: {argument}") from None
        if not path.is_dir():
            raise Refusal(f"not a checkout: {argument}")
        top = run_child(["git", "rev-parse", "--show-toplevel"], path, env)
        if top.returncode or Path(top.stdout.removesuffix("\n")).resolve() != path:
            raise Refusal(f"must be the root of a checkout: {argument}")
        protected = [path]
        for option in ("--absolute-git-dir", "--git-common-dir"):
            protected.append(Path(git(path, env, "rev-parse", "--path-format=absolute", option).removesuffix("\n")).resolve())
        if any(out.is_relative_to(directory) for directory in protected):
            raise Refusal(f"output directory is inside the source checkout or its Git directory: {argument}")
        if any(Path("/tmp").resolve().is_relative_to(directory) for directory in protected):
            raise Refusal(f"no short temporary directory outside the source checkout: {argument}")
        revision = git(path, env, "rev-parse", "--verify", "HEAD^{commit}").strip()
        snapshots.append((path, revision))
    return snapshots


def isolated_environment(scratch, checkout, env):
    child_env = env.copy()
    for name in ("HOME", "AUTOMETTA_HOME", "PHAT_CONTROLLER_HOME", "AI_QUOTA_DIR",
                 "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "TMPDIR"):
        path = scratch / name.lower()
        path.mkdir()
        child_env[name] = str(path)
    child_env.pop("GIT_CONFIG_GLOBAL", None)
    child_env.pop("GIT_OPTIONAL_LOCKS", None)
    child_env.update(AUTOMETTA_CODEX_LIVE_READ="0", AUTOMETTA_CLAUDE_LIVE_READ="0",
                     AUTOMETTA_ROOT=str(checkout), PWD=str(checkout))
    return child_env


def merge_sources(scratch, checkout, snapshots, env):
    object_format = git(snapshots[0][0], env, "rev-parse", "--show-object-format").strip()
    git(scratch, env, "init", "--quiet", "--template=", f"--object-format={object_format}", str(checkout))
    for index, (path, revision) in enumerate(snapshots):
        # Local transport fetches the pinned commit into our own object store.
        # There are no shared objects, worktrees or remotes.
        git(checkout, env, "fetch", "--quiet", "--no-tags", "--no-recurse-submodules", "--", str(path), revision)
        if index == 0:
            git(checkout, env, "checkout", "--quiet", "--detach", revision)
        else:
            result = run_child(["git", "-c", "user.name=Autometta merged Checks",
                                "-c", "user.email=merged-checks@local", "merge", "--no-edit", revision],
                               checkout, env)
            if result.returncode:
                raise RuntimeError(f"merge of {path.name} failed: {reason(result)}")
    return git(checkout, env, "rev-parse", "HEAD").strip()


def landed_cards(checkout, live, merged, env):
    history = git(checkout, env, "log", "--reverse", "--topo-order", "-z",
                  "--format=%s%x00%(trailers:key=Autometta-Worker,valueonly)", f"{live}..{merged}")
    fields = history.split("\0")
    seen = set()
    cards = []
    for subject, worker in zip(fields[::2], fields[1::2]):
        match = re.match(r"^([0-9]{2,}[a-z]*-[a-z0-9-]+)(?=[:\s]|$)", subject)
        if match and worker.strip() and match[1] not in seen:
            seen.add(match[1])
            cards.append(f"stage-cards/{match[1]}.md")
    return cards


def collect_plan(checkout, cards, out, env):
    result = run_child(["bash", runner, "--out", str(out), "--collect", "--checkout", str(checkout), *cards],
                       checkout, env, is_runner=True)
    if result.returncode != 0:
        raise RuntimeError(f"run-checks could not collect the plan: {reason(result)}")
    return json.loads(out.read_text(encoding="utf-8"))


def measure(master, revision, plan, env, limit):
    with tempfile.TemporaryDirectory(prefix="amc-", dir="/tmp") as directory:
        scratch = Path(directory)
        checkout = scratch / "checkout"
        child_env = isolated_environment(scratch, checkout, env)
        git(scratch, child_env, "clone", "--quiet", "--no-local", "--no-checkout", "--template=", "--",
            str(master), str(checkout))
        git(checkout, child_env, "checkout", "--quiet", "--detach", revision)
        git(checkout, child_env, "remote", "remove", "origin")
        planned = scratch / "plan.json"
        planned.write_text(json.dumps(plan), encoding="utf-8")
        results = scratch / "results.jsonl"
        result = run_child(["bash", runner, "--out", str(results), "--timeout", str(limit),
                            "--plan", str(planned), "--checkout", str(checkout)],
                           checkout, child_env, is_runner=True)
        if result.returncode not in (0, 1):
            raise RuntimeError(f"run-checks failed (exit {result.returncode}): {reason(result)}")
        rows = [json.loads(line) for line in results.read_text(encoding="utf-8").splitlines()[1:]]
        expected = len({command for card in plan["cards"] for command in card["commands"]})
        if len(rows) != expected or int(any(row["exit"] != 0 for row in rows)) != result.returncode:
            raise RuntimeError("run-checks returned incomplete or inconsistent results")
        return rows


def smoke_baseline(master, merged, env, limit, jobs, durations):
    # Match batch-baseline's selection to distinguish an empty tree from a
    # refused sweep and to check that every selected smoke has a result.
    selected = run_child(["git", "grep", "-l", "-z", "-E", "^# AUTOMETTA-CONTRACT-BEGIN card=",
                          merged, "--", ":(glob)scripts/*-smoke.sh"], master, env)
    if selected.returncode == 1:
        return {}, {}, None
    if selected.returncode:
        raise RuntimeError(f"cannot select frozen smokes: {reason(selected)}")
    smokes = sorted(entry.split(":", 1)[1] for entry in selected.stdout.split("\0") if entry)
    baseline = Path(runner).with_name("batch-baseline.sh")
    result = run_child(["bash", str(baseline), str(master), "--timeout", str(limit), "--jobs", str(jobs),
                        "--seconds", str(durations)], master, env, is_runner=True)
    if result.returncode:
        raise RuntimeError(f"batch-baseline failed: {reason(result)}")
    rows = result.stdout.splitlines()
    if not rows or rows[0] != f"Base commit: {merged}":
        raise RuntimeError("batch-baseline did not report the merged commit")
    exits = {}
    for smoke, row in zip(smokes, rows[4:]):
        match = re.fullmatch(r"\| `" + re.escape(smoke) + r"` \| ([0-9]+) \|", row)
        if not match:
            raise RuntimeError(f"invalid batch-baseline result for {smoke}")
        exits[smoke] = int(match[1])
    if len(exits) != len(smokes):
        raise RuntimeError("batch-baseline returned incomplete results")
    seconds = {smoke: float(spent) for smoke, spent in
               (line.split("\t") for line in durations.read_text(encoding="utf-8").splitlines())}
    prefix = "Red smoke output: "
    for line in result.stderr.splitlines():
        if line.startswith(prefix):
            logs = Path(line[len(prefix):])
            if logs.parent == Path(env["TMPDIR"]) and logs.name.startswith("batch-baseline-logs-"):
                return exits, seconds, logs
    return exits, seconds, None


def keep_smoke_logs(exits, logs, out):
    kept = {}
    lost = []
    destination = out / "smoke-logs"
    for smoke, first in exits.items():
        if first == 0:
            continue
        check_running()
        if logs is None:
            lost.append(smoke)
            continue
        name = Path(smoke).with_suffix(".log").name
        try:
            destination.mkdir(exist_ok=True)
            # Publish only after the copy succeeds, including for empty logs.
            with tempfile.TemporaryDirectory(dir=destination) as directory:
                copy = Path(directory) / name
                shutil.copyfile(logs / name, copy)
                copy.replace(destination / name)
        except OSError:
            lost.append(smoke)
        else:
            kept[smoke] = f"smoke-logs/{name}"
    return kept, lost


def swept_checks(master, plan, exits):
    listing = master / "scripts/known-red-smokes.tsv"
    known_red = {line.split("\t")[0] for line in listing.read_text(encoding="utf-8").splitlines()} if listing.is_file() else set()
    # Only the plain command is the run the sweep made. An argument, a prefix
    # or a redirection makes it another Check.
    whole = {"bash " + shlex.quote(smoke): smoke for smoke in exits if smoke not in known_red}
    commands = dict.fromkeys(command for card in plan["cards"] for command in card["commands"])
    return {command: whole[command] for command in commands if command in whole}


def cards_listing(plan, command):
    return ", ".join(Path(card["path"]).stem for card in plan["cards"] if command in card["commands"])


def check_exits(master, merged, plan, exits, swept, env, limit):
    remaining = [dict(card, commands=commands) for card in plan["cards"]
                 if (commands := [command for command in card["commands"] if command not in swept])]
    rows = measure(master, merged, dict(cards=remaining), env, limit) if remaining else []
    results = {row["command"]: row["exit"] for row in rows}
    results.update((command, exits[smoke]) for command, smoke in swept.items())
    return {command: results[command] for card in plan["cards"] for command in card["commands"]}


def swept_report(plan, swept, exits, seconds, total):
    if not swept:
        return []
    saved = sum(seconds[smoke] for smoke in swept.values())
    lines = [f"{len(swept)} of {total} Checks taken from the contract smoke sweep and not run again, "
             f"which saved {saved:.0f} seconds.", "",
             table_row(["Check taken from the sweep", "Cards", "sweep", "seconds"]), table_row(["---"] * 4)]
    lines.extend(table_row([command, cards_listing(plan, command), exits[smoke], f"{seconds[smoke]:.1f}"])
                 for command, smoke in swept.items())
    return [*lines, ""]


def smoke_report(master, merged, live_source, merge_env, env, limit, exits, kept, lost):
    if not exits:
        return []
    live_path, live = live_source
    live_files = set(git(master, merge_env, "ls-tree", "-rz", "--name-only", live, "--", "scripts/").split("\0"))
    newly_red = []
    also_red = passed_again = 0
    new_logs, live_logs, passed_logs = [], [], []
    for smoke, first in exits.items():
        if first == 0:
            continue
        command = "bash " + shlex.quote(smoke)
        plan = dict(cards=[dict(path="stage-cards/00-contract-smoke.md", commands=[command])])
        again = measure(master, merged, plan, env, limit)[0]["exit"]
        if again == 0:
            passed_again += 1
            if smoke in kept:
                passed_logs.append(kept[smoke])
            continue
        original = "absent"
        if smoke in live_files:
            original = measure(master, live, plan, env, limit)[0]["exit"]
            if original != 0:
                also_red += 1
                if smoke in kept:
                    live_logs.append(kept[smoke])
                continue
        newly_red.append([command, first, again, original])
        if smoke in kept:
            new_logs.append(kept[smoke])

    lines = [f"{len(exits)} contract smokes, {len(newly_red)} newly red against {live_path.name}. "
             f"Left out: {also_red} also red on {live_path.name}, {passed_again} that passed when run again alone.", ""]
    if newly_red:
        lines.append(table_row(["Smoke", "merged", "merged again", live_path.name]))
        lines.append(table_row(["---"] * 4))
        lines.extend(table_row(row) for row in newly_red)
        lines.append("")
    if kept or lost:
        lines.extend(["Output from the first run of red smokes:", ""])
        for label, names in (("newly red", new_logs), (f"also red on {live_path.name}", live_logs),
                             ("passed when run again alone", passed_logs), ("not kept", lost)):
            if names:
                lines.append(f"- {label}: " + ", ".join(f"`{name}`" for name in names))
        lines.append("")
    return lines


def cell(value):
    return str(value).replace("|", "\\|").replace("\n", "<br>")


def table_row(values):
    return "| " + " | ".join(map(cell, values)) + " |"


def report_pass(snapshots, merged, plan, total, red_rows, swept_lines, smoke_lines):
    lines = ["# Merged Checks", ""]
    lines.extend(f"- {path.name}: `{revision}`" for path, revision in snapshots)
    lines.extend([f"- merged: `{merged}`", "", f"{total} Checks, {len(red_rows)} red.", ""])
    if plan["skipped"]:
        lines.append("Landed cards without readable Checks: " + ", ".join(Path(path).stem for path in plan["skipped"]) + ".")
        lines.append("")
    if red_rows:
        headings = ["Check", "Card", "merged", "merged again", *(path.name for path, _ in snapshots)]
        lines.append(table_row(headings))
        lines.append(table_row(["---"] * len(headings)))
        lines.extend(table_row(row) for row in red_rows)
        lines.append("")
    lines.extend(swept_lines)
    lines.extend(smoke_lines)
    lines.append("The operator decides what the reported reds mean for the cutover.")
    return "\n".join(lines) + "\n"


def merged_pass(snapshots, env, limit, jobs, out):
    with tempfile.TemporaryDirectory(prefix="amc-", dir="/tmp") as directory:
        scratch = Path(directory)
        master = scratch / "merged"
        merge_env = isolated_environment(scratch, master, env)
        merged = merge_sources(scratch, master, snapshots, merge_env)
        cards = landed_cards(master, snapshots[0][1], merged, merge_env)
        plan = collect_plan(master, cards, scratch / "landed.json", merge_env)
        exits, seconds, logs = smoke_baseline(master, merged, merge_env, limit, jobs, scratch / "seconds.tsv")
        kept, lost = keep_smoke_logs(exits, logs, out)
        swept = swept_checks(master, plan, exits)
        results = check_exits(master, merged, plan, exits, swept, env, limit)
        red_rows = []
        for command, first in results.items():
            if first == 0:
                continue
            check = dict(cards=[dict(path="stage-cards/00-red-check.md", commands=[command])])
            placed = [measure(master, revision, check, env, limit)[0]["exit"]
                     for revision in [merged, *(revision for _, revision in snapshots)]]
            red_rows.append([command, cards_listing(plan, command), first, *placed])
        swept_lines = swept_report(plan, swept, exits, seconds, len(results))
        smoke_lines = smoke_report(master, merged, snapshots[0], merge_env, env, limit, exits, kept, lost)
        check_running()
        return report_pass(snapshots, merged, plan, len(results), red_rows, swept_lines, smoke_lines)


def main():
    parser = argparse.ArgumentParser(prog="merged-checks.sh", allow_abbrev=False,
                                     usage="%(prog)s --out DIR [--timeout SECS] [--jobs N] LIVE CLONE...")
    parser.add_argument("--out", required=True, metavar="DIR")
    parser.add_argument("--timeout", type=positive_integer, default=900)
    parser.add_argument("--jobs", type=positive_integer, default=4, metavar="N")
    parser.add_argument("sources", nargs="+", metavar="CHECKOUT")
    args = parser.parse_args(sys.argv[2:])
    if len(args.sources) < 2:
        parser.error("LIVE and at least one CLONE are required")
    for number in (signal.SIGTERM, signal.SIGINT):
        signal.signal(number, interrupt)
    try:
        if os.path.lexists(Path(args.out)):
            raise Refusal(f"output directory already exists: {args.out}")
        out = Path(args.out).resolve()
        env = git_environment()
        snapshots = source_snapshots(args.sources, out, env)
        check_running()
        try:
            out.mkdir()
        except FileExistsError:
            raise Refusal(f"output directory already exists: {args.out}") from None
        report = merged_pass(snapshots, env, args.timeout, args.jobs, out)
        check_running()
        (out / "report.md").write_text(report, encoding="utf-8")
        check_running()
        print(report, end="")
        return 0
    except Interrupted:
        return 128 + interrupted
    except Refusal as error:
        print(f"merged-checks: {error}", file=sys.stderr)
        return 2
    except (OSError, ValueError, RuntimeError, KeyError, IndexError) as error:
        if interrupted is not None:
            return 128 + interrupted
        print(f"merged-checks: {error}", file=sys.stderr)
        return 1


sys.exit(main())
PY
