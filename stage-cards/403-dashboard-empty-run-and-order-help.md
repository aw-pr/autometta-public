# Stage card 403: The dashboard's run line and Per stage help say only what is true

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Base branch:** dev
- **Run branch:** autometta/403-dashboard-empty-run-and-order-help
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261130-fb0e
- **Also closes:** P-20261130-b30b (its web half; card 381 has the TUI half)
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Display work, kept on the batch's display pairing. Sol 6.2 at medium effort is enough for one condition, one sentence of help and one of documentation. The verifier role needs the frontier tier, Claude Fable 5.2, for criterion 3: it judges whether help text is true of the sort code, and cheaper tiers have gamed display smokes in this repo. The two seats are in different families.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `c4d1c633`; findings folded in at the commit that records this line: totals follow the stage id through the whole cost log, the test names its fixture as an in-progress stage with no recorded cost row, and the verifier reads where `run_totals` comes from.
- **Path claims:** dashboard/dashboard.js, dashboard/index.html, docs/dashboard.md, scripts/dashboard-empty-run-and-order-help-contract-smoke.sh

## Surfacing concern

Two follow-ups from card 207a's verifier, both reproduced at `d640c2e4` on 22 December 2026:

1. The Per stage heading's title says `Queued cards stay at the top.` Two states break that: sorting by Attempts first orders every stage together (`primaryStageSort === STAGE_ATTEMPTS_COL` in `renderPagedTable`), and Active queue lists running, then failed, then pending stages (`QUEUE_BANDS`) (P-20261130-fb0e).
2. A current run whose stages have no recorded cost row, such as one still on its first worker, ends its line with `0 tokens 0 attempts` (P-20261130-b30b).

P-20261130-fb0e also reported the `completed` badge breaking mid-word at 1440 wide. That no longer reproduces and is not on this card: `422db4f0` (card 231) set `overflow-wrap: normal` on the badge. In headless Chromium at 1440 by 900 the badge measures 29 pixels high just before that commit and 16, one line, at `d640c2e4`.

## Objective

The Per stage section states no attempt totals for a run with no recorded cost row for any of its stages, and its help text matches the order the table draws.

### Decision: totals follow the stage id

The aggregator builds each stage's totals from every row of the cost log with that stage id, whichever run wrote it (`summarise` in `scripts/lib/attempt_ledger.py`). A new run that reuses a stage id therefore shows that stage's earlier spend at once. This card accepts that. The reported line, `0 tokens 0 attempts`, needs a run with no such row, and the rule hides it. Run-scoped figures would be a change to the aggregator.

## Inputs (read these in your own context)

