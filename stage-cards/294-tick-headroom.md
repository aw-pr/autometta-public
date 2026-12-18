# Stage card 294: Forecast work ticks before an overnight batch

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/294-tick-headroom
- **Proposal:** P-20261213-5cc8
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 orchestrates the approved batch. Sol 6.2 handles the bounded change and Opus 5.5 independently checks the evidence and policy boundaries. Both dispatches use high effort and subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus, 13 December 2026, read1.review at combined revision `77e029b2`. Read-only review, no execution. See disposition below.
- **Path claims:** scripts/readiness-headroom.sh, skills/autometta-card-review/SKILL.md, skills/autometta-run-design/SKILL.md

## Surfacing concern

Wave 2 reached 100 work ticks at 23:36 UTC and had to wait for the next window. Token headroom alone hid that risk.

## Objective

Show the operator how many work ticks a proposed batch would leave or lack and when the UTC window resets.

## Inputs (read these in your own context)

- `scripts/budget.sh`, budget_increment_tick, budget_check_caps and budget_ensure_window.
- `scripts/tick.sh`, work versus idle polling and budget_increment_tick calls.
- `docs/runbook.md`, token-only pre-queue command and exit codes.
- `scripts/readiness-headroom.sh` and both admission guides named below.
- `scripts/scoped-headroom-contract-smoke.sh`, exact four-argument JSON compatibility.

## Deliverables

1. `scripts/readiness-headroom.sh` accepts an optional fifth argument WORK_TICKS for estimated batch work ticks in this window, including intended repairs. Preserve the token report. Only with this argument add a `ticks` object with exactly cap, used, remaining, demand, projected_remaining, shortfall and reset_at.
2. `skills/autometta-card-review/SKILL.md` gives the literal command `scripts/readiness-headroom.sh REPO CARD BATCH RETRY WORK_TICKS` and asks for the forecast and UTC reset before queue review.
3. `skills/autometta-run-design/SKILL.md` gives that same command and reporting instruction. Both guides distinguish the work tick estimate from tokens and idle polls and explain that the forecast is advisory.

## Constraints

WORK_TICKS is the operator's estimate of work-charging ticks left to run in this UTC day. Count expected dispatch and in-flight supervision ticks, including planned repairs, once per work tick. Exclude idle polling. There is no fixed charge per stage. Both guides must give the basis and an example such as five planned work ticks plus two for repairs giving 7.

Keep the four-argument command, JSON keys, values and exit codes unchanged even when tick data is missing or stale. With five arguments retain those token figures, including recorded spend on a stale day. Only the tick forecast projects the new day. Explain that distinction in both guides.

| Five-argument input | Exit and stdout |
|---|---|
| Invalid estimate, including negative or non-decimal WORK_TICKS | 2, empty stdout. Accept ASCII digits including 0 and leading zeroes. Read 007 as decimal 7. |
| Unknown token spend | 1, legacy unknown-spend JSON with `ticks: null`. |
| Missing or invalid tick data | 1, unchanged token report with `ticks: null`. Require a positive integer clock_tick_cap, nonnegative integer clock_ticks_used and a valid window_started_at UTC date (YYYY-MM-DD) no later than today. Strings and booleans are invalid counters. |
| Today's window | 0, even for a shortfall. Use recorded cap and usage. |
| Valid earlier window | 0, model the next tick's daily reset in memory. Use the recorded cap and zero used, even if yesterday reached the cap. |

For valid forecasts give the next midnight after today's UTC date as reset_at (YYYY-MM-DDT00:00:00Z). Remaining is cap less used floored at zero. Subtract demand from remaining and report the positive balance or deficit as nonnegative projected_remaining and shortfall respectively. If already over cap, retain actual usage and count only unmet new demand as shortfall. Never write state, roll the stored window, change enforcement, alter a cap or grant dispatch authority.

## Checks

- red: bash scripts/tick-headroom-contract-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/scoped-headroom-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. With 96 of 100 work ticks used and 700 idle ticks, demand 7 leaves 0 projected and 3 short. Demand 2 leaves 2. Yesterday's 100/100 projects 0 used and 93 left for demand 7. Today's 102/100 leaves 0 and 7 short. Require the exact JSON, exits, unchanged budget and guide commands tested by the frozen smoke.
2. The independent verifier runs `git diff <dispatch-base-sha>` and compares both guides with the named budget and tick functions. Cite the work estimate example, stale-day distinction, reset timing and advisory wording in each. Trace the helper's read-only cap resolution and reject even transient state writes, a reset call, mutation of drains or any enforcement change. Check 4 protects existing preparation trial wording only.
3. The independent verifier uses the smoke's disposable budget and environment. Run `scripts/readiness-headroom.sh "$repo" 1000 1100 50` alone and with a fifth argument of 0. Record both JSON results and exits. Both must exit 0 with token shortfalls 10, 110 and 160 and identical token fields. Only the latter adds ticks (demand 0, projected_remaining 4, shortfall 0). Repeat both with CARD set to `bad` and require exit 2 and empty stdout. With valid token inputs and WORK_TICKS 7, separately try a zero cap, boolean usage, malformed date and tomorrow's date. Require exit 1 and null ticks with unchanged token figures in each case. Record commands, fixtures and actual outputs. Missing evidence or a mismatch fails acceptance.

## Cold read disposition

The review identified a stale-day false pass and unspecified inputs. The table, tick source and fixtures now settle these. The smoke isolates HOME, controller and environment, and repeats a fixture once only if UTC midnight crosses the invocation. The runbook describes the still-supported token-only interface, so it stays outside claims. Criterion 3 verifies that documented behaviour alongside the extension. The reviewer could not execute checks. The author reran the targeted baseline below. The operator owns shared baseline comparison, parity and final replay on the admission revision.

## Contract test

- **Test file:** `scripts/tick-headroom-contract-smoke.sh`
- **Assertions digest:** `sha256:86afc8ffbf817b69d2da0ffdd62f2a74fb2e8638a53ad45e7d1ef4b7fe2d1c5c`
- **Oracle proof:** On `8213f0bb` the revised smoke exited 1 at “advisory shortfall: exit 2, expected 0”. The helper takes only four arguments. A synthetic stale-day report passed in isolation. Substituting yesterday's usage, a wrong reset or a false shortfall separately failed.
- **Residual risk:** A final byte comparison cannot detect a transient write. Criterion 2 requires independent inspection. Criterion 3 covers additional input boundaries and token parity.
- **Preparation receipt:** Harness class. Claims traced through both guides, tick accounting, budget functions and the runbook. On `8213f0bb` all three green Checks exited 0 locally, including seven trial cases and the exact legacy JSON comparison. Both legacy controls in the revised smoke also passed in isolation. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair from the Wave 2 plan. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and result. Colours describe the base. All must exit zero on the candidate. The independent verifier records the digest and reviews `git status --short` and `git diff <dispatch-base-sha>` against the exact Path claims. Missing evidence, a skipped check, an altered oracle or an out-of-scope edit fails acceptance. The named cases are exhaustive. Put unrelated findings in `additional_findings` with a reproduction.

## Family-specific notes

Use Bash, Python 3 and local fixtures only. Neither seat needs network access, live controller state or a provider call for these checks.
