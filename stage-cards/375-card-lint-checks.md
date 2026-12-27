# Stage card 375: Strict lint catches four card faults that cost a run

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/375-card-lint-checks
- **Source:** Weekly backlog, 23 December 2026. P-20261223-2350 was still proposed; the operator's words of 23 December 2026 cover it: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return." The others were approved on 22 December 2026: "Approve non-policy, report after".
- **Proposal:** P-20261218-1b76
- **Also closes:** P-20261219-48af, P-20261223-2350, P-20261115-0221 (the card-lint half), P-20261219-be81 and P-20261214-8dc9 (the lint message and the template sentence)
- **Capabilities:** orchestration, card-authoring
- **Path claims:** scripts/card-lint.sh, templates/stage-card.md, scripts/card-lint-checks-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 adds four small readers to one script whose helpers already parse criteria, code spans and shell words. Opus 5.6 checks from the other family that good cards stay unreported.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at c1e02881; findings folded in at the commit titled "card(375): fold in the cold read".

## Surfacing concern

Four faults passed strict lint and reached a dispatch or a queue:

- A Codex seat ran Vitest through a linked `node_modules`. It died with EPERM in the sandbox and four criteria never ran (market-emergence 04).
- A card listed an Input that is not on the base. Lint reads Input paths only from backticks, and that repository lists them bare (promo-flow 114).
- A scope criterion compared the dispatch base with `HEAD`. The candidate is uncommitted when the verifier runs, so the command lists nothing (promo-flow-review 117). Guidance for authors had already landed and did not hold.
- A Deliverable asked the worker to untrack files. A worker may not change the Git index, so attempt 1 failed (promo-flow 56).

The existing `scope-base` message also still recommends the dispatch SHA, which card 371 found to be wrong for a live candidate.

## Objective

`scripts/card-lint.sh --strict` reports each of the four faults with the repair, and stays silent on the good forms beside them.

## Inputs (read these in your own context)

- `scripts/card-lint-checks-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh` (`criterion_items`, `inline_code_spans`, `shell_tokens`, `path_token`, `requires_fields`, `lint_card`)
- `templates/stage-card.md`

## Deliverables

1. `scripts/card-lint.sh`: the four readers in the tables under Constraints, and a new message for the existing `scope-base` finding on a Checks row. That message recommends `git diff --name-only HEAD` with `git status --short --untracked-files=all` and no longer recommends the dispatch SHA.
2. `templates/stage-card.md`: in the Acceptance criteria comment, "A scope criterion measures the working tree against the run worktree's `HEAD`, new files included", followed by the same two commands. In the `Worktree dependencies` comment, say that a Codex seat that runs npx, vitest, vite or tsc needs `local-copy`, because a linked `node_modules` can fail with EPERM in the sandbox.

## Constraints

What each reader reads. None of the new readers reads an HTML comment.

| Key | Level | Reads | Reports |
| --- | --- | --- | --- |
| `scope-base` | finding | Code spans in each numbered criterion that is not in `Operator criteria`. Fenced blocks are not read. | Once per criterion that has a commits-only listing and no working-tree reading. Names the criterion number and gives both commands above. |
| `inputs` | finding | Under Inputs, outside fences: every path in single backticks wherever it stands, as now, and in addition bare paths at the start of a list item. | The existing message, once per missing path, whether the path is bare, in backticks or both. |
| `index-step` | finding | Code spans and fenced lines under Deliverables. | Once per card. Quotes the command and says that the orchestrator runs it before queueing. |
| `local-copy` | note | Commands in Checks and in the criteria's code spans. | Once per card. Quotes the command, gives the exact metadata line and names EPERM. |

How each decides:

- **Commits-only listing:** `git diff` with `--name-only` or `--name-status` whose second revision is `HEAD`, or whose range ends in `..HEAD`, `...HEAD` or open dots. A `<placeholder>` counts as one revision. Words after `--` are paths.
- **Working-tree reading:** `git status`, or a `git diff` that names at most one revision and is not `--cached` or `--staged`. It must be in the same criterion.
- **Bare Input paths:** the leading words of the item, for as long as each is a path under the existing `path_token` rule. A comma, "and" or "or" may join them, and closing punctuation is dropped. The first other word ends the reading. A web address is not a path.
- **Index step:** `git rm`, `git mv` or `git update-index` anywhere in the span or line, also after a pipe. A span that holds only the command name and options is a mention and is not reported. Nor is `git -C DIR`, which works on another repository.
- **Node tool:** a command whose first word, after assignments, is `npx`, `vitest`, `vite` or `tsc`, by name or by path. Each command between shell operators counts. In a criterion the tool must have an argument, since a bare name is prose.
- **Who needs the copy:** the note applies when a Codex worker or verifier runs in the sandbox and the card has no `Worktree dependencies` line. `Requires GUI` lifts the sandbox for both. `Requires host access: verifier` lifts it for the verifier only.
- **Declared seats only:** the note reads the card, never `AUTOMETTA_CODEX_SANDBOX` or a repository's `codex.sandbox` setting, although `resolve_codex_sandbox_decision` lets both override the host access line. A card is linted on one host and may run on another, so its lint result must not depend on local settings. `autometta card-test` replays in the effective sandbox and reports a denial there, and a missed note blocks nothing.

