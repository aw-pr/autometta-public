# Stage card 193: Record a panel member's lesson exposure at the moment its prompt is handed over

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/193-panel-lesson-receipts
- **Proposal:** P-20261125-24de
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 3
- **Dispatch:** serial
- **Depends on:** 192-lesson-receipts-core
- **Pairing rationale:** Sonnet adds one hand-over hook per panel member. Sol checks refusal, crash and read-only cases on the real panel path, as it did for 189.
- **Open decisions:** none
- **Cold read:** Codex (GPT) read-only, 26 November 2026; findings folded in.

## Surfacing concern

Stage 189 inferred panel delivery after the fact, from liveness, an artefact or exit 0. That counted a Codex member refused by `op-fetch` before exec and missed an SDK member that received the advice and then exited non-zero. On 26 November 2026 the operator approved this card as the second half of the 189 split. Delivery is recorded by a launcher step at hand-over, not inferred afterwards. Stage 192 landed (`8dbe2ad`) with panels writing no receipts and with the operator's amendment that an exposure means the admitted command reached hand-over. Its `scripts/lesson-receipts.sh handover` verb already does that for ordinary roles; this card uses the same verb for every panel member. A Codex cold read raised five material points, folded in: the worker joins a panel verdict only when a member reached hand-over, the frozen assertions pin member ids, the pre-consumption state and the FAIL synthesis, hand-over entry is observed directly in isolated read-only and dry-run fixtures, the verifier reconstructs the decisive real-path cases from 189's attempt-3 verdict, and the learning-log doc is corrected.

## Objective

Each panel member that was actually handed the advisory block has exactly its own exposure recorded, and no other member does.

## Inputs

- `scripts/spawn-verifier-panel.sh`
- `scripts/spawn-verifier.sh`
- `scripts/lesson-receipts.sh`
- `scripts/verify-sdk.py`
- `scripts/lesson-receipts-panel-smoke.sh`
- `docs/learning-log.md`
- `state/uat/189-lesson-outcome-receipts/`

## Deliverables

1. `scripts/spawn-verifier-panel.sh` runs every member's provider through `scripts/lesson-receipts.sh handover` inside the command `op-fetch` admits, keyed to that member (`<verifier dispatch>#<member id>`), extending the verb for a member id. A member refused before hand-over records nothing; a member that reaches hand-over keeps its exposure whatever happens after, with a null verdict until an independent verdict is consumed. Keep invoking the SDK member as `python3 <script>` and the Codex member as `codex` inside the admitted command; the frozen fixture substitutes providers at exactly those points.
2. `consume` joins the panel's consumed verdict to each member exposure and to the worker dispatch the panel verified (the same recorded-binding rule as 192), and each member's own `USED-LESSON:` lines to that member only. The worker joins a panel verdict only when at least one member reached hand-over; a synthesis with no member hand-over leaves the worker null, as `scripts/lesson-receipts-smoke.sh` expects. Repeat consumption changes nothing.
3. A read-only panel, a dry run and a preview never run the hand-over step.
4. `docs/learning-log.md`: replace the statement that panels write no receipts and ignore panel artefacts with the per-member hand-over behaviour.

## Acceptance criteria

