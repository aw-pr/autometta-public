# Stage card 304: Match lessons from Path claims paragraphs under Constraints

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/304-claims-lessons
- **Proposal:** P-20261211-4081
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus 5.5 implements the shell and lesson lookup changes. Sol 6.1 independently checks the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only reviewB, 13 December 2026. Reviewer ran no checks. Defined and tested indentation, bullet and bold exclusions and terminal punctuation. Added ordered, capped and orchestrator controls. Kept the 302 dependency and qualified reads Check.
- **Depends on:** 302-canonical-ledger

## Path claims

Serial dependency cards omit claims metadata. The verifier enforces this allowlist against the dispatch SHA.

- `scripts/proposals.sh`

## Surfacing concern

Stage 268 itself lists paths in a Constraints paragraph. A lesson relevant only to such a claim disappears even though the same selector works in metadata. Stage 302 supplies the shared ledger resolver required by this proposal.

## Objective

Include paragraph claims in existing author, worker and verifier lesson matching on the ledger selected by 302.

## Inputs (read these in your own context)

- `scripts/proposals.sh`, card_selectors, path_parts and specificity.
- `stage-cards/268-lesson-lookup-and-ledger-guard.md`, paragraph form.
- `docs/learning-log.md`, lesson ranking and roles.

## Deliverables

1. `scripts/proposals.sh` must extend card_selectors to collect the following paragraph paths.

## Constraints

| Form | Lesson lookup rule |
| --- | --- |
| Section | Use the existing normalised Constraints heading until the next heading. |
| Field | Allow any depth of horizontal indentation, then require literal `Path claims:`. Read that line only. Ignore `- Path claims: x` and `**Path claims:** x`. Existing metadata syntax remains separate. |
| Values | Split on commas, trim whitespace, accept bare or backtick-quoted paths. Treat one final full stop on the line as punctuation for either form, including `lib/core.`. A full stop inside backticks belongs to the path. Reuse path_parts validation. |
| Missing or repeated | Missing adds nothing. Union repeated fields with existing selectors and deduplicate paths. |
| Examples | Honour existing backtick and tilde fences and HTML comment exclusion. Ignore prose prefixes and paragraphs in other sections. |

Keep metadata, dedicated sections, Inputs and Deliverables. Leave scheduling claims, ledger resolution, role selection, specificity, ranking and size limits unchanged.

## Checks

- red: bash scripts/claims-lessons-contract-smoke.sh paragraph
- red: bash scripts/claims-lessons-contract-smoke.sh punctuation
- green: bash scripts/claims-lessons-contract-smoke.sh existing
- green: bash scripts/claims-lessons-contract-smoke.sh ignored
- red/green after 302-canonical-ledger: bash scripts/canonical-ledger-contract-smoke.sh reads

## Acceptance criteria

1. For each of author, worker and verifier, the paragraph fixture returns exactly lessons 0002, 0001 and 0003 in that order. The shallower directory lesson 0005 falls outside the three-entry cap. These cover both quoted paths, terminal punctuation, a repeated field, a duplicate and a bare descendant of a directory selector. The eight-space indented bare path with a terminal full stop returns only 0003.
2. Existing metadata, section and decorated Inputs return the same ordered three. Orchestrator JSON selects only tag lesson 0006. Bullet and bold paragraph lookalikes, both fence forms, comments, invalid paths, a component near miss, prefixed prose and an unrelated section together return an empty array.
3. Require the dispatch base to contain the landed 302 change. Its reads Check must then pass. The independent verifier runs `nl -ba scripts/proposals.sh` and cites lines against the dispatch diff for selector collection, preserved Deliverables and capability parsing, unchanged orchestrator selection, ranking, size limits and ledger routing. Reject any change to those existing behaviours.

## Contract test

- **Test file:** `scripts/claims-lessons-contract-smoke.sh`
- **Assertions digest:** `sha256:cdf77dec341ce5c869a4cd470dca85c313c16e3ff8e35eb2bddbdd9b8fd25e3c`
- **Oracle proof:** Offline host shell on `7e2ac418`. Paragraph exited 1 with [] for author instead of three IDs. Punctuation exited 1 with [] instead of 0003. Existing and ignored exited 0 for all three roles. The prerequisite reads Check exited 1 at show before 302.
- **Residual risk:** Ordered examples cannot prove the byte limit or all routing paths. Criterion 3 requires a source trace.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, estimated from stage 297. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped checks or changes outside Path claims fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use only the isolated fixture ledgers. Repeat the replay on the base containing 302. No live controller, provider calls, network or GUI required.
