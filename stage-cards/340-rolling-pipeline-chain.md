# Stage card 340: Let a pipeline tail head the next pair

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/340-rolling-pipeline-chain
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261218-f6bc
- **Also closes:** P-20261218-377c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to the pipeline admission path of the tick. Opus 5.5 verifies cross-family and traces the diff against a policy the operator approved in a narrow form, which is why the verifier works at high effort. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-e.review, read-only without execution. Resolved the guard wording against the chain start, the serial-refusal wording in Deliverable 1 and the run-design skill sentence, and added frozen cases for a real head overlap, an uncomputable comparison and the held-dispatch log line.
- **Path claims:** scripts/tick.sh, scripts/rolling-pipeline-chain-contract-smoke.sh, docs/tick-loop.md, docs/dispatch-contract.md, docs/dependency-graph.md, skills/autometta-run-design/SKILL.md

## Surfacing concern

Independent cards overlap today only as fixed pairs: (1, 2), then (3, 4). `pipeline_try_dispatch_tail` in `scripts/tick.sh` returns silently while any `.pipeline_pair.tail` is recorded, and the pair record is deleted only when that tail resolves (`pipeline_after_tail_resolution`). A third ready card therefore waits for the tail to land before its worker starts, although the tail's own worker finished long before. `docs/dependency-graph.md` states the rule: "A tail does not head the next pair." In 16 days of tick logs an overlap formed four times (P-20261218-f6bc).

The operator approved the change in a narrow form on 18 December 2026, quoted in the ledger: "a pipeline tail whose order link is gone and whose verifier is live may head the next pair. Peak stays one worker plus one verifier; no cap, headroom rule or gate changes; ready-sibling chains, stacked starts and more than one concurrent worker are not approved here." For P-20261218-377c: "no new dispatch starts while a pipeline tail is still in progress, with a frozen case."

P-20261218-377c was traced by reading only. Preparation checked it against the base in fixtures:

- **The path the proposal names is not reachable deterministically.** A head's verdict reaches the landing dispatch in the current-stage path only if the in-progress verdict scan (`consume_orphaned_verifier_artefacts`) did not take it earlier in the same fire. Both read the same recorded artefact and pid, so the current-stage path can win only when the head's verifier exits in the window between the two checks of one fire. No fixture drives that window without injecting it.
- **A second path is reachable deterministically.** When the head's verifier dies without a verdict while its run worktree state link is broken (`handle_missing_completion_dispatch_fault`, then `halt_dispatch_configuration_fault`), the head stalls, `current_stage` is cleared and the repo halts, with the tail still in progress and no hand-over to it. After the operator resets the halt, the next fire takes the empty-queue path and `dispatch_pending_stage_if_available` starts the next pending card and makes it the current stage while the tail's worker still runs. Case `guard-after-fault` reproduces this on the base.

The guard is therefore carded with one structural case that drives the two calls the current-stage path makes (`guard-consumed-head`) and one whole-fire case on the reachable path (`guard-after-fault`).

Preparation also found a defect that a plain chain would introduce. The order link compares a tail with its head's landed diff, measured from the head's own `dispatch_base_tip` (`pipeline_order_link`). A head that was itself a rebased tail keeps its original, pre-rebase `dispatch_base_tip`, so its "landed diff" also contains its own predecessor's files. In a chain A, B, C, card C's worktree is cut after A has landed, and C may change a file A changed, because C's claims are only ever compared with B's. A stand-in without the fix escalated C with `pipeline-actual-diff-overlap:a.txt` (case `grandparent-file`). The chain is not correct without the fix, so it belongs to this card.

## Objective

