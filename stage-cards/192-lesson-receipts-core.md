# Stage card 192: Record lesson receipts for ordinary dispatches and join a verdict only to its own worker dispatch

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/192-lesson-receipts-core
- **Supersedes:** 189-lesson-outcome-receipts
- **Proposal:** P-20261125-24de
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Depends on:** 188-live-lesson-lookup
- **Pairing rationale:** Sonnet restores proven work and makes one narrow identity change. Sol, which found every remaining 189 defect, independently checks attempt isolation on the real tick path.
- **Open decisions:** none
- **Cold read:** Codex (GPT) read-only, 26 November 2026; findings folded in, see Surfacing concern.

## Surfacing concern

Stage 189 failed three attempts. Everything it built passed except two cases: panel delivery inferred after the fact, and a verdict joining an earlier same-second worker when the replacement's binding was missed. On 26 November 2026 the operator approved splitting it. This card lands the core for ordinary worker and verifier dispatches, with panels writing no receipts. Stage 193 adds per-member panel receipts later. The operator approved a fresh three-attempt allowance for each of the new cards, and the rule that a missing binding leaves the verdict unknown with no `started_at` fallback.

A Codex cold read (GPT, read-only, 26 November 2026) raised five material points. Four are folded in: panel-verified stages keep worker verdicts null until 193, a missed binding leaves existing verdicts unchanged, the preserved receipt smokes and doc are updated rather than restored as-is, and the drivers' location. The fifth, re-checking identity between verifier dispatch and consumption, was declined: a verdict belongs to the worker dispatch the verifier was sent to check, fixed at verifier dispatch, which deliverable 4 states.

## Objective

Give the weekly reviewer a trustworthy record of which lessons each ordinary worker and verifier dispatch was shown and used, and what the independent verifier then observed, never attributed to the wrong attempt.

## Inputs

- `scripts/tick.sh`
- `scripts/spawn-worker.sh`
- `scripts/spawn-verifier.sh`
- `scripts/spawn-verifier-panel.sh`
- `scripts/requeue-stage.sh`
- `schemas/state.yaml.json`
- `templates/worker-prompt.md`
- `templates/verifier-prompt.md`
- `skills/autometta-weekly-review/SKILL.md`
- `docs/learning-log.md`
- `bin/autometta`
- `stage-cards/189-lesson-outcome-receipts.md`
- `state/uat/189-lesson-outcome-receipts/`

## Deliverables

Start from the preserved work: `git diff beeafbb1^ beeafbb1 | git apply` onto the dispatch base. It applied cleanly at `ca14f1c`. Do not check out whole files from that commit. Then make these changes.

1. Keep attempt 3's receipts for ordinary dispatches: `scripts/lesson-receipts.sh`, its `dispatch`, `bind-worker`, `worker-applied`, `consume`, `reconcile` and `outcomes` verbs, `autometta lessons outcomes REPO [--id ID] [--json]`, the optional `USED-LESSON:` line, partial-write recovery, concurrent writers, replay and weekly-review wiring, all as 189's card deliverables 1 to 4 describe for non-panel dispatches.
2. Panels write no receipts. Remove the per-member receipt calls attempt 3 added to `scripts/spawn-verifier-panel.sh`, and make `consume` ignore panel member artefacts. A panel dispatch, a read-only panel and a dry run leave `state/lesson-receipts/` unchanged. On a stage verified by a panel, the worker's exposures keep a null verdict in this card; stage 193 adds that join with per-member receipts. Update `scripts/lesson-receipts-smoke.sh`, `scripts/lesson-receipts-panel-smoke.sh` and `docs/learning-log.md` from the preserved commit to match: no panel attribution, panel paths write nothing, fixtures carry `worker_dispatch_id`.
3. When `scripts/spawn-worker.sh` launches a worker, it records `worker_dispatch_id: worker:<started_at>:<pid>` on the stage record and nothing clears it before the next worker launch or a requeue. `scripts/requeue-stage.sh` resets it. Add the field to `schemas/state.yaml.json`.
4. When a verifier is dispatched, the worker dispatch it verifies is fixed from the stage record's `worker_dispatch_id`, and only if a `bound` event exists for exactly that identity. Consuming its verdict joins that one worker dispatch. If the binding is missing, no worker exposure gains a verdict and every existing verdict, null or recorded, stays unchanged. Nothing matches by `started_at`, pid or position.

## Acceptance criteria

1. Both seats run the frozen smoke `bash scripts/lesson-receipts-core-contract-smoke.sh`: outcomes reader rows, a recorded binding joining its PASS, an unbound same-second replacement leaving the earlier exposure null, and a dry run writing nothing. Both also run `bash scripts/lesson-receipts-smoke.sh` and `bash scripts/lesson-outcomes-contract-smoke.sh` (189's frozen reader test, which this card turns green).
2. The independent verifier repeats 189's attempt-3 real-path scenarios for ordinary dispatches with fresh disposable state and stub providers, through the real spawn-worker, spawn-verifier and tick consumption: captured prompts across a ledger edit, worker PASS pending verification, optional feedback and older envelopes, partial append then restart, two concurrent writers, and blocked receipt I/O leaving dispatch, verdict and budget handling unchanged. In the same-second replacement scenario, with the replacement's receipt and binding both suppressed, the earlier attempt's exposures stay null after the replacement's verdict is consumed.
3. A real panel launch with stub members, a `--read-only` panel and `AUTOMETTA_DRY_RUN=1 scripts/spawn-verifier.sh` on a panel stage each leave `state/lesson-receipts/` byte for byte unchanged. Schema validation accepts a state file carrying `worker_dispatch_id`, and a requeue clears it.

The attempt-3 verifier's drivers were written under `/tmp` and are gone; the attempt-2 drivers are archived under `state/uat/189-lesson-outcome-receipts/attempt-2/verifier-drivers/`. Reuse or reconstruct them, and confirm in the same-second scenario that both the replacement's receipt and its binding were suppressed. Both seats record commands and observed results. Fixtures run locally without provider spend. Baseline on `ca14f1c`: the frozen smoke and both regressions fail because `scripts/lesson-receipts.sh` does not exist yet.

## Constraints

Keep prior frozen contracts, including 189's `scripts/lesson-outcomes-contract-smoke.sh`, unchanged. Receipt writes stay observational: a failure never changes dispatch, budget or verdict handling. Keep the normal dispatch and independent verification boundaries, both model families and existing operator gates. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/lesson-receipts-core-contract-smoke.sh`
- **Assertions digest:** `sha256:7033325871c1a1e990523075645129fffbf7331a2bf469aed95c6df8fd52dfc8`
- **Oracle proof:** On base `ca14f1c` the first assertion fails because `scripts/lesson-receipts.sh` does not exist. With attempt 3 applied (`beeafbb1`), the reader, recorded-binding and dry-run assertions pass and the unbound-replacement assertion fails, which is 189's final defect. With attempt 3 plus a throwaway three-line change that joins only the binding named by `worker_dispatch_id`, every assertion passes. The throwaway was discarded; spawn-worker writing the field is left to the worker and checked by the verifier on the real path.

## Out of scope

Per-member panel receipts (stage 193); the panel dry-run delegation order (P-20261126-fccc); any change to verdicts, budgets or the proposal lifecycle.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier. 189's three pairs used 9.85M, 5.78M and 3.96M; this card mostly restores proven work. Preparation checkpoint 10% of that, about 300k.

## Dispatch envelope

Worker writes `state/envelopes/192-lesson-receipts-core.json`. Verifier writes `state/verifiers/192-lesson-receipts-core.json`.
