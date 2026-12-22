# Stage card 381: The TUI keeps the failed stage and every panel's first row in view

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Base branch:** dev
- **Run branch:** autometta/381-tui-failed-stage-and-compact
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261130-4e66
- **Also closes:** P-20261130-b30b (its TUI half; card 403 has the web half)
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Display work. Sol 6.2 works at high effort because the 80 by 24 frame has eleven content rows for six panels and every row given to one is taken from another. The verifier role needs the frontier tier, Claude Fable 5.2, for UI judgement in criterion 6: cheaper tiers have gamed display smokes in this repo, and the frozen test reads strings, not whether a frame makes sense. The two seats are in different families.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `c4d1c633`; findings folded in at the commit that records this line: the queue phrase at 80 by 24, the width rule for one-row boxes, the exact row allocation and counts, the `O` key, the exclusion that contradicted rule 1, and the existing smokes named in criterion 5.
- **Path claims:** scripts/lib/tui/render.py, scripts/lib/tui/app.py, docs/observability.md, scripts/tui-failed-stage-and-compact-contract-smoke.sh

## Surfacing concern

Card 207a put attempt figures in the TUI. Its verifier recorded four follow-ups there, all reproduced at `d640c2e4` on 22 December 2026:

1. A stage that failed verification and has no pending or running sibling shows nothing. The aggregator opens a current run only for a pending or in-progress stage, so the pane reads `No card selected` when the attempt count matters most (P-20261130-4e66).
2. At 80 by 24 with attempt figures present, Status shows only `and 5 more`. Agents, Escalations and Status updates are drawn with no content row (P-20261130-4e66).
3. A run whose stages have no recorded cost row, such as one still on its first worker, shows `total 0 tokens · 0 attempts`, and that empty total also switches the 80-column layout (P-20261130-b30b).
4. At 119 by 40 the pane breaks `running now (1 waiting behind)` after `(1` (P-20261130-b30b).

## Objective

An operator can read what is running, halted or failed and how many attempts it has used, with no empty panel at 80 by 24 and no total for a run with no recorded cost row for any of its stages.

### Decision: the TUI pins the failure, the aggregator is unchanged

P-20261130-4e66 asks whether the aggregator should keep a run current while a stage is `verifier_failed`, or the TUI should pin it. The TUI pins it. "No current run" already means "its failures are history" to the dashboard's Active queue (`inActiveQueue` in `dashboard/dashboard.js`, asserted by `scripts/dashboard-interaction-smoke.sh`) and to the TUI's Escalations panel (`escalation_rows`). Keeping the run current would move all three at once: an old failure would hold the run line, the Active queue and the Escalations panel until somebody requeued it. The pane alone can show an old failure at no such cost, and only until a newer run starts.

## Inputs (read these in your own context)

