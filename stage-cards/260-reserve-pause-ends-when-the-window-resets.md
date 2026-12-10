# Stage card 260: A reserve pause ends when its window is back outside the reserve

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/260-reserve-pause-ends-when-the-window-resets
- **Proposal:** P-20261127-f986
- **Capabilities:** orchestration
- **Depends on:** 259-limit-refusal-waits-for-the-reset
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. One small function, one call in the tick's pause gate and one branch in a controller verb; the care is in what must not clear, so worker effort is high and no frontier tier is needed.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 10 December 2026, pooled with cards 258 to 261; one material finding (what counts as proof that the window is outside the reserve) folded into Deliverable 1 and Constraints.

## Surfacing concern

When a family's usage window is inside the reserve, `quota_gate_family_dispatch` pauses the repo until the reset time the reading published at that moment, with the reason `quota reserve: <family> <window>[ for <model>]; resets at <ISO>`. Nothing looks at the window again until that clock time passes. If the window comes back outside the reserve sooner (the provider resets it early, the reading that caused the pause is corrected, or the operator lowers the reserve), the repo still sits out the rest of the pause, and `phat-controller.sh stale-halt` refuses to clear it because the pause has not elapsed. An attending chat can only wait.

## Objective

A quota-reserve pause ends in the tick turn that sees a fresh reading with the paused window outside the reserve, and `stale-halt` can end it on the same proof. Every other pause is left exactly as it is.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `quota_gate_family_dispatch`, `quota_gate_reading`, `quota_reserve_settings`, and the pause gate in `_process_repo_locked` (the block commented `Provider limit pause`, which calls `budget_pause_active`)
- `scripts/budget.sh`: `budget_pause_active`, `budget_pause_until`, `budget_write_atomic`, and the `operator_hold` handling
- `scripts/quota-window.sh`: `quota_refresh_tick` and `AUTOMETTA_QUOTA_TICK_JSON` (a JSON string)
- `scripts/phat-controller.sh`: the `stale-halt` verb (`pc_stale_halt`)
- `docs/tick-loop.md`: the paragraph on the Claude reserve that ends "The mandate template retains those settings."
- `skills/yolo/SKILL.md`: step 3 of "Before the operator leaves" and the Session holds section
- `scripts/quota-pause-clears-early-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/tick.sh`, new function `quota_pause_clear_if_reset <repo-root>`. It returns 0 after clearing `paused_until` and `paused_reason`, and non-zero having changed nothing otherwise. It clears only when all of these hold:
   - `paused_until` is in the future and `paused_reason` starts with `quota reserve: `.
   - The reason reads back to a family and a window by the grammar below.
   - The family's reading has status `known`. Use `AUTOMETTA_QUOTA_TICK_JSON` when the tick has filled it, and `quota_refresh_tick` when it is empty (the `stale-halt` verb runs as its own process).
   - The reserve that `quota_reserve_settings` resolves for this repo is above zero with action `hold`.
   - The reading lists the named window with a numeric utilisation. A window that is missing from the reading is not proof.
   - `quota_gate_reading`, given that reading, that reserve, the model and the named window, admits with the reason `outside reserve`.
   It logs one line containing `quota pause cleared early` and naming the repo, the family and the window when it clears.
2. `scripts/tick.sh`, `_process_repo_locked`: call the function immediately before the `budget_pause_active` check in the pause gate, so a cleared pause lets the same turn go on to dispatch. A non-zero return is not an error.
3. `scripts/phat-controller.sh`, `stale-halt`: when a pause is set, try the function first. A clear is an action (exit 0, journalled like the existing stale-pause clear). A reserve pause that stands and has not elapsed is still refused with exit 3.
4. `docs/tick-loop.md`: one or two sentences at the end of the Claude-reserve paragraph named in Inputs saying a reserve pause is cleared early when a fresh reading shows the window it names outside the reserve, and that refusal pauses are not.
5. `skills/yolo/SKILL.md`: say the same in the Session holds section, where it tells the chat how to take the restart time, so the chat knows dispatch can resume before the recorded time.

### Reason grammar

| Part | Rule |
| --- | --- |
| Prefix | The reason starts with exactly `quota reserve: ` (lower case, at position 0). Anything else: do nothing. |
| Tail | Drop everything from the first `; resets at ` onward. |
| Family | The text up to the first space. It must be `claude` or `codex`. |
| Model | If what remains contains ` for `, the text after the last ` for ` is the model id. Otherwise there is no model. |
| Window | What remains: `5-hour`, `Weekly`, `Weekly (Fable)` or whatever label the gate wrote. |
| Unreadable | An empty family or window, a family with no window, or an unknown family: do nothing, return non-zero. |

## Constraints

Path claims: `scripts/tick.sh`, `scripts/phat-controller.sh`, `docs/tick-loop.md`, `skills/yolo/SKILL.md`.

