# Stage card 371: Card review follows changed output, scopes a live candidate and replays documented commands

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/371-card-review-claims-scope-and-replay
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261214-8dc9
- **Also closes:** P-20261123-a56f, P-20261207-8288 (already merged into P-20261123-a56f), P-20261117-4295, P-20261112-fcf8, P-20261201-46da, P-20261218-b4b0, P-20261219-be81, P-20261218-cbf3, P-20261219-5370, P-20261221-5428, P-20261124-1453, P-20261117-1d0f, P-20261219-700d, P-20261123-575b
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 373-oracle-browser-timing-and-ports, 370-card-review-interview-guidance
- **Scope:** skills/autometta-card-review/SKILL.md, templates/verifier-prompt.md, templates/worker-prompt.md, scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles bounded prose edits against a frozen test. Opus 5.6 reads the diff from the other family for meaning the test cannot measure. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at ac0146f; findings folded in at bb0e3a89: ancestry wording, dependency on 373, test requires card-test's limit, no worker rule removed, lint interval, evidence file names.

## Surfacing concern

Claims closure greps the consumers of a changed symbol and stops there. Fin-ops card 17 changed a default that two unit tests asserted exactly, and lost 3.6M tokens. Contract-crawler card 11 added a timestamp to rows that a test compares byte for byte. Promo-flow card 113 missed a search index built from the graph it changed.

The scope advice in the same step is wrong for a live run. It prefers `git diff --name-only "$dispatch_base" HEAD`, which is empty while the worker's output is uncommitted (promo-flow 97, emergence-lab 220 and 221). For a pipeline tail rebased onto its landed head, a diff from the dispatch base also lists the head's files (stages 333 and 337). Stages 333 and 337 passed because their verifiers worked this out alone. The run worktree's `HEAD` is the right base, because the tick rebases the tail onto the base branch tip and leaves its work uncommitted (`scripts/tick.sh`, the `git -C "$work_dir" rebase "$base_branch"` step). The stage row's `pair_rebased_onto` is not: it holds the head's recorded commit, which can predate the head's own rebase. In this repo's history, stage 130 records one that is not an ancestor of its landed commit.

The other rules cover commands `card-test` does not replay, long passes in a one-shot worker (cat-herdr 84 slept on a background sweep and left no envelope), and test inputs a card restricts (aegis 01 and 03).

## Objective

Correct the scope advice and add the claims, replay and prompt rules below, each where its reader meets it.

## Inputs (read these in your own context)

- `skills/autometta-card-review/SKILL.md`
- `templates/verifier-prompt.md`
- `templates/worker-prompt.md`
- `scripts/card-review-claims-scope-and-replay-contract-smoke.sh`: the frozen test. Read it, do not edit it.
- `scripts/prompt-scratch-and-scope-contract-smoke.sh`: its `growth-limit` case caps both templates.
- `skills/autometta-oracle/SKILL.md`: the headings the pointer names.

## Deliverables

1. `skills/autometta-card-review/SKILL.md`: rows 1 to 9 and 12 below.
2. `templates/verifier-prompt.md`: row 10.
3. `templates/worker-prompt.md`: row 11. The file is 3 bytes under its cap at the base. Reword the existing self-check line "None of the style or format constraints in the card are violated". Make room in the caching note of the opening comment, which holds no rule: "it forms the stable, cacheable prefix of the turn (system prompt + dispatch contract)" can read "it forms the cacheable prefix of the turn".