- `scripts/lib/tui/render.py`: `current_run`, `ordered_run_stages`, `TuiState.update`, `TuiState.key`, `escalation_rows`, `draw_box`, `accounting_lines`, `run_lines`, `stage_queue_line`, `detail_lines`, `fit_heights`, `render`
- `scripts/lib/tui/app.py`: `ensure_card_body`
- `scripts/tui-failed-stage-and-compact-contract-smoke.sh`, the frozen test
- `docs/observability.md`, "TUI run and history"

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/tui/render.py` and `scripts/lib/tui/app.py`, to these rules.

   **Rule 1, the failed stage.** It applies only while the payload has no current run.

   | Step | Rule |
   | --- | --- |
   | Newest run | The greatest `run_id` among the payload's stages. Stages without a `run_id` are ignored. |
   | Failed | `status` is in `ALERT_STAGE_STATUSES` (`failed`, `verifier_failed`, `stalled`). |
   | Which stage | The last failed stage of the newest run, in payload order. None if that run has no failure: the pane reads `No card selected` as today. |
   | Where | The Card detail pane, with everything it shows for a pinned stage, card text included. `o` and `O` open that card. At 80 by 24 the pane is drawn if the stage has attempt figures. |
   | Elsewhere | The `This run` and Escalations panels keep their current-run scope and text. |
   | Between polls | The failed stage takes the pane when its run ends. A new current run takes it back. |

   **Rule 2, the empty total.** When `current_run.run_totals.stages` is 0, there is no recorded cost row for any of the run's stages: the TUI shows no run total and lays the page out as if `run_totals` were absent. That is the case while a first worker is in flight, because its cost row is written when it exits. The aggregator reads the whole cost log by stage id, so a stage id used in an earlier run brings its earlier rows and the total shows. That is accepted. A run with `stages` above 0 keeps its total, even at `0+ tokens`.

   **Rule 3, the queue phrase.** `verifier runs <n> of <cap>` and the queue phrase after it are two whole fields. They share a row where both fit. Otherwise the queue phrase takes the next row. Either is unbroken wherever it is shown.

   **Rule 4, one-row boxes.** A box with room for one row and more than one line to show keeps its first line and says on the same row how many are hidden (`<n> more`, where n excludes the line shown). Where both do not fit, the count stays whole at the end of the row and the first line is cut at its right-hand end, without an ellipsis. This belongs to the box, so it holds at every terminal size.

   **Rule 5, 80 by 24 with attempt figures.** The 23 rows above the footer hold exactly these content rows:

   | Panel | Content rows | What stays |
   | --- | --- | --- |
   | Status | 1 | `● <repo> → <branch>  RUNNING`, `HALTED` or `IDLE` |
   | This run | 3 | the run total when one is shown, at least one stage row when a run is current, the hidden count when rows are hidden |
   | Agents | 1 | its first line |
   | Escalations | 1 | its first line |
   | Status updates | 1 | its first line |
   | Card detail | 4 | for a stage whose id and state fit one row: that row, then every figure it has among attempts, verdicts (twelve at most), fix loops, the stage total and `verifier runs`; the hidden count. The queue phrase is not required and may be among the hidden rows |

   The run panel gives up its second stage row and the pane gives up the worker's identity. Frames shorter than 24 rows may still drop panel rows, but fit their height.
2. `docs/observability.md`, "TUI run and history": state rules 1, 2 and 4 in one or two sentences each.
3. `scripts/tui-failed-stage-and-compact-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- `scripts/aggregate-dashboard.sh` and `dashboard/` are not changed. The TUI reads only the aggregator's payload and the files it already reads.
- No existing smoke is edited.
- British English, no em dashes in new prose, repo-relative paths. The TUI's existing `waiting — next up` text stays.

## Checks

- red: bash scripts/tui-failed-stage-and-compact-contract-smoke.sh
- green: bash scripts/tui-failed-stage-and-compact-contract-smoke.sh failed-history
- green: bash scripts/tui-failed-stage-and-compact-contract-smoke.sh failed-scope
- green: bash scripts/tui-failed-stage-and-compact-contract-smoke.sh zero-unread
- green: bash scripts/tui-failed-stage-and-compact-contract-smoke.sh short-terminal
- green: bash scripts/tui-smoke.sh
- green: bash scripts/tui-history-smoke.sh
- green: bash scripts/tui-heartbeat-smoke.sh
- green: bash scripts/attempts-display-contract-smoke.sh
- green: bash scripts/attempts-split-contract-smoke.sh
- green: bash scripts/dashboard-fail-closed-smoke.sh
- green: bash scripts/installed-build-warning-smoke.sh
- green: bash scripts/live-share-smoke.sh

## Acceptance criteria

Colours above are the base's. On the candidate every Check exits 0. Rendered text is honest evidence here because a terminal frame is text: the captured frame is the character grid the terminal paints. No criterion needs a browser or a window.

