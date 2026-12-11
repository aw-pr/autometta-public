# Stage card 286: Apply verifier evidence rules to the card in hand

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/286-verifier-browser-evidence
- **Proposal:** P-20261122-878a, P-20261120-69de, P-20261120-01d4, P-20261129-9f28
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol worker at medium effort for the scoped change and Opus CLI verifier for independent contract and evidence review. The serial subscription run keeps the pairing used for stages 262 to 279.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Required an explicit finite retry bound and checked the direction of the verdict. Kept unavailable required evidence fail-closed.
- **Path claims:** templates/verifier-prompt.md

## Surfacing concern

An unconditional browser method has both failed CLI-only work and contradicted explicitly headed required evidence. A verifier also repeated malformed concurrency fixture input for minutes.

## Objective

Make the CLI verifier rubric require the evidence declared by each card and bound its fixture retries.

## Inputs (read these in your own context)

- `templates/verifier-prompt.md`, required method.
- `scripts/spawn-verifier.sh`, real CLI dry-run renderer.
- `memory/proposals.jsonl`, P-20261122-878a, P-20261120-69de, P-20261120-01d4 and P-20261129-9f28.

## Deliverables

1. `templates/verifier-prompt.md`: Make browser evidence conditional, preserve frozen GUI and motion requirements, and bound concurrency fixture retries.

## Constraints

A browser method is required for declared Requires GUI or a visual criterion. Otherwise browser unavailability does not affect overall PASS. Headless is the default when a card does not require headed capture. A frozen headed requirement uses an isolated browser, profile and dev server. Preserve operator session and focus safeguards. Use timestamped chronological frames only when permitted by the card, with the recording interval and inspected sequence cited. Explicit required video playback needs actual playback and fails if unavailable. Require a failed check entry for missing required evidence. Validate one fixture before concurrency, retry only diagnosed transient lock contention, stop on malformed input, and specify a finite retry bound.

Use the card’s explicit criteria and GUI declaration. A verifier without the required browser or playback capability must record the missing evidence and fail the affected criterion. The same standard applies on SDK and CLI. A connected operator browser cannot stand in for an isolated headed session. Preserve transport selection. Use a positive finite number of seconds for the lock wait.

## Checks

- red: bash scripts/verifier-browser-evidence-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. The production dry runs for CLI-only, visual and headed video cards render the same stable rubric and all evidence rules.
2. The independent verifier reads all three rendered prompts as a seat would. Record the verdict when the browser is absent for CLI-only, when visual evidence is absent, when timestamps are supplied for a frame-permitted card, and when only frames are supplied for explicitly required video. Cite the actual instructions governing each. Record the finite retry bound and the terminal behaviour for malformed input. Fail on contradictory rules, relaxed frozen evidence or missing dispositions. No browser session is required to verify this prompt-only change.

## Contract test

- **Test file:** `scripts/verifier-browser-evidence-contract-smoke.sh`
- **Assertions digest:** `sha256:45debc06229c6295476f2fba66a2bcf71106d50a142f80e0b589ada5e20906c2`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. Three CLI dry runs rendered with the expected card paths and stable prefix. The applicability assertion failed on the original rubric. A disposable wording control passed the conditional browser, headed, frame, video and malformed-fixture assertions.
- **Residual risk:** Semantic review remains the independent verifier's job. The text oracle measures the rubric and its rendering. Media review stays with the named verifier.
- **Preparation receipt:** All 2 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is templates/verifier-prompt.md. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
