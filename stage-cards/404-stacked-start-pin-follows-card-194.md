# Stage card 404: Card 206's pin of card 194 follows the amended test

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/404-stacked-start-pin-follows-card-194
- **Source:** Follow-up correction to card 364 (P-20261222-b0ee). Approved on 23 December 2026 under the operator's words of 22 December 2026, "Approve non-policy, report after (Recommended)".
- **Proposal:** P-20261223-42a8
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
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at a13d551a; findings folded in at ba4c8216: the approval is cited, card 206's note is given word for word and `owners` checks all of it, `records` freezes card 206's earlier text, and the receipts are named.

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
2. `stage-cards/206-stacked-start.md`: set the `Assertions digest` line to the new digest. At the end append `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and this text word for word:

```text
Card 404 (P-20261223-42a8, approved on 23 December 2026 under the operator's words of 22 December 2026, "Approve non-policy, report after (Recommended)"). It corrects what card 364 (P-20261222-b0ee) left behind: that card amended card 194's frozen test, and this test still pinned the old digest. In `frozen-others` the digest pinned for `scripts/ready-siblings-landing-contract-smoke.sh` moves from `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b` to `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`. Nothing else in the block changes. The case still proves that card 194's and card 195's frozen tests are the recorded ones.

Digest before: `sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a`. Digest after: `sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962`.
```

| Digest | Before | After |
| --- | --- | --- |
| Card 194's, pinned in `frozen-others` | `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b` | `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e` |
| Card 206's own | `sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a` | `sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962` |

## Constraints

- Nothing else in card 206's frozen block changes.
- The old digests on cards 194, 195, 206 (Constraints and earlier Amendments) and 364, and in card 364's smoke, are records of what was true then. Leave them. On card 206 nothing but the digest line and the new note changes.

## Checks

- red: bash scripts/stacked-start-pin-contract-smoke.sh
- red: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/stacked-start-pin-contract-smoke.sh records
- green: bash scripts/stacked-start-runner-contract-smoke.sh
- green: bash scripts/verifier-overlap-wake-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh owners

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The pin follows card 194 (P-20261223-42a8).** Check 1, `pin`: `frozen-others` passes, and still fails on a changed card 194 test. Check 2 exits 0 with every case run.
2. **The amendment is recorded.** Check 1, `owners`: card 206's block changed only as Deliverable 1 says, and its card carries the new digest and the note, word for word. `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/206-stacked-start.md --base <dispatch-base-sha>` exits 0.
3. **Records stay.** Check 3: card 206's earlier text, its two older Amendments included, is unchanged. Checks 4 to 6 stay green.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/stacked-start-pin-contract-smoke.sh`
- **Assertions digest:** `sha256:b567984c8f474fc5aee1e4c70e3f7a6c6154d0e94fd3fe3751e89b59315e4d7f`
- **Oracle proof:** At `9c7665e9`, Check 1 exits 1: `pin: card 206's frozen-others exits 1` with `card 194's frozen test changed`, and `owners: card 206's smoke is not amended`. Check 2 exits 1 at the same case (`base-full.log`). `records` is a control and passes on the base. All three cases pass on a disposable stand-in, where card 206's full smoke exits 0 on the host (`full-host.log`) and in the Codex sandbox (`sb-stand.log`). Thirteen altered stand-ins each turned their named case red (`mutants-404.log`): two for `pin`, seven for `owners`, four for `records`. The four logs are author scratch, not committed.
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
