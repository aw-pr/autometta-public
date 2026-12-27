#!/usr/bin/env bash
# Frozen contract for stage card 421. The advisor that Claude Code consults
# inside a session is recorded in the cost log and in preparation receipts,
# and is charged to no token figure.
#
# Usage: advisor-usage-is-recorded-contract-smoke.sh [CASE...]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_CODEX_TRANSCRIPT_ROOTS="$scratch/codex"
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$scratch/codex"
unset AUTOMETTA_{CLAUDE,CODEX}_MODE{,_WORKER,_VERIFIER}
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/421-advisor-usage-is-recorded.md
python3 -IB - "$root" "$scratch" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys

root, scratch, chosen = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
OPUS, FABLE = "claude-opus-5-6", "claude-fable-5-2"
IDENTITY = "Claude Opus 5.6 <claude-opus-5-6@local>"
SINCE = 1798012800  # 2026-12-23T08:00:00Z
STAGE = "01-card"
ADVISOR = ("advisor_model", "advisor_tier", "advisor_input_tokens", "advisor_cached_input_tokens",
           "advisor_output_tokens", "advisor_cost_usd_est", "total_cost_usd_est")
count = 0


class Wrong(Exception):
    pass


def check(ok, reason):
    if not ok:
        raise Wrong(reason)


def same(got, want, what):
    check(got == want, f"{what} is {got!r}, expected {want!r}")


# The shapes below are those of Claude Code 2.1.357 transcripts: a request is
# written once per content block with the same usage each time, the advisor is
# an entry of usage.iterations, and the top-level counts leave it out.

def part(kind, fresh, out, read=0, five=0, hour=0, **extra):
    return dict(input_tokens=fresh, output_tokens=out, cache_read_input_tokens=read,
                cache_creation_input_tokens=five + hour, type=kind,
                cache_creation=dict(ephemeral_5m_input_tokens=five, ephemeral_1h_input_tokens=hour), **extra)


def advice(fresh, out, model=FABLE, **extra):
    return part("advisor_message", fresh, out, model=model, **extra)


def request(key, at, *advisors, blocks=1, model=OPUS):
    own = [part("message", 2, 46, read=155725, hour=4154)] + (
        [part("message", 2, 473, read=159879, five=815)] if advisors else [])
    usage = {k: sum(p[k] for p in own) for k in ("input_tokens", "output_tokens", "cache_read_input_tokens",
                                                 "cache_creation_input_tokens")}
    usage["cache_creation"] = {k: sum(p["cache_creation"][k] for p in own)
                               for k in ("ephemeral_5m_input_tokens", "ephemeral_1h_input_tokens")}
    usage["iterations"] = own[:1] + list(advisors) + own[1:]
    row = dict(type="assistant", timestamp=f"2026-12-23T{at}Z", requestId=key, advisorModel=FABLE,
               message=dict(id="msg_" + key, model=model, usage=usage, content=[]))
    return [row] * blocks


def without_advice(rows):
    out = json.loads(json.dumps(rows))
    for row in out:
        usage = row["message"]["usage"]
        usage["iterations"] = [p for p in usage["iterations"] if p["type"] != "advisor_message"]
    return out


def without_iterations(rows):
    out = json.loads(json.dumps(rows))
    for row in out:
        del row["message"]["usage"]["iterations"]
    return out


def lines(rows):
    return "".join(json.dumps(row) + "\n" for row in rows)


