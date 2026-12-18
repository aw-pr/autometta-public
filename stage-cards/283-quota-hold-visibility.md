# Stage card 283: Make quota decisions visible on every step past

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/283-quota-hold-visibility
- **Proposal:** P-20261210-8468, P-20261210-489c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol worker at high effort for the scoped change and Opus CLI verifier for independent contract and evidence review. The serial subscription run keeps the pairing used for stages 262 to 279.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Checked failed-start wording and the parser separately. Kept one bounded set of fallback traces for the verifier.
- **Depends on:** 280-pause-accounting, 281-pause-lifecycle, 282-repo-halt-reset

## Surfacing concern

A failed substitute spawn hides the step past. A stepped-past unknown reading vanishes from dashboard data and a fallback scan can repeat skip diagnostics. Separately, an explanatory parenthesis discards an otherwise valid reset time.

## Objective

Keep quota deferrals and reset times observable when the scheduler moves past a held card.

## Inputs (read these in your own context)

- `scripts/tick.sh`, pending selector, probe and data holds.
- `scripts/quota-window.sh`, sanitised dashboard writer.
- `scripts/usage-limit.sh`, usage_limit_reset_epoch.
- `memory/proposals.jsonl`, P-20261210-8468 and P-20261210-489c.

## Deliverables

1. `scripts/tick.sh`: Log the step past even when the alternate fails to spawn, retain unknown-data holds, and avoid re-emitting gate and dependency diagnostics from the additional probe scan.
2. `scripts/usage-limit.sh`: Independently repair the Claude reset parser to use the host zone for explanatory parentheses. Keep the parser in its own function within this landing. Fall back only for explanatory text such as `(in 3 hours)`. Preserve existing handling of zone-like tokens, valid named zones, invalid clocks, grace and pause cap.

## Constraints

Keep stepping past reserve, pace, cutoff and unknown-data refusals. Preserve quota thresholds and order among eligible cards, dependency and budget gates, and the existing repo-wide fallback when no alternate can run. Keep parser changes distinct from selection changes.

The selector may pass any of the listed refusals only for another eligible card. Never relax the refused card’s own gates.

## Checks

- red: bash scripts/quota-hold-visibility-contract-smoke.sh
- green: bash scripts/quota-hold-next-card-contract-smoke.sh
- green: bash scripts/quota-pace-smoke.sh
- green: bash scripts/codex-card-quota-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. Real selection and a refused alternate spawn leave one quota hold line naming both stages. Describe selection without claiming successful dispatch on failure. An alternate success leaves the held Codex card pending and reports its unknown worker reading in the dashboard data. A fallback scan skips a blocked dependency and a legacy gate without emitting ordinary skip diagnostics. Parsing the same Claude clock with an explanatory parenthesis returns the host-zone epoch. The known zone, no parenthesis and malformed clock controls pass.
2. The independent verifier adds offline tick traces for pace and cutoff substitutions, for no eligible alternate, and for repeated turns with blocked work. Verify no start violates existing thresholds or gates, and only the ordinary selection path emits skip diagnostics. Record logs and quota/state JSON as evidence. A missing trace or a changed limit fails acceptance.

## Contract test

- **Test file:** `scripts/quota-hold-visibility-contract-smoke.sh`
- **Assertions digest:** `sha256:5a3dbcf7584002c8fe8467ac58f004263c26f14cc9ac5366f717ad020e1785cc`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The substitute spawn was refused and the quota hold line was absent. Separate runs with `unknown`, `skip_diagnostics` and `parser` each exited 1 for the missing dashboard hold, fallback-only diagnostics and empty parsed reset respectively. A disposable stand-in passed all four cases and the parser controls, including the named zone.
- **Residual risk:** Pace and cutoff substitutions and repeated-tick skip behaviour require the candidate traces in criterion 2. The parser control only rehearsed the named fixture and is not a general zone implementation.
- **Preparation receipt:** All 4 labelled green Checks passed on `5f6e226` with isolated fixtures. One or more 65-second regression runs timed out under concurrent load and passed on a longer retry. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/tick.sh, scripts/usage-limit.sh. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
