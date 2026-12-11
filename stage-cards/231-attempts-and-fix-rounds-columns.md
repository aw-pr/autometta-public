# Stage card 231: Overall attempts and fix-loop rounds show as two separate columns

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Base branch:** dev
- **Run branch:** autometta/231-attempts-and-fix-rounds-columns
- **Proposal:** P-20261201-3a7a
- **Depends on:** 230-per-chat-wake-share
- **Worker effort:** high
- **Verifier effort:** high
- **Requires GUI:** true
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. This is display work, and the standing note on UI stages (memory `feedback-premium-pairing-for-ui-work`) is that cheap tiers game display smokes, so the worker is GPT-6.2 Sol at high effort, the premium display worker, and the verifier must look at rendered output rather than trust the frozen smoke: a headless browser screenshot of the dashboard stages table at two viewports and the captured text of the TUI pane and the repo ticker, over fixtures it builds itself (criterion 3). That is why `Requires GUI: true` is declared: a Codex role cannot launch a browser without it, and the screenshot is the evidence the card is judged on. Claude Fable 5.2 verifies because this is display work: the verifier must judge rendered output (screenshots of the dashboard and the TUI text), and cheap tiers have gamed display smokes in this repo. That role needs the frontier tier.
- **Open decisions:** none
- **Decided:** Operator, 3 December 2026: "okay i'll take your recomendations" to the recommendation: the orchestrator amends exactly the two assertions in card 207a's frozen block (`scripts/attempts-display-contract-smoke.sh`, cases `tui-stage` and `web-row`) to the effective-ceiling strings approved for this run (`fix loops 1/7` in the pane, a `Fix loops` cell reading `1/7` in the row), records the new digest on card 207a with the old digest kept in its Oracle proof, before this card is queued. This card's worker never edits that file. `Requires GUI: true` stays declared (operator yes, same date) so the worker can run its browser checks; the Claude Fable verifier screenshots the rendered dashboard from its own seat.
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

Since card 207a the web stages table has one `Attempts` column holding `attempt n/ceiling`, the verdict sequence and, above zero, `n fixer rounds`. The TUI's pinned pane puts the same three in one line, and the repo ticker's NOW row shows only the verifier's dispatch count against the verifier cap (`attempt 1/3`, `verifier_attempts` and `verifier_attempt_cap` in `scripts/lib/repo-ticker-render.py`), which a reader takes for the stage's attempts. The operator asked on 1 December 2026, about 14:05Z: "can we also look at the attempts column can we sperate overall attempts from fox loops and show both" (P-20261201-3a7a, evidence `20261130T2151Z-emergence-lab#25`). The prompting case was `198-fractal-lit-colouring`, whose first FAIL fell back to a hand re-brief when the fix loop refused to open, and nothing on any surface said how many fix rounds were allowed or used.

The proposal asked for a `Fix loops` column showing `0/limit` and the loop allowance used. The operator's brief of 3 December 2026 ("yes" to the weekly-review recommendation) narrows it: show overall worker attempts (n/ceiling) and fix-loop rounds (n/ceiling, or a dash when no loop opened) as two separate columns or fields on the web dashboard, the TUI and the repo ticker. The loop allowance in tokens is not part of this stage.

