# Stage card 348: Send an evidence-only repair to a fresh verifier

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/348-evidence-only-repair-reaches-reassessment
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261221-03c1
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/phat-controller.sh, scripts/lib/reassessment.py, templates/fixer-prompt.md, docs/tick-loop.md, docs/dispatch-contract.md, scripts/evidence-only-repair-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 because the change crosses fixer dispatch, locked collection and the reassessment guards, where a wrong acceptance rule either loses work or spends verifiers on nothing. Opus 5.6 independently checks the acceptance rule and the untouched repair path.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 31101af; findings folded in at 4f1abcc9: discriminating index assertions, unreadable envelope and refusal precedence, symlinked directories, deletion and emptying, candidate wording, worker envelope told apart from fix envelope, ledger exclusion frozen.

## Surfacing concern

On emergence-lab 219 the verifier passed the code and failed only criterion 6, because the worker envelope held prose where the card asked for the suite's case records. The fixer reran the suite and put all 14 records in the envelope's `notes`. `pc_fix_collect_locked` refused the round with `fixer returned fixed with no change`, because only a new commit counts as a repair. Three more `fixed` rounds were refused the same way before a dispute and a referee reverify sent the unchanged candidate to a verifier, which passed it. The rounds are in `state/uat/219-hybrid-roots/attempts.jsonl` of that repo, events `fix_collected` 1 to 5.

Card 347 has since landed. The same case would now close as `repeated-refusals` after two rounds and park without a referee, so nothing would send the repaired evidence to a verifier.

## Objective

A fixer round that repairs only the evidence is collected as `fixed` and the unchanged candidate goes to a fresh verifier. A round that changed nothing that counts is refused as today.

## Inputs (read these in your own context)

- `scripts/phat-controller.sh`: `pc_fix_locked` (round directory, `finish_fix`), `pc_record_fixed_round`, `pc_record_fixer_collection`, `pc_fix_collect_locked`.
- `scripts/lib/reassessment.py`: `validate_decision`, `checked_evidence`, `verifier_context`.
- `scripts/tick.sh`: `fix_loop_stop_reason` and `fix_loop_drive`, to read only.
- `scripts/evidence-only-repair-contract-smoke.sh` (frozen).
- The Fix loop section of `docs/tick-loop.md` and the fixer paragraphs of `docs/dispatch-contract.md`.

## Deliverables

1. `scripts/phat-controller.sh`, with any helper in `scripts/lib/reassessment.py`. Before the fixer starts, `pc_fix_locked` records the worker envelope and the path and content digest of each evidence file in `state/uat/<stage>/fix/<round>/evidence-before.json`. `finish_fix` removes that record when the dispatch fails. At collection of a `fixed` envelope with no candidate commit, compare against the record using the table below.
2. An accepted evidence round writes `decision.json` and `evidence.md` in `state/uat/<stage>/fix/<round>/`. The decision has route `evidence`, the preserved commit as candidate, the fixer's defect classes as diagnosis and no `fixer_round` key, because `validate_decision` ties that key to a repair commit. The index names each changed evidence path on one line with its sha256, and keeps the fixer's red and green claims. The decision passes `reassessment.py check` before the round is accepted. The collection outcome is `fixed` with the preserved commit as candidate and a null reason. Leave the card alone: no Recovery log entry and no commit on the base branch. Chat `fix-collect` prints the `reassess` command and exits 0.
3. `templates/fixer-prompt.md`: when only required evidence is missing, put the records in the `notes` of the worker envelope, `state/envelopes/<<stage-id>>.json`, or in files under `state/uat/<<stage-id>>/evidence/` or the path under `state/uat/<<stage-id>>/` that the card names. State on the line that names that path that it is the worker envelope and not the fix envelope, because the template already forbids `notes` in a `fixed` fix envelope. Say that the worker envelope's other fields must stay as they are, that ignored output in the worktree does not count, and that a round changing neither tree nor evidence is refused. Use only placeholders the template already has.
4. `docs/tick-loop.md` and `docs/dispatch-contract.md`: describe the evidence round, what counts, and its effect on `repeated-refusals`. Correct the sentences that say an accepted round always creates a commit and a Recovery log entry, and that only a repair decision arms reassessment.

### What counts, for a valid `fixed` envelope

"Evidence file" means a non-empty regular file under `state/uat/<stage>/`, outside the harness's own records: `attempts.jsonl`, `fix/`, `reassessments/`, `referee/`, `verification-history/` and `verifier/`. Below `state/uat/<stage>/`, neither the file nor any directory on its path may be a symlink. The rule does not look at the path above that directory, so work written through the run worktree's `state` link counts.

Apply the first row that matches.

| Change since dispatch | Result |
| --- | --- |
| The run worktree's HEAD moved, as when the fixer commits | Refused as today, whatever evidence sits beside it |
| A candidate created by existing collection from the worktree's changes, with or without evidence beside it | Existing repair path, including its refusals and refs |
| No `evidence-before.json`, as for a round in flight at upgrade | Refused with `fixer returned fixed with no change`, even if the worker envelope is also unreadable: there is nothing to compare |
| Worker envelope is missing, not JSON, differs in anything besides `notes`, or has `notes` that is no longer a non-empty string, even beside new evidence files | Refused. The reason contains `worker envelope` |
| Worker envelope differs only in `notes`, as parsed JSON | Evidence round |
| An evidence file is new or its content differs | Evidence round |
| None of these | Refused with `fixer returned fixed with no change` |

