#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=operator-approved tuning change; no stage card freezes it
# throughput-page-contract-smoke.sh: the payload's `throughput` object and the
# `dashboard --page` selector. Offline, in a throwaway controller home.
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

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" AUTOMETTA_HOME="$tmp/controller" PHAT_CONTROLLER_HOME="$tmp/controller"
unset AUTOMETTA_ROOT
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/prep-meter"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

python3 - "$tmp" <<'PY'
import json
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

tmp = Path(sys.argv[1])
controller = tmp / "controller"
base = datetime.now(timezone.utc).replace(microsecond=0) - timedelta(days=2)


def at(minutes):
    return (base + timedelta(minutes=minutes)).strftime("%Y-%m-%dT%H:%M:%SZ")


def dispatch(stage, role, start, seconds, usd, result="pass", model="claude-opus-5-6", with_id=True):
    row = {"ts": at(start + seconds / 60), "stage_id": stage, "role": role, "identity": "GPT-6.1 Sol <gpt-6-1-sol@local>",
           "wall_clock_s": seconds, "cost_usd_est": usd, "total_cost_usd_est": usd, "result": result,
           "input_tokens": 1, "output_tokens": 1}
    if model:
        row["model"] = model
    if with_id:
        row["dispatch_id"] = f"{stage}:{role}:1:{at(start)}"
    return row


repeated = dispatch("01-light", "worker", 0, 600, 1.0)
alpha = [
    repeated, repeated,
    dispatch("01-light", "verifier", 11, 300, 0.5),
    dispatch("02-full", "worker", 60, 600, 2.0),
    dispatch("02-full", "verifier", 71, 300, 1.0, "fail", None, False),
    dispatch("02-full", "fixer", 77, 120, 0.25),
    dispatch("02-full", "referee", 80, 60, 0.25),
    dispatch("02-full", "verifier", 82, 300, 1.0),
    dispatch("03-bare", "worker", 120, 600, None),
    dispatch("04-old", "worker", -60 * 24 * 40, 600, 1.0),
    dispatch("05-ancient", "worker", -60 * 24 * 200, 600, 1.0),
]
stages = [
    {"id": "01-light", "run_id": "run-1", "status": "completed", "queued_at": at(-5), "started_at": at(0), "completed_at": at(20)},
    {"id": "02-full", "status": "completed", "queued_at": at(70), "started_at": at(60), "completed_at": at(90)},
    {"id": "03-bare", "status": "stalled", "started_at": at(120)},
]
for name, rows, ledger in (("alpha", alpha, stages), ("beta", [dispatch("01-light", "worker", 30, 60, 0.1)], [])):
    repo = tmp / name
    (repo / "state" / "card-tests" / "timing").mkdir(parents=True)
    (repo / "stage-cards").mkdir()
    (controller / "subscribers" / f"{name}.yaml").write_text(f"enabled: true\nrepo_path: {repo}\nmanifest_path: \n")
    (repo / "state" / "state.yaml").write_text(json.dumps({"version": 1, "current_stage": None, "stages": ledger}))
    (repo / "state" / "cost-log.jsonl").write_text("".join(json.dumps(row) + "\n" for row in rows))
(tmp / "alpha/stage-cards/01-light.md").write_text(
    "# Card\n\n## Checks\n\n- red: bash a.sh\n- green: bash b.sh\n\n## Scope\n\n- c\n")
(tmp / "alpha/state/card-tests/timing/01-light.json").write_text(json.dumps({"total_seconds": 42}))
(tmp / "alpha/state/card-tests/02-full.json").write_text(json.dumps({"results": []}))


def prep(repo, card, until, seconds, route):
    return json.dumps({"repo": str(repo), "card": card, "since": at(until - seconds / 60), "until": at(until),
                       "seconds": seconds, "opened_by": "prep-start", "closed_by": "queued", "sources": [], "route": route})


