# Stage card 422: One command runs the landed Checks on the merged tree

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/422-merged-checks
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-5498
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 424-run-checks
- **Scope:** scripts/merged-checks.sh, scripts/run-checks.sh, skills/autometta-run-design/SKILL.md, scripts/merged-checks-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for one new script over an existing runner. Opus 5.6 checks from the other family that it leaves the live checkout and the clones alone and that a red decides nothing.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Forty cards landed in two build clones on 22 and 23 December 2026, each green in its own clone. Two smokes were red on the merged tree:

- `scripts/reassessment-landing-smoke.sh`. Card 393 broke it. It was a Check of the earlier card 388 and not of 393, so nothing ran it again.
- The panel case of `scripts/verifier-host-access-contract-smoke.sh`. Card 354 landed in one clone and 394 in the other. Each clone alone was green.

Both had been in place since 08:32Z. The first run of the merged tree's Checks started at 12:16Z, by hand, and the cutover went live before it had finished. The chat also ran every failure by hand on the live tree and on each clone to learn where it came from. The pass took 83 minutes and no tokens.

## Objective

One command merges the build clones in a throwaway copy, runs the Checks of every landed card there and says where each red comes from.

## Inputs (read these in your own context)

- `scripts/merged-checks-contract-smoke.sh` (frozen). Read it first.
- `stage-cards/424-run-checks.md`, and the runner and contract test it lands under `scripts/`: the runner to use.
- `scripts/batch-baseline.sh` (`run_smoke`): the isolated homes a smoke gets.
- `scripts/card-test.sh` (`short_tmpdir`): why the temporary directory has a short path.
- `scripts/tick.sh`: search for `Autometta-Worker`, the trailer of a landing commit.
- `skills/autometta-run-design/SKILL.md`: section 4.

## Deliverables

1. `scripts/merged-checks.sh` (new, executable), as below.
2. `scripts/run-checks.sh`: only what Deliverable 1 needs, such as running given commands in a given checkout. Its present behaviour stays.
3. `skills/autometta-run-design/SKILL.md`, section 4: a short part on two build clones. Run the command whenever both clones are idle, and always before a cutover. Report the reds to the operator. A red blocks nothing by itself; the operator decides about the cutover.

`bash scripts/merged-checks.sh --out DIR [--timeout SECS] LIVE CLONE...`

| Step | Behaviour |
| --- | --- |
| Read | The `HEAD` commit of LIVE and of each CLONE. Uncommitted work is not read. |
| Merge | In a throwaway copy, onto LIVE, each CLONE in the order given. A conflict ends the run: it names the clone and the files, resolves nothing and runs nothing. |
| Choose | The cards with a landing commit between LIVE and the merged tree. A landing commit has an `Autometta-Worker` trailer and a subject that begins with the stage id. A landed card with no readable Checks is named in the report and left out. |
| Run | Every distinct Check command of those cards on the merged tree, one at a time through `scripts/run-checks.sh`. `--timeout` is the limit for each, 900 when absent. |
| Place each red | Run it again on the merged tree, on LIVE and on each CLONE. |
| Report | On standard output and in `DIR/report.md`: the commits, how many Checks and how many red, and one table row for each red as below. The operator decides what a red means. |

| Check | Card | merged | merged again | LIVE | first CLONE | second CLONE |
| --- | --- | --- | --- | --- | --- | --- |
| the command | the first card that lists it | exit | exit | exit | exit | exit |

The last columns are headed by each checkout's directory name. A test that a tree does not have shows as 127 there.

| Exit | Meaning |
| --- | --- |
| 0 | The pass is complete, with or without reds |
| 1 | It could not be completed: a conflict, or Git or the runner failed. The reason is on standard error. |
| 2 | Refused before anything ran: a bad option, no CLONE, a path that is not the root of a checkout, or a DIR that already exists |

## Constraints

- Report only. No exit status, file or sentence makes a red block a cutover, a landing or a dispatch.
- LIVE and the clones are only read. Their files, index, refs, worktrees and object stores stay as they are.
- Each Check runs with throwaway homes and a throwaway quota directory, with live quota reads off, and with a `TMPDIR` of at most 40 characters.
- On SIGTERM or SIGINT the running Check ends, and the throwaway copy is removed.
- Do not write a second runner beside `scripts/run-checks.sh`.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/merged-checks-contract-smoke.sh
- red/green after 424-run-checks: bash scripts/run-checks-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **Both faults of 23 December would have been found and placed (P-20261223-5498).** `finds_both`: a smoke broken by a later card in the same clone, a smoke that only the merge breaks, and one that fails once and then passes.
2. **It runs what landed, once each, one at a time.** `landed_only`, `serial` and `all_green`.
3. **It changes nothing but DIR.** `sources_untouched`, `isolated` and `interrupted`.
4. **It stops at a conflict and refuses bad arguments.** `conflict` and `refuses`.
5. **A red is reported and blocks nothing.** `finds_both` (exit 0) and `skill`. The verifier quotes the skill passage and confirms that it gives the chat no authority over a cutover.
6. **The runner from card 424 is unchanged for its other callers.** Check 2.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short --untracked-files=all` for uncommitted work, new files included. Only files under Scope changed, and in the skill only the added part. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/merged-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:8c40a78925c93c8c6204f6c26d4ef8cca6e44be8ea45931c403b11de77086b28`
- **Oracle proof:** Red was proved on `7c1cc006`, without the prerequisite card 424: Check 1 exits 1 with `finds_both: scripts/merged-checks.sh is missing`. Every other case is red the same way, `skill` on its missing passage. All ten pass on a disposable stand-in built on card 424's, on the host and in the Codex worker sandbox. Twenty-three altered stand-ins each turned their named case red, among them one that exits 1 for a red, one that repeats reds on the merged tree only and one that runs cards that have not landed (`mut422.log`). The 47 existing smokes run on a stand-in that holds this card and the later cards of its chain have the same exit there as on the base (`regall.log`): all 0 except `scripts/card-check-contract-smoke.sh`, `scripts/shared-preflight-contract-smoke.sh` and `scripts/verifier-host-access-contract-smoke.sh`, which exit 1 on both and are not Checks. Two frozen fixtures went red there on an earlier form of card 429's lint finding only, which is not part of this card, and pass since it was corrected. The logs and the stand-in are author scratch, not committed.
- **Residual risk:** It sees only what some landed card lists as a Check. A stage landed by hand without the trailer is missed. A pass of 227 Checks took 83 minutes, and it starts again from the first Check if it is stopped. A build clone that receives a landing during the pass is reported at the commit read at the start.
- **Preparation receipt:** Harness card. Seats checked: no Check needs the process table, the network or a browser. Readers of the skill searched for. Base red, stand-in green on both seats, altered stand-ins and existing smokes recorded above. The parent re-proves on the base that holds card 424. Usage recorded by the parent.

## Out of scope

- Starting the pass automatically, and any gate on a red.
- `skills/yolo/SKILL.md` and the cutover paragraph of `CLAUDE.md`, which cards 414, 419 and 400 own. One pointer in each is a follow-on.
- Repairing a red, and resolving a conflict.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.5M cache-inclusive tokens per worker/verifier pair, from 6.0M measured for card 378 (a new script of this kind with the same pairing, one fixer round and two verifiers included). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories. Do not run the command on the live checkout or on a build clone.
