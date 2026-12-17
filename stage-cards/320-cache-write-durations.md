# Stage card 320: Capture five-minute and one-hour cache writes

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/320-cache-write-durations
- **Source:** Operator request, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 319-usage-pricing
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 extends the shell and embedded Python parser. Opus 5.5 independently checks attribution and budget compatibility. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 1 at 6e026a9a. Read only. Clarified ordering and the boundary between observed counts and validation.

## Surfacing concern

Claude reports aggregate writes even when their duration is unknown. Guessing a lifetime would misprice those writes. Adding the split to input a second time would inflate the budget.

## Objective

Give 321-dispatch-economics the observed cache write counts needed for pricing while preserving the dispatch token total.

## Inputs (read these in your own context)

- `scripts/budget.sh` for transcript selection, aggregation and charging.
- `scripts/heartbeat.sh`, `scripts/tick.sh` and `scripts/cost-log.sh` for current three and four field callers.
- `scripts/cache-write-durations-contract-smoke.sh` for the offline dispatch fixtures.

## Deliverables

1. Change only `scripts/budget.sh`. Extend and document the transcript parsers behind the two flags below. Keep the family selector and its arguments compatible.

## Constraints

For a recorded sample, return one space-separated line of decimal integers from `budget_parse_dispatch_tokens_from_transcript WORK_DIR SINCE_EPOCH FAMILY`. Only the literal value `1` enables each flag.

| AUTOMETTA_TOKEN_CACHE_WRITES | AUTOMETTA_TOKEN_CACHE_DURATIONS | Output in order |
|---|---|---|
| off | either | input cached output |
| on | off | input cached output writes |
| on | on | input cached output writes short long |

For Claude, input includes fresh input and all `cache_creation_input_tokens` once. Cached counts reads separately. Writes is the aggregate creation count. Sum short and long from `message.usage.cache_creation.ephemeral_5m_input_tokens` and `message.usage.cache_creation.ephemeral_1h_input_tokens` respectively over the same selected, deduplicated records. Missing detail contributes zero for that bucket. Leave any unmatched writes in the aggregate only. Codex retains input net of cached reads and emits zero for each unavailable write field.

Keep opt-ins local to parser calls. Preserve no-usage behaviour, selection, fallback and charging. Leave log parsing, pricing, dispatch wiring, schemas and caps alone.

319 is an ordering dependency. For non-negative integer duration counts exceeding aggregate writes, expose the counts without clamping. An absent aggregate contributes zero. The downstream pricer rejects inconsistent totals. Record the dispatch base from the stage worktree before edits in the worker handoff. The verifier checks it independently, including that parser flags do not escape their calls and the disposable directory is removed after normal exit.

## Checks

- red: bash scripts/cache-write-durations-contract-smoke.sh
- green: bash scripts/cache-write-durations-contract-smoke.sh legacy

## Acceptance criteria

1. Both seats run Check 1. The two distinct detailed Claude requests and one aggregate-only request give `48 36 9 34 7 18`. Exclude the old and duplicate records. Leave nine writes unattributed. The same working directory gives `23 17 8 0 0 0` for Codex.
2. Both seats run Check 2. Require the original triples for default and durations alone, and the original four integers for writes alone or durations disabled, for both families. The default Claude dispatch adds 93 to each budget counter, moving window and lifetime totals from 2 and 10 to 95 and 103.
3. The verifier runs `git diff <dispatch-base-sha> -- scripts/budget.sh` using the recorded SHA and `nl -ba scripts/budget.sh`. Cite the two literal switches, independent missing-bucket defaults, existing time and identity filters, empty-result path and unchanged log fallback and budget arithmetic. Reject scope drift or missing evidence.

## Contract test

- **Test file:** `scripts/cache-write-durations-contract-smoke.sh`
- **Assertions digest:** `sha256:24220e948473b01c11dd993bdc9cbb445097628f6122701a6676a20adb2aabcc`
- **Oracle proof:** On author lane base `5943d643628e9a96e68cefc9f37351668d8281fb`, Check 1 exited 1 at the direct Claude parser assertion with `48 36 9 34`. A separate probe omitting only that first assertion reached Codex and exited 1 with `23 17 8 0`. Check 2 exited 0, including the 93 token charge. The smoke invokes no pricing or cost-log code. The red must persist after 319.
- **Residual risk:** Mixed and legacy cases use separate invocation modes on the same fixtures. The verifier checks individual missing keys and empty usage by inspection. No live provider calls.
- **Preparation receipt:** Harness class. Consumers checked and legacy regression rehearsed on the author lane. Parent owns the pending shared baseline, admission replay, independent review and preparation usage receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run both Checks from the checkout root. Colours describe the base. Require exit 0 for both on the candidate. Record revision, commands, status and observations. The verifier checks the digest and full dispatch-base diff. Only `scripts/budget.sh` may change. Missing evidence, skipped criteria or altered frozen assertions fail acceptance. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

The smoke uses a disposable home and transcript roots inside the checkout. Both seats need Bash, Python 3 and jq. No GUI or network access is required.