1. Failed stage (P-20261130-4e66). Both seats run the frozen test's `failed-e2e`, `failed-statuses`, `failed-newest`, `failed-history`, `failed-scope`, `failed-polls` and `failed-external` and each exits 0. Base: `failed-history` and `failed-scope` green, the rest red.
2. 80 by 24 (P-20261130-4e66). Both seats run `compact-panels`, `compact-halted`, `compact-pane`, `compact-long`, `one-row-box`, `one-row-narrow` and `short-terminal` and each exits 0. Base: `short-terminal` green, the rest red. Over its own payload the frozen test asserts the exact row allocation of rule 5 and the hidden count in Status (4), This run (3), Agents (1), Escalations (1) and Status updates (1), and that the pane ends in a count.
3. Empty total (P-20261130-b30b). Both seats run `zero-hidden` and `zero-unread` and each exits 0. Base: red, then green.
4. Queue phrase (P-20261130-b30b). Both seats run `queue-whole` and it exits 0. Base: red.
5. Both seats run the whole frozen test and every existing smoke under Checks, one at a time (`tui-smoke`, `tui-history-smoke`, `tui-heartbeat-smoke`, `attempts-display-contract-smoke`, `attempts-split-contract-smoke`, `dashboard-fail-closed-smoke`, `installed-build-warning-smoke` and `live-share-smoke`), and each exits 0.
6. The verifier builds its own payload, not the frozen test's, and captures it with `AUTOMETTA_TUI_CAPTURE=true` and `AUTOMETTA_TUI_FIXTURE_POLLS` through `scripts/tui.sh` at 80 by 24, 80 by 60 and 119 by 40. Three states: (S1) a run in progress with one landed, one live, one failed and one queued stage, all but the queued one with attempt figures; (S2) the same repo halted with no live agent; (S3) no current run and a newest run whose last stage failed. It reads the nine frames and fails the stage only if one of these holds: (a) at 80 by 24 a panel has no content row or shows only a count; (b) at 80 by 24 the row in Status does not say running, halted or idle as the payload has it; (c) in S3 the failed stage's attempts, verdicts or total are missing; (d) in S1 or S2 an attempt figure is split from its label or cut off, or the queue phrase is broken where it is shown. At 80 by 60 and 119 by 40 it must be shown; at 80 by 24 it may be hidden; (e) a frame exceeds its size. Row allocation and the size of each hidden count are the frozen test's to judge, not this criterion's. Quote the 80 by 24 frames in the verdict. Base: S1 and S2 fail (a), S3 fails (c).
7. The verifier reads the diff against the dispatch base and cites a line of `scripts/lib/tui/` for each row of the rule 1 table and for rules 2 to 4, confirms that each sentence added to `docs/observability.md` is what those lines do, and confirms that only the Path claims changed.

The listed cases are the whole of criteria 6 and 7. Anything else goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/tui-failed-stage-and-compact-contract-smoke.sh`
- **Assertions digest:** `sha256:94c8d480cbf1bfe2567eff99832f364ea6ebfd01e3398c6d1afa2106fb3287ac`
- **Oracle proof:** Red at `d640c2e4` on 22 December 2026, exit 1: `FAIL: 381-tui-failed-stage-and-compact: (failed-e2e) the 119 by 40 pane lacks '73-end-to-end  V-FAILED' for a failed stage with no current run`. That case drives the real aggregator, and it first asserts that the ledger's two attempts and 1,200,000 tokens reached the aggregate, so the red is the pane's. Each case was also run alone on the base: 13 red at their own assertion, and `failed-history`, `failed-scope`, `zero-unread` and `short-terminal` green as controls. An uncommitted stand-in passed all 17 cases on the host and in the Codex workspace sandbox. Forty mutants of the stand-in, each breaking one rule, each turned the case for that rule red. The stand-in kept every existing smoke that reads the TUI at its base result. Author scratch, not committed: `381-base-host.txt`, `381-standin-host.txt`, `sandbox-tui-failed-stage-and-compact.txt`, `mutants-host.txt`, `reg-base.txt`, `reg-standin.txt`, `reg-standin-final.txt`, `reg-overlap-base.txt`, `reg-overlap-standin.txt`.
- **Preparation receipt:** Harness and UI card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `d640c2e4`. Cold read and usage are recorded by the parent.

## Out of scope

- The aggregator's run scoping, the web dashboard (card 403), the repo and fleet tickers.
- The 80-column layout when no stage has attempt figures, where the Card detail pane does not fit at 24 rows.
- Other wraps in the pane, such as the date on the `budget` row at 119 columns.
- Which entry a one-row Status updates panel keeps. It is the first, as in every other box.
- A way for the operator to move between several failures of the last run. Rule 1 picks one.
- `scripts/superseded-status-smoke.sh`, which imports `render.py` and is red on the base for another reason: `FAIL: a ledger carrying a superseded stage validates ()`.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 7M cache-inclusive tokens for one worker and verifier attempt, below card 207a's 10M because one surface and two code files change and no browser is used.

## Dispatch envelope

Worker writes `state/envelopes/381-tui-failed-stage-and-compact.json`. Verifier writes `state/verifiers/381-tui-failed-stage-and-compact.json`. Record revision, command, exit status and last line for each Check. The worker quotes its 80 by 24 frame of the `busy` fixture.

## Family-specific notes

None. The tests need no network, socket, browser or process table. Both seats use disposable homes that the smokes create.
