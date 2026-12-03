# Stage card 207a: The web dashboard and the TUI show attempts, fixer rounds and total tokens

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Base branch:** dev
- **Run branch:** autometta/207a-attempts-display
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Depends on:** 207-attempt-ledger
- **Dispatch:** serial
- **Pairing rationale:** Display work, so the premium pairing the operator asked for (memory `feedback-premium-pairing-for-ui-work`): a GPT-6.2 Sol worker at high effort, and a Claude Fable 5.2 verifier. The verifier role needs the frontier tier for UI judgement: cheaper verifiers have passed display stages that gamed the smoke, and the frozen test here reads rendered text, so whether the figures are legible at the named widths and viewports is a judgement the verifier makes by looking. High effort for both because the TUI pane is height-bound at 80 columns and every row added is one the stage card below loses.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 30 November 2026, cards 207, 207a, 203 and 205 with their tests together. Folded in: one per-stage record shared with 201 and 202; verdict before landed; no trailer on an already-committed candidate (case land-committed); start keys on pid and started_at; S4 wording; detail-pane-only TUI checks; tag-stripped web checks; named sort and expand interactions and viewports; closed docs and code-path cases; tests confined to their own TMPDIR and HOME.

## Surfacing concern

The operator, 30 November 2026: "we need to log retries somewhere if we dont already and show them in the web dash and tui." Later the same day: "we also need total tokens at the end of each card and show it on the dashes and for audit."

This card is the display half of the draft `drafts/207-attempts-on-the-dashboard.md`, split on 30 November 2026. Card 207 writes the record and puts its derived figures on the aggregator's output: `attempts_ledger` and `stage_totals` on each stage row and `run_totals` on `current_run` (card 207, design item 6). Nothing displays them yet.

Checked against 0f61f04. The TUI's pinned-stage pane prints `attempt   2 of 3` (`detail_lines` in `scripts/lib/tui/render.py`, pinned by `scripts/tui-smoke.sh`), which is `verifier_attempts` against the verifier cap of 3: a count of verifier dispatches, reset by a requeue, which a reader takes for the stage's attempt count. The web dashboard's stage table (`renderStagesTable` in `dashboard/dashboard.js`) has no attempt column, its `Total tokens` cell (`stageUsageTotal`) sums the worker and verifier rows only, so a fixer's spend (cards 200 and 200a) has nowhere to show, and the run line (`runTotals`) has no attempt or fixer count.

Preparation was cut to the cheap checks (`memory/feedback-card-preparation-cost.md`): no reference implementation, and the frozen test reads text rather than pixels. The cold read by the other family has not yet been run.

## Objective

For each stage the web dashboard and the TUI show attempts used against the card's `Recovery attempts`, the verdict sequence, fixer rounds, and the stage's cache-inclusive total tokens and estimated cost across every attempt, marked as a lower bound where some usage was unread; and for the current run, the same totals. Both read card 207's aggregator keys and compute no figure of their own. The TUI's verifier dispatch count is relabelled so it is no longer read as the attempt count.

### Display settled in this card

The same strings on both surfaces, built only from `attempts_ledger`, `stage_totals` and `current_run.run_totals`:

1. **Attempts.** `attempt <attempts>/<ceiling>`, with `?` for a null ceiling (`attempt 1/?`), from `attempts_ledger`. Shown only when `attempts_ledger` is not null; a stage without one shows no attempt chip and renders as today.
2. **Sequence.** The verdicts of `attempts_ledger.sequence` separated by single spaces (`F F P`); beyond twelve, `…` and a space followed by the last twelve.
3. **Fixer rounds.** `1 fixer round` or `<n> fixer rounds`, only when above 0.
4. **Total.** The tokens of `stage_totals.tokens` in the surface's existing unit (TUI thousands, `4,200k`; web full figures, `4,200,000`), followed by `+` when `unread_rows` is above 0; the cost as `$<two decimals>`, followed by `+` when `unpriced_rows` is above 0, and omitted when `cost_usd_est` is null; and the attempts it covers (`3 attempts`, singular for 1). Shown only when `stage_totals` is not null.
5. **Run.** From `current_run.run_totals`: the tokens and cost under rule 4, then `<n> attempts` and, when above 0, the fixer rounds under rule 3.
6. **Verifier runs.** The TUI's `attempt   <n> of <cap>` becomes `verifier runs <n> of <cap>`, same figures and same row.

