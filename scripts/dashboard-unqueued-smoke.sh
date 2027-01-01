#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=dashboard unqueued-card regressions; no frozen stage card
# dashboard-unqueued-smoke.sh: cards on disk the queue has never held.
#
# Four claims, all offline:
#
#   1. The walker's unqueued_cards names exactly the cards scripts/list-cards.sh
#      labels unqueued. The walker re-derives that rule because list-cards.sh
#      costs seconds a repo; this is what stops the two drifting apart.
#   2. Unqueued cards travel beside .stages and never in it, so queue depth and
#      the stage counts do not move.
#   3. Unknown is not unqueued: with no readable stage list there is no list,
#      and a repo with no cards has an empty one.
#   4. The page draws them as rows with a status of their own, dated by the
#      card file, and the switch hides them.
set -euo pipefail
IFS=$'\n\t'
export LC_ALL=C LANG=C TZ=UTC

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
aggregate="$script_dir/aggregate-dashboard.sh"
list_cards="$script_dir/list-cards.sh"
dashboard_js="$script_dir/../dashboard/dashboard.js"

for dependency in jq yq awk stat node python3; do
  command -v "$dependency" >/dev/null 2>&1 || {
    printf 'ENV %s: required command not found (%s)\n' "${0##*/}" "$dependency" >&2
    exit 3
  }
done

fail=0
check() {
  local name="$1" verdict="$2"
  if [[ "$verdict" == ok ]]; then
    printf '  PASS: %s\n' "$name"
  else
    printf '  FAIL: %s (%s)\n' "$name" "$verdict" >&2
    fail=$(( fail + 1 ))
  fi
}
eq() { [[ "$1" == "$2" ]] && printf 'ok\n' || printf 'expected %s, got %s\n' "$1" "$2"; }

fixture="$(mktemp -d)"
cleanup() {
  case "$fixture" in /tmp/*|/private/tmp/*|/private/var/*|/var/folders/*) rm -rf -- "$fixture" ;; esac
}
trap cleanup EXIT

controller="$fixture/controller"
repo="$fixture/subject"
bare="$fixture/bare"
mkdir -p "$controller/subscribers" "$controller/dashboard" \
  "$repo/state/active-agents" "$repo/state/recent-agents" \
  "$repo/stage-cards" "$repo/cards" "$repo/docs/stages" "$bare/state"

printf 'stage_card_globs:\n  - "cards/*.md"\n' > "$repo/.autometta.local.yaml"
printf 'enabled: true\nrepo_path: %s\nmanifest_path: %s\n' "$repo" "$repo/.autometta.local.yaml" \
  > "$controller/subscribers/subject.yaml"
printf 'enabled: true\nrepo_path: %s\nmanifest_path: \n' "$bare" > "$controller/subscribers/bare.yaml"

make_card() {
  local path="$1" stamp="$2" id
  id="${path##*/}"; id="${id%.md}"
  printf '# Stage card %s\n\n## Metadata\n\n- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>\n- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>\n- **Worker effort:** medium\n- **Verifier:** GPT-6.2 Astra <gpt-6-2-astra@local>\n- **Verifier panel:** false\n' \
    "$id" > "$path"
  touch -t "$stamp" "$path"
}

# Queued: the state file records both.
make_card "$repo/stage-cards/10-landed.md" 202611270900.00
make_card "$repo/stage-cards/11-waiting.md" 202611270900.00
# Never queued, and nothing else accounts for them.
make_card "$repo/stage-cards/12-drafted.md" 202611280900.00
make_card "$repo/stage-cards/16-stalled-once.md" 202611200900.00
make_card "$repo/cards/17-custom-glob.md" 202611210900.00
# Never queued, but accounted for: a done row in PLAN.md, a completed registry
# record, and a registered agent.
make_card "$repo/stage-cards/13-plan-landed.md" 202611280900.00
make_card "$repo/stage-cards/14-registry-landed.md" 202611280900.00
make_card "$repo/stage-cards/15-running.md" 202611280900.00
# Not cards at all: a later glob's copy of an id an earlier glob holds, and
# files whose names are not stage ids.
make_card "$repo/docs/stages/12-drafted.md" 202601010900.00
printf '# notes\n' > "$repo/stage-cards/notes.md"
cat > "$repo/stage-cards/PLAN.md" <<'PLAN'
| stage | card | status |
| --- | --- | --- |
| 12 | [`12-drafted.md`](12-drafted.md) | draft |
| 13 | [`13-plan-landed.md`](13-plan-landed.md) | done |
PLAN

printf '{"outcome":"completed","card_path":"%s/stage-cards/14-registry-landed.md"}\n' "$repo" \
  > "$repo/state/recent-agents/a.json"
printf '{"outcome":"stalled","card_path":"%s/stage-cards/16-stalled-once.md"}\n' "$repo" \
  > "$repo/state/recent-agents/b.json"
