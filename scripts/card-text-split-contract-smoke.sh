#!/usr/bin/env bash
# Offline proof for stage card 522: card text leaves the dashboard payload.
#
# Every card's text used to travel in data.json, which had grown to 46 MB and
# was read whole by every page on every poll. The text now sits beside the
# payload, one file per repo, and a page reads it when a card is opened.
# Each case runs in a throwaway directory. No auth, no network, no token spend.
#
# Usage: card-text-split-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC PYTHONDONTWRITEBYTECODE=1

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
only="${1:-}"
for dependency in jq yq python3 node; do
  command -v "$dependency" >/dev/null 2>&1 || {
    printf 'ENV %s: required command not found (%s)\n' "${0##*/}" "$dependency" >&2
    exit 3
  }
done
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf -- "$tmp"' EXIT
status=0

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/522-card-text-leaves-the-payload.md
python3 - "$root" "$tmp" "$only" <<'PY' || status=1
import json
import os
from pathlib import Path
import subprocess
import sys

root, tmp, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
attach = root / "scripts/attach-card-text.py"
failures = []


def require(condition, message):
    if not condition:
        raise AssertionError(message)


LONG = "# Stage card 05: long\n" + "filler\n" * 450 + "- **Worker effort:** high\n"
CARDS = {
    "01-declared": "# Stage card 01: declared\n\n- **Worker effort:** high\n- **Verifier effort:** medium\n",
    "02-silent": "# Stage card 02: silent\n\nNo effort lines here.\n",
    "03-odd": "# Stage card 03: odd\n\n- **Worker effort:** turbo\n- **Verifier effort:** xhigh\n",
    "05-long": LONG,
    "06-draft": "# Stage card 06: draft\n\n- **Worker effort:** low\n",
}


class Dash:
    """A dashboard directory holding a payload over two repos, as the aggregator leaves it."""

    def __init__(self, name):
        self.dir = tmp / name / "dash"
        self.dir.mkdir(parents=True)
        self.repos = {}
        for repo in ("alpha", "odd name"):
            path = tmp / name / repo
            (path / "stage-cards").mkdir(parents=True)
            self.repos[repo] = path
        for stage, text in CARDS.items():
            (self.repos["alpha"] / "stage-cards" / f"{stage}.md").write_text(text)
        (self.repos["odd name"] / "stage-cards" / "01-other.md").write_text("# Stage card 01: other\n")
        self.write_payload()

    def payload(self):
        def stage(ident, **extra):
            return {"id": ident, "card": f"stage-cards/{ident}.md", **extra}
        return {"generated_at": "2027-01-01T12:00:00Z", "repos": [
            {"name": "alpha", "repo_path": str(self.repos["alpha"]),
             "stages": [stage("01-declared", status="completed"), stage("02-silent"), stage("03-odd"),
                        stage("04-missing"), stage("05-long"), {"id": "07-no-card"}],
             "unqueued_cards": [stage("06-draft", status="unqueued")]},
            {"name": "odd name", "repo_path": str(self.repos["odd name"]), "stages": [stage("01-other")]},
        ]}

    def write_payload(self, payload=None):
        (self.dir / "data.json").write_text(json.dumps(payload or self.payload()))
        (self.dir / "data.js").write_text("window.AUTOMETTA_DATA = {};\n")

    def run(self, *flags):
        return subprocess.run([sys.executable, str(attach), *flags, str(self.dir / "data.json"), str(self.dir / "data.js")],
                              capture_output=True, text=True)

    def split(self):
        done = self.run("--split")
        require(done.returncode == 0, f"--split exited {done.returncode}: {done.stderr.strip()}")
        return json.loads((self.dir / "data.json").read_text())

    def cards(self, name):
        return json.loads((self.dir / "cards" / f"{name}.json").read_text())

    def stamps(self):
        return {entry.name: (entry.stat().st_ino, entry.stat().st_mtime_ns)
                for entry in sorted((self.dir / "cards").iterdir())}


def rows(data, repo="alpha"):
    found = next(item for item in data["repos"] if item["name"] == repo)
    return {row["id"]: row for row in found.get("stages", []) + found.get("unqueued_cards", [])}