Where each appears:

- **TUI** (`scripts/lib/tui/render.py`). The pinned-stage pane shows rules 1 to 4 for the pinned stage, placed as the worker judges best for the pane's height, and rule 6 in place of today's attempt row. The `This run` panel shows rule 5. At 80 by 60 the stage card's heading and its first line stay visible below the pane, because every row the pane takes is one the card loses.
- **Web** (`dashboard/dashboard.js`, `dashboard/dashboard.css`). The stages table gains an `Attempts` column after `Status` holding rules 1 to 3, sorted by `attempts_ledger.attempts`, a stage without a ledger sorting as 0. The `Total tokens` cell keeps today's figure and adds rule 4 beneath it. The expanded row lists `by_role` (each role and its tokens, so `fixer` appears when present). The run line (`runTotals`) adds rule 5. A backfilled stage (`attempts_ledger.source` is `backfill`) carries a marker with a title saying it was rebuilt from the cost log.

## Inputs (read these in your own context)

- `stage-cards/207-attempt-ledger.md` (design item 6: the aggregator keys this card renders)
- `scripts/lib/tui/render.py`: `detail_lines`, `run_lines`, `tick_tokens`, `wrap_content_lines`
- `dashboard/dashboard.js`: `renderStagesTable`, `stageStatusCell`, `stageUsageTotal`, `stageUsageDetails`, `runTotals`, `fmtInt`; `dashboard/dashboard.css`
- `docs/dashboard.md` (the Schema section), `docs/observability.md` (the TUI section)
- `scripts/tui-smoke.sh` (the `attempt   2 of 3` assertion and the 80-column truncation check), `scripts/dashboard-interaction-smoke.sh` (the node vm harness)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/tui/render.py`: the pinned-stage pane and the `This run` panel as settled above.
2. `dashboard/dashboard.js` and `dashboard/dashboard.css`: the `Attempts` column, the total in the `Total tokens` cell, the per-role list in the expanded row, the backfill marker and the run line, as settled above.
3. `scripts/tui-smoke.sh`: the assertion on `attempt   2 of 3` becomes one on `verifier runs 2 of 3`; nothing else in the file changes.
4. `docs/dashboard.md` and `docs/observability.md`: what each surface shows, from which key, and that `verifier runs` counts verifier dispatches, not attempts.
5. `scripts/attempts-display-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

## Constraints