(controller / "prep-meter/history.jsonl").write_text("\n".join([
    prep(tmp / "alpha", "01-light", -30, 60, "stale"),
    prep(tmp / "alpha", "01-light", -5, 1800, "light"),
    prep(tmp / "elsewhere", "01-light", 5, 9999, "wrong-repo"),
    "{not json", "[]", json.dumps({"card": "03-bare", "until": "whenever", "seconds": 5}),
    prep(tmp / "elsewhere", "02-full", 40, 3600, None),
]) + "\n")
receipts = tmp / "alpha" / "state" / "prep-receipts"
receipts.mkdir(parents=True, exist_ok=True)
stamp = lambda days: (base + timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")
role = lambda dollars, tokens: {"total_cost_usd_est": dollars, "total_tokens": tokens}
(receipts / "b1.json").write_text(json.dumps({"since": stamp(-1), "until": stamp(0), "complete": True, "pricing_complete": True,
    "roles": {"preparation": role(6.5, 1000), "cold-read": role(1.25, 200), "attendance": role(0, 0)}}))
(receipts / "b1-hand-back.json").write_text(json.dumps({"since": stamp(0), "until": stamp(1), "complete": True, "pricing_complete": False,
    "roles": {"attendance": role(2, 300)}}))
(receipts / "old.json").write_text(json.dumps({"since": stamp(-400), "until": stamp(-399), "roles": {"preparation": role(9, 9)}}))
(receipts / "broken.json").write_text("{not json")
(receipts / "no-roles.json").write_text(json.dumps({"until": stamp(0)}))
PY

aggregate() {
  local out="$1"
  shift
  bash "$root/scripts/aggregate-dashboard.sh" --out-dir "$out" "$@" >/dev/null || fail 'aggregate failed'
}
expect() {
  local file="$1" name="$2" filter="$3"
  jq -e "def card(\$r; \$s): .cards[] | select(.repo == \$r and .stage == \$s); .throughput | $filter" "$file" >/dev/null \
    || { jq '.throughput | del(.weekly)' "$file" >&2; fail "$name"; }
  printf 'PASS: %s\n' "$name"
}

mkdir -p "$AUTOMETTA_HOME/escalations/pending"
printf -- '---\nrepo: %s\nstage: 01-light\nkind: stalled\ncreated: 2026-12-31T10:00:00Z\n---\nThe worker went quiet\n' "$tmp/alpha" \
  > "$AUTOMETTA_HOME/escalations/pending/one.md"
aggregate "$tmp/fleet"
data="$tmp/fleet/data.json"
jq -e '.escalations == [{id:"one",repo:"alpha",stage:"01-light",kind:"stalled",created:"2026-12-31T10:00:00Z",summary:"The worker went quiet"}]' \
  "$data" >/dev/null || { jq '.escalations' "$data" >&2; fail 'the payload does not list the pending escalation'; }
printf 'PASS: the payload lists pending escalations\n'
aggregate "$tmp/scoped" --only "$tmp/beta"
jq -e '.escalations == []' "$tmp/scoped/data.json" >/dev/null || fail 'a scoped payload lists another repo'"'"'s escalation'
printf 'PASS: a scoped payload keeps to its own escalations\n'
expect "$data" 'a card carries its phases, once per dispatch id' '
  card("alpha"; "01-light") | .run_id == "run-1" and .status == "completed" and .worker_s == 600 and .verifier_s == 300
  and .fixer_s == 0 and .queue_wait_s == 300 and .between_s == 300 and .worker_usd == 1 and .worker_attempts == 1
  and .card_test_s == 42 and .checks == 2 and .first_verdict == "pass" and .first_verifier_model == "claude-opus-5-6"'
expect "$data" 'preparation prefers its own repo and the latest interval' '
  card("alpha"; "01-light") | .prep_s == 1800 and .route == "light"'
expect "$data" 'preparation from another checkout joins by card' '
  card("alpha"; "02-full") | .prep_s == 3600 and .route == null'
expect "$data" 'fix loop, first verdict and identity fallback' '
  card("alpha"; "02-full") | .fix_rounds == 1 and .referee_s == 60 and .verifier_s == 600
  and .first_verdict == "fail" and .first_verifier_model == "gpt-6.1-sol"'
expect "$data" 'unknown figures are null' '
  (card("alpha"; "03-bare") | .prep_s == null and .route == null and .queue_wait_s == null and .between_s == null
    and .landed_at == null and .card_test_s == null and .checks == null and .worker_usd == null and .first_verdict == null)
  and (card("alpha"; "02-full") | .queue_wait_s == null and .card_test_s == null)
  and (card("beta"; "01-light") | .status == null)'
expect "$data" 'the card list is thirty days, newest first' '
  [.cards[] | .stage] == ["03-bare", "02-full", "01-light", "01-light"]'
expect "$data" 'cards group by route' '
  ([.routes[] | {route, cards}] | sort_by(.route)) ==
    [{route: "light", cards: 1}, {route: "unrecorded", cards: 2}, {route: "wrong-repo", cards: 1}]
  and (.routes[] | select(.route == "light") | .median_prep_min == 30 and .median_run_min == 15 and .first_pass_pct == 100 and .fix_loop_pct == 0)'
expect "$data" 'fourteen weeks, empty ones null' '
  (.weekly | length) == 14 and ([.weekly[].cards] | add) == 5
  and all(.weekly[] | select(.cards == 0); .first_pass_pct == null and .median_run_min == null and .prep_run_ratio == null)'
expect "$data" 'each week splits by repo into counts that add up' '
  ([.weekly[].by_repo[].cards] | add) == 5
  and all(.weekly[]; .cards == ([.by_repo[].cards] | add // 0))
  and all(.weekly[] | select(.cards == 0); .by_repo == [])
  and ([.weekly[].by_repo[].repo] | unique) == ["alpha", "beta"]
  and all(.weekly[].by_repo[]; (.phase_usd | keys) == ["fixer", "referee", "verifier", "worker"] and .phase_known.worker == .cards and .first_pass <= .judged and .judged <= .cards
      and (.phase_hours | keys) == ["between", "fixer", "prep", "queue_wait", "referee", "verifier", "worker"])'
expect "$data" 'carding and attending receipts are listed with their cost' '
  (.receipts | map(.name)) == ["b1", "b1-hand-back"]
  and (.receipts[0] | .repo == "alpha" and .priced and .preparation_usd == 6.5 and .cold_read_usd == 1.25 and .attendance_usd == 0 and .preparation_tokens == 1000)
  and (.receipts[1] | (.priced | not) and .attendance_usd == 2 and .preparation_usd == 0 and .attendance_tokens == 300)'
expect "$data" 'verifier rates and phase hours' '
  (.verifiers | map({key: .model, value: [.n, .first_pass_pct]}) | from_entries) == {"claude-opus-5-6": [1, 100], "gpt-6.1-sol": [1, 0]}
  and .phase_known.prep == 3 and .phase_hours.queue_wait == 0.08 and .summary.prep_known == 3'

mv "$AUTOMETTA_HOME/prep-meter/history.jsonl" "$tmp/history.jsonl"
aggregate "$tmp/unknown"
expect "$tmp/unknown/data.json" 'no preparation history is unknown, not zero' '
  all(.cards[]; .prep_s == null and .route == null) and .phase_hours.prep == null and .phase_known.prep == 0
  and .summary.median_prep_min == null and .summary.prep_run_ratio == null and all(.weekly[]; .median_prep_min == null and .prep_known == 0)
  and [.routes[].route] == ["unrecorded"]'
mv "$tmp/history.jsonl" "$AUTOMETTA_HOME/prep-meter/history.jsonl"

aggregate "$tmp/only" --only "$tmp/beta"
expect "$tmp/only/data.json" 'a repo page holds that repo alone' '[.cards[].repo] == ["beta"] and .summary.cards == 1'

# The vendored chart library is fetched at install time, so the selector runs
# against a copy of the tree with a stand-in for it.
tree="$tmp/tree"
mkdir -p "$tree" "$tmp/bin"
cp -R "$root/scripts" "$root/dashboard" "$tree/"
mkdir -p "$tree/dashboard/vendor"
printf '/* stand-in */\n' > "$tree/dashboard/vendor/chart.min.js"
for opener in open xdg-open; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$1" > "%s"\n' "$tmp/opened" > "$tmp/bin/$opener"
  chmod +x "$tmp/bin/$opener"
done
page() {
  rm -f "$tmp/opened"
  PATH="$tmp/bin:$PATH" bash "$tree/scripts/dashboard.sh" --open "$@" >"$tmp/out" 2>"$tmp/err"
}
opened_is() {
  [[ "$(cat "$tmp/opened" 2>/dev/null)" == "file://$1" && -s "$1" ]] || fail "$2: opened $(cat "$tmp/opened" 2>/dev/null)"
  printf 'PASS: %s\n' "$2"
}
page --page throughput || fail "--page throughput exited non-zero: $(cat "$tmp/err")"
opened_is "$AUTOMETTA_HOME/dashboard/throughput.html" '--page throughput opens that page'
for asset in throughput.js throughput.css index.html; do
  [[ -s "$AUTOMETTA_HOME/dashboard/$asset" ]] || fail "$asset was not copied"
done
page --repo "$tmp/beta" --page throughput || fail '--repo with --page exited non-zero'
opened_is "$AUTOMETTA_HOME/dashboard/repos/beta/throughput.html" '--page works with --repo'
page --page app || fail "--page app exited non-zero: $(cat "$tmp/err")"
opened_is "$AUTOMETTA_HOME/dashboard/app.html" '--page app opens the one-page view'
for asset in app.js app.css; do
  [[ -s "$AUTOMETTA_HOME/dashboard/$asset" ]] || fail "$asset was not copied"
done
page || fail 'the default page exited non-zero'
opened_is "$AUTOMETTA_HOME/dashboard/app.html" 'the default page is the one-page view'
page --page dashboard || fail "--page dashboard exited non-zero: $(cat "$tmp/err")"
opened_is "$AUTOMETTA_HOME/dashboard/index.html" '--page dashboard opens the earlier Dashboard'
if page --page nonsense; then fail 'an unknown page was accepted'; fi
[[ ! -e "$tmp/opened" ]] || fail 'an unknown page still opened something'
grep -q 'unknown page: nonsense' "$tmp/err" || fail 'the refusal does not name the page'
grep -q 'Usage: autometta dashboard' "$tmp/err" || fail 'the refusal does not print the usage'
printf 'PASS: an unknown page is refused with the usage\n'

grep -q 'href="throughput.html"' "$root/dashboard/index.html" || fail 'the main page has no link to Throughput'
grep -q 'href="index.html"' "$root/dashboard/throughput.html" || fail 'Throughput has no link back'
for page in index throughput live; do
  grep -q 'href="app.html"' "$root/dashboard/$page.html" || fail "$page.html has no link to the one-page view"
done

mkdir -p "$tmp/webhome/web/cards"
printf '{"01-a":"text"}' >"$tmp/webhome/web/cards/odd_name.json"
printf 'secret' >"$tmp/webhome/web/data.json"
python3 - "$root" "$tmp/webhome" <<'PY' || fail 'the web server does not serve exactly the card files'
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1] + "/scripts/lib")
import web_dash
payload = web_dash.Payload(Path(sys.argv[2]), None, 5)
assert payload.card_file("/cards/odd_name.json") == b'{"01-a":"text"}'
for path in ("/cards/../data.json", "/cards/odd_name.js", "/cards/.hidden.json", "/cards/a/b.json", "/cards/missing.json", "/cards/"):
    assert payload.card_file(path) is None, path
PY
printf 'PASS: the web server serves a repo card file and nothing else under cards/\n'
if command -v node >/dev/null 2>&1; then
  node --check "$root/dashboard/throughput.js" || fail 'throughput.js does not parse'
  node --check "$root/dashboard/app.js" || fail 'app.js does not parse'
fi
printf 'throughput-page-contract-smoke: PASS\n'