def case_split(d):
    data = d.split()
    require("card_text" not in json.dumps(data), "the payload still carries card_text")
    require(len(json.dumps(data)) < 2000, f"the payload is {len(json.dumps(data))} bytes for eight short rows")
    cards = d.cards("alpha")
    require(set(cards) == {"01-declared", "02-silent", "03-odd", "04-missing", "05-long", "06-draft"},
            f"cards/alpha.json holds {sorted(cards)}")
    require(cards["01-declared"] == CARDS["01-declared"].rstrip("\n"), f"01-declared reads {cards['01-declared']!r}")
    require(cards["06-draft"].startswith("# Stage card 06: draft"), "the unqueued card's text is missing")
    require(cards["04-missing"].startswith("could not read stage-cards/04-missing.md"), f"04-missing reads {cards['04-missing']!r}")
    require(len(cards["05-long"].splitlines()) == 402 and "... 52 more line(s); open stage-cards/05-long.md" in cards["05-long"],
            "a card over 400 lines is not cut with the note naming the lines left")
    require(sorted(path.name for path in d.dir.iterdir()) == ["cards", "data.js", "data.json"],
            f"the dashboard directory holds {sorted(path.name for path in d.dir.iterdir())}")
    js = (d.dir / "data.js").read_text()
    require(js.startswith("window.AUTOMETTA_DATA = ") and js.rstrip().endswith("};") and "card_text" not in js
            and json.loads(js[len("window.AUTOMETTA_DATA = "):].rstrip().rstrip(";")) == data, "data.js is not the same payload")


def case_effort(d):
    got = {ident: (row.get("worker_effort", "absent"), row.get("verifier_effort", "absent")) for ident, row in rows(d.split()).items()}
    want = {
        "01-declared": ("high", "medium"),
        "02-silent": ("default", "default"),
        "03-odd": ("default", "xhigh"),
        "04-missing": (None, None),
        "05-long": (None, None),
        "06-draft": ("low", "default"),
        "07-no-card": ("absent", "absent"),
    }
    require(got == want, f"efforts are {got}")


def case_script(d):
    d.split()
    probe = ("const fs=require('fs'),vm=require('vm');const w={AUTOMETTA_CARDS:{kept:{a:'b'}}};"
             "const c=vm.createContext({window:w});"
             "for(const f of process.argv.slice(1))vm.runInContext(fs.readFileSync(f,'utf8'),c);"
             "process.stdout.write(JSON.stringify(w.AUTOMETTA_CARDS))")
    done = subprocess.run(["node", "-e", probe, str(d.dir / "cards/alpha.js"), str(d.dir / "cards/odd_name.js")],
                          capture_output=True, text=True)
    require(done.returncode == 0, f"the card scripts do not run: {done.stderr.strip()}")
    seen = json.loads(done.stdout)
    require(seen.get("kept") == {"a": "b"}, "a card script wiped another repo's cards")
    require(seen.get("alpha") == d.cards("alpha"), "cards/alpha.js does not define the cards of cards/alpha.json under the repo's name")
    require(seen.get("odd name") == {"01-other": "# Stage card 01: other"}, f"the odd name's script defines {seen.get('odd name')}")
    require(sorted(path.name for path in (d.dir / "cards").iterdir()) == ["alpha.js", "alpha.json", "odd_name.js", "odd_name.json"],
            f"cards/ holds {sorted(path.name for path in (d.dir / 'cards').iterdir())}")


def case_whole(d):
    before = {name: (d.dir / name).stat().st_ino for name in ("data.json", "data.js")}
    d.split()
    for name, inode in before.items():
        require((d.dir / name).stat().st_ino != inode, f"{name} was rewritten in place, not replaced")
    (d.dir / "data.json").write_text('{"repos": [')
    stamps = d.stamps()
    done = d.run("--split")
    require(done.returncode != 0, "a malformed data.json should make --split exit non-zero")
    require((d.dir / "data.json").read_text() == '{"repos": [', "a malformed data.json was overwritten")
    require(d.stamps() == stamps, "a malformed data.json changed the card files")
    usage = subprocess.run([sys.executable, str(attach), "--split", str(d.dir / "data.json")], capture_output=True, text=True)
    require(usage.returncode == 2 and "usage" in usage.stderr, f"a missing argument exits {usage.returncode}: {usage.stderr.strip()}")