Both surfaces read only the aggregator's output; neither opens `state/`, the ledger or the cost log (`scripts/tui-smoke.sh` asserts this for the TUI). No figure is computed on a surface that the aggregator does not supply, beyond formatting. A stage with neither key renders as today, except that the TUI's attempt row reads `verifier runs`. The TUI frames of `scripts/tui-smoke.sh`, which hold no ledger, still carry no `…` (it asserts that no identifying column is truncated silently). `scripts/aggregate-dashboard.sh` and card 207's library are not changed. The existing web columns, their order and their sort keys are unchanged apart from the new `Attempts` column. At 80 by 60 the TUI's stage card heading and its first line stay visible. British English, no em dashes, repo-relative paths in committed material.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/attempts-display-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at 0f61f04, as recorded under Contract test; BASELINE-PENDING for a rerun once card 207 has landed. Eleven cases, each runnable alone with `bash scripts/attempts-display-contract-smoke.sh <case>`, TUI cases read the card detail pane where they name it; web cases match the rendered text with tags stripped and entities decoded. All run over a fixture run of three stages (70: three attempts, `F F P`, one fixer round, 4,200,000 tokens with one unread row and $3.00 with two unpriced; 71: one attempt, `P`, no ceiling, 1,300,000 tokens and $1.30; 72: no ledger and no cost rows) and a run total of 5,500,000+ tokens, $4.30+, four attempts and one fixer round:
   - `tui-stage`: at 119 by 40, the pane pinned on 70 shows `attempt 3/10`, `F F P`, `1 fixer round`, `4,200k+` and `$3.00+`.
   - `tui-verifier-runs`: the same frame shows `verifier runs 2 of 3` and no longer `attempt   2 of 3`.
   - `tui-run`: the same frame shows the run total `5,500k+` and `4 attempts`.
   - `tui-narrow`: at 80 by 60, the pane pinned on 70 shows `attempt 3/10`, `F F P` and `4,200k+`.
   - `tui-other`: pinned on 71 the pane shows `attempt 1/?`; pinned on 72 the card detail pane shows no attempt chip and no fixer rounds, and the frame still shows `verifier runs 0 of 3` (the run panel's fixer round is not this stage's).
   - `web-row`: the stages table has an `Attempts` column; 70's row shows `attempt 3/10`, `F F P` and `1 fixer round`; 71's shows `attempt 1/?`.
   - `web-total`: 70's row shows `4,200,000+` and `$3.00+`; its expanded row lists the worker's `3,050,000` and the `fixer` role with `250,000`; 71's row shows `1,300,000` with no `+`.
   - `web-run`: the run line shows `5,500,000+`, `$4.30+`, `4 attempts` and `1 fixer round`.
   - `web-none`: 72's row has no attempt chip and no fixer rounds.
   - `web-long`: a sequence of thirteen F and one P shows as `… F F F F F F F F F F F P`, never thirteen letters.
   - `e2e`: a ledger of two attempts, F F, and two cost rows of 600,000 tokens on disk, run through `scripts/aggregate-dashboard.sh`, show `attempt 2/10`, `F F` and `2 attempts` in the TUI and `attempt 2/10` and `2 attempts` in the web row.
