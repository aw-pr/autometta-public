# Stage card 308: Give the fixer a separate command for its final envelope

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/308-fixer-envelope
- **Proposal:** P-20261211-39b4
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus edits the instructions in a serial Claude worker batch. Sol checks the rendered prompt independently. Both seats use subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only on 13 December 2026. Made the single immediate retry and second refusal explicit. The diff review covers spacing and preservation. Subscriber copies remain outside scope.
- **Path claims:** templates/fixer-prompt.md

## Surfacing concern

A refused clean-up command can prevent a chained envelope write. The worker prompt addresses this risk. The fixer still receives only a final-action instruction.

## Objective

Give the fixer an explicit standalone write and a bounded retry instruction in the stable part of the rendered prompt.

## Inputs (read these in your own context)

- `templates/fixer-prompt.md` and the envelope guidance in `templates/worker-prompt.md`.
- `scripts/spawn-worker.sh`, function `render_prompt`.

## Deliverables

1. Add one paragraph to `templates/fixer-prompt.md` immediately before the paragraph beginning “As your final action”. Use this exact wording (one line).

> Skip refused clean-up and proceed to the envelope. Write the envelope with a command of its own. Never chain it after another command. If the write is refused, retry the write alone once immediately. If that fails, report the missing envelope and stop. Never ask for approval.

## Constraints

Leave every existing line intact, including all result fields, dispute evidence, placeholders and setup safeguards. Keep the new paragraph separate with one blank line on either side. No subscriber refresh, renderer change or schema change.

## Checks

- red: bash scripts/fixer-envelope-contract-smoke.sh
- green: bash scripts/fixer-envelope-contract-smoke.sh dispatch

## Acceptance criteria

1. The rendered fixer prompt carries the exact paragraph in Deliverable 1 immediately before its existing final-action paragraph, above the dispatch heading.
2. The fixture still renders its own envelope path and round under the dispatch heading. The independent verifier checks the dispatch-base diff for the single insertion in Deliverable 1 and records the added lines. Any other edit fails.

## Contract test

- **Test file:** `scripts/fixer-envelope-contract-smoke.sh`
- **Assertions digest:** `sha256:c9ba556c5e76c30873e87fa4cbf6d8efe620ac1a45c7f6d3e829bc4119cf9dfb`
- **Oracle proof:** At 7e2ac418 the guidance case exited 1 with “missing standalone envelope instruction before the final action”. The dispatch control exited 0.
- **Residual risk:** The fixture checks the instructions the fixer receives. It cannot prove that a model follows them.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Metered separately for the batch.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens for one pair, a planning allowance for a single paragraph with two focused cases. Existing caps and default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run both Checks and record command, exit and observation. Colours describe the base. Require both green and the independent diff review for PASS. Report unrelated findings in `additional_findings`.

## Family-specific notes

The fixture uses the local renderer without starting a provider or writing a real envelope.