class Role:
    """One finished role: a repo, a run worktree and its transcripts."""

    def __init__(self, transcripts, log="Total tokens: 9\n", identity=IDENTITY, codex=None):
        global count
        count += 1
        self.repo, self.work = scratch / f"repo{count}", scratch / f"run{count}"
        self.identity, self.stderr = identity, ""
        (self.repo / "state").mkdir(parents=True)
        self.work.mkdir()
        (self.repo / "state" / "budget.json").write_text('{"tokens_spent":0,"lifetime_tokens_spent":0}')
        self.log = self.repo / "role.log"
        self.log.write_text(log)
        project = Path(os.environ["HOME"]) / ".claude" / "projects" / re.sub("[^A-Za-z0-9]", "-", str(self.work))
        for name, rows in transcripts.items():
            path = project / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(lines(rows))
        if codex:
            (scratch / "codex" / f"{count}.jsonl").write_text(lines([
                dict(type="session_meta", payload=dict(timestamp="2026-12-23T08:01:00Z", cwd=str(self.work))),
                dict(type="event_msg", payload=dict(type="token_count", info=dict(total_token_usage=codex)))]))

    def append(self, role="verifier", dispatch="", **env):
        script = ('source "$1/scripts/cost-log.sh"; '
                  'costlog_append "$2" "$3" "$4" "$5" "$6" 60 pass "$7" "$8" "$9"')
        done = subprocess.run(["bash", "-c", script, "smoke", str(root), str(self.repo), STAGE, role, self.identity,
                               str(self.log), str(self.work), str(SINCE), dispatch],
                              capture_output=True, text=True, env=dict(os.environ, **env))
        check(done.returncode == 0, f"costlog_append exited {done.returncode}: {done.stderr[-300:]}")
        self.stderr = done.stderr
        rows = [json.loads(line) for line in (self.repo / "state" / "cost-log.jsonl").read_text().splitlines()]
        return rows[-1]

    def bash(self, script, *args):
        done = subprocess.run(["bash", "-c", script, "smoke", str(root), str(self.repo), *map(str, args)],
                              capture_output=True, text=True)
        check(done.returncode == 0, f"fixture command failed: {done.stderr[-300:]}")
        return done.stdout.strip()

    def spent(self):
        return json.loads((self.repo / "state" / "budget.json").read_text())["tokens_spent"]


def advisor(row):
    return tuple(row.get(key) for key in ADVISOR)


# 156289 * 8 + 20408 * 40 micro-dollars, on top of the role's own estimate.
TYPICAL = request("r1", "08:10:00") + request("r2", "08:20:00", advice(156289, 20408), blocks=5)


def recorded():
    for role in ("verifier", "worker", "referee", "fixer"):
        row = Role({"a.jsonl": TYPICAL}).append(role)
        same(advisor(row)[:6], (FABLE, "T0", 156289, 0, 20408, 2.066632), f"the {role} row's advisor record")
        same(row["total_cost_usd_est"], round(row["cost_usd_est"] + 2.066632, 6), f"the {role} row's total cost")
    twice = TYPICAL + request("r3", "08:30:00", advice(1000, 100), advice(2000, 200), blocks=2)
    row = Role({"a.jsonl": twice}).append()
    same(advisor(row)[2:5], (159289, 0, 20708), "the sum over three replies")


def caps():
    with_advice, plain = Role({"a.jsonl": TYPICAL}), Role({"a.jsonl": without_advice(TYPICAL)})
    rows = []
    for role in (with_advice, plain):
        row = role.append("referee")
        role.bash('source "$1/scripts/budget.sh"; budget_account_tokens_from_dispatch "$2" "$3" referee "$4" "$5" claude',
                  role.log, role.work, SINCE)
        rows.append({k: v for k, v in row.items() if k not in ADVISOR + ("ts", "repo")})
    same(rows[0], rows[1], "a row outside its advisor fields and total cost")
    same(rows[0]["total_tokens"], 481023, "total_tokens")
    same((with_advice.spent(), plain.spent()), (481023, 481023), "tokens_spent with and without an advisor")
    loop = 'python3 -B "$1/scripts/lib/attempt_ledger.py" fix-loop-spend "$2" ' + STAGE + " 0"
    same((with_advice.bash(loop), plain.bash(loop)), ("481023", "481023"), "the fix loop's spend")