| # | Proposal | Place | What the rule says | Case |
|---|---|---|---|---|
| 1 | P-20261219-5370 | `skills/autometta-card-review/SKILL.md`, item 2, Seat per criterion | When a check or regression pass outlasts one tool call, the card tells the worker to run it in foreground groups and never to wait on a background job or a sleep. | `long_regression_pass` |
| 2 | P-20261123-a56f | `skills/autometta-card-review/SKILL.md`, item 3, Baseline | Run every other command the card documents (fixture, capture, reference setup) as written from the seat that will use it. Say why: `card-test` replays only the Checks and literal criterion commands. | `documented_commands` |
| 3 | P-20261207-8288 (merged into P-20261123-a56f) | Same place | Test the reference setup from a clean shell, and put the path resolution and pin check before the commands that depend on them. | `reference_path` |
| 4 | P-20261117-4295 | `skills/autometta-card-review/SKILL.md`, item 5, Claims closure | For each function whose return value changes, grep the tests for assertions on its exact output. Name them as permitted edits or keep the old output as the default. | `exact_output_tests` |
| 5 | P-20261112-fcf8 | Same place | For each timestamp, uuid or random field added to stored rows, find tests that compare whole output across runs, and exempt them or name the permitted edit. | `whole_output_across_runs` |
| 6 | P-20261201-46da | Same place | Check every field a card decision writes against its schema, and list a missing declaration as a deliverable. | `written_fields_in_schema` |
| 7 | P-20261218-b4b0 | Same place | Follow changed data into what is derived from it, such as a search index or graph projection, and claim those consumers or state what must not change there. | `derived_consumers` |
| 8 | P-20261214-8dc9 | Same place, replacing the "prefer the recorded dispatch SHA" advice | A live candidate is uncommitted, so its scope is the working tree against `HEAD` plus `git status --short --untracked-files=all`, with each new file read. A card never tells the worker to commit. The dispatch-base-to-HEAD diff is only for committed work being replayed. | `uncommitted_scope` |
| 9 | P-20261219-be81 (card-review part) | Same place | The base is the run worktree's `HEAD`, once confirmed to be an ancestor of the base branch (the run branch stays checked out). After a pipeline tail is rebased, the recorded dispatch base is older and also lists the landed head's files. | `rebased_scope_base` |
| 10 | P-20261219-be81 (verifier part) | `templates/verifier-prompt.md`, in the paragraph on the dirty working tree | The same rule for a live candidate. Files changed only by a landed pipeline head are not candidate changes, whichever base the card names. | `verifier_scope_base` |
| 11 | P-20261218-cbf3 | `templates/worker-prompt.md`, Step 5 self-check list | No card constraint is violated, and where one limits where test inputs come from, no test or helper makes its own. | `provided_inputs` |
| 12 | P-20261221-5428, P-20261124-1453, P-20261117-1d0f, P-20261219-700d, P-20261123-575b (card-review pointer) | `skills/autometta-card-review/SKILL.md`, section 2 | For browser, timed or reference-build cases, check the card against `Browser cases`, `Timed cases` and `Reference builds` in `autometta-oracle`. For a calibrated band or a case that might read outside the repository, check step 4 of its Procedure. | `oracle_pointer` |

The wording is the worker's. The test looks for the elements of each rule within three consecutive sentences in the place named (one list line for row 11), and does not pin a sentence.

## Constraints

- Change only the three files above. Leave the frozen test as it is.
- Keep `templates/worker-prompt.md` within 11000 bytes and 104 lines, and `templates/verifier-prompt.md` within 16000 bytes and 100 lines. Remove no rule from either template, repeated ones included. The hard rule "Read the card before writing anything." stays.
- In the skill, leave interview items 10 and 11 and the "Preparation trial" section, if it is present, byte-identical. Renumber nothing and add no heading.
- Do not name `pair_rebased_onto` as a scope base, for the reason above. Leave the verifier prompt's reassessment paragraph as it is: there the candidate is a commit.
- Keep the advice that the `dev` and `HEAD` merge base is a fallback only while it identifies the fork point, and that strict lint flags a scope diff against the moving `dev` tip.
- Use one to three sentences per rule. Add no rule that the table does not list. Do not name proposal ids or card numbers in the added prose.
- Prose in British English, with no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- red/green after 370-card-review-interview-guidance: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/worker-returns-requested-raw-records-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-browser-evidence-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/card-baseline-guidance-contract-smoke.sh
- green: bash scripts/verdict-class-contract-smoke.sh
- green: bash scripts/timeout-retry-contract-smoke.sh
- green: bash scripts/verifier-facts-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh

## Acceptance criteria

