(function () {
  "use strict";

  const minute = 60_000;
  const missing = "not recorded";
  const states = ["halted", "held", "paused", "running", "idle"];
  const figures = [
    ["median_prep_min", "Median preparation", " min"],
    ["median_run_min", "Median run", " min"],
    ["first_pass_pct", "First pass", "%"],
  ];

  function escape(value) {
    const entities = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" };
    return String(value ?? "").replace(/[&<>"']/g, (character) => entities[character]);
  }

  function timestamp(value) {
    return typeof value === "number" ? value : Date.parse(value);
  }

  function duration(milliseconds) {
    if (!Number.isFinite(milliseconds)) return missing;
    const minutes = Math.max(0, Math.floor(milliseconds / minute));
    const hours = Math.floor(minutes / 60);
    if (hours >= 24) return `${Math.floor(hours / 24)}d ${hours % 24}h`;
    if (hours) return `${hours}h ${minutes % 60}m`;
    return `${minutes}m`;
  }

  function age(now, time) {
    return duration(now - timestamp(time));
  }

  function until(now, time) {
    const remaining = timestamp(time) - now;
    if (!Number.isFinite(remaining)) return missing;
    return remaining < 0 ? `${duration(-remaining)} ago` : `in ${duration(remaining)}`;
  }

  function figure(value, unit = "") {
    return Number.isFinite(value) ? value.toLocaleString("en-GB") + unit : missing;
  }

  function repoState(repo, now, active, stages) {
    if (repo.halted) return "halted";
    const hold = repo.operator_hold;
    if (hold?.state === "held" || (hold?.state === "scheduled" && timestamp(hold.at) <= now)) return "held";
    if (repo.paused_until * 1000 > now) return "paused";
    if (active.has(repo.name) || stages.some((stage) => stage.status !== "completed")) return "running";
    return "idle";
  }

  function model(input) {
    const { now, error, heard_at } = input;
    const agents = (input.agents?.agents ?? []).map((agent) => ({
      repo: agent.repo,
      stage: agent.stage,
      role: agent.role,
      name: agent.identity?.replace(/\s+<[^<>\s]+@[^<>\s]+>\s*$/, "") || missing,
      elapsed: age(now, agent.started_at),
      activity: age(now, agent.last_at),
      lastTool: agent.last_tool,
      quiet: now - timestamp(agent.last_at) >= 10 * minute,
    }));
    const active = new Set(agents.map((agent) => agent.repo));
    const repos = input.runs?.repos ?? [];
    const runs = repos.map((repo) => {
      const stages = repo.current_run?.stages ?? [];
      const state = repoState(repo, now, active, stages);
      return {
        name: repo.name,
        state,
        reason: state === "halted" ? repo.halt_reason : state === "paused" ? repo.paused_reason : null,
        resume: state === "paused" ? until(now, repo.paused_until * 1000) : null,
        stages,
        done: stages.filter((stage) => stage.status === "completed").length,
      };
    }).sort((a, b) => states.indexOf(a.state) - states.indexOf(b.state) || a.name.localeCompare(b.name, "en-GB"));

    const alerts = runs.filter(({ state }) => states.indexOf(state) < 3).map((run) => ({
      level: run.state === "halted" ? "critical" : "warning",
      repo: run.name,
      kind: run.state,
      summary: run.reason,
      timing: run.resume && `Resumes ${run.resume}`,
    }));
    for (const item of input.escalations?.pending ?? []) {
      alerts.push({
        level: "warning",
        repo: item.repo,
        kind: item.kind,
        stage: item.stage,
        summary: item.summary,
        timing: age(now, item.created),
      });
    }

    const quota = Object.entries(repos[0]?.quota?.families ?? {}).flatMap(([family, entry]) => {
      if (entry.status !== "known") return [{ family, key: family, unknown: true }];
      return (entry.windows ?? []).map((window) => ({
        family,
        key: `${family}/${window.key}`,
        label: window.label,
        used: window.utilization,
        resets: until(now, window.resets_at),
      }));
    });
    return {
      agents, runs, alerts, quota,
      summary: input.throughput?.summary ?? {},
      weeks: (input.throughput?.weekly ?? []).slice(-8),
      error,
      heard: heard_at == null ? "No reply yet" : `Last heard ${age(now, heard_at)} ago`,
    };
  }

  function agentRow(agent) {
    const hook = [agent.repo, agent.stage, agent.role].join("/");
    return `<li class="entry" data-agent="${escape(hook)}"${agent.quiet ? ' data-quiet="true"' : ""}>
      <div class="row"><strong>${escape(agent.repo)}</strong><span class="tag">${escape(agent.role ?? missing)}</span></div>
      <div class="agent-model">
        <span class="stage-id">${escape(agent.stage ?? missing)}</span>
        <span class="meta">${escape(agent.name)}</span>
      </div>
      <div class="agent-times">
        <span>Running <b>${escape(agent.elapsed)}</b></span>
        <span>Last active <b>${escape(agent.activity)}</b>${agent.lastTool ? ` · ${escape(agent.lastTool)}` : ""}</span>
        ${agent.quiet ? '<strong class="quiet-label">quiet</strong>' : ""}
      </div>
    </li>`;
  }

  function runRow(run) {
    const stages = run.stages.map((stage) => `<li data-stage="${escape(stage.id)}" data-status="${escape(stage.status)}">
      <span class="stage-id">${escape(stage.id)}</span>
      <span class="stage-status">${escape(stage.status?.replaceAll("_", " ") ?? missing)}</span>
      <span class="tokens">${escape(figure(stage.stage_totals?.tokens ?? stage.tokens))}</span>
    </li>`).join("");
    return `<li class="entry" data-repo="${escape(run.name)}" data-state="${escape(run.state)}">
      <div class="row"><strong>${escape(run.name)}</strong><span class="tag">${escape(run.state)}</span></div>
      ${run.reason ? `<div class="reason">${escape(run.reason)}</div>` : ""}
      ${run.resume ? `<div class="meta">Resumes ${escape(run.resume)}</div>` : ""}
      ${stages ? `<div class="row run-progress">
        <span>${run.done} of ${run.stages.length} done</span><span>Tokens</span>
      </div><ul class="stages">${stages}</ul>` : ""}
    </li>`;
  }

  function alertRow(alert) {
    return `<li class="entry" data-alert="${escape(alert.level)}">
      <div class="row"><strong>${escape(alert.repo)}</strong><span class="tag">${escape(alert.level)}</span></div>
      <div class="alert-kind">${escape(alert.kind)}${alert.stage ? ` · <span class="stage-id">${escape(alert.stage)}</span>` : ""}</div>
      ${alert.summary ? `<div>${escape(alert.summary)}</div>` : ""}
      ${alert.timing ? `<div class="meta">${escape(alert.timing)}</div>` : ""}
    </li>`;
  }

  function quotaRow(quota) {
    const hook = escape(quota.key);
    const family = escape(quota.family);
    if (quota.unknown) {
      return `<li class="entry" data-quota="${hook}" data-state="unknown"><div class="row">
        <strong>${family}</strong><span class="meta">not known</span></div></li>`;
    }
    const used = figure(quota.used, "%");
    const bar = Number.isFinite(quota.used)
      ? `<progress max="100" value="${escape(quota.used)}" aria-label="${family} ${escape(quota.label)} used"></progress>`
      : "";
    return `<li class="entry" data-quota="${hook}">
      <div class="row"><strong>${escape(quota.label)} <span class="meta quota-family">${family}</span></strong><b>${escape(used)}</b></div>
      ${bar}<div class="meta">Reset ${escape(quota.resets)}</div>
    </li>`;
  }

  function chart(weeks) {
    if (!weeks.length) return '<p class="empty">No weekly figures yet</p>';
    const keys = ["median_prep_min", "median_run_min"];
    const max = Math.max(1, ...weeks.flatMap((week) => keys.map((key) => Number.isFinite(week[key]) ? week[key] : 0)));
    const plotHeight = 80;
    const width = 320;
    const step = width / weeks.length;
    const marks = weeks.map((week, index) => {
      const [prep, run] = keys.map((key) => week[key]);
      const bar = (value, name, x) => {
        if (!Number.isFinite(value)) return "";
        const height = Math.max(0, value) / max * plotHeight;
        return `<rect class="${name}" x="${x}" y="${plotHeight + 4 - height}" width="10" height="${height}" rx="2"></rect>`;
      };
      const label = /^\d{4}-W\d{2}$/.test(week.week) ? week.week.slice(5) : "";
      return `<g data-week="${escape(week.week)}" transform="translate(${(index + 0.5) * step}, 0)">
        <title>${escape(week.week)} · Preparation ${escape(figure(prep, " min"))} · Run ${escape(figure(run, " min"))}</title>
        ${bar(prep, "prep", -11)}${bar(run, "run", 1)}
        <text x="0" y="100" text-anchor="middle">${escape(label)}</text>
      </g>`;
    }).join("");
    return `<figure class="chart">
      <figcaption><strong>Weekly medians</strong><span><i class="prep"></i>Preparation</span><span><i class="run"></i>Run</span><span class="meta">Minutes</span></figcaption>
      <svg viewBox="0 0 ${width} 104" role="img" aria-label="Median preparation and run minutes per week">
        <path class="chart-grid" d="M0 4H320 M0 44H320 M0 84H320"></path>${marks}
      </svg>
    </figure>`;
  }

  function panel(key, title, body) {
    return `<section data-panel="${key}" aria-labelledby="heading-${key}">
      <h2 id="heading-${key}">${title}</h2>${body}
    </section>`;
  }

  function rows(items, render, empty) {
    return items.length ? `<ul class="entries">${items.map(render).join("")}</ul>` : `<p class="empty">${empty}</p>`;
  }

  function html(page) {
    return `${page.error ? `<p data-problem role="status">The server did not answer. ${escape(page.heard)}.</p>` : ""}
      <div class="panels">
        ${panel("agents", "Agents", rows(page.agents, agentRow, "No agents running"))}
        ${panel("runs", "Runs", rows(page.runs, runRow, "No repos reported"))}
        ${panel("waiting", "Waiting", rows(page.alerts, alertRow, "Nothing is waiting for you"))}
        ${panel("quota", "Quota", rows(page.quota, quotaRow, "Quota not known"))}
        ${panel("throughput", "Throughput", `<dl class="figures">${figures.map(([key, label, unit]) => `
          <div data-figure="${key}"><dt>${label}</dt><dd>${escape(figure(page.summary[key], unit))}</dd></div>
        `).join("")}</dl>${chart(page.weeks)}<a class="detail-link" href="throughput.html">Throughput history →</a>`)}
      </div>`;
  }

  function start() {
    const content = document.getElementById("content");
    const connection = document.getElementById("connection");
    const answers = { runs: null, agents: null, escalations: null, throughput: null, heard_at: null };
    const failures = new Map();

    function draw() {
      const page = model({ ...answers, now: Date.now(), error: failures.values().next().value });
      const detailFocused = document.activeElement?.matches(".detail-link");
      content.innerHTML = html(page);
      if (detailFocused) content.querySelector(".detail-link").focus({ preventScroll: true });
      connection.textContent = page.heard;
      connection.dataset.state = page.error ? "failed" : answers.heard_at == null ? "waiting" : "connected";
    }

    const requests = [
      ["runs", "/api/runs", 5000],
      ["agents", "/api/agents", 5000],
      ["escalations", "/api/escalations", 5000],
      ["throughput", "/api/throughput", 60_000],
    ].map(([key, url, interval]) => {
      let pending = false;
      let next = 0;
      let timer;
      async function refresh() {
        if (document.hidden) return;
        const delay = next - Date.now();
        if (delay > 0) {
          timer = setTimeout(refresh, delay);
          return;
        }
        pending = true;
        next = Date.now() + interval;
        try {
          const response = await fetch(url, { method: "GET", cache: "no-store" });
          if (!response.ok) throw new Error(`HTTP ${response.status}`);
          answers[key] = await response.json();
          answers.heard_at = Date.now();
          failures.delete(key);
        } catch (error) {
          failures.set(key, String(error));
        } finally {
          pending = false;
          draw();
          schedule();
        }
      }
      function schedule() {
        clearTimeout(timer);
        if (!document.hidden && !pending) timer = setTimeout(refresh, Math.max(0, next - Date.now()));
      }
      return schedule;
    });

    function visibilityChanged() {
      if (!document.hidden) draw();
      requests.forEach((schedule) => schedule());
    }

    document.addEventListener("visibilitychange", visibilityChanged);
    visibilityChanged();
  }

  window.AutomettaLive = { model, html, start };
}());