def replay():
    role = Role({"a.jsonl": TYPICAL})
    first = role.append(dispatch="01-card:verifier:1:start")
    second = role.append(dispatch="01-card:verifier:1:start")
    same(advisor(first)[2:5], (156289, 0, 20408), "an interrupted role's advisor record")
    same(first, second, "a replayed row")
    same(len((role.repo / "state" / "cost-log.jsonl").read_text().splitlines()), 1, "rows after a replay")
    same(role.spent(), 481023, "tokens charged for an interrupted role")


def scope():
    old = request("r0", "07:59:59", advice(5000, 500))
    fork = request("r2", "08:20:00", advice(156289, 20408)) + request("r9", "08:40:00", advice(10, 1))
    row = Role({"a.jsonl": old + TYPICAL, "b.jsonl": fork, "a/subagents/agent-x.jsonl":
                request("r7", "08:21:00", advice(300, 30))}).append()
    same(advisor(row)[2:5], (156599, 0, 20439), "advice within the dispatch, once per request")
    # The token parser counts a line with no time, and every line with no id.
    undated, unnamed = request("r6", "08:22:00", advice(7, 3)), request("r5", "08:23:00", advice(20, 2), blocks=2)
    undated = [{k: v for k, v in line.items() if k != "timestamp"} for line in undated]
    unnamed = [dict({k: v for k, v in line.items() if k != "requestId"},
                    message={k: v for k, v in line["message"].items() if k != "id"}) for line in unnamed]
    row = Role({"a.jsonl": TYPICAL + undated + unnamed}).append()
    same((row["output_tokens"], *advisor(row)[2:5]), (565 + 3 * 519, 156336, 0, 20415),
         "advice in the lines that the token parser counts")


def cached():
    row = Role({"a.jsonl": request("r1", "08:10:00", advice(1000, 100, read=50000, five=2000, hour=3000))}).append()
    # 1000*8 + 2000*10 + 3000*16 + 50000*0.2 + 100*40 micro-dollars.
    same(advisor(row)[2:6], (6000, 50000, 100, 0.09), "an advisor reply served partly from cache")


def models():
    rows = request("r1", "08:10:00", advice(1000, 100)) + request("r2", "08:20:00", advice(1000, 100, model=OPUS))
    row = Role({"b.jsonl": rows[1:], "a.jsonl": rows[:1]}).append()
    same(advisor(row)[:6], (OPUS, "T1", 2000, 0, 200, 0.018), "two advisor models")
    row = Role({"a.jsonl": request("r1", "08:10:00", advice(1000, 100, model="claude-opus-9"))}).append()
    # No listed rate, so the T1 tier rate: 1000*5 + 100*25 micro-dollars.
    same(advisor(row)[:6], ("claude-opus-9", "T1", 1000, 0, 100, 0.0075), "an advisor model with no listed rate")


def source():
    quoted = "advisor: model=claude-fable-5-2 input=70 output=7\nTotal tokens: 9\n"
    none = (None, None, 0, 0, 0, 0.0)
    row = Role({"a.jsonl": without_advice(TYPICAL)}, log=quoted).append()
    same(advisor(row)[:6], none, "a log that only quotes an advisor line, beside a transcript")
    row = Role({}, log=quoted, identity="GPT-6.2 Sol <gpt-6-2-sol@local>",
               codex=dict(input_tokens=10, cached_input_tokens=0, output_tokens=1, total_tokens=11)).append("worker")
    same(row["total_tokens"], 11, "the Codex fixture's total")
    same(advisor(row)[:6], none, "a Codex log that only quotes an advisor line")
    row = Role({}, log="cache: write=1 read=2 input=3 output=4\n" + quoted).append()
    same(advisor(row)[:6], (FABLE, "T0", 70, 0, 7, 0.00084), "the SDK route's own advisor line")
    row = Role({"a.jsonl": without_iterations(TYPICAL)}, log=quoted).append()
    same(advisor(row)[:6], (FABLE, "T0", 70, 0, 7, 0.00084), "an advisor line beside a transcript with no iterations")