Checked against dev at 7ea624a. The aggregator supplies `attempts_ledger.attempts`, `.ceiling` (the card's `Recovery attempts`), `.sequence` and `.fixer_rounds` (`summarise` in `scripts/lib/attempt_ledger.py`), but nothing supplies the fix-round ceiling: the card's `Fix rounds` line (bounded by attempts left under card 228) is read only by `fixer_round_limit` in `scripts/lib/reassessment.py`, which the display surfaces never call. So the second field needs one new aggregator key before any surface can show `n/ceiling`.

## Objective

Every place that shows a stage's attempts shows two figures, separately: worker attempts used out of the card's `Recovery attempts`, and fix-loop rounds used out of the card's `Fix rounds`, so an operator can see at a glance that a stage is on attempt 3 of 10 and has used 1 of 7 fix rounds, or that no fix loop has opened.

Definitions this card fixes, so no seat has to infer them:

- **Fix-round ceiling.** A new key `fixer_ceiling` on `attempts_ledger`, written by `summarise` in `scripts/lib/attempt_ledger.py`: the card's `Fix rounds` figure by the rule `fixer_round_limit` in `scripts/lib/reassessment.py` applies (the stage 228 effective ceiling, counting the current attempt), as an integer, or null when the card cannot be read or the figure is invalid (never an exception, as `recovery_ceiling` already behaves). It is additive: no existing key changes.
- **Fix rounds used.** `attempts_ledger.fixer_rounds`, as today.
- **A fix loop has opened** when `fixer_rounds` is above 0. Otherwise the field shows a dash. The dash is the ASCII hyphen-minus `-` on every surface.
- **Fix-loops text.** `<fixer_rounds>/<fixer_ceiling>` with `?` for a null ceiling (`1/7`, `3/?`), or `-` when no loop has opened. The web cell carries this text alone, with no label; the TUI and the ticker carry it after the label `fix loops ` (`fix loops 1/7`, `fix loops -`). A stage without `attempts_ledger` shows no fix-loops field at all, as it shows no attempt chip today.
- **Attempts text.** Unchanged: `attempt <attempts>/<ceiling>` (`?` for a null ceiling), the last twelve verdicts with the ellipsis rule, and the `backfill` marker. The words `fixer round` and `fixer rounds` no longer appear in a per-stage Attempts cell, in the TUI pinned pane's attempts line or in the ticker.
- **Web.** The stages table gains a column with the header `Fix loops`, placed immediately after `Attempts`. It takes the next free column id (9) so saved sorts and widths on the existing ids keep their meaning, and `STAGE_COLUMN_ORDER` becomes `[0, 1, 2, 8, 9, 3, 4, 5, 6, 7]`. It sorts numerically by `fixer_rounds`, a stage without a ledger sorting as 0; unlike `Attempts`, as the primary sort it does not cross the queue boundary. `Attempts` keeps its sort and its cross-queue behaviour exactly. The run line (`runTotals`) and the expanded row's by-role list keep `n fixer rounds` wording, because they are run and spend totals, not a per-stage field.
- **TUI.** In the pinned pane (`detail_lines` in `scripts/lib/tui/render.py`) the attempts line carries `attempt n/c` and the verdict sequence, and the fix-loops text follows as its own field in the same accounting rows, so the field is separate in the text and the pane takes no extra row when the figures fit one row at 119 columns. At 80 columns the stage card's heading and first line stay visible below the pane, as card 207a required. The `This run` panel keeps `n fixer rounds`, and the history table is untouched.
- **Ticker.** In `scripts/lib/repo-ticker-render.py`, when the running stage has an `attempts_ledger`, the NOW row shows `attempt n/c` from the ledger and `fix loops x/y` (or `fix loops -`), and, when the running role is the verifier, `verifier runs n/cap` from `verifier_attempts` and `verifier_attempt_cap` as a third field. Of the three, `attempt` is dropped last when the row is too narrow, then `fix loops`, then `verifier runs`, and all are dropped after the existing `tokens` and `share` fields, as the attempt field is today. When the stage has no ledger the NOW row is exactly as on the base.

## Inputs (read these in your own context)

- `scripts/lib/attempt_ledger.py` (`recovery_ceiling`, `summarise`)
- `scripts/lib/reassessment.py` (`fixer_round_limit`, `loop_field`, `number`)
- `scripts/aggregate-dashboard.sh` (where `attempts_ledger` reaches the stage rows: the `attempt_views` block)
- `dashboard/dashboard.js` (`STAGE_ATTEMPTS_COL`, `STAGE_COLUMN_ORDER`, `stageAttemptsCell`, `renderStagesTable`, the sort across the queue near `sortAcrossQueue`)
- `dashboard/dashboard.css` (`.attempt-fixer` and the attempts rules)
- `scripts/lib/tui/render.py` (`detail_lines` attempts block, `accounting_lines`, `count_label`)
- `scripts/lib/repo-ticker-render.py` (`render_now`, the attempt column and `allocate_columns`)
- `scripts/tui.sh`, `scripts/repo-ticker.sh`, `scripts/dashboard.sh` (to confirm they carry no figure of their own)
- `scripts/attempts-display-contract-smoke.sh` (read only: the frozen assertions that name `fixer round`)
- `scripts/attempt-ledger-contract-smoke.sh`, `scripts/tui-smoke.sh`, `scripts/repo-ticker-smoke.sh`, `scripts/dashboard-interaction-smoke.sh`, `scripts/dashboard-unqueued-smoke.sh` (the assertions on the attempts text, the column positions and the NOW row)
- `docs/dashboard.md` (the `attempts_ledger` bullet and the paragraph on the `Attempts` column), `docs/observability.md` (the pinned card paragraph)
- `scripts/attempts-split-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/attempt_ledger.py`: `fixer_ceiling` on `attempts_ledger`, as defined above, through `fixer_round_limit` (not a second parser of the card).
2. `scripts/aggregate-dashboard.sh`: only if the new key does not reach the stage rows unchanged through the existing `attempt_views` merge; otherwise the file stays as it is and the envelope says so.
3. `dashboard/dashboard.js`: the `Fix loops` column, its cell, its sort and `STAGE_COLUMN_ORDER`, and `stageAttemptsCell` without the fixer-round line.
4. `dashboard/dashboard.css`: the style for the new cell and removal of `.attempt-fixer` if it is unused afterwards.
5. `scripts/lib/tui/render.py`: the pinned pane's attempts line and the separate fix-loops field.
6. `scripts/lib/repo-ticker-render.py`: the NOW row's three fields.
7. `scripts/tui-smoke.sh`, `scripts/repo-ticker-smoke.sh`, `scripts/dashboard-interaction-smoke.sh`, `scripts/dashboard-unqueued-smoke.sh`, `scripts/attempt-ledger-contract-smoke.sh` (only if an assertion in it names the combined attempts text, a column position or a key set that the change alters): the smallest edits that keep each assertion's intent. A frozen block (between `AUTOMETTA-CONTRACT-BEGIN` and `AUTOMETTA-CONTRACT-END`) is never edited. `scripts/attempt-ledger-contract-smoke.sh` is card 207's frozen test and is expected to need no edit at all, because the new key is additive; the worker confirms and says so in the envelope.
8. `docs/dashboard.md` and `docs/observability.md`: what each surface shows, from which key, that `fixer_ceiling` is the card's `Fix rounds` (bounded by attempts left under card 228), that `Fix loops` sorts by `fixer_rounds` without crossing the queue, and that the dash means no fix loop has opened.
9. `scripts/attempts-split-contract-smoke.sh`: the frozen test, authored by the orchestrator in the batch clone before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

`scripts/attempts-display-contract-smoke.sh` (card 207a's frozen test) is deliberately not a deliverable: see Open decisions. The orchestrator, not the worker, amends it once the operator has answered.

## Constraints

Path claims: `scripts/lib/attempt_ledger.py`, `scripts/aggregate-dashboard.sh`, `dashboard/dashboard.js`, `dashboard/dashboard.css`, `scripts/lib/tui/render.py`, `scripts/lib/repo-ticker-render.py`, `scripts/tui-smoke.sh`, `scripts/repo-ticker-smoke.sh`, `scripts/dashboard-interaction-smoke.sh`, `scripts/dashboard-unqueued-smoke.sh`, `scripts/attempt-ledger-contract-smoke.sh`, `docs/dashboard.md`, `docs/observability.md`, `scripts/attempts-split-contract-smoke.sh`.

Every surface reads only the aggregator's output and computes no figure of its own beyond formatting; neither the TUI nor the ticker opens `state/`, the ledger or a card (`scripts/tui-smoke.sh` asserts this for the TUI). `fixer_ceiling` is the only new aggregator key. A stage with neither `attempts_ledger` nor `stage_totals` renders as on the base on every surface. The existing web columns keep their ids, order relative to each other and sort keys, apart from the new column. At 80 by 60 the TUI's stage card heading and its first line stay visible. The web page scrolls sideways no more than it did on the base over the same fixture, at 1440 by 900 and at 390 by 844. No new dependency. British English in prose, no em dashes, none of `delve`, `leverage`, `seamless` or `robust`; paths in committed material are repo-relative.

## Checks

- red: bash scripts/attempts-split-contract-smoke.sh
- green: bash scripts/dashboard-interaction-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/attempts-split-contract-smoke.sh` and it exits 0. Baseline: red on preparation revision `584e397`; see Oracle proof. The test reads rendered text from fixture payloads in the aggregator's shape (TUI frames through the captured-frame path, dashboard rows through the node vm harness `scripts/attempts-display-contract-smoke.sh` and `scripts/dashboard-interaction-smoke.sh` use, ticker frames through `scripts/repo-ticker.sh --once` over a fixture), plus one end-to-end case through the real `scripts/aggregate-dashboard.sh`. Its cases are a closed list: (ceiling) a ledger over a card with `Fix rounds: 7` has `fixer_ceiling` 7, a card with no `Fix rounds` and `Recovery attempts: 5` has 4, a card with neither has 9, a card with `Fix rounds: lots` has null, and a stage with no card file has null; (web-headers) the stages table has the headers `Attempts` and `Fix loops` in that adjacent order and the column order is `[0, 1, 2, 8, 9, 3, 4, 5, 6, 7]`; (web-cells) over the 207a fixture shape, the stage on attempt 3 of 10 with one fixer round and an effective fix ceiling of 7 shows `attempt 3/10` and `F F P` in the Attempts cell and exactly `1/7` in the Fix loops cell, and the Attempts cell contains no `fixer round`; a stage with a ledger and no rounds shows `-`; a stage with a null `fixer_ceiling` and two rounds shows `2/?`; a stage without a ledger has an empty Fix loops cell; (web-sort) sorting by `Fix loops` ascending and descending orders the fixture stages by rounds used with every row keeping its own cells, the sort does not carry a queued row across the queue boundary, and sorting by `Attempts` still does; (web-run) the run line still shows `1 fixer round`; (tui-pane) at 119 by 40 the pane pinned on the same stage shows `attempt 3/10`, `F F P` and `fix loops 1/7` as separate fields and no `fixer round`; at 80 by 60 it shows the same and the stage card's heading and first line below the pane; a no-loop stage shows `fix loops -`; a stage without a ledger shows no `fix loops`; (tui-run) the `This run` panel still shows `4 attempts` and `1 fixer round`; (ticker) a running verifier stage with a ledger shows `attempt n/c`, `fix loops x/y` and `verifier runs n/3` at 119 columns, drops `verifier runs` first and keeps `attempt` last as the row narrows, and a stage without a ledger shows the NOW row of the base byte for byte; (e2e) a ledger of two attempts F F over a card with `Fix rounds: 4` and one `fixer_round` event, through `aggregate-dashboard.sh`, shows `attempt 2/10` and `1/4` in the web row and `fix loops 1/4` in the TUI; (docs) `docs/dashboard.md` and `docs/observability.md` name `fixer_ceiling`, `Fix loops` and the dash.
2. Both seats run each listed regression offline, one at a time with a fresh temporary `AUTOMETTA_HOME`, `PHAT_CONTROLLER_HOME` set to a temporary directory and `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`, and require exit 0: `bash scripts/attempt-ledger-contract-smoke.sh`, `bash scripts/tui-smoke.sh`, `bash scripts/tui-history-smoke.sh`, `bash scripts/tui-heartbeat-smoke.sh`, `bash scripts/dashboard-interaction-smoke.sh`, `bash scripts/dashboard-liveness-smoke.sh`, `bash scripts/dashboard-clock-smoke.sh`, `bash scripts/dashboard-fail-closed-smoke.sh`, `bash scripts/dashboard-unqueued-smoke.sh`, `bash scripts/aggregate-perf-smoke.sh`, `bash scripts/repo-ticker-smoke.sh`, `bash scripts/ticker-fit-smoke.sh`, `bash scripts/ticker-shared-reader-smoke.sh`, and `bash scripts/attempts-display-contract-smoke.sh` as amended under the recorded operator decision (red on `tui-stage` and `web-row` after the assertion amendment and before implementation; both must turn green on the candidate). Baseline: see the measured preparation receipt below; any regression red on the dispatch base is run on the base and on the run tree and must show the same first failing line and no new one.
3. Verifier judgement, from the Claude verifier seat with `Requires GUI`. Baseline: not applicable. The verifier builds a fixture `data.json` holding the four states below, serves `dashboard/` over it locally, captures the page with a headless browser at 1440 by 900 and at 390 by 844, and captures the TUI text with `AUTOMETTA_TUI_CAPTURE` over the same payload at 80 by 24, 80 by 60 and 119 by 40, and the ticker text from `scripts/repo-ticker.sh --once` over a fixture with a running stage. The states: (S1) a landed stage on its third attempt, `F F P`, one fix round of seven allowed; (S2) a stage in progress on its second attempt, sequence `F`, no fix loop opened; (S3) a stage whose payload carries a null `ceiling` and a null `fixer_ceiling` and two fix rounds used; (S4) a non-queued stage with no ledger. The verifier attaches the screenshots and the captured text to its report and fails the stage when, in any of those views: (a) a state's Attempts and Fix loops figures are not visibly two separate fields (a screenshot or captured line where one string holds both, or where the Fix loops figure is clipped, overlaps another cell or wraps so that its `n/ceiling` splits across lines); (b) S1 does not read `attempt 3/10` and `1/7`, S2 `attempt 2/10` and `-`, S3 `attempt n/?` and `2/?`, or S4 shows either figure; (c) at either viewport the page scrolls sideways further than the base's stages table did over the same fixture, or clicking the `Fix loops` header once and again does not order S1 to S4 by rounds used each way, or clicking `Attempts` no longer orders them by attempts; (d) at any TUI size the pinned pane for S1, S2 and S4 loses the stage card's heading and first line at 80 by 60, or the pane shows `fixer round`; (e) the ticker's NOW row for S1 or S2 shows the verifier's dispatch count as `attempt n/3` in place of the ledger's worker attempts; (f) the `docs/dashboard.md` and `docs/observability.md` edits fail to state any of these as the code has it: which aggregator key feeds each figure, that `fixer_ceiling` is the effective ceiling from card 228, the `Fix loops` sort, and the dash. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.
4. Diff scope, judged by the verifier from the Claude verifier seat: the diff edits no file outside Deliverables 1 to 9, edits no `AUTOMETTA-CONTRACT` block of any file (`scripts/attempts-display-contract-smoke.sh` is untouched by the worker's diff), and adds no em dash, banned word or absolute path.

**Preparation regression receipt.** Preparation baseline in the offline Codex workspace-write seat on `584e397`, with the approved preparatory test changes present: 11 green; red: `repo-ticker`, `ticker-fit`, `attempts-display-contract`. Repo ticker exits during failures-history subscriber lookup. Ticker fit reports that the 40-column status omitted the repo. Card 207a reports the old TUI and web strings, as expected before this implementation.

## Contract test

- **Test file:** `scripts/attempts-split-contract-smoke.sh`
- **Assertions digest:** `sha256:416c38fc32e5962bad457da747c38b06ba3f2de68efb62b2ed579482107dd459`
- **Oracle proof:** Base `584e397` returned exit 1. The actual aggregator omitted fixer_ceiling on a card with Fix rounds 7. Its prior end-to-end attempt and spend controls passed.


**Orchestrator amendment, 6 December 2026 (P-20261206-d8f3).** The original sort fixture omitted the queue field, so its pending rows exercised the legacy fallback. The sort case now uses the actual aggregator queue from two pending and three completed rows. It checks both directions for each sort, the queue boundary and row-to-cell binding, including the zero sort value for a row without a ledger. The original and amended smokes both pass on dev `0f65cfe`. Original digest `sha256:f36fbf682c0a42fbc01feafc700581fc2d94ee034f8ba851dbd8fa2bfb3e8618`. The amendment measures the existing web-sort criterion and is supplied by the orchestrator.

**Cold-read disposition.** Stage 228 owns the effective ceiling from the card, including the current attempt. Worker-start history remains the source for the attempts column. S4 is non-queued for the four-state sorting check; a separate queued control tests the boundary. The amended 207a cases are red until the display change lands.

## Out of scope

- Card 207a's frozen test, which the orchestrator amends under the recorded operator decision and the worker never edits.
- The loop allowance in tokens (used against allowed), which P-20261201-3a7a also named: it needs a second new aggregator key and is a separate card if the operator wants it.
- The history table's `attempts` column in the TUI, the `This run` panel's totals, the run line's `fixer round` wording and the expanded row's by-role list.
- The fleet ticker, `scripts/fleet-watch.sh` and any new filter or saved-view feature for the new column.
- Changing how the fix loop counts rounds, opens or refuses; this card only displays.
- Refreshing the Homebrew install after landing; that is the operator's routine upgrade.

## Budget

- **Preparation allowance:** 10% of the one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 10M cache-inclusive tokens for one worker and verifier attempt, at the card 207a level (a display card with a TUI pane height budget, two web viewports and a Codex GUI verifier): one aggregator key, one web column with its sort, two small renderer edits, up to five assertion edits in regression suites and two prose edits; the verifier runs the frozen test and fourteen regressions and captures screenshots and frames for four states.

## Dispatch envelope

Worker writes `state/envelopes/231-attempts-and-fix-rounds-columns.json`. Verifier writes `state/verifiers/231-attempts-and-fix-rounds-columns.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, and how the TUI pane keeps the stage card's rows at 80 columns. The verifier cites, for criterion 3, the path of each screenshot and captured frame it attached.

## Family-specific notes

The Sol worker uses Codex; the Claude Fable verifier runs outside the worker sandbox and can launch the headless browser. `Requires GUI` stays declared for the worker's own browser checks: a Codex role without it aborts at NSApplication init, and the grant gives that role full machine access, so the worker uses it for browser checks only and runs nothing else outside the repo and its temporary directories. The frozen test itself runs offline without a GUI, in the node vm harness and the captured-frame path, and sets `TMPDIR`, `HOME` and `PYTHONDONTWRITEBYTECODE` to its own scratch directory.
