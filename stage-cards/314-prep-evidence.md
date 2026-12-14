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
- **Cold read:** Pending combined Claude review by the parent before admission.
- **Path claims:** scripts/prep-evidence.py

## Surfacing concern

Card authors repeat baseline and regression work. A result from a different checkout revision, command, dependency set or seat can conceal a failure.

## Objective

Let independent authors exchange observations for the same clean checkout through an explicit private directory. Keep all existing proof obligations.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, per-card replay and receipt ownership.
- `skills/autometta-card-review/SKILL.md`, rehearsal and admission.
- `scripts/prep-evidence-contract-smoke.sh`, wire examples.

## Deliverables

1. `scripts/prep-evidence.py` with usage and provenance rules in its help.

## Constraints

From the Git root run `python3 scripts/prep-evidence.py record STORE` or `lookup STORE` with one JSON object on stdin. Use a dedicated existing directory outside the checkout. Record takes base (full HEAD captured before rehearsal), request and result objects. Reject a supplied base different from current HEAD. Lookup takes the request alone. Never execute command text.

A request contains kind (baseline or regression), exact nonblank command and seat strings and two lowercase SHA-256 hex strings, environment and inputs. Document caller responsibility for freshly fingerprinting tools, platform, sandbox profile and relevant configuration, plus all test, fixture, dependency and ignored input bytes. Omit secrets. If identity or completeness is uncertain, rerun instead. Result contains integer exit (0 to 255) and output_sha256 for the original captured output. Reject missing, extra or malformed fields.

Derive canonical repo root and full HEAD locally. Require a clean index and worktree including untracked files. Record only against the same snapshot used by the author. Bind stored evidence to the full provenance and a format version. Publish atomically per key. Detect damaged records including altered results. Treat the store as trusted local author input, with no authenticity claim.

Exit 0 on successful record or exact hit. On hit print only JSON with base (full HEAD), request, result and advisory true. Exit 1 on miss including dirty lookup, stale or corrupt data. Exit 2 on invalid input, unsafe record or operational error. No evidence on stdout on failure. Never write admission, verdict or gate state.

## Checks

- red: bash scripts/prep-evidence-contract-smoke.sh
- green: bash scripts/prep-evidence-contract-smoke.sh regression

## Acceptance criteria

1. A separate lookup process recovers the successful baseline and failing regression unchanged. Each single-field mismatch misses. Empty inputs are invalid.
2. Dirty content, a new commit with the same tree and damaged storage miss. Restoring the exact clean base recovers the intact entry. Leave the fixture clean and the preparation receipt regression green.
3. The verifier runs `nl -ba scripts/prep-evidence.py` and cites lines for repo separation, staged and untracked changes, schema and integrity checks, atomic replacement and opaque command handling. Trace a nonzero result through lookup. Fail if it becomes success evidence, if an incomplete key can hit or if reuse can replace base red, cold read, card-test, candidate Checks or independent verification.

## Contract test

- **Test file:** `scripts/prep-evidence-contract-smoke.sh`
- **Assertions digest:** `sha256:98ef8698b7fe0e3896d6d87fa5bfdba668758a62a818abdb1adcddcbb84737c6`
- **Oracle proof:** On `71d7ea3b` the first Check exited 1 at “missing preparation evidence helper” after fixture commit. Separate fixture controls confirmed dirty status, restore, a distinct same-tree commit and clean detached return. The isolated regression exited 0.
- **Residual risk:** The fixture cannot establish honest caller fingerprints or concurrent publication safety. Criterion 3 covers the implementation boundaries.
- **Preparation receipt:** Harness class. Searched history and consumers, traced the single new path and rehearsed both Checks with disposable HOME. Independent root. Combined cold read, preparation usage and final integrated replay belong to the parent admission receipt.

## Budget

- **Preparation allowance:** Account separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run both Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the digest and reviews the full dispatch-base diff. Only `scripts/prep-evidence.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The regression wrapper runs `scripts/preparation-receipt-contract-smoke.sh` under isolated HOME, controller homes and scratch. Use the listed wrappers. No live controller, real agent, provider call, network or permission grant.