# The last one splits five cache writes by duration out of a total of four.
BROKEN = (dict(advice(1, 1), input_tokens=None), dict(advice(1, 1), output_tokens=-4), dict(advice(1, 1), model=None),
          dict(advice(1, 1), input_tokens=True), dict(advice(1, 1), cache_read_input_tokens=-1),
          dict(advice(1, 1, five=2, hour=3), cache_creation_input_tokens=4))


def unreadable():
    for broken in BROKEN:
        role = Role({"a.jsonl": TYPICAL + request("r3", "08:30:00", broken)})
        same(advisor(role.append())[2:5], (156289, 0, 20408), "advice beside an unreadable reply")
        check(any("WARNING" in line and "advisor" in line and f"{STAGE}/verifier" in line
                  for line in role.stderr.splitlines()), "an unreadable advisor reply is dropped without a warning")
    role = Role({"a.jsonl": TYPICAL})
    role.append()
    check("WARNING" not in role.stderr, "a readable advisor reply warns")
    role = Role({"a.jsonl": without_iterations(TYPICAL)})
    same(advisor(role.append())[:2], (None, None), "a transcript from before iterations")
    check("WARNING" not in role.stderr, "a transcript with no iterations warns")


def metered():
    row = Role({"a.jsonl": TYPICAL}).append(AUTOMETTA_CLAUDE_MODE="api")
    same(row["auth_route"], "api", "the fixture's route")
    same(row["metered_api_usd_est"], row["total_cost_usd_est"], "the metered estimate")
    check(row["advisor_cost_usd_est"] > 0, "the metered estimate has no advisor in it")


# --- autometta prep-usage and the daily headroom report ----------------------

PREP = ("advisor_input_tokens", "advisor_cached_input_tokens", "advisor_output_tokens", "advisor_cost_usd_est",
        "total_cost_usd_est")


def receipt(*sources, code=0):
    global count
    argv = ["python3", "-B", root / "scripts" / "lib" / "prep-usage.py", "--since", "2026-12-23T08:00:00Z",
            "--until", "2026-12-23T09:00:00Z"]
    for role, rows in sources:
        count += 1
        path = scratch / f"session{count}.jsonl"
        path.write_text(lines(rows))
        argv += ["--source", role, "claude", path]
    done = subprocess.run([str(a) for a in argv], capture_output=True, text=True)
    same(done.returncode, code, f"the prep-usage exit status ({done.stderr[-200:]})")
    return json.loads(done.stdout)


def figures(row):
    return tuple(row.get(key) for key in PREP)


def prep():
    outside = request("r0", "07:00:00", advice(5, 5)) + request("r8", "09:00:01", advice(5, 5))
    got = receipt(("preparation", outside + TYPICAL), ("attendance", TYPICAL + request(
        "r5", "08:50:00", advice(1000, 100, read=50000, five=2000, hour=3000))))
    own, extra = got["roles"]["preparation"], got["roles"]["attendance"]
    same(figures(own), (156289, 0, 20408, 2.066632, round(own["cost_usd_est"] + 2.066632, 6)), "the author's advisor")
    same(figures(extra), (6000, 50000, 100, 0.09, round(extra["cost_usd_est"] + 0.09, 6)), "the attending chat's advisor")
    same(figures(got["roles"]["cold-read"]), (0, 0, 0, 0.0, 0.0), "a role with no session")
    totals = got["totals"]
    same(figures(totals), (162289, 50000, 20508, 2.156632, round(totals["cost_usd_est"] + 2.156632, 6)), "the totals")


