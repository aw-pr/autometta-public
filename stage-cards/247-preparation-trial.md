# Stage card 247: A two-week preparation trial

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/247-preparation-trial
- **Proposal:** P-20261208-3678, P-20261206-5986
- **Capabilities:** orchestration
- **Depends on:** 246-card-time-check-updates
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md). A skill-text card keeps the same pairing; there is no reason for a frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 245, 250, 246 and 247 on 8 December 2026. One material finding (card 246: the oracle did not accept a harness path as a seeding seam) and five minor ones were folded into the cards and oracles before queueing.

## Surfacing concern

The 6 December review (P-20261206-5986, `docs/reviews/2026-12-08-preparation-yield.md`) found that preparation minutes show no link to first-attempt pass. The card or oracle defect rate also did not fall after the heavier checks (13% to 15%). On 8 December the operator approved a two-week trial (P-20261208-3678: "yes to the trial, card it with the rest; two weeks, rollback thresholds as stated in the change"). Carding 5986 against this card is its close. The trial does not apply to batch 245 to 254, which is prepared in full. It starts at the cutover that brings this card to canonical `dev`, and that date is not known when the card is written.

## Objective

The trial switch, and only the trial switch, so one revert undoes it. The card-review skill gains one section that states the trial. That section covers the tier definitions, the steps that become optional on ordinary cards and stay required on harness and UI cards, the gates kept on every card, the batch rules, the start date and both rollback thresholds. The oracle and run-design skills point at it where they ask for a cold read or size preparation.

## Inputs (read these in your own context)

