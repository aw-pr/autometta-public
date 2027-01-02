# Stage card 520: A local server answers the dashboard's questions live

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/520-web-dash-server
- **Source:** Operator, 31 December 2026: "Can you card a prototype dash and start when autometta cards are done take the catherder and graphs as a start and build a web server. Treat it as a proptotype". And, the same evening: "If the dsah is throway or needs significnat rework not a problem".
- **Capabilities:** orchestration
- **Preparation:** standard
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Requires host access:** verifier
- **Host access reason:** The frozen test starts the server on a loopback port and reads the listening sockets, which the Codex workspace sandbox denies.
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/web-dash.sh, scripts/lib/web_dash.py, bin/autometta, MANUAL.md, docs/dashboard.md, scripts/web-dash-server-contract-smoke.sh
- **Pairing rationale:** Opus 5.6 at medium effort writes one small Python server with a frozen test to satisfy; a Claude worker is not sandboxed, so it can bind the port the test needs. Sol 6.1 judges it from the other family, with host access for the same port.
- **Open decisions:** none

## Surfacing concern

The dashboard is a generated page. `autometta dashboard --serve` copies static files, rebuilds `data.json` on a timer whether or not anyone is looking, and serves the folder with a bare file server. Nothing can ask it a question: which agents are running now, what is waiting for the operator. Cat Herdr answers those in a terminal. This card is the first half of a prototype that answers them in a browser: a small server. Card 521 builds the page on top of it.

It is a prototype. It may be thrown away. It is a view only: nothing in the loop may come to depend on it, and it changes no state.

## Objective

`autometta web` serves the fleet's dashboard data, its running agents and its pending escalations over loopback, read-only, building the data when someone asks and no more often than its interval.

## Inputs (read these in your own context)

