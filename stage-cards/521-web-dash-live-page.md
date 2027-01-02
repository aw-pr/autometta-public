# Stage card 521: One live page shows who is running, what is waiting and how fast cards move

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Base branch:** dev
- **Run branch:** autometta/521-web-dash-live-page
- **Source:** Operator, 31 December 2026: "Can you card a prototype dash and start when autometta cards are done take the catherder and graphs as a start and build a web server. Treat it as a proptotype". And, the same evening: "If the dsah is throway or needs significnat rework not a problem".
- **Capabilities:** browser-evidence
- **Preparation:** full
- **Depends on:** 520-web-dash-server
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Requires GUI:** true
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** dashboard/live.html, dashboard/live.js, dashboard/live.css, scripts/lib/web_dash.py, docs/dashboard.md, scripts/web-dash-live-contract-smoke.sh
- **Pairing rationale:** Display work, so the premium pairing the operator prefers for it (memory `feedback-premium-pairing-for-ui-work`): Sol as worker, Fable as verifier, across families. The Claude verifier runs outside the sandbox and can start the server and a headless browser. `Requires GUI` is for the worker's own look at the page: a Codex role without it cannot start a browser or bind a port. Fable verifies because criterion 10 is a judgement of four rendered captures, which is where cheaper tiers have passed poor display work before.
- **Open decisions:** none

## Surfacing concern

Card 520 gave the fleet a small local server that answers who is running and what is waiting. Nothing shows those answers. The operator watches a run in Cat Herdr, a terminal view of agents, runs and alerts, and reads cost and speed on a separate generated page. This card is the second half of the prototype: one page, served by `autometta web`, that puts both in front of the operator and keeps itself current.

It is a prototype and may be thrown away or reworked. Favour a page the operator can read at a glance over completeness.

## Objective

`autometta web --open` shows one page with five panels (agents, runs, waiting, quota and throughput) that refreshes itself from the server's light answers.

## Inputs (read these in your own context)

- `scripts/web-dash-live-contract-smoke.sh` (frozen). Read it first. `bash scripts/web-dash-live-contract-smoke.sh fixture` prints the input the cases use.
- `scripts/web-dash-server-contract-smoke.sh` and the server's Python file under `scripts/lib` that card 520 added (`stage-cards/520-web-dash-server.md` names it in Scope): what each address answers, and where `/` and `--open` are handled.
- `dashboard/throughput.css` and `dashboard/throughput.html`: the colours, type and layout to match. Read the `:root` custom properties and reuse their values.
- `dashboard/throughput.js`: only `PHASES` and the function that draws the week by week chart, for the shape of `weekly` and `summary` in the throughput object.
- `docs/dashboard.md`: the section card 520 added.

Do not read anything else unless you need to; keep your context lean. `dashboard/dashboard.js` is 2,000 lines and is not needed.

## Deliverables

1. `dashboard/live.js`: defines `window.AutomettaLive` and does nothing else when loaded. No DOM, timer or network use until `start` is called.
   - `AutomettaLive.model(input)`: a plain object for the page to draw. `input` is `{runs, agents, escalations, throughput, now, error, heard_at}`: the four answers as the server gives them (any may be `null` before its first answer), `now` in milliseconds, `error` a string when the last request failed, and `heard_at` when the server last answered, in milliseconds, or null. An answer that is still null is drawn like an empty one.
   - `AutomettaLive.html(model)`: the markup for the five panels as one string. Every piece of text that came from the answers is escaped.
   - `AutomettaLive.start()`: fetches `/api/runs`, `/api/agents` and `/api/escalations` every 5 seconds and `/api/throughput` every 60 seconds, draws after each answer, and fetches nothing while the tab is hidden. It never asks for `/api/fleet` or `/data.json`: neither `api/fleet` nor `data.json` appears anywhere in `live.js`, comments included.