- `docs/reviews/2026-12-08-preparation-yield.md` (Decision section)
- `docs/reviews/2026-12-08-batch-245-254-design.md` ("Preparation tier", the tier definitions)
- `skills/autometta-card-review/SKILL.md`, `skills/autometta-oracle/SKILL.md` (step 8), `skills/autometta-run-design/SKILL.md` (section 5)
- `scripts/preparation-trial-contract-smoke.sh` (this card's frozen oracle)
- `scripts/card-time-check-updates-contract-smoke.sh` (card 246's frozen oracle; must stay green)

## Deliverables

1. `skills/autometta-card-review/SKILL.md`: a new `## Preparation trial` section (the heading contains "trial"), placed before "Recovery limit". It contains:
   - **Tier definitions**, verbatim in substance from the design. A *harness card* is any card in the autometta repo, or any card whose deliverables include `scripts/`, `skills/`, `schemas/` or `templates/` of an Autometta install. A *UI card* has a criterion judged from rendered pixels, a browser or a native window (screenshots, Playwright, AppKit). A terminal UI is a UI card only when a criterion is judged from a live terminal render. An *ordinary card* is everything else.
   - **Optional steps:** the cold read, the regression rehearsal and claims closure are each optional on ordinary cards. Name each step in a sentence that says "optional" and "ordinary". All three stay required on harness and UI cards.
   - **Gates on every card:** strict lint (`card-lint.sh --strict`), `card-test`, the base-red proof, and the oracle's negative-case cross-check (card 246).
   - **Batch rules:** each batch is prepared in a fresh chat. Every card carries a preparation receipt naming the steps that ran. No new card-time checks are added while the trial runs.
   - **Dates:** the trial runs two weeks from the cutover that lands this card on canonical `dev`. A line `- **Trial start:** pending cutover` is set to the ISO date (YYYY-MM-DD) at cutover, with the end date 14 days later.
   - **Precedence:** while the trial runs, these ordinary-card exceptions override the claims-closure item in "1. Interview", the regression rehearsal in "2. The oracle" and the default cold read in "3. Cold read by the other family". Do not edit those sections; the trial section says it takes precedence.
   - **Measures and rollback:** first-attempt pass, card or oracle defect rate, and preparation tokens per card. Roll back (the optional steps become required again) if card or oracle defects exceed 20 per cent of stages, or first-attempt pass falls below 65 per cent, over the trial.
2. `skills/autometta-oracle/SKILL.md` step 8: the cold read stays the default, and is optional on an ordinary card while the preparation trial runs (point at the card-review section).
3. `skills/autometta-run-design/SKILL.md` section 5 (Spend plan): preparation is sized by tier while the trial runs, and an ordinary card need not allow for the optional steps (point at the card-review section).

## Constraints

Path claims: `skills/autometta-card-review/SKILL.md`, `skills/autometta-oracle/SKILL.md`, `skills/autometta-run-design/SKILL.md`.

- Reverting this card's commit must remove the trial and nothing else. Do not reword surrounding guidance. Cards 245 and 246 edit the same files before this card, and their text stays.
- Card 246's frozen smoke stays green: the oracle negative-case cross-check and the live-terminal seeding rule stay, and the retired GPT-6.1 Sol verifier rule stays gone.
- Keep every existing heading in the three skills (`## 1. Interview, briefly`, `## 3. Cold read by the other family`, `### Snapshot preparation usage`, `## Procedure` and the rest).
- No new card-time check, lint rule or script change.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None of them reads this card's claimed files.

## Checks

- red: bash scripts/preparation-trial-contract-smoke.sh
- red/green after 246-card-time-check-updates: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The green Checks after the frozen smoke are regressions that read the same files. The frozen oracle's seven cases are the whole of its coverage. `tiers_defined`, `optional_steps`, `deterministic_gates`, `batch_rules` and `dates_and_thresholds` read the trial section paragraph by paragraph for the terms listed in deliverable 1. The `Trial start` line must carry `pending cutover` or an ISO date. `other_skills_follow` reads oracle step 8 and run-design section 5 for "ordinary" and "trial". `kept_rules` checks that four existing headings and the strict-lint requirement remain; the verifier checks the rest of the headings by diff.
2. Card 246's frozen smoke passes.
3. The independent verifier reads the diff against the dispatch base. The trial text is one section plus the two pointers, and reverting the commit would leave cards 245 and 246's text intact. The tier definitions match the design, and the thresholds and two-week term match the Decision section of the yield review. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/preparation-trial-contract-smoke.sh`
- **Assertions digest:** `sha256:057a963cd593f461aeab5cd86606726f245caba87aa6fd027523990bc631508a`
- **Oracle proof:** On dev `a84d5c3` (cards 245, 250 and 246 queued but not landed), each case run alone: the five trial-section cases exit 1 at "card-review has no section whose heading names the preparation trial". `other_skills_follow` exits 1 at "oracle step 8 still asks for a cold read on every card". `kept_rules` passes, as a regression guard should. Positive control: a scratch section of about 30 lines of ordinary prose, plus one clause each in oracle step 8 and run-design section 5, passed all seven cases. It was then reverted. Card 246's smoke on that base still fails only on 246's own retired-rule case, which 246 lands first.

## Out of scope

Setting the trial start date (done at cutover by whoever runs it), measuring the trial, changing `card-lint.sh` or any script, and retiring the GPT-6.1 Sol verifier rule (card 246).

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and read only files in the worktree.

## Amendment, 22 December 2026

Card 377 (P-20261222-4fbb) settles the preparation rule after the trial. The operator approved the recommendation on 22 December 2026 ("okay gow with your recomednations and can yuo please fix all the issues").

- The renamed `tier_section` helper finds the heading "Preparation by card tier". The corresponding failure messages refer to the tier section.
- `batch_rules` retains the fresh chat and preparation receipt naming the steps that ran, and removes the requirement to freeze new card-time checks.
- `trial_ended` replaces `dates_and_thresholds` and requires the section to carry no trial reference, trial length, ISO date, rollback rule, 20 or 65 per cent threshold, or bar on new card-time checks.
- `other_skills_follow` requires "ordinary" and "optional" in oracle step 8, and "ordinary" and "tier" in run-design section 5. Both must be free of trial references.
- The expectations in `tiers_defined`, `optional_steps`, `deterministic_gates` and `kept_rules` are carried forward unchanged. The case count remains seven.

Digest before: `sha256:e0ecb53bdb683f727c2328a6b6ae9db3b62b2482a15ffff5d5fccb9d73661841`. Digest after: `sha256:057a963cd593f461aeab5cd86606726f245caba87aa6fd027523990bc631508a`.
