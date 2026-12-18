# Stage card 337: Correct six gaps in the yolo, card-review and run-design skills

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/337-skill-wording-truth-ups
- **Proposal:** P-20261216-e1f2
- **Also closes:** P-20261215-da1c, P-20261211-acb8, P-20261128-5bf4, P-20261128-c4b3, P-20261208-3894
- **Source:** Weekly review, 18 December 2026.
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles bounded prose edits to three skills against a frozen test. Opus 5.5 reads the diff against each approved scope and the constraints the test cannot measure. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-a.review, read-only without execution. No contradiction found. The frozen test covers the wording in part; criteria assign placement, preserved sections and authority limits to the verifier's diff review.
- **Path claims:** skills/yolo/SKILL.md, skills/autometta-card-review/SKILL.md, skills/autometta-run-design/SKILL.md, scripts/skill-wording-truth-ups-contract-smoke.sh

## Surfacing concern

Six approved proposals each found a place where a skill tells an unattended or delegated chat to do something that costs a run: appending to a card while its fix loop is open, restoring source files inside a checkout, splitting an auth reference in a cold-read command, listing the reader's own sandbox limits as card blockers, keeping lane worktrees in session scratch, and omitting `Depends on` for a card whose Checks run an earlier card's contract. All six are wording. The test measures the required elements of each instruction. It does not measure the exact sentences, so a worker may phrase them freely.

At the base each item is open, and three are partly covered elsewhere. `skills/autometta-escalations/SKILL.md` ("Amend a card only before a fix round is dispatched or after it is collected") says that amending a card while a fix round is in flight makes the tick refuse the reassessment and close the loop as `fix-refused`. That covers the chat with the operator present, and `skills/yolo/SKILL.md` has no such rule: its card-defect row tells the chat to append regardless, and the new "Parking an open fix loop" section is about holds, not amendments. `skills/autometta-run-design/SKILL.md` section 1 step 2 already puts lane worktrees in a parent directory "outside the checkouts" and `skills/autometta-card-review/SKILL.md` section 1 item 3 already commits the draft card and oracle before the cold read, but neither names session scratch or commits each card as it is written. The re-pin paragraph in run-design section 4 and the `red/green after` note in `templates/stage-card.md` cover a card that changes an earlier card's frozen result, not a new card whose Checks run an earlier card's contract. The proposal says strict lint refuses a Check that runs an earlier card's contract without `Depends on`. Lint refuses only a qualified `red/green after STAGE-ID:` row whose stage is missing from `Depends on` (`scripts/card-lint.sh`, `declared_checks`), and item 6 is worded to that.

## Objective

Correct the six gaps in the yolo, card-review and run-design skills as wording only.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md`: the Deciding alone section and its table, "Parking an open fix loop", Hand-back.
- `skills/autometta-escalations/SKILL.md`: how an episode's fix loop is read and what an amendment during a round does.
- `skills/autometta-card-review/SKILL.md`: the opening paragraph and section 3.
- `skills/autometta-run-design/SKILL.md`: section 1 steps 2 and 3, and section 3.
- `scripts/auth-route.sh`: the header comment shows the resolver prints one reference per line, and what each mode emits.
- `scripts/yolo-start-checks-contract-smoke.sh` and `scripts/yolo-park-card-defect-contract-smoke.sh`: they pin text in the yolo skill that this card must leave unchanged.
- `scripts/skill-wording-truth-ups-contract-smoke.sh`: the frozen test. Read it, do not edit it.

## Deliverables

1. `skills/yolo/SKILL.md`, fix loop and amendment (P-20261216-e1f2). Say that while the stage's fix loop is open, the chat records the proposed amendment in the run log or the proposals ledger and leaves the card alone, and appends `propose-amendment` once the loop is closed. Say why in one sentence: the append changes the card and the tick refuses the round's reassessment. Say what happens if the loop is still open at hand-back. Put this in prose beside the Deciding alone table. Leave the table rows byte-identical: `scripts/yolo-start-checks-contract-smoke.sh` pins their hash.
2. `skills/yolo/SKILL.md`, restored trees (P-20261215-da1c). Add one instruction to the Deciding alone list: a restored source or executable snapshot lives outside the subscriber checkout, every run worktree and `state/`, which run worktrees link to, and the run log entry says where it was put.
3. `skills/autometta-card-review/SKILL.md`, auth references (P-20261211-acb8). In section 3, replace the example that expands `$auth_pairs` unquoted with one that builds an array holding one element per nonempty resolver line and passes `"${array[@]}"` to `op-fetch`. Do the same for the Codex-seat form. Give the reason in a clause: a reference can contain spaces. The example must work when pasted into bash and into zsh. Use no real reference, vault, account or path.
4. `skills/autometta-card-review/SKILL.md`, reader seat limits (P-20261128-5bf4). In section 3, add to the cold-read prompt that the reader's seat is read-only, that failing to write temporary, build or cache files, to bind a port or to find the card on the base branch is a limit of its seat and not a card defect, that such items go under a separate SEAT heading, and that BLOCKERS holds only what would stop a dispatched verifier holding the card's declared flags.
5. `skills/autometta-card-review/SKILL.md` and `skills/autometta-run-design/SKILL.md`, lanes (P-20261128-c4b3). Each says a delegated author's lane worktree sits beside the repo and never in a session scratch or temporary folder, and that each card and its test are committed as soon as each is written. In run-design, put this in section 1 steps 2 and 3. In card-review, put it in the opening paragraph beside the delegated-author sentence.
6. `skills/autometta-run-design/SKILL.md`, dependency naming (P-20261208-3894). In section 3, say that a card whose `## Checks` run an earlier batch card's contract before that card lands writes the row as `red/green after STAGE-ID:` and names that card under `Depends on`, and that strict lint refuses a qualified row whose stage is missing from `Depends on`. Say that in a serial batch each card names every earlier card whose contract its qualified Checks run. Do not say lint refuses an unqualified Check, because it does not.

