# Stage card 350: Ignored build output is not a deliverable

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/350-ignored-build-output-is-not-a-deliverable
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261219-18a6
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 349-failed-add-does-not-complete-a-stage
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** 1. Does the operator accept the known trade-off below, that ignored evidence a card only mentions is no longer preserved and is deleted by a requeue? Recommended answer: yes.
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 7fa9d5e; findings folded in at the commit titled "card(350): fold in the cold read": worker-staged files, root-level names, fixer scope and the mention-only attempt settled and frozen.
- **Scope:** scripts/tick.sh, docs/dispatch-contract.md, scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh

## Surfacing concern

Emergence-lab 211's Deliverables said a module is "tested by `src/app/hybridEdge.test.cjs` through `.test-build/app/hybridEdge.js`". The preserved first attempt committed that git-ignored build file, so every candidate built on it showed a file outside the card's work, and the orchestrator removed it by hand.

`card_deliverable_paths` in `scripts/tick.sh` returns every backticked path in the section, and `force_add_card_deliverables` adds each one with `git add -f`. Card 110 introduced the force-add so that an ignored file the card asks for, such as a rendered frame, survives a requeue. Cards 158 and 216 narrowed it. Their three frozen fixtures all name the ignored output as the first thing in a numbered item. `scripts/card-lint.sh` already reads a deliverable that way when it checks Path claims.

Path claims cannot decide this: 211 has none, and card 216's fixture keeps ignored outputs that lie outside its claims.

## Objective

When the tick commits a preserved attempt or a collected fixer round, it force-adds an ignored path only if the card lists that path as a numbered deliverable.

## Known trade-off

Today an ignored path mentioned mid-sentence is preserved. After this card it is not. The files stay in the run worktree and the tick log names the path, but a requeue deletes them with the worktree. This affects real evidence as well as build output: emergence-lab stage 160 asked for "Output to `e2e/artifacts/gray-scott-ultra-2026-11-10/`", and its preserved attempt holds 331 ignored files that this rule would leave out. Authors keep such evidence by opening a numbered item with its path.

## Inputs (read these in your own context)

- `scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: from `card_deliverable_paths` to the end of `commit_stage_work`, and `preserve_failed_work`.
- `scripts/card-lint.sh`: the `deliverable_paths` loop.
- `scripts/preserve-failed-work-smoke.sh`, `scripts/preserve-stays-inside-smoke.sh` and `scripts/landing-hygiene-contract-smoke.sh`: the cases that must keep passing.
- `docs/dispatch-contract.md`: the paragraph beginning "A preserve stays inside its run worktree".

## Deliverables

1. `scripts/tick.sh`: preservation force-adds an ignored path only when the grammar below declares it. An ignored path that exists and is only mentioned is left in the worktree, stays out of the commit, and is named with the stage id on exactly one log line however often the card mentions it. An attempt with nothing else to keep creates no commit and no ref, leaves nothing staged and keeps the file in the worktree. It still logs that one line: `preserve_failed_work` can return early when it finds nothing to preserve, so the line must be written before any such return.
2. `docs/dispatch-contract.md`: update the paragraph on what a preserve keeps. State the rule, say that a mentioned ignored path is logged and is lost at requeue, and tell authors to open a numbered item with any ignored output they want preserved, one path per item.

## Constraints

The grammar is closed. A path is a backticked token that contains a slash, as `card_deliverable_paths` and `card-lint.sh` both read it today. The grammar applies to ignored paths in the `## Deliverables` section, up to the next `## ` heading.

| Form | Ignored path is |
|---|---|
| Numbered item (digits, full stop, whitespace) whose first content is the backticked path, at any indent | declared |
| The same path also mentioned elsewhere | declared |
| Declared ignored directory | every file beneath it is added, within the size limit |
| Path later in an item, including a second path beside the opening one | mentioned |
| Path after other words at the start of an item | mentioned |
| Path on a continuation line | mentioned |
| Path opening a `-` bullet | mentioned |
| Path opening a numbered line inside a code fence | mentioned |
| Directory that is only mentioned | mentioned, with everything beneath it |
| Root-level name with no slash, such as `report.png`, even when it opens an item | not read as a path: never force-added, no log line, as today |

- The rule governs what the tick force-adds. A file already in the index, whether tracked or force-staged by the worker, is committed as today even if the card only mentions it, and is not logged as left out. The tick never unstages it.
- Paths git does not ignore are committed as today, wherever the card names them.
- Keep the outside-worktree refusal and its log line, the size limit, the index restore and the exclusion of `state/`.
- Do not read Path claims or Scope to decide this, and do not change `scripts/card-lint.sh` or `scripts/phat-controller.sh`.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh
- green: bash scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh controls
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/preserve-stays-inside-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- red/green after 349-failed-add-does-not-complete-a-stage: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fixer-role-follow-ups-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. `bash scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh` exits 0 with thirteen PASS cases, and `scripts/check-contract-test-gate.sh print` on that file prints the digest below. Base: red at `mentioned-build-output`.
2. The remaining Checks exit 0. Base: green, with card 349's smoke green once that card has landed.
3. `git diff <dispatch-base-sha> -- scripts/tick.sh`, with the recorded SHA, changes only the preservation path named in Inputs and any helper it calls. Cite the lines for each grammar row and for the constraints on outside paths, size and `state/`.
4. `git diff <dispatch-base-sha> -- docs/dispatch-contract.md` states everything in deliverable 2, and `git diff --name-only <dispatch-base-sha>` lists only Scope paths, the card and nothing else outside `state/`.

These named cases are the whole of criterion 1. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh`
- **Assertions digest:** `sha256:b053ba2024b1236c01bafe2bd3db2c82013c09f4b098734aeac230ad7d9429cd`
- **Oracle proof:** At `c03c05d4` the smoke exits 1. First failure: `mentioned-build-output: the preserved commit holds '.test-build/app/hybridEdge.js src/app/hybridEdge.test.cjs src/app/hybridEdge.ts ', not the two source files alone`. All ten risk cases fail and the three controls pass. `grammar-worker-staged-mention` is red because the second, unstaged mention is force-added. A scratch stand-in passed all thirteen. Mutants failed at the intended case: no force-add at all, code fences ignored, no log line, an early return before the log line, an empty pinned commit and an unrecorded commit for a mention-only attempt, the ignored file left staged, the ignored file deleted, the worker's staged file unstaged, and root-level names accepted.
- **Residual risk:** The known trade-off above. The size limit and outside paths rest on the existing smokes and criterion 3.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. The parent records the final replay and usage.

## Out of scope

- Removing an ignored file that an earlier commit already carries. Once a preserved attempt, a worker or a fixer has committed it, later rounds and candidates built on that commit keep it. The rule covers only new force-adds, including those made while collecting a fixer round.
- Evidence kept under `state/uat/`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on disposable subscribers in temporary homes. No network or provider access is needed.
