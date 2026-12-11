# Stage card 255: The preparation meter measures and never interrupts

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/255-prep-meter-passive
- **Proposal:** P-20261208-2a9b
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. The change removes a code path and rewrites a few paragraphs, so medium worker effort and no frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, medium effort, read-only), pooled read of cards 255, 256 and 257 on 10 December 2026. No material finding on this card. One minor point (say that `--source` is still accepted and stored) was folded in.

## Surfacing concern

Card authoring carries a preparation meter. `autometta prep-start CARD --checkpoint N` starts it, the session hook then puts a notice into the chat at 50% and at every multiple of the checkpoint, and the card-review skill tells the author to stop there and let the operator decide. The decision has never changed anything. On 8 December the meter crossed a 1.4M checkpoint ten times while four cat-herdr cards were drafted, and the operator said "remove card authoring prompts limits. They are pointless." On 10 December three contract-crawler cards reached 900 per cent of a 750k checkpoint and the only response was "okay carry on here". A meter started inside a long chat also counts that chat's cached context on every turn, so the percentage is not a measure of the card.

The operator approved the removal on 10 December (P-20261208-2a9b, with P-20261208-14e6 and P-20261210-c121 merged into it). The receipts stay: the preparation trial that runs to 22 December measures preparation tokens per card.

## Objective

`autometta prep-start CARD` starts the meter with no checkpoint. The session hook delivers no preparation line of any kind. The skills, docs and help text describe the meter as passive measurement and no longer tell an author to stop or ask at a checkpoint. `prep-usage` receipts, `prep-stop` and the meter's end at queue insertion work as before.

## Inputs (read these in your own context)

- `scripts/lib/prep-meter.py` (the meter, its thresholds and its notice text)
- `scripts/hooks/escalation-context.py` lines 140 to 155 (the only place a preparation line is delivered)
- `bin/autometta` usage lines for `prep-start`, `prep-stop` and `prep-usage`
- `scripts/add-stage.sh` near line 347 (`prep-meter.py complete`, which must keep working)
- `skills/autometta-card-review/SKILL.md`, "Preparation must earn its cost" and "Snapshot preparation usage"
- `skills/autometta-run-design/SKILL.md`, section 5
- `docs/cost-log.md`, "Preparation meter"; `MANUAL.md` rows for `add-stage` and `prep-start`; `README.md` line naming the meter
- `scripts/prep-meter-passive-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/lib/prep-meter.py`: `--checkpoint` becomes optional. A value passed by an old invocation is accepted and has no effect. Remove the threshold, notice and late-start code that nothing calls any more. `prep-start` (including its `--source` arguments, which are still accepted and stored), `prep-stop` and `complete` keep their behaviour, and the meter file keeps its location and its `card`, `since` and `sources` keys.
2. `scripts/hooks/escalation-context.py`: the hook no longer asks the meter for lines. Escalations, lessons and lifecycle notices are delivered exactly as before.
3. `bin/autometta`: usage shows `prep-start CARD` and no longer mentions notices or percentages.
4. `skills/autometta-card-review/SKILL.md`:
   - Remove the default checkpoint, the instruction to stop adding preparation at the checkpoint, the sentence that the operator decides at the checkpoint, the description of the notices, and the instruction to take a receipt at each checkpoint notice.
   - Keep the heading `### Snapshot preparation usage`, the `prep_autometta` function, `prep-start` (without `--checkpoint`), `prep-stop`, the admission receipt and the sentence about staggering drafting sessions and reading the shared receipt early.
   - Say in one sentence that the meter is passive measurement: it records and never stops or interrupts authoring.
   - Leave the "Preparation trial" section as it is.
5. `skills/autometta-run-design/SKILL.md`: replace the sentence that points to the checkpoint and bounded-attempt rules. Preparation is still recorded with a receipt at admission; nothing caps it.
6. `docs/cost-log.md` "Preparation meter", `MANUAL.md` (the `prep-start` row) and `README.md` (the meter sentence): describe the meter as it now is.

