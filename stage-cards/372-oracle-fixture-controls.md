# Stage card 372: The oracle skill checks fixtures and controls before the freeze

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/372-oracle-fixture-controls
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261125-d241
- **Also closes:** P-20261126-e4a4, P-20261218-7528, P-20261126-fd6e, P-20261201-68f5 (already merged into P-20261126-fd6e), P-20261123-575b, P-20261218-d0fd, P-20261219-700d, P-20261129-7b16, P-20261216-4565, P-20261216-a92b, P-20261208-c791, P-20261124-9224
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles bounded prose edits against a frozen test. Opus 5.6 reads the diff from the other family for meaning the test cannot measure. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 794a547; findings folded in at 282a37a6: approval boundary for superseding, frozen section order, seat assessment, evidence file names.
- **Path claims:** skills/autometta-oracle/SKILL.md, scripts/oracle-fixture-controls-contract-smoke.sh

## Surfacing concern

Twelve approved proposals trace lost attempts, verdicts or preparation time to a frozen test whose fixture, control or expectation was wrong when it was frozen. In several an early base red, for the missing feature, hid the later fault. Three examples: the frozen fixture of card 188 held a 19-character description where the schema needs 20; a control case of card 237a passed only because its stub failed silently; and Cat Herdr's contract 82 used a fixed date that the seven-day history pruned, so no implementation could pass (commit `87c2898` there).

At the base the skill says two of these things only under "When a verifier disputes the test", after the cost has been paid: reproduce a numeric bound at production precision, and validate a fixture against the production schema. It says the other ten nowhere. It has no procedure for changing an assertion that an earlier card froze, although this repo does so with a dated amendment on the earlier card (card 206 is an example).

## Objective

An author following the oracle skill meets each of these twelve rules at the step where it applies, before the digest is taken.

## Inputs (read these in your own context)

