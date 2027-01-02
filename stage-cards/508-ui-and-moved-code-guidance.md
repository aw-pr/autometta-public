# Stage card 508: The skills say how to guard a picture and a moved piece of code

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/508-ui-and-moved-code-guidance
- **Source:** Harness reviews of 29 and 31 December 2026. Operator, 29 December 2026: "yes to all as recommended, card the trigger and standing yes". Operator, 31 December 2026, on the batch plan: "Yes to all please and take your recomednations".
- **Proposal:** P-20261228-0bbb
- **Also closes:** P-20261228-64dc, P-20261228-b3e8, and the probe half of P-20261228-0ab4
- **Capabilities:** orchestration
- **Depends on:** 507-amended-contracts-must-have-run
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** skills/autometta-oracle/SKILL.md, skills/autometta-card-review/SKILL.md, scripts/ui-and-moved-code-guidance-contract-smoke.sh
- **Pairing rationale:** Bounded wording against a frozen test, by Sol 6.2 at medium effort. Opus 5.6 reads it for meaning from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at f7215c07, no blockers and no gaps

## Surfacing concern

Four gaps in the guidance, each paid for in December:

- **P-20261228-0bbb.** An emergence-lab card froze a picture by its hash to show that its own diff left it alone. The next approved picture change made that landed test red on a correct build.
- **P-20261228-64dc.** Twelve cards froze a picture under seeded saved settings. A later card changed the preset the page opens on, which no contract covered, and a faulty picture reached production. Finding it cost about 23M preparation tokens.
- **P-20261228-b3e8.** A card moved code into a worker. A frozen test that hooked the old place stopped capturing, and nobody saw, because it was already red for another reason.
- **P-20261228-0ab4.** A UI card was queued with a Codex verifier whose seat could not start Firefox. `card-test` skips criterion commands for a seat with `Requires GUI`, so admission showed only a warning.

## Objective

The oracle author and the card author each find the rule in the list they already work through.

## Inputs (read these in your own context)

- `scripts/ui-and-moved-code-guidance-contract-smoke.sh` (frozen). Read it first; it names the words each rule must carry.
- `skills/autometta-oracle/SKILL.md`: "Browser cases".
- `skills/autometta-card-review/SKILL.md`: section 1, items 2 and 5.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

Each rule is one list item or paragraph of one to three sentences.

1. `skills/autometta-oracle/SKILL.md`, "Browser cases", three rules:
   - A check that a card leaves a picture unchanged compares with the base build served in the same run, not with a hash literal. Where a literal is unavoidable, the card says that a later approved picture change supersedes it.
   - A card that changes rendered output freezes at least one case on a first visit with no saved settings.
   - A card that changes the opening or a preset lists the frozen picture contracts that seed other values, and reruns them.
2. `skills/autometta-card-review/SKILL.md`, section 1:
   - Item 5: a card that moves code between modules, threads or workers lists every frozen test that hooks, routes or patches that code, already-red ones included, and says for each whether its hook still captures.
   - Item 2: before queueing a UI card with a Codex verifier, launch every browser engine the frozen spec uses from a dispatched Codex seat, because card-test skips criterion commands for a GUI seat.
3. `scripts/ui-and-moved-code-guidance-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Add at most 25 lines across the two skills.
- State each rule once. `skills/autometta-run-design/SKILL.md` sends an author to both skills already, so it does not change.
- Add no heading, renumber nothing and change no existing sentence.
- No proposal ids, card numbers or project names in the added prose.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/ui-and-moved-code-guidance-contract-smoke.sh
- green: bash scripts/ui-and-moved-code-guidance-contract-smoke.sh kept
- green: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- green: bash scripts/oracle-pending-lines-and-reruns-contract-smoke.sh
- green: bash scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh
- green: bash scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/regression-rehearsal-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1. The verifier also reads each rule against its deliverable, since the cases find elements and not meaning.

1. **Pictures (P-20261228-0bbb, P-20261228-64dc).** `picture_unchanged`, `first_visit` and `opening_or_preset`, read against deliverable 1. Reject wording that forbids every hash literal, or that contradicts the item on GPU-rendered frames.
2. **Moved code (P-20261228-b3e8).** `moved_code`, read against deliverable 2.
3. **Browser engines (P-20261228-0ab4).** `every_engine`, read against deliverable 2.
4. **Nothing else moved.** `said_once`, `kept` and Checks 3 to 8. The verifier confirms the Constraints from the diff: the 25 lines, the length of each rule and that no other sentence changed.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/ui-and-moved-code-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:afc505b0d02bf31f024434c16adaddff8fc1a72c3b154558157d6ca7eb74a2ad`
- **Oracle proof:** At `a0b780d3` Check 1 exits 1. First failure, `picture_unchanged: skills/autometta-oracle/SKILL.md, Browser cases: no single list item or paragraph carries the rule`. The other rule cases and `said_once` are red too, and `kept` passes there as the control. A disposable stand-in passes all seven. Thirteen single changes to it each turned a case red, among them each rule weakened or left out, one repeated in run design and a kept line removed. Author scratch, not committed.
- **Residual risk:** The test finds elements in the right place, not meaning, so the verifier reads the diff.
- **Preparation receipt:** Harness card. Base red, stand-in and altered stand-ins recorded. Regression rehearsal, on the merged stand-ins of cards 506, 507, 508 and 513: stopped at 70 of 118 smokes, all exit 0, Checks 3 to 7 among them. Check 8 and the other smokes were not run on a stand-in; the parent runs the full suite on the merged result. card-test: run by the parent on the admission commit.

## Out of scope

The other half of P-20261228-0ab4, a route for host evidence on a parked environment FAIL. `scripts/card-test.sh` (card 503). The templates, `docs/` and every other skill. Cards already written.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.3M cache-inclusive tokens per worker/verifier pair. 459-oracle-browser-evidence-and-refreeze, a wording card on the same skill, took 1.3M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
