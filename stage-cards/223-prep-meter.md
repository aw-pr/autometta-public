# Stage card 223: Show preparation usage before the checkpoint

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/223-prep-meter
- **Proposal:** P-20261130-1972
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Depends on:** 209-orchestration-lessons
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. The hook fixture checks delivery of a pending escalation with an unavailable transcript and subsequent delivery of the unconsumed threshold. Criterion 3 also requires the verifier to exercise lock contention.

## Surfacing concern

The operator approved P-20261130-1972 on 1 December (“Yes approve those and the policy ones”) and chose “Yes, card it” for a hook line at 50% and 100% of the preparation checkpoint. P-20261130-fba0, merged on 30 November, recorded that the lead transcript alone missed 86.7M cache-inclusive tokens across five subagents. The weekly review merged P-20261118-bca5 (11.20M observed against 780k), P-20261122-3153 (2,612,195 against 750k), P-20261126-dbbb (39.1M in a mixed preparation and attendance chat against about 600k) and P-20261118-07ba (23.3M attendance tokens reported separately). Those figures are observations, not estimates of this card's cost. Card 184 already provides an explicit-source receipt. The missing outcome is a notice while the preparer can still change course.

## Objective

An orchestration chat preparing a card sees its measured cache-inclusive tokens and checkpoint at the first eligible hook after reaching half and all of its allowance. The operator's existing checkpoint decision remains theirs.

Definitions this card fixes:

- **Start and end.** In the target Git repo, `autometta prep-start CARD --checkpoint TOKENS` records the card, UTC start and positive integer checkpoint under the temporary or configured Autometta home, scoped to that repository. One active card per repo. `autometta prep-stop` in that repo ends measurement. Successful insertion of that card also ends measurement. Queueing another card or failing insertion leaves the active meter alone.
- **Sources.** Use the eligible parent hook's `transcript_path`, with its family, and the same UTC interval and accounting as card 184. Include attributable subagents. For Claude, include the parent's sibling directory named for its transcript stem, under `subagents/agent-*.jsonl`. Additional authoring, child or cold-read transcripts can be named with repeatable `--source ROLE FAMILY FILE` at start, using the receipt's preparation and cold-read roles. This covers independently located Codex child and cold-read files. Use unique requests or session deltas as the receipt does. Never sum every transcript in a project or charge dispatch or attendance spend.
- **Delivery.** Compare measured usage to the supplied token checkpoint. Exactly half qualifies for the first notice. Exactly the full checkpoint qualifies for the second. On a jump across both, deliver one line per newly crossed threshold in the same hook response. Each line identifies the card, threshold percentage, observed tokens and checkpoint tokens. Deduplicate per active preparation interval and chat across ordinary hook calls and process restarts.
- **Unavailable reading.** The Codex hook input schema includes `transcript_path` and permits null. A missing path or an incomplete receipt cannot consume a threshold or suppress other notices. A subsequent usable reading can deliver the notice. An unavailable price alone does not invalidate measured tokens. This is a token meter.

## Inputs (read these in your own context)

- `scripts/hooks/escalation-context.py` (`deliver`, `main`) and `scripts/lib/session_context.py` (`headless_ancestor`)
- `scripts/lib/prep-usage.py` (`read_sources`, `claude_usage`, `codex_usage`, `main`)
- `bin/autometta` (the prep-usage route), `scripts/add-stage.sh` (`main`)
- `skills/autometta-card-review/SKILL.md`, `docs/cost-log.md`, `stage-cards/184-preparation-receipts.md`
- `scripts/prep-meter-contract-smoke.sh`; card 209 adds orchestration lessons to the same hook ahead of this stage.

## Deliverables

1. `bin/autometta` exposes prep-start and prep-stop, with usage in help. Keep the explicit prep-usage command compatible.
2. `scripts/lib/prep-meter.py` implements start, stop, card-specific completion and threshold evaluation. Use the existing prep-usage reader through its supported receipt interface. Store local meter state atomically and coordinate concurrent deliveries. Session files and receipt content remain read-only.
3. `scripts/hooks/escalation-context.py` adds any due meter lines to the existing additionalContext for both families after the ordinary eligibility and throttle checks. Deliver them when they are the only output and alongside escalations, lessons and lifecycle notices. Bound the meter read. A meter error must leave other hook output intact.
4. `scripts/add-stage.sh` ends only the matching active preparation interval following successful insertion. A meter I/O error cannot change the insertion result.
5. `skills/autometta-card-review/SKILL.md` and `docs/cost-log.md` document starting and stopping the meter, including extra sources, the two notices and unknown readings. Use the existing planning default of 10% of one estimated worker and verifier attempt. A meter notice does not alter the checkpoint rule, budget or admission. Keep the full receipt at checkpoint and admission.
6. `scripts/prep-meter-contract-smoke.sh` is the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass. The worker leaves the file unchanged.

