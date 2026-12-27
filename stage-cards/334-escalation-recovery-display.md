# Stage card 334: Escalations tell the truth about the recovery allowance

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/334-escalation-recovery-display
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261213-946a
- **Also closes:** P-20261214-aea4, P-20261213-de7c, P-20261213-dda9
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to one Python block inside a shell script and two doc paragraphs. Opus 5.5 checks the display rules and the doc wording independently from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-b.review, read-only without execution. Resolved that the Deliverables grammar binds beyond the frozen cases, that an empty value counts as absent as the tick enforces it, and froze the both-malformed and repeated-attempt rows.
- **Path claims:** scripts/escalations.sh, docs/tick-loop.md, scripts/escalation-recovery-display-contract-smoke.sh

## Surfacing concern

An operator reading an escalation sees `Attempt: unavailable` for any card that predates the recovery metadata, although the tick treats such a card as attempt 1 of 10. On promo-flow 98 the escalation showed attempt 1 of 10 after two recorded worker starts, and only a manual check caught the extra allowance. The tick-loop guide also omits `verifier_content_refusal` from the automatic retry exclusions and still says older cards default to 1 and 3.

## Objective

What an operator reads about a stage's recovery allowance is true: the escalation's `Attempt:` fact shows the effective default when metadata is absent, names malformed metadata, and flags a card counter that disagrees with the recorded worker starts; the tick-loop guide matches the code.

## Inputs (read these in your own context)

- `scripts/escalations.sh`, the Python block inside `escalation_write` (`attempt_fact` and the `print` lines that follow `criteria_fact`).
- `scripts/lib/reassessment.py`, `RECOVERY_ATTEMPTS_DEFAULT`, `field` and the `recovery-default` command.
- `scripts/lib/attempt_ledger.py`, `read` and the `worker_started` event.
- `scripts/tick.sh`, `is_terminal_stall_marker`, `recovery_attempt_available` and `auto_retry_dead_workers`.
- `docs/tick-loop.md`, the **Automatic retry** paragraph in section (g) and the `### Escalations` section.
- `scripts/escalation-file-facts-contract-smoke.sh`, the frozen 262 grammar this card extends, as re-pinned on 18 December. Do not edit it.
- `scripts/escalation-recovery-display-contract-smoke.sh`, this card's frozen test.

## Deliverables

1. In `scripts/escalations.sh`, the `Attempt:` fact follows this grammar, read from the stage card exactly as today (state row `card`, else the stage id under `stage-cards`, `docs/stages`, `examples/self-host`):

| Card state | `Attempt:` line |
|---|---|
| No card found or card unreadable | `Attempt: unavailable` (unchanged) |
| Both lines present and valid | `Attempt: A of L, R left` (unchanged, no suffix) |
| `Recovery attempts` absent, `Recovery attempt` valid | `Attempt: A of D, R left (default limit)` |
| `Recovery attempt` absent, `Recovery attempts` valid | `Attempt: 1 of L, R left (default attempt)` |
| Both absent | `Attempt: 1 of D, R left (default attempt and limit)` |
| `Recovery attempt` present but not `[1-9][0-9]{0,5}`, or repeated | `Attempt: malformed Recovery attempt` |
| `Recovery attempts` present but not `[1-9][0-9]{0,5}`, or repeated | `Attempt: malformed Recovery attempts` |

   D is `RECOVERY_ATTEMPTS_DEFAULT` imported from `scripts/lib/reassessment.py`, never a literal. R is `max(0, L - A)`. A line present with an empty value counts as absent, because `field` returns the same empty string for both and the tick then defaults it; the display agrees with what the tick enforces. When both lines are malformed, `Recovery attempt` is named. A value is valid under the existing regex after the existing backtick strip in `field`.
2. In the same block, when the `Attempt:` line shows a figure A (any row above except unavailable and malformed) and the stage's attempt ledger (`state/uat/<stage>/attempts.jsonl`, read through `attempt_ledger.read`) holds N rows with `event` equal to `worker_started`, N at least 1 and N not equal to A, print `Worker starts: N recorded, card says attempt A` on the line directly after `Attempt:`. No ledger file, no `worker_started` rows or N equal to A prints nothing. The `Attempt:` line keeps the card's figure.
3. In `docs/tick-loop.md`, the **Automatic retry** paragraph lists `verifier_content_refusal` with the other markers that do not qualify, and replaces "(defaults 1 and 3 for older cards)" with wording that contains `attempt 1 of 10` for absent metadata. Keep the distinction from the single mechanical retry.
4. In `docs/tick-loop.md`, the `### Escalations` fact list describes the default suffix, the `malformed` form and the `Worker starts:` line, naming `Worker starts:` literally. Keep `unavailable` named there (262 asserts it).

