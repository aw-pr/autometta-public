# Stage card 493: Three pieces of guidance sit where the reader meets them

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/493-guidance-where-the-reader-meets-it
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-d00c
- **Also closes:** P-20261228-fced, P-20261228-0d32
- **Capabilities:** orchestration
- **Path claims:** skills/autometta-card-review/SKILL.md, skills/autometta-oracle/SKILL.md, skills/yolo/SKILL.md, templates/stage-card.md, scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Bounded wording against a frozen test, read for meaning by the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at 490b1e3f; findings folded in

## Surfacing concern

- **P-20261227-d00c.** Three of the first four essay cards in an emergence-lab batch failed their first verification on one sentence each: a share measured at one grid width, a symmetry that held in the data but not in the lit picture, and a bound taken from an average rate. The cards asked for evidence per sentence, and never asked the worker to look for a counterexample.
- **P-20261228-fced.** With Swift 6.4 and Xcode 27.0 beta 5, XCTest left some failed assertions out of its log and total when a non-isolated async test awaited between assertions: 2 to 7 per cent of failures in a small package, and up to 11 of 14 in a real contract. The verdict was right every time. A class marked `@MainActor` lost none. Measured on 28 December 2026; the mechanism is unknown.
- **P-20261228-0d32.** Agents wrap `rm` in `sh -c`. Claude Code prompts for a removal it cannot inspect inside a nested shell, in every permission mode, and neither an allow rule nor a hook can approve it. A headless agent then stops.

None of the four files says any of this at `c9a50f9c`.

## Objective

The card author, the oracle author, the worker, the verifier and the attending chat each find the rule in the text they already read.

## Inputs (read these in your own context)

- `scripts/guidance-where-the-reader-meets-it-contract-smoke.sh` (frozen). Read it first.
- `skills/autometta-card-review/SKILL.md`: section 1, item 12.
- `skills/autometta-oracle/SKILL.md`: Procedure, steps 4 and 5.
- `skills/yolo/SKILL.md`: "Deciding alone".
- `templates/stage-card.md`: "Constraints".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

Each rule is one list item or paragraph of one to three sentences.

1. `skills/autometta-card-review/SKILL.md`, section 1, item 12 (P-20261227-d00c): on a prose or documentation card, tell the worker to try to break every number, bound and universal claim before finishing, at other sizes, starting points and renderers. A claim that does not hold there is corrected or worded as typical.
2. `skills/autometta-oracle/SKILL.md`, Procedure, step 4 or 5 (P-20261228-fced): judge a wrong version of an async XCTest contract by its verdict, not by how many cases or assertions fail. When the count matters, put `@MainActor` on the class, above the frozen markers, and say that this is a permitted exception because it decides no verdict. Name Swift 6.4 and Xcode 27.0 beta 5 as the toolchain it was measured on, and say to check again after a toolchain change. In the same edit, add the annotation to step 4's list of what may stay outside the markers ("Only paths, `fail()`, temp-dir setup and the final PASS line stay outside"), so the two agree.
3. `templates/stage-card.md`, Constraints (P-20261228-0d32): a visible list item after the placeholder, so that every new card carries it to its worker and verifier. A removal is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Give the reason: Claude Code prompts for a removal it cannot inspect, and no rule can allow it.
4. `skills/yolo/SKILL.md`, "Deciding alone" (P-20261228-0d32): the same rule and reason, for the attending chat.
5. `scripts/guidance-where-the-reader-meets-it-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Add at most 20 lines across the four files. Add no heading, renumber nothing, and change no existing sentence except the list in deliverable 2.
- Do not state the XCTest finding as true of other toolchains, and do not explain why it happens.
- No proposal ids, card numbers or project names in the added prose.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- green: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh kept
- green: bash scripts/card-template-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/oracle-pending-lines-and-reruns-contract-smoke.sh
- green: bash scripts/yolo-card-wording-permission-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1. The verifier also reads each rule against its deliverable, since the cases find elements and not meaning.

1. **Prose cards (P-20261227-d00c).** Case `prose_claims`, read against deliverable 1.
2. **XCTest counts (P-20261228-fced).** Cases `xctest_counts` and `outside_the_markers`, read against deliverable 2. Reject wording that extends the finding past the named toolchain, or that lets an author ignore the verdict.
3. **Removals (P-20261228-0d32).** Cases `removal_in_the_card` and `removal_in_yolo`, read against deliverables 3 and 4.
4. **Nothing else moved.** Case `kept`, and the verifier confirms the Constraints from the diff: the length of each rule, the 20-line limit, and that no other sentence changed. The test does not measure these.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the Path claims changed.

Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/guidance-where-the-reader-meets-it-contract-smoke.sh`
- **Assertions digest:** `sha256:60068c605f2e49e174864868ba0f70fc33e9d58ec8985a044cfb18f47f81c3d6`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `prose_claims: skills/autometta-card-review/SKILL.md, 1. Interview, briefly: no single list item or paragraph carries the rule`. The other four rule cases fail at their own assertions, and `kept` passes there as the control. A disposable stand-in passes all six. Ten single changes to it each turned only their own case red: each rule left out, the list in step 4 not extended, each reason for the plain `rm` left out, the template's rule put before the placeholder, the XCTest rule moved to step 7, and a kept line removed. Author scratch, not committed: `m493.py`.
- **Residual risk:** The test finds elements in the right place, not meaning, so the verifier reads the diff. The XCTest and prompt findings are the proposals' own measurements, not repeated here.
- **Preparation receipt:** Harness card. Base red, stand-in and mutants recorded. On an uncommitted stand-in, 56 of the 57 smokes that name one of the four files or read the skills folder exit 0, Checks 3 to 8 among them. The other, `session-start-escalations`, missed its one-second limit once under load and passed alone. After the cold read changed the oracle wording, the 16 that read that skill ran again on the final stand-in and exit 0. The rest are left out of Checks for that reason. Usage recorded by the parent.

## Out of scope

- `templates/worker-prompt.md`, `templates/verifier-prompt.md`, `CLAUDE.md`, `docs/` and every other skill.
- Cards already written.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. 459-oracle-browser-evidence-and-refreeze, a comparable wording card, took 1.3M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
