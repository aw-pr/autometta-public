# Stage card 357: The tick cost smoke judges a same-run ratio

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/357-smoke-timing-is-a-same-run-ratio
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261220-a725
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a small change to test scaffolding. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 7f61cc7; no blocker; findings folded in at 9da7d7c3: the frozen test no longer plants on exact lines of `scripts/tick.sh`, the names it still needs are under Residual risk, the approval cites its ledger entry, and criterion 4 names its diff base and what the diff alone can show.
- **Path claims:** scripts/tick-cost-smoke.sh, stage-cards/105-the-cost-smoke-survives-its-own-commit.md, scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh

## Surfacing concern

`scripts/tick-cost-smoke.sh` (card 105) requires a six-repo tick to finish within 6.0 seconds. The figure dates from September. The tick has grown since, from about 4.1 to about 6 CPU seconds for this fixture, and the host is often loaded, so the smoke has been red on every baseline since 8 December.

The first plan was a ratio against the smoke's own pre-change arm. That is false on the base: the arm is a small model that runs only heartbeats and never took on the tick's growth, and the current tick was slower than it in every same-run measurement.

On 22 December 2026 the operator accepted a different reference: the same tick, in the same run, with build-check sharing switched off ("okay gow with your recomednations and can yuo please fix all the issues", in the ledger as the `recurred` entry of 2026-12-22T15:16:19Z on P-20261220-a725, which names it option A). Load and growth then fall on both sides, and what is left is what card 100 bought.

## Objective

`scripts/tick-cost-smoke.sh` passes when the shared tick costs at most 0.80 of the same tick timed in the same run with sharing off, and no fixed number of seconds decides it.

## Inputs (read these in your own context)

- `scripts/tick-cost-smoke.sh`, the whole file.
- `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh`, the frozen test.
- `scripts/tick.sh`: `refresh_heartbeat_build_check`, `run_heartbeat`, and the `mktemp` that sets `heartbeat_build_check_share` in `main`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick-cost-smoke.sh`, outside its frozen block only:
   - Remove `write_legacy_tick_fixture`. The `legacy` arm becomes a second copy of the checkout's own harness, with sharing off.
   - Switch sharing off without touching `scripts/tick.sh`. The tick shares through one file, made by `mktemp "${TMPDIR:-/tmp}/autometta-build-check.XXXXXX"`, and when that fails it carries on with one build check per subscriber. In the `legacy` arm only, put a `mktemp` first on `PATH` that fails for a template containing `autometta-build-check.` and otherwise runs `/usr/bin/mktemp` with the same arguments.
   - The build-check stub sleeps 5 seconds in both arms.
   - Set `budget_seconds` to 0.80 of `legacy_elapsed`, to two decimals, after both arms are timed. Remove `AUTOMETTA_TICK_COST_MAX_SECONDS`.
   - Keep the names `legacy_checks`, `candidate_checks`, `legacy_elapsed`, `candidate_elapsed`, `budget_seconds` and `within_budget`, which the frozen block reads. Say in one comment that "pre-change" in its messages now means the same tick with sharing off.
   - Correct the header comment. The result line reads `PASS tick cost: sharing off Xs (6 build checks), sharing on Ys (1 build check), limit Zs`.
2. `stage-cards/105-the-cost-smoke-survives-its-own-commit.md`: append the section under "Note for card 105" below, word for word. Change nothing else in it.

## Constraints

- Card 105's frozen block does not change by a byte, and its digest stays `sha256:957f60be8ea37be5b1f7ad96b588a01cd3dbee1a9d857efb84d52eba3454de23`. The block already takes both times and the limit from the lines above it. With the limit at 0.80 of the reference, its last assertion is the ratio, and the one before it fails only when the reference was not timed. This card authorises that change of what the smoke accepts, and nothing further.
- The reference is the checkout's own tick. No model of a tick, no pinned revision.
- No change to `scripts/tick.sh` or anything under `scripts/lib/`: other cards in this batch own them.
- Leave `docs/tick-loop.md` alone. Its sentence about the 6.0 second fixture budget describes a measurement of the time, and another card claims the file.

## Note for card 105

```markdown

## Note, 22 December 2026

