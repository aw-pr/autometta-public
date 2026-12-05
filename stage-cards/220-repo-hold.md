# Stage card 220: An operator hold keeps one repo from starting new work and lets running work finish

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/220-repo-hold
- **Proposal:** P-20261116-4c12
- **Depends on:** 219-honest-budget-limits
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. The expiry fixture now checks the dashboard payload before any tick, including the effective held-since timestamp.

## Surfacing concern

A session-reserve pause clears itself: `budget_pause_active` drops `paused_until` once the reset has passed and the next tick dispatches. On 15 November 2026 stage 170 was held at 20:34 UTC and dispatched at 00:05 UTC with nobody attending (P-20261116-4c12). An operator who declines carry-over in the yolo start questions still has the queue restart and spend the next session window, and no per-repo verb keeps it stopped: the halt reset is fleet-wide, a drain raises a cap, the mandate is host-wide. The yolo skill tells the operator so today and names this proposal (`skills/yolo/SKILL.md`, the carry-over question and "With carry-over declined"). The operator marked it important on 16 November 2026: "otherwise tokens burn".

Merged into it on 1 December 2026: P-20261122-84c8 (emergence-viewer, 22 November 2026). At the viewer's weekend cutoff, disabling the subscriber would have stranded verification, and leaving it enabled could start a successor in the same tick as a landing; a machine-local job had to run the viewer tick with only verification and landing allowed after the deadline. It asked for a per-subscriber worker deadline that holds until the operator resumes, covering ordinary, pipeline and same-tick successor dispatch, with budget and quota gates kept on verification. P-20261122-f82b, also merged, found the viewer's plan claiming that a disabled repo still lands its in-flight work; its target is another repo's document and is out of scope here.

The operator decided on 1 December 2026 ("Yes approve those and the policy ones"), choosing "hold/release, finish what's running": `autometta hold REPO [--at UTC | --on-next-pause]` and `autometta release REPO`. Under the hold no new worker or fixer starts (ordinary, pipeline tail and same-tick successor dispatch all refused), but verifiers, landing and merge-awaiting continue, and budget and quota gates still apply to them. The hold is stored in the repo's budget file, checked at the top of the tick beside the pause, never clears itself, and only `release` lifts it. `--at` is a worker cutoff that turns into a hold at that time; `--on-next-pause` arms a hold that the tick applies itself at the next session-reserve pause or limit refusal, because a Claude chat may get no turn once the session is exhausted. The hold shows in `autometta status`, the ticker, the picture and the dashboard, and the yolo skill's carry-over "no" arms it.

## Objective

An operator can stop one repo starting new work, now, at a set UTC time, or at its next pause, and be sure it stays stopped until they release it, while every stage already running is verified and landed as usual.

Definitions this card fixes, so no seat has to infer them:

