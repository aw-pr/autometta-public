# Stage card 193: Record a panel member's lesson exposure at the moment its prompt is handed over

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/193-panel-lesson-receipts
- **Proposal:** P-20261125-24de
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Depends on:** 192-lesson-receipts-core
- **Pairing rationale:** Sonnet adds one hand-over hook per panel member. Sol checks refusal, crash and read-only cases on the real panel path, as it did for 189.
- **Open decisions:** 1. Freeze the oracle against the receipts module once 192 has landed, prove it red there, and run the Codex cold read.
- **Cold read:** DRAFT, not yet done.

## Surfacing concern

Stage 189 inferred panel delivery after the fact, from liveness, an artefact or exit 0. That counted a Codex member refused by `op-fetch` before exec and missed an SDK member that received the advice and then exited non-zero. On 26 November 2026 the operator approved this card as the second half of the 189 split. Delivery is recorded by a launcher step at hand-over, not inferred afterwards. Stage 192 deliberately leaves panels writing no receipts.

## Objective

Each panel member that was actually handed the advisory block has exactly its own exposure recorded, and no other member does.

## Inputs

- `scripts/spawn-verifier-panel.sh`
- `scripts/spawn-verifier.sh`
- `scripts/lesson-receipts.sh`
- `scripts/verify-sdk.py`
- `docs/learning-log.md`
- `state/uat/189-lesson-outcome-receipts/`

## Deliverables

1. A hand-over step that runs inside each panel member's admitted command, after `op-fetch` has admitted it and immediately before the provider process starts. For the Codex CLI member it writes that member's `shown` exposures and then execs `codex`. For an SDK member the SDK script writes them just before its first request. A member refused before that point records nothing. A member that crashes after it records its exposure, with a null verdict until an independent verdict is consumed.
2. `consume` joins the panel's consumed verdict and each member's own `USED-LESSON:` lines to that member's exposures only. A panellist's use is never attributed to another member.
3. A read-only panel, a dry run and a preview never run the hand-over step.

## Acceptance criteria

1. Both seats run the frozen smoke (to be written after 192 lands) and `bash scripts/lesson-receipts-smoke.sh`. With stub providers: a Codex member refused by an `op-fetch` stub records zero exposures; a Codex member and an SDK member that each receive the block and exit non-zero before voting each keep their exposures; a voting member's applied use is credited to it alone.
2. The independent verifier repeats 189's attempt-3 panel scenarios through the real `scripts/spawn-verifier-panel.sh` and tick consumption, using the archived drivers under `state/uat/189-lesson-outcome-receipts/` as reference. A read-only panel and `AUTOMETTA_DRY_RUN=1 scripts/spawn-verifier.sh` on a panel stage leave `state/lesson-receipts/` byte for byte unchanged.
3. Ordinary worker and verifier receipts from 192 are unchanged: its frozen smoke stays green.

## Constraints

Keep prior frozen contracts unchanged. Receipt writes stay observational and never change dispatch, verdict or budget handling. Do not reorder panel delegation (P-20261126-fccc). Paths in committed material are repo-relative.

## Contract test

- **Test file:** None
- **Assertions digest:** None
- **Oracle proof:** DRAFT. Written through autometta-oracle after 192 lands.

## Out of scope

Anything 192 owns; panel quorum or verdict rules; the dry-run delegation order.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier. Preparation checkpoint about 300k.

## Dispatch envelope

Worker writes `state/envelopes/193-panel-lesson-receipts.json`. Verifier writes `state/verifiers/193-panel-lesson-receipts.json`.