- `scripts/web-dash-server-contract-smoke.sh` (frozen). Read it first: it is the specification.
- `scripts/dashboard.sh`: how the pages and `aggregate-dashboard.sh` are used today, and its `--serve` block.
- `scripts/aggregate-dashboard.sh`: only its options (`--out-dir`, `--repo`) and that it writes `data.json`.
- `bin/autometta`: `usage`, `run_script` and the `dashboard` entry.
- `scripts/resolve-root.sh`: `autometta_controller_home`.
- `docs/dashboard.md`: the section on `--serve`.
- `MANUAL.md`: the table row for `autometta dashboard`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/web-dash.sh` and `scripts/lib/web_dash.py`: the server, in Python's standard library alone. Options `--port N` (default 8788; 0 picks a free port), `--interval SECS` (default 5), `--repo PATH` (one repo's view, as `dashboard --repo`), `--open` (open the page in the browser) and `--help`. When it is ready it prints `Serving http://127.0.0.1:PORT/` on standard output, flushed. A bad option exits 2. A port already taken exits 1 with one line naming the port.
2. The answers, each to `GET` and `HEAD`:
   - `/api/fleet` and `/data.json`: the payload `aggregate-dashboard.sh` writes, built into `web/` under the controller home.
   - `/api/runs`: the same payload made light enough to poll: without `throughput`, `by_day` and `by_model`, and in each repo without `stages`, `unqueued_cards`, `spend`, `history` and `heartbeat_baselines`. Every other key is kept unchanged. On 31 December 2026 the whole payload for this host was 40 MB and this part of it about 50 KB.
   - `/api/throughput`: that payload's `throughput` object.
   - `/api/health`: `ok`, the payload's `generated_at` and `age_seconds`.
   - `/api/agents`: `{"agents": [...]}`, one row for each registered agent whose process is alive, across enabled subscribers: `repo` (folder name), `role`, `family`, `identity`, `stage` (the card's file name without `.md`), `started_at`, `last_at` and `last_tool`.
   - `/api/escalations`: `{"pending": [...]}`, one row for each `.md` file in the controller home's `escalations/pending`: `id`, `repo` (folder name), `stage`, `kind`, `created` and `summary` (the first line of the body that is not blank).
   - `/` and the files in `dashboard/`, so the existing pages work when served from here. That includes `vendor/chart.min.js`, which an install fetches into `dashboard/vendor/` and a checkout does not track.
3. `bin/autometta`: the verb `web`, run like the other verbs, with a usage line.
4. `MANUAL.md`: one row beside `autometta dashboard`.
5. `docs/dashboard.md`: a short section for `autometta web`: what it is for, that it is a prototype, each address, and that it is read-only and bound to 127.0.0.1.
6. `scripts/web-dash-server-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Loopback only. The server binds 127.0.0.1 and has no option to bind anything else.
- Read-only. Any method but `GET` and `HEAD` gets 405. The server writes nowhere but `web/` under the controller home.
- It answers only a request whose `Host` is `127.0.0.1:PORT` or `localhost:PORT`, and sends no `Access-Control-Allow-Origin`, so another site's page cannot read the fleet's data through the operator's browser.
- It serves no file outside `dashboard/`, however the path is spelt.
- An agent row carries no tool detail, log path, card path or other absolute path.
- The payload is rebuilt when a request finds it older than the interval, and never on a timer with nobody asking. Requests that arrive together share one rebuild.
- `SIGTERM` and `SIGINT` stop it within a few seconds and leave no child process.
- No new dependency: Python's standard library, Bash 3.2, jq and yq as the repo already uses them.
- `scripts/dashboard.sh`, `scripts/aggregate-dashboard.sh` and the files in `dashboard/` do not change.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/web-dash-server-contract-smoke.sh
- green: bash scripts/throughput-page-contract-smoke.sh
- green: bash scripts/dashboard-fail-closed-smoke.sh
- green: bash scripts/run-checks-verb-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The data is served.** `fleet`: the payload at `/api/fleet` and `/data.json`, the light form at `/api/runs`, its `throughput` object alone, and `/api/health`.
2. **It is built on demand.** `fresh`: one build inside the interval, and a stage queued after the start appears.
3. **It shows who is running and what is waiting.** `agents` and `escalations`.
4. **The existing pages work from it.** `pages`.
5. **It cannot be used to change or read anything else.** `read_only` and `confined`. The verifier also reads the request handling in `scripts/lib/web_dash.py` against each line of Constraints and reports any path by which a request could write, reach a file outside `dashboard/` or be answered to another origin.
6. **It stops cleanly and fails plainly.** `stops` and `port_in_use`.
7. **It can be found.** `verb` and `docs`, and the verifier reads the usage line, the `MANUAL.md` row and the new section of `docs/dashboard.md` against deliverable 1.
8. **Nothing else moves.** Checks 2 to 4.
9. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/web-dash-server-contract-smoke.sh`
- **Assertions digest:** `sha256:bad9cffcec8812e5e536372e7e6c85d6c1b19bf8f40ea2658693f1a071c1f989`
- **Oracle proof:** At `0587b992` Check 1 exits 1 with all eleven cases red. First failure, `fleet: the server never printed 'Serving http://127.0.0.1:PORT/'`, because `scripts/web-dash.sh` does not exist. All eleven pass on a disposable stand-in of about 180 lines, in 11 seconds. Fifteen altered stand-ins, one for each negative or control case, each turn their case red: `/api/runs` keeping `stages`, `/api/runs` dropping `quota` as well (`fleet`); bound to every interface, no `Host` check, answering other origins, the path guard dropped (`confined`); `POST` answered, a write beside the state (`read_only`); a dead agent listed, tool detail passed through (`agents`); a rebuild on every request, no rebuild at all (`fresh`); `SIGTERM` ignored (`stops`); a file that is not an escalation listed (`escalations`); a traceback on a taken port (`port_in_use`).
- **Residual risk:** The `confined` case reads the listening sockets with `lsof` and skips that one assertion where `lsof` is missing or refuses. Nothing tests the server under many requests at once, or a payload build slower than the client's 60 second wait.
- **Preparation receipt:** Standard route. Frozen test, base red, one stand-in that passes and one altered stand-in for each negative case, all on 31 December 2026. The three Checks beside the frozen test and the thirteen tests the lint neighbour note names each ran once against the stand-in, one at a time, and exited 0. No cold read: no risk is named that one would settle. No wide sweep: the Checks are the tests that read the files in Scope.

## Out of scope

The page that uses these answers (card 521). Server-sent events or a socket. Authentication, TLS or any address but loopback. Cat Herdr's own chat list, which comes from tmux and its transcripts. Replacing `autometta dashboard`.

## Budget

- **Preparation allowance:** Measured by the preparation meter; this is the first card through the lighter route.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. 506-run-checks-verb, a new verb with a frozen test and two passages of guidance, took about 2M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3 with its standard library. Every controller home, repo and port in the test is disposable. No network beyond loopback and no live credentials.

## Referee ruling

Round 1 (amend).
Criteria: 5, 10
Reason: The required, unchanged aggregator uses here-strings. On this host Bash 3.2 backs them with temporary files outside the chosen scratch directory and unlinks them before the receiving command reads them. Allow only that shell behaviour. The original FAIL stands for 166e2912 because its aggregator writes ordinary scratch files outside web/ and its single-repo build can update subscriber state. The repairs are held separately in 8ffc4360.
Previous digest: sha256:bad9cffcec8812e5e536372e7e6c85d6c1b19bf8f40ea2658693f1a071c1f989
Current digest: sha256:bad9cffcec8812e5e536372e7e6c85d6c1b19bf8f40ea2658693f1a071c1f989
Ruling: state/uat/520-web-dash-server/referee/1/ruling.json
Criterion: 5
Reads now: Read-only. Any method but `GET` and `HEAD` gets 405. The server writes nowhere but `web/` under the controller home.
Reads after: Read-only. Any method but `GET` and `HEAD` gets 405. The server and the processes it starts write only under `web/` in the controller home. The sole exception is a temporary file that Bash 3.2 itself creates in the system temporary directory to implement a here-string (`<<<`) in the unchanged `scripts/aggregate-dashboard.sh` and unlinks before the receiving command reads it. All application scratch files, outputs and caches must stay under `web/`, even if later removed. No request may modify a subscriber's files, including its agent registry.
The referee decided this reading and flagged it for the operator.

## Referee ruling

Round 2 (amend).
Criteria: 5, 10
Reason: Round 1 covered Bash here-strings in the aggregator but missed equivalent shell redirections in two unchanged helpers. Extend the same unlink condition to those sites only. The FAIL stands on 166e2912 for external scratch and subscriber registry writes. Both 166e2912 and the held repair 2dfe2e70 also leave a path for a request to retire an expired controller drain.
Previous digest: sha256:bad9cffcec8812e5e536372e7e6c85d6c1b19bf8f40ea2658693f1a071c1f989
Current digest: sha256:bad9cffcec8812e5e536372e7e6c85d6c1b19bf8f40ea2658693f1a071c1f989
Ruling: state/uat/520-web-dash-server/referee/2/ruling.json
Criterion: 5
Reads now: Read-only. Any method but `GET` and `HEAD` gets 405. The server and the processes it starts write only under `web/` in the controller home. The sole exception is a temporary file that Bash 3.2 itself creates in the system temporary directory to implement a here-string (`<<<`) in the unchanged `scripts/aggregate-dashboard.sh` and unlinks before the receiving command reads it. All application scratch files, outputs and caches must stay under `web/`, even if later removed. No request may modify a subscriber's files, including its agent registry.
Reads after: Read-only. Any method but `GET` and `HEAD` gets 405. The server and the processes it starts write only under `web/` in the controller home. The sole exception is a temporary file that Bash 3.2 itself creates in the system temporary directory to implement one of the following redirections during aggregation and unlinks before the receiving command reads it. The permitted redirections are the existing here-strings in `scripts/aggregate-dashboard.sh`, the vendor list here-document and diff here-string in `scripts/vendor-set.sh`, and the `file_mtime_iso` here-document in `scripts/scan-usage-limits.sh`, all in the unchanged scripts. All application scratch files, outputs and caches must stay under `web/`, even if later removed. No request may modify a subscriber's files, including its agent registry.
The referee decided this reading and flagged it for the operator.

## Recovery log

- Attempt 1, dispatched 2027-01-01T00:47:51Z from `6ea2edfc06383bb8bfd5188c117092fbc163e099`, passed the frozen test and the four Checks. The verifier failed criteria 5, 10, 11 and 12 (its numbers for the constraints read out of criterion 5 as amended): a payload build started by a request writes outside `web/`. The verdicts, probes, rulings and logs are retained under `state/uat/520-web-dash-server/attempt-1/`, with the work preserved at `wip/520-web-dash-server-attempt-1` (`166e2912978d4cfcc73f497d8cf53be1a4db8563`). Two fixer rounds each repaired part of it and then disputed the wording of criterion 5; the referee settled both (rounds 1 and 2 above), but a disputed round's tree is held back, so every verdict judged `166e2912` and no repair was ever judged. The second fixer's tree is kept at `wip/520-web-dash-server-fixer-2` (`2dfe2e704070ed9b6fd72abdddd8eb20f1cb448b`). The fix loop closed on its spend forecast after two rounds. Next attempt is 2.
- Re-brief for attempt 2. This is a repair, not a rebuild. Start from the second fixer's tree: `git checkout wip/520-web-dash-server-fixer-2 -- MANUAL.md bin/autometta docs/dashboard.md scripts/lib/web_dash.py scripts/web-dash.sh`. Everything the three verdicts passed stands; do not rework it.
- The defect is one class with three known members. A payload build started by a request runs `scripts/aggregate-dashboard.sh` and the programs it starts, and they write by design. (a) The aggregator makes its scratch folder with `mktemp -d` in the system temporary folder and fills `item.*` files there. (b) With `--repo`, a live agent and a readable transcript, `scripts/lib/transcript-tokens.py` rewrites that subscriber's `state/active-agents/PID.json` with transcript offsets and token caches. (c) With an expired `drain.json` in the controller home, `budget_drain_active` in `scripts/budget.sh`, reached from the aggregator without `--read-only`, takes `drain.json.lock` and renames the file to `drain.expired.json`. The fixer's tree repairs (a) and (b) and leaves (c). The reproductions are in `state/uat/520-web-dash-server/attempt-1/verifier/` (`round2-probe.txt`, `round2-scratch.txt`) and `verdict-3.json`.
- Do not close the members one at a time: the verifier has found a new one on each pass. Make a build unable to write to the real controller home outside `web/` or to any subscriber's files, whatever the aggregator does next, for example by letting it work on private copies under `web/` of the things it may change. Then prove it the strict way: run builds with every write outside `web/` refused, allowing only the Bash redirection files criterion 5 lists. The fixer's `state/uat/520-web-dash-server/attempt-1/evidence/write-probe.py` does this with `sandbox-exec` and is a fair starting point. Cover at least: the fleet build and `--repo`; an expired drain, a drain in force and no drain; a live agent with a readable transcript; a subscriber with a vendor stamp; a usage-limit log. Record the outputs under `state/uat/520-web-dash-server/evidence/`.
- The payload must still say what the aggregator says for the real state: an expired drain reads as expired with caps at rest, a drain in force reads as in force, and live token counts are still counted. The real `drain.json`, its lock and every subscriber file must be byte for byte what they were before the request.
- Scope is unchanged. `scripts/aggregate-dashboard.sh`, `scripts/budget.sh`, `scripts/lib/transcript-tokens.py` and every other existing script stay as they are, and so does the frozen test. Criterion 5 reads as amended in rounds 1 and 2. Run the four Checks once at the end with `scripts/run-checks.sh`.
- If you find a remaining conflict between the wording and what can be built, finish and commit the repair for everything else first, then describe the conflict in the envelope notes with its evidence.
