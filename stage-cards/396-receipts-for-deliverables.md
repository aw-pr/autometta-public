# Stage card 396: A card asks for receipts only from commands that produce a deliverable

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/396-receipts-for-deliverables
- **Source:** Weekly backlog, 23 December 2026. The recommendation put to the operator for this proposal was one template sentence and no recorder. The operator answered on 23 December 2026: "yes to 428 and take your reconmednations".
- **Proposal:** P-20261209-3af1
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** templates/stage-card.md, scripts/receipts-for-deliverables-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 adds one sentence to a template against a frozen test. Opus 5.6 reads it for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `fab5b1b4`. It asked which base the card runs on and who checks the sentence's position, and found that the frozen test accepted it in any comment of the section and that `neighbours_kept` covers only part of the template. All are folded in by the commit that adds this line.

## Surfacing concern

Card 86 in the repo `emergence-viewer` asked for the exit status, output file and SHA-256 of every command. It failed twice on that demand. Attempt 2 dropped its failed runs. Attempt 4 sent 216 commands through a recorder of its own and still ran 7 exploratory ones outside it. The proposal offered two remedies: a recorder in the harness, or cards that ask for receipts only from commands that produce a deliverable.

The recorder was declined. The lint lane's author found no supported Codex per-command wrapper on 23 December 2026 and its two shell-replacement features listed as removed; Codex worker logs record each command. Nobody checked that beyond the one search. The template is what remains: it says nothing about receipts today, so an author can repeat card 86's demand.

## Objective

An author who fills in the template asks for receipts only from the commands that produce a deliverable.

## Inputs (read these in your own context)

