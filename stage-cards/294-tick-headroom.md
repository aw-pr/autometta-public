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
- **Cold read:** Pending independent Claude review by the operator before admission.
- **Path claims:** scripts/readiness-headroom.sh, skills/autometta-card-review/SKILL.md, skills/autometta-run-design/SKILL.md

## Surfacing concern

Wave 2 reached 100 work ticks at 23:36 UTC and had to wait for the next window. Token headroom alone hid that risk.

## Objective

Show the operator how many work ticks a proposed batch would leave or lack and when the UTC window resets.

## Inputs (read these in your own context)

- `scripts/budget.sh`, budget_increment_tick, budget_check_caps and budget_ensure_window.
- `scripts/readiness-headroom.sh` and both admission guides named below.
- `scripts/scoped-headroom-contract-smoke.sh`, exact four-argument JSON compatibility.

## Deliverables

1. `scripts/readiness-headroom.sh` accepts an optional fifth argument WORK_TICKS for estimated batch work ticks in this window, including intended repairs. Preserve the token report. Only with this argument add a `ticks` object with exactly cap, used, remaining, demand, projected_remaining, shortfall and reset_at.
2. `skills/autometta-card-review/SKILL.md` gives the literal command `scripts/readiness-headroom.sh REPO CARD BATCH RETRY WORK_TICKS` and asks for the forecast and UTC reset before queue review.
3. `skills/autometta-run-design/SKILL.md` gives that same command and reporting instruction. Both guides distinguish the work tick estimate from tokens and idle polls and explain that the forecast is advisory.

## Constraints

Use recorded clock_tick_cap and clock_ticks_used for today's UTC window. Remaining is unused capacity floored at zero. Subtract demand from remaining, reporting the positive balance or the deficit as nonnegative projected_remaining and shortfall respectively. Give the next UTC midnight as YYYY-MM-DDT00:00:00Z. Reject invalid estimates (anything except unsigned decimal integers) or missing usage when forecasting. Keep four-argument output unchanged. Never write state, roll the window, change enforcement, alter a cap or grant dispatch authority.

## Checks

- red: bash scripts/tick-headroom-contract-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/scoped-headroom-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. With 96 of 100 work ticks used and 700 idle ticks, demand 7 reports 4 left now, 0 projected and 3 short, exit 0. Demand 2 leaves 2 with no deficit. Both report next UTC midnight and preserve the budget. Negative demand and absent work usage fail. Legacy token and drain behaviour stays green.
2. The independent verifier runs `git diff <dispatch-base-sha>` and compares both instructions with the helper and the named budget functions. Cite the estimate basis, reset, advisory status and unchanged enforcement. Fail for contradictory guidance or any write or policy change.

## Contract test

- **Test file:** `scripts/tick-headroom-contract-smoke.sh`
- **Assertions digest:** `sha256:578016f82814801695ea97796ac02dceb8566c5f1a6ae2f1670ad650c74f08a7`
- **Oracle proof:** On `48620fce`, the red Check exited 1 at “advisory batch work tick estimate rejected” because the helper accepts only four arguments. Negative cross-checks distinguish shortfall from rejection and unknown usage from zero.
- **Residual risk:** The date fixture uses the host UTC clock. Check for midnight rollover if the window changes during the smoke.
- **Preparation receipt:** Harness class. Claims traced through both callers and budget functions. On `48620fce` all three green Checks exited 0 locally, including seven trial cases and the exact legacy JSON comparison. Only the listed regressions cover the selected cases. Other contracts are outside this focused rehearsal. Full-suite status is unverified. The operator records the cold read and final admission replay separately.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair from the Wave 2 plan. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and result. Colours describe the base. All must exit zero on the candidate. The independent verifier records the digest and reviews `git status --short` and `git diff <dispatch-base-sha>` against the exact Path claims. Missing evidence, a skipped check, an altered oracle or an out-of-scope edit fails acceptance. The named cases are exhaustive. Put unrelated findings in `additional_findings` with a reproduction.

## Family-specific notes

Use Bash, Python 3 and local fixtures only. Neither seat needs network access, live controller state or a provider call for these checks.
