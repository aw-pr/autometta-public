#!/usr/bin/env bash
# web-dash-live-contract-smoke.sh: the live page's markup, read as a string in
# Node, and the server that answers with it. Offline, in a throwaway controller
# home. `fixture` prints the input the cases use, with its times set from the
# current clock so that a browser shows the same states.
set -euo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC PYTHONDONTWRITEBYTECODE=1

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for dependency in node python3 jq yq; do
  command -v "$dependency" >/dev/null 2>&1 || {
    printf 'ENV %s: required command not found (%s)\n' "${0##*/}" "$dependency" >&2
    exit 3
  }
done

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/521-web-dash-live-page.md
node - "$root" "${1:-all}" <<'JS'
'use strict';
const fs = require('fs'), os = require('os'), path = require('path'), vm = require('vm');
const http = require('http'), { spawn } = require('child_process');
const [root, only] = process.argv.slice(2);
const MINUTE = 60000, HOUR = 60 * MINUTE;
const PANELS = ['agents', 'runs', 'waiting', 'quota', 'throughput'];

function fixture(now) {
  const ago = (ms) => new Date(now - ms).toISOString().replace(/\.\d+Z$/, 'Z');
  const stage = (id, status, tokens) => ({ id, status, tokens, stage_totals: tokens ? { tokens } : null });
  const run = (...stages) => ({ id: 'run-1', started_at: ago(5 * HOUR), stages });
  const quota = {
    read_at: ago(MINUTE), data_holds: [], families: {
      claude: { family: 'claude', status: 'known', reason: null, fetched_at: ago(MINUTE), windows: [
        { key: 'weekly', label: 'Weekly', resets_at: ago(-50 * HOUR), utilization: 35 },
        { key: 'weekly-fable', label: 'Weekly (Fable)', resets_at: ago(-50 * HOUR), utilization: 62 }] },
      codex: { family: 'codex', status: 'unknown', reason: 'no tick reading', fetched_at: null, windows: [] },
    },
  };
  const hold = (state, at) => ({ state, set_at: ago(3 * HOUR), at, held_at: state === 'held' ? ago(3 * HOUR) : null, cause: null, pause_reason: null });
  const repo = (name, more) => Object.assign({
    name, halted: false, halt_reason: null, paused_until: null, paused_reason: null, operator_hold: null, current_run: null, quota,
  }, more);
  const week = (n, prep, running) => ({ week: `2026-W${n}`, starts: '2026-10-26', cards: 20, median_prep_min: prep, median_run_min: running });
  return {
    now,
    runs: { generated_at: ago(0), repos: [
      repo('wren', { operator_hold: hold('armed', null) }),
      repo('kestrel', { operator_hold: hold('scheduled', ago(-6 * HOUR)), current_run: run(
        stage('212-harbour-list', 'completed', 5300000), stage('213-buoy-names', 'completed', 1200000),
        stage('214-tide-table', 'in_progress', 2400000), stage('215-moon-phase', 'pending', 0)) }),
      repo('osprey', { paused_until: (now + 90 * MINUTE) / 1000, paused_reason: 'provider limit reached',
        current_run: run(stage('031-nest-map', 'in_progress', 700000)) }),
      repo('dunlin'),
      repo('heron', { halted: true, halt_reason: 'token cap reached',
        current_run: run(stage('077-reed-count', 'failed', 900000)) }),
      repo('plover', { operator_hold: hold('held', null) }),
    ] },
    agents: { agents: [
      { repo: 'kestrel', stage: '214-tide-table', role: 'worker', family: 'codex', identity: 'GPT-6.2 Sol <gpt-6-2-sol@local>',
        started_at: ago(72 * MINUTE), last_at: ago(4 * MINUTE), last_tool: 'exec' },
      { repo: 'kestrel', stage: '215-moon-phase', role: 'verifier', family: 'claude', identity: 'Claude Opus 5.6 <claude-opus-5-6@local>',
        started_at: ago(41 * MINUTE), last_at: ago(26 * MINUTE), last_tool: 'Bash' },
      { repo: 'osprey', stage: '031-nest-map', role: 'fixer', family: 'claude', identity: 'Claude Sonnet 5.6 <claude-sonnet-5-6@local>',
        started_at: ago(17 * MINUTE), last_at: ago(8 * MINUTE), last_tool: 'Edit' },
    ] },
    escalations: { pending: [
      { id: 'e1', repo: 'kestrel', stage: '209-lamp-room', kind: 'stalled', created: ago(23 * MINUTE), summary: 'The worker stopped answering' },
      { id: 'e2', repo: 'dunlin', stage: '118-shingle', kind: 'parked', created: ago(185 * MINUTE), summary: 'Two criteria disagree' },
    ] },
    throughput: {
      window_days: 28, cards: [],
      summary: { cards: 200, median_prep_min: null, prep_known: 0, median_run_min: 42, first_pass_pct: 81, median_run_usd: 3, prep_run_ratio: null },
      weekly: [week(44, null, 91), week(45, null, 92), week(46, null, 31), week(47, null, 32), week(48, null, 33),
        week(49, 51, 34), week(50, 52, 35), week(51, 53, 36), week(52, 54, 37), week(53, 55, 38)],
    },
  };
}

