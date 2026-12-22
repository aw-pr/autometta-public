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
- **Also closes:** P-20261219-8948, P-20261219-b1e9, P-20261219-e317, P-20261219-7439, P-20261220-2d07, P-20261130-58c5, P-20261201-3365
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
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `d513732`; findings folded in at `488a736a`: the node_modules sentence made exact, amended tests in the combined rehearsal, the approved push-check backup route, the repair-route rule and named proof files.
- **Path claims:** skills/autometta-run-design/SKILL.md, skills/autometta-weekly-review/SKILL.md, docs/setup.md, scripts/run-design-batch-preparation-contract-smoke.sh

## Surfacing concern

Eight approved proposals each name a step of batch preparation that the run-design skill leaves out. At `bd5202ad` all eight are open in that skill.

- P-20261212-88ef: contract-crawler card 43 passed card-test, then neither seat had its private snapshot or local interpreter in the run worktree. Attempt 1 spent 2,598,373 tokens and produced no votes; the verifier recorded exit 127 for the missing interpreter and classed the failure `environment`.
- P-20261219-8948: batch 327 to 340 was prepared inside the weekly review chat. About 310M of its 336M preparation tokens were cached input, most of it that long chat re-read each turn.
- P-20261219-b1e9: the cards branch of that batch sat on one disk for over six hours, because the clone's own push guard accepts one dated branch only. On 22 December the lane branches of the next batch, `cards/b348-*`, were pushed to the private remote under their own names.
- P-20261219-e317: every card of that batch passed against its own stand-in. Only the merged stand-ins showed that card 331 turned card 334's frozen test red.
- P-20261219-7439: timing figures taken while browser proofs and a cold read shared the host had to be marked for re-measurement.
- P-20261220-2d07: the same batch's `scripts/tick.sh` cards were sized from a flat figure and cost about twice that on clean first attempts (18.7M, 17.9M, 7.9M and 7.5M measured for 331, 340, 327 and 330).
- P-20261130-58c5: an emergence-lab card written for a Claude training worker was reseated to Codex with no GPU or network line, and the new worker could reach neither the GPU nor the package index. This card takes the run-design half; card 370 owns the card-review half.
- P-20261201-3365: a Codex-only batch passed its worker and verifier pairing checks while its default referee still resolved to Claude. This card takes the run-design sentence; card 366 owns the script half.

## Objective

A parent that follows run design from top to bottom meets each of these eight rules at the step where it applies.

## Inputs (read these in your own context)

- `scripts/run-design-batch-preparation-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-run-design/SKILL.md`: sections 1, 2 and 5.
- `skills/autometta-weekly-review/SKILL.md`: Procedure, step 7.
- `docs/setup.md`: section 6, Publish guard.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

One to three sentences per item, in the named place. Phrase them freely; the test looks for the elements, in one paragraph or list item each.

1. Run design, section 1, "Card scope" (P-20261212-88ef). A run worktree starts with the tracked files, the shared `state/` link and, where the subscriber has a `node_modules`, a link to it, or a private copy when the card declares `Worktree dependencies: local-copy` (`ensure_run_worktree` in `scripts/tick.sh`). Nothing else gitignored is there. Where a card needs a private or gitignored input or a local interpreter, prove from a fresh worktree of the base that each seat can reach it, and do so before queueing.
2. Fresh chat (P-20261219-8948). Run design, section 1, before the numbered steps: prepare a batch in a fresh chat from a written handover and keep the parent chat short. Weekly review, step 7: hand the approved set to `autometta-run-design` in a fresh chat, from a written handover of the decisions, the approved ids and the clone to use.
3. Backing up preparation (P-20261219-b1e9), in the form approved on 22 December 2026. Run design, section 1 steps, in one item: back up the lane branches to the private remote under their own names, by the route in `docs/setup.md`; push only when `git-push-check` prints `PUSH`; on `ASK` or `HOLD` do not push, and report. `docs/setup.md`: a new `###` subsection at the end of section 6 whose heading contains "preparation". It says to leave the clone's guard alone, to run from the main checkout once for each lane branch, and to repeat after each round. It holds exactly one `bash` or `sh` block, which reads `$CLONE` and `$BRANCH`, fetches that branch from the clone, asks `git-push-check origin` about that same push, and pushes the branch to `origin` under its own name only when the verdict word is `PUSH`. Otherwise it prints the verdict and pushes nothing. It updates no other remote ref and leaves the main checkout's branch and files as they were.
4. Combined rehearsal (P-20261219-e317). Run design, section 1 steps: before admission, merge the cards' scratch stand-ins in queue order onto a disposable copy of the cards tip and run every card's Checks there one at a time. A conflict between stand-ins is resolved by hand; where a later card replaces an expectation by an authorised amendment, run the amended test in place of the old one and list the amendment; any other red Check is a coupling to fix in the cards.
5. Timing (P-20261219-7439). Run design, section 1 steps: take timing figures in a quiet, serial pass after the drafts and cold reads have finished.
6. Spend basis (P-20261220-2d07). Run design, section 5, beside the batch estimate: where a comparable card has landed, take the spend basis from its measured cost in the cost log and name that card's stage id and figure in the run design. Keep the p95 headroom rule.
7. Reseated worker (P-20261130-58c5). Run design, section 2: when a batch reseats a card, probe the new worker's seat for hardware, network and packages, and update the card's `Requires` lines.
8. Repair routes (P-20261201-3365). Run design, section 2: check the referee and fixer routes as well as the worker and verifier before a single-provider run.

