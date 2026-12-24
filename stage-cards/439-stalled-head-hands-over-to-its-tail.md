# Stage card 439: A pipeline head that stops on a dispatch fault hands over to its tail

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/439-stalled-head-hands-over-to-its-tail
- **Source:** Weekly backlog, 23 December 2026. Approved on 22 December 2026 under the operator's words "Approve non-policy, report after (Recommended)". That approval covers the behaviour. On 23 December 2026 the operator was asked whether the one assertion of `guard-after-fault` in card 340's frozen test may change as set out under Amendment, and answered "yes to both amendments and yes the author can write scratch tests".
- **Proposal:** P-20261219-fd56
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 442-facts-ledger-is-no-overlap
- **Scope:** scripts/tick.sh, scripts/rolling-pipeline-chain-contract-smoke.sh, stage-cards/340-rolling-pipeline-chain.md
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 for a small change at two named places in the tick. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at the lane head of that evening. Findings folded in at the commit titled `card(439): fold in the cold read`: the count constraint says that a reserved verifier attempt is still returned, the test holds the counts, the stopped tail writes one log line, and the open-loop control covers both paths. The missing card 432 is the known hold under Constraints.

## Surfacing concern

A pipeline pair is a head being verified while its tail's worker runs. If the head's run worktree loses its link to the shared state, `halt_dispatch_configuration_fault` stalls the head, clears `current_stage` and halts the repo. Every other failure then resolves the pair through `pipeline_after_member_failure`. Two paths do not: `handle_missing_completion_dispatch_fault` and `guard_run_worktree_state_before_dispatch`.

Once the halt is reset, no stage is current. The tail stays `in_progress`, nothing sends it to its verifier, and card 340's guard holds the rest of the queue behind it until an operator acts. When it is the tail that stops this way, its pair record stays behind and refuses every later pair. The frozen test reproduces both. No live run is known to have met either.

## Objective

A pair whose head or tail stops on a broken state link is resolved in the same fire, as it is after any other failure.

## Inputs (read these in your own context)

- `scripts/stalled-head-hands-over-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `halt_dispatch_configuration_fault`, `handle_missing_completion_dispatch_fault`, `guard_run_worktree_state_before_dispatch`, `pipeline_after_member_failure`, `pipeline_after_head_resolution` and `pipeline_after_tail_resolution`, and the calls that already follow `halt_dispatch_configuration_fault` with `pipeline_after_member_failure`.
- `scripts/rolling-pipeline-chain-contract-smoke.sh`: `case_guard_after_fault`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`: both paths resolve the pair after the fault is recorded.
2. `scripts/rolling-pipeline-chain-contract-smoke.sh`: the amendment below, and nothing else in the block.
3. `stage-cards/340-rolling-pipeline-chain.md`: set the `Assertions digest` line to the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and this text word for word:

```text
Card 439 (P-20261219-fd56), which quotes the operator's approval of this amendment, makes the change this card left under Out of scope: a head stopped by a dispatch fault hands the current stage to its tail. In `guard-after-fault` the last assertion wanted one log line per fire naming 03-c behind `pipeline tail 02-b`, which the tick writes only while no stage is current. It now wants 02-b to be the current stage. The case still proves that no 03-c worker starts and that 03-c does not become current. Nothing else in the block changes, and `guard-consumed-head` still proves the log line. Criterion 5 and the Oracle proof above describe the assertion as it was.

Digest before: `sha256:d6bd1597355c7a1210ee32e171fe860dab38c0ad68163823a9b3e26dec7e0837`. Digest after: `sha256:3ac9b1ced64f52beb5d184e6a2dfa1068e41d03f6ecf6357618a9cd94516c361`.
```

### Amendment

| Item | Value |
| --- | --- |
| Earlier card and test | Card 340, `scripts/rolling-pipeline-chain-contract-smoke.sh` |
| Digest before | `sha256:d6bd1597355c7a1210ee32e171fe860dab38c0ad68163823a9b3e26dec7e0837` |
| Digest after | `sha256:3ac9b1ced64f52beb5d184e6a2dfa1068e41d03f6ecf6357618a9cd94516c361` |
| Moves | `case_guard_after_fault`, last assertion before `assert_peak`. Old: two log lines say 03-c is held behind pipeline tail 02-b. New: 02-b is the current stage |
| Carried forward | Every other assertion, in this case and in the other thirteen |