- `scripts/receipts-for-deliverables-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `templates/stage-card.md`: the comment under "Acceptance criteria" that begins "Each criterion names the seat that judges it and the command that produces its evidence."

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `templates/stage-card.md`: one sentence in that comment, straight after its first sentence. This wording passes, and the worker may better it within the frozen test:

> Ask for receipts, such as an output file with its digest, only from commands that produce a deliverable.

## Constraints

- One sentence, in that comment. No other sentence in the template speaks of receipts.
- It does not weaken the sentence before it: every criterion still names the command that produces its evidence, and a card can still ask for the exit status of each Check.
- Every other line of the template stays as it is, card 375's and card 414's additions included. No size limit is frozen for this file.
- This card runs on a base that holds cards 375 and 414. They are not declared dependencies because both have already landed on the build clone (`1a5c8194`, `99fa465e`).
- No recorder, wrapper or new field.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/receipts-for-deliverables-contract-smoke.sh
- green: bash scripts/receipts-for-deliverables-contract-smoke.sh said_once
- green: bash scripts/receipts-for-deliverables-contract-smoke.sh neighbours_kept
- green: bash scripts/card-template-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 3: worker and verifier, from the checkout root, one command at a time.

1. **The template limits receipts to commands that produce a deliverable (P-20261209-3af1).** Check 1 exits 0. Cases `rule` and `beside_the_evidence_rule`, the second for its place. Baseline: both red.
2. **It says so once and loses nothing beside it.** Checks 2 and 3, `said_once` and `neighbours_kept`, pass before and after. `neighbours_kept` covers the rules beside the sentence. The additions of cards 375 and 414 are covered by their own frozen tests, which are Checks here, and every other line by criterion 5.
3. **Every other reader of the template still passes.** Every other green Check exits 0.
4. **It says what it means.** The verifier quotes the sentence and confirms that it would have ruled out card 86's demand for a receipt from every command, and that it leaves the evidence for each criterion and the exit status of each Check in place.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only the two claimed files changed. It then reads `git diff <dispatch-base-sha> -- templates/stage-card.md`, which compares the base with the working tree, and confirms that the one sentence is the only difference.

Criteria 4 and 5 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/receipts-for-deliverables-contract-smoke.sh`
- **Assertions digest:** `sha256:aeb23d4059cf7999ffd0262c67b6d6ab85132fb6d15beba2dd0e2d44a69cd1fa`
- **Oracle proof:** Check 1 exits 1 at `7c1cc006`, where this card was written, and at `b14ff905`, which holds the changes of cards 375 and 414 to the same template. First failure: `rule: templates/stage-card.md: want one sentence about receipts in the Acceptance criteria instructions, found 0`. `beside_the_evidence_rule` fails too, because another sentence stands there. `said_once` and `neighbours_kept` are controls and pass on both. Positive control: all four pass on two uncommitted stand-ins with different wording built on `b14ff905`, and the first also passes in the Codex worker sandbox. Thirteen mutants of the first each turned red the cases they should: the sentence dropped, moved to another section, another comment or later in the same one, without its limit or its deliverable, a second sentence that asks for more, and a neighbouring rule dropped. Author scratch, not committed: `mut396.py`, `mut396.log`.
- **Regression list:** Nineteen existing smokes were run on the first stand-in, built on `b14ff905` (`st396.log`, `pt.log`), author scratch, not committed. They read or copy the template, or are carried by the last five cards that landed on it (414, 375, 389, 354 and 318). Eighteen exit 0. Six of those are Checks, which card-test also ran on the base. `verifier-host-access-contract-smoke.sh` exits 1 (`panel`), as it also did on an unchanged tree at `7c1cc006`, so it is not a Check. The other twelve are left out because they do not read this comment: `preparation-tiers-contract-smoke.sh`, `sandbox-scope-smoke.sh`, `card-test-contract-smoke.sh`, `declared-seat-gaps-contract-smoke.sh`, `verifier-not-judged-contract-smoke.sh`, `verifier-evidence-per-dispatch-contract-smoke.sh`, `lesson-lookup-and-ledger-guard-contract-smoke.sh`, `referee-contract-smoke.sh`, `vendor-staleness-smoke.sh`, `refresh-smoke.sh`, `card-test-gap-proof-contract-smoke.sh` and `digest-pins-contract-smoke.sh`. They were not run on the base, since none failed. Not run at all: the rest of those five cards' Checks, none of which names the template. They are, from card 414, `card-review-claims-scope-and-replay-contract-smoke.sh`, `card-review-interview-guidance-contract-smoke.sh`, `escalations-and-yolo-guidance-contract-smoke.sh`, `fixer-collection-refusal-reason-contract-smoke.sh`, `fixer-dispute-evidence-contract-smoke.sh`, `oracle-and-card-review-guidance-contract-smoke.sh`, `oracle-browser-timing-and-ports-contract-smoke.sh`, `oracle-fixture-controls-contract-smoke.sh`, `preparation-trial-contract-smoke.sh`, `prompt-scratch-and-scope-contract-smoke.sh`, `regression-rehearsal-contract-smoke.sh`, `routine-share-shows-contract-smoke.sh`, `skill-wording-truth-ups-contract-smoke.sh`, `yolo-park-card-defect-contract-smoke.sh` and `yolo-start-checks-contract-smoke.sh`; from card 375, `card-baseline-guidance-contract-smoke.sh`, `card-lint-smoke.sh`, `card-test-replays-criterion-commands-contract-smoke.sh`, `fable-default-contract-smoke.sh`, `owner-digest-preflight-contract-smoke.sh` and `tier-checks-contract-smoke.sh`; from card 389, `collect-missing-failure-class-contract-smoke.sh`, `halt-guards-contract-smoke.sh`, `landing-subject-from-card-contract-smoke.sh`, `verifier-evidence-writes-contract-smoke.sh`, `verifier-leaves-the-tree-unchanged-contract-smoke.sh` and `verifier-template-skew-contract-smoke.sh`; from card 354, `fixer-role-contract-smoke.sh`, `panel-run-tree-smoke.sh` and `sandbox-grants-smoke.sh`; from card 318, `card-test-unavailable-contract-smoke.sh`. `card-lint-checks-contract-smoke.sh` and `author-fixer-and-cutover-guidance-contract-smoke.sh` came with cards 375 and 414, which have landed on the build clone, so their rows fail on a base without those cards. This card gives no full-suite baseline.
- **Residual risk:** The template advises. Nothing refuses a card that still asks for a receipt from every command, and a card written without the template never meets the sentence. The test finds elements and place, so criterion 4 gives meaning to the verifier.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- A command recorder in `scripts/spawn-worker.sh` or anywhere else, declined as recorded above.
- `scripts/card-lint.sh`, and any refusal of a card that asks for more receipts.
- The skills and `docs/dispatch-contract.md`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