## Constraints

- Wording only. No script, schema, template or other skill changes.
- Leave sections 3, 4, "Recovery planning" and 6 of the run-design skill byte for byte as they are. In section 2 only add items 7 and 8.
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

Seat for criteria 1 to 8: both. Command: `bash scripts/run-design-batch-preparation-contract-smoke.sh CASE`, exit 0.

1. P-20261212-88ef: case `seat_inputs`.
2. P-20261219-8948: cases `fresh_chat_design` and `fresh_chat_review`.
3. P-20261219-b1e9: cases `backup_design` and `backup_commands`. The second runs the documented block for five rounds beside a clone whose hook refuses the push. A stub `git-push-check` answers `ASK`, `HOLD`, nothing, then `PUSH` twice; the private remote must gain nothing for the first three and only the lane branch, at its tip, for the last two.
4. P-20261219-e317: case `combined_rehearsal`.
5. P-20261219-7439: case `quiet_timing`.
6. P-20261220-2d07: case `measured_basis`.
7. P-20261130-58c5, run-design half: case `reseated_worker`.
8. P-20261201-3365, run-design half: case `repair_routes`.
9. Both seats run every other Check and each exits 0.
10. The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA and confirms that only Path claims changed, that the sections and steps named in Constraints are unchanged, and that each added sentence says what its deliverable says.

## Contract test

- **Test file:** `scripts/run-design-batch-preparation-contract-smoke.sh`
- **Assertions digest:** `sha256:d7d4ec966e51ba00a0b65f71b0a033438ad5455f218a0d997257048be7956dd6`
- **Oracle proof:** At `bd5202ad` the test exits 1 at `seat_inputs: section 1, per-seat inputs: no single paragraph or list item carries all of`. Each of the ten cases run alone also exits 1 there, `backup_commands` at `missing section \bpreparation\b` and the rest at their own missing paragraph. A throwaway stand-in passed all ten. Thirty-two single-change mutants of a stand-in each turned their own case red and no other, all on the final stand-in, among them a rule placed in the wrong section, a push from the clone, a push to `dev`, a push of every branch, a checkout that moved the main checkout, a push on any verdict, `PUSH` matched inside another verdict's reason and `--no-verify` advice. Author scratch, not committed: `apply374.py` (stand-in), `mut374.py`, `mut374-final.log`, `regress-final.log`.
- **Residual risk:** The test finds elements and place, not good prose. Criterion 10 covers meaning and the untouched sections. The backup fixture uses a stub checker and a main checkout with no hooks, so it does not prove that the route is compatible with the real push guard or with what `git-push-check` says on this machine. The attending chat reads the real verdict each time.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal done. The parent records the cold read and usage.

## Out of scope

- Ending the preparation trial (card 377), and the baseline script and hold report (card 378).
- A helper that merges stand-ins. P-20261219-e317 says one could be built; this card adds the step only.
- The card-review half of P-20261130-58c5 (card 370).
- The script half of P-20261201-3365 (card 366).
- Pipeline eligibility wording (P-20261218-f470).

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker and verifier pair, from 2.1M measured for card 337 and 1.8M for card 333, both wording cards on the same pairing. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and output for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block of this card or a change outside scope fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Everything runs offline in temporary directories with disposable Git repositories. No Check needs the process table.