def prep_unchanged():
    def strip(value):
        return {k: strip(v) for k, v in value.items() if k not in PREP} if isinstance(value, dict) else value
    same(strip(receipt(("preparation", TYPICAL))), strip(receipt(("preparation", without_advice(TYPICAL)))),
         "a receipt outside its advisor fields")
    # What the reader printed for this session before it knew about advisors.
    before = dict(input_tokens=9129, cached_input_tokens=471329, output_tokens=565, total_tokens=481023,
                  cost_usd_est=0.176129, complete=True, pricing_status="exact", pricing_complete=True)
    got = receipt(("preparation", TYPICAL))
    for name, row in (("role", got["roles"]["preparation"]), ("totals", got["totals"])):
        same({key: row.get(key) for key in before}, before, f"the {name} figures of an advised session")
    same(got["diagnostics"], [], "the diagnostics of an advised session")


def prep_unknown():
    unlisted = receipt(("preparation", request("r1", "08:10:00", advice(1000, 100, model="claude-opus-9"))))
    row = unlisted["totals"]
    same(figures(row), (1000, 0, 100, None, None), "an advisor with no list price")
    check(row["cost_usd_est"] is not None and row["pricing_status"] == "exact", "an unpriced advisor hides the session's own price")
    check(any("claude-opus-9" in text for text in unlisted["diagnostics"]), "an unpriced advisor is not named")
    for entry in BROKEN:
        broken = receipt(("preparation", TYPICAL + request("r3", "08:30:00", entry)), code=1)
        totals = broken["totals"]
        same((broken["complete"], figures(totals)), (False, (None,) * 5), "a receipt with an unreadable reply")
        same((totals["cost_usd_est"], totals["pricing_status"]), (None, "unknown"), "its own price beside an unreadable reply")
        known = totals["known_subtotal"]
        same(figures(known)[:4], (156289, 0, 20408, 2.066632), "the known subtotal")
        same(known["output_tokens"], 565 + 519, "the session's own part of the known subtotal")
        check(any("advisor" in text for text in broken["diagnostics"]), "an unreadable advisor reply is not named")


def headroom():
    role = Role({"a.jsonl": TYPICAL})
    role.append(AUTOMETTA_CLAUDE_MODE="subscription")
    ledger = role.repo / "state" / "cost-log.jsonl"
    row = dict(json.loads(ledger.read_text()), ts="2026-12-23T09:00:00Z", total_cost_usd_est=5.0,
               pricing=dict(pricing_status="exact"))
    ledger.write_text(json.dumps(row) + "\n")
    (role.repo / "state" / "state.yaml").write_text(json.dumps(dict(stages=[dict(id=STAGE, status="completed")])))

    def per_landed(**totals):
        path = role.repo / "receipt.json"
        path.write_text(json.dumps(dict(pricing_complete=True, totals=dict(totals, pricing_complete=True))))
        done = subprocess.run(["python3", "-B", str(root / "scripts" / "cost-headroom.py"), str(role.repo), "--day",
                               "2026-12-23", "--api-cap", "1", "--prep", str(path)], capture_output=True, text=True)
        same(done.returncode, 0, f"the cost-headroom exit status ({done.stderr[-200:]})")
        return json.loads(done.stdout)["per_landed_usd"]

    same(per_landed(cost_usd_est=1.0, total_cost_usd_est=3.0), 8.0, "the cost per landed card with an advised author")
    same(per_landed(cost_usd_est=1.0), 6.0, "the cost per landed card from an older receipt")
    same(per_landed(cost_usd_est=1.0, total_cost_usd_est=None), None, "the cost per landed card with an unpriced advisor")


CASES = dict(recorded=recorded, caps=caps, replay=replay, scope=scope, cached=cached, models=models, source=source,
             unreadable=unreadable, metered=metered, prep=prep, prep_unchanged=prep_unchanged,
             prep_unknown=prep_unknown, headroom=headroom)
wrong = 0
for name in chosen or CASES:
    try:
        CASES[name]()
    except Wrong as reason:
        wrong += 1
        print(f"FAIL: 421-advisor-usage-is-recorded: {name}: {reason}")
if wrong:
    sys.exit(1)
print("PASS: 421 advisor usage is recorded and charged to no token figure")
PY
# AUTOMETTA-CONTRACT-END