1. Both seats run the frozen smoke `bash scripts/panel-receipts-contract-smoke.sh`, `bash scripts/lesson-receipts-smoke.sh` and `bash scripts/lesson-receipts-core-contract-smoke.sh`. In the frozen fixture the Opus member is refused before hand-over and records nothing, the Sonnet SDK member votes and reports use, and the Codex member reaches hand-over and exits 17 without a vote; before consumption exactly members 1 (Sonnet) and 2 (Codex) have exposures with null verdicts; the one-vote synthesis is FAIL; use is credited to Sonnet alone; both members and the verified worker take that FAIL; read-only and dry-run panels, the dry run on an isolated copy, never enter hand-over; and repeat consumption is a no-op. `scripts/lesson-receipts-panel-smoke.sh` asserts 192's no-receipt panels; update it to 193's behaviour, keeping its read-only and dry-run checks.
2. The independent verifier repeats the two decisive 189 attempt-3 cases through the real `scripts/spawn-verifier-panel.sh` and tick consumption, with the opposite family assignments to the frozen fixture: a Codex member refused before exec records nothing, and a Sonnet member that reaches hand-over and exits 17 keeps its exposure. Reconstruct them from `state/uat/189-lesson-outcome-receipts/attempt-3/verifier.json`; the archived attempt-2 drivers assume the provider is the first admitted argument and need adapting. Also check that a panel whose members are all refused leaves the worker null. A read-only panel and `AUTOMETTA_DRY_RUN=1 scripts/spawn-verifier.sh` on a panel stage leave `state/lesson-receipts/` byte for byte unchanged.
3. Ordinary worker and verifier receipts from 192 are unchanged: its frozen smoke stays green.

## Constraints