def case_quiet(d):
    d.split()
    first = d.stamps()
    d.write_payload()
    d.split()
    require(d.stamps() == first, "card files were rewritten though no card changed")
    (d.repos["alpha"] / "stage-cards" / "02-silent.md").write_text("# Stage card 02: silent\n\nEdited.\n")
    d.write_payload()
    d.split()
    second = d.stamps()
    for name in ("alpha.json", "alpha.js"):
        require(second[name][0] != first[name][0], f"{name} was not replaced by rename after its card changed")
    for name in ("odd_name.json", "odd_name.js"):
        require(second[name] == first[name], f"{name} was rewritten though its repo's cards did not change")
    require(d.cards("alpha")["02-silent"].endswith("Edited."), "the edited card's new text is missing")


def case_stale(d):
    d.split()
    payload = d.payload()
    payload["repos"] = payload["repos"][:1]
    d.write_payload(payload)
    d.split()
    require(sorted(path.name for path in (d.dir / "cards").iterdir()) == ["alpha.js", "alpha.json"],
            f"after a repo left the payload cards/ holds {sorted(path.name for path in (d.dir / 'cards').iterdir())}")


def case_legacy(d):
    done = d.run()
    require(done.returncode == 0, f"the two-argument form exited {done.returncode}: {done.stderr.strip()}")
    got = rows(json.loads((d.dir / "data.json").read_text()))
    require(got["01-declared"].get("card_text") == CARDS["01-declared"].rstrip("\n"), "the two-argument form no longer attaches card_text")
    require("worker_effort" not in got["01-declared"], "the two-argument form now adds effort fields")
    require(not (d.dir / "cards").exists(), "the two-argument form made a cards directory")


def case_aggregate(d):
    home = d.dir.parent / "controller"
    (home / "subscribers").mkdir(parents=True)
    (home / "config.yaml").write_text("version: 1\n")
    repo = d.repos["alpha"]
    (repo / "state").mkdir()
    (repo / "state" / "state.yaml").write_text(json.dumps({"version": 1, "current_stage": None, "stages": [
        {"id": "01-declared", "status": "completed", "card": "stage-cards/01-declared.md",
         "started_at": "2026-12-30T10:00:00Z", "completed_at": "2026-12-30T10:20:00Z"}]}))
    (home / "subscribers" / "alpha.yaml").write_text(f"enabled: true\nrepo_path: {repo}\nmanifest_path: \n")
    (d.dir.parent / "home").mkdir()
    env = dict(PATH=os.environ["PATH"], HOME=str(d.dir.parent / "home"), AUTOMETTA_HOME=str(home),
               PHAT_CONTROLLER_HOME=str(home), LC_ALL="C", TZ="UTC", PYTHONDONTWRITEBYTECODE="1", AUTOMETTA_HEAVY_SLOT="off")
    out = d.dir.parent / "out"
    done = subprocess.run(["bash", str(root / "scripts/aggregate-dashboard.sh"), "--out-dir", str(out)],
                          env=env, capture_output=True, text=True, stdin=subprocess.DEVNULL)
    require(done.returncode == 0, f"the aggregator exited {done.returncode}: {done.stderr.strip()[-300:]}")
    data = json.loads((out / "data.json").read_text())
    require("card_text" not in (out / "data.json").read_text() and "card_text" not in (out / "data.js").read_text(),
            "the aggregator's payload still carries card_text")
    landed = rows(data)["01-declared"]
    require((landed.get("worker_effort"), landed.get("verifier_effort")) == ("high", "medium"),
            f"the aggregator's row carries efforts {landed.get('worker_effort')!r}, {landed.get('verifier_effort')!r}")
    cards = json.loads((out / "cards" / "alpha.json").read_text())
    require(cards.get("01-declared") == CARDS["01-declared"].rstrip("\n"), "the aggregator wrote no cards/alpha.json with the landed card")
    require(cards.get("06-draft", "").startswith("# Stage card 06: draft"), "an unqueued card's text is missing from cards/alpha.json")
    require((out / "cards" / "alpha.js").is_file(), "the aggregator wrote no cards/alpha.js")