2. The markup carries these hooks, which the frozen test and the verifier read. Every duration and age is rounded down and written like `4m`, `1h 12m` or `2d 3h`.
   - Each panel is an element with `data-panel` set to `agents`, `runs`, `waiting`, `quota` or `throughput`, in that order, each with a heading.
   - **Agents.** One element with `data-agent="REPO/STAGE/ROLE"` for each agent: repo, stage, role, the model's name (the identity without its address), how long it has run and how long since it last did something, as durations such as `4m` or `1h 12m`. It carries `data-quiet="true"` once the agent has done nothing for 10 minutes, and says `quiet`, a word no other agent's element carries. An agent with no `last_at` says `not recorded` and is not marked quiet. With no agents the panel says `No agents running`.
   - **Runs.** One element with `data-repo="NAME"` for each repo, with `data-state` of `halted`, `held`, `paused`, `running` or `idle`, the first of those that applies: `halted` is true; `operator_hold` is in force; `paused_until` is in the future; an agent is running there or its `current_run` has a stage that is not completed; otherwise idle. `operator_hold` is in force when its `state` is `held`, or is `scheduled` and its `at` has passed; `armed` is not in force. `paused_until` is in seconds since the epoch. The element says its state in a word. A halted repo shows its `halt_reason`, a paused one its `paused_reason` and when the pause ends. Inside it, one element with `data-stage="ID"` and `data-status` for each stage of `current_run`, with the stage's `stage_totals.tokens`, or its `tokens` where that is null, and a count such as `2 of 4 done`. Repos are ordered halted, held, paused, running, idle, then by name. An idle repo is still shown.
   - **Waiting.** One element with `data-alert="critical"` for each halted repo and one with `data-alert="warning"` for each pending escalation, held repo and paused repo, critical first. An escalation shows its repo, stage, kind, summary and age. A repo has at most one alert of its own, for the state shown in Runs. With none the panel says `Nothing is waiting for you`.
   - **Quota.** One element with `data-quota="FAMILY/KEY"` for each window in `quota.families` of the first repo in the answer, with its label, the percentage used as a bar and a figure, and when it resets. A family whose `status` is not `known` gets one element with `data-quota="FAMILY"` and `data-state="unknown"` that says `not known`, never a bar at 0%.
   - **Throughput.** Three figures from the throughput object's `summary`, each an element with `data-figure` set to its key: `median_prep_min`, `median_run_min` and `first_pass_pct`, each written `not recorded` when it is null, never 0; a small chart of the last eight entries of `weekly`, `median_prep_min` beside `median_run_min` in minutes, drawn in SVG with no library, each week one element inside the SVG with `data-week` set to its `week` value and holding both figures as text (a `<title>` will do), a null one written `not recorded` with no bar; and a link to `throughput.html`.
   - When `error` is set, an element with `data-problem` says `The server did not answer` and how long ago the page last heard from it, and the panels keep their last contents.
3. `dashboard/live.html` and `dashboard/live.css`: the page. It loads `live.js`, calls `AutomettaLive.start()`, links to `index.html` and `throughput.html`, and shows when it last heard from the server. It follows the browser's light or dark setting with the colours of `dashboard/throughput.css`. At 1440 by 900 the agents, runs and waiting panels are visible without scrolling for the fixture; at 390 wide the panels stack in one column with no sideways scroll.
4. `scripts/lib/web_dash.py`: `/` answers with the live page, and `--open` opens it. `/index.html` still answers with the old page.
5. `docs/dashboard.md`: two or three sentences in card 520's section saying what the live page shows and that `autometta web --open` opens it.
6. `scripts/web-dash-live-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- No library, font or other file from the network. Plain HTML, CSS, JavaScript and SVG.
- Text from the answers reaches the page only through one escaping function. An escalation's summary and a stage id are file contents and may hold markup.
- A figure nobody recorded is written as `not recorded` or `not known`. Never draw it as zero.
- State is never shown by colour alone: each state has its word beside it.
- The page changes nothing: it only sends `GET` requests to the server that served it.
- `dashboard/index.html`, `dashboard/dashboard.js`, `dashboard/throughput.*` and `scripts/dashboard.sh` do not change, and `scripts/web-dash-server-contract-smoke.sh` still passes unchanged.
- Run checks in foreground groups. Never wait on a background job or use a sleep to wait for one. Two servers are excepted: the one the frozen test starts and stops itself, and the capture server under Family-specific notes, which may run in the background for the captures and be waited on for the line that prints its port.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/web-dash-live-contract-smoke.sh
- green: bash scripts/web-dash-server-contract-smoke.sh
- green: bash scripts/throughput-page-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Loading it does nothing.** `inert`.
2. **Agents are shown, and a quiet one is marked.** `agents`.
3. **Every repo is shown in the right state and order.** `runs`.
4. **What is waiting is shown, worst first.** `waiting`.
5. **Quota is shown, and an unknown reading is not a zero.** `quota`.
6. **Throughput is shown, and a missing figure is not a zero.** `throughput`.
7. **Nothing from the answers is run as markup.** `escaped`.
8. **An empty or failing server is survived.** `empty` and `problem`.
9. **The server serves it.** `served`: `/` is the live page, `/index.html` is still the old one, and the page asks for nothing but the four light answers. The frozen test never passes `--open`, so the verifier reads the server's Python file and confirms that `--open` opens the address that answers with the live page.
10. **It reads well in a browser.** Verifier judgement, with `Requires GUI`, by the procedure under Family-specific notes: four captures of the fixture, 1440 by 900 and 390 by 1900, each in light and in dark, kept under `state/uat/521-web-dash-live-page/verifier/`. The verifier judges from the captures: all five panels are present with their headings; at 1440 by 900 the whole of the agents, runs and waiting panels is visible without scrolling; the halted repo and the critical alert are the first things the eye meets in their panels; only the quiet agent is marked quiet, in words; no text overlaps or is cut off; the narrow captures have one column; text is legible against its background in both settings. For sideways scroll, the verifier loads the page in a 390 pixel wide frame and reads the document's `scrollWidth` equal to its `clientWidth`. A defect in any of these is a FAIL that names the capture.
11. **It refreshes and rests.** Verifier judgement from reading `start` in `dashboard/live.js`: the four addresses and their intervals are as deliverable 1 says, and a hidden tab sends no request.
12. **Nothing else moves.** Checks 2 and 3.
13. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/web-dash-live-contract-smoke.sh`
- **Assertions digest:** `sha256:79d413380d6eaaf6a952127df15b12f3faf79442858452db2e753c649b1356a4`
- **Oracle proof:** On `0587b992` with a stand-in of card 520 and no `live.*` files, Check 1 exits 1 with all ten cases red. First failure, `inert: ENOENT: no such file or directory, open '.../dashboard/live.js'`; `served` reaches the server and fails with `GET /: status 200, without live.js`. All ten pass on a disposable stand-in page in under a second, and Checks 2 and 3 exit 0 there. Twenty-six altered stand-ins each turn their case red: `document` touched at load (`inert`); the quiet threshold at 9 minutes and at more than 10 (`agents`); running ahead of halted, repos unordered, the idle repo dropped, `paused_until` read as milliseconds, an armed hold counted, a due scheduled hold ignored (`runs`); warning ahead of critical (`waiting`); an unknown reading written `0%` and drawn as a bar of no width (`quota`); a null figure as 0, nine weeks, the oldest eight weeks, an unrecorded week as 0 (`throughput`); the summary, stage hook, repo name, identity, role and tool name each unescaped in turn (`escaped`); a null answer throwing (`empty`); no problem element (`problem`); `/` serving the old page and `live.js` naming `api/fleet` (`served`).
- **Residual risk:** The frozen test reads the markup as a string in Node. It cannot see layout, colour or a real browser's behaviour; criterion 10 is the only check on those, and it is one verifier's reading of four captures. Nothing runs `start`: criterion 11 is the only check on the intervals and the hidden tab. Rounding, ages in days, an agent with no `last_at` and a repo both halted and held are stated on the card and not tested.
- **Preparation receipt:** Full route, as a UI card that is not small. Frozen test, base red, one stand-in that passes and every altered stand-in above, on 31 December 2026. Seat probe: the capture procedure under Family-specific notes was run from a Claude seat on this host against the stand-in and produced all four captures; Google Chrome's own headless mode was tried first and is ruled out there. Cold read by GPT-6.1 Sol, read-only, on 31 December 2026 (57k tokens): no blocker and three gaps, all folded in without touching the frozen test (the capture server's exemption from the background rule, the wide capture's visibility requirement in criterion 10, and the verifier's reading of `--open` in criterion 9). The lint's named neighbours of `docs/dashboard.md` ran once against card 520's stand-in, which made the same kind of change to that file. card-test: run once on the admission commit, after card 520 has landed, because Check 2 and the `served` case need its server.