2. Both seats run these regressions, one at a time, with `AUTOMETTA_HOME="$(mktemp -d)"` set, and each exits 0. Baseline at 0f61f04 on 30 November 2026, each exit 0: `bash scripts/tui-smoke.sh` (21 seconds), `bash scripts/tui-history-smoke.sh` (2), `bash scripts/tui-heartbeat-smoke.sh` (under 1), `bash scripts/dashboard-interaction-smoke.sh`, `bash scripts/dashboard-liveness-smoke.sh` and `bash scripts/dashboard-clock-smoke.sh` (each under 1), `bash scripts/dashboard-fail-closed-smoke.sh` (2), `bash scripts/dashboard-unqueued-smoke.sh` (1), `bash scripts/aggregate-perf-smoke.sh` (3). `scripts/tui-smoke.sh` turns red on its `attempt   2 of 3` line until Deliverable 3 lands with the display. BASELINE-PENDING, because card 207 creates it: `bash scripts/attempt-ledger-contract-smoke.sh`. No regression in this list is red on the base; if one is red on the dispatch base, the verifier runs it on the dispatch base and on the run tree and confirms the same first `FAIL` line and no new one.
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. The verifier builds a fixture `data.json` holding the four states below, serves `dashboard/` over it locally, and captures the TUI with `AUTOMETTA_TUI_CAPTURE` over the same payload. The states: (S1) a landed stage on its third attempt, `F F P`, one fixer round, a lower-bound total; (S2) a stage in progress on its second attempt, sequence `F`, no fixer round, a complete total; (S3) a stage whose card has no ceiling; (S4) a stage with neither key. The views: the web page at 1440 by 900 and at 390 by 844, and the TUI at 80 by 24, 80 by 60 and 119 by 40, with S1, S2 and S4 each pinned once at every TUI size. The verifier fails the stage when, in any of these views:
   - (a) a per-stage figure derived from the ledger keys (rules 1 to 4) is missing for a state that has it, or appears in S4's row or pane; S4 still shows rule 6 (`verifier runs 0 of 3` in the TUI) and the run totals of rule 5, which are not per-stage figures;
   - (b) a figure is cut off, overlaps another, or wraps so that its number and its label sit on different lines;
   - (c) at 1440 by 900 or at 390 by 844, the page scrolls sideways beyond what the stages table did on the dispatch base over the same fixture; or, at each viewport, clicking the `Attempts` header once (ascending) and again (descending) does not order S1 to S4 by attempts used each way with every row keeping its own cells; or expanding S1's row does not show the per-role list (worker, verifier, fixer) and collapsing it does not hide it;
   - (d) at 80 by 60, with S1, S2 or S4 pinned, the stage card's heading (`─ stage card`) or its first line is not visible, or at 80 by 24 the frame is taller than 24 rows;
   - (e) read against the diff, the documentation edits of Deliverable 4 fail to state any of these as the code has it: in `docs/dashboard.md`, which aggregator key feeds each web figure (the `Attempts` column, the total in `Total tokens`, the per-role list, the backfill marker, the run line) and the sort of the `Attempts` column; in `docs/observability.md`, the TUI pane's figures, the `This run` panel's run total, and that `verifier runs` counts verifier dispatches against the cap of 3, not attempts.

   The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/attempts-display-contract-smoke.sh`
- **Assertions digest:** `sha256:953a8ef61b44af606166c6dfd7e7045b1a9450d32973ea7ab8de9eb7016772fa`
- **Oracle proof:** Amendment approved 3 December 2026. The fixture carries the effective ceiling of seven. The pane and web row show one round out of seven. Previous digest `sha256:82990f02df207ac38355c15cb53c9be3789ae6656c3a544aa042b16aed4bb6fb`. Proved red at 0f61f04 on 30 November 2026, before cards 207, 200a and their prerequisites land; rerun the red proof once 207 has. Rerun after the Codex GPT-6.1 Sol cold read of 30 November 2026, with the TUI cases reading the card detail pane alone, the web cases matching text with tags stripped and entities decoded, and `TMPDIR`, `HOME` and `PYTHONDONTWRITEBYTECODE` isolated. The full run exits 1 in under a second at its first case, `FAIL: 207a-attempts-display: (tui-stage) the 119-column frame lacks 'attempt 3/10' for the pinned stage`. Run alone, ten of the eleven cases are red, each in a second or less: the five TUI cases because the pane has no attempt chip, total or run total and still prints `attempt   2 of 3`; `web-row` because the table has no `Attempts` column; `web-total` and `web-run` because neither shows a cache-inclusive total; `web-long` because no sequence is shown; and `e2e` because the TUI shows no chip (on the base the aggregator also lacks card 207's keys, so `e2e` is red for 207's reason as well as this card's until 207 lands). Green on the base: `web-none`, a do-not-change assertion that a stage with neither key shows no chip. A probe on the base, not kept, showed the fixture rendering through both surfaces: the TUI's run panel lists 72, 71 and 70, so 72 is pinned by default and the keys `2,j` and `2,j,j` pin 71 and 70 (each case checks the pinned header), and the node vm harness returns three stage rows and the run line. No throwaway reference was built, under the operator's limit on preparation (`memory/feedback-card-preparation-cost.md`); the by-role figures (3,050,000 and 250,000) were chosen so that neither is a substring of any other figure in the fixture; the risk left open is that the pane's width at 119 columns (about forty characters) forces a wrap that splits a pinned string, which the first worker attempt shows and an orchestrator may correct as a harness defect under the recovery policy. Corrected on 30 November 2026 after attempt 1 (orchestrator, recovery policy): the `e2e` fixture's only stage was `verifier_failed` with no current run, so the aggregator opened no run and the TUI pinned nothing, and the case failed with the same line on the base and on a correct build. The fixture now adds a pending sibling on the same `run_id`; the criterion and every assertion are unchanged. Old digest `sha256:1cf3e549aa5dc3422eef9c4f4a6e90659653b3df2cc413b12dfa08434f9c0df8`. Proof in `state/uat/207a-attempts-display/oracle-correction-1.md`: the corrected test passes all eleven cases on attempt 1's preserved candidate 5377942, and at 2be9a0c its `e2e` case pins `73-end-to-end` and is red on `attempt 2/10` (the frame shows `attempt   0 of 3`), where the old fixture showed `no current run`.

## Out of scope

- The record, the aggregator keys and the trailers (card 207).
- Per-attempt detail rows, failure classes and the gap from a FAIL to the next start.
- A per-stage attempt column in the TUI's `This run` panel or the history table.
- Changing the existing `Total tokens` figure, the history cards or the charts.
- Any surface other than the web dashboard and the TUI (the repo ticker, `fleet-watch`, `status.sh`).

## Budget

- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 10M cache-inclusive tokens for one worker and verifier attempt, above the 7.8M fleet median per landed stage for a Sol worker under an Opus 5.5 verifier because a Fable verifier costs more per token and criterion 3 asks for two web viewports and three TUI sizes over four states. The worker touches five files; its weight is the TUI pane's height budget at 80 columns.

## Dispatch envelope

Worker writes `state/envelopes/207a-attempts-display.json`. Verifier writes `state/verifiers/207a-attempts-display.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2, and says how the TUI pane keeps the stage card's rows at 80 columns.

