# Stage card 279: Declare the Claude usage regression in the smoke inventory

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/279-usage-smoke-declaration
- **Proposal:** P-20261211-f007
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** A mechanical declaration for Sol. Opus checks that the original parser regression survives unchanged.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Tightened the reason to the exact line, named both grammar sources and recorded the inventory risk. The parser smoke was added in `97cceef` as confirmed by Git.

## Surfacing concern

The Claude quota parser repair at `97cceef` included a passing standalone smoke. It lacks a declaration, so card 152's inventory check fails. This came to light while preparing the rename gate work.

## Objective

Return the smoke inventory to green without changing any parser check.

## Inputs (read these in your own context)

- `scripts/claude-usage-segments-smoke.sh`
- `scripts/contract-optout-smoke.sh` (case 8, inventory)
- `scripts/check-contract-test-gate.sh` (opt-out reason grammar)
- `scripts/usage-smoke-declaration-contract-smoke.sh` (frozen preimage)

## Deliverables

1. Insert a single comment immediately after the shebang in `scripts/claude-usage-segments-smoke.sh` declaring `AUTOMETTA-CONTRACT-NONE reason=standalone quota parser regression, no stage card freezes this file`. Use one space between the comment sign and marker.

## Constraints

Case 8 scans the whole repository. Check the dispatch base for any additional undeclared smoke before starting and raise a new baseline defect if one appears. Preserve every byte outside that one line, including the final newline. Do not edit the inventory, gate or parser.

## Checks

- red: bash scripts/usage-smoke-declaration-contract-smoke.sh
- red: bash scripts/contract-optout-smoke.sh
- green: bash scripts/claude-usage-segments-smoke.sh

## Acceptance criteria

1. Both seats run all three Checks and require exit 0. The inventory reports PASS and the quota smoke reports PASS for segments, plain and unknown-shape plus the final success line.
2. The verifier reads `git diff` against the dispatch base and confirms one line in the specified file, the stated reason and no other changes.

## Contract test

- **Test file:** `scripts/usage-smoke-declaration-contract-smoke.sh`
- **Assertions digest:** `sha256:5c2a148bd6c8873519ebc57039231cabb91a55833bcf082a05d11e9d2b6756a0`
- **Oracle proof:** On `765f92e0` the oracle exits 1 for the missing reason after the shebang. The inventory exits 1 naming only `claude-usage-segments-smoke.sh`. All three parser fixtures pass. The oracle hashes the original bytes after removing the declaration to detect a weakened fixture.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

Any change to quota policy, test coverage, contract registration rules or earlier cards.

## Budget

- **Preparation allowance:** Shared batch receipt, measured separately from implementation.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker and verifier attempt combined. Initial attempt plus at most nine diagnosed repairs within existing limits.

## Dispatch envelope

Both seats record each Check, revision, result and exit status. The verifier records the digest and the diff against the dispatch base. Further findings go in `additional_findings` with a reproduction and fail the stage only if they break a listed criterion.

## Family-specific notes

Use the offline fixtures in a disposable directory. No live dispatch, provider access or GUI is needed.

## Amendment, 31 December 2026

Card 496 records the operator’s approval, "Yes to all please and take your recomednations". This amends `scripts/usage-smoke-declaration-contract-smoke.sh`. The whole-file hash check was removed so changes to usage regression cases can proceed independently. The test still requires the exact declaration and reason on the second line. The assertions digest changed from `sha256:bcc57400be57f6c88a6ab6663d0757b20f3252790531e36e629d7478fc4c4ab5` to `sha256:5c2a148bd6c8873519ebc57039231cabb91a55833bcf082a05d11e9d2b6756a0`.
