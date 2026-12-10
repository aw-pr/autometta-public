# Stage card 261: A quota hold holds the card, not the repo

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/261-quota-hold-holds-the-card
- **Proposal:** P-20261127-79c7
- **Capabilities:** orchestration
- **Depends on:** 259-limit-refusal-waits-for-the-reset, 260-reserve-pause-ends-when-the-window-resets
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. The change sits in the tick's dispatch path, where a side effect in the wrong place pauses a repo, so worker effort is high. The cases are exact and the diff is small, so no frontier tier is needed.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 10 December 2026, pooled with cards 258 to 261; two material findings (the missing `jsonschema` module and a candidate with a dispatch fault) folded into Deliverable 1, Constraints and Family-specific notes.

## Surfacing concern

With nothing in flight, the tick picks the first dispatchable pending card and asks the quota gate about it. If the gate refuses on a provider-window reserve, the whole repo is paused to that window's reset, even when the next card in the queue names no seat in that family and could start now. On a mixed queue one Claude-seated card at the front stops Codex-only work behind it for up to five hours. The operator comes back to a queue that did nothing, and an attending chat has no sanctioned way to step past the held card.

## Objective

When the quota gate refuses the first dispatchable pending card and nothing is in flight, the tick starts the first later pending card that the selection rules allow and the gate admits. The held card stays pending and keeps its place. The repo is paused only when no allowed card is admissible, as today.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `dispatch_pending_stage_if_available`, `select_next_dispatchable_stage`, `quota_gate_role_dispatch`, `quota_gate_stage_family`, `quota_gate_family_dispatch` (where the pause and the `quota_data_holds` record are written)
- `scripts/budget.sh`: `budget_pause_until` and the `operator_hold` handling (`operator_hold_dispatch_gate`)
- `docs/tick-loop.md`: the reserve text between "Claude retains the provider-window reserve." and "The reserve can carry a schedule"
- `skills/yolo/SKILL.md`: the Session holds section
- `skills/autometta-run-design/SKILL.md`: section 3, Gates
- `scripts/quota-hold-next-card-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/tick.sh`, `dispatch_pending_stage_if_available`: after the first dispatchable pending stage is chosen, and before anything is written for it, ask the quota gate about it without side effects. The rule, in order:
   - The gate admits it: dispatch it, exactly as today.
   - The gate refuses it: take the other pending stages that `select_next_dispatchable_stage`'s rules would allow (dependencies met, gate met), in queue order, and ask the gate about each the same way. Dispatch the first one admitted, and log one line containing `quota hold` that names the held stage and the stage dispatched in its place.
   - A candidate with no card file or an invalid stage id is skipped, not dispatched and not treated as held.
   - Whatever stage is chosen then goes through the rest of the dispatch path unchanged. A budget, route or worktree fault found there belongs to that stage and is handled as today; the tick does not go back and try another card in the same turn.
   - None is admitted: run the real gate on the first stage, so the repo pause, the reason and any unknown-reading hold are written exactly as today.
2. A side-effect-free way to ask the gate. Asking must not write `paused_until` or `paused_reason`, must not add to `quota_data_holds`, must not change any stage's status or queue position, and must not cut a run worktree. The real gate still runs on the stage that is finally dispatched.
3. `docs/tick-loop.md`: in the reserve text named in Inputs, say that a reserve hold holds the card, not the repo, and when the repo is still paused.
4. `skills/yolo/SKILL.md`, Session holds: say the same, so an attending chat reading a held card with no repo pause knows it is expected.
5. `skills/autometta-run-design/SKILL.md`, section 3: one sentence saying queue order alone is not an ordering guarantee and a card that must follow another declares `Depends on`. Section 4's description of `serial` (worker N+1 dispatches after stage N lands) gets the matching qualification: a later card can start first while an earlier one is held by quota.

### What triggers the step past

| First card refused because | Step past to a later admissible card? |
| --- | --- |
| A provider-window reserve (the case that pauses the repo today) | Yes. Frozen by the oracle. |
| Any other quota-gate refusal of that card: the pace gate, the Codex admission cutoff, an unknown, stale or malformed reading | Yes, by the same rule. Not frozen; the verifier reads the code for it and does not build fixtures. |
| Something that is not the quota gate: an operator hold that is `held`, a schedule stop, a budget halt, the repo pause itself | No. Those behave as today. |

## Constraints

Path claims: `scripts/tick.sh`, `docs/tick-loop.md`, `skills/yolo/SKILL.md`, `skills/autometta-run-design/SKILL.md`.