## Family-specific notes

The Codex worker runs under workspace-write: the frozen test needs no browser, no network and no git writes, and reads the dashboard through `node` and the TUI through its captured-frame path under a temporary `AUTOMETTA_HOME`. The visual checks of criterion 3 are the Claude verifier's. Claude roles run unsandboxed, so the verifier serves `dashboard/` on the local host and captures it with Google Chrome in headless mode (`Google Chrome.app` with `--headless=new --window-size=<w>,<h> --screenshot`, or the same browser driven through a script for the sort and expand clicks), which needs no network beyond the local host. If no headless Chrome is available in the verifier's seat, the web views of criterion 3 are recorded as an environment gap on a `HARNESS:` line with the command that failed, not as a FAIL; the TUI views are still checked. The card does not declare `Requires GUI`, because that would also run the Codex worker unsandboxed, and the worker needs no browser.

## Recovery log
- Attempt 1: worker dispatched 2026-11-30T20:15:34Z on base 2be9a0c (GPT-6.2 Sol), envelope partial; verifier FAIL 20:40:09Z (Claude Fable 5.2), criteria 1 and 3. Criterion 1: oracle defect (the `e2e` fixture, above), corrected by the orchestrator with proof. Criterion 3(e): implementation, docs only: the code makes `Attempts` the one column sort that crosses the queue, as 3(c) requires, but `docs/dashboard.md` does not say so near the column's description and its Per stage section still says queued cards always lead under any column sort. Every other case of 3 passed at both viewports and all three TUI sizes. Preserved 5377942 (`wip/207a-attempts-display-attempt-1`), archive `state/uat/207a-attempts-display/attempt-1/`. Next: attempt 2, a repair re-brief through a fresh worker, because one reassessment cannot carry an oracle correction and a repair together.

## Re-brief (attempt 2)
Start from attempt 1's work. Restore exactly these six paths from 5377942, and nothing else (its tree holds the old test and the old card):

    git checkout 5377942549000ab26b656846fb06ba853684c965 -- dashboard/dashboard.css dashboard/dashboard.js docs/dashboard.md docs/observability.md scripts/lib/tui/render.py scripts/tui-smoke.sh

Then fix criterion 3(e) in `docs/dashboard.md` only, describing what the code already does; change no code:
- where the `Attempts` column is described (around the lines on `attempts_ledger.attempts`), say that when `Attempts` is the primary sort it orders every stage, queued ones included, so queued rows do not lead;
- in the Per stage section that says matching queued cards always lead under a column sort and that column sorts apply within the queued and remaining sets, state the `Attempts` exception there too, so the two passages agree.

Run the frozen test (all eleven cases must pass, with the corrected `e2e` fixture already on the base) and criterion 2's regressions once. Do not recapture browser evidence; the verifier passed cases (a) to (d) on attempt 1. `dashboard/index.html` is not a deliverable; leave it.