The last row covers a rewrite with equal content, an empty file, a symlink, a harness record and ignored worktree output. Deleting an evidence file or emptying it does not count. Shortening one to other non-empty content does count, because its content differs, and the verifier judges it.

An unreadable worker envelope needs no change to the recovery plan. `reassessment.py plan` returns before the check that parses the envelope, so collection, spend and the refusal record already happen. The next fixer dispatch then fails its own envelope check and the loop closes as `fix-refused`, as today.

### Interaction with card 347

The `repeated-refusals` stop is unchanged. An evidence round is a `fixed` collection, so like any other it clears the first refusal. Two consecutive rounds that change nothing that counts still close the loop with no referee. The rule reads content, not intent. A fixer whose reproduction rewrites an artefact under the stage's evidence area, with no real repair, also gets an evidence round, clears the first refusal and costs a verifier. The round ceiling, the allowance and `no-progress` at the third verdict on one criterion bound that, as they bound evidence the verifier keeps rejecting.

## Constraints

No change to `scripts/tick.sh`, any schema, the round ceiling, the loop allowance, the stop order or the referee rules. Do not gate on failure class: stage 219's missing records were classed `implementation`, and the fresh verifier tests the fixer's claim. Dispute, blocked, missing and timed-out rounds keep their handling. Keep existing claim, budget, worktree and reassessment guards. Add no key to the fix envelope. Every frozen test, including this card's, is immutable.

## Checks

- red: bash scripts/evidence-only-repair-contract-smoke.sh
- green: bash scripts/repeated-fixer-refusals-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh

## Acceptance criteria

The worker and the independent verifier run all three Checks from the checkout root. Named cases belong to Check 1.

1. **Evidence reaches a verifier.** `notes` replays stage 219: one fixer, one fresh verifier on the unchanged candidate, a landing with the card untouched. `files` does the same twice for a new and a changed file, each index naming only its own round's evidence. `chat` collects and arms the same decision through `fix-collect` and `reassess`.
2. **Empty rounds are refused.** `empty` refuses a round with no change and one with only the changes the paragraph under the table excludes, then closes `repeated-refusals` with no referee. `envelope` refuses changed fields besides `notes`, and `unreadable` a broken, missing or blanked worker envelope, each charged and recorded. `norecord` and `committed` hold the third and first rows. `tree` keeps a refused tree change refused and a good one on the repair route when evidence sits beside it. Check 2 stays green.
3. **Bounds hold.** `sequence` lands after refused, evidence, refused, repaired. `allowance` stops before a verifier. `ceiling` verifies an evidence round in the last permitted round, then closes `rounds-spent`. Check 3 stays green.
4. **Prompt.** `prompt` finds both evidence paths in the rendered fixer prompt.
5. **Scope and text.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` and `git diff <dispatch-base-sha> --` with the recorded dispatch base. Check only the claimed paths changed, that a failed dispatch leaves no `evidence-before.json`, Deliverable 3's statements and Deliverable 4. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/evidence-only-repair-contract-smoke.sh`
- **Assertions digest:** `sha256:ad3e8f25463fa366420e6ae0681ba557d528ccff4f9cf63218308f9e96dc3642`
- **Oracle proof:** At `c03c05d`, Check 1 exits 1. First failure, `notes: collected ["refused","none"], not ["fixed"]`, with reason `fixer returned fixed with no change`: the fixer put the records in the envelope and collection refused the round for lack of a commit. `files`, `sequence`, `allowance`, `ceiling` and `chat` fail on the same refusal, `envelope` and `unreadable` because the reason does not name the worker envelope, `norecord` because dispatch leaves no record, and `prompt` on the missing path. `empty`, `committed` and `tree` are controls and pass on the base. All 13 cases pass against a disposable stand-in with only `PATH` and a disposable `HOME` set. Twenty-four altered stand-ins each turned their named case red, covering every refusal in the table, each half of the index claims, a linked directory, a deletion and the harness ledger.
- **Residual risk:** The fixture is loaded from Git history at `2d83f47e` and stubs the fixer and verifier, so the smoke shows that the verifier starts, not how it judges the records. Cleanup after a failed dispatch is a diff check. A file another process writes under the stage's evidence area during a round counts as that round's evidence and costs at most one verifier.
- **Preparation receipt:** Harness card. Seats checked, claims closed over the collection, reassessment, ledger and lifecycle readers, base red and stand-in green recorded, 23 existing smokes compared between base and stand-in with equal results. `scripts/fix-round-ceiling-contract-smoke.sh` is red on the base in its `cumulative` case (closes `repeated-refusals`, expects `rounds-spent`) and is not a Check. Strict lint passed. Usage recorded by the parent.

## Out of scope

Referee access for `repeated-refusals`, checks on the worker's own envelope before the first verifier, restoring an envelope that a refused round changed, and any repair of past stages.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair, in line with cards 344, 346 and 347 on the same surface. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result lines for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git with history, jq, yq and Python 3 with jsonschema and yaml. Subscribers, homes and agents are disposable stubs. No network or live credentials.