## Out of scope

Cat Herdr's own chat list, which comes from tmux and its transcripts. Any control that changes a run: hold, release, requeue, acknowledge. Server-sent events. A key in Cat Herdr that opens this page. Changes to the old dashboard page or the Throughput page.

## Budget

- **Preparation allowance:** Measured by the preparation meter.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 10M cache-inclusive tokens per worker/verifier pair. 231-attempts-and-fix-rounds-columns, a display card with two web viewports and a browser capture, was sized at 10M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The worker also returns the path of one capture of its own page at each width. The verifier checks the frozen digest, reads the full diff and keeps its four captures.

## Family-specific notes

Use Bash 3.2, Git, jq, yq, Python 3 and Node, as the repo's other dashboard tests do. Every controller home, repo and port in the tests is disposable. No network beyond loopback and no live credentials.

Captures, for the worker's own look and for criterion 10. Use the Playwright headless shell, not Google Chrome: on this host Chrome's headless mode follows the system's dark setting whatever is asked and lays a 390 wide window out wider. Probed on 31 December 2026 from a Claude seat.

1. Make a scratch folder outside the checkout. Copy `dashboard/live.html`, `live.js` and `live.css` into it. Print the fixture immediately before capturing and finish within two minutes, because its times are taken from the clock and the agent that is 8 minutes quiet turns quiet at 10: `bash scripts/web-dash-live-contract-smoke.sh fixture` prints one object, and its `runs`, `agents`, `escalations` and `throughput` parts go to files named `api/runs`, `api/agents`, `api/escalations` and `api/throughput` in that folder.
2. Serve the folder with `python3 -u -m http.server 0 --bind 127.0.0.1 --directory FOLDER`, started as a background process whose id you keep, and read the port it prints. Port 0 picks a free one. It serves the answers as `application/octet-stream`, which the page must accept. Stop it by that process id when done.
3. Capture `http://127.0.0.1:PORT/live.html` with the newest `chrome-headless-shell` under the Playwright cache in the home directory's `Library/Caches/ms-playwright`: `--hide-scrollbars --virtual-time-budget=3000 --window-size=1440,900 --blink-settings=preferredColorScheme=1 --screenshot=FILE.png`. `preferredColorScheme=1` is light and `0` is dark. The narrow size is `390,1900`, tall enough to hold the whole page.
