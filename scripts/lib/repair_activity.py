"""Episode-scoped ownership of an orchestration chat's repair work."""
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from reassessment import (check_deadline, checked_evidence, contents, episode, receipt_path,
                          require, sha, stage_state)


LEASE_SECONDS = 30 * 60
TICK_SESSION = "autometta-tick"
BLOCKED = ("failed", "stalled", "verifier_failed")
LABELS = {
    "investigating": "Investigating",
    "fixing": "Fixing failure",
    "unattended": "Repair unattended",
    "waiting": "Waiting for verifier",
    "verifying": "Verifying",
}


def claim_file(repo, stage):
    require(stage and Path(stage).name == stage and stage not in (".", ".."), "invalid stage ID")
    return repo / "state/repair-claims" / (stage + ".json")


def live_pid(pid):
    if isinstance(pid, str) and pid.isdecimal():
        pid = int(pid)
    if type(pid) is not int or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        pass  # The process exists under another user.
    return True


def check_fix_loop(repo, row):
    stage = row["id"]
    if (row.get("fix_loop") or {}).get("state") == "open":
        raise ValueError(f"{stage}: worktree held for open fix loop")
    for role in ("fixer", "referee"):
        if live_pid(row.get(role + "_pid")):
            raise ValueError(f"{stage}: worktree held for live {role}")
    for entry in (repo / "state/active-agents").glob("*.json"):
        try:
            agent = json.loads(entry.read_bytes())
        except FileNotFoundError:
            continue
        role = agent.get("role")
        if role not in ("fixer", "referee"):
            continue
        matches = agent.get("stage_id") == stage or Path(agent.get("card_path") or "").stem == stage
        if matches and live_pid(agent.get("pid")):
            raise ValueError(f"{stage}: worktree held for live {role}")


def current_claim(repo, row):
    if row.get("status") not in BLOCKED:
        return None
    stage = row["id"]
    try:
        claim = json.loads(claim_file(repo, stage).read_bytes())
    except FileNotFoundError:
        return None
    if claim["episode"] == receipt_path(repo, stage, row).name and claim["status"] == row["status"]:
        return claim
    return None


def current_view(repo, row, now=None):
    now = int(time.time()) if now is None else now
    if row.get("status") == "in_progress" and row.get("reassessment"):
        phase = "verifying" if row.get("verifier_pid") else "waiting"
        return {"phase": phase, "label": LABELS[phase]}
    try:
        claim = current_claim(repo, row)
        if claim is None:
            return None
        phase = claim["phase"] if now < claim["expires_at"] else "unattended"
        return dict(phase=phase, label=LABELS[phase], owner=claim["owner"],
                    started_at=int(claim["started_at"]), updated_at=int(claim["updated_at"]),
                    expires_at=claim["expires_at"])
    except (ValueError, TypeError, KeyError, OSError):
        return dict(phase="unknown", label="Repair ownership unreadable")


def activity_text(activity, now):
    text = activity["label"]
    if "owner" in activity:
        elapsed = max(0, int(now - activity["started_at"])) // 60
        updated = max(0, int(now - activity["updated_at"])) // 60
        text += f" · {activity['owner']} · {elapsed}m · updated {updated}m ago"
    return text


def session_key():
    session = (os.environ.get("AUTOMETTA_REPAIR_SESSION") or os.environ.get("CODEX_THREAD_ID")
               or os.environ.get("CLAUDE_CODE_SESSION_ID"))
    require(session, "set AUTOMETTA_REPAIR_SESSION to this chat's stable session ID")
    return hashlib.sha256(session.encode()).hexdigest()


def owner_check(claim, now):
    if claim:
        require(now < claim["expires_at"], "repair unattended; take over this episode first")
        require(claim["session"] == session_key(), f"repair claimed by {claim['owner']}")


def pending_file(repo):
    return repo / "state/pending-reassessment.json"


def pending_reassessment(repo, stage, mode, args):
    card, envelope, source = map(Path, args)
    path = pending_file(repo)
    _, row = stage_state(repo, stage)
    claim = current_claim(repo, row)
    now = time.time()
    if mode == "read-pending":
        request = contents(source)
        decision = request["decision"]
        deadline = check_deadline(decision, waiting=True).timestamp()
        require(request["stage"] == stage and request["deadline"] == deadline, "request stage or deadline changed")
        require(claim and now < claim["expires_at"] and claim["session"] == request["session"],
                "repair claim lost, expired or held by another session")
    else:
        require(claim, "a current repair claim is required")
        owner_check(claim, now)
        if path.exists():
            other = contents(path)["stage"]
            require(other == stage, f"reassessment already waiting for {other}")
        decision = contents(source)
        deadline = check_deadline(decision, waiting=True).timestamp()
        if mode == "check-wait":
            return

    digests = dict(card=sha(card.read_bytes()), envelope=sha(envelope.read_bytes()),
                   evidence=sha(checked_evidence(repo, stage, decision)))
    if mode == "read-pending":
        for name, digest in digests.items():
            require(request["digests"][name] == digest, f"{name} changed while waiting")
        print(json.dumps(decision))
        return

    claim["expires_at"] = max(claim["expires_at"], math.ceil(deadline))
    save_claim(claim_file(repo, stage), claim)
    save_claim(path, dict(stage=stage, session=claim["session"], deadline=deadline,
                          decision=decision, digests=digests))


