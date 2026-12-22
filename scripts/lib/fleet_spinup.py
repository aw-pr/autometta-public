"""Plan, and with --launch start, one detached orchestration chat per named subscriber.

Each chat is started by the operator's own tmux launcher, called from the repo
root as `<launcher> <name>-orch --no-attach -e <effort> <prompt>`. The
launcher owns the model, the tmux session and its name, and prints that name.
The prompt names a brief file, so nothing is typed into a pane.
"""

import argparse
from datetime import datetime, timezone
import difflib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from fleet_watch import escalations, flat_yaml, repo_row
from lifecycle_events import home
from wakeups import live as wake_live, load as wake_state, run_slots

SCRIPTS = Path(__file__).resolve().parents[1]
FAMILIES = ("claude", "codex")
# Model names an operator says, against the launcher that starts each.
LAUNCHERS = {"claude": {"opus": "tcl", "fable": "tclf", "sonnet": "tcls"},
             "codex": {"sol": "tcxs", "terra": "tcxt", "luna": "tcxl", "astra": "tcxa"}}
DEFAULT_FAMILY = "claude"
DEFAULT_MODEL = {"claude": "opus", "codex": "astra"}
DEFAULT_EFFORT = "high"

BRIEF = """# Orchestration brief: {name}

You own orchestration for {name} at `{repo}`. The fleet watcher is {watcher}.
This file is a brief from the fleet watcher's setup, not new run authority:
carry forward the GO, holds, queue and spend limits this repo already has, and
take new run authority only from the operator.

1. Verify your physical cwd is `{repo}` and find your own session id.
2. Read the current queue, run, active agents, recovery decisions and wake
   record. Scripts are in `{scripts}`.
3. Run `{scripts}/wakeups.sh status`. If `{repo}` already names your session,
   leave the registration alone. Otherwise register from this chat:

   `{enable}`

   If that refuses because the previous owner has an outstanding wake, stop and
   report it. That wake is the previous owner's or the operator's to reconcile.
4. Report your session id, subscription, lease, current stage, pending wake or
   last native receipt, and what you can do under the existing GO.
5. Use autometta-escalations while the operator is present, or yolo within
   agreed unattended authority. Preserve any hold or missing GO.
{subscription}{notes}"""


def subscribers():
    found = {}
    for path in sorted((home() / "subscribers").glob("*.yaml")):
        fields = flat_yaml(path)
        if path.name != "template.yaml" and fields.get("repo_path"):
            found[path.stem] = (fields["repo_path"], fields.get("enabled") == "true")
    return found


def launcher_for(family, model):
    """Resolve what the operator said to (family, launcher), or raise ValueError."""
    if family and family not in FAMILIES:
        raise ValueError(f"unknown family {family!r}; choose claude or codex")
    if not model:
        family = family or DEFAULT_FAMILY
        override = os.environ.get(f"AUTOMETTA_FLEET_{family.upper()}_LAUNCHER")
        return family, override or LAUNCHERS[family][DEFAULT_MODEL[family]]
    owners = [name for name in FAMILIES if model in LAUNCHERS[name]]
    if owners:
        if family and family != owners[0]:
            raise ValueError(f"{model} is a {owners[0]} model, not {family}")
        return owners[0], LAUNCHERS[owners[0]][model]
    if not family:
        raise ValueError(f"{model!r} is not a known model name; give its family as well")
    return family, model


def owner_state(owner, now):
    if not owner:
        return "none", False
    live = not owner.get("closed") and (owner.get("expires_at") or 0) > now
    label = f'{"live" if live else "lapsed"} {owner.get("family")} {str(owner.get("session"))[:8]}'
    return label, live