Keep prior frozen contracts unchanged. Receipt writes stay observational and never change dispatch, verdict or budget handling. Do not reorder panel delegation (P-20261126-fccc). Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/panel-receipts-contract-smoke.sh`
- **Assertions digest:** `sha256:6b2086cfa02c25c5d52962e669a68fc706e0200cde4f64a776950ebb74d55975`
- **Oracle proof:** On base `8dbe2ad` the read-only and dry-run assertions pass, as they must stay, and the first member assertion fails: the panel records no member exposures and the worker verdict stays null, which is 192's documented behaviour. No reference implementation was built; the fixture reuses 192's panel harness with a stub `op-fetch` that refuses before running anything, so a correct hand-over wrapper is the only way to produce member exposures.

## Out of scope

Anything 192 owns; panel quorum or verdict rules; the dry-run delegation order.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier. Preparation checkpoint about 300k.

## Recovery log

Attempt 1 started at 21:01:49 UTC on 26 November 2026 from `31fa3e94`. Worker PASS, independent verifier FAIL at 21:12:02 on the observational-receipt constraint; C1, C2 and C3 passed. The tick preserved `wip/193-panel-lesson-receipts-attempt-1` at `19cb84cdee141789c1b50e024db7ada3fe101711`. The card, frozen smoke, logs, envelope and verdict are checksummed in `state/uat/193-panel-lesson-receipts/attempt-1/`. The pair used 3,042,469 cache-inclusive tokens. Attempt 2 is a repair under the standing recovery policy, with acceptance, the frozen digest and the pairing unchanged, at the same per-pair spend basis.

## Re-brief for attempt 2

Apply the preserved change as a patch onto the dispatch base: `git diff 19cb84cd^ 19cb84cd | git apply`. Do not check out whole files from the preserved commit. Keep this card and the frozen smoke from the dispatch base. Everything the verdict checked passed; confine changes and new regressions to this defect, reproduce it red before the fix and green after it, and cite both outputs in the envelope.

**A member's hand-over can stop it reaching its provider.** The member wrapper runs the receipt `dispatch` verb before `exec`. That verb retries the ledger's directory lock for up to ten seconds, and the wrapper first waits up to ten seconds for the launch pid file (`scripts/lesson-receipts.sh:59-75`, the `locked` helper near lines 122-149). The panel counts both waits against its provider deadline and stops members still running (`scripts/spawn-verifier-panel.sh:100-109,288-318`). With `state/lesson-receipts/events.jsonl.lock` held from admission, a five-second panel whose three provider stubs pass at once stopped every member before its provider, synthesised FAIL with zero votes and charged no verifier usage. The unlocked control recorded three votes and charged 240 verifier tokens.

Make a member's hand-over a bounded local write that never waits on the ledger lock, the launch pid file or any other process before `exec`, and that still records the exposure. One way: take the lock without waiting, and otherwise leave a per-member hand-over record that the next locked write or `consume` merges idempotently. With the lock held, the panel must match the unlocked control: three votes, PASS and verifier usage charged. Once the lock is released and the verdict consumed, each member that reached hand-over has exactly its own exposure joined to that verdict. If the ordinary worker and verifier path shares the change, `scripts/lesson-receipts-core-contract-smoke.sh` and `scripts/lesson-receipts-smoke.sh` stay green and the worker still binds its pid as 192 requires.

Both seats run the three required smokes and `scripts/lesson-receipts-panel-smoke.sh` again. The independent verifier repeats the locked and unlocked panel pair from the attempt-1 verdict. Because the hand-over mechanics change, it also re-runs the two decisive 189 cases and the all-refused panel through the real panel path, and confirms that read-only and dry-run panels still leave `state/lesson-receipts/` byte for byte unchanged. `scripts/panel-run-tree-smoke.sh` needs `/bin/ps`, which the Codex verifier sandbox denies; if it cannot run, record that as an environment gap, not a product result.

Attempt 2 started at 21:24:30 UTC on 26 November 2026 from `2fc2b791`. Worker PASS, independent verifier FAIL at 21:35:55 on the same constraint; C1, C2 and C3 passed, and the held-lock case now matched the control. The tick preserved `wip/193-panel-lesson-receipts-attempt-2` at `67aae192584529c54250b2ec46e99d2cd78e58e6`, which contains attempt 1's work plus the repair. Archive checksummed in `state/uat/193-panel-lesson-receipts/attempt-2/`. The pair used 2,635,023 cache-inclusive tokens. The run reached its failure cap (3 of 3) and halted at 21:41:41. Attempt 3 is the final attempt; the operator approved it and clearing the cap on 26 November 2026. The lesson is `P-20261126-e4a4`.

## Re-brief for attempt 3

Apply the preserved change as a patch onto the dispatch base: `git diff 67aae192^ 67aae192 | git apply`. Do not check out whole files. Keep this card and the frozen smoke from the dispatch base. Confine changes and new regressions to this defect, reproduce it red before the fix and green after it, and cite both outputs in the envelope; an envelope without them is incomplete.

**Receipt work still runs between a member's launch and its exec.** Attempt 2's member branch runs `dispatch --nowait` before `exec`. The no-wait option covers only the lock: `dispatch` first reads `state.yaml` through `yq` with a 20-second timeout (`scripts/lesson-receipts.sh:59-81,283-286,333-341,365-369`). The panel's provider deadline starts as soon as the members are launched (`scripts/spawn-verifier-panel.sh:288-318`). Delaying only that `yq` call by nine seconds in a five-second panel stopped all three members before their providers. The synthesis went from a three-vote PASS to a zero-vote FAIL, and verifier usage became unknown.

The rule, which the verifier will test: between a member's launch and its provider exec, the hand-over uses shell builtins only. It writes one hand-over record for that member from values the launcher prepared before launching, then execs. It starts no subprocess, takes no lock, reads no state and waits for nothing. Preparing those values happens before the provider deadline starts and fails open: a failure leaves that member without a record and never fails or blocks its launch. Work that needs a subprocess (reading state, binding, deduplication and the locked ledger append) runs in the launcher after the panel artefact is written, and again idempotently in `consume` as a backstop. A read-only or dry-run panel writes no record. Ordinary worker and verifier hand-over stays as 192 left it (`P-20261126-aabd` tracks it), and 192's frozen smoke stays green.

With every receipt-path command delayed by nine seconds, and separately with the ledger lock held, a five-second panel matches the unlocked control: three votes, PASS and verifier usage charged. Once the delays end and the verdict is consumed, each member that reached hand-over has exactly its own exposure joined to that verdict. The frozen smoke still sees the two member exposures through `autometta lessons outcomes` before consumption.

Both seats run the three required smokes and `scripts/lesson-receipts-panel-smoke.sh` again. The independent verifier repeats attempt 2's delayed-`yq` and held-lock pairs, extends the delay to every receipt-path command it can intercept (`yq`, `python3`, the lock and the launch pid), and re-runs the two decisive 189 cases and the all-refused panel through the real panel path. It also confirms that read-only and dry-run panels leave `state/lesson-receipts/` byte for byte unchanged. `scripts/panel-run-tree-smoke.sh` remains an environment gap in the Codex seat if `/bin/ps` is denied.

## Dispatch envelope

Worker writes `state/envelopes/193-panel-lesson-receipts.json`. Verifier writes `state/verifiers/193-panel-lesson-receipts.json`.

## Final disposition

Attempt 3 started at 21:58:50 UTC on 26 November 2026 from `0e68709`. The worker reported PASS. Independent verification failed C1 at 22:21:56; C2 and C3 passed. The held-lock and delayed-`yq` cases now match the control, but three cases remain. A nine-second delay in the first receipt-directory `mkdir`, before the members launch, let the tick reap the verifier: the tick stamps `verifier_started_at` before the panel's own deadline starts. A nine-second delay in the post-synthesis conversion left the frozen smoke reading zero member exposures, because the synthesis is written before member records are converted. With the lock held and the pending-spill path blocked, the spill swallowed its I/O error and the caller deleted the hand-over record, losing six exposures. The tick preserved `wip/193-panel-lesson-receipts-attempt-3` at `c97ee69b06f72c7c4302a12586cbf11273c2d3c4`. Archives for all three attempts are under `state/uat/193-panel-lesson-receipts/`, with the attempt-3 verifier's replay drivers. The three pairs used 3,042,469, 2,635,023 and 4,700,714 cache-inclusive tokens. The stage is parked at its three-attempt cap.

Recommended next step: a re-card that states the non-interference rule as a bounded, testable rule, with an oracle that injects the delays. No receipt-path external command may run between the tick's verifier clock and a member's exec. Hand-over records must be readable before consumption without any post-synthesis work. A hand-over record is deleted only once it is in the ledger. Alternatively, the operator's timing-resilience variant gives each receipt step a small fail-open time bound instead. Lessons: `P-20261126-e4a4` and `P-20261126-aabd`.

## Retired contract test, 25 December 2026

Card 193 was parked after three failed attempts and never landed. The smoke passed on its last attempt, but verification failed. That attempt is preserved at `c97ee69b06f72c7c4302a12586cbf11273c2d3c4` on `refs/heads/wip/193-panel-lesson-receipts-attempt-3` in the operator's main checkout. Card 467 deleted `scripts/panel-receipts-contract-smoke.sh`.

The operator approved the retirement on 25 December 2026 by choosing "Cards + retire 193's (Recommended)", described as "Run cards 461, 465 and 466 as written, and add one small card that retires parked card 193's smoke the same way card 461 retires the smokes of parked cards 185 and 191."

`192-lesson-receipts-core` records receipts for ordinary workers and verifiers. `385-receipt-handover-never-waits` removed the waits from their hand-over. `scripts/lesson-receipts-panel-smoke.sh` checks that a panel launch, a read-only panel and a panel dry run write no receipts.

Nothing took over the rest. No panel member's exposure is recorded, no panel verdict is joined to a member or to the worker it verified, and a member's `USED-LESSON:` line is ignored.

To take this card up again, restore the test from `git show f0ee1f6e:scripts/panel-receipts-contract-smoke.sh`, which matches the digest above, or freeze a new test that injects the delays as the Final disposition recommends. Either way, `scripts/lesson-receipts-panel-smoke.sh` must change with it because it asserts the opposite.

Landed cards `198-verdict-failure-class`, `205-tier-checks`, `234-verifier-prompt-wording`, `268-lesson-lookup-and-ledger-guard` and `270-verifier-launch-hygiene` tell a verifier to run this smoke and confirm it still fails as it did on the base. A rerun of those criteria leaves it out.

The Test file and digest above describe the test as it was written.