def mutate(repo, stage, args, now):
    action, form, *labels = args
    require(action in ("claim", "takeover", "investigating", "fixing", "release"), "unknown repair action")
    require(len(labels) == (1 if action in ("claim", "takeover") else 0), "supply an owner label only for claim or takeover")
    _, row = stage_state(repo, stage)
    require(row["status"] in BLOCKED, "stage is no longer blocked")
    archive = receipt_path(repo, stage, row)
    require(json.loads(Path(form).read_bytes())["episode"] == episode(repo, stage, row, archive),
            "failure episode changed; inspect the current recovery plan")
    require(any(row.get(k) for k in ("blocked_at", "started_at", "verifier_started_at")),
            "failure episode has no timestamp")
    path = claim_file(repo, stage)
    claim = current_claim(repo, row)
    session = session_key()
    if action in ("claim", "takeover"):
        label = labels[0].strip()
        require(label.isprintable() and 0 < len(label) <= 80, "supply a printable owner label of up to 80 characters")
        if action == "takeover":
            require(claim and now >= claim["expires_at"], "takeover requires an expired claim")
        else:
            owner_check(claim, now)
        if not claim or action == "takeover":
            claim = dict(episode=archive.name, status=row["status"], session=session,
                         phase="investigating", started_at=now)
        claim["owner"] = label
    else:
        require(claim, "no current claim; claim this episode first")
        owner_check(claim, now)
        if action == "release":
            pending = pending_file(repo)
            if pending.exists() and contents(pending)["stage"] == stage:
                pending.unlink()
            path.unlink()
            print(f"Released repair claim · {claim['owner']}")
            return
        claim["phase"] = action
    claim.update(updated_at=now, expires_at=max(claim.get("expires_at", 0), now + LEASE_SECONDS))
    save_claim(path, claim)
    print(activity_text(current_view(repo, row, now), now))


def save_claim(path, claim):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as stream:
        json.dump(claim, stream)
    try:
        os.replace(stream.name, path)
    finally:
        Path(stream.name).unlink(missing_ok=True)


def tick_claim(repo, stage, mode, args):
    path = claim_file(repo, stage)
    session = hashlib.sha256(TICK_SESSION.encode()).hexdigest()
    if mode == "tick-release":
        if path.exists() and json.loads(path.read_bytes())["session"] == session:
            path.unlink()
        return

    now = int(time.time())
    _, row = stage_state(repo, stage)
    require(row["status"] == "verifier_failed" and (row.get("fix_loop") or {}).get("state") == "open",
            "no open fix loop awaiting a round")
    claim = current_claim(repo, row)
    tick_owned = claim is not None and claim["session"] == session
    if args == ["collect"]:
        require(tick_owned, "the tick does not own this fixer round")
        if now < claim["expires_at"]:
            return
    else:
        require(not claim or tick_owned or now >= claim["expires_at"],
                "another session owns this repair episode")
        if args == ["probe"]:
            return
        claim = dict(episode=receipt_path(repo, stage, row).name, status=row["status"],
                     session=session, owner=TICK_SESSION, phase="fixing", started_at=now)
    claim.update(updated_at=now, expires_at=now + LEASE_SECONDS)
    save_claim(path, claim)


def main():
    mode, repo_arg, *args = sys.argv[1:]
    repo = Path(repo_arg).resolve()
    now = int(time.time())
    if mode in ("views", "lines"):
        rows = json.load(sys.stdin)["stages"]
        views = {}
        for row in rows:
            activity = current_view(repo, row, now)
            if activity:
                activity["display"] = activity_text(activity, now)
                views[row["id"]] = activity
                if mode == "lines":
                    print(f"  {row['id']} · {row['status']} · {activity['display']}")
        if mode == "views":
            print(json.dumps(views))
        return
    stage, *args = args
    # Raw requeue can run outside a tick. Serialise it with a claim from
    # observation through tree removal, including when the first claim is new.
    fd = os.open(repo, os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        if mode in ("tick-claim", "tick-release"):
            tick_claim(repo, stage, mode, args)
            return
        if mode == "mutate":
            mutate(repo, stage, args, int(time.time()))
            return
        if mode in ("check-wait", "wait", "read-pending"):
            pending_reassessment(repo, stage, mode, args)
            return
        if mode in ("require-owner", "extend-fixer"):
            _, row = stage_state(repo, stage)
            claim = current_claim(repo, row)
            now = int(time.time())
            require(claim and claim["phase"] == "fixing", "a current fixing claim is required")
            owner_check(claim, now)
            if mode == "extend-fixer":
                seconds = int(args[0])
                require(seconds >= 0, "invalid worker wall-clock")
                claim.update(updated_at=now, expires_at=now + seconds + LEASE_SECONDS)
                save_claim(claim_file(repo, stage), claim)
            return
        housekeeping = mode in ("housekeeping", "check-housekeeping")
        if housekeeping or claim_file(repo, stage).exists():
            _, row = stage_state(repo, stage)
            if housekeeping:
                check_fix_loop(repo, row)
            claim = current_claim(repo, row)
            if housekeeping or mode == "check-unclaimed":
                require(not claim, "repair worktree retained until handoff or release")
            else:
                owner_check(claim, int(time.time()))
        if mode in ("requeue", "housekeeping"):
            # Keep the lock through the shell's destructive work, including
            # direct calls outside a tick. Process exit releases it.
            os.set_inheritable(fd, True)
            os.execvp("bash", ["bash", "-c", 'script=$1; shift; source "$script" "$@"',
                               "autometta-locked-requeue", *args])
        require(mode in ("check-owner", "check-unclaimed", "check-housekeeping"), "unknown repair activity operation")
    finally:
        os.close(fd)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        print(f"repair activity: {error}", file=sys.stderr)
        sys.exit(3)
