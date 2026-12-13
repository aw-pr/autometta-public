# Stage card 290: Separate quota refusals from numbered source and content errors

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/290-provider-error-classification
- **Proposal:** P-20261213-ebd6
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Both seats use subscription. Sol handles the bounded shell change and Opus independently checks the failure path and evidence.
- **Open decisions:** none
- **Cold read:** Claude Opus, read-only on 13 December at `77e029b2` (read1.review, 290). No commands ran in that seat. Disposition below.
- **Path claims:** scripts/usage-limit.sh, scripts/tick.sh

## Surfacing concern

Two missing verifier verdicts caused hour-long pauses. The log printed Python RATE_LIMIT lines before a provider content refusal.

## Objective

Use the provider record for quota decisions and surface a terminal verifier content refusal on the first missing verdict.

## Inputs (read these in your own context)

- `scripts/usage-limit.sh` and `scripts/tick.sh`, shared detector, refusal handler and dead verifier path.
- `scripts/escalations.sh`, stalled stage scan.
- `scripts/budget.sh` and `scripts/cost-log.sh`, pause fields and interrupted-role accounting.

## Deliverables

1. `scripts/usage-limit.sh` must distinguish the records below, retain completion suppression and correct the stale comment that the scanner sources this file.
2. `scripts/tick.sh` must settle the terminal verifier refusal through the stalled path and exclude its marker in auto_retry_dead_workers before repair or requeue.

## Constraints

The worker, verifier and pause handler share usage_limit_hit. The dashboard scanner owns its banner rule. Leave it, reset selection, rewind limits, the existing unnumbered session-limit prose regression and all provider safeguards unchanged. No provider retry, prompt rewrite or route change for a terminal refusal. This applies to a dead verifier missing its verdict on the ordinary serial path. Leave completed reports, worker settlement, fix-loop and pipeline policy alone.

| Record in the offline log | Required interpretation |
|---|---|
| Leading spaces, decimal line number, literal tab, then Python source such as `RATE_LIMIT = re.compile(...)` or `cause = "rate_limit"` | Ignore these numbered records. Colon, filename and arrow prefixes are outside this contract. |
| `You've hit your session limit`, `ERROR: You've hit your usage limit. Try again at 3:49 PM.`, `ERROR: HTTP 429 Too Many Requests` | Genuine quota records. Return the actual matching line, even after numbered source. |
| `ERROR: This content was flagged for possible cybersecurity risk.` | Match this case-sensitive prefix at column one of the last substantive record, with optional provider detail after a space. Accept a repeated refusal and ignore a trailing Codex `tokens used` line plus its comma-formatted count. The record determines the outcome for either verifier family. |
| Earlier prompt echo, numbered quote or `ERROR: invalid request` | No terminal content classification from a quote followed by other output. An invalid request is not quota. |

Use the existing interrupted-verifier accounting and attempt-cap preservation path on the first terminal exit. Record one aborted charge and stage snapshot before losing the PID, preserve failed work, record one failure and charge one work tick. Keep the actual attempt count. Set `stall_marker` to `verifier_content_refusal` and emit the timestamped tick message `stage <id> stalled: verifier_content_refusal`. Leave the stage for operator escalation even with recovery attempts remaining.

## Checks

- red: bash scripts/provider-error-classification-contract-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh

## Acceptance criteria

1. Both seats use Check 1. Numbered Python RATE_LIMIT and rate_limit lines alone or followed by an invalid request, and a content error alone, give exit 1 and no hit. A real Claude session banner, Codex usage banner or HTTP 429 error returns the actual line unless completed. A 429 after source returns that 429.
2. Both seats use Check 1. For the Codex trailer and Claude-labelled bare refusal fixtures, verify the marker, exact diagnostic, stalled escalation, null PID and current stage, attempt one, no pause or halt, and no dispatch. Each fixture must retain the run file and WIP pin, one 72,816-token aborted verifier row, matching stage and budget totals, one failure and one work tick.
3. Both seats use Check 1. With recovery at 1 of 10 the real next-tick auto_retry_dead_workers must leave the terminal stall untouched. The prompt echo and numbered quote followed by an invalid request must instead follow ordinary attempt-cap settlement at three and reach the retry eligibility probe.
4. Both seats run Checks 2 and 3 for reset selection and bounded preservation of interrupted work.
5. The independent verifier runs `git diff <dispatch-base-sha> -- scripts/usage-limit.sh scripts/tick.sh` and traces the completed-verdict guard, terminal-record selection, interrupted accounting, preservation and retry exclusion. Cite the relevant functions and lines. Fail if a historical echo alone triggers the branch, an unrelated stall is excluded, any safeguard changes, the scanner comment stays inaccurate or the branch bypasses ordinary accounting or preservation. Confirm the frozen retry probe stops at repair eligibility and no earlier requeue or dispatch can run. Record each result separately.

## Contract test

- **Test file:** `scripts/provider-error-classification-contract-smoke.sh`
- **Assertions digest:** `sha256:0b0a2b04030f25c5b8e20d95cd05b0dafb08cc26c5c2b06f7d6ffc86da65d905`
- **Oracle proof:** Host Bash on `847d4dcd` exited 1. The ordinary attempt-cap, accounting, preservation and positive retry controls passed. The real tick then paused on numbered line 48 before the content refusal. A separate seeded terminal marker reached the real retry gate on this base. The earlier mixed probe returned line 48 instead of the 429.
- **Cold-read disposition:** Replaced `sha256:aa26230981bb1db051290d22911703e9793a14717c3097cdedf539208f604d31` after read1. Findings 1 and 6 now exercise retry eligibility and accounting. Findings 2 to 5 and 11 are resolved in the record table, scope and verifier review. Findings 7 to 10 now use an embedded fresh unpaused fixture, all three pause fields, anchored diagnostic and tick exit with trace tail. Finding 12 remains independent execution evidence under the Checks.
- **Residual risk:** The retry probe intercepts repair eligibility before destructive work. Criterion 5 covers ordering and the untouched paths. A later genuine 429 must still be visible after numbered output.
- **Preparation receipt:** Harness class. The original host rehearsal on `48620fce` passed both green Checks, one PASS each. The operator owns shared regression parity and final replay on the exact committed admission revision. Record that revision and compare it with the tick's dispatch_base_tip. Refresh replay if the base moves. Neither the planning proof nor the read-only review establishes admission parity.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and outcome. Colours describe the base. All must exit zero on the candidate. The independent verifier checks the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff against Path claims. Missing evidence, a skip, altered oracle or out-of-scope edit fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use Bash, Git, Python 3, jq and yq with disposable offline fixtures. No network, GUI, live controller or provider calls.
