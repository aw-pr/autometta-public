# Stage card 462: Strict lint reads a command inside a substitution or sh -c, and a bare list that wraps

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/462-lint-nested-commands
- **Source:** Backlog after the 24 December cutover. The operator, on 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens." The three faults are follow-ups in card 375's Recovery log.
- **Capabilities:** orchestration, card-authoring
- **Dispatch:** serial
- **Depends on:** 453-lint-reader-follow-ups
- **Scope:** scripts/card-lint.sh, scripts/lint-nested-commands-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort, because cards 375 and 427 each needed a repair for a form these readers had not considered. Opus 5.6 checks from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `85c5a66c`. It found that a shell name used as a plain argument was read as a shell, that the new traversal had to be kept out of the shared `shell_commands`, and that only one of the three other readers had a control. All are folded in by the commit that adds this line. The proof against the landed card 453 is still owed at admission.

## Surfacing concern

Card 375's first verifier left three follow-ups that fail no entry of that card. All are on the base:

| What the card holds | What lint does on the base |
| --- | --- |
| `git status` in a command substitution, as in `test -z "$(git status --short)"`, beside a commits-only listing | Does not see it, and refuses a criterion that does read the working tree. A commits-only listing in the same place passes. |
| `sh -c 'git rm --cached src/present.txt'` in a Deliverable | Reads the quoted script as one word, so the index step passes. |
| A bare Input list that goes on over a second line | Reads the first line only, so a missing path on the next one passes. |

## Objective

The `scope-base` and `index-step` readers see each command the shell would run, and the `inputs` reader reads a bare list to its end.

## Inputs (read these in your own context)

