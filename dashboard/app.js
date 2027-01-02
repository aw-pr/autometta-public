(() => {
"use strict";
const DAY = 864e5, POLL_MS = 30000, isFile = location.protocol === "file:";
let D = null, NOW = 0;
const PHASES = [["prep","Preparation"],["queue_wait","Queue wait"],["worker","Worker"],["verifier","Verifier"],["fixer","Fixer"],["referee","Referee"],["between","Between phases"]];
const WAITING = new Set(["queue_wait","between"]);
const RUN = ["worker","verifier","fixer","referee"];
const TABS = [["flow","Flow"],["now","Now"],["cards","Cards"],["spend","Spend"]];
const STATUS = { in_progress:["Running","run"], pending:["Queued","warn"], completed:["Landed","ok"], verifier_failed:["Failed","bad"], failed:["Failed","bad"], superseded:["Superseded",""], unqueued:["Unqueued",""] };
const S = Object.assign({ tab:"flow", repos:[], range:30, measure:"card", waiting:false, q:"", status:"recent", limit:30, sort:null, by:"day", unit:"usd" },
  JSON.parse(decodeURIComponent(location.hash.slice(1)) || "{}"));
const $ = id => document.getElementById(id);
const esc = s => String(s ?? "").replace(/[&<>"]/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]));
const fmt = (v, d = 0) => v == null || isNaN(v) ? "–" : v.toLocaleString("en-GB", { maximumFractionDigits: d, minimumFractionDigits: d });
const mins = s => s == null ? "–" : s < 600 ? fmt(s / 60, 1) + " min" : s < 5400 ? fmt(s / 60) + " min" : fmt(s / 3600, 1) + " h";
const tok = v => v == null ? "–" : v >= 1e9 ? fmt(v / 1e9, 2) + "B" : v >= 1e6 ? fmt(v / 1e6, 1) + "M" : v >= 1e3 ? fmt(v / 1e3) + "k" : String(v);
const usd = v => v == null ? "–" : "$" + fmt(v, v < 100 ? 2 : 0);
const ago = t => { if (!t) return "–"; const m = Math.max(0, (NOW - Date.parse(t)) / 6e4); return m < 60 ? fmt(m) + "m" : m < 2880 ? fmt(m / 60) + "h" : fmt(m / 1440) + "d"; };
const median = a => { if (!a.length) return null; const s = [...a].sort((x, y) => x - y), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const sum = a => a.reduce((x, y) => x + (y || 0), 0);
const inRepos = r => !S.repos.length || S.repos.includes(r);
const since = days => days ? NOW - days * DAY : 0;
const dayKey = t => new Date(t).toISOString().slice(0, 10);
const weekKey = t => { const d = new Date(t); d.setUTCDate(d.getUTCDate() - (d.getUTCDay() + 6) % 7); return d.toISOString().slice(0, 10); };
const save = () => history.replaceState(null, "", "#" + encodeURIComponent(JSON.stringify(S)));
const col = k => `var(--${k})`;
const status = s => STATUS[s.status] || [s.status, ""];

/* ---------- the payload, cut down to what the page draws ---------- */
const seat = identity => (identity || "").replace(/\s*<.*/, "") || null;
function shape(raw, live) {
  const stages = [], repos = [], agents = [];
  let quota = null;
  for (const r of raw.repos || []) {
    const q = r.quota || {};
    if (q.families && (!quota || (q.read_at || "") > (quota.read_at || ""))) quota = q;
    repos.push(Object.assign({}, r, { stages: (r.stages || []).length, unqueued: (r.unqueued_cards || []).length }));
    for (const a of r.active_agents || []) agents.push({ repo: r.name, role: a.role, identity: a.identity, stage: a.stage_id, started_at: a.started_at,
      last_at: a.transcript_activity_last_at, last_tool: a.transcript_activity_last_tool, tokens: a.live_total_tokens });
    for (const s of r.stages || []) {
      const t = s.stage_totals || {}, a = s.attempts_ledger || {};
      stages.push({ repo: r.name, id: s.id, status: s.status, worker: seat(s.worker), verifier: seat(s.verifier), queued: s.queued_at, start: s.started_at,
        end: s.completed_at, tokens: t.tokens ?? s.tokens, usd: t.cost_usd_est, by_role: t.by_role, attempts: a.attempts, fix: a.fixer_rounds, verdict: s.verifier_overall });
    }
    for (const s of r.unqueued_cards || []) stages.push({ repo: r.name, id: s.id, status: "unqueued", worker: seat(s.worker), verifier: seat(s.verifier), modified: s.card_modified_at });
  }
  const t = raw.throughput || {};
  return { generated_at: raw.generated_at, repos, stages, quota, agents: live.agents || agents, escalations: live.escalations ?? raw.escalations ?? null,
    cards: t.cards || [], receipts: t.receipts || [], weekly: t.weekly || [], verifiers: t.verifiers || [], routes: t.routes || [], throughput_error: t.state_error, spend_today: raw.spend || {} };
}

/* ---------- shared pieces ---------- */
function seg(options, value, attr) {
  return options.map(([v, l]) => `<button type="button" data-${attr}="${v}" aria-pressed="${String(v) === String(value)}">${l}</button>`).join("");
}
function spark(values, colour, w = 84, h = 26) {
  const v = values.map(x => x ?? null), known = v.filter(x => x != null);
  if (known.length < 2) return "";
  const max = Math.max(...known), min = Math.min(...known), span = max - min || 1;
  const pts = v.map((y, i) => y == null ? null : [2 + i * (w - 4) / (v.length - 1), h - 3 - (y - min) / span * (h - 6)]).filter(Boolean);
  const last = pts[pts.length - 1];
  return `<svg width="${w}" height="${h}"><polyline fill="none" stroke="${colour}" stroke-width="1.5" points="${pts.map(p => p.join(",")).join(" ")}"/><circle cx="${last[0]}" cy="${last[1]}" r="2.5" fill="${colour}"/></svg>`;
}
function axis(max) {
  const raw = max / 4, mag = 10 ** Math.floor(Math.log10(raw || 1)), step = [1, 2, 2.5, 5, 10].map(m => m * mag).find(s => s >= raw) || 1;
  const top = Math.ceil(max / step) * step || 1, ticks = [];
  for (let t = 0; t <= top + 1e-9; t += step) ticks.push(t);
  return { top, ticks };
}
function xLabel(key, unit) { const d = new Date(key + "T00:00Z"); return d.getUTCDate() + (unit === "week" || d.getUTCDate() === 1 ? " " + d.toLocaleString("en-GB", { month: "short", timeZone: "UTC" }) : ""); }
/* Stacked columns over time. series: [{key,label}], rows: [{key, values:{}, tip}] */
function columns(host, rows, series, o) {
  const W = host.clientWidth || 900, H = o.h || 240, L = 46, B = 22, T = 8, pw = W - L - 8, ph = H - T - B;
  const totals = rows.map(r => sum(series.map(s => r.values[s.key])));
  const ax = o.top ? { top: o.top, ticks: [0, 25, 50, 75, 100] } : axis(Math.max(...totals, 0));
  const bw = pw / rows.length, w = Math.max(3, Math.min(34, bw - 3)), every = Math.ceil(rows.length / (pw / 46));
  let out = `<svg width="${W}" height="${H}" role="img" aria-label="${esc(o.label)}">`;
  for (const t of ax.ticks) { const y = T + ph - t / ax.top * ph; out += `<line class="gridline" x1="${L}" x2="${W - 8}" y1="${y}" y2="${y}"/><text x="${L - 6}" y="${y + 4}" text-anchor="end">${o.tick(t)}</text>`; }
  rows.forEach((r, i) => {
    const x = L + i * bw + (bw - w) / 2; let y = T + ph;
    for (const s of series) {
      const v = r.values[s.key] || 0, h = v / ax.top * ph; if (h <= 0) continue;
      y -= h;
      out += `<rect x="${x}" y="${y + (h > 2 ? 1 : 0)}" width="${w}" height="${Math.max(h - (h > 2 ? 1 : 0), 1)}" rx="1.5" fill="${s.colour || col(s.key)}" data-tip="${esc(r.tip + "\n" + s.label + ": " + o.tick(v))}"/>`;
    }
    if (!totals[i]) out += `<rect x="${x}" y="${T}" width="${w}" height="${ph}" fill="transparent" data-tip="${esc(r.tip)}"/>`;
    if (i % every === 0) out += `<text x="${x + w / 2}" y="${H - 6}" text-anchor="middle">${xLabel(r.key, o.unit)}</text>`;
  });
  host.innerHTML = out + "</svg>";
}
/* Lines on one shared axis. series: [{key,label,colour}] */
function lines(host, rows, series, o) {
  const W = host.clientWidth || 600, H = o.h || 180, L = 40, R = 54, B = 22, T = 8, pw = W - L - R, ph = H - T - B;
  const all = rows.flatMap(r => series.map(s => r.values[s.key])).filter(v => v != null);
  const ax = o.top ? { top: o.top, ticks: [0, 25, 50, 75, 100] } : axis(Math.max(...all, 0));
  const X = i => L + (rows.length > 1 ? i * pw / (rows.length - 1) : pw / 2), Y = v => T + ph - v / ax.top * ph;
  const every = Math.ceil(rows.length / (pw / 46));
  let out = `<svg width="${W}" height="${H}" role="img" aria-label="${esc(o.label)}">`;
  for (const t of ax.ticks) out += `<line class="gridline" x1="${L}" x2="${W - R}" y1="${Y(t)}" y2="${Y(t)}"/><text x="${L - 6}" y="${Y(t) + 4}" text-anchor="end">${o.tick(t)}</text>`;
  rows.forEach((r, i) => { if (i % every === 0) out += `<text x="${X(i)}" y="${H - 6}" text-anchor="middle">${xLabel(r.key, o.unit)}</text>`; });
  const ends = [];
  for (const s of series) {
    const pts = rows.map((r, i) => r.values[s.key] == null ? null : [X(i), Y(r.values[s.key]), r]).filter(Boolean);
    if (!pts.length) continue;
    out += `<polyline fill="none" stroke="${s.colour}" stroke-width="2" stroke-linejoin="round" points="${pts.map(p => p[0] + "," + p[1]).join(" ")}"/>`;
    for (const p of pts) out += `<circle cx="${p[0]}" cy="${p[1]}" r="7" fill="transparent" data-tip="${esc(p[2].tip + "\n" + s.label + ": " + o.tick(p[2].values[s.key]))}"/>`;
    const e = pts[pts.length - 1]; out += `<circle cx="${e[0]}" cy="${e[1]}" r="3" fill="${s.colour}"/>`;
    ends.push([e[1], o.tick(e[2].values[s.key])]);
  }
  ends.sort((a, b) => a[0] - b[0]).forEach((e, i, a) => { if (i && e[0] - a[i - 1][0] < 12) e[0] = a[i - 1][0] + 12; out += `<text class="val" x="${W - R + 8}" y="${e[0] + 4}">${e[1]}</text>`; });
  host.innerHTML = out + "</svg>";
}
function legend(items) { return `<div class="legend">${items.map(([k, l, c]) => `<span><i style="background:${c || col(k)}"></i>${l}</span>`).join("")}</div>`; }
function phaseBar(card) {
  const P = PHASES.filter(([k]) => S.waiting || !WAITING.has(k)), total = sum(P.map(([k]) => card[k + "_s"]));
  if (!total) return "";
  const tip = P.filter(([k]) => card[k + "_s"]).map(([k, l]) => l + ": " + mins(card[k + "_s"])).join("\n");
  return `<div class="bar" data-tip="${esc(tip)}">${P.map(([k]) => card[k + "_s"] ? `<i style="width:${card[k + "_s"] / total * 100}%;background:${col(k)}"></i>` : "").join("")}</div>`;
}

/* ---------- header ---------- */
function header() {
  $("nav").innerHTML = TABS.map(([k, l]) => `<a href="#" data-tab="${k}" ${S.tab === k ? 'aria-current="page"' : ""}>${l}</a>`).join("");
  $("range").innerHTML = seg([[7, "7d"], [30, "30d"], [90, "90d"], [0, "All"]], S.range, "range");
  const st = D.stages, running = (D.agents || []).length, queued = st.filter(s => s.status === "pending").length, waiting = D.escalations ? D.escalations.length : null;
  const q = Object.values(D.quota?.families || {}).map(f => { const w = f.windows?.[0]; return w ? `${f.family[0].toUpperCase() + f.family.slice(1)} <b>${fmt(w.utilization)}%</b>` : ""; }).join(" · ");
  $("pulse").innerHTML = `<span><i class="dot ${running ? "run" : ""}"></i><b>${running}</b> running</span><span><b>${queued}</b> queued</span><span><i class="dot ${waiting ? "warn" : ""}"></i><b>${waiting ?? "?"}</b> waiting on you</span><span>${q}</span><span><span id="fresh"></span>`;
  const label = !S.repos.length ? `All repos (${D.repos.length})` : S.repos.length === 1 ? S.repos[0] : S.repos.length + " repos";
  $("pick").firstElementChild ? $("pick").firstElementChild.textContent = label + " ▾" : $("pick").innerHTML = `<button type="button" id="pick-open">${label} ▾</button>`;
}
function picker() {
  const counts = {}; for (const c of D.cards) counts[c.repo] = (counts[c.repo] || 0) + 1;
  const repos = [...D.repos].sort((a, b) => (counts[b.name] || 0) - (counts[a.name] || 0) || a.name.localeCompare(b.name));
  const pop = document.createElement("div"); pop.className = "pop"; pop.id = "pop";
  const draw = f => pop.querySelector("#pop-list").innerHTML = `<div class="row" data-all><span><b>All repos</b></span></div>` + repos.filter(r => r.name.includes(f)).map(r =>
    `<label class="row"><input type="checkbox" value="${r.name}" ${S.repos.includes(r.name) ? "checked" : ""}><i class="dot ${r.light || ""}"></i><span>${r.name}</span><small>${counts[r.name] || 0}</small><button class="only" data-only="${r.name}">only</button></label>`).join("");
  pop.innerHTML = `<input type="search" placeholder="Find a repo" autofocus><div id="pop-list"></div>`; draw("");
  pop.querySelector("input").oninput = e => draw(e.target.value.toLowerCase());
  pop.onclick = e => {
    if (e.target.dataset.only) { e.preventDefault(); S.repos = [e.target.dataset.only]; closePop(); render(); }
    else if (e.target.closest("[data-all]")) { S.repos = []; closePop(); render(); }
  };
  pop.onchange = e => { if (e.target.type !== "checkbox") return; S.repos = [...pop.querySelectorAll("input:checked")].map(i => i.value); render(); };
  $("pick").appendChild(pop);
}
const closePop = () => $("pop")?.remove();

/* ---------- Flow ---------- */
function stats(cards) {
  const judged = cards.filter(c => c.first_verdict === "pass" || c.first_verdict === "fail");
  const run = c => sum(RUN.map(k => c[k + "_s"])), cost = c => sum(RUN.map(k => c[k + "_usd"]));
  return { n: cards.length, first: judged.length ? judged.filter(c => c.first_verdict === "pass").length / judged.length * 100 : null,
    fix: cards.length ? cards.filter(c => c.fix_rounds > 0).length / cards.length * 100 : null,
    referee: cards.length ? cards.filter(c => c.referee_s > 0).length / cards.length * 100 : null,
    run: median(cards.map(run)) / 60 || null, prep: median(cards.filter(c => c.prep_s != null).map(c => c.prep_s)) / 60 || null,
    prepKnown: cards.filter(c => c.prep_s != null).length, cost: median(cards.map(cost)) };
}
function flow(main) {
  const days = S.range && S.range <= 30 ? S.range : 30, from = since(days);
  const all = D.cards.filter(c => inRepos(c.repo)), cards = all.filter(c => Date.parse(c.first_dispatch) >= from);
  const prev = days === 7 ? all.filter(c => { const t = Date.parse(c.first_dispatch); return t >= from - 7 * DAY && t < from; }) : null;
  const keys = []; for (let t = from + DAY; t <= NOW + DAY - 1; t += DAY) keys.push(dayKey(Math.min(t, NOW)));
  const uniq = [...new Set(keys)], by = Object.fromEntries(uniq.map(k => [k, []]));
  for (const c of cards) by[dayKey(Date.parse(c.first_dispatch))]?.push(c);
  const buckets = uniq.map(k => ({ key: k, cards: by[k], s: stats(by[k]) }));
  const now = stats(cards), was = prev && stats(prev);
  const kpi = (l, v, f, key, goodUp, sub) => {
    let d = sub || "";
    if (was && was[key] != null && now[key] != null) { const diff = now[key] - was[key], better = goodUp ? diff > 0 : diff < 0; d = `<span class="${Math.abs(diff) < 1e-9 ? "" : better ? "up" : "down"}">${diff > 0 ? "▲" : "▼"} ${f(Math.abs(diff))}</span> vs previous 7d` + (sub ? " · " + sub : ""); }
    return `<div class="kpi"><div class="l">${l}</div><div class="v">${v == null ? "–" : f(v)}</div>${spark(buckets.map(b => b.s[key]), "var(--brand-soft)")}<div class="d">${d || "&nbsp;"}</div></div>`;
  };
  const pct = v => fmt(v) + "%", m1 = v => fmt(v, v < 10 ? 1 : 0) + " min";
  const shown = PHASES.filter(([k]) => S.waiting || !WAITING.has(k)).map(([key, label]) => ({ key, label }));
  // Past 30 days the payload keeps weekly sums per repo in place of the cards themselves.
  const long = (!S.range || S.range > 30) && D.weekly.some(w => w.by_repo), unit = long ? "week" : "day";
  const weeks = D.weekly.map(w => {
    const rows = (w.by_repo || []).filter(r => inRepos(r.repo)), add = k => sum(rows.map(r => r[k]));
    const phase = k => ({ secs: sum(rows.map(r => r.phase_hours[k])) * 3600, known: sum(rows.map(r => r.phase_known[k])) });
    const n = add("cards"), judged = add("judged"), share = (part, whole) => whole ? part / whole * 100 : null;
    return { key: w.starts, n, phase, usd: k => k === "prep" ? sum(receiptsIn(Date.parse(w.starts), Date.parse(w.starts) + 7 * DAY).map(carding)) : sum(rows.map(r => (r.phase_usd || {})[k])), tip: `week of ${w.starts} · ${n} cards`, s: { first: share(add("first_pass"), judged), fix: share(add("fix_loops"), n), referee: share(add("referees"), n) } };
  });
  const spans = long ? weeks : buckets.map(b => ({ key: b.key, n: b.cards.length, s: b.s, usd: k => k === "prep" ? sum(receiptsIn(Date.parse(b.key), Date.parse(b.key) + DAY).map(carding)) : sum(b.cards.map(c => c[k + "_usd"])), tip: `${b.key} · ${b.cards.length} cards`,
    phase: k => { const known = b.cards.filter(c => c[k + "_s"] != null); return { secs: sum(known.map(c => c[k + "_s"])), known: known.length }; } }));
  const phaseRows = spans.map(b => {
    const parts = Object.fromEntries(shown.map(s => [s.key, b.phase(s.key)])), total = sum(shown.map(s => parts[s.key].secs)), values = {};
    for (const s of shown) {
      const { secs, known } = parts[s.key];
      values[s.key] = S.measure === "cost" ? (s.key === "prep" || RUN.includes(s.key) ? b.usd(s.key) : 0) : S.measure === "card" ? (known ? secs / known / 60 : 0) : S.measure === "hours" ? secs / 3600 : total ? secs / total * 100 : 0;
    }
    return { key: b.key, values, tip: b.tip };
  });
  const tick = S.measure === "cost" ? usd : S.measure === "card" ? v => fmt(v, v < 10 && v % 1 ? 1 : 0) + " min" : S.measure === "hours" ? v => fmt(v, v < 10 && v % 1 ? 1 : 0) + " h" : v => fmt(v) + "%";
  const totalSecs = sum(PHASES.map(([k]) => sum(cards.map(c => c[k + "_s"]))));
  const table = PHASES.map(([k, l]) => {
    const known = cards.filter(c => c[k + "_s"] != null), hit = known.filter(c => c[k + "_s"] > 0), secs = sum(known.map(c => c[k + "_s"]));
    const series = buckets.map(b => { const h = b.cards.filter(c => c[k + "_s"] > 0); return h.length ? median(h.map(c => c[k + "_s"])) / 60 : null; });
    return `<tr><td><i class="dot" style="background:${col(k)};border-radius:2px"></i>${l}</td><td class="n">${known.length ? fmt(hit.length / known.length * 100) + "%" : "–"}</td><td class="n">${hit.length ? mins(median(hit.map(c => c[k + "_s"]))) : "–"}</td><td class="n">${fmt(secs / 3600, 1)} h</td><td class="n muted">${totalSecs ? fmt(secs / totalSecs * 100) + "%" : "–"}</td><td>${spark(series, col(k), 120, 22)}</td><td class="faint">${known.length < cards.length ? `recorded for ${known.length} of ${cards.length}` : ""}</td></tr>`;
  }).join("");
  const wk = weeks.map(w => ({ key: w.key, values: { cards: w.n }, tip: w.tip }));
  const recent = [...cards].sort((a, b) => b.first_dispatch.localeCompare(a.first_dispatch)).slice(0, 10);
  main.innerHTML = `
    <div class="kpis" style="margin-bottom:12px">
      ${kpi("Cards dispatched", now.n, fmt, "n", true, `last ${days} days`)}
      ${kpi("First verdict PASS", now.first, pct, "first", true)}
      ${kpi("Needed a fix loop", now.fix, pct, "fix", false)}
      ${kpi("Median run", now.run, m1, "run", false, "worker to referee")}
      ${kpi("Median preparation", now.prep, m1, "prep", false, `recorded for ${now.prepKnown} of ${now.n}`)}
      ${kpi("Median cost per card", now.cost, usd, "cost", false, "list-rate estimate")}
    </div>
    ${costPills(phaseCost(S.range))}
    <div class="grid">
      <section class="panel c12"><h2>${S.measure === "cost" ? "Where the money goes" : "Where a card's time goes"}, ${unit} by ${unit} <small>${S.measure === "cost" ? "runs by first dispatch, carding by the day its receipt closed" : "by first dispatch"}${long ? "; the tiles and tables below cover the last 30 days" : ""}</small>
        <div class="seg" id="measure">${seg([["card", "Time per card"], ["cost", "Cost"], ["hours", "Total hours"], ["share", "Share"]], S.measure, "measure")}</div>
        <label><input type="checkbox" id="waiting" ${S.waiting ? "checked" : ""}> include waiting</label></h2>
        ${legend(shown.map(s => [s.key, s.label]))}<div id="phase-chart"></div></section>
      <section class="panel c7"><h2>Each phase <small>last ${days} days</small></h2>
        <table><thead><tr><th>Phase</th><th class="n" title="Share of cards that spent any time here">Cards</th><th class="n" title="Median over the cards that used the phase">Median</th><th class="n">Total</th><th class="n">Share</th><th>Median by day</th><th></th></tr></thead><tbody>${table}</tbody></table></section>
      <section class="panel c5"><h2>Outcomes by ${unit}</h2>
        ${legend([["", "First verdict PASS", "var(--verifier)"], ["", "Needed a fix loop", "var(--fixer)"], ["", "Went to a referee", "var(--referee)"]])}<div id="quality"></div></section>
      <section class="panel c7"><h2>Cards per week <small>fourteen weeks, by first dispatch</small></h2><div id="wk-cards"></div></section>
      <section class="panel c5"><h2>First verdict by verifier <small>30 days, whole fleet</small></h2>
        <table><tbody>${D.verifiers.filter(v => v.n >= 3).map(v => `<tr><td>${v.model}</td><td class="n faint">n=${v.n}</td><td style="width:45%"><div class="meter"><i style="width:${v.first_pass_pct}%;background:var(--verifier)"></i></div></td><td class="n">${fmt(v.first_pass_pct)}%</td></tr>`).join("")}</tbody></table>
        <h2 style="margin-top:14px">By preparation route</h2>
        <table><thead><tr><th>Route</th><th class="n">Cards</th><th class="n">Prep</th><th class="n">Run</th><th class="n">First PASS</th><th class="n">Fix loop</th></tr></thead><tbody>${D.routes.map(r => `<tr><td>${r.route}</td><td class="n">${r.cards}</td><td class="n">${m1(r.median_prep_min)}</td><td class="n">${m1(r.median_run_min)}</td><td class="n">${fmt(r.first_pass_pct)}%</td><td class="n">${fmt(r.fix_loop_pct)}%</td></tr>`).join("")}</tbody></table></section>
      <section class="panel c12"><h2>Latest cards <small>time in each phase</small><a href="#" data-tab="cards" style="margin-left:auto;color:var(--brand-soft);font-weight:400">All cards →</a></h2>
        <table><tbody>${recent.map(c => `<tr><td>${esc(c.stage)}</td><td class="muted">${c.repo}</td><td style="width:40%">${phaseBar(c)}</td><td class="n">${mins(sum(RUN.map(k => c[k + "_s"])))}</td><td class="n muted">${usd(sum(RUN.map(k => c[k + "_usd"])))}</td><td class="n faint">${ago(c.first_dispatch)} ago</td></tr>`).join("")}</tbody></table></section>
    </div>`;
  columns($("phase-chart"), phaseRows, shown, { label: (S.measure === "cost" ? "Cost" : "Time") + " per phase by " + unit, tick, unit, top: S.measure === "share" ? 100 : 0, h: 250 });
  lines($("quality"), spans.filter(b => b.n).map(b => ({ key: b.key, values: { first: b.s.first, fix: b.s.fix, referee: b.s.referee }, tip: b.tip })),
    [{ key: "first", label: "First verdict PASS", colour: "var(--verifier)" }, { key: "fix", label: "Needed a fix loop", colour: "var(--fixer)" }, { key: "referee", label: "Went to a referee", colour: "var(--referee)" }], { label: "Outcomes by " + unit, tick: pct, top: 100, unit, h: 236 });
  columns($("wk-cards"), wk, [{ key: "cards", label: "Cards", colour: "var(--brand)" }], { label: "Cards per week", tick: v => fmt(v), unit: "week", h: 250 });
}

/* ---------- Now ---------- */
function nowTab(main) {
  const agents = (D.agents || []).filter(a => inRepos(a.repo)), queue = D.stages.filter(s => s.status === "pending" && inRepos(s.repo));
  const esc_ = (D.escalations || []).filter(e => inRepos(e.repo));
  const fam = Object.values(D.quota?.families || {});
  const repos = D.repos.filter(r => inRepos(r.name)).sort((a, b) => (b.in_flight + b.queue_depth) - (a.in_flight + a.queue_depth) || (a.light === "green") - (b.light === "green") || a.name.localeCompare(b.name));
  const t = D.spend_today;
  main.innerHTML = `<div class="grid">
    <section class="panel c8"><h2>Running <small>${agents.length || "nothing"}</small></h2>
      ${agents.length ? `<table><tbody>${agents.map(a => `<tr><td><i class="dot run"></i>${esc(a.stage)}</td><td class="muted">${a.repo}</td><td>${a.role}</td><td class="muted">${esc(a.identity.replace(/\s*<.*/, ""))}</td><td class="n">${ago(a.started_at)}</td><td class="n muted">${a.tokens ? tok(a.tokens) : ""}</td><td class="n faint">${a.last_tool ? "last " + esc(a.last_tool) + " " + ago(a.last_at) + " ago" : ""}</td></tr>`).join("")}</tbody></table>` : ""}
      <h2 style="margin-top:14px">Queued <small>${queue.length || "nothing"}</small></h2>
      ${queue.length ? `<table><tbody>${queue.map(s => `<tr><td><i class="dot warn"></i>${esc(s.id)}</td><td class="muted">${s.repo}</td><td class="muted">${esc(s.worker)} → ${esc(s.verifier)}</td><td class="n faint">queued ${ago(s.queued)} ago</td></tr>`).join("")}</tbody></table>` : ""}
      <h2 style="margin-top:14px">Waiting on you <small>${D.escalations ? esc_.length || "nothing" : "not known: the escalations folder could not be read"}</small></h2>
      ${esc_.length ? `<table><tbody>${esc_.map(e => `<tr><td><i class="dot warn"></i>${esc(e.kind)}</td><td class="muted">${e.repo}</td><td>${esc(e.summary)}</td><td class="n faint">${ago(e.created)} ago</td></tr>`).join("")}</tbody></table>` : ""}
    </section>
    <section class="panel c4"><h2>Allowance <small>provider-reported</small></h2>
      ${fam.map(f => (f.windows || []).map(w => `<div style="margin-bottom:10px"><div style="display:flex;justify-content:space-between"><span>${f.family[0].toUpperCase() + f.family.slice(1)} · ${esc(w.label)}</span><b>${fmt(w.utilization)}%</b></div><div class="meter"><i style="width:${w.utilization}%"></i></div><div class="faint">resets ${new Date(w.resets_at).toLocaleString("en-GB", { weekday: "short", hour: "2-digit", minute: "2-digit", timeZone: "UTC" })} UTC · read ${ago(f.fetched_at)} ago</div></div>`).join("")).join("") || '<p class="muted">Not known</p>'}
      <h2 style="margin-top:14px">Today <small>UTC</small></h2>
      <table><tbody><tr><td>Tokens</td><td class="n">${tok(t.tokens_total)}</td></tr><tr><td>List-rate estimate</td><td class="n">${usd(t.cost_usd_est)}</td></tr><tr><td>Lost to failed attempts</td><td class="n">${usd(t.lost?.cost_usd_est)}</td></tr></tbody></table>
    </section>
    <section class="panel c12"><h2>Repos <small>click one to scope every page to it</small></h2>
      <table><thead><tr><th>Repo</th><th>State</th><th class="n">Running</th><th class="n">Queued</th><th class="n">Unqueued</th><th class="n">Last tick</th><th class="n">Today</th><th class="n">7 days</th></tr></thead><tbody>
      ${repos.map(r => `<tr class="click" data-repo="${r.name}"><td><i class="dot ${r.light || ""}"></i>${r.name}</td><td class="muted">${esc(r.halted ? "halted: " + r.halt_reason : r.paused_until ? "paused: " + r.paused_reason : r.light === "green" ? "" : r.light_reason)}</td><td class="n">${r.in_flight || ""}</td><td class="n">${r.queue_depth || ""}</td><td class="n muted">${r.unqueued || ""}</td><td class="n muted">${ago(r.last_tick_at)}</td><td class="n">${r.today_tokens ? tok(r.today_tokens) : ""}</td><td class="n">${r.seven_day_cost_usd_est ? usd(r.seven_day_cost_usd_est) : ""}</td></tr>`).join("")}
      </tbody></table></section></div>`;
}

// Carding and attending are orchestration chats. Their cost comes from the receipts a chat takes
// for a batch, so it belongs to a span of time and is shared over the cards dispatched in it.
const carding = r => (r.preparation_usd || 0) + (r.cold_read_usd || 0);
const receiptsIn = (from, to) => D.receipts.filter(r => inRepos(r.repo) && Date.parse(r.until) >= from && Date.parse(r.until) < to);
function phaseCost(days) {
  const long = (!days || days > 30) && D.weekly.some(w => (w.by_repo || []).some(r => r.phase_usd));
  const span = long ? days : Math.min(days || 30, 30), from = long && !days ? Date.parse(D.weekly[0].starts) : since(span);
  const receipts = receiptsIn(from, Infinity), chat = { prep: sum(receipts.map(carding)), attend: sum(receipts.map(r => r.attendance_usd)) };
  let n, by;
  if (long) {
    const rows = D.weekly.filter(w => Date.parse(w.starts) + 7 * DAY > from).flatMap(w => (w.by_repo || []).filter(r => inRepos(r.repo)));
    n = sum(rows.map(r => r.cards)); by = k => sum(rows.map(r => (r.phase_usd || {})[k]));
  } else {
    const cards = D.cards.filter(c => inRepos(c.repo) && Date.parse(c.first_dispatch) >= from);
    n = cards.length; by = k => sum(cards.map(c => c[k + "_usd"]));
  }
  return { n, by: Object.assign(chat, Object.fromEntries(RUN.map(k => [k, by(k)]))), receipts: receipts.length, unpriced: receipts.filter(r => !r.priced).length,
    span: span ? `last ${span} days` : "fourteen weeks" };
}
// Cost per day up to 30 days and per week past that, split into carding, the paid run phases and attending.
function costSpans(days) {
  const long = (!days || days > 30) && D.weekly.some(w => (w.by_repo || []).some(r => r.phase_usd));
  const chat = (from, to) => { const r = receiptsIn(from, to); return { prep: sum(r.map(carding)), attend: sum(r.map(x => x.attendance_usd)) }; };
  if (long) return { unit: "week", rows: D.weekly.filter(w => !days || Date.parse(w.starts) + 7 * DAY > since(days)).map(w => {
    const rows = (w.by_repo || []).filter(r => inRepos(r.repo)), from = Date.parse(w.starts);
    return { key: w.starts, tip: "week of " + w.starts, values: Object.assign(chat(from, from + 7 * DAY), Object.fromEntries(RUN.map(k => [k, sum(rows.map(r => (r.phase_usd || {})[k]))]))) };
  }) };
  const span = Math.min(days || 30, 30), from = since(span), cards = D.cards.filter(c => inRepos(c.repo) && Date.parse(c.first_dispatch) >= from), keys = [];
  for (let t = from + DAY; t <= NOW + DAY - 1; t += DAY) keys.push(dayKey(Math.min(t, NOW)));
  return { unit: "day", rows: [...new Set(keys)].map(key => {
    const day = cards.filter(c => dayKey(Date.parse(c.first_dispatch)) === key), t = Date.parse(key);
    return { key, tip: key, values: Object.assign(chat(t, t + DAY), Object.fromEntries(RUN.map(k => [k, sum(day.map(c => c[k + "_usd"]))]))) };
  }) };
}
const COST_SERIES = [["prep", "Carding"], ["worker", "Worker"], ["verifier", "Verifier"], ["fixer", "Fixer"], ["referee", "Referee"], ["attend", "Attending", "var(--faint)"]];
function costPills(cost) {
  const total = sum(Object.values(cost.by)), label = Object.assign(Object.fromEntries(PHASES), { prep: "Carding", attend: "Attending" });
  const pill = (k, name, v) => `<span class="pill" title="${usd(v)} in total, ${total ? fmt(v / total * 100) : 0}% of the cost">${k ? `<i style="background:${k === "attend" ? "var(--faint)" : col(k)}"></i>` : ""}${name} <b>${usd(cost.n ? v / cost.n : null)}</b><small>${total ? fmt(v / total * 100) : 0}%</small></span>`;
  const note = cost.receipts ? `carding and attending from ${cost.receipts} chat receipt${cost.receipts === 1 ? "" : "s"}${cost.unpriced ? `, ${cost.unpriced} unpriced` : ""}` : "no carding receipts in this span";
  return `<div class="pills"><span class="pill-l">Cost per card dispatched, ${cost.span}</span>${["prep", ...RUN, "attend"].map(k => pill(k, label[k], cost.by[k])).join("")}${pill("", "Everything", total)}<span class="pill-l">${note}</span></div>`;
}

/* ---------- Cards ---------- */
// Card text sits beside the payload, one file per repo, and is read when a card is opened.
const cardFiles = {};
function cardText(repo, id) {
  const file = cardFiles[repo];
  if (!file || file.stamp !== D.generated_at) {
    if (!file || !file.loading) loadCards(repo);
    return file && file.cards && typeof file.cards[id] === "string" ? file.cards[id] : "loading card...";
  }
  return file.cards && typeof file.cards[id] === "string" ? file.cards[id] : "card not read";
}
function loadCards(repo) {
  const stamp = D.generated_at, name = repo.replace(/[^A-Za-z0-9._-]/g, "_"), old = cardFiles[repo];
  const done = cards => { cardFiles[repo] = { stamp, cards }; if (S.tab === "cards" && !busy()) render(); };
  cardFiles[repo] = { loading: true, cards: old && old.cards };
  if (!isFile) { fetch(`cards/${name}.json`, { cache: "no-store" }).then(r => r.ok ? r.json() : null).then(done, () => done(null)); return; }
  const script = document.createElement("script");
  script.src = `cards/${name}.js?t=${Date.now()}`;
  script.onload = () => { script.remove(); done((window.AUTOMETTA_CARDS || {})[repo] || null); };
  script.onerror = () => { script.remove(); done(null); };
  document.head.appendChild(script);
}
const when = s => s.end || s.start || s.queued || s.modified;
function cardsTab(main) {
  const phase = Object.fromEntries(D.cards.map(c => [c.repo + "/" + c.stage, c]));
  const from = since(S.range), scope = D.stages.filter(s => inRepos(s.repo));
  const groups = { recent: s => s.status !== "unqueued" && (["pending", "in_progress"].includes(s.status) || Date.parse(when(s)) >= from),
    active: s => ["pending", "in_progress"].includes(s.status), failed: s => ["failed", "verifier_failed"].includes(s.status) && Date.parse(when(s)) >= from,
    landed: s => s.status === "completed" && Date.parse(when(s)) >= from, unqueued: s => s.status === "unqueued" };
  const words = S.q.toLowerCase().split(/\s+/).filter(Boolean);
  const match = s => words.every(w => [s.id, s.repo, s.worker, s.verifier, status(s)[0]].join(" ").toLowerCase().includes(w));
  const found = scope.filter(match), rank = s => s.status === "in_progress" ? 0 : s.status === "pending" ? 1 : 2;
  let rows = found.filter(groups[S.status]).sort((a, b) => rank(a) - rank(b) || String(when(b) || "").localeCompare(String(when(a) || "")));
  if (S.sort) { const [k, dir] = S.sort; rows.sort((a, b) => ((b[k] ?? -1) - (a[k] ?? -1)) * dir); }
  const chip = (k, l) => `<button class="chip" data-status="${k}" aria-pressed="${S.status === k}">${l}<small>${found.filter(groups[k]).length}</small></button>`;
  const arrow = k => S.sort?.[0] === k ? (S.sort[1] > 0 ? " ↓" : " ↑") : "";
  main.innerHTML = `<section class="panel"><div class="toolbar">
      <input class="search" id="q" type="search" placeholder="Search cards by name, repo, model or status" value="${esc(S.q)}">
      <div class="chips">${chip("recent", "Recent")}${chip("active", "Running and queued")}${chip("failed", "Failed")}${chip("landed", "Landed")}${chip("unqueued", "Unqueued")}</div></div>
    <table><thead><tr><th>Card</th><th>Repo</th><th>Status</th><th>Worker → verifier</th><th class="n" data-sort="attempts">Attempts${arrow("attempts")}</th><th>Time by phase</th><th class="n" data-sort="tokens">Tokens${arrow("tokens")}</th><th class="n" data-sort="usd">Est. cost${arrow("usd")}</th><th class="n">When</th></tr></thead><tbody>
    ${rows.slice(0, S.limit).map(s => { const p = phase[s.repo + "/" + s.id], [label, dot] = status(s);
      const key = s.repo + "/" + s.id, open = S.open === key;
      return `<tr class="click${open ? " open" : ""}" data-card="${esc(key)}"><td>${esc(s.id)}</td><td class="muted">${s.repo}</td><td><i class="dot ${dot}"></i>${label}${s.verdict && s.status !== "completed" ? ` <span class="faint">${s.verdict}</span>` : ""}</td><td class="muted">${esc(s.worker || "–")} → ${esc(s.verifier || "–")}</td><td class="n">${s.attempts ?? ""}${s.fix ? ` <span class="faint" title="fix rounds">+${s.fix} fix</span>` : ""}</td><td>${p ? phaseBar(p) : ""}</td><td class="n">${s.tokens ? tok(s.tokens) : ""}</td><td class="n">${s.usd ? usd(s.usd) : ""}</td><td class="n faint">${when(s) ? ago(when(s)) + " ago" : ""}</td></tr>${open ? `<tr><td colspan="9"><pre class="card-text">${esc(cardText(s.repo, s.id))}</pre></td></tr>` : ""}`; }).join("") || `<tr><td colspan="9" class="muted">No cards match.</td></tr>`}
    </tbody></table>
    ${rows.length > S.limit ? `<button class="more" id="more">Show more (${rows.length - S.limit} left)</button>` : ""}</section>`;
}

/* ---------- Spend ---------- */
function spendTab(main) {
  const from = since(S.range), rows = D.stages.filter(s => inRepos(s.repo) && s.tokens && when(s) && Date.parse(when(s)) >= from);
  const unit = ["model", "role"].includes(S.by) ? "tokens" : S.unit, val = s => unit === "usd" ? s.usd || 0 : s.tokens || 0, f = unit === "usd" ? usd : tok;
  const groups = {}; const add = (k, v) => groups[k] = (groups[k] || 0) + v;
  for (const s of rows) {
    if (S.by === "day") add(dayKey(Date.parse(when(s))), val(s));
    else if (S.by === "repo") add(s.repo, val(s));
    else for (const [role, t] of Object.entries(s.by_role || {})) add(S.by === "role" ? role : (role === "worker" ? s.worker : role === "verifier" ? s.verifier : "fixer and referee seats"), t);
  }
  const total = sum(Object.values(groups)), tusd = sum(rows.map(s => s.usd)), ttok = sum(rows.map(s => s.tokens));
  let body;
  const split = S.by === "day" && unit === "usd";
  if (S.by === "day") body = (split ? legend(COST_SERIES.map(([k, l, c]) => [k, l, c])) : "") + `<div id="spend-chart"></div>`;
  else { const list = Object.entries(groups).sort((a, b) => b[1] - a[1]), top = list.slice(0, 14), rest = sum(list.slice(14).map(x => x[1])); if (rest) top.push([`${list.length - 14} more`, rest]);
    body = `<table><tbody>${top.map(([k, v]) => `<tr><td style="width:24%">${esc(k)}</td><td><div class="meter"><i style="width:${v / top[0][1] * 100}%"></i></div></td><td class="n" style="width:9%">${f(v)}</td><td class="n muted" style="width:6%">${fmt(v / total * 100)}%</td></tr>`).join("")}</tbody></table>`; }
  main.innerHTML = `<div class="kpis" style="margin-bottom:12px">
      <div class="kpi"><div class="l">Cards with spend</div><div class="v">${fmt(rows.length)}</div><div class="d">${S.range ? "last " + S.range + " days" : "all time"}</div></div>
      <div class="kpi"><div class="l">Tokens</div><div class="v">${tok(ttok)}</div><div class="d">cached reads included</div></div>
      <div class="kpi"><div class="l">List-rate estimate</div><div class="v">${usd(tusd)}</div><div class="d">not a bill</div></div>
      <div class="kpi"><div class="l">Per card</div><div class="v">${usd(rows.length ? tusd / rows.length : null)}</div><div class="d">mean, ${tok(rows.length ? ttok / rows.length : null)} tokens</div></div></div>
    ${costPills(phaseCost(S.range))}
    <section class="panel"><h2>Spend by <div class="seg" style="margin-left:0">${seg([["day", "Day"], ["repo", "Repo"], ["model", "Model"], ["role", "Role"]], S.by, "by")}</div>
      ${unit === S.unit ? `<div class="seg">${seg([["usd", "$ estimate"], ["tokens", "Tokens"]], S.unit, "unit")}</div>` : `<small style="margin-left:auto">tokens only: cost is recorded per card, not per seat</small>`}</h2>${body}</section>`;
  if (split) {
    const spans = costSpans(S.range);
    columns($("spend-chart"), spans.rows, COST_SERIES.map(([key, label, colour]) => ({ key, label, colour })), { label: "Cost over time by phase", tick: usd, unit: spans.unit, h: 300 });
  } else if (S.by === "day") {
    const start = S.range ? from : Math.min(...rows.map(s => Date.parse(when(s)))), week = !S.range || S.range > 30, key = week ? weekKey : dayKey, agg = {};
    for (const [k, v] of Object.entries(groups)) agg[key(Date.parse(k))] = (agg[key(Date.parse(k))] || 0) + v;
    const out = []; for (let t = start; t <= NOW; t += week ? 7 * DAY : DAY) out.push(key(t)); if (!out.includes(key(NOW))) out.push(key(NOW));
    columns($("spend-chart"), [...new Set(out)].map(k => ({ key: k, values: { brand: agg[k] || 0 }, tip: (week ? "week of " : "") + k })), [{ key: "brand", label: unit === "usd" ? "Estimate" : "Tokens" }], { label: "Spend over time", tick: f, unit: week ? "week" : "day", h: 300 });
  }
}

/* ---------- wiring ---------- */
function render() {
  if (!D) return;
  save(); header(); fresh();
  const views = { flow, now: nowTab, cards: cardsTab, spend: spendTab };
  (views[S.tab] || flow)($("main"));
  $("main").insertAdjacentHTML("beforeend", `<p class="classic">Earlier pages:<a href="index.html">Dashboard</a><a href="throughput.html">Throughput</a></p>`);
  if (D.throughput_error) $("main").insertAdjacentHTML("afterbegin", `<div class="problem">Throughput is unavailable: ${esc(D.throughput_error)}</div>`);
}
let failures = 0, problem = "";
function fresh() {
  const el = $("fresh"); if (!el || !D) return;
  const minutes = (Date.now() - Date.parse(D.generated_at)) / 6e4;
  el.innerHTML = problem ? `<i class="dot bad"></i>not live: ${esc(problem)}` : `<i class="dot ${minutes > 15 ? "warn" : "ok"}"></i>data ${minutes < 1 ? "now" : fmt(minutes) + "m old"}`;
}

/* ---------- loading ---------- */
// A file:// origin cannot fetch, so it re-reads data.js as the other pages do.
function payload() {
  if (!isFile) return fetch("data.json", { cache: "no-store" }).then(r => { if (!r.ok) throw new Error("data.json returned " + r.status); return r.json(); });
  return new Promise((resolve, reject) => {
    const script = document.createElement("script");
    script.src = "data.js?t=" + Date.now();
    script.onload = () => { script.remove(); resolve(window.AUTOMETTA_DATA); };
    script.onerror = () => { script.remove(); reject(new Error("could not read data.js")); };
    document.head.appendChild(script);
  });
}
// Only `autometta web` answers these; a static server leaves them unknown.
const ask = (path, key) => isFile ? Promise.resolve(undefined) : fetch(path, { cache: "no-store" }).then(r => r.ok ? r.json() : null).then(v => v ? v[key] : undefined, () => undefined);
// The payload is large, so ask what is cheap first and fetch it only when it has changed.
function stamp() {
  if (isFile) return Promise.resolve(null);
  return fetch("api/health", { cache: "no-store" }).then(r => r.ok ? r.json().then(h => h.generated_at) : fetch("data.json", { method: "HEAD", cache: "no-store" }).then(h => h.headers.get("Last-Modified")), () => null);
}
let seen = null;
function load(force) {
  return stamp().then(mark => {
    const changed = force || !mark || mark !== seen;
    return Promise.all([changed ? payload() : null, ask("api/agents", "agents"), ask("api/escalations", "pending")]).then(([raw, agents, escalations]) => {
      if (raw) { seen = mark; window.AUTOMETTA_RAW = raw; }
      if (!window.AUTOMETTA_RAW) throw new Error("no dashboard data found");
      D = shape(window.AUTOMETTA_RAW, { agents, escalations });
      NOW = Math.max(Date.parse(D.generated_at), Date.now());
      failures = 0; problem = "";
    });
  });
}
const busy = () => $("pop") || document.activeElement?.id === "q";
function poll() {
  if (document.hidden) return;
  load(false).then(() => { if (!busy()) render(); }, error => { if (++failures >= 3) { problem = error.message; fresh(); } });
}
document.addEventListener("click", e => {
  const t = e.target, d = t.dataset || {};
  if (t.id === "pick-open") { $("pop") ? closePop() : picker(); return; }
  if (!t.closest("#pick")) closePop();
  const tab = t.closest("[data-tab]"), repo = t.closest("tr[data-repo]"), sort = t.closest("th[data-sort]"), card = t.closest("tr[data-card]");
  if (tab) { e.preventDefault(); S.tab = tab.dataset.tab; S.limit = 30; }
  else if (d.range != null) S.range = +d.range;
  else if (d.measure) S.measure = d.measure;
  else if (d.status) { S.status = d.status; S.limit = 30; }
  else if (d.by) S.by = d.by;
  else if (d.unit) S.unit = d.unit;
  else if (t.id === "more") S.limit += 50;
  else if (repo) S.repos = [repo.dataset.repo];
  else if (card) S.open = S.open === card.dataset.card ? null : card.dataset.card;
  else if (sort) { const k = sort.dataset.sort; S.sort = S.sort?.[0] !== k ? [k, 1] : S.sort[1] > 0 ? [k, -1] : null; }
  else return;
  render();
});
document.addEventListener("change", e => { if (e.target.id === "waiting") { S.waiting = e.target.checked; render(); } });
document.addEventListener("input", e => { if (e.target.id !== "q") return; S.q = e.target.value; S.limit = 30; const at = e.target.selectionStart; render(); $("q").focus(); $("q").setSelectionRange(at, at); });
document.addEventListener("mousemove", e => {
  const el = e.target.closest?.("[data-tip]"), tip = $("tip");
  if (!el) { tip.style.opacity = 0; return; }
  tip.textContent = el.dataset.tip; tip.style.opacity = 1;
  tip.style.left = Math.min(e.clientX + 14, innerWidth - tip.offsetWidth - 8) + "px"; tip.style.top = Math.min(e.clientY + 14, innerHeight - tip.offsetHeight - 8) + "px";
});
addEventListener("hashchange", () => { try { Object.assign(S, JSON.parse(decodeURIComponent(location.hash.slice(1)) || "{}")); } catch (e) { return; } render(); });
let timer; addEventListener("resize", () => { clearTimeout(timer); timer = setTimeout(render, 150); });
(window.AUTOMETTA_DATA && isFile ? (window.AUTOMETTA_RAW = window.AUTOMETTA_DATA, D = shape(window.AUTOMETTA_DATA, {}), NOW = Date.now(), Promise.resolve()) : load(true))
  .then(render, error => { $("main").innerHTML = `<div class="problem">Failed to load data: ${esc(error.message)}.</div>`; });
setInterval(poll, POLL_MS);
setInterval(fresh, 30000);
})();