- **Record.** `operator_hold` in `state/budget.json`, absent or null when there is no hold, otherwise an object: `state` (`held`, `scheduled` or `armed`), `set_at` (when the verb ran), `at` (the cutoff, for a hold set with `--at`, else null), `held_at` (when it took effect, null until then), `cause` (`operator`, `cutoff` or `pause`, null until it took effect) and `pause_reason` (the pause's reason text when `cause` is `pause`, else null). Every timestamp is UTC in the form `YYYY-MM-DDTHH:MM:SSZ`.
- **In force.** A hold is in force when `state` is `held`, or when `state` is `scheduled` and the clock has reached `at`. This is a function of the file and the clock alone, and every reader uses it: the tick's refusals, status, the picture, the dashboard payload and the tickers. An armed hold and a cutoff not yet reached are not in force.
- **`autometta hold REPO`.** Holds now: `state: held`, `cause: operator`, `held_at` equal to `set_at`. **`--at UTC`** takes `YYYY-MM-DDTHH:MM[:SS]Z` (stored with `:00` seconds when they are omitted) and records `state: scheduled`. **`--on-next-pause`** records `state: armed`. When a hold is already in force, every form leaves the record unchanged, says so and exits 0: nothing weakens a hold. Otherwise a new form replaces a scheduled or armed record.
- **`autometta release REPO`.** Removes `operator_hold` whatever its state, changes nothing else in the file (no halt, pause, counter or cap), says what it removed and exits 0; with no hold it says so and exits 0.
- **Exit codes and refusals.** Both verbs exit 2 and write nothing for a usage error: no REPO, an unknown option, `--at` with `--on-next-pause`, an `--at` value not in the form above, or an `--at` time not in the future. They exit 1 and write nothing when `REPO/state/budget.json` is missing or unreadable (a hold never creates a budget file) or when the repo's tick lock cannot be taken within 60 seconds. Every write happens under the repo's tick lock (`acquire_repo_lock` and `release_repo_lock` in `scripts/subscribers.sh`) through the budget file's atomic writer, so a tick and a verb never overwrite each other.
- **Cutoff.** At the top of the repo's turn, beside the pause check, the tick rewrites a scheduled record whose `at` has passed to `state: held`, `cause: cutoff`, `held_at` equal to `at`, and logs that once. The rest of the turn carries on: the hold is not a pause and never returns early.
- **Arming.** `budget_pause_until` applies an armed record in the same write that records the pause: `state: held`, `cause: pause`, `held_at` now, `pause_reason` the pause's reason. Both its callers, the session-reserve pause in `quota_gate_family_dispatch` and the limit refusal in `handle_limit_refusal`, therefore apply it, and a pause shorter than a tick interval cannot slip past it. A quota hold for one tick with no reset to pause to (a stale reading) is not a pause and does not apply it.
- **Refused while in force.** A new worker start on the ordinary pending path (`dispatch_pending_stage_if_available`, which also serves the successor claimed in the same tick as a landing), the pipeline tail (`pipeline_try_dispatch_tail`), the stacked dependant (`stacked_try_dispatch_tail`), and a fixer (`pc_fixer_dispatch_gate`, which the tick's fix loop and the `fix` verb share). Each refusal is its own link in that gate chain, placed before any state is changed or worktree cut, not folded into the quota gate, the budget gate or the network preflight, and it logs a line containing `operator hold` and the stage id.
- **Not refused.** Verifier and verifier-panel dispatch, the referee, landing, `merge-awaiting`, reaping, the automatic retry's requeue to pending, `requeue`, `stale-halt` and `--repair`. Each still passes the budget and quota gates exactly as today. A worker started by hand with `scripts/spawn-worker.sh` outside the tick is not gated: the operator running one has chosen to.
- **Tick charging.** A fire whose only outcome is that the hold refused a start (on the pending, pipeline or stacked path, or in the fix loop) charges `idle_ticks_used`, not `clock_ticks_used`, so a held repo never walks itself into `tick-cap` and a halt that would stop its verifiers.
- **Never clears itself.** The window reset, `--reset-halt`, `requeue`, `stale-halt`, a pause elapsing, a drain starting or ending, and a halt or its clearing leave `operator_hold` as it is. Only `release` removes it.
- **Displays.** `autometta status` prints, under the repo's row, one indented line: `operator hold: held since <held_at>` (a scheduled hold whose time has passed shows as held since its `at`), `operator hold: cutoff at <at>` or `operator hold: armed for the next pause`. The picture adds a signal `{stage_id: null, signal: "operator_hold", detail: ...}` whose detail is the same text after `operator hold: `. `scripts/aggregate-dashboard.sh` adds `operator_hold` to each repo object: the record with `state` replaced by the state in force and, for an expired cutoff, `held_at` projected from `at`, or null. The repo ticker shows a `HELD` row for a hold in force and a row for a cutoff or an armed hold. The dashboard's repo card shows an `operator hold` row with the same text.

## Inputs (read these in your own context)

- `scripts/budget.sh` (`budget_write_atomic`, `budget_pause_until`, `budget_pause_active`, `budget_ensure_window`, `budget_reset_halt`)
- `scripts/subscribers.sh` (`acquire_repo_lock`, `release_repo_lock`)
- `scripts/drain.sh` (as the shape for a verb script: usage, argument parsing, messages)
- `bin/autometta` (usage text and the verb dispatch)
- `scripts/tick.sh` (`quota_gate_family_dispatch`, `handle_limit_refusal`, `pipeline_try_dispatch_tail`, `stacked_try_dispatch_tail`, `dispatch_pending_stage_if_available`, the per-repo sequence from `budget_ensure_window "$repo_root"` to the end of `_process_repo_locked`, including the fix-loop block and the tick-kind charging)
- `scripts/phat-controller.sh` (`pc_fixer_dispatch_gate`, `pc_picture_for_repo`)
- `scripts/status.sh` (`print_repo`)
- `scripts/aggregate-dashboard.sh` (the budget fields block and the repo object)
- `scripts/lib/repo-ticker-render.py` (`render_escalations`)
- `dashboard/dashboard.js` (`renderReposGrid`)
- `schemas/budget.json`
- `skills/yolo/SKILL.md` (start question "Carry on into the next Claude session window?", step 3, "Session holds", "With carry-over declined", and the end-of-run list)
- `docs/tick-loop.md` (section (c) and the pause paragraphs)
- `MANUAL.md` (the command table and "Budget and halts")
- `scripts/repo-hold-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/budget.sh`: helpers that read the record and answer whether a hold is in force, turn a due cutoff into a hold, set and remove the record, and the arming in `budget_pause_until`, all as defined above; no other budget function touches `operator_hold`.
2. `scripts/hold.sh`: new; the `hold` and `release` verbs, with their usage text, as defined above.
3. `bin/autometta`: `hold` and `release` dispatch to `scripts/hold.sh`, and the usage text lists `autometta hold REPO [--at UTC | --on-next-pause]` and `autometta release REPO`.
4. `scripts/tick.sh`: the cutoff conversion at the top of the repo's turn; the refusal link in `dispatch_pending_stage_if_available`, `pipeline_try_dispatch_tail` and `stacked_try_dispatch_tail`; the idle charging for a fire whose only outcome is a hold refusal, including in the fix-loop block.
5. `scripts/phat-controller.sh`: the refusal in `pc_fixer_dispatch_gate` and the `operator_hold` picture signal.
6. `scripts/status.sh`: the `operator hold:` line.
7. `scripts/aggregate-dashboard.sh`: `operator_hold` in the repo object.
8. `scripts/lib/repo-ticker-render.py`: the hold rows.
9. `dashboard/dashboard.js`: the `operator hold` row on the repo card, read from `operator_hold`.
10. `schemas/budget.json`: `operator_hold` described with its fields.
11. `skills/yolo/SKILL.md`: the carry-over question says that no arms `autometta hold <repo> --on-next-pause` while the operator is present (step 3 applies it and records before and after) and no longer names P-20261116-4c12 or says that no leaves the queue running; "With carry-over declined" says the tick applies the hold at the first session hold or limit refusal, the queue stays stopped with running work finishing, and the operator lifts it with `autometta release <repo>`; the hand-back names the hold.
12. `docs/tick-loop.md`: a paragraph beginning `**Operator hold.**` in section (c) describing the verbs (`autometta hold`, `--at`, `--on-next-pause`, `autometta release`), what is refused and what continues, the arming, the record and that only `release` lifts it.
13. `MANUAL.md`: rows for `autometta hold` and `autometta release` in the command table, and one sentence in "Budget and halts" telling a hold from a halt and a pause.
14. `scripts/repo-hold-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

The budget file stays the only safety: no cap, gate, halt, pause or window rule changes, and every budget and quota gate still applies to every dispatch the hold allows. The hold only refuses; it never dispatches, halts, pauses, unpauses, kills a process or moves a stage. `enabled: false` keeps its meaning. Without a hold, dispatch behaviour and visible rows stay as on the base. The dashboard payload carries the new nullable field. The regressions in criterion 2 pass without edits, card 219's frozen test (`scripts/honest-budget-limits-contract-smoke.sh`) among them. No new dependency. No test or seat runs `scripts/subscribe-repo.sh`, `scripts/install-launchagent.sh` or `autometta subscribe`, which rewrite the host LaunchAgent. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/repo-hold-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at 9e5166a, with nine of ten cases failing for the card's reasons and `survives` green (the first is `FAIL: 220-repo-hold: cli-forms hold exit: got [1], want [0]`, because `autometta` has no `hold` verb), and the no-hold controls for finish-running, pipeline-tail, fixer-gate and shown green on the base. The test asserts, against fixture subscribers, budgets and Git repositories in temporary directories, with the real `bin/autometta`, `scripts/budget.sh`, `_process_repo_locked`, `pipeline_try_dispatch_tail`, `pc_fixer_dispatch_gate`, `handle_limit_refusal`, `scripts/repo-ticker.sh` and `scripts/aggregate-dashboard.sh`, and stand-in worker and verifier spawns that start no agent: (cli-forms) the three forms write the record as defined and nothing else, `--at` never weakens a hold in force, `release` removes it and touches nothing else, the usage errors exit 2 and a missing budget exits 1, each writing nothing, and the usage text names both verbs and `--on-next-pause`; (finish-running) on a control fixture without a hold the base dispatches, verifies, lands and starts the successor in one tick, and with a hold set after the first worker the verifier still starts, the stage still lands, no successor starts in that tick or the next three, those three fires charge idle ticks and no work ticks, the log names the operator hold, and `release` lets the next fire dispatch; (pipeline-tail) a pipeline pair that forms on the base forms no pair and starts no tail while held; (fixer-gate) the fixer gate that admits on the base refuses while held; (armed-at-pause) an armed hold is applied in the same write as a session-reserve pause and by a limit refusal; (cutoff) before its time a cutoff lets a worker start, after it status and the picture show the hold before any tick, no new worker starts while the verifier still runs, and the record reads `held`, `cutoff`, `held_at` equal to the cutoff; (survives) the window reset, an elapsed pause, `--reset-halt --reset-tokens` and `stale-halt` leave the hold in place; (shown) with no hold nothing shows, and held and armed holds show in status, the picture, the repo ticker (`HELD`), the dashboard payload; (dashboard-row) the repo card renders no hold row without a hold and renders held, scheduled and armed text from fixture payloads; (docs-and-skill) the yolo skill arms `--on-next-pause`, names `autometta release` and no longer names P-20261116-4c12, `docs/tick-loop.md` has the `**Operator hold.**` paragraph naming both verbs and both options, and `MANUAL.md` lists `autometta hold`. The cutoff case advances the stored fixture deadline after the first worker starts.
2. Both seats run each listed regression offline and require exit 0. For each command, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME` so legacy smokes can select their own fixture, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Keep fixture temporary directories outside the checkout. Run `bash scripts/honest-budget-limits-contract-smoke.sh`, `bash scripts/pipeline-pair-smoke.sh`, `bash scripts/stacked-start-contract-smoke.sh`, `bash scripts/fix-loop-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/limit-refusal-keeps-work-smoke.sh`, `bash scripts/budget-cap-smoke.sh`, `bash scripts/idle-tick-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/repo-ticker-smoke.sh`, `bash scripts/dashboard-interaction-smoke.sh`, `bash scripts/status-loop-smoke.sh`. Baseline at 9e5166a in the offline Codex workspace-write seat on 1 December 2026: all eleven existing regressions exited 0. The twelfth command, card 219’s new contract, exited 1 on the missing-wall-clock-fields assertion. Card 219 must land first. Both seats rerun all twelve against that base and require exit 0.
3. Verifier judgement, from the Codex seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: every worker and fixer start path in `scripts/tick.sh` and `scripts/phat-controller.sh` (the three worker gate chains and `pc_fixer_dispatch_gate`) carries the hold refusal before any state change, and no verifier, referee, landing or merge-awaiting path consults the hold. (b) The stacked dependant's refusal and the fix loop's idle charging, which the frozen test does not reach, are present and charge as defined. (c) The verbs take the repo's tick lock for every write and exit 1 with nothing written when it cannot be taken. (d) The yolo skill, the `**Operator hold.**` paragraph and the `MANUAL.md` rows say what the Definitions above say, with no claim the code does not keep. (e) The diff edits no file outside Deliverables 1 to 14 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/repo-hold-contract-smoke.sh`
- **Assertions digest:** `sha256:df2cd280ac5fb50b5c1fc53256739c43c06da5ad179db793c75876eaef7d142c`
- **Oracle proof:** Ten cases, each runnable alone with `bash scripts/repo-hold-contract-smoke.sh <case>`. At 9e5166a the public CLI is missing in `cli-forms` and `finish-running`. The latter's no-hold control dispatches a worker and verifier, lands, and starts its successor. Separate reader and gate cases seed the specified budget record directly. On base the held pipeline starts its tail, the held fixer gate admits, the reserve pause leaves the hold armed, scheduled and held status lines are missing, the dashboard omits the hold row, and the yolo instructions omit the arming option. Each of those nine cases exits 1. The tenth, `survives`, exits 0: the real window reset, elapsed pause, halt reset and stale-halt preserve the record. No reference was built. Assertions beyond each first failure await the worker and independent verifier. Criterion 2 records the regression exits.

## Out of scope

- The fleet ticker, the terminal UI and `scripts/fleet-watch.sh`; they can follow from the payload field in a later card.
- A fleet-wide hold, a hold that stops verifiers, and changing what `enabled: false` means.
- Gating a worker started by hand with `scripts/spawn-worker.sh`.
- P-20261122-f82b's correction to emergence-viewer's own plan document.
- Holding at a weekly or model-scoped limit, or at a quota hold with no reset.
- Refreshing the Homebrew install after landing; that is the operator's routine upgrade.

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the pending cold read.
- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 9M cache-inclusive tokens for one worker and verifier attempt: a new verb script of about 120 lines, five budget helpers, four refusal links and the idle charging in a 6,000-line tick, five display edits of a few lines each, a schema entry and three prose edits; the verifier runs the frozen test and twelve regressions and reads four gate chains.

## Dispatch envelope

Worker writes `state/envelopes/220-repo-hold.json`. Verifier writes `state/verifiers/220-repo-hold.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites, for criterion 3 (a) and (b), each gate chain it read with the line of its refusal.

## Family-specific notes

The Astra worker and Sol verifier use Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The frozen test runs offline without a GUI: it uses temporary directories and fixture Git repositories, stands in for every agent spawn, sets `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`, and makes no assumption about a `claude -p` or `codex exec` ancestor.

## Recovery log

Attempt 1 is pinned at `8c9354299cc5909bbd23c2e8dc49c45f1f29459f`. All ten repo-hold cases and the implementation review passed. The required opening referee regression failed identically on the candidate and dispatch base. Stage 217 supplies that behaviour. Attempt 2 runs after 217 has landed in the batch clone.

Restore the implementation delta from `state/uat/220-repo-hold/attempt-1/preserved-work.patch`. Check applicability against the current dispatch base. Reconcile any overlapping hunks, especially in tick.sh and phat-controller.sh, preserving 217 and subsequent work. Keep the approved criteria, frozen tests and role pairing. Provide fresh worker and verifier evidence on the combined tree, including the full fix-loop regression.