## Constraints

Path claims: `scripts/lib/prep-meter.py`, `scripts/hooks/escalation-context.py`, `bin/autometta`, `skills/autometta-card-review/SKILL.md`, `skills/autometta-run-design/SKILL.md`, `docs/cost-log.md`, `MANUAL.md`, `README.md`.

- Do not edit `scripts/lib/prep-usage.py` or `scripts/add-stage.sh`. Receipts and the meter's end at insertion are unchanged.
- Do not edit `docs/reviews/`, `HANDOFF.md`, `memory/` or any stage card. They are dated records.
- The frozen smokes of cards 223 and 245 (`scripts/prep-meter-contract-smoke.sh`, `scripts/prep-meter-continues-contract-smoke.sh`) asserted the notices this card removes. The orchestrator retired both files in the commit that added this card, on the operator's approval, and this card's oracle carries forward the behaviour they pinned that survives: the meter file, `prep-stop`, the end at insertion, and undisturbed escalation delivery. Do not restore them.
- Frozen guidance smokes that read the edited skills stay green unchanged: `preparation-trial-contract-smoke.sh` (needs the `### Snapshot preparation usage` heading), `oracle-and-card-review-guidance-contract-smoke.sh` (needs the stagger, draft, receipt, early sentence), `card-test-contract-smoke.sh` (needs "named risk").
- British English, no em dashes, none of the repo's banned words, repo-relative paths only.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None of them reads the meter.

## Checks

- red: bash scripts/prep-meter-passive-contract-smoke.sh
- green: bash scripts/preparation-receipt-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's six cases are the whole of its coverage.
   - `start_without_checkpoint`: `prep-start CARD` with no flag starts the meter and records `card` and `since`.
   - `checkpoint_still_accepted`: an old invocation with `--checkpoint` still starts it.
   - `hook_silent`: with a meter running and usage far past any old threshold, in either family and with a late start, the hook delivers no preparation line.
   - `escalation_still_delivered`: a pending escalation still reaches the chat while a meter runs.
   - `stop_and_complete`: `prep-stop` ends the meter; inserting another card leaves it; inserting the metered card ends it.
   - `prose`: the skills, docs and help text no longer state the checkpoint rule or describe notices, and the card-review skill calls the meter passive measurement.
2. The independent verifier reads the changed prose in deliverables 4 to 6 against the changed code and fails the stage on a statement the code contradicts, or on any remaining instruction to stop, pause or ask the operator because of preparation spend. It confirms from the diff against the recorded dispatch base that no file outside the Path claims changed. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/prep-meter-passive-contract-smoke.sh`
- **Assertions digest:** `sha256:72fc7186a0eb6574253ec646461e11546560a8ae7d14f78e3ee96c5c3f6a2497`
- **Oracle proof:** On dev `cef5b73`, each case run alone:
  - `start_without_checkpoint` exits 1 at "autometta prep-start: usage: autometta prep-start [-h] --checkpoint CHECKPOINT".
  - `hook_silent` exits 1 at "claude meter line at 50 tokens".
  - `escalation_still_delivered` exits 1 at "meter line beside escalation"; its escalation half passes on base.
  - `prose` exits 1 at "card-review does not call the meter passive measurement".
  - `checkpoint_still_accepted` and `stop_and_complete` pass, as regression guards should.

  Negative cross-check, in scratch copies of the tree: renaming the flag fails `checkpoint_still_accepted`; a hook that drops the escalation fails `escalation_still_delivered` at "escalation not delivered"; a no-op stop and an insertion that ends any meter each fail `stop_and_complete`. A scratch copy with the checkpoint optional and delivery silenced passes cases 1 to 5.

## Out of scope

Changing what `prep-usage` measures or how it prices. Changing the preparation trial or which preparation steps a card needs. Runtime budgets, quota gates and queue admission. The cost tolerance setting (card 257).

## Budget

- **Preparation allowance:** none set. The operator removed the preparation checkpoint on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. They use a temporary controller home and temporary repos, and read no live state.
