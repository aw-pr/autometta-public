# Stage card 219: The budget file enforces what it says, one UTC day at a time

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/219-honest-budget-limits
- **Proposal:** P-20261127-4a92
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. Added failed reset cases for a halted budget and a running budget at its cap.

## Surfacing concern

Three limits read as live to an operator arming or relaxing a run, and none of them is (P-20261127-4a92, recorded 27 November 2026):

- **The wall-clock cap cannot trip.** `wall_clock_elapsed_seconds` is compared with `wall_clock_cap_seconds` (`scripts/budget.sh`, `budget_check_caps`, `budget_spend_caps_blown`, `budget_ensure_window`, `budget_reset_halt`) and reset to zero, but nothing ever adds to it. Worse, jq reads `null >= null` as true, so on 1 December 2026 at d1a8545 a budget file without the two fields halts at once on `wall-clock-cap`: `budget_check_caps` returns 1 with `wall-clock-cap` as the only hit. `scripts/subscribe-repo.sh` seeds a 3,600-second cap that has never meant anything.
- **The mandate's `escalation.attempt_cap` is read by no script.** `scripts/phat-controller.sh` reads only `same_remediation_without_progress_cap` and `repos` from the `escalation` block; the stage's attempts are governed by the card's Recovery attempts and the state's `verifier_attempt_cap`. `docs/tick-loop.md` still says "the verbs read the attempt cap".
- **The budget window is daily only for a repo that halted.** `budget_ensure_window` zeroes the token and tick counters at the UTC day boundary only for a budget that is halted or at a cap; a healthy repo's counters run on across days. emergence-lab stood at 123M of a 150M cap on 27 November 2026 with no recent halt, and a busy repo reaches a 2,000 tick cap in about a week. Nothing in the docs says which window an operator is reading.