Three or more independent claims-only cards overlap as a rolling chain. Once a pipeline tail's order link is gone and its verifier is live, it heads the next pair. Never more than one worker and one verifier are alive and never more than two stages are in progress. Verification and landing stay head first. No new dispatch starts while a pipeline tail is still in progress.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `pipeline_try_dispatch_tail`, `pipeline_order_link`, `pipeline_tail_landing_hold_reason`, `pipeline_prepare_tail_rebase`, `pipeline_drop_link_after_rebase`, `pipeline_after_head_resolution`, `pipeline_after_tail_resolution`, `resolve_verdict_order`, `consume_orphaned_verifier_artefacts`, `dispatch_pending_stage_if_available`, `halt_dispatch_configuration_fault`, and the current-stage loop in `_process_repo_locked` (the two callers of `pipeline_try_dispatch_tail`).
- `scripts/rolling-pipeline-chain-contract-smoke.sh` (the frozen test).
- `docs/tick-loop.md`, section (a) step 4 and "Pipeline pairs".
- `docs/dispatch-contract.md`, "Pipeline pairing".
- `docs/dependency-graph.md`, "Ready siblings" and "Head-first landing".
- `scripts/ready-siblings-landing-contract-smoke.sh` and `scripts/tail-liveness-contract-smoke.sh`, for how the existing pair contracts drive the tick.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`, `pipeline_try_dispatch_tail`: when the head under consideration is the standing pair's tail, it may head a new pair with the next adjacent pending card. Admit it only when the head carries no `lands_after` and its recorded verifier pid is alive. When the head still carries its order link, refuse with a log line that begins `pipeline pair <head> + <next> refused:` and names the stage the link points at. Log it only after the claims-present and serial-declaration checks, so a claimless pair stays silent and a serial pair logs only the existing serial refusal. Every other check the function makes today applies unchanged and in the same order. A formed chain link replaces the pair record with the new head and tail and gives the new tail `lands_after: <head>`, exactly as any pair forms. A chain link never forms when either card is a dependency graph member, so ready siblings and roots that a later card depends on stay outside it.
2. `scripts/tick.sh`, landed-diff measurement: wherever the tick or `merge-awaiting` compares a tail with its head's landed diff, a head that was itself rebased as a pipeline tail contributes only its own changes, not its predecessor's. This covers `pipeline_prepare_tail_rebase` and `pipeline_tail_landing_hold_reason`. The narrower measure never hides a real overlap: a chained tail that changed a file its own head changed is stopped exactly as a fixed pair's tail is today (`pipeline-actual-diff-overlap:<file>`), and a comparison that cannot be computed for a rebased-tail head holds the tail with `pipeline-rebase-input-missing` and is never read as disjoint. A head that is not a rebased tail is measured exactly as today, including the hold when its `dispatch_base_tip` or landed run tip is missing or the comparison cannot be computed. Do not move or rewrite any stage's `dispatch_base_tip`, which the sibling common-base proof, the landing rebase and the contract check read.
3. `scripts/tick.sh`, `dispatch_pending_stage_if_available`: start nothing, and leave `current_stage` as it is, while the stage named by `.pipeline_pair.tail` has status `in_progress`. In each call where this holds a pending card, log exactly one line that contains the held card's id and the words `pipeline tail <tail>` naming the tail in progress, for example `dispatch held: 03-c waits for pipeline tail 02-b in progress`. Log nothing of the kind when no pair tail is in progress. A pair record whose tail is not in progress, for example a tail rewound to `pending`, does not block that tail's own fresh dispatch, which still clears the pair record as today.
4. `docs/tick-loop.md`: in "Pipeline pairs", describe the chain, the order-link condition, the guard and the landed-diff rule. Section (a) step 4 keeps "It never starts a third stage."
5. `docs/dispatch-contract.md`: in "Pipeline pairing", describe the chain in one or two sentences. Keep "It never widens the pipeline to three."
6. `docs/dependency-graph.md`: in "Ready siblings", replace "The pair is exactly two cards. A tail does not head the next pair." with exactly: "A claims-only tail whose order link is gone and whose verifier is live may head the next pair. Ready siblings never chain." No sentence in the file may still say that a tail does not head the next pair.
7. `skills/autometta-run-design/SKILL.md`: in the landing-policy list of section 4, replace "A pair is two cards. A tail does not head the next pair." with exactly: "A claims-only tail whose order link is gone and whose verifier is live may head the next pair. Ready siblings never chain." Change no other line of this file. Card 337 edits other sections of it and may land before or after this card.
8. `scripts/rolling-pipeline-chain-contract-smoke.sh` is frozen. It is listed in Path claims only because it is new on this card's branch. Do not edit it.

## Constraints

- Approved scope, and nothing beyond it: a pipeline tail whose order link is gone and whose verifier is live may head the next pair. The ordinary pending-dispatch path (`dispatch_pending_stage_if_available`) starts nothing while the tail named by the pair record is in progress; the only start beside such a tail is the chain admission in `pipeline_try_dispatch_tail` under Deliverable 1. Deliverable 2 is the correctness condition of that chain: without it a chained tail is stopped over its grandparent's file. The order link is gone when the tail was rebased onto its landed head or released by its head's failure.
- Peak stays one worker plus one verifier, with at most two stages in progress. More than one concurrent worker, concurrent verifiers, ready-sibling chains and stacked starts are not approved here.
- Gates stay as they are. Leave the twice-p95 headroom rule (`pipeline_p95_tokens` and the comparison), quota and provider-window gates, budget gates and caps, the network preflight, worker route admission, family alternation and `pipeline.pair_on`, the operator hold, the pairing-failure counter and the serial-path claim rules unchanged. A chained tail passes all of them exactly as any tail does.
- Do not change any stacked-start rule (S1 to S8) or any `stacked_*` function, `pipeline_ready_siblings`, the sibling common-base proof, `scripts/parallel-plan.py`, the fleet walk, or the treatment of roots that a later card depends on (P-20261218-f470).
- Verification and landing stay ordered, head first. A chained tail's verifier starts only after its head has landed and the tail has been rebased onto it, or after its head failed and released it.
- No new state field and no schema change. The approved behaviour fits the existing `pipeline_pair`, `lands_after` and `pair_rebased_onto` fields; their schema descriptions stay true.
- Existing frozen tests are binding. Do not edit any frozen block. Every green Check below must still exit 0.
- Keep the edit to `scripts/tick.sh` to the regions named in Deliverables 1 to 3. Other cards in this batch also edit `scripts/tick.sh`, `docs/tick-loop.md` and `skills/autometta-run-design/SKILL.md`.
- `scripts/stacked-start-contract-smoke.sh` was amended on 19 December 2026 for card 331 (card 206, Amendment) and is green with or without that card. Run that Check as it stands on your base; do not change anything for it.

## Checks

- red: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/tail-rebase-stash-smoke.sh
- green: bash scripts/serial-claims-contract-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/tail-liveness-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/parallel-plan-contract-smoke.sh
- green: bash scripts/parallel-order-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/tick-loop-signals-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/hermetic-smokes-contract-smoke.sh

## Acceptance criteria

The frozen test's cases are the frozen coverage of criteria 1 to 7. The Deliverables and Constraints bind beyond them, as criterion 9 says. Anything else the verifier finds goes in `additional_findings` as a proposed follow-up with its reproduction.

1. **Chain forms.** Seat: both. Command: `bash scripts/rolling-pipeline-chain-contract-smoke.sh chain-after-rebase` and `... chain-after-release`. Cards 01-a, 02-b and 03-c are claims-only with disjoint claims. Once 02-b's order link is gone (rebased onto landed 01-a, or released by 01-a's FAIL) and its verifier is live, a later fire starts 03-c's worker. State shows the pair as 02-b + 03-c, 03-c's `lands_after` is 02-b and `current_stage` is still 02-b. Red on the base: no 03-c worker starts.
2. **A standing link holds.** Seat: both. Case `link-standing`. 01-a passed but awaits integration, so 02-b keeps its link while its verifier runs. 03-c stays pending with no worktree or branch, and the tick log has a line matching `pipeline pair 02-b + 03-c refused: ... 01-a`. Red on the base: no such line.
3. **Peak.** Seat: both. Case `rolling-four`, with the same assertion in every case that drives a chain. Four alternating cards roll as 01-a + 02-b, 02-b + 03-c, 03-c + 04-d. At every worker start, every verifier start and after every fire, at most two stages are in progress, at most one worker pid and one verifier pid are alive, and two stages are in progress at least once. Red on the base: the second link never forms.
4. **Head first.** Seat: both. Cases `rolling-four`, `grandparent-file`, `chain-head-overlap` and `chain-head-uncomputable`. The base receives 01-a, 02-b, 03-c and 04-d in that order. Each card has one verifier start, which begins only after its predecessor has landed, on a tree that holds the predecessor's change. 03-c may change a file that only 01-a changed. It is still rebased, verified and landed after 02-b, not escalated. Red on the base: the chain never forms. In `chain-head-overlap`, 03-c also changes b.txt, which its head 02-b changed. After 02-b lands, 03-c is stalled with a marker naming `pipeline-actual-diff-overlap` and b.txt, it never reaches a verifier and it is not on dev. In `chain-head-uncomputable`, 02-b's recorded landed run tip (`integration.head`) is set, after 02-b lands, to a well-formed commit id the repository does not hold. 03-c is then stalled with a marker beginning `pipeline-rebase-input-missing`, never verified and not on dev. Red on the base: the chain never forms. A chain without Deliverable 2 fails `grandparent-file` with `pipeline-actual-diff-overlap:a.txt`.
5. **Guard.** Seat: both. Cases `guard-consumed-head`, `guard-after-fault` and `guard-pending-tail`. Two situations are tested with 02-b's worker alive as a pipeline tail. First, consuming 01-a's PASS and then running the landing path's pending dispatch starts no 03-c worker, cuts no worktree or branch and leaves `current_stage` on 02-b. Second, after a fault halt on 01-a and an operator reset, the next fires start no 03-c worker and do not make 03-c current. Each held call logs one line naming 03-c and `pipeline tail 02-b`: exactly one in `guard-consumed-head`, one per held fire (two) in `guard-after-fault`. A pair record whose tail was rewound to `pending` still lets that tail start again and clears the record, and no `pipeline tail 02-b` line is logged. Red on the base: `guard-consumed-head` and `guard-after-fault`.
6. **Gates.** Seat: both. Case `gates-hold`. With 02-b's link gone and its verifier live, 03-c is held, in turn, by the real twice-p95 headroom rule (`budget headroom 150 is below two p95 dispatches (200)`), the provider-window reserve and the network preflight. Each hold is logged with the existing tail refusal or deferral line naming 02-b + 03-c. Once every gate is lifted, the chain forms. Red on the base: no refusal line is logged.
7. **Out of scope stays out.** Seat: both. Cases `no-sibling-chain` and `no-root-chain`. Ready siblings 01-a, 02-b and 03-c (same prerequisite, `Dispatch: pipeline`) do not chain after 01-a fails and releases 02-b. A claims-only 03-c that a later card depends on does not chain. Both pass on the base and must still pass.
8. **Regression.** Seat: both. Every green Check exits 0 on the candidate.
9. **Diff review.** Seat: verifier. Command: `git diff <dispatch-base-sha> HEAD -- scripts/tick.sh docs/` with the recorded dispatch SHA, and `git diff --name-only <dispatch-base-sha> HEAD`. Every changed file is in Path claims. In `scripts/tick.sh` the changed hunks lie in the functions Deliverables 1 to 3 name, plus any helper they add. None of the gate, stacked, sibling or planner code listed in Constraints changes, and no stage's `dispatch_base_tip` is rewritten. The docs say what Deliverables 4 to 6 ask. "It never starts a third stage" in `docs/tick-loop.md` and "It never widens the pipeline to three" in `docs/dispatch-contract.md` are unchanged. Case `docs-and-skill` freezes Deliverables 6 and 7: neither `docs/dependency-graph.md` nor `skills/autometta-run-design/SKILL.md` still says a tail does not head the next pair, and both carry the chain rule in the exact words given. In the skill the diff changes only that one sentence. A Deliverables or Constraints row the candidate violates fails the stage when the verifier shows the violation with a reproducing command, even where no frozen case covers it.

## Contract test

- **Test file:** `scripts/rolling-pipeline-chain-contract-smoke.sh`
- **Assertions digest:** `sha256:3ac9b1ced64f52beb5d184e6a2dfa1068e41d03f6ecf6357618a9cd94516c361`
- **Oracle proof:** At `69c2a725` the full test exits 1. The first failure is `chain-after-rebase: criterion 1: no 03-c worker started while 02-b's verifier ran`. chain-after-release, link-standing (no refusal line), rolling-four, grandparent-file, chain-head-overlap and chain-head-uncomputable (no chain forms), guard-consumed-head and guard-after-fault (`the 03-c worker was started`), gates-hold (no headroom refusal line) and docs-and-skill (`docs/dependency-graph.md still says a tail does not head the next pair`) fail too. guard-pending-tail, no-sibling-chain and no-root-chain pass on the base as controls. A scratch stand-in of Deliverables 1 to 3, 6 and 7, never committed, passes all 14 cases. Each rule was then removed from the stand-in on its own, and the test failed at that rule's assertion: guard keyed on the pair record alone (guard-pending-tail); sibling refusal removed (no-sibling-chain); order-link check removed (link-standing); headroom skipped for a chained tail (gates-hold); landed-diff rule removed (grandparent-file, `pipeline-actual-diff-overlap:a.txt`); a rebased-tail head measured as changing nothing (chain-head-overlap, `03-c ... was not stopped (in_progress)`); an uncomputable comparison for a rebased-tail head read as disjoint (chain-head-uncomputable, `03-c was not held ... (in_progress)`); held-dispatch line removed (guard-consumed-head `found 0`, guard-after-fault `found 0`).
- **Residual risk:** The intra-fire window behind P-20261218-377c is covered structurally, by driving the same two calls the current-stage path makes, not by a timed race. The tick log wording of criterion 2 is frozen only as `pipeline pair 02-b + 03-c refused:` plus the name 01-a.
- **Preparation receipt:** Harness card. Claims closure done (callers of `pipeline_pair`, `lands_after` and `pair_rebased_onto` in `scripts/`, `scripts/lib/reassessment.py` and `scripts/phat-controller.sh`; no other reader assumes a recorded tail never heads a pair). Base red and the negative-case cross-check recorded above. Regression rehearsal: all fourteen green Checks exit 0 against the stand-in, one at a time, and after the cold-read revision `pipeline-pair-smoke`, `tail-rebase-stash-smoke`, `ready-siblings-landing-contract`, `landing-correctness-contract` and `run-design-modes-contract` again exit 0 with the skill edit in place; `ready-siblings-contract-smoke.sh`, `landing-dispatch-smoke.sh` and `dependency-graph-smoke.sh` are non-zero on the base and fail identically on the stand-in, so they are excluded. Strict lint passed. Card-test: run by the parent on the admission commit. Cold read recorded above.