if (only === 'fixture') {
  console.log(JSON.stringify(fixture(Math.floor(Date.now() / 1000) * 1000)));
  process.exit(0);
}

const NOW = Date.parse('2026-12-31T18:00:00Z');
const input = (change) => { const value = fixture(NOW); if (change) change(value); return value; };
const repoOf = (value, name) => value.runs.repos.find((repo) => repo.name === name);

function need(condition, message) { if (!condition) throw new Error(message); }

// ---------------------------------------------------------------- the page's script

function load() {
  const touched = [], window = {}, context = { window, console };
  for (const name of ['document', 'fetch', 'setTimeout', 'setInterval', 'XMLHttpRequest', 'EventSource', 'requestAnimationFrame']) {
    const trap = { configurable: true, get() { touched.push(name); return undefined; } };
    Object.defineProperty(window, name, trap);
    Object.defineProperty(context, name, trap);
  }
  vm.runInNewContext(fs.readFileSync(path.join(root, 'dashboard/live.js'), 'utf8'), context, { filename: 'live.js' });
  return { live: window.AutomettaLive, touched };
}

function draw(value) {
  const { live } = load();
  const markup = live.html(live.model(value));
  need(typeof markup === 'string', `html returned ${typeof markup}`);
  const page = parse(markup);
  need(!/\b(NaN|undefined|null|Invalid Date)\b|\[object/.test(page.text), `a broken value is drawn: ${page.text.match(/.{0,40}(NaN|undefined|null|Invalid Date|\[object).{0,20}/)}`);
  return page;
}

// ---------------------------------------------------------------- the markup

const VOID = new Set('area base br col embed hr img input link meta source track wbr'.split(' '));
const NAMED = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', middot: '\u00b7', ndash: '\u2013', times: '\u00d7' };
const decode = (text) => text.replace(/&(#x[0-9a-f]+|#\d+|\w+);/gi, (whole, name) => name[0] !== '#' ? (NAMED[name] || whole)
  : String.fromCodePoint(/^#x/i.test(name) ? parseInt(name.slice(2), 16) : Number(name.slice(1))));

class Element {
  constructor(tag, attrs, parent) { Object.assign(this, { tag, attrs, parent, parts: [] }); }
  get all() { return this.parts.flatMap((part) => part instanceof Element ? [part, ...part.all] : []); }
  joined(gap) { return this.parts.map((part) => part instanceof Element ? gap + part.joined(gap) + gap : part).join(''); }
  get text() { return this.joined(' ').replace(/\s+/g, ' ').trim(); }
  // Words may be split across elements, with or without a space between them.
  says(words) {
    const wanted = words.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return [' ', ''].some((gap) => new RegExp(`(^|[^\\w.])${wanted}(?![\\w]|\\.\\d)`, 'i').test(this.joined(gap).replace(/\s+/g, ' ')));
  }
  counts(number) { return new RegExp(`(^|[^\\d.])${number}(?!\\d|\\.\\d)`).test(this.text); }
  find(name, value) { return this.all.filter((node) => name in node.attrs && (value === undefined || node.attrs[name] === value)); }
  one(name, value) {
    const found = this.find(name, value);
    need(found.length === 1, `expected one element with ${name}="${value}", found ${found.length}`);
    return found[0];
  }
}

function parse(markup) {
  const top = new Element('', {}, null), token = /<!--[\s\S]*?-->|<(\/?)([a-zA-Z][^\s\/>]*)((?:"[^"]*"|'[^']*'|[^>"'])*)>|[^<]+|</g;
  let at = top;
  for (const [whole, close, name, rest] of markup.matchAll(token)) {
    if (whole.startsWith('<!--')) continue;
    if (!name) { need(whole !== '<', 'a raw < that opens no tag'); at.parts.push(decode(whole)); continue; }
    const tag = name.toLowerCase();
    if (close) {
      let open = at;
      while (open && open.tag !== tag) open = open.parent;
      need(open && open !== top, `</${tag}> closes nothing`);
      at = open.parent;
      continue;
    }
    const attrs = {};
    for (const [, key, , double, single, bare] of rest.matchAll(/([^\s=>"'\/]+)(\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/g)) {
      attrs[key.toLowerCase()] = decode(double ?? single ?? bare ?? '');
    }
    const node = new Element(tag, attrs, at);
    at.parts.push(node);
    if (!VOID.has(tag) && !/\/\s*$/.test(rest)) at = node;
  }
  return top;
}

const states = (page) => page.one('data-panel', 'runs').find('data-repo').map((node) => `${node.attrs['data-repo']}=${node.attrs['data-state']}`);

function panelsStand(page) {
  const names = page.find('data-panel').map((node) => node.attrs['data-panel']);
  need(names.join() === PANELS.join(), `panels are ${names.join()}`);
  for (const node of page.find('data-panel')) {
    need(node.all.some((child) => (/^h[1-6]$/.test(child.tag) || child.attrs.role === 'heading') && child.text), `the ${node.attrs['data-panel']} panel has no heading`);
  }
}

// ---------------------------------------------------------------- the cases

const cases = {
  inert() {
    const { live, touched } = load();
    for (const name of ['model', 'html', 'start']) need(live && typeof live[name] === 'function', `AutomettaLive.${name} is not a function`);
    live.html(live.model(input()));
    need(!touched.length, `touched before start: ${touched.join()}`);
  },

  agents() {
    const panel = draw(input()).one('data-panel', 'agents');
    need(panel.find('data-agent').length === 3, `${panel.find('data-agent').length} agents are shown, expected 3`);
    for (const [hook, model, ran, last, quiet] of [
      ['kestrel/214-tide-table/worker', 'GPT-6.2 Sol', '1h 12m', '4m', false],
      ['kestrel/215-moon-phase/verifier', 'Claude Opus 5.6', '41m', '26m', true],
      ['osprey/031-nest-map/fixer', 'Claude Sonnet 5.6', '17m', '8m', false]]) {
      const row = panel.one('data-agent', hook);
      for (const words of [...hook.split('/'), model, ran, last]) need(row.says(words), `${hook} does not say ${words}: ${row.text}`);
      need(!row.text.includes('@local'), `${hook} shows the address`);
      need((row.attrs['data-quiet'] === 'true') === quiet && row.says('quiet') === quiet, `${hook}: quiet should be ${quiet}, in data-quiet and in words: ${row.text}`);
    }
    for (const [ms, quiet] of [[10 * MINUTE - 1000, false], [10 * MINUTE, true]]) {
      const row = draw(input((value) => { value.agents.agents[0].last_at = new Date(NOW - ms).toISOString(); })).one('data-agent', 'kestrel/214-tide-table/worker');
      need((row.attrs['data-quiet'] === 'true') === quiet, `last active ${ms / 1000}s ago: data-quiet is ${row.attrs['data-quiet']}`);
    }
    const none = draw(input((value) => { value.agents.agents = []; })).one('data-panel', 'agents');
    need(none.says('No agents running') && !none.find('data-agent').length, `with no agents: ${none.text}`);
    need(!panel.says('No agents running'), 'the empty sentence is shown beside agents');
  },

  runs() {
    const page = draw(input()), panel = page.one('data-panel', 'runs');
    need(states(page).join(' ') === 'heron=halted plover=held osprey=paused kestrel=running dunlin=idle wren=idle', `states and order: ${states(page).join(' ')}`);
    for (const node of panel.find('data-repo')) {
      need(node.says(node.attrs['data-repo']) && node.says(node.attrs['data-state']), `a repo without its name and state in words: ${node.text}`);
    }
    need(panel.one('data-repo', 'heron').says('token cap reached'), 'the halt reason is not shown');
    const paused = panel.one('data-repo', 'osprey');
    need(paused.says('provider limit reached'), 'the pause reason is not shown');
    const later = draw(input((value) => { repoOf(value, 'osprey').paused_until += 7200; })).one('data-panel', 'runs').one('data-repo', 'osprey');
    need(later.text !== paused.text, `when the pause ends is not shown: ${paused.text}`);
    const running = panel.one('data-repo', 'kestrel');
    need(running.says('2 of 4 done'), `no count of stages done: ${running.text}`);
    need(running.find('data-stage').length === 4, 'not every stage of the run is shown');
    for (const [id, status, tokens] of [['212-harbour-list', 'completed', /5\.3\s?M|5,?300,?000/i], ['213-buoy-names', 'completed', /1\.2\s?M|1,?200,?000/i],
      ['214-tide-table', 'in_progress', /2\.4\s?M|2,?400,?000/i], ['215-moon-phase', 'pending', /./]]) {
      const row = running.one('data-stage', id);
      need(row.attrs['data-status'] === status && row.says(id), `${id}: status ${row.attrs['data-status']}, text ${row.text}`);
      need(tokens.test(row.text), `${id} does not show its tokens: ${row.text}`);
    }
    const working = (name) => (value) => { value.agents.agents[0].repo = name; };
    for (const [why, change, want] of [
      ['halted with an agent running', working('heron'), 'heron=halted'],
      ['held with an agent running', working('plover'), 'plover=held'],
      ['an agent and no run', working('wren'), 'wren=running'],
      ['a run and no agent', (value) => { value.agents.agents = []; }, 'kestrel=running'],
      ['a finished run and no agent', (value) => { value.agents.agents = []; repoOf(value, 'kestrel').current_run.stages.length = 2; }, 'kestrel=idle'],
      ['a pause that has ended', (value) => { repoOf(value, 'osprey').paused_until = NOW / 1000 - 60; }, 'osprey=running'],
      ['a scheduled hold that is due', (value) => { repoOf(value, 'kestrel').operator_hold.at = '2026-12-31T17:59:00Z'; }, 'kestrel=held']]) {
      const got = states(draw(input(change)));
      need(got.includes(want), `${why}: expected ${want}, got ${got.join(' ')}`);
    }
  },

  waiting() {
    const panel = draw(input()).one('data-panel', 'waiting'), alerts = panel.find('data-alert');
    const levels = alerts.map((node) => node.attrs['data-alert']).join(' ');
    need(levels === 'critical warning warning warning warning', `alerts are: ${levels}`);
    need(alerts[0].says('heron'), `the critical alert does not name the halted repo: ${alerts[0].text}`);
    for (const words of [['kestrel', '209-lamp-room', 'stalled', 'The worker stopped answering', '23m'],
      ['dunlin', '118-shingle', 'parked', 'Two criteria disagree', '3h 5m'], ['plover'], ['osprey']]) {
      need(alerts.slice(1).filter((node) => words.every((word) => node.says(word))).length === 1, `not one warning saying ${words.join(', ')}: ${panel.text}`);
    }
    need(!panel.says('Nothing is waiting for you'), 'the empty sentence is shown beside alerts');
    const none = draw(input((value) => { value.escalations.pending = []; value.runs.repos = value.runs.repos.filter((repo) => ['wren', 'kestrel', 'dunlin'].includes(repo.name)); })).one('data-panel', 'waiting');
    need(none.says('Nothing is waiting for you') && !none.find('data-alert').length, `with nothing waiting: ${none.text}`);
  },

  quota() {
    const panel = draw(input()).one('data-panel', 'quota');
    const hooks = panel.find('data-quota').map((node) => node.attrs['data-quota']).sort().join(' ');
    need(hooks === 'claude/weekly claude/weekly-fable codex', `quota elements: ${hooks}`);
    const later = draw(input((value) => { for (const row of value.runs.repos[0].quota.families.claude.windows) row.resets_at = '2027-01-06T01:48:27Z'; }));
    for (const [hook, label, used] of [['claude/weekly', 'Weekly', /\b35\s?%/], ['claude/weekly-fable', 'Weekly (Fable)', /\b62\s?%/]]) {
      const row = panel.one('data-quota', hook);
      need(row.text.includes(label) && used.test(row.text), `${hook}: ${row.text}`);
      need(later.one('data-quota', hook).text !== row.text, `${hook} does not show when it resets: ${row.text}`);
    }
    const unknown = panel.one('data-quota', 'codex');
    need(unknown.attrs['data-state'] === 'unknown' && unknown.says('not known'), `the unknown family: ${unknown.text}`);
    const drawn = [unknown, ...unknown.all].flatMap((node) => [node.text, ...Object.values(node.attrs)]).join(' ');
    need(!/(^|[^\d.])0(\.0+)?\s?%/.test(drawn), `an unknown reading is drawn as zero: ${drawn}`);
  },

  throughput() {
    const panel = draw(input()).one('data-panel', 'throughput');
    const figures = panel.find('data-figure').map((node) => node.attrs['data-figure']).sort().join(' ');
    need(figures === 'first_pass_pct median_prep_min median_run_min', `figures: ${figures}`);
    const missing = panel.one('data-figure', 'median_prep_min');
    need(missing.says('not recorded') && !/\d/.test(missing.text), `a figure nobody recorded: ${missing.text}`);
    need(panel.one('data-figure', 'median_run_min').counts(42) && /\b81\s?%/.test(panel.one('data-figure', 'first_pass_pct').text), `the figures: ${panel.text}`);
    const chart = panel.all.find((node) => node.tag === 'svg' && node.find('data-week').length);
    need(chart, 'no svg in the panel holds the weeks');
    const weeks = panel.find('data-week').map((node) => node.attrs['data-week']).join(' ');
    need(weeks === [46, 47, 48, 49, 50, 51, 52, 53].map((n) => `2026-W${n}`).join(' '), `weeks drawn: ${weeks}`);
    const known = chart.one('data-week', '2026-W50'), unrecorded = chart.one('data-week', '2026-W46');
    need(known.counts(52) && known.counts(35), `2026-W50 does not say its two figures: ${known.text}`);
    need(unrecorded.says('not recorded') && unrecorded.counts(31), `2026-W46 does not say that preparation was not recorded: ${unrecorded.text}`);
    need(panel.find('href', 'throughput.html').length, 'no link to throughput.html');
  },

  escaped() {
    const hostile = (n) => `'"><script>alert(${n})</script><img src=x onerror=alert(${n})><svg onload=alert(${n})>`;
    const shown = { 1: 'escalation summary', 2: 'stage id', 3: 'repo name', 4: 'halt reason', 5: 'pause reason', 6: 'escalation stage', 7: 'escalation kind', 8: 'quota label', 9: 'agent stage' };
    const page = draw(input((value) => {
      const [first, second] = value.escalations.pending, [agent, other] = value.agents.agents;
      first.summary = hostile(1); second.stage = hostile(6); second.kind = hostile(7);
      repoOf(value, 'kestrel').current_run.stages[0].id = hostile(2);
      repoOf(value, 'heron').halt_reason = hostile(4);
      repoOf(value, 'osprey').paused_reason = hostile(5);
      value.runs.repos[0].quota.families.claude.windows[0].label = hostile(8);
      repoOf(value, 'dunlin').name = hostile(3);
      agent.stage = hostile(9); agent.last_tool = hostile(10);
      other.identity = `Rogue ${hostile(11)} <rogue@local>`; other.role = hostile(12);
      value.throughput.weekly[9].week = hostile(13);
    }));
    for (const node of page.all) {
      need(!['script', 'img', 'iframe'].includes(node.tag), `the answers put a <${node.tag}> in the page: ${JSON.stringify(node.attrs)}`);
      const handler = Object.keys(node.attrs).find((name) => name.startsWith('on'));
      need(!handler, `the answers put ${handler}=${node.attrs[handler]} on a <${node.tag}>`);
    }
    for (const [n, field] of Object.entries(shown)) need(page.text.includes(hostile(n)), `the ${field} is not shown as text`);
    need(page.one('data-panel', 'agents').says('Rogue'), 'the model name is not shown as text');
  },

  empty() {
    const page = draw({ runs: null, agents: null, escalations: null, throughput: null, now: NOW });
    panelsStand(page);
    need(page.one('data-panel', 'agents').says('No agents running'), 'no agents sentence');
    need(page.one('data-panel', 'waiting').says('Nothing is waiting for you'), 'no waiting sentence');
  },

  problem() {
    const failing = (heard) => draw(Object.assign(input(), { error: 'Failed to fetch', heard_at: heard }));
    const page = failing(NOW - 7 * MINUTE), problem = page.find('data-problem');
    need(problem.length === 1 && problem[0].says('did not answer'), `with an error: ${problem.map((node) => node.text)}`);
    need(failing(NOW - 95 * MINUTE).find('data-problem')[0].text !== problem[0].text, `when the page last heard is not shown: ${problem[0].text}`);
    panelsStand(page);
    need(states(page).length === 6 && page.find('data-agent').length === 3, 'the panels lost their contents');
    need(!draw(input()).find('data-problem').length, 'a problem is shown when there is none');
  },

  async served() {
    const home = fs.mkdtempSync(path.join(os.tmpdir(), 'web-dash-live.')), controller = path.join(home, 'controller');
    for (const folder of ['subscribers', 'escalations/pending']) fs.mkdirSync(path.join(controller, folder), { recursive: true });
    fs.writeFileSync(path.join(controller, 'config.yaml'), 'version: 1\n');
    const server = spawn('bash', [path.join(root, 'scripts/web-dash.sh'), '--port', '0'], { cwd: home, detached: true, stdio: ['ignore', 'pipe', 'pipe'],
      env: { PATH: process.env.PATH, HOME: home, AUTOMETTA_HOME: controller, PHAT_CONTROLLER_HOME: controller, LC_ALL: 'C', TZ: 'UTC', PYTHONDONTWRITEBYTECODE: '1', AUTOMETTA_HEAVY_SLOT: 'off' } });
    try {
      const port = await new Promise((resolve, reject) => {
        let said = '';
        const late = setTimeout(() => reject(new Error(`the server never said where it serves: ${said}`)), 60000);
        const hear = (chunk) => { said += chunk; const line = said.match(/^Serving http:\/\/127\.0\.0\.1:(\d+)\/$/m); if (line) { clearTimeout(late); resolve(Number(line[1])); } };
        server.stdout.on('data', hear); server.stderr.on('data', hear);
        server.on('error', reject);
        server.on('exit', (code) => { clearTimeout(late); reject(new Error(`the server exited ${code}: ${said}`)); });
      });
      const get = (address) => new Promise((resolve, reject) => {
        http.get({ host: '127.0.0.1', port, path: address, agent: false, timeout: 30000 }, (response) => {
          let body = ''; response.on('data', (chunk) => { body += chunk; }).on('end', () => resolve({ status: response.statusCode, body }));
        }).on('error', reject);
      });
      for (const [address, marker] of [['/', 'live.js'], ['/live.js', 'AutomettaLive'], ['/live.css', '{'], ['/index.html', 'dashboard.js']]) {
        const { status, body } = await get(address);
        need(status === 200 && body.includes(marker), `GET ${address}: status ${status}, ${body.includes(marker) ? 'with' : 'without'} ${marker}`);
      }
    } finally {
      try { process.kill(-server.pid, 'SIGKILL'); } catch (error) { if (error.code !== 'ESRCH') throw error; }
      fs.rmSync(home, { recursive: true, force: true });
    }
    const [script, html, css] = ['js', 'html', 'css'].map((kind) => fs.readFileSync(path.join(root, `dashboard/live.${kind}`), 'utf8'));
    for (const address of ['runs', 'agents', 'escalations', 'throughput']) need(script.includes(`/api/${address}`), `live.js does not name /api/${address}`);
    for (const heavy of ['api/fleet', 'data.json']) need(!script.includes(heavy), `live.js names ${heavy}`);
    need(!/https?:\/\//.test(html + css), 'the page names an address on the network');
    const scripts = [...html.matchAll(/<script\b[^>]*\bsrc\s*=\s*["']?([^"'\s>]+)/gi)].map((match) => match[1].replace(/^\.?\//, ''));
    need(scripts.join() === 'live.js', `live.html loads ${scripts.join()}`);
    for (const link of ['index.html', 'throughput.html']) need(new RegExp(`href\\s*=\\s*["']?/?${link}`).test(html), `live.html has no link to ${link}`);
  },
};

(async () => {
  let failed = false;
  if (only !== 'all' && !cases[only]) { console.error(`unknown case ${only}`); process.exit(2); }
  for (const [name, run] of Object.entries(cases)) {
    if (only !== 'all' && only !== name) continue;
    try { await run(); console.log(`PASS ${name}`); } catch (error) {
      failed = true;
      console.error(`FAIL: 521-web-dash-live-page: ${name}: ${error.message}`);
    }
  }
  process.exit(failed ? 1 : 0);
})();
JS
# AUTOMETTA-CONTRACT-END
