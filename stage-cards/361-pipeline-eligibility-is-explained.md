# Stage card 361: Pipeline eligibility is explained

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/361-pipeline-eligibility-is-explained
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261218-f470
- **Also closes:** P-20261222-ef17
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 360-killed-and-refused-roles-are-accounted
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 adds log lines and a queue-time notice around rules that do not change. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `b80135e3`; findings folded in at the commit titled "card(361): fold in the cold read": exact wording for each new line, existing lines kept, graph refusals kept for cards without claims, what counts as an earlier attempt, and the whole timing paragraph, each frozen.
- **Scope:** scripts/tick.sh, scripts/add-stage.sh, docs/tick-loop.md, scripts/pipeline-eligibility-is-explained-contract-smoke.sh

## Surfacing concern

Two adjacent cards can run side by side: the second card's worker starts while the first card's verifier is running. When that does not happen, the operator often cannot tell why.

- **At queue time (P-20261218-f470).** Two independent cards with disjoint claims form an eligible pair. Queueing a third card that depends on either makes them dependency-graph members, which never pair unless they are declared ready siblings. `scripts/add-stage.sh` says nothing. In market-emergence on 18 December the designer had told the operator that the two would overlap.
- **In the tick (P-20261222-ef17).** From 13 to 22 December seven pairs that looked eligible left neither a formation nor a refusal in the log. The tick tries a pair only in a fire that finds the head's verifier running. On 14 December the verifiers of 309, 313, 314 and 315 each started and finished between fires, so no fire tried the pair. Some gates in `pipeline_try_dispatch_tail` also decline without naming the pair.
- **In the documentation (P-20261222-ef17).** `docs/tick-loop.md` says the plist interval was set to 30 seconds. The installer's default is 300. It also calls fire duration "the only lever" on latency, though the period it defines is the longer of the interval and the fire.

## Objective

When two adjacent claimed cards do not run side by side, the queue-time output or the tick log says so and names the reason.

## Inputs (read these in your own context)