- Judge the window the reason names, with the model the reason names. Do not widen it to every window and do not narrow it by the mandate's `claude_window`. If another window is still inside the reserve, the gate that runs later in the same turn pauses on it again; that is the intended behaviour. Pass the label to `quota_gate_reading` as it stands: its own match (the label itself, or the label followed by ` (`, then the model filter) is the intended one, so a `Weekly` pause with no model is also held by a hot `Weekly (Fable)` window, and one with a model is held only by windows that model counts against.
- A pause whose reason is anything else is never touched: a provider refusal line, an operator pause, an empty reason.
- An unknown, stale, malformed or absent reading clears nothing.
- `quota_gate_reading` also says `outside reserve` when the named window is absent, when its utilisation is not a number, and under an `observe` action with the window outside. None of those is proof; the three conditions in Deliverable 1 come first. With the reserve off or not holding, the pause is left to elapse. The oracle's fixtures all use a holding reserve and a listed window, so these guards are judged from the code, not by a frozen case.
- The operator hold is not this function's business. A hold that the pause made `held` stays `held` with cause `pause` after an early clear, and `autometta release` remains the only way to lift it.
- Do not change `budget_pause_active`, the reason the gate writes, or what `stale-halt` does for an elapsed pause or a halt.
- Docs placement: in `docs/tick-loop.md`, do not insert text between "snapshot absent" and the words `stale` and `malformed` that follow it. `quota-unknown-hold-smoke.sh` reads that passage in a 400-character window and goes red if they are pushed apart.
- Keep the phrases card 259's oracle reads: the `**Provider-limit refusal.**` paragraph and the yolo passage between "A session that runs out altogether" and "With carry-over agreed:" keep what 259 put there.
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `escalations-and-yolo-guidance-contract-smoke.sh` reads the yolo skill and is one of them; its first failure ("233: 1: missing recovery log") must not change.

## Checks

- red: bash scripts/quota-pause-clears-early-contract-smoke.sh
- red/green after 259-limit-refusal-waits-for-the-reset: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/phat-controller-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/quota-window-smoke.sh
- green: bash scripts/session-window-smoke.sh
- green: bash scripts/model-window-smoke.sh
- green: bash scripts/quota-unknown-hold-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's ten cases are the whole of its coverage.
   - `clears_on_reset`: a pause the real gate wrote is cleared once the reading shows that window outside the reserve.
   - `stands_inside_reserve`: the same pause stands while the window is still inside.
   - `stands_on_unknown`: an absent, stale, malformed or failed reading clears nothing.
   - `window_matched`: the window and model in the reason decide, not another window of the same family; unreadable reasons stand.
   - `refusal_untouched`: a provider-refusal pause is never cleared, whatever the reading says.
   - `tick_proceeds`: a full tick turn clears the pause and dispatches the waiting card's worker in the same turn.
   - `hold_survives`: an operator hold held by the pause stays held after the early clear and still blocks new work until released.
   - `stale_halt_verb`: `stale-halt` clears a reserve pause on the same proof and exits 0; it still refuses a standing one, and a refusal pause, with exit 3.
   - `elapsed_unchanged`: an elapsed pause clears as it does today.
   - `docs`: both documents say, near the word reserve, that the pause is cleared early or ends early.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed, and runs `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` to confirm its first failure is unchanged from base. It reads deliverables 4 and 5 against the code and fails the stage on a statement the code contradicts. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/quota-pause-clears-early-contract-smoke.sh`
- **Assertions digest:** `sha256:23a96ca3a16a8e2fcb29482b0450165bc8b7f5d044c620e12d0d5bdaec0a59c7`
- **Oracle proof:** On dev `1e84430`, each case run alone: `clears_on_reset`, `stands_inside_reserve`, `stands_on_unknown`, `window_matched`, `refusal_untouched` and `hold_survives` exit 1 at "quota_pause_clear_if_reset is not defined in scripts/tick.sh", each after witness assertions that the real gate wrote the pause; `tick_proceeds` at "the same turn dispatches the card's worker: got [<empty>], want [01-first]"; `stale_halt_verb` at "outside the reserve stale-halt clears and exits 0: got [3], want [0]"; `docs` at "docs/tick-loop.md does not say a reserve pause is cleared early or ends early". `elapsed_unchanged` passes, as a regression guard should. Positive control: a stand-in implementation applied to a scratch copy passes all ten cases (re-run by the orchestrator on this digest), and the nine regression smokes in Checks stay green with it. Mutants of the stand-in: clearing without checking the reading fails `stands_on_unknown`; ignoring which window the reason names fails `window_matched`; clearing any future pause fails `refusal_untouched`; clearing the operator hold fails `hold_survives`; leaving the call out of the tick gate fails `tick_proceeds`.

## Out of scope

Holding one card instead of the repo (card 261). The pace gate and its pauses. The overnight schedule and drain overrides of the reserve are resolved by `quota_reserve_settings` as the gate resolves them and are not separately tested. Changing how long a reserve pause is set for in the first place. Clearing a provider-refusal pause early.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle runs on a fixture clock with fixture readings and switches live quota reads off; the full file takes about 30 seconds. The full-turn cases drive the real `_process_repo_locked` with the spawns, the network preflight and the state-branch commit stood in.