## Constraints

Display only. Do not change any card, attempt ledger, `state/state.yaml`, counter, the tick's `recovery_attempt_available`, retry, admission or requeue behaviour. Do not edit `scripts/lib/reassessment.py` or `scripts/lib/attempt_ledger.py`. Halt and controller escalations, `Pinned:`, `Spent:` and `Failed criteria:` are unchanged. The fallback block printed when the Python helper fails stays as it is. Only the Path claims may change.

## Checks

- red: bash scripts/escalation-recovery-display-contract-smoke.sh
- red: bash scripts/escalation-file-facts-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/tick-loop-signals-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/shared-recovery-default-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check. All exit zero on the candidate. The first Check judges deliverables 1 to 4; its thirteen cases are the frozen coverage. The Deliverables grammar binds beyond them.
2. The second Check is card 262's frozen smoke, re-pinned by the orchestrator on 18 December 2026 with the operator's approval (see the amendment on `stage-cards/262-escalation-file-states-the-facts.md`). Its `attempt-unavailable` and `layout` cases are red on the base and all nine cases pass on the candidate. The worker does not edit it.
3. The independent verifier runs `git diff <dispatch-base-sha> HEAD --name-only` with the recorded dispatch base and requires only Path claims. It reads the diff of `scripts/escalations.sh` and confirms the default comes from `RECOVERY_ATTEMPTS_DEFAULT`, the ledger is only read, and nothing outside the Python fact block changed behaviour. The verifier also exercises by hand three grammar rows the smoke does not freeze: an overlong number (seven digits) is malformed, a backtick-wrapped valid value is accepted, and an unreadable card shows `Attempt: unavailable`. A Deliverables row the candidate violates fails the stage when the verifier shows it with a reproducing command. Anything else goes in `additional_findings` and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/escalation-recovery-display-contract-smoke.sh`
- **Assertions digest:** `sha256:0e1e8627b3874545a28cfcf3ef5d54d58874a0ac1c41ab2addab242fd94888ed`
- **Oracle proof:** At base `69c2a725` the smoke exits 1 at case `default-limit`: `missing line [Attempt: 2 of 10, 8 left (default limit)] for 41-default-limit; fact lines: [Attempt: unavailable|Pinned: not pinned|]`. Run by name, `default-both`, `default-attempt`, `shared-default`, `malformed`, `starts-differ`, `docs-retry` and `docs-default` each fail for their own reason; the controls `explicit`, `no-card`, `starts-quiet` and `display-only` pass on the base by design. Case `empty-value` also fails on the base (`Attempt: unavailable` for 54-empty-limit). A scratch stand-in passed all thirteen cases, and sixteen single-gate mutants (literal default, malformed as unavailable, flag on equal counts, flag only when ahead, flag with no ledger, default for a missing card, card write, no starts line, starts line out of place, suffix on explicit values, each doc omission, an empty value as malformed, both-malformed naming the limit, a repeated attempt line as absent) each failed their case.
- **Residual risk:** The tick's own retry gate is not exercised; the constraint is judged from the diff. Ordering of `Worker starts:` against the other facts is frozen only as "directly after Attempt".
- **Preparation receipt:** Harness card. Claims closure: the only code consumers of the `Attempt:` line are `scripts/escalations.sh` and the 262 smoke; docs name it in `docs/tick-loop.md` and `skills/autometta-escalations/SKILL.md`, whose wording stays true. Rehearsal against the stand-in: escalations, tick-loop-signals, loop-policy-docs, shared-recovery-default, fleet-escalation-wake, session-start-escalations and bulk-repair-markers smokes exit 0; the 262 smoke as re-pinned on 18 December passes all nine cases. Cold read and seat replays by the parent.

## Out of scope

The tick's retry or admission decisions, `recovery-plan`, reconciling or rewriting card counters, `skills/autometta-escalations/SKILL.md` (another lane owns skills), the TUI and fleet watch.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and loop allowance.

## Dispatch envelope

Record each command, exit status, revision and observation. The verifier checks the frozen digest and the full diff against the recorded dispatch base. Missing evidence fails. Put unrelated findings in `additional_findings`.

## Family-specific notes

Both seats use disposable homes, escalation folders and fixture repos. No network, provider or live controller access.