Merged into it, P-20261118-4955 (mcp-hub, 18 November 2026): mcp-hub halted on `token-cap` with 4,103,503 tokens recorded against a 650,000 cap, and the next window reset cleared it. How and when the cap came back below the spend is not established (the run's escalation is no longer on disk). What is established is that a cap restored (a drain ending or expiring) or lowered by hand below spend already recorded is reported by nothing until it surfaces as a halt, and a paused repo does not reach the cap check until its pause ends, hours later.

The operator decided on 1 December 2026 ("Yes approve those and the policy ones"), choosing "Remove dead limits, daily window": delete the wall-clock cap from budget handling, schema, template and docs; drop the mandate's `escalation.attempt_cap`; reset every repo's token and tick counters at the UTC day boundary; report an overrun at once in a log line and the status and picture output; and say plainly in `docs/tick-loop.md` what the budget window is. The budget file stays the only safety: no hard stop is weakened.

## Objective

Every limit in `state/budget.json` and the mandate either binds or is gone; every repo's token and tick counters cover exactly one UTC day; and an operator learns that the window's spend is already over a cap the moment the cap that binds drops below it, from the tick log, `autometta status` and the picture, while the existing gates still halt exactly where they do today.

Definitions this card fixes, so no seat has to infer them:

- **Budget window.** The UTC calendar day named by `window_started_at`. `tokens_spent`, `clock_ticks_used` and `idle_ticks_used` count only the current window. Tokens count in the window in which the tick charges them (when it reaps the dispatch), whenever the dispatch started. `lifetime_tokens_spent`, `breaches`, `dispatch_charges`, the caps, `paused_until` and `paused_reason` belong to no window and are never reset by it.
- **Window reset.** `budget_ensure_window`, when `window_started_at` is not today (UTC) or is absent: for every budget, `tokens_spent`, `clock_ticks_used` and `idle_ticks_used` become 0 and `window_started_at` becomes today. A budget that is halted or at any cap is also handled exactly as today: its breach record is written first (`cleared_by: window-reset`), `consecutive_failures` becomes 0 and the halt fields are cleared. A healthy budget keeps `consecutive_failures`, and no breach record is written for it. The reset removes `wall_clock_cap_seconds`, `wall_clock_elapsed_seconds` and `overrun_reported` when present. The reset is one budget write that passes the date to jq as `--arg today`, and any failure leaves the file byte for byte unchanged (card 167's frozen `ensure-window` case fails exactly that write). Within the window the function writes nothing.
- **Wall-clock cap removed.** No code compares, resets, records or seeds `wall_clock_cap_seconds` or `wall_clock_elapsed_seconds`, and `wall-clock-cap` is no longer a cap name, a halt reason or a breach reason. A budget with neither field does not halt. A live file that still carries them is ignored until its next window reset removes them; nothing else migrates it. Breach records written from now on carry neither field; older records are left as they are. `--reset-tokens` resets `tokens_spent` only.
- **Mandate attempt cap removed.** The template's `escalation.attempt_cap` line and its comment go. A mandate that still carries the key is read as before, with that key ignored, as the mandate already treats retired keys.
- **Overrun.** A budget that is not halted whose `tokens_spent` is at or above the token cap that binds now (`budget_effective_token_cap`), or whose `clock_ticks_used` is at or above `clock_tick_cap`. It is computed from the file and the cap resolution alone, with no stored state. A halted budget shows its halt, not an overrun.
- **Overrun report.** One shared helper in `scripts/budget.sh` describes an overrun, naming for each cap over: the cap name (`token-cap` or `tick-cap`), the window's spend and the cap that binds, and for the token cap the rule that resolved it (`drain`, `repo`, `host-default` or `floor`, as `budget_cap_source` prints it). Three surfaces use it:
  1. **Tick log.** In each repo's turn, after the window reset and before the pause check (so a paused repo reports too), the tick logs one line beginning `budget overrun:` that names the repo path and the description, and says the repo halts at its next budget check and its counters reset at the next UTC day. The line is logged once per distinct overrun: the tick records the cap names and binding values it reported in `overrun_reported` in the budget file and logs again when those change. A tick that observes the cap back above spend ends that overrun, so restoring the same lower cap reports a new one. The window reset clears the record.
  2. **`autometta status`.** Under the repo's row, an indented line beginning `budget overrun:` with the same description.
  3. **The picture.** `phat-controller.sh picture` adds a signal `{stage_id: null, signal: "budget_overrun", detail: <the description>}`.
  Status and picture resolve the cap with `--read-only`: they never retire an expired drain and never write the budget file. The report never halts, unhalts, pauses or refuses anything; the halt follows from `budget_check_caps` and `budget_gate_dispatch` exactly where it does today.

## Inputs (read these in your own context)

- `scripts/budget.sh` (`budget_check_caps`, `budget_spend_caps_blown`, `budget_should_log_halt` as the dedupe precedent, `budget_ensure_window`, `budget_record_breach`, `budget_halt`, `budget_reset_halt`, `budget_effective_token_cap`, `budget_cap_source`, `budget_drain_active`)
- `scripts/tick.sh` (the per-repo sequence from `budget_ensure_window "$repo_root"` to the `budget_check_caps` case, about lines 5095 to 5145, and the `reset_halts_mode` comment)
- `scripts/status.sh` (`print_repo`)
- `scripts/phat-controller.sh` (`pc_picture_for_repo`)
- `scripts/requeue-stage.sh` (the spend-cap refusal, about lines 280 to 292)
- `scripts/subscribe-repo.sh` (the seeded budget heredoc)
- `scripts/lib/run_history.py` (`CAPS`)
- `schemas/budget.json`
- `templates/phat-controller-mandate.yaml.tpl` (the `escalation` block)
- `docs/tick-loop.md` (step 3 of section (a); section (c); the "mandate file stays" paragraph)
- `docs/dispatch-contract.md` ("Canonical `halt_reason` values", "Budget window auto-reset", the token-accounting failure mode)
- `MANUAL.md` (the `autometta tick` row, "Budget and halts", the reset-halt example)
- `skills/yolo/SKILL.md` and `skills/watch-the-watchers/SKILL.md` (their halt tables)
- `scripts/budget-fail-closed-smoke.sh` (card 167's frozen `ensure-window` case, read only)
- `scripts/honest-budget-limits-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/budget.sh`: the wall-clock cap removed from `budget_check_caps` (and its return-code comment), `budget_spend_caps_blown`, `budget_ensure_window`, `budget_record_breach`, `budget_halt`'s cap list and `budget_reset_halt`; `budget_ensure_window` implements the Window reset as defined; one overrun helper as defined under Overrun report, taking `--read-only` for the status and picture callers.
2. `scripts/tick.sh`: the tick-log overrun report in the per-repo sequence, placed and deduplicated as defined; the `reset_halts_mode` comment no longer names wall-clock spend.
3. `scripts/status.sh`: the `budget overrun:` line under the repo's row.
4. `scripts/phat-controller.sh`: the `budget_overrun` signal in `pc_picture_for_repo`.
5. `scripts/requeue-stage.sh`: the spend-cap refusal prints tokens and ticks only and no longer mentions a wall-clock breach.
6. `scripts/subscribe-repo.sh`: the seeded budget has neither wall-clock field.
7. `scripts/lib/run_history.py`: `CAPS` no longer lists `wall-clock-cap`.
8. `schemas/budget.json`: the two wall-clock properties leave `required`, `properties` and the breach item; `overrun_reported` is described; `window_started_at`, `halt_reason`, `idle_ticks_used` and the top-level description say what the window and the caps now are.
9. `templates/phat-controller-mandate.yaml.tpl`: no `attempt_cap` under `escalation`; `same_remediation_without_progress_cap` stays.
10. `docs/tick-loop.md`: step 3 and section (c) name only the caps that bind; a paragraph beginning `**The budget window.**` in section (c) says what the window is (one UTC day, which counters it covers and which survive it, when a dispatch's tokens count, that every repo resets at the boundary and a halted one also has its failures cleared and its breach recorded) and how an overrun is reported; the "Clearing a halt", "What a cap can and cannot promise" and "Breach retention" paragraphs and the mandate paragraph agree with this card.
11. `docs/dispatch-contract.md`: the `halt_reason` list loses `wall-clock-cap` (and the count of cap strings follows), "Budget window auto-reset" describes the daily reset of every repo, and the token-accounting failure mode names the tick cap as the remaining backstop.
12. `MANUAL.md`: the `autometta tick` row, the halt list and the reset-halt example agree with this card.
13. `skills/yolo/SKILL.md` and `skills/watch-the-watchers/SKILL.md`: their halt tables no longer name `wall-clock-cap`, and say that the counters reset at every UTC day.
14. `scripts/honest-budget-limits-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

The hard stops are unchanged: `token-cap`, `tick-cap`, `idle-tick-cap` and `failure-cap` halt at the same values and at the same two points as today (`budget_check_caps` at the top of the repo's turn and `budget_gate_dispatch` before every worker, verifier and fixer spawn), and no gate call site moves or is removed. The overrun report only reports. The cap resolution order, the drain, `AUTOMETTA_TOKEN_CAP_FLOOR` and `AUTOMETTA_DRAIN_LIFT_CAP` do not change. Card 167's frozen contract (`scripts/budget-fail-closed-smoke.sh`) stays green and unedited. The regressions in criterion 2 pass without edits; their fixtures still carry the wall-clock fields and those are ignored. Status and picture stay read-only. Dated records are not edited: `docs/lessons.md`, `docs/incidents/`, `docs/plans/`, `docs/reviews/`, `docs/runs/`, `docs/proposals/`, `docs/experiments/`, `stage-cards/` and `memory/`. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/honest-budget-limits-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at 9e5166a, with seven of eight cases failing for the card's reason (the first is `FAIL: 219-honest-budget-limits: no-wall-clock-cap budget without the fields: got [1 wall-clock-cap], want [0 ]`) and `hard-stops-kept` green on the base, holding what must not move. The test asserts, against a temporary `AUTOMETTA_HOME`, a fixture subscriber and fixture budgets, with the real `scripts/budget.sh`, `bin/autometta status`, `bin/autometta phat-controller picture` and `scripts/tick.sh` (only ever on an empty queue): (no-wall-clock-cap) a budget without the wall-clock fields, and a legacy one whose elapsed is twice its old cap, neither halts nor counts as a blown spend cap; (wall-clock-gone) a token-cap breach record and a `--reset-tokens` reset write no wall-clock field, the budget `subscribe-repo.sh` seeds (read from its heredoc, not by running it) has none and does not halt, and the code, schema and documents listed in Deliverables 2, 5 to 8 and 10 to 13 no longer name `wall-clock-cap`, `wall_clock_cap_seconds` or `wall_clock_elapsed_seconds` (and `scripts/budget.sh` no longer names `wall-clock-cap`); (daily-window) a healthy budget from an old window has its three counters zeroed, keeps its failures, lifetime spend, receipts and cap, records no breach and loses the legacy fields, a halted one is reset as today with its breach kept, and a same-day call leaves the file unchanged; (hard-stops-kept) token, tick, idle and failure caps still halt through the gate, `--reset-halt` keeps a spend halt latched, and a real tick still halts an unpaused overrun on `token-cap`; (overrun-shown) `autometta status` prints `budget overrun:` with 4103503 and 650000 and the picture carries `budget_overrun` naming `token-cap` and both figures, a tick-cap overrun is shown too, a healthy budget, a halted one and one under an active drain show none, an expired drain neither hides the overrun nor is retired, and neither command writes the budget; (overrun-tick-log) a paused overrun repo logs one `budget overrun:` line naming the repo, `token-cap` and both figures, the next tick logs none, the repo stays paused and unhalted, a lowered cap logs again, lifting and restoring the same cap starts a new report, and after a window reset a new overrun logs again; (mandate-attempt-cap) the template sets no `attempt_cap` and keeps `same_remediation_without_progress_cap: 2`, and `docs/tick-loop.md` no longer says the verbs read the attempt cap; (window-documented) `docs/tick-loop.md` has the `**The budget window.**` paragraph naming UTC, `tokens_spent`, `clock_ticks_used` and `consecutive_failures`, and `docs/dispatch-contract.md` no longer says a healthy budget is only re-stamped. The rest of Deliverables 10 to 13 is judged under criterion 3. The red run stops on the first failure. Run each named case to reproduce the full baseline.
2. Both seats run each listed regression offline and require exit 0. For each command, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME` so legacy smokes can select their own fixture, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Keep `TMPDIR` outside the checkout because the contract-check regression copies the tree. Run `bash scripts/budget-cap-smoke.sh`, `bash scripts/cap-resolution-smoke.sh`, `bash scripts/budget-fail-closed-smoke.sh`, `bash scripts/idle-tick-smoke.sh`, `bash scripts/contract-check-fails-attempt-contract-smoke.sh`, `bash scripts/auto-retry-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/run-history-smoke.sh`, `bash scripts/requeue-reset-smoke.sh`, `bash scripts/status-loop-smoke.sh`. Baseline at 9e5166a in the offline Codex workspace-write seat on 1 December 2026: all ten listed commands exited 0. An earlier replay of the contract-check regression exited 23 when its rsync source included its own temporary destination. Moving TMPDIR outside the checkout produced exit 0. The historical budget-cap, cap-resolution and idle-tick failures with an overriding controller environment did not reproduce with these isolated homes.
3. Verifier judgement, from the Codex seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: every `budget_check_caps` and `budget_gate_dispatch` call site in `scripts/tick.sh` and `scripts/phat-controller.sh` is where it was, the token, tick, idle and failure comparisons are unchanged, and no path from the overrun helper can halt, unhalt, pause, refuse or dispatch. (b) The `**The budget window.**` paragraph and the other edits of Deliverables 10 to 13 say what the Definitions above say, with no claim the code does not keep, and `docs/dispatch-contract.md` no longer calls `wall-clock-cap` a backstop. (c) A copy of the mandate template with `attempt_cap: 3` restored under `escalation` is still read by `bin/autometta phat-controller --print-mandate` and by the tick without error. (d) The diff edits no file outside Deliverables 1 to 14 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/honest-budget-limits-contract-smoke.sh`
- **Assertions digest:** `sha256:0488c023a3d60c760483ce19dfad9e6c18f1c57d7d1313a83ffe741fd360675f`
- **Oracle proof:** Eight cases, each runnable alone with `bash scripts/honest-budget-limits-contract-smoke.sh <case>`. Red on 1 December 2026 at 9e5166a for the card's reasons: `no-wall-clock-cap` because a budget without the fields halts on `wall-clock-cap`; `wall-clock-gone` because a new breach record carries both fields; `daily-window` because a healthy budget keeps 5,000,000 tokens across the boundary; `overrun-shown` and `overrun-tick-log` because nothing reports an overrun; `mandate-attempt-cap` and `window-documented` because the template and docs are unchanged. `hard-stops-kept` is green on the base, holding the token, tick, idle and failure halts, the latched `--reset-halt` and the real tick's halt of an unpaused overrun. No reference implementation was built. The unchanged hard stops pass through the real gate and the real per-repo tick. The tick cases use an empty fixture queue and bypass host-wide maintenance. The seed case reads the subscription heredoc. Regression baselines are recorded in criterion 2. The historical tick-cost timing check failed at 11.74 seconds against 6.0 seconds under concurrent load and is outside this card.

## Out of scope

- Enforcing a wall-clock limit by any other means; the per-card worker and verifier wall-clock budgets and the silence kill are separate mechanisms and are unchanged.
- Keeping a per-day spend history; `lifetime_tokens_spent`, `breaches[]` and the cost log stay the record.
- Halting an overrun earlier than today, for example before a pause ends.
- Reporting an overrun from `scripts/drain.sh end` or in the dashboard, ticker, TUI or `fleet-watch.sh`.
- Editing dated records (`docs/lessons.md`, incident, plan, review, run and proposal notes) that mention the wall-clock cap.
- The per-repo operator hold (card 220).

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the pending cold read.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens for one worker and verifier attempt: removals across five budget functions, one rewritten window reset, one overrun helper with three small callers, a schema and a template edit, and prose in four documents and two skills; the verifier runs the frozen test and ten regressions and reads a diff of about 300 lines.

## Dispatch envelope

Worker writes `state/envelopes/219-honest-budget-limits.json`. Verifier writes `state/verifiers/219-honest-budget-limits.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites the call-site list it compared for criterion 3 (a) and the output of criterion 3 (c).

## Family-specific notes

The Astra worker and Sol verifier use Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). No GUI or particular CLI ancestry is required. The frozen test uses only temporary directories, sets `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0` so the real tick's quota read starts no live read, runs the tick only on an empty queue so nothing is dispatched, and starts no agent. Do not run `scripts/subscribe-repo.sh`, `scripts/install-launchagent.sh` or `autometta subscribe` in any seat: they rewrite the host's LaunchAgent.