- `scripts/pipeline-eligibility-is-explained-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `pipeline_adjacent_pending_stage`, `pipeline_claims_overlap`, `pipeline_claims_require_serial`, `pipeline_stage_declares_serial`, `pipeline_try_dispatch_tail`, `request_overlap_scan`, and in `_process_repo_locked` the two calls to `pipeline_try_dispatch_tail` and the call to `consume_verifier_artefact`.
- `scripts/add-stage.sh`: `main`, from the dependency checks to `added:`.
- `docs/tick-loop.md`: "The effective period", "Pipeline pairs", and the "Automatic retry" and "Provider-limit refusal" paragraphs.
- `scripts/install-launchagent.sh`: `default_interval`.

## Deliverables

1. `scripts/add-stage.sh`: when the card being queued makes an eligible pair serial, print one line on stderr that names both cards and the new one and says the pair will run serially.
2. `scripts/tick.sh`: every gate that declines a claimed adjacent pair logs one line naming the pair and the gate. Lines that exist today keep their wording, including the network gate's `pipeline pair HEAD + TAIL not formed`. Each gate that is silent today logs `pipeline pair HEAD + TAIL` followed by exactly:

   | Gate | Text |
   |---|---|
   | open fix loop | `refused: a fix loop is open on STAGE` |
   | running stacked card | `refused: stacked card STAGE is already running` |
   | chain head with no running verifier | `refused: head HEAD has no running verifier` |
   | operator hold | `refused: operator hold in force` |
   | route preflight | `refused: route preflight failed for TAIL` |
   | run worktree not ready | `refused: run worktree for TAIL is not ready` |

3. `scripts/tick.sh`: when the tick consumes a head's verdict and no fire had tried its claimed pair, log one line. If the dependency graph, a serial declaration, overlapping claims or the serial-only rule excludes the pair, use that rule's existing refusal line. Otherwise log `pipeline pair HEAD + TAIL not attempted: the verifier for HEAD ended before any tick found it running`.
4. `docs/tick-loop.md`, in four places:
   - "The effective period": correct the explanation from "Card 100 cut" to the end of the section. Give the installer's 300 second default and the measured 46 second fire. State that the longer of the two terms sets the period, so at the default the interval is the one to reduce, and that once the interval is the shorter only a faster fire helps. Give latency as `effective_period × (3..5)`.
   - "Pipeline pairs": explain both kinds of line, and what counts as an earlier attempt.
   - "Automatic retry": add `heartbeat_spend_kill` to the markers that are not retried.
   - "Provider-limit refusal": say that an instant refusal returns a verifier's attempt. Card 360 made these last two true.

## Constraints

- **No dispatch rule changes.** The same pairs form, are declined and land as before. The notice does not change the exit status or the queued row, and is not a refusal.
- **Which pairs get a notice.** Two adjacent cards, the first pending or in progress and the second pending, both with path claims, neither declaring serial dispatch, neither already in the dependency graph, with claims that are disjoint and pass the serial-only rule. The new card depends on at least one of them. Worker alternation, quota, budget and holds are judged at dispatch, not here.
- **No false report.** A pair that formed, or was refused while the head's verifier ran, is not reported as `not attempted`. A card with no pending neighbour gets no line.
- **What counts as tried.** One attempt is one run of the head, from the dispatch of its worker (`started_at` on its row) to its consumed verdict, with one named neighbour. Record it in a small runtime file under `state/`, holding the head, the neighbour and that `started_at`, written when a fire judges the pair while the head's verifier runs. A later fire or a second verifier in the same run is still the same attempt. A requeue, which dispatches the head anew, or a different neighbour is a new one, with or without a clean-up of the file.
- **Missing claims stay silent, after the graph check.** The tick inspects the dependency graph before it looks at claims, so a graph refusal is still logged for a card without claims while the head's verifier runs. Keep that order. None of the new lines, at a gate or at the verdict, is logged when either card has no path claims.
- **Existing refusal lines keep their exact wording.** Other frozen smokes read them.
- **Logging never stops a fire.** A failure to work out the reason does not prevent the verdict from being consumed.
- Add no field to `state.yaml`; its schema is outside Scope.
- In `docs/tick-loop.md` change only the four places named in deliverable 4. Leave every wake-up and lifecycle-notice paragraph alone; a later card edits those.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/pipeline-eligibility-is-explained-contract-smoke.sh
- red/green after 360-killed-and-refused-roles-are-accounted: bash scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/ready-siblings-ordering-smoke.sh
- green: bash scripts/serial-claims-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/verifier-overlap-wake-smoke.sh
- green: bash scripts/tail-liveness-contract-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/tick-loop-signals-contract-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate. Case names are those of the frozen smoke, which takes one as its argument.

1. **P-20261218-f470.** `queue-two-roots`, `queue-one-root` and `queue-quiet` pass.
2. **P-20261222-ef17.** `never-tried-is-logged`, `never-tried-names-the-card-rule`, `tried-is-not-reported-untried`, `earlier-attempt-boundary`, `no-claims-stays-silent`, `claimless-graph-refusal-kept`, `existing-gate-lines-unchanged`, `gate-operator-hold`, `gate-route`, `gate-worktree`, `gate-fix-loop`, `gate-stacked` and `docs-interval` pass.
3. The whole frozen smoke exits 0 with sixteen PASS cases, and `scripts/check-contract-test-gate.sh print` on that file prints the digest below. The remaining Checks exit 0.
4. `git diff <dispatch-base-sha> -- scripts/tick.sh docs/tick-loop.md`, with the recorded SHA, shows the refusal line for a chain head with no running verifier in the wording of deliverable 2, leaves every existing `pipeline pair` message unchanged, and changes the document only in the four places named in deliverable 4, which it states correctly.
5. `git diff --name-only <dispatch-base-sha>` lists only Scope paths and the card outside `state/`.

These named cases are the whole of criteria 1 and 2. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/pipeline-eligibility-is-explained-contract-smoke.sh`
- **Assertions digest:** `sha256:394e8af1c838bd3dc4a237434b44397885b7e9f9ebf27e2909b14ef491ca35a0`
- **Oracle proof:** At `6d9fa90d11c8e1eaf6331e9eda8f17e0d49d5939` the smoke exits 1 with eleven red cases and five green controls (`queue-quiet`, `tried-is-not-reported-untried`, `no-claims-stays-silent`, `claimless-graph-refusal-kept`, `existing-gate-lines-unchanged`). First failure: `queue-two-roots: 0 lines say that queueing 03-c makes 01-a and 02-b serial, not one`. `never-tried-is-logged` fails with `0 lines say the pair was not attempted`, `earlier-attempt-boundary` because the second run of the head leaves no line, and each gate case because no line names the pair. A scratch stand-in passed all sixteen on the host and in the Codex sandbox, both on the base and on top of card 360's stand-in. Twenty-seven mutants of it each failed at the intended case. They cover a notice given for a pair that is not eligible or already serial, withheld from one that is, or refusing the card; a tried pair reported as untried; a card rule reported as a missed chance; an attempt keyed without the run, without the neighbour, or by the verifier; a line for cards without claims at a gate or at the verdict; the claims check moved before the graph; `not formed` on each new line tested by a fire; the network line reworded; a line logged twice; and the two old timing claims.
- **Residual risk:** A chain head whose verifier dies between two reads in one fire is a race no fixture reaches; criterion 4 covers its line by reading. The `not attempted` line is exercised for a first pair, not for a rolling chain. Card 364 may land before or after this one and re-pins `scripts/ready-siblings-landing-contract-smoke.sh` (`sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`). The Check holds either way: with this card's stand-in, the current form, the amended form, and the amended form with card 364's stand-in all exit 0.
- **Left for the next `docs/tick-loop.md` card:** other cards in this batch asked for text that this one does not add: `wake --run`; the `decisions` status and its deliveries; the `held_routine` scopes; the approve-amendment, accept and role-routes verbs; and the battery and host-sleep rules.
- **Preparation receipt:** Harness card. Base red, stand-in, mutants and regression rehearsal done. The parent records the final replay and usage.

## Out of scope

- Letting two roots overlap when a later card names them. The proposal offers a queue-time notice as the alternative, and `docs/dependency-graph.md` keeps graph members out of pairs.
- P-20261219-fd56, handing a pair to its tail after a dispatch fault. The fix contradicts card 340's frozen case `guard-after-fault`, so it is to be its own card with a named amendment.
- Making short verifiers overlap by firing the tick sooner.
- The run-design skill, which card 374 owns.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Give the frozen smoke a ten-minute timeout or run it case by case. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on disposable subscribers in temporary homes. No network or provider access is needed.