# One record jq cannot parse must cost the batch read, not the answer.
printf 'not json\n' > "$repo/state/recent-agents/c.json"
printf '{"pid":999999,"role":"worker","card_path":"%s/stage-cards/15-running.md","log_path":""}\n' "$repo" \
  > "$repo/state/active-agents/999999.json"

write_state() {
  cat > "$repo/state/state.yaml" <<'YAML'
last_tick_at: "2026-11-28T10:00:00Z"
tick_count: 7
stages:
  - id: 10-landed
    status: completed
    worker: "Claude Opus 5.5 <claude-opus-5-5@local>"
    verifier: "GPT-6.2 Astra <gpt-6-2-astra@local>"
    started_at: "2026-11-27T09:30:00Z"
    completed_at: "2026-11-27T10:00:00Z"
  - id: 11-waiting
    status: pending
    worker: "Claude Opus 5.5 <claude-opus-5-5@local>"
    verifier: "GPT-6.2 Astra <gpt-6-2-astra@local>"
YAML
}
write_state
printf 'stages: []\n' > "$bare/state/state.yaml"

walk() { AUTOMETTA_HOME="$controller" "$aggregate" --repo "$1"; }
ids() { jq -r 'if .unqueued_cards == null then "null" else [.unqueued_cards[].id] | join(" ") end'; }

# ---------------------------------------------------------------------------
printf 'walker: the same answer as list-cards.sh\n'
payload="$(walk "$repo")"
expected='12-drafted 16-stalled-once 17-custom-glob'
listed="$("$list_cards" "$repo" | awk -F'\t' '$2 == "unqueued" {print $1}' | sort | tr '\n' ' ')"
check "list-cards.sh labels the three never-queued cards unqueued" \
  "$(eq "$expected" "${listed% }")"
check "the walker lists the same three" \
  "$(eq "$expected" "$(printf '%s' "$payload" | ids)")"

printf 'walker: what an unqueued card carries\n'
drafted() { printf '%s' "$payload" | jq -r ".unqueued_cards[] | select(.id == \"12-drafted\") | $1"; }
check "its status is unqueued" "$(eq 'unqueued' "$(drafted '.status')")"
check "an earlier glob wins the card path, relative to the repo" \
  "$(eq 'stage-cards/12-drafted.md' "$(drafted '.card')")"
check "the roles come off the card, not off its effort or panel lines" \
  "$(eq 'Claude Opus 5.5 <claude-opus-5-5@local> | GPT-6.2 Astra <gpt-6-2-astra@local> | Claude Fable 5.2 <claude-fable-5-2@local>' \
    "$(drafted '"\(.worker) | \(.verifier) | \(.orchestrator)"')")"
check "it is dated by the card file, in UTC" \
  "$(eq '2026-11-28T09:00:00Z' "$(drafted '.card_modified_at')")"
check "a manifest glob's card is found" \
  "$(eq 'cards/17-custom-glob.md' "$(printf '%s' "$payload" | jq -r '.unqueued_cards[] | select(.id == "17-custom-glob") | .card')")"

printf 'walker: beside the stages, never among them\n'
check "the stage list is the state file's two stages" \
  "$(eq '10-landed 11-waiting' "$(printf '%s' "$payload" | jq -r '[.stages[].id] | join(" ")')")"
check "queue depth counts the one pending stage" \
  "$(eq '1 1' "$(printf '%s' "$payload" | jq -r '"\(.queue_depth) \(.queue_counts.outstanding)"')")"
check "the orchestrator still joins onto a queued stage" \
  "$(eq 'Claude Fable 5.2 <claude-fable-5-2@local>' "$(printf '%s' "$payload" | jq -r '.stages[0].orchestrator')")"

printf 'walker: unknown is not unqueued\n'
check "a repo with a stage list and no cards has an empty list" \
  "$(eq '' "$(walk "$bare" | ids)")"
printf 'stages: [unclosed\n' > "$repo/state/state.yaml"
check "an unparseable state file yields null, not every card" \
  "$(eq 'null' "$(walk "$repo" | ids)")"
rm -f "$repo/state/state.yaml"
check "a missing state file yields null" \
  "$(eq 'null' "$(walk "$repo" | ids)")"
write_state