## Out of scope

- More than one concurrent worker, concurrent verifiers, ready-sibling chains, stacked-start rules, roots a later card depends on (P-20261218-f470), `scripts/parallel-plan.py`, the twice-p95 rule, quota, budget and caps, and the fleet walk.
- A head's fixer running beside its tail's worker. This already happens for fixed pairs when a head's FAIL opens a fix loop, and this card does not change it.
- The fault path that clears `current_stage` after a head's verifier dies with its run worktree state link broken, without handing the current stage to the tail (`handle_missing_completion_dispatch_fault` in the current-stage loop). With the guard in place the tail is no longer overtaken, and the held-dispatch line says why the queue waits, but the tail waits for an operator. Recorded as P-20261219-fd56.
- Every line of `skills/autometta-run-design/SKILL.md` other than the one sentence in Deliverable 7.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. The frozen test takes four to eight minutes and the green Checks about 25 minutes in sequence on a quiet host; under fleet load preparation saw single Checks run five to forty times slower. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Run every Check from the checkout root, one at a time. Colours describe the base. Require exit 0 for all of them on the candidate. Record revision, command, exit status and the last line of each. The independent verifier checks the frozen digest, runs criterion 9's diff commands against the recorded dispatch base and names the hunks it traced. Missing evidence, skipped criteria, an altered frozen block or a change outside Path claims fails acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Every Check builds disposable git subscribers under a temporary directory with its own controller home. No network or provider access is needed.

## Amendment, 24 December 2026

Card 439 (P-20261219-fd56), which quotes the operator's approval of this amendment, makes the change this card left under Out of scope: a head stopped by a dispatch fault hands the current stage to its tail. In `guard-after-fault` the last assertion wanted one log line per fire naming 03-c behind `pipeline tail 02-b`, which the tick writes only while no stage is current. It now wants 02-b to be the current stage. The case still proves that no 03-c worker starts and that 03-c does not become current. Nothing else in the block changes, and `guard-consumed-head` still proves the log line. Criterion 5 and the Oracle proof above describe the assertion as it was.

Digest before: `sha256:d6bd1597355c7a1210ee32e171fe860dab38c0ad68163823a9b3e26dec7e0837`. Digest after: `sha256:3ac9b1ced64f52beb5d184e6a2dfa1068e41d03f6ecf6357618a9cd94516c361`.
