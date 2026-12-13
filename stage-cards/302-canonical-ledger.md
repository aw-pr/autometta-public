# Stage card 302: Refuse proposal writes from a second checkout

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/302-canonical-ledger
- **Proposal:** P-20261211-b8ce, P-20261211-4081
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
- **Cold read:** Claude Opus 5.5, read-only reviewB, 13 December 2026. Reviewer ran no checks. Clarified proposal scope, linked roots and packaged refusals. Added skill guidance, stage 268 controls and launcher, lint and unlifted evidence.
- **Path claims:** scripts/proposals.sh, docs/learning-log.md, skills/autometta-learning-log/SKILL.md

## Surfacing concern

Stage 268 rejects a packaged writer but accepts a batch clone as a Git checkout. Its decision can disappear from lesson lookup and conflict with the main ledger at merge. P-20261211-b8ce covers the write guard. Only the shared resolver part of P-20261211-4081 belongs here. This deliberately extends the scope beyond stage 268, which excluded changes to ledger selection. Approval must cover that extension. Stage 304 owns only the selector change.

## Objective

Resolve one proposals ledger for reads and writes. Refuse a direct write from a different checkout before either ledger changes.

## Inputs (read these in your own context)

- `scripts/proposals.sh`, verb routing, match, status and append paths.
- `scripts/resolve-root.sh`, root precedence and checkout test.
- `docs/learning-log.md` and `skills/autometta-learning-log/SKILL.md`, main checkout guidance.
- `bin/autometta`, effective root and proposals launcher.
- `scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh`, installed copy and checkout controls.

## Deliverables

1. `scripts/proposals.sh` must share ledger selection across verbs and guard all seven writers.
2. `docs/learning-log.md` must replace the convention-only account with the selection, refusal, fallback and override rules below.
3. `skills/autometta-learning-log/SKILL.md` must distinguish calling the canonical writer via the launcher from invoking a batch script directly in the Which ledger bullet.

## Constraints

Reuse `autometta_resolve_root` unchanged. A usable `AUTOMETTA_ROOT` wins over usable controller `autometta_root`, then fall back to the script tree. Use that effective root for the default ledger and preserve it as the match source for retirement. A non-empty `PROPOSALS_LEDGER_PATH` explicitly selects a ledger and retains the fixture exemption. Preserve the explicit file operand of `lint`.

Without that exemption keep stage 268's `autometta_root_is_checkout` refusal for a packaged script, including its existing diagnostic. Even with a configured checkout, exit 1 with one stderr line naming the packaged copy’s own `memory/proposals.jsonl` path, `autometta_root` and `PROPOSALS_LEDGER_PATH`. For a checkout compare physical roots, including symlink aliases. Refuse a mismatch before status lookup, locking or mutation. Never redirect a direct write. Leave reads unguarded. A linked worktree with a different physical root is also refused when another checkout wins resolution, even with a shared Git directory. With no usable override or controller root, a linked checkout resolves to itself and can write locally as in 268. Preserve schema validation and append locking. Leave selector parsing, launcher and shared root helpers alone.

## Checks

- red: bash scripts/canonical-ledger-contract-smoke.sh guard
- red: bash scripts/canonical-ledger-contract-smoke.sh env
- red: bash scripts/canonical-ledger-contract-smoke.sh reads
- red: bash scripts/canonical-ledger-contract-smoke.sh routes
- green: bash scripts/canonical-ledger-contract-smoke.sh override
- green: bash scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh root_override_refuses
- green: bash scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh skill_text

## Acceptance criteria

1. Under both controller selection and a conflicting environment override selecting the main tree, direct batch add, approve, reject, merge, card, land and dismiss each exit 1 with both roots on stderr and empty stdout. Both files remain byte-identical with no lock left. An empty ledger override confers no exemption.
2. Unconfigured checkout add and approval through a physical alias succeed. From the batch, match, show and list see the canonical lesson, history and approval. The batch launcher shows canonical history. Default lint counts three canonical proposals, explicit lint counts zero local proposals and unlifted reports only the uncited finding. Both named stage 268 controls must pass. An explicit temporary ledger supports add, match and show without changing either checkout ledger.
3. The independent verifier runs `nl -ba scripts/proposals.sh`, `nl -ba docs/learning-log.md` and `nl -ba skills/autometta-learning-log/SKILL.md`. Cite lines for the common resolver including lint and unlifted, explicit lint operand, match retirement source, installed refusal before checkout comparison, linked checkout fallback and guard before mutation. Check both guides explain how to run the canonical writer and the limits of fallback and explicit overrides. Reject contradictory guidance or missing witnesses.

## Contract test

- **Test file:** `scripts/canonical-ledger-contract-smoke.sh`
- **Assertions digest:** `sha256:79d3668c4387de1c35c7d46823c775f238f7ec0952a93ead90a83eee00e9fe40`
- **Oracle proof:** Offline host shell on `7e2ac418`. Guard and env exited 1 because batch add exited 0. Reads exited 1 because show missed canonical history after match succeeded. Routes exited 1 for both unlifted and lint after launcher, explicit lint and canonical controls passed. Override and both stage 268 controls exited 0.
- **Residual risk:** Output alone cannot prove one resolver or guard ordering. Criterion 3 requires a source trace.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, estimated from stage 297. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped checks or changes outside Path claims fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

The smoke copies the scripts and schema into two disposable Git roots. Use only the listed cases. Never exercise writes against the working ledger. No live controller, provider calls, network or GUI required.