Criteria 1 to 12 follow the table row by row.

1. P-20261219-5370. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh long_regression_pass` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 1 asks.
2. P-20261123-a56f. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh documented_commands` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 2 asks.
3. P-20261207-8288 (merged into P-20261123-a56f). Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh reference_path` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 3 asks.
4. P-20261117-4295. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh exact_output_tests` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 4 asks.
5. P-20261112-fcf8. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh whole_output_across_runs` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 5 asks.
6. P-20261201-46da. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh written_fields_in_schema` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 6 asks.
7. P-20261218-b4b0. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh derived_consumers` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 7 asks.
8. P-20261214-8dc9. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh uncommitted_scope` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 8 asks.
9. P-20261219-be81 (card-review part). Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh rebased_scope_base` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 9 asks.
10. P-20261219-be81 (verifier part). Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh verifier_scope_base` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 10 asks.
11. P-20261218-cbf3. Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh provided_inputs` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 11 asks.
12. P-20261221-5428, P-20261124-1453, P-20261117-1d0f, P-20261219-700d, P-20261123-575b (card-review pointer). Both seats run `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh oracle_pointer` and observe exit 0. The verifier reads the rule in the diff and confirms that it says what row 12 asks.
13. Both seats run every Check and observe exit 0 on the candidate.
14. The verifier reads the diff of the three files and confirms the Constraints: template limits kept, no rule removed from either template, items 10 and 11 and any "Preparation trial" section unchanged, no new heading, and no rule outside the table. The three headings row 12 names exist in `skills/autometta-oracle/SKILL.md`. No other file changes. The candidate's own changes are the working tree against the commit the run worktree sits on, new files included.

## Contract test

- **Test file:** `scripts/card-review-claims-scope-and-replay-contract-smoke.sh`
- **Assertions digest:** `sha256:7b426280d11b0a289e35bfec441792747ed395bb34d2a8fd71b489024b2370f2`
- **Oracle proof:** At base `bd5202ad`, `bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh` exits 1. The first failing assertion is `long_regression_pass`: no three consecutive sentences of the Seat item carry the foreground, background and sleep elements. The 12 rule cases run alone on the base each fail at their own assertion. The thirteenth, `card_read_first`, is a control that passes on the base and fails when that hard rule is removed. A scratch stand-in built on top of card 370's stand-in passes all 13 and card 370's 26, and a second one with different wording passes too. Removing one element turned only its own case red, for every case. Keeping the old dispatch-base-to-HEAD advice for every card turned `uncommitted_scope` red. The same rules in the wrong place, or inside an HTML comment, turned all 12 rule cases red. Evidence, author scratch, not committed: `apply371.py`, `mutants.py`, `mutants.log`, `standin-claims-scope-and-replay.log`, `alt-claims-scope-and-replay.log`, `ct-371-card-review-claims-scope-and-replay.log`.
- **Residual risk:** The test finds elements, not meaning, so criteria 1 to 12 also ask the verifier to read each rule. Row 12 names headings and step 4 rules that cards 372 and 373 add, which is why this card depends on 373. Until card 375 lands, the strict-lint `scope-base` message still recommends the dispatch SHA, which disagrees with row 8; that interval is accepted.
- **Preparation receipt:** Harness card. Proposals checked against the skill, the templates and `scripts/tick.sh` at the base. Claims closure, base red, negative controls, regression rehearsal on a stand-in, strict lint and card-test ran. Cold read recorded above.

## Out of scope

- `templates/stage-card.md` and the `scope-base` message in `scripts/card-lint.sh`. Card 375 owns both.
- `skills/autometta-oracle/SKILL.md` and `docs/`.
- How the tick records or rebases a pipeline pair.
- Ending the preparation trial.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record the revision, command, status and result. The verifier checks the frozen digest and reads the full diff. Missing evidence, a changed frozen block or a change outside the listed files fails the stage. The listed cases are the whole list. Put anything further in `additional_findings`.

## Family-specific notes

None. The test reads repository files with a temporary home. It needs no network, provider, browser or process table.