- `select_next_dispatchable_stage` called as it is today still prints one stage id, the same one as before. If it gains a list mode, the default is unchanged.
- The held stage is not demoted. Once the gate admits it again it starts ahead of any later card that has not started.
- A later card is a candidate only if the selection rules already allow it. A card whose `Depends on` names the held card, or any unfinished stage, is never started by this change.
- This applies only where a new card is chosen with nothing in flight (`current_stage` null), including the same call made after a landing in the same turn. The pipeline-pair tail, the stacked-start tail and verifier dispatch call the gate as they do today. A verifier refused by the reserve is still held as today.
- An armed operator hold (`--on-next-pause`) is not a pause and does not stop the step past. When nothing is admissible and the repo pauses on the 5-hour window, the armed hold becomes `held` as today.
- Keep what cards 259 and 260 put in `docs/tick-loop.md` and `skills/yolo/SKILL.md`; their oracles are Checks here.
- Docs placement: in `docs/tick-loop.md`, do not insert text between "snapshot absent" and the words `stale` and `malformed` that follow it (`quota-unknown-hold-smoke.sh` reads that passage in a 400-character window).
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `escalations-and-yolo-guidance-contract-smoke.sh` reads the yolo skill and is one of them; its first failure ("233: 1: missing recovery log") must not change. `dependency-graph-smoke.sh` (no `jsonschema` module on this host) and `landing-dispatch-smoke.sh` ("missing log line: worker 02-next") are red on the base too and are not Checks; the verifier confirms their first failures are unchanged.

## Checks

- red: bash scripts/quota-hold-next-card-contract-smoke.sh
- red/green after 259-limit-refusal-waits-for-the-reset: bash scripts/limit-refusal-reset-contract-smoke.sh
- red/green after 260-reserve-pause-ends-when-the-window-resets: bash scripts/quota-pause-clears-early-contract-smoke.sh
- green: bash scripts/quota-window-smoke.sh
- green: bash scripts/session-window-smoke.sh
- green: bash scripts/model-window-smoke.sh
- green: bash scripts/quota-unknown-hold-smoke.sh
- green: bash scripts/codex-card-quota-smoke.sh
- green: bash scripts/quota-pace-smoke.sh
- green: bash scripts/reserve-default-smoke.sh
- green: bash scripts/reserve-schedule-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/gate-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's nine cases are the whole of its coverage.
   - `next_card_runs`: with the first card held by the Claude 5-hour reserve, a later Codex-only card starts in the same turn; the held card stays pending, the repo is not paused and the log has a `quota hold` line.
   - `all_held_pauses`: when every allowed card is refused, the repo pauses with the reserve reason, as today.
   - `no_probe_side_effects`: asking about cards that are then passed over leaves no pause, no status change and no run worktree for them.
   - `dependency_respected`: a later card that depends on an unfinished stage is not started.
   - `order_restored`: once the window is back outside the reserve, the held card starts before a later card that has not started.
   - `verifier_hold_unchanged`: a verifier refused by the reserve is held as today.
   - `armed_hold`: an armed operator hold does not stop the step past, and becomes held when the repo does pause.
   - `selector_contract`: `select_next_dispatchable_stage` still prints the first dispatchable stage, held or not.
   - `docs`: the tick-loop reserve text and the yolo skill say a hold `holds the card`; the run-design skill has one sentence naming queue order and `Depends on`.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed, that the pipeline-pair and stacked-start tails and verifier dispatch do not call the new step-past code, and that the second row of the trigger table holds by reading the code. It runs `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh`, `bash scripts/dependency-graph-smoke.sh` and `bash scripts/landing-dispatch-smoke.sh` to confirm each first failure is unchanged from base. It reads deliverables 3 to 5 against the code and fails the stage on a statement the code contradicts. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/quota-hold-next-card-contract-smoke.sh`
- **Assertions digest:** `sha256:f91157e1266e99b2bf19bad0037df4715dbcc617af89e050f7066ea41c4cead2`
- **Oracle proof:** On dev `1e84430`, each case run alone: `next_card_runs` exits 1 at "the admissible later card's worker was spawned: got [<empty>], want [03-codex-admissible]" (the tick log shows the repo paused to the fixture reset); `no_probe_side_effects` at "the admissible third card was dispatched: got [<empty>]"; `armed_hold` at "an armed hold does not stop the admissible card: got [<empty>]"; `docs` at "docs/tick-loop.md reserve text: missing [holds the card]". `all_held_pauses`, `dependency_respected`, `order_restored`, `verifier_hold_unchanged` and `selector_contract` pass, as regression guards should. Positive control: a stand-in implementation of about forty lines applied to a scratch clone passes all nine cases (re-run by the orchestrator on this digest), and the Checks' regression smokes stay green with it. Mutants of the stand-in: a probe that writes the pause fails `next_card_runs` and `no_probe_side_effects`; ignoring a candidate's dependencies fails `dependency_respected`; demoting the held card fails `order_restored`; writing no pause when nothing is admissible fails `all_held_pauses`; a selector that skips held cards fails `selector_contract`.

## Out of scope

Stepping past a card that is refused by anything other than the quota gate. Changing which windows or seats the gate checks. Holding a card across turns in state (the hold is worked out afresh each turn; nothing new is stored). The pipeline-pair and stacked-start tails. The pace gate's own record file, which a side-effect-free ask may still refresh. Reordering the queue.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle runs real tick turns against a throwaway git repository with fixture quota snapshots on a fixed clock; only the two spawn functions, the network preflight, the tmux viewer and the state-branch commit are stood in. The full file takes about 45 seconds. `gate-smoke.sh` needs a git checkout, which every run worktree is. The host's Python has no `jsonschema` module: that makes `dependency-graph-smoke.sh` red on the base, but the oracle's `dependency_respected` case does not need it and is green on the base on this host, control included. The unknown-reading half of Deliverable 2 (`quota_data_holds`) has no frozen case; the verifier judges it from the code.