Card 357 (P-20261220-a725). The operator agreed on 22 December 2026 to judge this smoke against the same tick, timed in the same run, with build-check sharing off. The frozen block and its digest are unchanged. The lines above it now time that reference in place of the pre-change model and set the limit to 0.80 of it, where it was a fixed 6.0 seconds. "Pre-change" in the block's messages means the tick with sharing off. The build-check stub sleeps five seconds, not one. `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh` holds the controls: a tick that has grown still passes, and one that shares nothing or saves nothing fails.
```

## Checks

- red: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh
- green: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh frozen-block
- green: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh sharing-lost
- green: bash scripts/tick-profile-smoke.sh
- green: bash scripts/installed-build-warning-smoke.sh

## Acceptance criteria

1. Both seats run `bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh` and it exits 0. It takes about five minutes and runs the smoke in private trees:
   - `frozen-block`: card 105's block has the digest above;
   - `grown-tick`: with four seconds added to every subscriber's heartbeat the smoke passes, and its result line gives the reference, the tick and a limit of 0.80 of the reference;
   - `sharing-lost`: with the share file refused to the tick it fails on the count of build checks;
   - `sharing-saves-nothing`: with one build check but no time saved it fails on the limit, whatever `AUTOMETTA_TICK_COST_MAX_SECONDS` says.
2. Both seats run `bash scripts/tick-cost-smoke.sh` and it exits 0. It is not under Checks because its colour on the base depends on the host's load.
3. Both seats run the remaining green Checks and each exits 0.
4. The verifier runs `git diff <dispatch_base_tip>`, using the SHA recorded as `dispatch_base_tip` on this stage in `state/state.yaml`, and confirms that only the two deliverables changed, apart from the harness's own records, that no line between the markers of `scripts/tick-cost-smoke.sh` changed, that both arms run the unmodified `scripts/tick.sh` with a five second stub, that the reference's `mktemp` refuses only the build-check template, and that card 105 gained the note word for word and nothing else.

These cases are the whole of the acceptance. Anything else goes in `additional_findings`, and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh`
- **Assertions digest:** `sha256:b8a2c15f2012f422783a12e8c8eb7790bd199f6827d107dfd3c7de88bea87451`
- **Oracle proof:** At base `9344718b07b5c3d18eb76f948e3a3d88c8acb15e` on the host the test exits 1 at `grown-tick: exit 1: FAIL: candidate tick exceeded the 6.0s budget`. The delay alone is 24 seconds, so this does not depend on the host. Run alone there, `sharing-saves-nothing` fails because the fixed limit still comes from the environment, and `frozen-block` and `sharing-lost` pass: they are controls. All four pass against a scratch stand-in, which changed no line of card 105's block. Ten faulty stand-ins each fail at their case: the fixed limit, the old model as the reference with a ratio, a limit of 0.90, a reference that shares too, swapped figures, a count that is not measured, that count with a tick that is not timed, a limit from the environment, a tick that is not timed, and an edited block. Receipts: `mut2.log` and `measure5.log`. They are author scratch, not committed.
- **Measurements:** On this host on 22 December, with the stub at five seconds: two runs of the stand-in with the load average at 216 and 146 gave ratios of 0.38 and 0.41, six runs at normal priority gave 0.29 to 0.32 with the load average falling from 76 to 16, and five under `taskpolicy -c utility` gave 0.30 to 0.41. The order of the arms was alternated and made no difference. Every reference counted six checks and every shared tick one. With the stub at three seconds six runs gave 0.42 to 0.75, the 0.75 when the load jumped between the arms, and at one second two runs gave 0.59. So the stub is five seconds: the longer the saved wait, the less the tick's own time moves the ratio. At 0.80 the shared tick may take over twice as long as measured before the smoke fails.
- **Residual risk:** The frozen test needs three names in `scripts/tick.sh`, which cards 350 and 360 to 363 change this week in another clone: `heartbeat.sh" --build-check-json`, `AUTOMETTA_BUILD_CHECK_JSON=` and the share file template `autometta-build-check.`. It edits no line of that file, so other changes do not disturb it. If a merge renames one, it fails with "setup: anchor moved, not a candidate fault". A burst of load that falls on the shared tick alone and adds about 18 seconds to it would still fail the smoke. The smoke now takes about 55 seconds, against about 20.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal done. The parent records the cold read and usage.

## Out of scope

- `scripts/session-start-escalations-smoke.sh`, whose one second limit (P-20261219-8baf, merged into this proposal) sits inside card 160's frozen block. There is no reference in that smoke to take a ratio against, so it needs an amendment of its own.
- Making the tick cheaper, or a limit on its absolute cost.
- `docs/tick-loop.md`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker and verifier pair. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run the Checks from the checkout root, one at a time. The colours describe the base; require exit 0 on the candidate. Record the revision, command, exit status and last line of each. The worker cites the red run before the change and the green run after it. Missing evidence fails.

## Family-specific notes

Everything runs offline in temporary directories and needs neither the process table nor a network. The amended smoke passed in a Codex `workspace-write` sandbox on this host. The claims keep off `scripts/tick.sh` and `scripts/lib/`, so this card may form a pipeline pair.

## Amendment, 25 December 2026

Card 466 records the operator, answering the carding chat's question at 2026-12-25T08:57Z, "Yes, amend (Recommended)". The question: "Card 466 repairs the tick-cost smoke by amending the 'sharing-lost' case in card 357's frozen test and pinning both arms to one repo at a time. May it make that amendment?"

The removal of the share file in card 391 made the `sharing-lost` case in `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh` fail. The amended case withholds the shared check from the candidate's heartbeats and still requires the smoke to fail on six checks where it expects one. The two arms now visit one subscriber at a time so the time saved by sharing remains visible without overlapping checks. The assertions digest changed from `sha256:20f0891b7be4825f26f8a053fb05a06ff4ed698dc599969f62e3a2ca088ec4f2` to `sha256:b8a2c15f2012f422783a12e8c8eb7790bd199f6827d107dfd3c7de88bea87451`. This amendment supersedes what card 357 says about the share file made by `mktemp` with the template `autometta-build-check.` in its Inputs, Deliverable 1, criterion 1, criterion 4 and Residual risk.
