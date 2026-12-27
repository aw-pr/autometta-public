# Stage card 217: The fix loop and the referee close the gaps their verifiers found

## Metadata

- **Authored:** 2026-12-01
- **Draft credit:** Claude weekly-review drafting team under Claude Opus 5.5.
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/217-fix-loop-follow-ups
- **Proposal:** P-20261201-c669
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. Added a sibling card with a declared non-smoke test. Criterion 3 checks that the protected path set includes declarations from both revisions when a declaration moves or disappears.

## Surfacing concern

The verifiers of cards 201 and 202 recorded follow-ups that the weekly review of 1 December 2026 clustered into three approved items, merged into this card's proposal P-20261201-c669 and P-20261201-eab0, with P-20261130-7a0f and P-20261130-4f89 beside them. The operator approved all of them that day: "Yes approve those and the policy ones".

1. **A chat referee on an open loop closes it with an invalid reason** (P-20261201-c669, from `state/uat/202-referee/attempt-1/verifier.json`). `referee REPO STAGE chat` on a stage whose loop is open between fires is accepted, and the next fire takes `fix_loop_drive`'s referee branch (`scripts/tick.sh`, the `.referee_pid or .fix_loop.referee_next` test), which passes `referee_trigger` as the stop reason: the loop closes as `chat` while the referee is still running, counting a failure and an escalation, and `chat` is outside the `fix_loop.reason` enum of `schemas/state.yaml.json`, so `state.yaml` no longer validates. Reproduced at d1a8545 by this card's case `r-chat-open`.
2. **The loop's stop reason for a verifier that never reports is undocumented** (merged P-20261201-a345, from `state/verifiers/201-fix-loop.json`). A loop verifier killed for silence or for its wall clock, or one that reaches the raised verifier attempt cap with no artefact, closes the loop as `no-envelope` (`fix_loop_verifier_stopped ... none`). Card 201's decision 9 defines `no-envelope` for the fixer only, and `docs/tick-loop.md` says only "verification exhausts its retries without a report". This card keeps the reason and documents it; a new reason would change two schema enums and the escalations skill for no change in what the operator does next.
3. **Drive fires skip a stacked dependant's supervision** (merged P-20261201-942b, same verdict). While the loop's head is `verifier_failed`, `_process_repo_locked` returns straight after `fix_loop_drive`, so a stacked dependant's worker running beside the loop is not stopped at its wall clock for as long as the loop runs, up to ten rounds. Reproduced by `t-dependant-wallclock`: a dependant's worker started eleven months ago is still running after the fire.
4. **An opening class FAIL never reaches the referee** (P-20261201-eab0, from 202's attempt 1 verdict). `fix_loop_on_fail` calls `fix_loop_referee_handoff ... class` while the stage is still `in_progress`, so `pc_referee_locked` refuses ("stage must be verifier_failed") and the FAIL takes today's path. Card 201's decision 7 names an opening FAIL as a `class` trigger, and card 202 exists for first-verdict card and oracle FAILs. Reproduced by `t-opening-class`. Card 201's frozen case `e-class` pins the old path (see the open decision in Metadata).
5. **A tighten may change the test outside its frozen block** (merged P-20261201-7cf8). `tightened` in `scripts/lib/referee.py` compares only lines between the markers, and the digest covers the same span, so a tighten that adds `exit 0` above the block is accepted as keeping every assertion. Reproduced by `r-tighten-outside`.
6. **A missing ruling plus another fault reports `refused`, exit 3** (merged P-20261201-0d48, from `state/verifiers/202-referee.json`). `pc_referee_collect` checks the run worktree before `referee.py apply` looks for the ruling, so a referee that wrote no ruling and touched the worktree collects as `refused` with "run worktree differs", where card 202's Deliverable 1 says exit 1, status `failed`. Reproduced by `r-missing-first`.
7. **The referee prompt sends other subscribers to a schema they lack** (merged P-20261201-ec9f). `templates/referee-prompt.md` says "Use exactly the fields of `schemas/referee-ruling.json`", a repo-relative path that resolves only in this repo, and does not spell `criteria`, the proof keys or the amendment's readings, so a referee elsewhere guesses and an unknown key parks the loop. Reproduced by `p-ruling-keys`.
8. **A chat's `fix` never reads the quota** (P-20261130-7a0f). `pc_fixer_dispatch_gate` calls `quota_gate_role_dispatch`, which reads `AUTOMETTA_QUOTA_TICK_JSON`; only the tick's main fills it, so a Codex fixer started from a chat is always refused with "Codex quota reading unavailable", while the host reading admits (30 November, 10% weekly, two refusals on card 207). `pc_referee_dispatch` calls the same gate. Card 200's frozen test stubs the gate, so it never saw this. Reproduced by `q-fix-quota`.
9. **A marker literal outside any test blocks every repair** (P-20261130-4f89). Card 199's preserved `scripts/verify-sdk.py` held the contract BEGIN marker as a regex literal with no END; `frozen_blocks` in `scripts/lib/reassessment.py` raised "unterminated frozen block" on the preserved side, and a reviewed three-line repair had to go back to a worker. The fixer hands its commits to the same check. Reproduced by `f-marker-literal`.

## Objective

The fix loop and the referee behave as cards 201 and 202 describe them in the cases their verifiers found. A loop is ruled on only by its own hand-off and stops only for a reason in its closed set; an opening FAIL with a classed card, oracle or environment criterion goes to the referee from the tick; a drive fire still enforces a stacked dependant's wall clock; the referee's collect, its tighten check and its prompt hold in every subscriber; a chat's `fix` and `referee` see the same quota the tick sees; and reassessment refuses a frozen block only where a contract test can hold one.

Definitions this card fixes, so no seat has to infer them:

- **Loop triggers.** `class`, `dispute`, `no-progress` and `rounds-spent`, the triggers of card 201's hand-off. `chat` is not one.
- **Chat referee on an open loop.** `referee REPO STAGE chat` on a stage whose `fix_loop.state` is `open` refuses at dispatch: exit 3, status `refused`, no referee started, no stage property, file or round directory written. The loop's own hand-off is the only referee an open loop has; a chat waits for the loop to stop. A chat referee on a stage with no loop, or a closed one, is dispatched as today. No fire writes a `fix_loop.reason` outside card 201's closed set.
- **Verifier-side stop.** Inside an open loop, a verifier ended for silence or for its wall clock, or the raised verifier attempt cap reached with no artefact, stops the loop as `no-envelope`, as the code does today. No new stop reason.
- **Opening class FAIL.** A FAIL the tick reads on a stage with no `fix_loop` property, whose failed criteria all carry a `failure_class` and at least one of them is `oracle`, `card` or `environment`, on a card whose loop settings parse (card 201, decision 5). In the fire that reads it, the stage becomes `verifier_failed`, the loop opens with the card's settings (`fix_loop_opened`, the raised verifier attempt cap) and the referee is dispatched with trigger `class`, its spend counting against the loop's allowance. Nothing is counted and nothing is escalated while it runs, and the queue is held as for any open loop. Except for the environment-only case in the 20 December amendment, the loop follows card 202's Deliverable 14. A `park`, a refusal or a missing ruling stops the loop as `class`, counting once and escalating once. If the referee does not start (any refusal at dispatch, a gate included), the FAIL takes today's path and the stage keeps no `fix_loop` property and gains no loop event. A FAIL with a failed criterion that carries no class, and one on a card whose loop settings do not parse, take today's path, as card 201's frozen case `e-unclassified` holds.
- **Dependant supervision.** On a fire that drives an open loop (the head `verifier_failed`), a stacked dependant of the head that is `in_progress` on its snapshot with a live worker gets the two checks a current stage's live worker gets: the wall clock (`Worker wall-clock` plus half again, as active time) and, when `AUTOMETTA_SILENCE_KILL_SECONDS` is above 0, the silence limit. Past either, its process tree is ended and it is handled as the current-stage path handles that stall: `stalled`, its work preserved, one failure counted. A dependant whose worker has already exited is left as today and handled once the head leaves the loop, because nothing waits on it while the loop holds the queue. The fire still drives the loop as before, and the head's row is not changed by the dependant's handling.
- **Tighten.** A `tighten` ruling is refused unless, as well as today's rule, the lines of the replacement test outside its frozen blocks equal the old test's lines outside its frozen blocks, in order. Marker lines count as inside a block.
- **Missing ruling.** At collect, when the round directory holds no ruling file, the result is status `failed`, exit 1, whatever else differs (run worktree, stage row, dispatch record). The spend is accounted and `referee_pid` cleared as today. A ruling that exists is checked as today.
- **Ruling keys.** Every property name in `schemas/referee-ruling.json`, at every level. The prompt spells each one, says which kinds carry which, and does not refer the referee to `schemas/referee-ruling.json` or any other repo-relative path outside the subscriber's own tree and `state/`. The validator is unchanged.
- **Quota read for a chat.** A `fix` or `referee` dispatch outside the tick runs `quota_refresh_tick` once before its gate when `AUTOMETTA_QUOTA_TICK_JSON` is empty. Inside the tick, the reading the fire already holds is used and no second read starts. The gate's rules do not change.
- **Contract test, for reassessment.** A path matching `scripts/*-smoke.sh`, or a path named on a `Test file` line of a card the contract gate reads (`test_file_declarations` in `scripts/check-contract-test-gate.sh`: `stage-cards/*.md`, `docs/stages/*.md`, `examples/self-host/*.md`) in the revision being compared. When `validate_decision` compares a repair or fixer candidate with the preserved commit, it compares frozen blocks only in contract tests; in any other file the marker text is ordinary text. In a contract test an unterminated or ambiguous block is refused with a reason naming the path and the commit id of the revision it was found in.

## Inputs (read these in your own context)

- `scripts/tick.sh` (`fix_loop_on_fail`, `fix_loop_open`, `fix_loop_referee_handoff`, `fix_loop_stop`, `fix_loop_drive`, `fix_loop_verifier_stopped`, the drive branch of `_process_repo_locked` and its current-stage wall-clock and silence checks, `stacked_on_snapshot`, `stacked_active_dependant`)
- `scripts/phat-controller.sh` (`pc_referee_dispatch`, `pc_referee_collect`, `pc_referee_locked`, `pc_fixer_dispatch_gate`, `pc_fix_locked`)
- `scripts/lib/referee.py` (`apply`, `tightened` and the frozen-line helpers), `schemas/referee-ruling.json` (read only)
- `templates/referee-prompt.md`
- `scripts/quota-window.sh` (`quota_refresh_tick`, read only)
- `scripts/lib/reassessment.py` (`frozen_blocks`, `validate_decision`), `scripts/check-contract-test-gate.sh` (`test_file_declarations`, read only)
- `docs/tick-loop.md` ("Fix loop"), `docs/dispatch-contract.md` (the referee section), `MANUAL.md` (the `referee` row)
- `stage-cards/201-fix-loop.md` (decisions 5, 7, 9, 11 to 14) and `stage-cards/202-referee.md` (Deliverables 1, 6 and 14), read only
- `scripts/fix-loop-contract-smoke.sh` and `scripts/referee-contract-smoke.sh` (their fixtures are the frozen test's)
- `scripts/fix-loop-follow-ups-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

Worker changes are listed below. Paths are relative to repo root. Deliverables 1 to 6 are the referee, collection and validation group; 7 and 8 are the tick's fire path.

1. `scripts/phat-controller.sh`: Chat referee on an open loop, in the dispatch phase of `referee`.
2. `scripts/phat-controller.sh` (`pc_referee_collect`) and `scripts/lib/referee.py` (`apply`): Missing ruling.
3. `scripts/lib/referee.py`: Tighten.
4. `templates/referee-prompt.md`: Ruling keys.
5. `scripts/phat-controller.sh`: Quota read for a chat, for `fix` (`pc_fixer_dispatch_gate` or `pc_fix_locked`) and `referee` (`pc_referee_dispatch`).
6. `scripts/lib/reassessment.py`: Contract test, for reassessment, in `frozen_blocks` and its caller.
7. `scripts/tick.sh`: Opening class FAIL, in `fix_loop_on_fail` and whatever of `fix_loop_open` and the hand-off it needs.
8. `scripts/tick.sh`: Dependant supervision, in the drive branch of `_process_repo_locked`. No other part of the fire path changes.
9. Docs. `docs/tick-loop.md`, "Fix loop": the `no-envelope` item names the verifier-side stops (silence, wall clock, attempt cap without a report); the opening class path replaces "An opening verdict parked on `class` takes the ordinary failure path"; a chat cannot call the referee on a stage whose loop is open; a drive fire still enforces a stacked dependant's wall clock and silence limit. `docs/dispatch-contract.md`, the referee section, and `MANUAL.md`, the `referee` row: trigger `chat` is refused while the stage's loop is open.
10. `scripts/fix-loop-follow-ups-contract-smoke.sh`: the frozen test, authored by the orchestrator for inclusion with this card before dispatch. It is a deliverable because it must pass. The worker leaves it unchanged.

### Approved amendment before dispatch

Only in the separate batch clone, first verify the unchanged card 201 with `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/201-fix-loop.md`. Record its old digest (`sha256:d1464336e58aa0c707b79f1d90f4e0f9b335de6362f9f34ce11ac09e069f4bf2`) and passing original baseline. If the digest has moved, reconcile the diff before proceeding.

Operator decision, 1 December 2026: "Approve the isolated amendment". The orchestrator changes only 201's `case_e_class` in `scripts/fix-loop-contract-smoke.sh`. Use its existing mixed FAIL fixture. Within that case supply an offline referee stand-in that exits without a ruling and is counted separately from fixer calls. Assert that the first fire records exactly one class dispatch and opens the loop with no failure or escalation. After the referee exits, assert closure once as class, one failure, one escalation and zero fixer starts. Keep the unclassified and inside-loop cases intact. Record the amended e-class reading and new digest on card 201, record the old digest and approval in the isolated amendment commit message. Run the full amended 201 suite before implementation: require only e-class red for missing opening dispatch. Verify its new digest and inspect the two-file amendment diff. Keep that amendment on the batch clone's private line as a separate pre-dispatch change. Record the operator's decision and rerun 217 strict lint there before admission. A failed pre-dispatch check holds 217 and its dependant 218. Neither worker edits 201.

## Constraints

Card 201's loop rules are otherwise unchanged: the closed set of stop reasons and their order, counting, escalation, the queue slot, the round ceiling and the allowance. `schemas/state.yaml.json` and `schemas/attempt-ledger.json` do not change: no new stop reason, trigger or event. The referee's validator, ruling kinds, authority and flag rules are unchanged apart from Tighten and the order of Missing ruling. The quota gate's rules, thresholds and messages are unchanged; only the reading a chat's dispatch sees is filled. Ordinary worker and verifier spawns change by no byte of behaviour. The frozen tests of cards 199, 200, 200a, 202, 206 and 207 stay unedited and green, and card 201's stays green with only `e-class` re-pinned. Prose in British English with no em dashes and the repository vocabulary rules. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/fix-loop-follow-ups-contract-smoke.sh` and require exit 0. The referee cases cover chat admission on open and closed loops, missing-ruling precedence, tighten scope and subscriber prompt keys. Quota cases exercise fresh fixture readings for chat fix and referee. Reassessment cases distinguish marker literals from frozen contracts and require the broken revision in the refusal. The documentation case checks all verifier-side no-envelope stops. Tick cases exercise mixed, unclassified, refused and reverified opening verdicts, and stacked workers over their wall clock, silent within it or still within bounds. See the offline baseline below.
2. Both seats run the regressions and each exits 0, each in a temporary home with `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME` isolated and network access disabled: `bash scripts/fix-loop-contract-smoke.sh` (with `e-class` re-pinned), `bash scripts/referee-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/stacked-start-contract-smoke.sh`, `bash scripts/contract-check-fails-attempt-contract-smoke.sh`, `bash scripts/codex-card-quota-smoke.sh`, `bash scripts/quota-unknown-hold-smoke.sh`, `bash scripts/attempt-ledger-contract-smoke.sh`. Baseline: recorded under Contract test. The proposed amended 201 baseline is still pending.
3. Verifier judgement, from the Codex verifier seat. Baseline: not applicable. The verifier checks that the protected path set includes declarations in either compared revision, including a declaration absent from the candidate. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: the tick never passes `chat` to `pc_referee_locked`, and no path writes a `fix_loop.reason` outside card 201's closed set. (b) Run the frozen cases `t-opening-reverify` and `t-opening-refused` individually. Inspect their evidence on failure. (c) Reading the diff: a dispatch inside the tick starts no second quota read, and the dependant's silence check uses the same limit and helper as the current stage's. (d) The documents say what Deliverable 9 asks, and the diff edits no file outside Deliverables 1 to 10 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/fix-loop-follow-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:b72c7e2f8d251bb127bc9b8f7fabd1d4a01e277583d6abb03f5275486824a49c`
- **Oracle proof:** The additional sibling-declaration case passed on the base in an offline workspace-write seat. Offline on scratch base `9e5166a`, exit 1. First failure: `r-chat-open: (r-chat-open) a chat referee on a stage whose loop is open exited 0, not 3`. Green controls: `r-chat-closed`, `q-referee-quota`, `f-test-guarded`, `t-opening-unclassified` and `t-dependant-within`. The other fifteen cases are red (twenty total). Each case runs by name or group. No implementation or green reference was built. The new opening-dispatch cases require a post-change green run.
- **Regression baselines:** Prior baseline receipts record exit 0 for original fix-loop (14 cases), referee, fixer-role, reassessment, stacked-start, contract-check-fails-attempt and attempt-ledger. Their production scripts and regressions are unchanged from drafting base `d1a8545`. Fix-collect, codex-card-quota and quota-unknown-hold also exited 0 in this scratch seat. The original 201 receipt predates the proposed amendment.

## Out of scope

- A new stop reason for verifier-side exhaustion, and any schema change.
- A dependant whose worker has already exited during a loop; it is handled when the head leaves the loop, as today.
- Sending an unclassified FAIL to the referee.
- Letting a chat rule on a stage whose loop is open, or close a loop from a chat.
- A referee ruling that changes the test landing by rebase from the tick (the 202 verifier's last FOLLOW-UP), and `scripts/state-schema-smoke.sh` validating live state (P-20261201-b89f).
- The `fixer_round` candidate, `fix-collect`'s exit codes and the attempt cap route, which card 218 handles.

## Budget

- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 14M cache-inclusive tokens for one worker and verifier attempt: two bounded changes in `scripts/tick.sh`'s loop path, four in `scripts/phat-controller.sh` and the two Python helpers, a prompt template and three doc paragraphs; card 201, on the same file at a similar pairing, was planned at 16M.

## Dispatch envelope

Worker writes `state/envelopes/217-fix-loop-follow-ups.json`. Verifier writes `state/verifiers/217-fix-loop-follow-ups.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2, and says where the opening path opens the loop relative to the referee's dispatch. The verifier cites the outputs of criterion 3 (b).

## Family-specific notes

Astra works at medium effort. Sol verifies independently at high effort. Both Codex seats use workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The oracle uses temporary Git repositories and controller homes, stub agents and offline quota data. It needs no GUI or particular parent process.

## Recovery log

Attempt 1 is pinned at `df254452adebdfe7344ed088f83d8b502d1b843b`. Its independent verifier passed the 217 suite and implementation review. The sole failing regression was the parser expression in card 201's amended referee PID check. The orchestrator corrected that expression and refreshed the digest on the batch base. The acceptance criteria and model pairing still apply.

For attempt 2, start from the implementation delta of the preserved attempt. The worker can apply `state/uat/217-fix-loop-follow-ups/attempt-1/preserved-work.patch` from the worktree root after `git apply --check` on that patch. If context has moved, reconcile its individual hunks with the current dispatch base. Preserve later stages' edits and the corrected 201 test. Run the prescribed acceptance commands on the combined tree and report their results for a fresh independent verdict.

## Amendment, 20 December 2026

The operator approved the change for card 346. Previous assertion digest
`sha256:54cc2aa71c9fb37aa0bee5b566c84452ef14d3f51d153432f0fda450286c2847`. The current digest is recorded
under Contract test. The pre-amendment case passed on `b82c367f`.

The opening class FAIL still calls the referee. For a `reverify` ruling,
inspect the full verdict. The amended `t-opening-reverify` has an
environment failure on criterion 1 and an implementation failure on
criterion 2. The ruling cites only criterion 1. Require one fresh verifier
on the same candidate, a landing on PASS and no failure or escalation.

Card [346](346-environment-reverify.md) covers the original environment-only
input with its frozen `environment` case. Once 346 lands, that input
requires one attendance stop, the preserved decision and no automatic
second verifier. An explicit reassessment must still be able to arm that
candidate. This exception supersedes the automatic retry for that input
only. All other 217 cases retain their original assertions.
