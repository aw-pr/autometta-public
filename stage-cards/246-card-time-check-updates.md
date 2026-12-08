# Stage card 246: Card-time checks follow the 8 December review

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/246-card-time-check-updates
- **Proposal:** P-20261207-50a3, P-20261206-c521
- **Capabilities:** orchestration
- **Depends on:** 245-prep-meter-continues
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md). A skill-text card with one lint change keeps the same pairing; there is no reason for a frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 245, 250, 246 and 247 on 8 December 2026. One material finding (card 246: the oracle did not accept a harness path as a seeding seam) and five minor ones were folded into the cards and oracles before queueing.

## Surfacing concern

Three card-time rules need updating after the 8 December weekly review. Cat-herdr card 44's oracle forbade the repo name in every child row and then required it in one child row. Lint, card-test and the base red all passed because the red stopped at case 1, and a Sol attempt (about 630k tokens) was spent finding the contradiction (P-20261207-50a3). Cat-herdr card 38 asked the verifier to observe populated tmux rows without naming how to seed them, which cost a referee round and more than twice the spend basis (P-20261206-c521). The "prefer GPT-6.1 Sol as verifier" rule and its `card-lint` `verifier-model` NOTE are moot: GPT-6.2 Sol verdicts fell from 57 to 9 (`docs/reviews/2026-12-08-preparation-yield.md`, finding 7). The operator approved all three on 8 December. These rules hold whatever the preparation trial (card 247) decides.

## Objective

The oracle skill tells the author to cross-check each negative case against later positive cases on the same rows. The card-review interview requires a live-terminal criterion to name how the verifier seeds rows. The GPT-6.1 Sol verifier preference and its lint NOTE are gone.

## Inputs (read these in your own context)

- `skills/autometta-oracle/SKILL.md` ("Procedure", step 4)
- `skills/autometta-card-review/SKILL.md` ("1. Interview, briefly", item 2)
- `skills/autometta-run-design/SKILL.md` (section 2, "Prefer GPT-6.1 Sol to GPT-6.2 Sol as verifier")
- `scripts/card-lint.sh` (the `verifier-model` NOTE)
- `scripts/card-lint-smoke.sh` (unfrozen tail after line 232 asserts the NOTE)
- `scripts/tier-checks-contract-smoke.sh` (card 205's frozen smoke, amended on this card's base, see Constraints)
- `scripts/card-time-check-updates-contract-smoke.sh` (this card's frozen oracle)
- `docs/reviews/2026-12-08-preparation-yield.md`

## Deliverables

1. `skills/autometta-oracle/SKILL.md`: a bullet in Procedure step 4. For each negative assertion ("does not contain X", "never X"), the author looks for later positive cases that require X on a row in the same set. The author either proves the later case reachable in the base red's environment or reasons it through on the card. Cite cat-herdr card 44.
2. `skills/autometta-card-review/SKILL.md`: in "1. Interview, briefly", item 2 (seat per criterion), a criterion judged by observing a live terminal (tmux) with populated rows names how the verifier seeds those rows: a fixture collector, a harness path, or a seeded replay script shipped with the card. Cite cat-herdr card 38. Remove the sentence "For a Codex verifier seat choose GPT-6.1 Sol, not GPT-6.2 Sol (autometta-run-design section 2; P-20261130-4abc)."
3. `skills/autometta-run-design/SKILL.md`: remove the "Prefer GPT-6.1 Sol to GPT-6.2 Sol as verifier" paragraph, including its `verifier-model` sentence. Keep "Place Fable and Astra by role, not by price".
4. `scripts/card-lint.sh`: remove the `verifier-model` NOTE and its comment. No other check changes.
5. `scripts/card-lint-smoke.sh`: outside its frozen block (after the END marker), replace the three `verifier-model` variants with one assertion that a GPT-6.2 Sol verifier card prints no `verifier-model` note and is reported OK. Do not touch the frozen block.

## Constraints

Path claims: `skills/autometta-oracle/SKILL.md`, `skills/autometta-card-review/SKILL.md`, `skills/autometta-run-design/SKILL.md`, `scripts/card-lint.sh`, `scripts/card-lint-smoke.sh`.

- Card 205's frozen smoke stays green unchanged. The orchestrator already amended it on this card's base (commit `cd56a04`, card 205 Amendment): its one assertion requiring the NOTE was removed and its absence assertions remain.
- The cold-read command in card-review section 3 (`-m gpt-6.1-sol`) chooses the cold reader, not a verifier. Leave it.
- Edit card-review only in "1. Interview, briefly". Card 245 edits "Snapshot preparation usage" before this card; card 247 edits the preparation tiers after it. Keep every existing `##` heading.
- No new card-time check beyond the two rules above (the trial in card 247 freezes the set).
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `card-check-contract-smoke.sh` and `shared-preflight-contract-smoke.sh` exercise `scripts/card-lint.sh` and are red on base for reasons unrelated to the `verifier-model` NOTE; their first failures must not change.

## Checks

- red: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The green Checks after the frozen smoke are regressions that read the same files. The frozen oracle's four cases are the whole of its coverage. `lint_note_retired`: a GPT-6.2 Sol verifier card is OK under `--strict` with no `verifier-model` text, and a GPT-6.1 Sol control is OK. `skills_rule_retired`: run-design no longer prefers GPT-6.1 Sol or names `verifier-model` or P-20261130-4abc, card-review no longer chooses GPT-6.1 Sol for a Codex verifier seat or cites 4abc, and run-design keeps the Fable and Astra paragraph. `oracle_negative_crosscheck`: one paragraph of oracle Procedure names a negative case, later or positive cases, the same rows, and reachability or reasoning. `review_live_terminal_seeding`: one paragraph of the card-review interview names a live terminal (or tmux or populated rows), seeding, the verifier, and a fixture, harness, script or replay seam.
2. `scripts/card-lint-smoke.sh` passes, with its frozen block unchanged and its tail asserting the NOTE is absent.
3. The independent verifier reads deliverables 1 and 2 for the rules above and the cited cards, and checks that the diff adds no other card-time check. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/card-time-check-updates-contract-smoke.sh`
- **Assertions digest:** `sha256:50bf5b812f18beab72e82365f70ad9b57d3c4fb41ea5c719e508ff3a2591a3b0`
- **Oracle proof:** On dev `cd56a04` (card 205's amendment, after cards 245 and 250), each case run alone exits 1. `lint_note_retired` reached the real `card-lint.sh`, which printed "verifier-model: GPT-6.2 Sol ... prefer GPT-6.1 Sol" on an otherwise OK card. `skills_rule_retired` failed at "run-design still prefers GPT-6.1 Sol as verifier". `oracle_negative_crosscheck` failed at "Procedure has no step cross-checking a negative case". `review_live_terminal_seeding` failed at "interview does not require a live-terminal criterion to name how the verifier seeds rows". Positive control: a scratch edit applied deliverables 1 to 4 in about a dozen lines of ordinary prose. All four cases passed and card 205's smoke stayed green. `card-lint-smoke.sh` then failed at its unfrozen `verifier-model` tail, which is deliverable 5. The edit was reverted. Re-frozen before queueing after the cold read (previous digest `sha256:dc41124541a20d1e1330aae02708c82bd20b3bf7a4b3bbfc84dc6a42e2da31bd`); the base red is unchanged.

## Out of scope

The preparation trial and tier definitions (card 247), declared seat gaps (card 248), the cold reader's model, and any rule about who may verify. The batch's own "do not use GPT-6.2 Sol as verifier" instruction is an operator instruction for this run, not a skill rule.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and read only files in the worktree and a temporary Git repository.