The assertion on `held_lines 03-c 02-b` becomes these two lines:

```text
  [[ "$(top .current_stage)" == 02-b ]] \
    || die "criterion 5 (after a fault): the stopped head did not hand over to 02-b (current stage '$(top .current_stage)')"
```

### What happens to the pair

| What stopped | Current stage after the fire | Pair record |
| --- | --- | --- |
| The head, its verifier ended without a verdict | the tail | kept, phase `head-failed` |
| The head, before a verifier could start | the tail | kept, phase `head-failed` |
| The tail | none | removed |
| A stage in no pair | none, as today | none |
| A stage in an open fix loop | that stage, as today | unchanged |

## Constraints

- The pair is resolved once per fault: one tick-log line says that it dropped to serial.
- The repo still halts as `dispatch-configuration-fault`, and nothing moves until the operator resets it. The stopped stage is not started again, and the fault handling keeps its counts: a reserved verifier attempt is returned as today, and no failure is counted.
- Dispatch this card only from a base that carries card 432, which landed on the other build clone at `afbdb9c6`, so not before the clones merge. Until then the worker prompt forbids any edit to a frozen block.
- Nothing else in card 340's frozen block changes, and nothing in card 340 but the digest line and the new note.
- Card 407 changes how an open fix loop waits for its tail. It does not touch these two paths, because a stage in an open loop keeps its place. Leave its rules alone.

## Checks

- red: bash scripts/stalled-head-hands-over-contract-smoke.sh
- green: bash scripts/stalled-head-hands-over-contract-smoke.sh controls
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/run-worktree-state-symlink-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A stopped head hands over (P-20261219-fd56).** `lost_verdict` and `refused_start`: the counts are as the Constraints say, the tail is current after the fault, no second worker starts beside it, and after the reset it is verified, lands, and the queue goes on.
2. **A stopped tail leaves no pair.** `stopped_tail`: the record is gone and the next pair forms.
3. **Nothing else changes.** Check 2: a stage in no pair, and a stage in an open fix loop, on both paths.
4. **The amendment is the one named.** `owners`: card 340's block has the digest after, its card declares it and carries the note word for word, and the rest of the card is as it was. Check 3 exits 0 with all fourteen cases.
5. **Neighbours stay green.** Checks 4 to 19.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/stalled-head-hands-over-contract-smoke.sh`
- **Assertions digest:** `sha256:9c8ac3a0ca8b2f95c06142602a2e25c48a5ca43183fa0541ef5cbff8333352b9`
- **Oracle proof:** Red on `3230d68d`, the merge of `dev` at `e2eaacf0`, and again on `dev` at `5c2197ab`, which has every prerequisite but 442. First failing assertion: `lost_verdict: a verifier that ended without a verdict: the stopped head did not hand over: current stage '', 02-b in_progress`. `refused_start`, `stopped_tail` and `owners` are red as well; the two controls pass. All six cases pass on a disposable stand-in that adds one call to each path and carries the amendment. Sixteen altered stand-ins each turned their named case red. With the stand-in, card 340's `guard-after-fault` fails in its old form and passes as amended. Twenty-five neighbouring smokes, among them those of the last cards to change the tick, gave the same status on base and stand-in. The stand-in passes in the sandbox too. Card-test has not run on this text: on the draft at `e9cd1141` it matched every Check in the sandbox and all but Check 6 on the host, which ran out of ten minutes on a loaded machine and exited 0 when run alone. Logs are author scratch, not committed.
- **Residual risk:** The agents are stand-ins, and `refused_start` clears the head's verifier PID by hand to reach the second path. A stacked dependant was already handed over on these paths and is covered by `scripts/stacked-start-contract-smoke.sh` only. The stopped head's work stays in its run worktree, unpinned, as today.
- **Preparation receipt:** Harness card. Seats checked, the callers of the dispatch-fault halt closed over, collision with card 407 read, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

Retrying the stopped head, pinning its work, the halt itself, and the message it carries (card 440).

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair, for two calls, one amended assertion and slow whole-fire Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Run them in the foreground. Check 6 took 403 seconds alone on a loaded host, so give it a timeout above 600 seconds. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test other than the named amendment, or a change outside Scope fails acceptance.

## Family-specific notes

None. Repositories and agents are disposable stand-ins.
