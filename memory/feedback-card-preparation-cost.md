---
name: feedback-card-preparation-cost
description: The operator judges card prechecks costly for what they return; keep the cheap ones, run nothing expensive without a named risk.
metadata:
  type: feedback
---

On 30 November 2026, during the fix-loop run (cards 198 to 206), the operator said the card prechecks "cost a lot and dont give much", and asked for the point to go to the weekly review and to later Autometta agents. Proposal P-20261130-1972 carries it to the review.

**Why:** card 206's preparation cost about 86.7M cache-inclusive tokens, against a 20M spend basis for one worker and verifier attempt. Most of it went on an Opus code map (41.6M) and a 24-case frozen test (36.3M). The usage receipt counted only the chat, not its subagents, so nobody saw the total until it was measured by hand. Card 199 had every precheck and still failed three attempts, on defects none of them caught: verifier fixtures found new edge cases each time. Two things on the other side: the Codex cold read cost 0.2M and returned sixteen findings; and the oracle skill records that first-attempt landings rose from 43% to 13 of 15 once the orchestrator wrote the frozen test.

**Measured for the whole day** (30 November, from transcripts; state/uat/2026-11-30-fix-loop-review/prep-receipt-20261130.md on that machine): preparation took about 197.6M cache-inclusive tokens against 52.0M for tick dispatch, about 3.8 to 1. That counts the xhigh carding chat (57.4M) and its ten subagents (79.1M), the orchestration chat's preparation subagents (54.0M), and the Codex cold reads and seat check (7.1M). The orchestration chat itself (129.5M) is counted as attendance; if all of it were preparation the ratio would be 6.3 to 1. Per card, from subagents: 206 42.6M, 200 and 200a 22.6M, 199 20.6M, 199a 19.8M, 198 4.3M, 207 2.2M, batch research 21.0M. The cheap checks (cold reads and seat check, 7.1M) were under 4% of it. Lead and subagent spend dwarfed the dispatches they prepared.

**How to apply** (the orchestrator's reading until the weekly review decides):
- Every card still gets the cheap checks: `card-lint --strict`, a frozen test with one case per criterion and constraint, a run showing it fails on the base, its digest, and one cold read by the other family.
- Nothing expensive without a named risk written on the card first: no full code map, no conventions survey, no reference implementation, no frozen test larger than the criteria need.
- Measure preparation against the card-review checkpoint (10% of one attempt), counting subagent transcripts as well as the chat's.
- An operator's run instruction that names a precheck still binds until the operator changes it.

Related: [[feedback-subagent-budget-enforcement]].