- `dashboard/dashboard.js`: `runTotals`, `attemptTotalMarkup`, `sortRows`, `renderPagedTable`, `renderStagesTable`, `QUEUE_BANDS`
- `dashboard/index.html`: the Per stage heading
- `docs/dashboard.md`: the sentence beginning "The run line adds tokens"
- `scripts/dashboard-empty-run-and-order-help-contract-smoke.sh`, the frozen test

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `dashboard/dashboard.js`: when `current_run.run_totals.stages` is 0, there is no recorded cost row for any of the run's stages and `runTotals` leaves out the attempt totals. That is the case while a first worker is in flight, because its cost row is written when it exits. The rest of the line stays. A run with `stages` above 0 keeps its totals, even at `0+ tokens`. Card 381 gives the TUI the same rule.
2. `dashboard/index.html`: in the Per stage heading's title, `Queued cards stay at the top.` becomes `Queued cards stay at the top unless Attempts is the primary sort or Active queue is on.` The other sentences stay.
3. `docs/dashboard.md`: say beside "The run line adds tokens" that the totals are left out while there is no recorded cost row for any of the run's stages (`run_totals.stages` is 0).
4. `scripts/dashboard-empty-run-and-order-help-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- The sort order, the CSS, `scripts/aggregate-dashboard.sh` and `scripts/lib/tui/` are not changed.
- No existing smoke is edited.
- British English, no em dashes, repo-relative paths.

## Checks

- red: bash scripts/dashboard-empty-run-and-order-help-contract-smoke.sh
- red: bash scripts/dashboard-empty-run-and-order-help-contract-smoke.sh order-help
- green: bash scripts/dashboard-empty-run-and-order-help-contract-smoke.sh unread-run
- green: bash scripts/dashboard-empty-run-and-order-help-contract-smoke.sh spent-run
- green: bash scripts/attempts-display-contract-smoke.sh
- green: bash scripts/attempts-split-contract-smoke.sh
- green: bash scripts/dashboard-interaction-smoke.sh
- green: bash scripts/dashboard-economics-contract-smoke.sh
- green: bash scripts/dashboard-unqueued-smoke.sh
- green: bash scripts/dashboard-liveness-smoke.sh

## Acceptance criteria

Colours above are the base's. On the candidate every Check exits 0. A text assertion is honest evidence for both changes, so the card does not declare `Requires GUI`: the title is a static attribute the browser shows verbatim, and the run line is the exact string `runTotals` returns. Neither depends on layout, and the one item that did, the badge, is not on the card.

1. Help text (P-20261130-fb0e). Both seats run the frozen test's `order-help` and it exits 0. Base: red.
2. Empty run (P-20261130-b30b). Both seats run `empty-run`, `unread-run` and `spent-run` and each exits 0. Base: red, green, green.
3. The verifier checks that the new title is true. It cites the lines of `dashboard/dashboard.js` that decide the order of queued rows in four states: no column sort, a primary sort on a column other than Attempts, a primary sort on Attempts, and Active queue on. It also confirms that the sentence added to `docs/dashboard.md` is what `runTotals` does. The frozen test supplies `run_totals` directly, so it does not show where the figures come from. By reading `$run_spend` and `run_totals` in `scripts/aggregate-dashboard.sh` and `summarise` in `scripts/lib/attempt_ledger.py`, the verifier confirms that `stages` is 0 exactly when none of the run's stages has a counted cost row. The four states and these two readings are the whole of this criterion.
4. Both seats run the whole frozen test and the six existing smokes under Checks, one at a time, and each exits 0. The verifier confirms from the diff that only the Path claims changed and that no CSS or sort code moved.

Anything else goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/dashboard-empty-run-and-order-help-contract-smoke.sh`
- **Assertions digest:** `sha256:71396d3892d123bc7aaf87c29831d2cf7a5679a0406e225ed80422565daf4b4f`
- **Oracle proof:** Red at `d640c2e4` on 22 December 2026, exit 1: `FAIL: 403-dashboard-empty-run-and-order-help: (empty-run) the run line of an in-progress stage with no recorded cost row reads 'fixture run-20261130-100000 0 of 2 stages done 0 processed tokens $0.00 settled 0 tokens 0 attempts'`. Run alone on the base, `order-help` is red on the old title, and `unread-run` and `spent-run` are green controls. An uncommitted stand-in passed all four cases on the host and in the Codex workspace sandbox. Six mutants of the stand-in each turned their case red. The stand-in kept every existing smoke that reads the dashboard at its base result. Author scratch, not committed: `403-base-host.txt`, `403-standin-host.txt`, `sandbox-dashboard-empty-run-and-order-help.txt`, `mutants-host.txt`, `reg-base.txt`, `reg-standin.txt`.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `d640c2e4`. Cold read and usage are recorded by the parent.

## Out of scope

- The `working (40%)` badge, which still wraps between its word and its share at 1440 wide.
- `scripts/run-totals-smoke.sh`, red on the base because it looks for the heading without its title attribute.
- Live token updates while a worker runs, and run-scoped attempt totals.
- The TUI (card 381).

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier attempt. Three small edits and no rendered capture.

## Dispatch envelope

Worker writes `state/envelopes/403-dashboard-empty-run-and-order-help.json`. Verifier writes `state/verifiers/403-dashboard-empty-run-and-order-help.json`. Record revision, command, exit status and last line for each Check.

## Family-specific notes

None. The tests need `node` and `python3`, and no network, socket, browser or process table.