Also:

- A note never changes the exit status. Findings exit 1 under `--strict`, as now.
- A Checks row that compares the dispatch base with `HEAD` stays accepted, as card 241 froze it.
- No grandfathering by date. Lint runs when a card is prepared, and a landed card is not linted again.
- Reuse the parsers already in the script. Do not change what `path_token`, `criterion_items` or `inline_code_spans` return, because card-test reads the plan built from them.

## Checks

- red: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh scope-accepted local-copy-not-needed
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/card-baseline-guidance-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/card-template-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A commits-only scope criterion is refused (P-20261223-2350).** `scope-commits-only` and `scope-accepted`.
2. **The older scope message and the template point at the working tree (P-20261219-be81, P-20261214-8dc9).** `scope-message` and `template`.
3. **A bare Input path is checked (P-20261219-48af).** `bare-inputs`.
4. **A Deliverable cannot ask for an index change (P-20261115-0221).** `index-step`.
5. **A Codex seat without a private dependency copy is noted (P-20261218-1b76).** `local-copy`, `local-copy-not-needed`, `local-copy-reads-the-card-only` and `template`.
6. **Nothing else about lint changes.** Every Check after the first exits 0.
7. **Scope.** The verifier runs `git diff --name-only HEAD` and `git status --short --untracked-files=all` in the run worktree, and `git diff --name-only <dispatch-base-sha> HEAD` for anything already committed. Only claimed paths changed. It reads the content of the change with `git diff HEAD` for two rules that no case covers: nothing new depends on `Authored`, and `path_token`, `criterion_items` and `inline_code_spans` return what they did. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/card-lint-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:c64b660543c217b5b57f54dff9a8a714e413ad62ac67470e31c4eeae40878fbd`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1. First failure, `scope-commits-only: reported card: expected one scope-base finding, got []`. `scope-message`, `bare-inputs`, `index-step`, `local-copy`, `local-copy-reads-the-card-only` and `template` are red too, each at its first missing piece. `scope-accepted` and `local-copy-not-needed` are controls and pass on the base. All nine pass on a disposable stand-in, on the host and in the Codex sandbox. Fifty-five altered stand-ins, each without one rule, turned their named case red (`mut375.log`). Of the 36 existing smokes that run lint or card-test or read the template, 33 exit 0 on the base and on the stand-in (`reg375.tsv`). Three exit 1 on both with the same last line, and are not Checks: `card-check-contract`, `shared-preflight-contract` and `verifier-host-access-contract`. Over about 1,200 real cards in 15 repositories, the stand-in added 81 `local-copy` notes, 49 `scope-base`, 18 `inputs` and 4 `index-step` findings; the one false report found, a `git -C` line for a fixture, is now an accepted form (`corpus-new.txt`). The logs are author scratch, not committed.
- **Residual risk:** The readers see fixed forms. An index command written without backticks, a Node tool behind `npm run`, `timeout` or `env`, and a scope listing against a commit other than `HEAD` stay unreported. A criterion about a replay of committed work must also name a working-tree reading, which costs it one harmless command. `npx tsc --noEmit` writes nothing and often works through the link, so its note can be unneeded; the proposal names it, and a note blocks nothing.
- **Preparation receipt:** Harness card. Seats checked: no Check needs the process table, the network or a browser. Consumers of the lint output and of the template searched for. Base red, stand-in green, altered stand-ins and existing smokes recorded above. Usage recorded by the parent.

## Out of scope

`skills/autometta-card-review/SKILL.md`, which another card of this batch owns. Repairing older cards that lint now reports. `scripts/card-test.sh` and the worktree provisioning itself (card 376).

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for four readers in one script and two template sentences. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Fixture cards and homes are disposable. No network or live credentials.

## Recovery log

- Attempt 1, dispatched 2026-12-23T15:44:51Z from `20d288402d76ca7600df1defae2e8fdc1ccaf7aa`. The GPT-6.2 Sol worker reported pass at 15:52Z. The independent Claude Opus 5.6 verifier returned FAIL at 16:14:51Z on criterion 1 and on two entries it added for the Constraints (its entries 8 and 9); criteria 2 to 7 passed, the contract check passed at the recorded digest and all 12 Checks exited 0. Every failed entry is classed `implementation`. The tick preserved the work on `wip/375-card-lint-checks-attempt-1` at `0981ec3d84fab7222a42378ddefa003bd8886052`. The tick opened its fix loop and closed it as `fix-refused` with no round run, because another stage was in progress on the clone (P-20261222-5dac); no fixer round was used. The card as dispatched, the envelope, the verdict, both logs and the verifier's reproduction are checksummed in `state/uat/375-card-lint-checks/attempt-1/`. The pair used 3,957,587 cache-inclusive tokens (worker 2,509,300, verifier 1,448,287) against the 3M basis. Diagnosis: two bounded defects, set out in the re-brief below. No requirement, threshold or frozen assertion changed. Next attempt is 2.

Re-brief for attempt 2.

Start from the preserved work. Apply it as a patch onto the dispatch base: `git diff 0981ec3d84fab7222a42378ddefa003bd8886052^ 0981ec3d84fab7222a42378ddefa003bd8886052 -- scripts/card-lint.sh templates/stage-card.md | git apply`. Keep this card and the frozen test from the dispatch base. Everything else the verdict checked passed, so confine changes to the two defects below, both in `scripts/card-lint.sh`. Leave `templates/stage-card.md` as attempt 1 wrote it. Reproduce each defect red before its fix and green after it, and put both outputs in the envelope. Line numbers refer to attempt 1's patched file.

Each defect is named by its class. No frozen case covers either, so a green Check 1 does not show the repair. The verifier will look for other members of each class.

1. A placeholder that contains a space is still one revision (criterion 1 and the Constraint "A `<placeholder>` counts as one revision"). `shell_commands` (line 316) replaces only `<[^<>\s]+>`, so `<dispatch base>` is split at the angle brackets and the listing is read as a working-tree diff. Each of these criterion texts must report `scope-base` once, as the same text with `<dispatch-base>` does today:
   - `git diff --name-only <dispatch base> HEAD` lists only claimed paths.
   - `git diff --name-only <dispatch base>..HEAD` lists only claimed paths.
   - `git diff --name-only $base HEAD` and `git diff --name-only <dispatch base> HEAD` list claimed paths.

   A criterion that pairs any of them with `git status` in the same criterion stays silent. Real cards with the spaced form: criterion 5 of `stage-cards/329-failure-cap-counts-a-stage-once.md`, and `templates/fixer-prompt.md` and `docs/dispatch-contract.md` write the placeholder this way.
2. A word inside a code span is not a bare path (the Constraint on the `inputs` row and the Objective's "stays silent on the good forms"). The bare-path reading in `path_tokens` (from line 501) splits the item on whitespace without regard to code spans. An Inputs item that starts with a code span of several words, such as one beginning `scripts/proposals.sh show` inside single backticks, is read as the bare path `scripts/proposals.sh` with a stray opening backtick and reported missing although the file exists. Required: the bare reading covers only words outside code spans and ends at the first code span; the backtick reader keeps reading a single-backtick span that is wholly a path, as now. `path_token`, `criterion_items` and `inline_code_spans` return what they return today. Strict lint of `stage-cards/232-oracle-and-card-review-guidance.md`, `stage-cards/233-escalations-and-yolo-guidance.md` and `stage-cards/234-verifier-prompt-wording.md` prints OK again, as it does on the dispatch base. A fixture item `- src/present.txt add and its options.` with the first three words in one single-backtick span reports nothing when `src/present.txt` exists.

The verifier's reproduction is kept at `state/uat/375-card-lint-checks/attempt-1/repro.py` with its output in `repro.log` beside it; it takes the repository root and a scratch fixture repository. Its three FOLLOW-UP notes (a reading inside a command substitution, a bare list that wraps onto a second line, and `sh -c` with a quoted script) failed no entry and are outside this attempt.

Both seats run all 12 Checks again, one at a time. The independent verifier repeats both reproductions with fresh fixtures, tries at least two further members of each class, lints cards 232, 233, 234 and 329 on the dispatch base and on the candidate, and confirms that the diff against the dispatch base still touches only the claimed paths.
