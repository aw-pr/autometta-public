# Stage card 404: Card 206's pin of card 194 follows the amended test

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/404-stacked-start-pin-follows-card-194
- **Source:** Follow-up correction to card 364, whose Proposal is P-20261222-b0ee. This card has no approved Proposal of its own.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/stacked-start-contract-smoke.sh, stage-cards/206-stacked-start.md, scripts/stacked-start-pin-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for one line and one card note. Opus 5.6 independently checks that the pin moved and nothing else did.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Card 364 (`a346617c`) amended card 194's frozen test and recorded the new digest on card 194. Card 206's frozen test pins card 194's digest in `case_frozen_others`, and nobody ran it against that amendment. At `9c7665e9` `scripts/stacked-start-contract-smoke.sh` exits 1 with `frozen-others: card 194's frozen test changed`, so every card that lists it as a green Check is blocked. Card 361 is the first.

## Objective

Card 206's frozen test accepts card 194's test as card 364 amended it, and still refuses any other change to it.

## Inputs (read these in your own context)

- `scripts/stacked-start-pin-contract-smoke.sh` (frozen). Read it first.
- `scripts/stacked-start-contract-smoke.sh`: `case_frozen_others`.
- `stage-cards/206-stacked-start.md`: `Contract test` and the two Amendment sections.
- `stage-cards/194-ready-siblings-land-in-order.md`: the Amendment of 22 December 2026, to read only.

## Deliverables

1. `scripts/stacked-start-contract-smoke.sh`: this card authorises one amendment to card 206's frozen block. In `case_frozen_others` the digest expected of `ready-siblings-landing-contract-smoke.sh` moves from the first value to the second. The case still proves that card 194's and card 195's frozen tests are the recorded ones.
2. `stage-cards/206-stacked-start.md`: set the `Assertions digest` line to the new digest. Append `## Amendment, <day> <month> <year>` at the end, naming card 404, card 364 and P-20261222-b0ee, the case `frozen-others`, what it still proves, and all four digests in full. Say that it follows card 364's amendment as a correction and claim no operator approval of its own.

| Digest | Before | After |
| --- | --- | --- |
| Card 194's, pinned in `frozen-others` | `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b` | `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e` |
| Card 206's own | `sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a` | `sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962` |

## Constraints

- Nothing else in card 206's frozen block changes.
- The old digests on cards 194, 195, 206 (Constraints and earlier Amendments) and 364, and in card 364's smoke, are records of what was true then. Leave them.

## Checks

- red: bash scripts/stacked-start-pin-contract-smoke.sh
- red: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/stacked-start-pin-contract-smoke.sh records
- green: bash scripts/stacked-start-runner-contract-smoke.sh
- green: bash scripts/verifier-overlap-wake-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh owners

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The pin follows card 194 (follow-up to card 364, P-20261222-b0ee).** Check 1, `pin`: `frozen-others` passes, and still fails on a changed card 194 test. Check 2 exits 0 with every case run.
2. **The amendment is recorded.** Check 1, `owners`: card 206's block changed only as Deliverable 1 says, and its card carries the new digest and the dated note. `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/206-stacked-start.md --base <dispatch-base-sha>` exits 0.
3. **Records stay.** Checks 3 to 6 stay green.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/stacked-start-pin-contract-smoke.sh`
- **Assertions digest:** `sha256:a11668af3e7e2df230598c0eb8901b9edad22495c9511b135816a45fb569c6a5`
- **Oracle proof:** At `9c7665e9`, Check 1 exits 1: `pin: card 206's frozen-others exits 1` with `card 194's frozen test changed`, and `owners: card 206's smoke is not amended`. Check 2 exits 1 at the same case. `records` is a control and passes on the base. All three cases pass on a disposable stand-in, where card 206's full smoke exits 0 on the host and in the Codex sandbox. Eight altered stand-ins each turned their named case red: the pin left or removed, one more change in the block, the digest or note missing, the cause or pin missing from the note, and a rewritten record.
- **Residual risk:** The smoke pins today's digest of card 206's block, so a later authorised amendment of that block turns `owners` red, as it does for card 364's `owners`.
- **Preparation receipt:** Harness card. Seats checked, every pin of the changed digests searched for in the whole tree, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

A general check that finds pins of an amended digest, card 361, and any change to card 194's or card 195's test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for one line and one note. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or a test altered beyond Deliverable 1 fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3 with jsonschema and yaml. Homes and agents are disposable stubs. No network or live credentials.