- `skills/autometta-oracle/SKILL.md`
- `scripts/oracle-fixture-controls-contract-smoke.sh`: the frozen test. Read it, do not edit it.
- `stage-cards/206-stacked-start.md`, the dated amendments at the end: how an earlier card records a changed frozen block.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/autometta-oracle/SKILL.md`: the twelve rules in the table, each at its place.

`scripts/oracle-fixture-controls-contract-smoke.sh` is in Path claims only so that it lands with the card.

Each rule is one list item or one paragraph, one to three sentences long. The test looks for the words in the last column inside that one item, ignoring case, line breaks, backticks and bold. A slash separates alternatives. Phrase the rest freely.

| Row | Proposal | Place | What the rule says | Words the test looks for |
|---|---|---|---|---|
| 1 | P-20261125-d241 | Step 4 | When a report supplies the wording that triggered a fault, freeze that wording without shortening it as the negative case, next to a real accepted example. | `report`, `wording`, `unshortened`/`verbatim`/`in full`/`exact`, `negative`, `accepted` |
| 2 | P-20261126-e4a4 | Step 4 | For a constraint that one path never affects another, name the paths allowed to do that work, inject a delay and then a failure into each command on them, and assert that the protected outputs equal an uninjected control's. | `inject`, `delay`, `failure`, `path` or `paths`, `each`/`every`, `control` |
| 3 | P-20261218-7528 | Step 4 | Before freezing a banned-word pattern, grep the card's own enums, names and literals against it. Resolve a hit by narrowing the pattern or stating where the literal may live. | `grep`/`search`, `banned`, `pattern`/`regex`, `card`, `literals`, `before` |
| 4 | P-20261126-fd6e, P-20261201-68f5 | Step 4 | Validate representative fixture records with the production schema or its existing writer before freezing, because an early base red hides a fixture no implementation could accept. | `fixture`, `validate`, `production schema`, `writer`, `before` |
| 5 | P-20261123-575b | Step 4 | Calibrate a numeric band on the reference at the precision, seeds and units the tested interface receives, before freezing it. | `reference`, `precision`, `seeds`, `units`, `band`/`threshold`/`bound`, `before` |
| 6 | P-20261218-d0fd | Step 4 | Stamp a fixture that meets a retention window or age limit relative to the run, or control the clock the code reads. A fixed date ages out. | `retention`/`history window`/`age limit`, `relative`, `clock`, `fixed date` |
| 7 | P-20261219-700d | Step 4 | A frozen case depends on no file outside the repository. A sibling checkout is missing from card-test's replay copy, so such a row fails there. | `no`/`not`/`never`/`nothing` earlier in the same sentence as `outside the repository`, `sibling`, `card-test` |
| 8 | P-20261129-7b16 | Step 4 | A fake process opener covers every launch form production uses (script, module, installed command) and fails closed on anything else. For each form show that the matching launch passes and a wrong one fails. | `launch`, `each`/`every`, `script`, `module`, `fails closed`/`fail closed`, `wrong` |
| 9 | P-20261216-4565 | Step 4 | When a snapshot compares file identity, first prove a fixture-only round trip that restores the originals by rename, with a same-byte replacement as the control that must fail. | `inode`, `mtime`, `rename`, `round trip`, `same-byte`, `control` |
| 10 | P-20261216-a92b | Step 4 | When a case asserts that a directory is untouched, first run an empty program through the same loader in the same child environment, because a loader can write a cache. Then show that a deliberate extra write fails. | `untouched`, `loader`, `empty program`/`no-op`, `environment`, `extra write`/`extra file` |
| 11 | P-20261208-c791 | Step 5 | Run each control or negative case against a stub that skips the gate it guards and confirm it goes red there. A base red cannot show this. | `control`, `negative`, `skips`, `gate`, `red`, `base` |
| 12 | P-20261124-9224 | New section and step 3 | See The superseding section below. | See below |

### The superseding section

A level-2 section whose heading starts with `Superseding`, placed after "When a verifier disputes the test" (the test checks the order). Step 3 of the Procedure links to it for the case where approved behaviour contradicts an assertion an earlier card froze. The section says, each as one list item or paragraph:

- The orchestrator does this before queueing and a worker never edits the block. Words: `orchestrator`, `worker`, `never`/`not`.
- The operator's written words that name the new behaviour, quoted on the new card, are the approval. They cover only the assertions that behaviour contradicts. Words: `operator`, `written`, `quote`, `only`.
- Superseding is an authorised change of requirements. Loosening, narrowing or dropping an assertion because a candidate fails it, without those words, weakens a historical frozen test and stays forbidden. Words: `authorised change`, `weaken`, `historical`, `forbidden`/`never`/`not allowed`, `without`.
- Grep every frozen test for the old literals and list each assertion of an affected block as `moves` or `carried forward`, with old and new expectation, for the cold reader. Words: `grep`, `every frozen test`, `moves`, `carried forward`.
- Change only the assertions that move, in the earlier test, and record the date, reason, new card, and the old and new digests on the earlier card. Words: `earlier card`, `old`, `new`, `digest`/`digests`.
- The amended test stays red until the new card lands, so it is a red Check there and not a green Check on any other card. Words: `red`, `until`, `lands`, `green`.

## Constraints

- Wording only, in the one skill file.
- Do not make a passing reference or stand-in a general requirement. Step 6 keeps base red and assertion review as the default proof, and row 11 asks only for a stub per control case. Leave steps 6, 7 and 8 exactly as they are.
- Keep the numbering and the headings that exist. Rows for step 4 join its list of rules; group them if that reads better.
- The sentence "Do not weaken historical frozen tests" in "Keep proof proportional" stays as it is. The new section sets out what it does not forbid: a change of requirements the operator approved in writing.
- Keep the added text under 700 words. Leave the "When a verifier disputes the test" section as it is: it still applies after a dispute.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust. No home directory path.

## Checks

- red: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: grep -q "Base red and assertion review" skills/autometta-oracle/SKILL.md
- green: grep -q "Do not weaken historical frozen tests" skills/autometta-oracle/SKILL.md
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage. The rows and the listed superseding items are the whole of what is judged.

1. P-20261125-d241. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh reported_wording` and observe exit 0. The verifier reads the rule and confirms that it says what row 1 asks.
2. P-20261126-e4a4. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh injection` and observe exit 0. The verifier reads the rule and confirms that it says what row 2 asks.
3. P-20261218-7528. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh banned_pattern` and observe exit 0. The verifier reads the rule and confirms that it says what row 3 asks.
4. P-20261126-fd6e, P-20261201-68f5. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh fixture_schema` and observe exit 0. The verifier reads the rule and confirms that it says what row 4 asks.
5. P-20261123-575b. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh precision` and observe exit 0. The verifier reads the rule and confirms that it says what row 5 asks.
6. P-20261218-d0fd. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh retention_clock` and observe exit 0. The verifier reads the rule and confirms that it says what row 6 asks.
7. P-20261219-700d. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh outside_repository` and observe exit 0. The verifier reads the rule and confirms that it says what row 7 asks.
8. P-20261129-7b16. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh launch_forms` and observe exit 0. The verifier reads the rule and confirms that it says what row 8 asks.
9. P-20261216-4565. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh file_identity` and observe exit 0. The verifier reads the rule and confirms that it says what row 9 asks.
10. P-20261216-a92b. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh untouched_directory` and observe exit 0. The verifier reads the rule and confirms that it says what row 10 asks.
11. P-20261208-c791. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh control_mutant` and observe exit 0. The verifier reads the rule and confirms that it says what row 11 asks.
12. P-20261124-9224. Both seats run `bash scripts/oracle-fixture-controls-contract-smoke.sh supersede` and observe exit 0. The verifier reads the rule and confirms that it says what row 12 asks.
13. Both seats run every Check and observe exit 0 on the candidate.
14. The verifier runs `git diff <dispatch-base-sha> -- skills/autometta-oracle/SKILL.md` with the recorded SHA. It confirms that steps 6, 7 and 8, the "Keep proof proportional" and disputes sections and existing headings are unchanged, that the superseding section lets nothing change a historical assertion without the operator's quoted words, that no rule requires a passing reference in general, that no two rules in the skill now contradict each other, and that added words (`+` lines, by `wc -w`) are under 700. It rejects any change outside the Path claims.

