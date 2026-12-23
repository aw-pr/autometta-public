# Stage card 401: Record card 251's verdicts as contract version 7

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/401-contract-version-seven
- **Source:** Weekly review, 22 December 2026. The bump to version 7 was put to the operator as the recommendation. On 23 December 2026 the operator wrote "okay I'll take your recomednations please", which the yolo log `20261222T1300Z-autometta-batch`, entry 55, records as "bump the contract to version 7".
- **Proposal:** P-20261211-0522
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 363-preserved-work-and-candidate-leaks
- **Scope:** docs/dispatch-contract.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for three edits with fixed text. Opus 5.6 independently checks the text against what card 251 built.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at e3f9f5bb; findings folded in at the commit titled "card(401): fold in the cold read": row 7 limits the PASS rule to a single verifier report, as `docs/verification.md` does, the frozen test was re-frozen to that sentence before queueing, and Scope names the one file the worker edits.

## Surfacing concern

`docs/dispatch-contract.md` states version 6, from card 202. Card 251 landed on 8 December 2026 (`19fe8187`). It let a verifier record `NOT JUDGED` and `OPERATOR`, and let a card assign criteria to the operator with `Operator criteria`. The review of 11 December left the number alone as the operator's decision, and the operator has now chosen version 7.

The document's rule is: "Anything that alters what the roles owe each other, what a stage card must carry, or the set of states a stage can be in, bumps it." Card 251 adds no line that a card must carry and no stage state. It does alter what the roles owe each other: the verifier owes a new verdict, the tick owes a `NOT JUDGED` stage to the referee where the fix loop is allowed, and the operator owes a check on the criteria assigned to them. Version 2 is the precedent for bumping on an additive change.

Nothing reads the number. No script, schema or template names it, and the document is not one of the files subscribers hold a copy of. The effect is on readers only.

## Objective

The contract's stated version and its history account for card 251.

## Inputs (read these in your own context)

- `scripts/contract-version-seven-contract-smoke.sh` (frozen). Read it first.
- `docs/dispatch-contract.md`: "Contract version".
- `docs/verification.md`: "Verdict values", to read only.
- `stage-cards/251-verifier-not-judged.md`: "Objective" and "Grammar", to read only.

## Deliverables

1. `docs/dispatch-contract.md`, section "Contract version" only, in three places:
   - the stated version becomes `**Contract version: 7** (2026-12-08).`, the date card 251 landed;
   - the table gains this row after row 6, word for word:

```text
| 7 | 2026-12-08 | A criterion's verdict may also be `NOT JUDGED`, which blocks an overall PASS in a single verifier report, or `OPERATOR`, for a criterion the card assigns to the operator with the new `Operator criteria` line. Recorded here by card 401. See [Verdict values](verification.md#verdict-values). |
```

   - after the paragraph on version 3, this paragraph, word for word:

```text
Version 7 is additive. A card without an `Operator criteria` line, and a report with only `PASS` and `FAIL` verdicts, mean what they did under version 6. There is no migration step.
```

## Constraints

- The rule, rows 1 to 6 and the paragraphs on versions 2 and 3 stay as written.
- Card 363 edits other sections of the same document. Leave its text alone.
- The worker creates no file and edits only `docs/dispatch-contract.md`. The frozen smoke is already committed with this card.
- No change to a schema, script, template or any other document.

## Checks

- red: bash scripts/contract-version-seven-contract-smoke.sh
- green: bash scripts/contract-version-seven-contract-smoke.sh history
- green: bash scripts/verifier-not-judged-contract-smoke.sh schema-and-text

## Acceptance criteria

The worker and the verifier run all three Checks from the checkout root. Named cases belong to Check 1.

1. **Version 7 is stated and explained (P-20261211-0522).** `version`: the stated version and date are the last row's, the rows run from 1 without a gap, and row 7 is the text above. A later version 8 keeps the case green.
2. **It is additive, and the document says so.** `additive` finds the paragraph and the four verdicts in `schemas/verifier.json`.
3. **History stays.** Check 2, and Check 3 stays green.
4. **By reading.** The verifier compares row 7 and the paragraph with card 251's Objective and `docs/verification.md`, and runs `git diff <dispatch-base-sha> -- docs/dispatch-contract.md` with the recorded dispatch base: the document changed only in the three places. `git diff --name-only <dispatch-base-sha> HEAD` together with `git status --short`, new files included, lists only Scope paths and the card outside `state/`.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/contract-version-seven-contract-smoke.sh`
- **Assertions digest:** `sha256:361f74461b0c2675b31d4b892d27e400e6753f71568134ad8fdb9f759db141ed`
- **Oracle proof:** Red was proved at `e3f9f5bb` with the corrected smoke. The document there is the one at `5994a536`, without card 363's change. The smoke was re-frozen once before queueing, from `sha256:8892110f...`, to add "in a single verifier report" to row 7. Check 1 exits 1. First failure, `version: the document still states version 6`. `additive` fails on the missing paragraph. `history` is a control and passes on the base. All three cases pass on a disposable stand-in, on the host and in the Codex sandbox (`ct401-si.log`). Fourteen altered copies, one of them without that qualifier, turned their named case red (`mutants-401.log`). The logs are author scratch, not committed.
- **Residual risk:** The section covers card 251 alone. Later cards also added optional card lines and records, such as `Requires host access` (card 354) and an operator's acceptance of a FAIL (card 366). Whether each of those should have moved the number is a separate question.
- **Preparation receipt:** Harness card. Seats checked, readers of the version searched for in scripts, schemas, templates, skills and docs, base red and stand-in green recorded. Six smokes that read the document keep their exit status on the stand-in (`reh401.log`). Usage recorded by the parent.

## Out of scope

Versions for any other card, a reader or check of the version in scripts, and the wording of the rule.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 20 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for three edits in one section. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

None.
