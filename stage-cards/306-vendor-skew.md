# Stage card 306: Report unsupported verifier fields during vendor checks

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/306-vendor-skew
- **Proposal:** P-20261211-0e2b
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus connects the checker to the single verifier guard. Sol independently checks renderer selection and diagnostics. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only reviewA, no execution. Added one-argument legacy safety, isolated snapshots, error precedence, remediation, counts and the stage 276 gate. Clarified single versus panel scope and landing order.
- **Path claims:** scripts/autometta-vendor-check.sh, scripts/spawn-verifier.sh

## Surfacing concern

Stage 276 refuses unknown fields at single verifier launch. Replacing a supported slot with an unsupported one can still look like a legitimate downstream fill. An unstamped batch clone exits before comparison. Use an explicit offline check for both layouts, keeping the unstamped setup error.

## Objective

Identify a local verifier prompt the selected tick renderer would refuse, even when file freshness alone would accept it.

## Inputs (read these in your own context)

- `scripts/autometta-vendor-check.sh` and `scripts/vendor-set.sh`, root selection, stamp and fill handling.
- `scripts/spawn-verifier.sh`, check_verifier_template and single prompt selection.
- `templates/verifier-prompt.md` and `scripts/verifier-template-skew-contract-smoke.sh`, field grammar and stage 276.

## Deliverables

1. `scripts/autometta-vendor-check.sh` checks the local verifier template against the selected upstream renderer and reports the unsupported field.
2. `scripts/spawn-verifier.sh` exposes its existing template guard through a validation-only argument path before any dispatch setup. Keep the guard shared with real single verification.

## Constraints

From the subscriber root call the selected upstream script exactly once with the sole argument `--check-template=templates/verifier-prompt.md`. No second argument, retry or dispatch fallback. Handle this flag before ordinary argument routing. An older renderer rejects one argument at its arity guard. Only the existing unsupported-field diagnostic with exit 1 proves skew. A missing renderer, usage refusal or other probe failure means validation unavailable. Success is exit 0.

Use the checker's existing source resolution. Operators set AUTOMETTA_ROOT to the tick checkout when it differs from the default. Read the local template as data. Never source the dispatcher or run a subscriber's renderer. Preserve the existing field grammar, including the contextual placeholder and whole-line facts exceptions. Keep missing-template and missing-source handling. No tick, dashboard, vendor set, refresh, template, panel or SDK changes. The checker assesses single verifier compatibility even in a panel-only repo. Tick and dashboard continue to report file freshness independently. No new dispatch gate. Integrate against the actual dispatch base in either landing order with 296 and 298, preserving any modes already present.

## Checks

- red: bash scripts/vendor-skew-contract-smoke.sh filled
- red: bash scripts/vendor-skew-contract-smoke.sh drift
- red: bash scripts/vendor-skew-contract-smoke.sh batch
- red: bash scripts/vendor-skew-contract-smoke.sh legacy
- green: bash scripts/vendor-skew-contract-smoke.sh stock
- green: bash scripts/vendor-skew-contract-smoke.sh valid
- green: bash scripts/vendor-skew-contract-smoke.sh prose
- green: bash scripts/vendor-skew-contract-smoke.sh missing
- green: bash scripts/vendor-skew-contract-smoke.sh source
- green: bash scripts/vendor-skew-contract-smoke.sh both

## Acceptance criteria

1. Both seats run Checks 1 to 4. Emit the guard's `unsupported verifier template field` once with path and literal field on that line. Include `single verifier` and `edit templates/verifier-prompt.md` in guidance because refresh preserves fills. A stamped unsupported replacement or addition exits 1 and reports the template once as DRIFT, giving five current, zero filled, one drifted and zero missing. With no stamp also report the missing stamp and exit 2. A legacy usage refusal exits 2 with `single verifier validation unavailable`. Never claim current on either failure. Leave the subscriber, upstream, home and controller trees unchanged.
2. Both seats run Checks 5 to 10 without field warnings. Stock and legitimate fill return 0 with current and FILLED respectively. Ordinary prose drift and missing local template return 1 with DRIFT and GONE respectively. Missing source returns 2 with the checkout error. If both stamp and source are absent report the missing stamp first and omit the checkout error. Require a separate green replay of `bash scripts/verifier-template-skew-contract-smoke.sh` on the candidate by the independent verifier. Record exit and output for the stock and refused single path. Missing or failed evidence blocks PASS.
3. The verifier runs `rg -n 'check_verifier_template|template_path|spawn-verifier|AUTOMETTA_ROOT|stamp' scripts/autometta-vendor-check.sh scripts/spawn-verifier.sh` and reviews the dispatch-base diff. Cite the source resolution, local input, shared guard and early return before credentials, state writes or launch. Trace absent source and absent template through existing errors and the real single path through the unchanged guard. Check that stages 296 and 298, if present, retain their distinct paths. Missing evidence, copied grammar or selection of a local renderer fails.

## Contract test

- **Test file:** `scripts/vendor-skew-contract-smoke.sh`
- **Assertions digest:** `sha256:8eed2fd2e518435c66e4a7aa090304103575431deb59f2ca67c40f31ac17e7ed`
- **Oracle proof:** Host shell on `7e2ac418` with the new smoke. Checks 1 to 3 each exited 1 at the missing paired path and field diagnostic. The underlying checker returned 0 for the apparent fill, 1 for drift and 2 for no stamp. Check 4 exited 1 because the legacy probe never ran. Checks 5 to 10 exited 0. Stage 276 uses a disposable Git commit and remains a separate central baseline and candidate regression.
- **Residual risk:** Fixture output cannot establish which guard ran. Criterion 3 requires the independent source trace. The operator must supply the actual tick root for a non-default installation.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately by the shared preparation meter.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, using stage 297 as a planning estimate. Initial attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the frozen digest and reviews `git diff <dispatch-base-sha>` against Path claims. Missing evidence, skipped Checks, changed oracle or edits outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable local fixtures only. No live controller, network, provider call or GUI required.