## Contract test

- **Test file:** `scripts/oracle-fixture-controls-contract-smoke.sh`
- **Assertions digest:** `sha256:f027a0fbdf76b06f3f03bfc504788f85a970ca8769e28596b3757d53cc0e8fc2`
- **Oracle proof:** At `bd5202ad` the smoke exits 1. First failure: `reported_wording: step 4 has no single rule covering all parts`. All twelve cases are red there, each for its missing rule, and `supersede` because the section does not exist.
- **Residual risk:** The test finds the required words in one item at the right place. It does not judge meaning, so a rule that says the opposite with the same words passes it; criteria 1 to 12 give that to the verifier.
- **Preparation receipt:** Harness card. Seat check: the new smokes and the grep Checks only read text. `scripts/oracle-and-card-review-guidance-contract-smoke.sh` does too. `scripts/card-time-check-updates-contract-smoke.sh` creates temporary files, initialises a Git repository and runs `scripts/card-lint.sh`. `scripts/card-test-contract-smoke.sh docs-and-skills` creates a temporary directory and temporary homes. Those writes go to the temporary directory, which Codex workspace-write allows, and card-test ran every Check that was due in that sandbox with the expected exit. No Check needs the process table, network or a GUI. Claims closure: four existing smokes read this skill, and none pins a passage this card changes. Author scratch, not committed: stand-in `standin-372.patch` over the base, green output `green-standin372.log`, base output `red-base-oracle-fixture-controls.log`. Each of 34 mutants, one rule deleted or moved to the end of the file at a time, failed only the case for that rule (`mutate.py`, `mutants-372.log`). So did four mutants of the approval boundary and the section order (`mutate2.py`, `mutants-after-cold-read.log`). `scripts/oracle-and-card-review-guidance-contract-smoke.sh`, `scripts/card-time-check-updates-contract-smoke.sh`, `scripts/card-test-contract-smoke.sh` and `scripts/preparation-trial-contract-smoke.sh` exit 0 on the base and on the stand-in. The last is not a Check because card 374 ends the trial it tests. The parent records the cold read and usage.

## Out of scope

A general requirement for a passing build before a digest is recorded (P-20261218-aa3e, waiting for the operator). The card-review and run-design skills, `docs/dispatch-contract.md`, and the preparation trial wording in step 8. Browser, timing and reference-build rules (card 373).

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair. Wording cards 232, 246, 333 and 337 recorded 0.9M to 2.1M for theirs. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and the last output line. Colours describe the base; every Check must exit 0 on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or a change outside the listed files fails acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

None.
