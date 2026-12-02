#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=dashboard interaction regressions; no frozen stage card
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUTOMETTA_DASHBOARD_JS="$script_dir/../dashboard/dashboard.js" node <<'NODE'
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const stored = new Map();
const instances = [];
const context = vm.createContext({
  window: { location: { protocol: 'http:' }, localStorage: {
    getItem: key => stored.get(key) || null,
    setItem: (key, value) => stored.set(key, value)
  } },
  document: { getElementById: () => ({ getContext: () => ({}) }) },
  Chart: function (_, config) {
    this.config = config;
    this.data = config.data;
    this.options = config.options;
    this.updates = [];
    this.update = mode => this.updates.push(mode);
    this.destroy = () => { this.destroyed = true; };
    instances.push(this);
  }
});
const source = fs.readFileSync(process.env.AUTOMETTA_DASHBOARD_JS, 'utf8');
vm.runInContext(source.slice(0, source.lastIndexOf('  var first =')) + `
  window.test = { state, charts, draw, chartCommon, stageRoleCell, stageStatusCell,
    stageRowsByRecency, tableHtml, bindSorters, sortControls, initialiseRepoSelection, saveRepoSelection, visibleRepos };
  window.test.captureStages = function (repos) {
    var table = renderPagedTable, order = renderStageOrder, captured;
    renderPagedTable = function (id, headers, rows) { captured = {headers, rows}; };
    renderStageOrder = function () {};
    try { renderStagesTable(repos); } finally { renderPagedTable = table; renderStageOrder = order; }
    return captured;
  };
  for (var name of ["sortRows", "sortsFor", "changeSort", "clearSort", "setTableHtml"]) {
    window.test[name] = eval("typeof " + name) === "function" ? eval(name) : null;
  }
})();`, context);
const api = context.window.test;
assert.equal(api.sortControls(['Repo'],[]),'','unsorted tables have no instruction row');
assert.doesNotThrow(()=>api.bindSorters({querySelectorAll:()=>[],querySelector:()=>null},'test',()=>{}),
  'absence of an unused clear button must not abort rendering');
api.state.data = {scope:'fleet', repos:[{name:'a'},{name:'b'}]};
api.initialiseRepoSelection(api.state.data);
assert.equal(api.visibleRepos().length,0,'fresh fleet opens with no repositories selected');
delete api.state.hidden.a;
api.saveRepoSelection();
api.state.repoSelection = null;
api.initialiseRepoSelection(api.state.data);
assert.equal(api.visibleRepos().map(r=>r.name).join(','),'a','explicit selection survives reload');
api.state.data.repos.push({name:'new'});
api.initialiseRepoSelection(api.state.data);
assert.equal(api.visibleRepos().map(r=>r.name).join(','),'a','new repos default to unselected');
api.state.hidden = Object.create(null);
api.state.repoSelection = null;
api.state.data = {scope:'a',repos:[{name:'a'}]};
api.initialiseRepoSelection(api.state.data);
assert.equal(api.visibleRepos().length,1,'single-repo pages retain their content');
const config = tokens => ({type: 'bar', data: {labels: ['a'], datasets: [{data: [tokens]}]}, options: api.chartCommon()});
api.draw('chart', config(10));
const chart = api.charts.chart;
api.draw('chart', config(20));
assert.equal(api.charts.chart, chart, 'a changed poll must retain the chart instance');
assert.equal(chart.data.datasets[0].data[0], 20);
assert.deepEqual(chart.updates, ['none'], 'live updates must not animate');
api.draw('chart', config(20));
assert.equal(chart.updates.length, 1, 'unchanged charts must not redraw');
assert.equal(chart.options.animation, false);
api.draw('chart', {...config(20), type: 'line'});
assert.equal(chart.destroyed, true, 'a bar/line type change still replaces the chart');

const rows = [['z', 2], ['a', 10], ['a', 2], ['a', null]];
api.changeSort('test', 0, false);
api.changeSort('test', 1, true);
assert.equal(JSON.stringify(api.sortRows(rows, api.sortsFor('test'))),
  JSON.stringify([['a', 2], ['a', 10], ['a', null], ['z', 2]]));
api.changeSort('test', 1, true);
assert.equal(JSON.stringify(api.sortRows(rows, api.sortsFor('test'))),
  JSON.stringify([['a', 10], ['a', 2], ['a', null], ['z', 2]]));
api.changeSort('test', 1, true);
assert.equal(api.sortsFor('test').length, 1, 'third click removes a sort');
api.changeSort('test', 1, false);
assert.equal(api.sortsFor('test').length, 1, 'ordinary click replaces the chain');
delete api.state.sorts.test;
assert.equal(api.sortsFor('test')[0].col, 1, 'sort survives a reload');
stored.set('autometta.sort.bad', '{bad');
assert.equal(api.sortsFor('bad').length, 0, 'bad stored preferences must not break rendering');
api.state.stageOrder = 'repo';
api.clearSort('stages');
assert.equal(api.state.stageOrder, 'recent', 'clear restores newest first');
const recent = api.stageRowsByRecency([
  {name: 'a', stages: [{id: 'old', completed_at: '2026-01-01'}]},
  {name: 'b', stages: [{id: 'new', started_at: '2026-10-24'}]}
]);
assert.equal(recent[0].stage.id, 'new', 'default newest first spans repos');

