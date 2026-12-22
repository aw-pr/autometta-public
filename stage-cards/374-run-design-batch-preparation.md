# Stage card 374: Run design says how a batch is prepared, backed up and checked together

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/374-run-design-batch-preparation
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261212-88ef
- **Also closes:** P-20261219-8948, P-20261219-b1e9, P-20261219-e317, P-20261219-7439, P-20261220-2d07, P-20261130-58c5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes short prose edits to two skills and one doc against a frozen test. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent
- **Path claims:** skills/autometta-run-design/SKILL.md, skills/autometta-weekly-review/SKILL.md, docs/setup.md, scripts/run-design-batch-preparation-contract-smoke.sh

## Surfacing concern

Seven approved proposals each name a step of batch preparation that the run-design skill leaves out. At `bd5202ad` all seven are open in that skill.

- P-20261212-88ef: contract-crawler card 43 passed card-test, then neither seat had its private snapshot or local interpreter in the run worktree. Attempt 1 spent 2,598,373 tokens and produced no votes; the verifier recorded exit 127 for the missing interpreter and classed the failure `environment`.
- P-20261219-8948: batch 327 to 340 was prepared inside the weekly review chat. About 310M of its 336M preparation tokens were cached input, most of it that long chat re-read each turn.
- P-20261219-b1e9: the cards branch of that batch sat on one disk for over six hours, because the clone's own push guard accepts one dated branch only. An earlier batch used a private `drafts/` branch, `drafts/2026-12-01-batch`.
- P-20261219-e317: every card of that batch passed against its own stand-in. Only the merged stand-ins showed that card 331 turned card 334's frozen test red.
- P-20261219-7439: timing figures taken while browser proofs and a cold read shared the host had to be marked for re-measurement.
- P-20261220-2d07: the same batch's `scripts/tick.sh` cards were sized from a flat figure and cost about twice that on clean first attempts (18.7M, 17.9M, 7.9M and 7.5M measured for 331, 340, 327 and 330).
- P-20261130-58c5: an emergence-lab card written for a Claude training worker was reseated to Codex with no GPU or network line, and the new worker could reach neither the GPU nor the package index. This card takes the run-design half; card 370 owns the card-review half.

## Objective

A parent that follows run design from top to bottom meets each of these seven rules at the step where it applies.

## Inputs (read these in your own context)

- `scripts/run-design-batch-preparation-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-run-design/SKILL.md`: sections 1, 2 and 5.
- `skills/autometta-weekly-review/SKILL.md`: Procedure, step 7.
- `docs/setup.md`: section 6, Publish guard.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

One to three sentences per item, in the named place. Phrase them freely; the test looks for the elements, in one paragraph or list item each.

1. Run design, section 1, "Card scope" (P-20261212-88ef). A run worktree starts with the tracked files, the shared `state/` link and, where the subscriber has one, its `node_modules`; nothing else gitignored is there. Where a card needs a private or gitignored input or a local interpreter, prove from a fresh worktree of the base that each seat can reach it, and do so before queueing.
2. Fresh chat (P-20261219-8948). Run design, section 1, before the numbered steps: prepare a batch in a fresh chat from a written handover and keep the parent chat short. Weekly review, step 7: hand the approved set to `autometta-run-design` in a fresh chat, from a written handover of the decisions, the approved ids and the clone to use.
3. Backing up preparation (P-20261219-b1e9). Run design, section 1 steps: back up preparation commits by pushing to a private branch as they are integrated, and point to `docs/setup.md` for the route when a clone's push guard refuses. `docs/setup.md`: a new `###` subsection at the end of section 6 whose heading contains "preparation". It says to leave the clone's guard alone, to run from the main checkout after the usual push check, and to repeat after each round. It holds exactly one `bash` or `sh` block, which uses `$CLONE` and `$BATCH`, copies the clone's `cards/$BATCH` to `drafts/$BATCH` on `origin`, updates nothing else and leaves the main checkout's branch and files as they were.
4. Combined rehearsal (P-20261219-e317). Run design, section 1 steps: before admission, merge the cards' scratch stand-ins in queue order onto a disposable copy of the cards tip and run every card's Checks there one at a time. A conflict between stand-ins is resolved by hand; a red Check is a coupling to fix in the cards.
5. Timing (P-20261219-7439). Run design, section 1 steps: take timing figures in a quiet, serial pass after the drafts and cold reads have finished.
6. Spend basis (P-20261220-2d07). Run design, section 5, beside the batch estimate: where a comparable card has landed, take the spend basis from its measured cost in the cost log and name that card's stage id and figure in the run design. Keep the p95 headroom rule.
7. Reseated worker (P-20261130-58c5). Run design, section 2: when a batch reseats a card, probe the new worker's seat for hardware, network and packages, and update the card's `Requires` lines.

