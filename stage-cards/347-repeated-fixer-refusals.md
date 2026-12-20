# Stage card 347: Stop for diagnosis after two consecutive refused fixer collections

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/347-repeated-fixer-refusals
- **Source:** Operator brief, 20 December 2026.
- **Proposal:** P-20261220-5f4c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 345-corrected-contract-base
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 changes the tick. Opus 5.5 independently checks collection evidence, retry boundaries and escalation.
- **Scope:** scripts/tick.sh, schemas/state.yaml.json, schemas/attempt-ledger.json, docs/tick-loop.md, skills/autometta-escalations/SKILL.md
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Checked compatibility with the single retry. Clarified state lifetime and listed the five implementation paths. Removed the unrelated dependency on held card 346.

## Surfacing concern

A refused candidate consumes a round without a new verifier verdict. The tick can repeat the same mistake until the bounds run out. The verdict-based `no-progress` rule cannot detect this sequence.

## Objective

Allow the usual bounded retry after one refusal. On the second consecutive refused collection in the same loop, stop for diagnosis through normal escalation before spending on another fixer.

## Inputs (read these in your own context)

- `scripts/tick.sh` from `fix_loop_open` through `fix_loop_drive`, especially `fix_loop_stop_reason` and `fix_loop_stop_between_verdicts`.
- `pc_fix_collect_locked` in `scripts/phat-controller.sh` and the frozen smoke below.

## Deliverables

1. In `scripts/tick.sh`, count distinct consecutive fixer rounds collected with `fix_loop.collection.outcome == "refused"` in one stage's open loop. Use the tick's collection result regardless of the fixer's claim, reason or presence of a candidate. A second fire seeing the same round counts once. Keep the first refusal across fires and dispatch holds. Any intervening non-refused collection breaks the sequence. A fresh loop starts clear even when stage round numbers and history continue. Accept older state without new fields. Any new counter belongs to the current `fix_loop` only. Keep the five-argument `fix_loop_open` call valid.
2. At collection, after existing collection stop checks, close the second consecutive refusal as `repeated-refusals` through the ordinary unsuccessful between-verdicts path. Keep existing precedence including allowance and rounds spent. No referee for this new reason. Leave the stage `verifier_failed`, count one failure, emit one `fix_loop_closed` and let the normal scan raise one escalation. No further automatic repair or verification for this episode. Preserve each available commit under `refs/autometta/fixes/<stage>/refused-<round>` and each round's candidate and safe reason in `fix_collected` where available. Keep existing rejected envelopes and logs.
3. Admit the new close reason in `schemas/state.yaml.json` and `schemas/attempt-ledger.json`. Type any new loop state without relaxing other validation.
4. Update the stop list and retry paragraph in `docs/tick-loop.md` and the closed-loop guidance in `skills/autometta-escalations/SKILL.md`. Name the reason, reset boundary and how to inspect both rounds before retrying.

## Constraints

Keep failure streaks and `no-progress` tied to verdicts. Preserve `fix-refused`, provider limits, all existing caps, forecasts, gate behaviour and referee rules. No new policy switch, repo-wide pause, manual repair change or edits to any smoke. Only the five files in Deliverables may change.

## Checks

- red: bash scripts/repeated-fixer-refusals-contract-smoke.sh
- green: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh b

## Acceptance criteria

Worker and independent host verifier run both Checks from the checkout root. The verifier also reviews the dispatch diff.

1. **Stop and diagnose.** The red Check turns green. Case `pair` observes both refused commits and reasons, the new state and ledger reason, schema validity, two fixer starts, only the opening verdict, one failure and one pending escalation through two further fires.
2. **Retry boundaries.** Same command. Case `reset` lands after refused, fixed, refused, fixed. Case `reopen` lands after one refusal in each loop with consecutive stage round numbers. Case `allowance` closes on exhausted allowance at the second refusal. The green Check still passes, including rejected envelope retention and successful second-round repair.
3. **Scope and semantics.** Verifier runs `git diff --name-only <dispatch-base-sha> HEAD` and `git diff <dispatch-base-sha> HEAD`. Check each Deliverable and Constraint, including same-round replay, missing candidate, round-ceiling precedence, unchanged verdict accounting and both guidance edits. Cite the offending hunk or reproducer for a failure. Record unrelated observations in `additional_findings`.

## Contract test

- **Test file:** `scripts/repeated-fixer-refusals-contract-smoke.sh`
- **Assertions digest:** `sha256:8311ea0348f1fae1e79bf3469f2eb08120ca5d83ddc1ff20c1c25083d1c3658f`
- **Oracle proof:** At `2d83f47e`, `bash scripts/repeated-fixer-refusals-contract-smoke.sh` passes `reset` (four collections and completion), `reopen` (two openings and completion) and `allowance` (two refusals and an allowance close), then exits 1 in `pair` with `two refused rounds retained but loop is open, reason none` after both per-round refs match the ledger and output and both reasons are populated. A disposable stand-in with a loop-local previous round and both schema enums passed `pair`, including two subsequent fires. The green Check passes at `b-collect`.
- **Residual risk:** The test loads the pinned stage 201 fixture from Git history at `2d83f47e`. It uses stub agents, replaces loop state through real admission helper `fix_loop_open` for the reset probe and lowers allowance after the retry starts. Replay, absent candidate, holds, other caps and documentation are diff checks.
- **Preparation receipt:** Harness card. Author lesson P-20261219-700d checked. No sibling checkout is needed. See the batch evidence for usage, reviews, baseline and seat checks.

## Out of scope

Unrelated tests and baseline failures in `docs/reviews/2026-12-20-batch-341-347-baseline.md` are excluded from this card's Checks. No changes to escalation file format or retry authority.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and result for each Check. Verify the frozen digest. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python with jsonschema and yaml. Disposable subscribers and stub agents need no live credentials.
