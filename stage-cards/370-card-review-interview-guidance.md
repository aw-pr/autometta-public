# Stage card 370: The card interview asks what recent attempts lost for want of asking

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/370-card-review-interview-guidance
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261220-4125
- **Also closes:** P-20261220-ee7e, P-20261216-077e, P-20261130-58c5, P-20261115-0221, P-20261221-cb41, P-20261130-d6c3, P-20261124-83fa, P-20261219-6e84, P-20261220-ab19, P-20261124-31a4, P-20261110-2c5b, P-20261218-60df, P-20261215-99fc, P-20261214-daab, P-20261218-43ca, P-20261122-602f, P-20261214-506b, P-20261208-3e94, P-20261219-8f03 (already merged into P-20261220-4125), P-20261130-8771, P-20261221-c871, P-20261126-e4a4, P-20261220-f711, P-20261127-75a5, P-20261125-60d2
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** skills/autometta-card-review/SKILL.md, scripts/card-review-interview-guidance-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles bounded prose edits against a frozen test. Opus 5.6 reads the diff from the other family for meaning the test cannot measure. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at ac0146f; findings folded in at 1e87cf7f: test requires `autometta init`, controls and charts; evidence file names.

## Surfacing concern

Twenty-six proposals each trace a lost attempt, a wrong verdict or wasted preparation to a question the card interview did not ask. Three examples. Emergence-lab card 220 required four samples where the kernel and renderer both clamp to eight, and the first verdict failed after 22.7M tokens. Promo-flow card 56 gave the worker an index-only untrack that the worker prompt forbids. Emergence-lab card 170 fixed a chart range and also listed a look that range forces as a failure. At base `bd5202ad` the skill has none of the 26 rules. `P-20261218-43ca` is half done: `card-test` already names each row it skips, so only the skill sentence remains.

Six ids have a second half in another skill or script, owned by other cards of this batch. Each is marked "card-review half" or "main half" below, and this card closes only that half.

## Objective

Fold the 26 rules into the existing steps of the card-review skill, where a reader meets each one when it applies.

## Inputs (read these in your own context)

- `skills/autometta-card-review/SKILL.md`
- `scripts/card-review-interview-guidance-contract-smoke.sh`: the frozen test. Read it, do not edit it.
- `scripts/oracle-and-card-review-guidance-contract-smoke.sh`: it pins interview items 10 and 11 byte for byte and next to each other.
- `scripts/skill-wording-truth-ups-contract-smoke.sh`: it pins parts of the opening guidance and section 3.

## Deliverables

1. `skills/autometta-card-review/SKILL.md`: the 26 rules below, each in the place named. Item numbers refer to the numbered list in "1. Interview, briefly". Item 12 is one new item directly after "Amendment authority", with a bold title.