## Constraints

- Wording only. No script, schema, template or other skill changes.
- Leave sections 3, 4, "Recovery planning" and 6 of the run-design skill byte for byte as they are. In section 2 only add item 7.
- Leave the preparation trial sentence that opens section 5 alone. Card 377 ends the trial.
- Keep every numbered step already in section 1 and in the weekly review's Procedure, with its number.
- The backup route never suggests `--no-verify`, a forced push or a change to a clone's hooks.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust. No home directory path.

## Checks

- red: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/wake-owner-handoff-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/tick-headroom-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 7: both. Command: `bash scripts/run-design-batch-preparation-contract-smoke.sh CASE`, exit 0.

1. P-20261212-88ef: case `seat_inputs`.
2. P-20261219-8948: cases `fresh_chat_design` and `fresh_chat_review`.
3. P-20261219-b1e9: cases `backup_design` and `backup_commands`. The second runs the documented block against a clone whose hook refuses the push, twice, and requires the private remote to hold only `dev` and `drafts/demo` at the cards tip.
4. P-20261219-e317: case `combined_rehearsal`.
5. P-20261219-7439: case `quiet_timing`.
6. P-20261220-2d07: case `measured_basis`.
7. P-20261130-58c5, run-design half: case `reseated_worker`.
8. Both seats run every other Check and each exits 0.
9. The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA and confirms that only Path claims changed, that the sections and steps named in Constraints are unchanged, and that each added sentence says what its deliverable says.

## Contract test

- **Test file:** `scripts/run-design-batch-preparation-contract-smoke.sh`
- **Assertions digest:** `sha256:7c818f6c15f5a2bcb61ba3ff550a5960323bb84e3439508de534a8510919febf`
- **Oracle proof:** At `bd5202ad` the test exits 1 at `seat_inputs: section 1, per-seat inputs: no single paragraph or list item carries all of`. Each of the nine cases run alone also exits 1 there, `backup_commands` at `missing section \bpreparation\b` and the rest at their own missing paragraph. A throwaway stand-in passed all nine. Twenty-two single-change mutants of a stand-in each turned their own case red (for sixteen of them every other case was also run and stayed green), among them a rule placed in the wrong section, a push from the clone, a push to `dev`, a push of every branch, a checkout that moved the main checkout and `--no-verify` advice.
- **Residual risk:** The test finds elements and place, not good prose. Criterion 9 covers meaning and the untouched sections.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal done. The parent records the cold read and usage.

## Out of scope

- Ending the preparation trial (card 377), and the baseline script and hold report (card 378).
- A helper that merges stand-ins. P-20261219-e317 says one could be built; this card adds the step only.
- The card-review half of P-20261130-58c5 (card 370).
- Referee readiness and pipeline eligibility wording, which belong to other proposals.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker and verifier pair, from 2.1M measured for card 337 and 1.8M for card 333, both wording cards on the same pairing. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and output for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block of this card or a change outside scope fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Everything runs offline in temporary directories with disposable Git repositories. No Check needs the process table.
