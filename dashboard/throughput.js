// Throughput page: draws the payload's `throughput` object and nothing else.
// A null is a figure nobody recorded. It is written as "not recorded", and is
// never drawn as a zero-length bar without a sentence saying so.
(function () {
  "use strict";

  var NS = "http://www.w3.org/2000/svg";
  var POLL_MS = 30000;
  var RECENT_CARDS = 25;
  var NOT_RECORDED = "not recorded";
  var isFile = window.location.protocol === "file:";
  var PHASES = [
    { key: "prep", name: "Preparation" },
    { key: "queue_wait", name: "Queue wait", waiting: true },
    { key: "worker", name: "Worker", role: true },
    { key: "verifier", name: "Verifier", role: true },
    { key: "fixer", name: "Fixer", role: true },
    { key: "referee", name: "Referee", role: true },
    { key: "between", name: "Between phases", waiting: true }
  ];
  var state = { data: null, drawn: null, measure: "minutes", waiting: true, repo: "", open: {}, failures: 0 };

  function byId(id) { return document.getElementById(id); }
  function storeGet(key) { try { return window.localStorage.getItem(key); } catch (e) { return null; } }
  function storeSet(key, value) { try { window.localStorage.setItem(key, value); } catch (e) { /* not fatal */ } }

  function html(name, attrs, parent, text) { return add(document.createElement(name), attrs, parent, text); }
  function svg(name, attrs, parent, text) { return add(document.createElementNS(NS, name), attrs, parent, text); }
  function add(node, attrs, parent, text) {
    Object.keys(attrs || {}).forEach(function (key) { node.setAttribute(key, attrs[key]); });
    if (text != null) node.textContent = text;
    if (parent) parent.appendChild(node);
    return node;
  }

  function fmt(value, digits) {
    return Number(value).toLocaleString("en-GB", { minimumFractionDigits: digits || 0, maximumFractionDigits: digits || 0 });
  }
  function either(value, format) { return value == null ? NOT_RECORDED : format(value); }
  function minutes(value) { return fmt(value, value < 10 ? 1 : 0) + " min"; }
  function dollars(value) { return "$" + fmt(value, 2); }
  function percent(value) { return fmt(value) + "%"; }
  function hours(value) { return fmt(value, 1) + " h"; }
  function colour(phase) { return "var(--" + phase.replace("_", "-") + ")"; }
  function trim(text, length) { return text.length > length ? text.slice(0, length - 1) + "\u2026" : text; }

  function scale(max) {
    if (!(max > 0)) return { max: 1, step: 0.5 };
    var power = Math.pow(10, Math.floor(Math.log10(max / 4)));
    var step = [1, 2, 2.5, 5, 10].map(function (m) { return m * power; })
      .filter(function (candidate) { return candidate * 5 >= max; })[0];
    return { max: Math.ceil(max / step - 1e-9) * step, step: step };
  }
  function ticks(axis) {
    var out = [];
    for (var i = 0; i * axis.step <= axis.max * 1.0001; i += 1) out.push(i * axis.step);
    return out;
  }
  function tickText(value) { return fmt(value, value % 1 ? (value * 10 % 1 ? 2 : 1) : 0); }

  // ------------------------------------------------------------- shared parts

  function showTip(text, x, y) {
    var tip = byId("tip");
    tip.textContent = text;
    tip.style.opacity = 1;
    tip.style.left = Math.max(8, Math.min(x + 14, window.innerWidth - tip.offsetWidth - 8)) + "px";
    tip.style.top = (y + 14 + tip.offsetHeight > window.innerHeight ? y - tip.offsetHeight - 10 : y + 14) + "px";
  }
  function hideTip() { byId("tip").style.opacity = 0; }

  function hit(parent, box, text) {
    var node = svg("rect", { x: box.x, y: box.y, width: box.w, height: box.h, class: "hit",
      tabindex: 0, role: "img", "aria-label": text.replace(/\n/g, ", ") }, parent);
    node.addEventListener("mousemove", function (event) { showTip(text, event.clientX, event.clientY); });
    node.addEventListener("mouseleave", hideTip);
    node.addEventListener("focus", function () {
      var rect = node.getBoundingClientRect();
      showTip(text, rect.left + rect.width / 3, rect.bottom - 14);
    });
    node.addEventListener("blur", hideTip);
  }

  function table(parent, columns, rows) {
    var wrap = html("div", { class: "scroll" }, parent), node = html("table", {}, wrap);
    var head = html("tr", {}, html("thead", {}, node)), body = html("tbody", {}, node);
    columns.forEach(function (column) { html("th", { scope: "col" }, head, column[0]); });
    rows.forEach(function (row) {
      var line = html("tr", {}, body);
      columns.forEach(function (column) { html("td", {}, line, column[1](row)); });
    });
  }
  function tableView(host, columns, rows) {
    var details = html("details", {}, host);
    html("summary", {}, details, "Table view");
    details.open = !!state.open[host.id];
    details.addEventListener("toggle", function () { state.open[host.id] = details.open; });
    table(details, columns, rows);
  }
  function legend(host, items) {
    var node = html("div", { class: "legend" }, host);
    items.forEach(function (item) {
      var entry = html("span", {}, node);
      html("i", { style: "background:" + item.colour }, entry);
      entry.appendChild(document.createTextNode(item.name));
    });
  }

  function endRounded(x, y, w, h) {
    var r = Math.min(4, w, h / 2);
    return "M" + x + "," + y + "h" + (w - r) + "a" + r + "," + r + " 0 0 1 " + r + "," + r + "v" + (h - 2 * r) +
      "a" + r + "," + r + " 0 0 1 " + -r + "," + r + "h" + -(w - r) + "z";
  }

  // Horizontal bars, stacked or grouped. rows: [{label, tip, values: {series key: number or null}}]
  function bars(host, rows, series, options) {
    var width = 880, left = options.left || 290, right = 80, top = 8, thick = options.grouped ? 13 : 16;
    var rowHeight = options.grouped ? series.length * (thick + 2) + 12 : 28;
    var height = top + rows.length * rowHeight + 26;
    var chart = svg("svg", { viewBox: "0 0 " + width + " " + height, role: "group", "aria-label": options.title },
      html("div", { class: "chart" }, host));
    function total(row) { return series.reduce(function (sum, item) { return sum + (row.values[item.key] || 0); }, 0); }
    var axis = options.max ? { max: options.max, step: options.max / 5 } : scale(Math.max.apply(null, rows.map(function (row) {
      return options.grouped ? Math.max.apply(null, series.map(function (item) { return row.values[item.key] || 0; })) : total(row);
    }).concat([0])));
    function x(value) { return left + (width - left - right) * value / axis.max; }
    ticks(axis).forEach(function (value) {
      svg("line", { x1: x(value), x2: x(value), y1: top, y2: height - 22, class: "grid" }, chart);
      svg("text", { x: x(value), y: height - 6, "text-anchor": "middle" }, chart, options.tick(value));
    });
    rows.forEach(function (row, index) {
      var y = top + index * rowHeight, middle = y + rowHeight / 2 + 4;
      svg("text", { x: left - 10, y: middle, "text-anchor": "end", class: "lab" }, chart, trim(row.label, options.chars || 42));
      if (options.grouped) {
        series.forEach(function (item, slot) {
          var value = row.values[item.key], barTop = y + 6 + slot * (thick + 2);
          if (value > 0) svg("path", { d: endRounded(left, barTop, Math.max(1, x(value) - left), thick), fill: item.colour }, chart);
          svg("text", { x: x(value || 0) + 6, y: barTop + 11 }, chart, either(value, options.value));
        });
      } else {
        var live = series.filter(function (item) { return row.values[item.key] > 0; }), done = 0;
        live.forEach(function (item, slot) {
          var last = slot === live.length - 1, start = x(done), end = x(done + row.values[item.key]);
          var span = Math.max(1, end - start - (last ? 0 : 2)), barTop = y + (rowHeight - thick) / 2;
          if (last) svg("path", { d: endRounded(start, barTop, span, thick), fill: item.colour }, chart);
          else svg("rect", { x: start, y: barTop, width: span, height: thick, fill: item.colour }, chart);
          done += row.values[item.key];
        });
        var known = series.some(function (item) { return row.values[item.key] != null; });
        svg("text", { x: x(done) + 6, y: middle, class: "lab" }, chart, known ? options.value(done) : NOT_RECORDED);
      }
      hit(chart, { x: 0, y: y, w: width, h: rowHeight }, row.tip);
    });
    svg("line", { x1: left, x2: left, y1: top, y2: height - 22, class: "axis" }, chart);
  }

  // One measure per panel, each with its own scale.
  function weekPanel(host, title, weeks, key, options) {
    html("h3", {}, host, title);
    var known = weeks.filter(function (week) { return week[key] != null; });
    if (!known.length) {
      html("p", { class: "unknown" }, host, options.missing);
      return;
    }
    var width = 880, height = 140, left = 54, right = 60, top = 10, bottom = 24;
    var chart = svg("svg", { viewBox: "0 0 " + width + " " + height, role: "group", "aria-label": title },
      html("div", { class: "chart" }, host));
    var axis = options.max ? { max: options.max, step: options.max / 2 }
      : scale(Math.max.apply(null, known.map(function (week) { return week[key]; })));
    var step = (width - left - right) / weeks.length;
    function x(index) { return left + step * (index + 0.5); }
    function y(value) { return top + (height - top - bottom) * (1 - value / axis.max); }
    ticks(axis).filter(function (value, index, all) { return all.length < 5 || index % 2 === 0; }).forEach(function (value) {
      svg("line", { x1: left, x2: width - right, y1: y(value), y2: y(value), class: "grid" }, chart);
      svg("text", { x: left - 8, y: y(value) + 4, "text-anchor": "end" }, chart, tickText(value) + options.unit);
    });
    var path = "", last = null;
    weeks.forEach(function (week, index) {
      svg("text", { x: x(index), y: height - 6, "text-anchor": "middle" }, chart, week.week.slice(5));
      var value = week[key];
      if (value == null) return;
      if (options.bars) {
        var tall = y(0) - y(value), w = Math.min(24, step - 6), r = Math.min(4, tall);
        if (tall > 0) svg("path", { d: "M" + (x(index) - w / 2) + "," + y(0) + "v" + -(tall - r) + "a" + r + "," + r + " 0 0 1 " + r + "," + -r +
          "h" + (w - 2 * r) + "a" + r + "," + r + " 0 0 1 " + r + "," + r + "v" + (tall - r) + "z", fill: options.colour }, chart);
      } else {
        path += (index && weeks[index - 1][key] != null ? "L" : "M") + x(index) + "," + y(value);
      }
      last = index;
    });
    if (path) {
      svg("path", { d: path, fill: "none", stroke: options.colour, "stroke-width": 2, "stroke-linejoin": "round", "stroke-linecap": "round" }, chart);
      // A week with no recorded neighbour has no line segment, so it needs a dot to be seen.
      weeks.forEach(function (week, index) {
        var alone = (weeks[index - 1] || {})[key] == null && (weeks[index + 1] || {})[key] == null;
        if (week[key] != null && (index === last || alone)) {
          svg("circle", { cx: x(index), cy: y(week[key]), r: 4, fill: options.colour, stroke: "var(--surface-1)", "stroke-width": 2 }, chart);
        }
      });
      svg("text", { x: x(last) + 10, y: y(weeks[last][key]) + 4, class: "lab" }, chart, options.value(weeks[last][key]));
    }
    svg("line", { x1: left, x2: width - right, y1: y(0), y2: y(0), class: "axis" }, chart);
    weeks.forEach(function (week, index) {
      hit(chart, { x: x(index) - step / 2, y: top, w: step, h: height - top - bottom },
        "Week " + week.week + ", from " + week.starts + "\n" + title + ": " + either(week[key], options.value) +
        (options.known ? "\nPreparation known for " + week.prep_known + " of " + week.cards + " cards" : "\nCards: " + week.cards));
    });
  }

  // ----------------------------------------------------------------- sections

  function renderTiles(summary) {
    var host = byId("tiles");
    host.textContent = "";
    [
      ["Median preparation", summary.median_prep_min, minutes, "known for " + fmt(summary.prep_known) + " of " + fmt(summary.cards) + " cards"],
      ["Median run", summary.median_run_min, minutes, "worker, verifier, fixer and referee, " + fmt(summary.cards) + " cards"],
      ["First verdict PASS", summary.first_pass_pct, percent, "of " + fmt(summary.judged) + " cards with a verdict"],
      ["Preparation to run", summary.prep_run_ratio, function (value) { return fmt(value, 2) + " : 1"; }, "time, over cards with both recorded"]
    ].forEach(function (tile) {
      var node = html("div", { class: "tile" }, host);
      html("span", {}, node, tile[0]);
      html("b", {}, node, either(tile[1], tile[2]));
      html("span", {}, node, tile[3]);
    });
  }

  function renderCards(all, scope) {
    var names = all.map(function (card) { return card.repo; })
      .filter(function (name, index, list) { return list.indexOf(name) === index; }).sort();
    if (names.indexOf(state.repo) < 0) state.repo = "";
    byId("repo-label").hidden = scope !== "fleet";
    var select = byId("repo");
    select.textContent = "";
    [""].concat(names).forEach(function (name) { html("option", { value: name }, select, name || "All repos"); });
    select.value = state.repo;

    var inDollars = state.measure === "dollars", suffix = inDollars ? "_usd" : "_s";
    var format = inDollars ? dollars : minutes;
    byId("waiting-label").hidden = inDollars;
    byId("measure").querySelectorAll("button").forEach(function (button) {
      button.setAttribute("aria-pressed", String(button.getAttribute("data-measure") === state.measure));
    });
    var cards = all.filter(function (card) { return !state.repo || card.repo === state.repo; }).slice(0, RECENT_CARDS);
    function reading(card, phase) {
      var value = card[phase.key + suffix];
      return value == null ? null : (inDollars ? value : value / 60);
    }
    var phases = PHASES.filter(function (phase) { return inDollars ? phase.role : state.waiting || !phase.waiting; });
    byId("cards-sub").textContent = (inDollars ? "Dollars" : "Minutes") + " in each phase for the " + cards.length +
      " cards most recently dispatched for the first time" + (state.repo ? " in " + state.repo : "") + ", newest first.";

    var notes = [];
    if (inDollars) notes.push("Preparation has no dollar figure: chat spend is not recorded per card.");
    else {
      phases.forEach(function (phase) {
        if (phase.role || !cards.length) return;
        var known = cards.filter(function (card) { return reading(card, phase) != null; }).length;
        if (!known) notes.push(phase.name + " is not recorded for any card shown, so the bars leave it out.");
        else if (known < cards.length && phase.key !== "between") notes.push(phase.name + " is recorded for " + known + " of the " + cards.length + " cards shown.");
      });
    }
    byId("cards-unknown").textContent = notes.join(" ");

    var host = byId("cards");
    host.textContent = "";
    if (!cards.length) { html("p", { class: "note" }, host, "No card was first dispatched in this window."); return; }
    var drawn = phases.filter(function (phase) { return cards.some(function (card) { return reading(card, phase) != null; }); })
      .map(function (phase) { return { key: phase.key, name: phase.name, colour: colour(phase.key) }; });
    legend(host, drawn);
    bars(host, cards.map(function (card) {
      var values = {}, lines = [card.stage, card.repo + ", " + (card.status || "status unknown")];
      phases.forEach(function (phase) {
        values[phase.key] = reading(card, phase);
        lines.push(phase.name + ": " + either(values[phase.key], format));
      });
      lines.push("First verdict: " + (card.first_verdict || "none yet") + (card.route ? "\nRoute: " + card.route : ""));
      return { label: card.stage, values: values, tip: lines.join("\n") };
    }), drawn, { title: "Phases per card", tick: function (value) { return (inDollars ? "$" : "") + tickText(value) + (inDollars ? "" : " min"); }, value: format });
    tableView(host, [["Card", function (card) { return card.stage; }], ["Repo", function (card) { return card.repo; }]]
      .concat(phases.map(function (phase) { return [phase.name, function (card) { return either(reading(card, phase), format); }]; }))
      .concat([
        ["Card test", function (card) { return either(card.card_test_s, function (value) { return minutes(value / 60); }); }],
        ["Checks", function (card) { return either(card.checks, fmt); }],
        ["Worker attempts", function (card) { return card.worker_attempts; }],
        ["Fix rounds", function (card) { return card.fix_rounds; }],
        ["First verdict", function (card) { return card.first_verdict || "none yet"; }],
        ["Route", function (card) { return card.route || NOT_RECORDED; }]
      ]), cards);
  }

  function renderRoutes(routes) {
    var host = byId("routes"), measured = routes.filter(function (row) { return row.median_prep_min != null; });
    host.textContent = "";
    byId("routes-unknown").textContent = !routes.length ? ""
      : routes.every(function (row) { return row.route === "unrecorded"; }) ? "No card has a recorded route yet, so there is nothing to compare."
      : !measured.length ? "Preparation is not recorded for any route yet." : "";
    if (!routes.length) { html("p", { class: "note" }, host, "No card was first dispatched in this window."); return; }
    table(host, [
      ["Route", function (row) { return row.route; }], ["Cards", function (row) { return fmt(row.cards); }],
      ["Median preparation", function (row) { return either(row.median_prep_min, minutes); }],
      ["Median run", function (row) { return either(row.median_run_min, minutes); }],
      ["First verdict PASS", function (row) { return either(row.first_pass_pct, percent); }],
      ["Needed a fix loop", function (row) { return either(row.fix_loop_pct, percent); }]
    ], routes);
    var series = [
      { key: "median_prep_min", name: "Median preparation", colour: colour("prep") },
      { key: "median_run_min", name: "Median run", colour: colour("worker") }
    ];
    legend(host, series);
    bars(host, routes.map(function (row) {
      return { label: row.route + " (" + fmt(row.cards) + ")", values: row, tip: row.route + ", " + fmt(row.cards) + " cards\nMedian preparation: " +
        either(row.median_prep_min, minutes) + "\nMedian run: " + either(row.median_run_min, minutes) + "\nFirst verdict PASS: " + either(row.first_pass_pct, percent) };
    }), series, { title: "Median preparation and run by route", grouped: true, left: 190, chars: 26, tick: function (value) { return tickText(value) + " min"; }, value: minutes });
  }

  function renderWeekly(weeks) {
    var host = byId("weekly");
    host.textContent = "";
    weekPanel(host, "Cards", weeks, "cards", { bars: true, colour: colour("worker"), unit: "", value: fmt });
    weekPanel(host, "First verdict PASS", weeks, "first_pass_pct", { max: 100, colour: colour("verifier"), unit: "%", value: percent, missing: "No verdict was recorded in these weeks." });
    weekPanel(host, "Median preparation minutes", weeks, "median_prep_min", { colour: colour("prep"), unit: "", value: minutes, known: true,
      missing: "Preparation is not recorded for any card in these weeks." });
    weekPanel(host, "Median run minutes", weeks, "median_run_min", { colour: colour("worker"), unit: "", value: minutes, missing: "No run time was recorded in these weeks." });
    tableView(host, [
      ["Week", function (row) { return row.week; }], ["Cards", function (row) { return fmt(row.cards); }],
      ["First PASS", function (row) { return either(row.first_pass_pct, percent); }],
      ["Worker attempts", function (row) { return either(row.worker_attempts_mean, function (value) { return fmt(value, 2); }); }],
      ["Fix loop", function (row) { return either(row.fix_loop_pct, percent); }],
      ["Referee", function (row) { return either(row.referee_pct, percent); }],
      ["Median run", function (row) { return either(row.median_run_min, minutes); }],
      ["Median run cost", function (row) { return either(row.median_run_usd, dollars); }],
      ["Median preparation", function (row) { return either(row.median_prep_min, minutes); }],
      ["Preparation known", function (row) { return fmt(row.prep_known); }],
      ["Preparation to run", function (row) { return either(row.prep_run_ratio, function (value) { return fmt(value, 2); }); }]
    ], weeks);
  }

  function renderHours(throughput) {
    var host = byId("hours"), totals = throughput.phase_hours, known = throughput.phase_known, cards = throughput.summary.cards;
    host.textContent = "";
    var missing = PHASES.filter(function (phase) { return totals[phase.key] == null; });
    byId("hours-unknown").textContent = cards && missing.length ? "Not recorded for any card yet: " +
      missing.map(function (phase) { return phase.name.toLowerCase(); }).join(", ") + "." : "";
    var rows = PHASES.filter(function (phase) { return totals[phase.key] != null; });
    if (!rows.length) { html("p", { class: "note" }, host, "No card was first dispatched in this window."); return; }
    bars(host, rows.map(function (phase) {
      return { label: phase.name, values: { hours: totals[phase.key] },
        tip: phase.name + ": " + hours(totals[phase.key]) + "\nKnown for " + fmt(known[phase.key]) + " of " + fmt(cards) + " cards" };
    }), [{ key: "hours", name: "Hours", colour: colour("prep") }], { title: "Hours by phase", left: 190, tick: function (value) { return tickText(value) + " h"; }, value: hours });
    tableView(host, [["Phase", function (phase) { return phase.name; }],
      ["Hours", function (phase) { return either(totals[phase.key], hours); }],
      ["Cards known", function (phase) { return fmt(known[phase.key]) + " of " + fmt(cards); }]], PHASES);
  }

  function renderVerifiers(rows) {
    var host = byId("verifiers");
    host.textContent = "";
    if (!rows.length) { html("p", { class: "note" }, host, "No verdict was recorded in this window."); return; }
    bars(host, rows.map(function (row) {
      return { label: row.model + " (n=" + fmt(row.n) + ")", values: row,
        tip: row.model + "\nFirst verdict PASS: " + either(row.first_pass_pct, percent) + "\nCards: " + fmt(row.n) };
    }), [{ key: "first_pass_pct", name: "First verdict PASS", colour: colour("verifier") }],
    { title: "First verdict PASS by verifier model", left: 220, max: 100, tick: percent, value: percent });
    tableView(host, [["Verifier", function (row) { return row.model; }], ["Cards", function (row) { return fmt(row.n); }],
      ["First verdict PASS", function (row) { return either(row.first_pass_pct, percent); }]], rows);
  }

  function render() {
    var data = state.data, throughput = data.throughput;
    var scoped = data.scope && data.scope !== "fleet";
    document.title = "Autometta Throughput" + (scoped ? " - " + data.scope : "");
    byId("page-title").textContent = "Throughput" + (scoped ? " - " + data.scope : "");
    byId("generated-at").textContent = "Generated " + data.generated_at + ".";
    var usable = throughput && !throughput.state_error, problem = "";
    if (!throughput) problem = "This data was written by an older Autometta and has no throughput figures. Run autometta dashboard again.";
    else if (throughput.state_error) problem = "Throughput figures are unavailable: " + throughput.state_error + ".";
    else if (throughput.unavailable_repos.length) problem = "The cost log could not be read for " + throughput.unavailable_repos.join(", ") + ", so its cards are missing from every figure below.";
    byId("problem").hidden = !problem;
    byId("problem").textContent = problem;
    byId("content").hidden = !usable;
    var drawn = JSON.stringify([throughput, data.scope]);
    if (!usable || drawn === state.drawn) return;
    state.drawn = drawn;
    document.querySelectorAll(".window-days").forEach(function (node) { node.textContent = throughput.window_days; });
    renderTiles(throughput.summary);
    renderCards(throughput.cards, data.scope);
    renderRoutes(throughput.routes);
    renderWeekly(throughput.weekly);
    renderHours(throughput);
    renderVerifiers(throughput.verifiers);
  }

  // ----------------------------------------------------------------- controls

  function redrawCards() { renderCards(state.data.throughput.cards, state.data.scope); }
  byId("measure").addEventListener("click", function (event) {
    var measure = event.target.getAttribute("data-measure");
    if (measure) { state.measure = measure; redrawCards(); }
  });
  byId("waiting").addEventListener("change", function (event) { state.waiting = event.target.checked; redrawCards(); });
  byId("repo").addEventListener("change", function (event) { state.repo = event.target.value; redrawCards(); });

  var THEMES = ["auto", "light", "dark"];
  function applyTheme(theme) {
    if (theme === "auto") document.documentElement.removeAttribute("data-theme");
    else document.documentElement.setAttribute("data-theme", theme);
    byId("theme").textContent = "Theme: " + theme;
  }
  var theme = THEMES.indexOf(storeGet("autometta.throughputTheme")) < 0 ? "auto" : storeGet("autometta.throughputTheme");
  applyTheme(theme);
  byId("theme").addEventListener("click", function () {
    theme = THEMES[(THEMES.indexOf(theme) + 1) % THEMES.length];
    storeSet("autometta.throughputTheme", theme);
    applyTheme(theme);
  });

  // ------------------------------------------------------------------ loading

  // A file:// origin cannot fetch, so it re-reads data.js as the main page does.
  function load() {
    if (!isFile) {
      return fetch("data.json", { cache: "no-store" }).then(function (response) {
        if (!response.ok) throw new Error("data.json returned " + response.status);
        return response.json();
      });
    }
    return new Promise(function (resolve, reject) {
      var script = document.createElement("script");
      script.src = "data.js?t=" + Date.now();
      script.onload = function () { script.remove(); resolve(window.AUTOMETTA_DATA); };
      script.onerror = function () { script.remove(); reject(new Error("could not read data.js")); };
      document.head.appendChild(script);
    });
  }
  function apply(data) {
    if (!data) throw new Error("no dashboard data found");
    state.failures = 0;
    state.data = data;
    byId("live-status").textContent = "";
    render();
  }
  function poll() {
    load().then(apply).catch(function (error) {
      state.failures += 1;
      if (state.failures < 3) return;
      byId("live-status").textContent = "Not live: " + error.message + ".";
    });
  }
  (window.AUTOMETTA_DATA ? Promise.resolve(window.AUTOMETTA_DATA) : load()).then(apply).catch(function (error) {
    byId("generated-at").textContent = "";
    byId("problem").hidden = false;
    byId("problem").textContent = "Failed to load data: " + error.message + ".";
  });
  setInterval(poll, POLL_MS);
})();