printf 'fleet pass: the card text travels\n'
AUTOMETTA_HOME="$controller" "$aggregate" > /dev/null
fleet_json="$controller/dashboard/data.json"
check "an unqueued card's text lives beside the fleet payload" \
  "$(eq 'true' "$(jq -r --slurpfile cards "${fleet_json%/*}/cards/subject.json" '
    any(.repos[] | select(.name == "subject") | .unqueued_cards[];
      .id == "12-drafted" and (has("card_text") | not)) and
    ($cards[0]["12-drafted"] | startswith("# Stage card 12-drafted"))' "$fleet_json")")"

# ---------------------------------------------------------------------------
printf 'page: rows, order and the switch\n'
if AUTOMETTA_DASHBOARD_JS="$dashboard_js" AUTOMETTA_FLEET_JSON="$fleet_json" node <<'NODE'
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const stored = new Map();
const elements = new Map();
const element = id => {
  if (!elements.has(id)) {
    elements.set(id, { innerHTML: '', getContext: () => ({}), querySelectorAll: () => [], querySelector: () => null });
  }
  return elements.get(id);
};
const context = vm.createContext({
  window: { location: { protocol: 'http:' }, localStorage: {
    getItem: key => stored.get(key) || null,
    setItem: (key, value) => stored.set(key, value)
  } },
  document: { getElementById: element },
  Chart: function () {}
});
const source = fs.readFileSync(process.env.AUTOMETTA_DASHBOARD_JS, 'utf8');
vm.runInContext(source.slice(0, source.lastIndexOf('  var first =')) + `
  window.test = { state, stageRowsByRepo, renderUnqueuedSwitch };
  window.test.captureStages = function (repos) {
    var table = renderPagedTable, order = renderStageOrder, captured;
    renderPagedTable = function (id, headers, rows) { captured = {headers, rows}; };
    renderStageOrder = function () {};
    try { renderStagesTable(repos); } finally { renderPagedTable = table; renderStageOrder = order; }
    return captured;
  };
})();`, context);
const api = context.window.test;
const fleet = JSON.parse(fs.readFileSync(process.env.AUTOMETTA_FLEET_JSON, 'utf8'));
const subject = fleet.repos.filter(repo => repo.name === 'subject');
const keys = table => table.rows.map(row => row.key.replace('subject/', '')).join(' ');
const text = cell => String(cell && cell.html != null ? cell.html : cell).replace(/<[^>]*>/g, '').trim();

const shown = api.captureStages(subject);
assert.equal(keys(shown), '11-waiting 12-drafted 10-landed 17-custom-glob 16-stalled-once',
  'the queued card leads, then every row by its clock: an unqueued card is dated by its file');
const drafted = shown.rows.find(row => row.key === 'subject/12-drafted');
assert.equal(text(drafted.cells[2]), 'unqueued', 'the status column says unqueued');
assert.match(drafted.cells[2].html, /class="status unqueued /, 'and carries its own class');
assert.match(text(drafted.cells[3]), /^Claude Opus 5\.5 \(medium\)/, 'a never-dispatched row still draws its worker');
assert.match(text(drafted.cells[4]), /^GPT-6\.2 Astra \(default\)/, 'and its verifier');
assert.equal(drafted.pinned, false, 'an unqueued card is never pinned as queued');
assert.match(drafted.expand, /Not queued: the tick will not dispatch this card/, 'the opened row says why it is idle');
assert.match(drafted.expand, /Card last changed 2026-11-28T09:00:00Z/, 'and when the card last changed');
assert.match(drafted.expand, /loading card\.\.\./, 'and shows that the card text is pending');

assert.equal(api.stageRowsByRepo(subject).map(row => row.stage.id).join(' '),
  '11-waiting 12-drafted 10-landed 17-custom-glob 16-stalled-once', 'the by-repo order reads the same clock');

api.renderUnqueuedSwitch(subject.concat([{ name: 'unreadable', stages: [], unqueued_cards: null }]));
assert.match(element('stage-unqueued').innerHTML, /unqueued cards 3 \(1 repo unavailable\)/,
  'the switch counts the cards and names what it could not read');
assert.match(element('stage-unqueued').innerHTML, /data-unqueued="1" class="on"/, 'and opens on show');
api.renderUnqueuedSwitch([{ name: 'old-payload', stages: [] }]);
assert.equal(element('stage-unqueued').innerHTML, '', 'a payload that predates the listing draws no switch');

api.state.showUnqueued = false;
assert.equal(keys(api.captureStages(subject)), '11-waiting 10-landed', 'hidden, the table is the stage list alone');
api.state.showUnqueued = null;
stored.set('autometta.showUnqueued', '0');
assert.equal(api.captureStages(subject).rows.length, 2, 'the choice to hide survives a reload');
stored.delete('autometta.showUnqueued');
api.state.showUnqueued = null;

const stages = subject[0].stages;
for (const unqueued_cards of [null, undefined]) {
  const table = api.captureStages([{ name: 'subject', stages, queue: subject[0].queue, unqueued_cards }]);
  assert.equal(table.rows.length, 2, 'an unknown or absent list adds no rows and does not throw');
}
NODE
then
  printf '  PASS: the page draws, orders, counts and hides unqueued cards\n'
else
  printf '  FAIL: the page assertions\n' >&2
  fail=$(( fail + 1 ))
fi

# ---------------------------------------------------------------------------
if (( fail == 0 )); then
  printf 'PASS dashboard unqueued: walker matches list-cards.sh, stages untouched, unknown is null, page rows and switch\n'
else
  printf 'FAIL dashboard unqueued smoke\n' >&2
  exit 1
fi
