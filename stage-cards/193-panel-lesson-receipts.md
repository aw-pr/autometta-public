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
- **Recovery attempt:** 2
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

## Dispatch envelope

Worker writes `state/envelopes/193-panel-lesson-receipts.json`. Verifier writes `state/verifiers/193-panel-lesson-receipts.json`.