def tmux_has(session):
    try:
        return subprocess.run(["tmux", "has-session", "-t", f"={session}"],
                              capture_output=True, timeout=10).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def waiting_for_trust(session):
    try:
        done = subprocess.run(["tmux", "capture-pane", "-p", "-t", f"={session}:"],
                              capture_output=True, encoding="utf-8", errors="replace", timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return False
    if done.returncode != 0:
        return False
    pane = " ".join(done.stdout.lower().split())
    marks = (("one you trust?", "yes, i trust this folder"),
             ("trust this folder?", "codex can read, edit, and run files here"))
    return any(question in pane and answer in pane for question, answer in marks)


def run_chats_attend(name, repo, owners, now):
    signals = []
    repo_row(name, repo, owners, escalations(home()), now, signals)
    return not any(signal["signal"] == "no-live-owner" for signal in signals)


def plan(args):
    known = subscribers()
    owners = wake_state()["owners"]
    now = time.time()
    rows, errors, seen = [], [], {}
    for spec in args.repos:
        name, family, model, effort = (spec.split(":") + ["", "", ""])[:4]
        if name not in known:
            close = difflib.get_close_matches(name, known, n=3, cutoff=0.6)
            errors.append(f"{name}: not a subscriber" + (f'; did you mean {", ".join(close)}?' if close else ""))
            continue
        repo, enabled = known[name]
        physical = os.path.realpath(repo)
        if not os.path.isdir(physical):
            errors.append(f"{name}: registered path {repo} is not a directory")
            continue
        if physical in seen:
            errors.append(f"{name}: same repo as {seen[physical]}")
            continue
        seen[physical] = name
        try:
            # A repo's own model implies its family; its own family keeps the
            # fleet-wide model only when that model belongs to it.
            if model and not family:
                fleet_family = "" if any(model in LAUNCHERS[f] for f in FAMILIES) else args.family
                family, launcher = launcher_for(fleet_family, model)
            elif family and not model:
                fits = args.model and not any(args.model in LAUNCHERS[f] for f in FAMILIES if f != family)
                family, launcher = launcher_for(family, args.model if fits else "")
            else:
                family, launcher = launcher_for(family or args.family, model or args.model)
        except ValueError as exc:
            errors.append(f"{name}: {exc}")
            continue
        if not shutil.which(launcher):
            errors.append(f"{name}: launcher {launcher} is not on PATH")
            continue
        owner = owners.get(physical) or owners.get(repo)
        label, live = owner_state(owner, now)
        run_count = sum(wake_live(slot, now) for slot in run_slots(owners, physical).values())
        if run_count:
            label += f" +{run_count} run"
        # The operator's launchers name a session <name>-<launcher minus its leading t>.
        session = f"{name}-orch-{launcher[1:]}"
        if owner and owner.get("pending"):
            action, why = "park", "previous owner has an outstanding wake to reconcile"
        elif tmux_has(session):
            action, why = "exists", f"tmux session {session} is already there; inspect it"
        elif live and name not in args.replace:
            action, why = "keep", "live owner; pass --replace to start a successor"
        elif run_count and name not in args.replace and run_chats_attend(name, physical, owners, now):
            action, why = "keep", "live run chat; pass --replace to start a chat for the repo"
        else:
            action, why = "launch", ""
        rows.append(dict(name=name, repo=physical, enabled=enabled, owner=label, family=family,
                         launcher=launcher, effort=(effort or args.effort), session=session,
                         action=action, why=why))
    return rows, errors


def write_brief(row, args, stamp):
    enable = f'{SCRIPTS}/wakeups.sh enable {row["family"]} --session <your session id> --repo {row["repo"]}'
    if args.lease_until:
        enable += f" --lease-until {args.lease_until}"
    notes = ""
    if args.notes and (Path(args.notes) / f'{row["name"]}.md').is_file():
        notes = "\n## Carried forward\n\n" + (Path(args.notes) / f'{row["name"]}.md').read_text()
    subscription = "" if row["enabled"] else (
        "\nThis repo's subscription is disabled, so nothing dispatches here until the operator enables it.\n")
    folder = home() / "fleet" / "briefs"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f'{stamp}-{row["name"]}.md'
    path.write_text(BRIEF.format(name=row["name"], repo=row["repo"], watcher=args.watcher,
                                 scripts=SCRIPTS, enable=enable, subscription=subscription, notes=notes))
    return path


def launch(row, args, stamp):
    brief = write_brief(row, args, stamp)
    argv = [row["launcher"], f'{row["name"]}-orch', "--no-attach", "-e", row["effort"]]
    argv.append(f'Read {brief} and follow it. It is your orchestration brief for {row["name"]}.')
    try:
        done = subprocess.run(argv, cwd=row["repo"], capture_output=True, text=True, timeout=180)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return False, f"{type(exc).__name__}: {exc}"
    if done.returncode != 0:
        return False, (done.stderr.strip() or f"launcher exited {done.returncode}")
    printed = done.stdout.strip().splitlines()
    row["session"] = printed[-1] if printed else row["session"]
    row["brief"] = brief
    return True, ""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repos", nargs="+", metavar="NAME[:FAMILY[:MODEL[:EFFORT]]]",
                        help="a subscriber name, with optional per-repo overrides")
    parser.add_argument("--family", default="", help=f"claude or codex, for every repo without its own; default {DEFAULT_FAMILY}")
    parser.add_argument("--model", default="", help="opus fable sonnet sol terra luna astra, or a launcher on PATH")
    parser.add_argument("--effort", default=DEFAULT_EFFORT, help=f"reasoning effort; default {DEFAULT_EFFORT}")
    parser.add_argument("--watcher", default="", help="how the new chats should name the fleet watcher")
    parser.add_argument("--lease-until", default="", metavar="UTC", help="attendance deadline for the brief")
    parser.add_argument("--notes", default="", metavar="DIR", help="DIR/<name>.md is appended to that repo's brief")
    parser.add_argument("--replace", action="append", default=[], metavar="NAME",
                        help="start a successor although NAME has a live owner")
    parser.add_argument("--launch", action="store_true", help="start the chats; without it only the plan prints")
    args = parser.parse_args()

    rows, errors = plan(args)
    for row in rows:
        print("\t".join((row["name"], "enabled" if row["enabled"] else "disabled", row["owner"],
                         f'{row["family"]}/{row["launcher"]}', row["effort"],
                         row["session"], row["action"])) + (f'\t{row["why"]}' if row["why"] else ""))
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if errors:
        print("nothing was launched", file=sys.stderr)
        return 2
    if not args.launch:
        return 0
    if not args.watcher:
        print("error: --launch needs --watcher, the fleet watcher the briefs name", file=sys.stderr)
        return 2

    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    started, failed = [], False
    for row in rows:
        if row["action"] != "launch":
            continue
        ok, why = launch(row, args, stamp)
        if ok:
            started.append(row)
        else:
            failed = True
            print(f'failed\t{row["name"]}\t{why}', file=sys.stderr)
    if started:
        # An agent that cannot start exits some seconds after its launcher returned 0.
        time.sleep(float(os.environ.get("AUTOMETTA_FLEET_SETTLE_SECONDS", "8")))
    for row in started:
        if tmux_has(row["session"]):
            if waiting_for_trust(row["session"]):
                failed = True
                print(f'waiting for trust\t{row["name"]}\t{row["session"]}\t'
                      f'tmux attach -t {row["session"]}\tbrief {row["brief"]}')
            else:
                print(f'started\t{row["name"]}\t{row["session"]}\tbrief {row["brief"]}')
        else:
            failed = True
            print(f'died\t{row["name"]}\t{row["session"]} exited after launch', file=sys.stderr)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