## Constraints

- Wording only, in the three skill files. Do not change a script, a schema, a template or `docs/`. `propose-amendment`, reassessment and the fix loop are unchanged.
- Leave section 4 of `skills/autometta-run-design/SKILL.md` (the parallelism plan and its landing policy) exactly as it is. A later card settles that text.
- Add no card-time check or new required step to the card-review skill. The preparation trial runs until 22 December and forbids it. Every card-review edit is guidance for steps that already exist.
- Do not widen what an unattended chat may do alone. Appending `propose-amendment` after the loop closes is the existing authority.
- Leave the "Parking an open fix loop" section, the Hard stops list, the Standing authority bullets and the Deciding alone and Halts table rows unchanged.
- No example names a real reference, vault, account or path. Use obvious placeholders if one is needed.
- Prose in British English, with no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- red: bash scripts/skill-wording-truth-ups-contract-smoke.sh auth_one_element_per_reference
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/yolo-stale-quota-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check from the checkout root. The first two exit zero on the candidate and the other nine stay exit zero. The second runs the auth example case alone, so a seat that cannot start the example reports it separately from the assertion. Judging seat: both. Evidence: the eleven exit statuses. The frozen test has nine cases, one per item and constraint it can measure, and each case needs every listed element in one paragraph, list item or table row.
2. The verifier runs `git diff <dispatch-base-sha> -- skills/yolo/SKILL.md` and cites the change against deliverables 1 and 2. The Deciding alone table rows, the "Parking an open fix loop" section, the Hard stops list and the Standing authority bullets are byte-identical to the base. The new text does not let an unattended chat do anything it could not before.
3. The verifier runs `git diff <dispatch-base-sha> -- skills/autometta-card-review/SKILL.md` and cites the change against deliverables 3, 4 and 5. Neither example expands an auth reference unquoted, both build the array one element per nonempty line, and neither names a real reference, vault, account or path. No new required step, command or check appears: every added sentence guides an existing step.
4. The verifier runs `git diff <dispatch-base-sha> -- skills/autometta-run-design/SKILL.md` and cites the change against deliverables 5 and 6. Section 4 is byte-identical to the base.
5. The verifier runs `git diff --name-only <dispatch-base-sha>` and confirms only the three skill files changed, with the contract test untouched.

## Contract test

- **Test file:** `scripts/skill-wording-truth-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:c86dfdc0851d0a44dadd65b01930fdccd5493990f792790caad5134fe9310c82`
- **Oracle proof:** At base `69c2a725`, `bash scripts/skill-wording-truth-ups-contract-smoke.sh` exits 1 at `fix_loop_amendment`: no single paragraph, list item or row carries the propose-amendment, fix loop, open, run log, ledger, closed and leave-the-card-alone elements. Each case run alone on the base fails at its own assertion except `no_real_reference`, which passes on the base as a regression control. `auth_one_element_per_reference` fails at "the example passed ['EXAMPLE_REF=placeholder', 'value', 'with', 'spaces'] to op-fetch", because bash split the reference into four arguments. Two scratch stand-ins, neither committed: one of the six edits makes all nine cases pass in bash and zsh and 27 single-element mutants of it each turn exactly their own case red; a second written from the Deliverables sentences as phrased on this card (third person, passive, a fenced example block) also passes all nine.
- **Residual risk:** Not testable offline from the skills alone, so judged by the diff in criteria 2 to 5: section 4 of run-design unchanged, no new card-time check, the yolo table and parking section unchanged (the last is also pinned by `scripts/yolo-start-checks-contract-smoke.sh` and `scripts/yolo-park-card-defect-contract-smoke.sh`), and the quality of each added sentence. The auth example is executed in bash and in zsh when `/bin/zsh` exists, with a stub resolver and a stub `op-fetch`. No real route is touched.
- **Preparation receipt:** Harness class. Claims checked against the three skills at the base, shared baseline read, regression smokes rehearsed on a scratch stand-in. Cold read pending, parent.

## Out of scope

- Any change to `propose-amendment`, reassessment, the fix loop, `scripts/card-lanes.sh` or `scripts/auth-route.sh`.
- Section 4 of the run-design skill.
- Where cold reads and lane briefs are stored. P-20261128-c4b3 also proposed that, and the approved scope covers only the lane location and committing each card as written.
- Hashes and a location note for restored trees beyond naming where they were put. The approved scope for P-20261215-da1c is the location rule.
- A new card-time check of any kind, including any new triage step for the cold reader's SEAT items beyond what the prompt asks.
- The card-defect row of the yolo Deciding alone table. `scripts/yolo-start-checks-contract-smoke.sh` pins its hash, so the row stays as it is and the new paragraph qualifies it.
- The `escalations-and-yolo-guidance` smoke, which already exits non-zero on the base.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only the Path claims may change, and the frozen block may not. Missing evidence, skipped criteria, altered frozen blocks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

The test builds its own temporary home, controller directory and example files. It needs no network, provider or live service.