- `scripts/lint-nested-commands-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `shell_tokens`, `shell_commands`, `criterion_scope_findings`, `index_step` and `path_tokens`.

## Deliverables

1. `scripts/card-lint.sh`: the readings under Constraints.

## Constraints

**Commands inside commands.** `criterion_scope_findings` and `index_step` also read the commands in these places, each by the rules they apply now, to any depth:

| Place | Read | Not read |
| --- | --- | --- |
| Command substitution, `$(...)` or a pair of backticks | Bare or in double quotes | In single quotes, or after a backslash |
| The script given to `sh`, `bash`, `zsh`, `dash` or `ksh`, by name or by path, where that shell is the command being run | The word after an option cluster that ends in `c`, such as `-c`, `-lc` or `-euc`. An `-o` or `-O` option before it takes a value | A `-c` that follows a script file, which belongs to that script. A shell name that is only an argument, as in `echo sh -c 'git mv a b'`. Any other quoted argument |

A shell is the command being run when it is the first word after any assignments, or when it follows one or more of these wrappers there:

- `xargs`, `env`, `nice`, `nohup`, `time`, `timeout`, `command`, `exec` or `sudo`. Between the wrapper and the shell, options, assignments, words without a letter such as `10`, `{}` or `%`, and durations such as `10s` are skipped. Any other word is the command being run, so `nice echo sh -c '...'` runs `echo`.
- `find`, where the command follows `-exec` or `-execdir`.

A finding still quotes the whole command from the card.

**Wrapped bare lists.** An indented line that starts no list item carries on the item above it, as if the two were one line. The item ends at a blank line, at a line that is not indented and at a nested item. Every other rule for bare paths stays: the first word that is no path, "and" or "or" ends the reading, and so does a code span.

Also:

- Only `criterion_scope_findings` and `index_step` use the new traversal. `shell_commands` also serves the `local-copy`, `digest-pins` and `neighbour-checks` readers, so what it yields does not change. Those three readers, and the plan that card-test reads, stay as they are.
- The finding types and their message templates stay as they are.
- `inline_code_spans` and `path_token` are not changed.
- The frozen test is under Scope because the card brings it. Nobody edits it.

## Checks

- red: bash scripts/lint-nested-commands-contract-smoke.sh
- green: bash scripts/lint-nested-commands-contract-smoke.sh not_run wrap_ends local_copy_kept digest_pins_kept neighbour_checks_kept
- red/green after 453-lint-reader-follow-ups: bash scripts/lint-reader-follow-ups-contract-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/neighbour-checks-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/digest-pins-contract-smoke.sh
- green: bash scripts/measured-basis-contract-smoke.sh
- green: bash scripts/smokes-keep-their-mode-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh

## Acceptance criteria

Each Check exits 0 after the change. Named cases belong to Check 1.

1. **A working-tree reading counts wherever the shell runs it.** `tree_reading_inside`.
2. **A commits-only listing is refused there too.** `commits_only_inside`.
3. **An index step is refused there too.** `index_step_inside`.
4. **Text the shell would not run is not read.** `not_run`.
5. **A bare list is read to its end and no further.** `wrapped_inputs` and `wrap_ends`.
6. **Nothing else about lint changes.** `local_copy_kept`, `digest_pins_kept` and `neighbour_checks_kept`, and every Check after the second exits 0. The verifier reads `git diff <dispatch-base-sha> -- scripts/card-lint.sh`, which covers committed and uncommitted work, and confirms that `inline_code_spans` and `path_token` are untouched, that nothing but `criterion_scope_findings` and `index_step` uses the new traversal, and that no finding type or message template is added, removed or reworded.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded base, together with `git status --short --untracked-files=all`, new files included. Only the files under Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/lint-nested-commands-contract-smoke.sh`
- **Assertions digest:** `sha256:bc1ba841a9bf964248537a6962c6cfa3bd211aabd3d408101725db40dbd6dc33`
- **Oracle proof:** Red was proved at `f0ee1f6e`, without the prerequisite card 453: Check 1 exits 1. First failure, `tree_reading_inside: reported form: expected 0 scope-base, got [['scope-base', ...`. `commits_only_inside`, `index_step_inside` and `wrapped_inputs` are red too, each at its reported form. `not_run`, `wrap_ends`, `local_copy_kept`, `digest_pins_kept` and `neighbour_checks_kept` are controls and pass (Check 2). The same four are red on a stand-in of card 453. All nine pass on a disposable stand-in built on that one, on the host and in the Codex sandbox. Forty-eight altered stand-ins, each breaking one rule, turned the case that covers it red (`mut462-cr.log`). Over 1,305 real cards in 18 repositories no finding or plan field moves against the base (`corpus-462.jsonl`), so no existing card is refused for something new. The logs and the stand-ins are author scratch, not committed.
- **Regression list:** Forty-one existing smokes that call card-lint or card-test, or that the last five cards on `scripts/card-lint.sh` carry, card 453's among them, were rerun on the revised stand-in (`reg462c.tsv`, author scratch). Forty exit 0. `card-lint-smoke.sh` failed once in that run, on a loaded machine, and its output was not kept. It then passed 18 times out of 18 on the stand-in and 15 out of 15 on the base, so the cause is not known. Of the neighbours' Checks, these are left out because they test the template, the skills, the gate or the halt guards: `card-baseline-guidance-contract-smoke.sh`, `card-template-fields-smoke.sh`, `card-template-smoke.sh`, `contract-gate-end-marker-contract-smoke.sh`, `halt-guards-contract-smoke.sh`, `preparation-tiers-contract-smoke.sh`, `preparation-trial-contract-smoke.sh` and `run-design-batch-preparation-contract-smoke.sh`.
- **Residual risk:** Lint reads words and expands nothing. A script in a variable, a here-document or `eval` stays unread. So does one behind a wrapper that is not listed, a wrapper option whose separate value holds letters, such as `env -u HOME`, or a shell keyword such as `if`. A bare list whose next line is not indented is read to the end of its first line. Only an `-o` or `-O` option is known to take a value before `-c`.
- **Preparation receipt:** Harness card. No Check needs the process table, the network or a browser. This card amends no frozen test. The parent records the cold read and usage, and re-proves on the base that holds card 453.

## Out of scope

- The `local-copy` note for a Node tool inside a substitution or a script.
- The separate placeholder pattern in `criterion_commands`.
- `templates/stage-card.md`, the skills and every existing frozen test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. The worker and verifier on card 427, one reader in the same script, measured 3,857,048 tokens, and one fixer round took 4,019,426 more. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/462-lint-nested-commands.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories.

## Recovery log

- Fixer round 1, dispatched 2026-12-25T13:48:01Z on base 74fadb624c667bbea0bb4f19c2fd09e14aca4d4f. Fixed from a3dec806f48192df8c5dc71b317c85073df418f6 (wip/462-lint-nested-commands-attempt-1) in 4d7a7c0a6f1fc6269d6a295a18690bf070e4d659. The nested shell reader skipped the argument of o or O only when the flag was a standalone word. With a clustered flag it could mistake the option value for a script filename or for the -c script.. Evidence in state/uat/462-lint-nested-commands/fix/1/evidence.md.