| # | Proposal | Place | What the rule says | Case |
|---|---|---|---|---|
| 1 | P-20261220-ee7e | Opening guidance, before section "Preparation must earn its cost" | The brief for delegated evidence work says: commit with `agent-whoami`; never bypass a Git hook (`--no-verify`, `core.hooksPath`), leaving refused work uncommitted and reported; stop only processes the subagent started, by PID and never by pattern. | `delegated_brief` |
| 2 | P-20261216-077e | Item 1, Outcome | Read an existing helper named in the Objective against the card's own Constraints before freezing, and resolve any conflict on the card. | `named_reuse` |
| 3 | P-20261130-58c5 | Item 2, Seat per criterion | When a card is reseated, probe the new worker's seat as well as the judging seat for hardware, network and package access. | `reseated_worker` |
| 4 | P-20261115-0221 | Item 2 | A deliverable that needs a Git index change (`git rm --cached`, `git mv`, `git update-index`) goes to the orchestrator before queueing, because the worker may not make it. | `index_steps` |
| 5 | P-20261221-cb41 | Item 2 | For each command that starts or reuses a server, Regression commands included, name the port and check what is listening. A suite that would reuse a running server gets its own port and config, run green once. | `server_ports` |
| 6 | P-20261130-d6c3 | Item 2 | Trace each UI interaction a criterion names to the oracle action or worker capture that performs it. Where the verifier can only inspect a capture, the card names the file and the role that makes it. | `traced_interaction` |
| 7 | P-20261124-83fa (card-review half) | Item 2 | For a UI card, ask which browser the operator reviews in, and run the rendered checks there as well as in Chromium. | `operator_browser` |
| 8 | P-20261219-6e84 (card-review half) | Item 2 | On a criterion that reads wall-clock or frame time the verifier's run decides and the worker records readings. The card never asks for a pass from each. | `timed_verdict` |
| 9 | P-20261220-ab19 (card-review half) | Item 2 | The quiet check before a timed read names the processes using the GPU, a local training run included. | `gpu_quiet_check` |
| 10 | P-20261124-31a4 (card-review half) | Item 3, Baseline | Baseline counts, `Oracle proof`, `Cold read` and preparation lines are written only once the evidence exists, and read `pending` until then. | `pending_claims` |
| 11 | P-20261110-2c5b | Item 3 | Check each swept, preset or manual setting against the minimum, maximum and clamps in the code it drives, renderer included. Read back the effective value of a manual setting. | `parameter_range` |
| 12 | P-20261218-60df | Item 3 | For a promised literal command such as `node script.ts`, confirm that every import, landed prerequisites included, resolves under that runtime. | `promised_runtime` |
| 13 | P-20261215-99fc | Item 3 | Say whether preserving frozen contracts means unchanged bytes or a green run, and list each regression that must be green in `## Checks`. | `preserve_or_green` |
| 14 | P-20261214-daab (card-review half) | Item 3 | Where validation is expensive, name the small iteration sample, the final matrix by runtime and seat, and the changes that invalidate a result. | `iteration_and_matrix` |
| 15 | P-20261218-43ca | Item 3 | A repo that holds the contract but has no `state/state.yaml` may card its first batch before it subscribes. `card-test` skips its `red/green after` rows, so rerun it after `autometta init` and before queueing. | `before_subscription` |
| 16 | P-20261122-602f | Item 4, Surfaces | When a card adds a mode or view to an existing UI, name the engine it reuses and list the behaviours that carry over (motion, precision, controls, charts), each with an assertion. | `reused_engine` |
| 17 | P-20261214-506b | Item 9, Restore and re-brief steps | When a source changes format, reread the manual evidence wording on every dependent card and name the representation the verifier should expect. | `format_change` |
| 18 | P-20261208-3e94 | Item 12, new | Word an absence rule by what the change adds, and name the files that keep existing references. | `diff_scoped_absence` |
| 19 | P-20261220-4125 | Item 12, new | For a rule no frozen case exercises, list its triggers by name (display controls, kinds of failure) and say for each: applies, falls back or out of scope. | `named_triggers` |
| 20 | P-20261219-8f03 (merged into P-20261220-4125) | Item 12, new | A keyboard rule says what happens with a modifier key held and with focus in a text or range input. | `keyboard_modifiers` |
| 21 | P-20261130-8771 | Item 12, new | Check that the card's own defaults and fixed ranges can avoid every look it calls a failure. | `failure_looks` |
| 22 | P-20261221-c871 (main half) | Item 12, new | Before queueing a criterion judged from generated frames, open those frames from the base and from a passing build. The criterion says what each named defect looks like and what is present on both that could be mistaken for it. | `reference_frames` |
| 23 | P-20261126-e4a4 (card-review half) | Item 12, new | Restate an absolute non-interference rule as which paths may do the work, and that a delay or failure there leaves the protected outputs unchanged. | `non_interference` |
| 24 | P-20261220-f711 | Item 12, new | Where the verifier reads prose for truth, the worker lists each changed sentence that states a number or rate beside the code line it rests on. | `numeric_prose` |
| 25 | P-20261127-75a5 (card-review half) | Section 2, beside the grammar-table rule | For a state machine more than one actor can move, add a grid of phase by actor: who may move each phase, and what the other must reread first. | `phase_by_actor` |
| 26 | P-20261125-60d2 | Section 3, beside "Fold each material item" | A folded item that changes what a criterion requires is frozen again as an assertion or written as a named verifier check. | `folded_requirement` |

The wording is the worker's. The test looks for the elements of each rule within three consecutive sentences in the place named, and does not pin a sentence. Merge neighbouring rules where that reads better.

## Constraints

- Change only `skills/autometta-card-review/SKILL.md`. Leave the frozen test as it is.
- Leave interview items 10 and 11 and the "Preparation trial" section, if it is present, byte-identical. A later card settles the trial. If the section's line about adding no new card-time checks is still there, it does not bar this card: the operator approved these rules and the trial has ended.
- Do not renumber items 1 to 11, and add no new level-2 or level-3 heading.
- Use one to three sentences per rule. Add at most 100 lines in all.
- Add no rule that the table does not list. Do not name proposal ids or card numbers in the added prose.
- Prose in British English, with no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/prep-meter-passive-contract-smoke.sh
- green: bash scripts/tick-headroom-contract-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh

## Acceptance criteria

Criteria 1 to 26 follow the table row by row.

1. P-20261220-ee7e. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh delegated_brief` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 1 asks.
2. P-20261216-077e. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh named_reuse` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 2 asks.
3. P-20261130-58c5. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh reseated_worker` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 3 asks.
4. P-20261115-0221. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh index_steps` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 4 asks.
5. P-20261221-cb41. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh server_ports` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 5 asks.
6. P-20261130-d6c3. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh traced_interaction` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 6 asks.
7. P-20261124-83fa (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh operator_browser` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 7 asks.
8. P-20261219-6e84 (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh timed_verdict` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 8 asks.
9. P-20261220-ab19 (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh gpu_quiet_check` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 9 asks.
10. P-20261124-31a4 (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh pending_claims` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 10 asks.
11. P-20261110-2c5b. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh parameter_range` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 11 asks.
12. P-20261218-60df. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh promised_runtime` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 12 asks.
13. P-20261215-99fc. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh preserve_or_green` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 13 asks.
14. P-20261214-daab (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh iteration_and_matrix` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 14 asks.
15. P-20261218-43ca. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh before_subscription` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 15 asks.
16. P-20261122-602f. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh reused_engine` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 16 asks.
17. P-20261214-506b. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh format_change` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 17 asks.
18. P-20261208-3e94. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh diff_scoped_absence` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 18 asks.
19. P-20261220-4125. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh named_triggers` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 19 asks.
20. P-20261219-8f03 (merged into P-20261220-4125). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh keyboard_modifiers` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 20 asks.
21. P-20261130-8771. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh failure_looks` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 21 asks.
22. P-20261221-c871 (main half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh reference_frames` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 22 asks.
23. P-20261126-e4a4 (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh non_interference` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 23 asks.
24. P-20261220-f711. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh numeric_prose` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 24 asks.
25. P-20261127-75a5 (card-review half). Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh phase_by_actor` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 25 asks.
26. P-20261125-60d2. Both seats run `bash scripts/card-review-interview-guidance-contract-smoke.sh folded_requirement` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 26 asks.
27. Both seats run every Check and observe exit 0 on the candidate.
28. The verifier reads the diff of `skills/autometta-card-review/SKILL.md` and confirms the Constraints: items 10 and 11 and any "Preparation trial" section unchanged, no new heading, no renumbering, at most 100 added lines, and no rule outside the table. The candidate changes no other file. The candidate's own changes are the working tree against the commit the run worktree sits on, new files included.

## Contract test

- **Test file:** `scripts/card-review-interview-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:02f49c00ce8caa62771a71c9634169373c677afd8222d1088f3adf28fc1ddded`
- **Oracle proof:** At base `bd5202ad`, `bash scripts/card-review-interview-guidance-contract-smoke.sh` exits 1. The first failing assertion is `delegated_brief`: no three consecutive sentences of the opening guidance carry the brief, `agent-whoami`, hook, uncommitted and PID elements. All 26 cases run alone on the base fail at their own assertion. Two scratch stand-ins with different wording pass all 26. Removing one element from a stand-in turned only its own case red, for every case. The same rules placed at the end of the skill, or inside an HTML comment, turned all 26 red. All 26 pass with the "Preparation trial" section removed. Evidence, author scratch, not committed: `apply370.py`, `mutants.py`, `mutants.log`, `standin-interview-guidance.log`, `alt-interview-guidance.log`, `ct-370-card-review-interview-guidance.log`.
- **Residual risk:** The test finds elements, not meaning. A sentence that carries the words and says the opposite would pass, so criteria 1 to 26 also ask the verifier to read each rule.
- **Preparation receipt:** Harness card. Proposals checked against the skill at the base. Claims closure, base red, negative controls, regression rehearsal on a stand-in, strict lint and card-test ran. Cold read recorded above.

## Out of scope

- The oracle, run-design and requeue skills, `scripts/card-lint.sh`, `templates/` and `docs/`. The other halves of split proposals belong to their owning cards.
- Claims closure (item 5), the scope check and the prompt templates. Card 371 owns those.
- Ending the preparation trial.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record the revision, command, status and result. The verifier checks the frozen digest and reads the full diff. Missing evidence, a changed frozen block or a change outside the listed files fails the stage. The listed cases are the whole list. Put anything further in `additional_findings`.

## Family-specific notes

None. The test reads repository files with a temporary home. It needs no network, provider, browser or process table.
