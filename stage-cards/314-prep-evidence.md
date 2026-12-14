# Stage card 314: Share preparation evidence only on an exact match

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/314-prep-evidence
- **Source:** Operator request, 14 December 2026
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the standalone tool. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 14 December 2026, read-only, no execution (`read1.review`, 314). Author disposition after review. Common-directory identity, tamper and dirty-tree controls added. Publication races assigned to criterion 3.
- **Path claims:** scripts/prep-evidence.py

## Surfacing concern

Card authors repeat baseline and regression work. A result from a different checkout revision, command, dependency set or seat can conceal a failure.

## Objective

Let independent authors exchange observations for clean linked worktrees at the same commit through an explicit private directory. Keep all existing proof obligations.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, per-card replay and receipt ownership.
- `skills/autometta-card-review/SKILL.md`, rehearsal and admission.
- `scripts/prep-evidence-contract-smoke.sh`, wire examples.

## Deliverables

1. `scripts/prep-evidence.py` with usage and provenance rules in its help.

## Constraints

From the Git root run `python3 scripts/prep-evidence.py record STORE` or `lookup STORE` with one JSON object on stdin. Use a dedicated existing directory outside the checkout. Record takes base (full HEAD captured before rehearsal), request and result objects. Reject a supplied base different from current HEAD. Lookup takes the request alone. Never execute command text.

A request contains kind (baseline or regression), exact nonblank command and seat strings and two lowercase SHA-256 hex strings, environment and inputs. Document caller responsibility for freshly fingerprinting tools, platform, sandbox profile and relevant configuration, plus all test, fixture, dependency and ignored input bytes. Omit secrets. If identity or completeness is uncertain, rerun instead. Result contains integer exit (0 to 255) and output_sha256 for the original captured output. Reject missing, extra or malformed fields.

Key by resolved absolute Git common directory (`git rev-parse --git-common-dir`, resolving relative output from the invoking root), full local HEAD, format version and complete request. Exclude the lane path and branch name. Staleness means a provenance mismatch, with no time limit. Require a clean invoking index and worktree including untracked files. Use before drafting or from another clean lane. Only share path-independent observations or fingerprint path differences. Never ignore draft changes to force a hit.

Publish one JSON file per key with a .json suffix, top-level request and result objects and an integrity digest covering both and the full provenance. Verify before use. Publish atomically without overwriting a concurrent writer. Identical records succeed idempotently. Refuse conflicts or damaged existing entries with exit 2. Reject JSON booleans as exits. Treat the store as trusted local author input, with no authenticity claim.

Exit 0 on successful record or exact hit. On hit print only JSON with base (full HEAD), request, result and advisory true. Exit 1 on miss including dirty lookup, stale or corrupt data. Exit 2 on invalid input, unsafe record or operational error including permission denial. Missing or internal STORE directories are invalid. A missing entry in a valid store is a miss. No evidence on stdout on failure. Never write admission, verdict or gate state.

## Checks

- red: bash scripts/prep-evidence-contract-smoke.sh
- green: bash scripts/prep-evidence-contract-smoke.sh controls
- green: bash scripts/prep-evidence-contract-smoke.sh regression

## Acceptance criteria

1. Exchange baseline and failing regression results in both directions across clean linked lanes. The same commit in an independent clone misses. Each changed request field misses. Refuse conflicting replacement, invalid stores, malformed fields and invalid exit values.
2. Unstaged, staged and untracked changes block lookup and record locally. A clean sibling remains eligible. A new same-tree commit misses. Restore the original base and recover the entry, then change exit 1 to 0 inside valid JSON and require a miss. Malformed JSON also misses. Leave fixtures clean and the receipt regression green.
3. The verifier runs `nl -ba scripts/prep-evidence.py` and cites lines for canonical common-directory resolution, input and integrity validation, unreadable stores, symlink containment and concurrent first-writer safety. Trace a nonzero result through lookup. Reject command execution, acceptance or queue writes, automatic consumers, missing advisory labelling or help suggesting that reuse replaces base red, cold read, card-test, candidate Checks or independent verification.

## Contract test

- **Test file:** `scripts/prep-evidence-contract-smoke.sh`
- **Assertions digest:** `sha256:e85be4bc3597242cc7d9dc22cec010ecf3d9d1548cb669348dde905f152d80f9`
- **Oracle proof:** On `f16991fb` the revised first Check exited 1 at “missing preparation evidence helper” after proving shared and separate Git identities. The controls Check passed. Separate fixture controls confirmed dirty status, restore, a distinct same-tree commit and clean detached return. The isolated regression exited 0.
- **Residual risk:** The fixture cannot establish honest caller fingerprints or concurrent publication safety. Criterion 3 covers the implementation boundaries.
- **Preparation receipt:** Harness class. Searched history and consumers, traced the single new path and rehearsed all three Checks with disposable HOME. Independent root. Parent owns preparation usage and final integrated replay. The existing regression checks adjacent behaviour only. Candidate proof requires the contract Check and verifier evidence.

## Budget

- **Preparation allowance:** Account separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all three Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the digest and reviews the full dispatch-base diff. Only `scripts/prep-evidence.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The regression wrapper runs `scripts/preparation-receipt-contract-smoke.sh` under isolated HOME, controller homes and scratch. Use the listed wrappers. No live controller, real agent, provider call, network or permission grant.
