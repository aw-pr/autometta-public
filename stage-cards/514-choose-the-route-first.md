# Stage card 514: A small change takes a small route

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/514-choose-the-route-first
- **Source:** Operator, 31 December 2026: "yes please card a lighter route there comes a point we spend more carding than we do running for no reason. We also need to review skills so that the appropriate route is taken."
- **Proposal:** P-20261231-8e2c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** skills/autometta-card-review/SKILL.md, skills/autometta-run-design/SKILL.md, skills/autometta-oracle/SKILL.md, skills/autometta-weekly-review/SKILL.md, scripts/choose-the-route-first-contract-smoke.sh
- **Pairing rationale:** Agreed wording placed in four skills, by Sol 6.2 at medium effort. Opus 5.6 reads it for meaning from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** not taken. Prepared by the lighter route the operator asked for on the Source line, which makes it optional

## Surfacing concern

The skills size preparation by the kind of file and the judge, never by the size or the risk of the change. "Full preparation is required on harness and UI cards" gave two emergence-lab changes, a loading spinner and a brush size, two references, two browser contracts and a 45 minute rehearsal. That took about two hours before anything was queued, and both then landed in chat. No carding skill asks whether a change needs a card, tells the operator the cost first, or says when to stop.

## Objective

Every carding skill sends an author to one short section that picks a route by size and risk, gives the operator the cost first and says when to stop.

## Inputs (read these in your own context)

- `scripts/choose-the-route-first-contract-smoke.sh` (frozen). Read it first.
- `skills/autometta-card-review/SKILL.md`: from the top to "Recovery limit".
- `skills/autometta-run-design/SKILL.md`: the start of section 1.
- `skills/autometta-oracle/SKILL.md`: "Keep proof proportional".
- `skills/autometta-weekly-review/SKILL.md`: step 7 of the procedure.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/autometta-card-review/SKILL.md`: this section, directly before "Preparation must earn its cost". You may tighten the wording. The rules, the limits and the link names stay.

   > ## Choose the route first
   >
   > Pick the route by the size and the risk of the change, not by the folder it
   > sits in or who will judge it. Take the first row that fits.
   >
   > | Route | When it fits | What it needs |
   > | --- | --- | --- |
   > | In chat | The operator is present, the change is a few lines and easy to undo, and an existing test or a look by eye settles it | No card. Make the change, run the tests that cover it, commit |
   > | Small card | About 30 changed lines or fewer in named files, tests aside, and no landed frozen test changes | The steps below |
   > | Any other card | Everything else | [Preparation by card tier](#preparation-by-card-tier) |
   >
   > A small card needs one frozen test, its base red, one positive control,
   > strict lint and `card-test`.
   >
   > - The cold read and claims closure are optional on a small card.
   > - Rehearse only the suites that read what the change touches.
   > - A change to the tick, landing, queue admission, a gate, a budget,
   >   credentials, publishing or the form of stored state is never small, however
   >   few lines it takes.
   >
   > Before drafting, tell the operator the route, the preparation time you expect
   > in minutes, and the worker and verifier time beside it. Say so when doing it in
   > chat would be quicker. The operator can name a route, and theirs stands. A
   > harness change made in chat needs their yes to that change.
   >
   > When preparation reaches twice your estimate, or passes the time the worker and
   > verifier are expected to take on a small card, stop and ask the operator: queue
   > the card as it stands, make the change in chat, or carry on.
   >
   > If the reference you built to prove the test is already the finished change,
   > say so and offer to land it in chat.

2. The same file, "Preparation by card tier": after the sentence that requires full preparation, say that a small card, as the new section defines it, takes the steps listed there, even for harness or UI work. Link to the section.
3. `skills/autometta-run-design/SKILL.md`, start of section 1: choose a route for each change before planning lanes, with a link to the section. Leave out of the batch what is quicker in chat, and give the operator the preparation time for the rest.
4. `skills/autometta-oracle/SKILL.md`, "Keep proof proportional": the card's route sets how much proof it needs, with the link. A small card stops at one frozen test, its base red and one positive control.
5. `skills/autometta-weekly-review/SKILL.md`, step 7: give each approved item a route first, with the link, and offer the smallest to the operator as changes to make in chat.
6. `scripts/choose-the-route-first-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- The rules stand once, in the new section. The other places link to it.
- No other sentence changes, except the opening of step 7. What an ordinary, harness or UI card needs stays as it is.
- No proposal ids, card numbers or project names in the added prose.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/choose-the-route-first-contract-smoke.sh
- green: bash scripts/choose-the-route-first-contract-smoke.sh kept
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/review-standing-yes-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The route comes first.** `comes_first`, `in_chat`, `small`, `never_small`, `small_preparation` and `operator_decides`, read against deliverable 1.
2. **The operator hears the cost, and preparation has an end.** `estimate`, `stop` and `finished_reference`, read against deliverable 1.
3. **Every carding skill sends the author there.** `tiers_follow` and `pointers`, read against deliverables 2 to 5.
4. **Bigger cards are as they were.** `kept` and Checks 3 to 7. The verifier confirms from the diff that no other sentence changed.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/choose-the-route-first-contract-smoke.sh`
- **Assertions digest:** `sha256:3df00c06d9c9dd249e4400af40fe137bcc4743c6e26ccf48b7e1486519c40636`
- **Oracle proof:** At `baf96877` Check 1 exits 1 with 11 of 12 cases red. First failure, `comes_first: skills/autometta-card-review/SKILL.md: Choose the route first does not stand before the preparation rules`. `kept` passes there. The wording above, placed as the deliverables say, passes all twelve.
- **Residual risk:** The test finds elements in the right place, not meaning, so the verifier reads the diff. No altered stand-ins were run.
- **Preparation receipt:** Prepared as a small card: base red, one positive control, the neighbours in Checks, strict lint and card-test.

## Out of scope

Lint, `card-test`, templates and `docs/`. The host-wide queue for heavy test runs.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.3M cache-inclusive tokens per worker/verifier pair. 459-oracle-browser-evidence-and-refreeze, a wording card on one of these skills, took 1.3M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