const queueFixture = [{name: 'promo-flow', queue: [
  {stage_id: '39-map'}, {stage_id: '40-list'}, {stage_id: '41-spread'}
], stages: [
  {id: '38-engine', status: 'in_progress', started_at: '2026-10-24'},
  {id: '39-map', status: 'pending', started_at: '2026-01-01'},
  {id: '40-list', status: 'pending'},
  {id: '41-spread', status: 'pending'},
  {id: 'old-failure', status: 'failed'}
]}];
const queuedFirst = api.stageRowsByRecency(queueFixture);
assert.equal(queuedFirst.slice(0, 3).map(row => row.stage.id).join(','), '41-spread,40-list,39-map',
  'queued cards lead newest first, including a retry carrying an old start date');
const pinnedRows = queuedFirst.map(row => ({pinned: Boolean(row.queuePos), cells: [row.stage.started_at || '', row.stage.id]}));
for (const dir of ['asc', 'desc']) {
  const sorted = api.sortRows(pinnedRows, [{col: 0, dir}]);
  assert.equal(sorted.slice(0, 3).every(row => row.pinned), true,
    'queued cards stay ahead of dated cards in either sort direction');
  assert.equal(sorted.at(-1).cells[1], 'old-failure', 'undated terminal cards are not queued');
}
assert.equal(api.sortRows(pinnedRows.slice().reverse(), [])[0].pinned, true,
  'queue pinning also applies without a custom column sort');
const renderedStages = api.captureStages(queueFixture);
context.window.localStorage.setItem('autometta.activeQueue', '1');
const activeOnly = (repos) => api.captureStages(repos).rows.map(row => row.key).join(',');
const failed = (id, run_id) => ({id, status: 'verifier_failed', run_id});
assert.equal(activeOnly([{name: 'lab', current_run: null, stages: [failed('117a', 'run-old'), failed('130a', undefined)]}]), '',
  'a repo with no current run has nothing failed in its active queue');
assert.equal(activeOnly([{name: 'cat', current_run: {id: 'run-now'}, stages: [
  failed('18', 'run-now'), failed('9', 'run-old'), {id: '19', status: 'pending', run_id: 'run-now'}]}]),
  'cat/18,cat/19', 'only the current run\'s failures sit in the active queue, ahead of pending work');
context.window.localStorage.setItem('autometta.activeQueue', '0');
const repairing = api.stageStatusCell({status: 'verifier_failed', repair_activity: {
  phase: 'fixing', label: 'Fixing failure', owner: '<Codex>', display: 'Fixing failure · <Codex> · 6m · updated 2m ago'
}});
assert.match(repairing.html, /Verification failed/);
assert.match(repairing.html, /Fixing failure · &lt;Codex&gt; · 6m · updated 2m ago/);
assert.match(api.stageStatusCell({status: 'in_progress', repair_activity: {label: 'Waiting for verifier'}}).html,
  /Waiting for verifier/);
assert.equal(api.sortRows(renderedStages.rows, [{col: 6, dir: 'desc'}]).slice(0, 3)
  .map(row => row.key).join(','), 'promo-flow/39-map,promo-flow/41-spread,promo-flow/40-list',
  'the actual stage renderer pins all queued rows before applying date sorts');
assert.equal(renderedStages.headers[6], 'Started', 'the timestamp is labelled as start time');

const numeric = api.stageRoleCell({spend: {
  role_usage: [{stage_id: 's', role: 'worker', input_tokens: 10, cached_input_tokens: 0, output_tokens: 10}]}},
  {id: 's', worker: 'w', tokens: 20, worker_tokens: 20,
   estimate: {worker: {uncached_tokens: 9000000, basis: 'model', samples: 3}}}, 'worker');
assert.match(numeric.html, /~9M/, 'the fixture shows its prediction beside the actual');
assert.equal(api.sortRows([[numeric], [{html: '100', sort: 100}]], [{col: 0, dir: 'asc'}])[0][0], numeric,
  'sort actual token counts, not predictions');
const markup = api.tableHtml(['Repo', 'Tokens'], [], null, [{col: 1, dir: 'desc'}]);
assert.match(markup, /data-sort-col="0"/);
assert.match(markup, /aria-sort="descending"/);

let writes = 0;
const oldCard = {scrollTop: 240, scrollLeft: 25, closest: () => ({getAttribute: () => 'repo/card'})};
const newCard = {scrollTop: 0, scrollLeft: 0, closest: oldCard.closest};
let card = oldCard;
const wrap = {querySelectorAll: selector => selector === "pre.card-text" ? [card] : [], set innerHTML(_) {writes++; card = newCard;}};
api.setTableHtml(wrap, '<table>changed</table>');
assert.equal(newCard.scrollTop, 240, 'refresh retains card reading position');
assert.equal(newCard.scrollLeft, 25);
assert.equal(api.setTableHtml(wrap, '<table>changed</table>'), false);
assert.equal(writes, 1, 'unchanged table must retain its DOM');
console.log('PASS: dashboard quiet refresh, card scroll, typed multi-sort and newest-first reset');
NODE