## Constraints

An inactive meter performs no transcript scan. Keep the headless, subagent, fork, disabled-hook and PostToolUse throttle behaviour. No wake-up, dispatch, provider call or change to the cost log, budget, proposal ledger or existing hook records is warranted by crossing a threshold. Use short bounded local reads and the hook's existing write and lock conventions. Store only what is needed to associate the card, sources, interval and delivered thresholds.

## Checks

- red: bash scripts/prep-meter-contract-smoke.sh
- green: bash scripts/preparation-receipt-contract-smoke.sh
- green: bash scripts/bounded-hook-history-smoke.sh

## Acceptance criteria

1. Both seats run `bash scripts/prep-meter-contract-smoke.sh`, exit 0. Independent fixtures exercise exact thresholds, deduplication, a jump over both thresholds using a Codex cumulative delta, null-path recovery, cached child and cold-read usage, duplicate request exclusion, unrelated files and repos, explicit stop and matching admission, suppressed child and fork hooks, co-delivery of an escalation, and an inactive meter.
2. Both seats run the two green commands in Checks with fresh temporary Autometta and controller homes. The existing receipt and hook history regressions both exited 0 on 1 December 2026 at 9e5166a.
3. Verifier judgement, baseline inapplicable. Inspect the diff and the standalone fixture outputs: (a) the implementation uses card 184 accounting, avoids unrelated source discovery and reports no measured crossing on unknown usage; (b) meter failure or contention cannot hide other notices, claim a failed delivery, change an admission verdict or change runtime budgets; (c) a failed insertion leaves the meter active and an inactive hook avoids reading transcripts; (d) CLI help and the two guidance documents agree with the observed thresholds, source selection and stop behaviour. Changes stay within Deliverables. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/prep-meter-contract-smoke.sh`
- **Assertions digest:** `sha256:512cc715d5428f3fc0622c6d75b67c6392be6bca11e188fafe3176fc5ef8c5fe`
- **Oracle proof:** Offline scratch clone, workspace-write, dev 9e5166a. Full test exited 1 at “FAIL: 223-prep-meter: thresholds: autometta prep-start: unknown command: prep-start”. Individual thresholds, codex-delta, children, stopping and isolation cases exited 1 at the same missing verb. The inactive case passed (0). Fixtures use the real hook and CLI and generated transcript records. The wrapper replaces only session_context.headless_ancestor. No reference implementation was built. Both-family delivery and integration with 209 still need a green worker run and independent verification.

## Out of scope

Automatic runtime halts, estimating usage from wall time, repricing, fleet-wide attendance reporting, waking idle sessions, changing hook installation and modifying card 184's receipt or card 209's frozen test.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4M cache-inclusive tokens estimated, 3M worker and 1M verifier, for reusing the receipt reader, hook integration and offline checks.

## Dispatch envelope

Worker writes `state/envelopes/223-prep-meter.json`. Verifier writes `state/verifiers/223-prep-meter.json`. Record threshold observations for both families and the receipt and hook regression outcomes.

## Family-specific notes

Astra works at medium effort and Sol verifies at high effort. Both use Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The test constructs temporary homes and local transcripts. Its hook wrapper works with a headless ancestor, requires no GUI and starts no agent.

## Retired contract test, 10 December 2026

The operator removed the preparation checkpoint and its notices (P-20261208-2a9b, approved 10 December). This card's frozen smoke, `scripts/prep-meter-contract-smoke.sh`, asserted those notices in nearly every case, so the orchestrator deleted it in the commit that added card 255. The surviving behaviour it pinned (the meter file, `prep-stop`, the end at queue insertion and undisturbed escalation delivery) is carried by `scripts/prep-meter-passive-contract-smoke.sh`. The Test file and digest above describe the smoke as it was when this card landed.