CASES = {"split": case_split, "effort": case_effort, "script": case_script, "whole": case_whole, "quiet": case_quiet,
         "stale": case_stale, "legacy": case_legacy, "aggregate": case_aggregate}
for name, run in CASES.items():
    if only and only != name:
        continue
    try:
        run(Dash(name))
        print(f"PASS {name}")
    except Exception as error:  # noqa: BLE001 - every case reports, then the run fails
        failures.append(name)
        print(f"FAIL: 522: {name}: {type(error).__name__}: {error}", file=sys.stderr)
sys.exit(1 if failures else 0)
PY

if [[ -z "$only" || "$only" == page ]]; then
  AUTOMETTA_DASHBOARD_JS="$root/dashboard/dashboard.js" node <<'JS' || status=1
const fs = require('node:fs'), vm = require('node:vm'), assert = require('node:assert/strict');
try {
  const context = vm.createContext({window: {location: {protocol: 'http:'}}, document: {}});
  const source = fs.readFileSync(process.env.AUTOMETTA_DASHBOARD_JS, 'utf8');
  const cut = source.lastIndexOf('  var first =');
  assert.ok(cut > 0, 'dashboard.js has no "  var first =" line to stop before');
  vm.runInContext(source.slice(0, cut) + '\nwindow.test = {roleEffortLabel: roleEffortLabel, cardTextFor: typeof cardTextFor === "function" ? cardTextFor : null};})();', context);
  const api = context.window.test;

  assert.match(api.roleEffortLabel({worker_effort: 'high', verifier_effort: 'medium'}, 'worker'), /\(high\)/, 'a declared worker effort is not shown');
  assert.match(api.roleEffortLabel({worker_effort: 'high', verifier_effort: 'medium'}, 'verifier'), /\(medium\)/, 'a declared verifier effort is not shown');
  assert.match(api.roleEffortLabel({worker_effort: 'default', verifier_effort: 'default'}, 'worker'), /\(default\)/, '"default" is not shown as the default');
  assert.match(api.roleEffortLabel({worker_effort: null, verifier_effort: null}, 'worker'), /\(\?\)/, 'an unreadable card is not shown as ?');
  assert.match(api.roleEffortLabel({card_text: '- **Worker effort:** low'}, 'worker'), /\(low\)/, 'an older payload with card_text no longer shows its effort');
  assert.match(api.roleEffortLabel({}, 'worker'), /\(\?\)/, 'a row with neither field is not shown as ?');

  assert.equal(typeof api.cardTextFor, 'function', 'dashboard.js defines no cardTextFor');
  const stage = {id: '01-declared'}, text = '# Stage card 01';
  assert.equal(api.cardTextFor('alpha', {id: '01-declared', card_text: 'inline'}, {}), 'inline', 'card_text in the payload is not preferred');
  assert.equal(api.cardTextFor('alpha', stage, {}), 'loading card...', 'a repo whose cards are not read yet does not say loading');
  assert.equal(api.cardTextFor('alpha', stage, {alpha: {loading: true}}), 'loading card...', 'a repo whose cards are being read does not say loading');
  assert.equal(api.cardTextFor('alpha', stage, {alpha: {cards: {'01-declared': text}}}), text, 'a read card is not shown');
  assert.equal(api.cardTextFor('alpha', stage, {beta: {cards: {'01-declared': text}}}), 'loading card...', "another repo's card was shown");
  assert.equal(api.cardTextFor('alpha', stage, {alpha: {cards: {}}}), 'card not read', 'a card missing from its file does not say so');
  assert.equal(api.cardTextFor('alpha', stage, {alpha: {cards: null}}), 'card not read', 'a file that could not be read does not say so');
  console.log('PASS page');
} catch (error) {
  console.error(`FAIL: 522: page: ${error.message}`);
  process.exit(1);
}
JS
fi
# AUTOMETTA-CONTRACT-END

[[ "$status" -eq 0 ]] || exit 1
printf 'card-text-split-contract-smoke: PASS\n'
