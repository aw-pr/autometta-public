# Stage card 369: Set tick and failure caps by verb, and name repos by registry key

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/369-cap-and-hold-verbs
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-b49b
- **Also closes:** P-20261221-040a, P-20261201-d17d, P-20261220-0956, P-20261220-7193 (the yolo and usage lines; card 368 closes the broker half)
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded shell and guidance change. Opus 5.6 checks the budget write and the unattended rule independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 3673a43; findings folded in at 1aeb55b5: an awake host with a quiet log passes the power check, the red-check hold starts only once the head has dispatched, the skill cases and criterion 8 cover the conditions they missed, and a cap at or below its counter draws a warning.
- **Dispatch:** serial
- **Depends on:** 368-wake-delivery-gaps
- **Scope:** bin/autometta, scripts/budget.sh, scripts/hold.sh, skills/yolo/SKILL.md, MANUAL.md, scripts/cap-and-hold-verbs-contract-smoke.sh

## Surfacing concern

- P-20261222-b49b: `autometta cost-tolerance show` prints `clock_tick_cap` and `consecutive_failure_cap`, and the yolo start prompt asks about the failure cap, but no verb sets either. On 22 December a chat applied the operator's agreed figures by calling `budget_write_atomic` from a shell.
- P-20261221-040a: `scripts/hold.sh` takes REPO only as a path. `autometta hold emergence-lab`, written as the yolo skill writes it, failed on `emergence-lab/state/budget.json`. When the working directory holds a directory of that name with a budget, the base exits 0 and holds that directory instead of the registered repo.
- P-20261220-0956: step 4 of the yolo skill trusts `pmset -g` and `pmset -g assertions`. On 20 December both reported sleep prevented while a closed-lid host slept between dark wakes.
- P-20261201-d17d: a dependant whose suite imports its unlanded head's module is red for that reason alone. Its own intended red shows only after the head lands.
- P-20261220-7193: card 368 lets a chat register for one run with `wakeups.sh enable --run RUN_ID`. Without a line in the yolo skill and the usage text, no attending chat would use it.

## Objective

Give the operator one command that sets a repo's tick and failure caps, make the operator verbs accept the registry name the skills use, and close three gaps in the yolo skill: the host check, the repeated red check and wake-ups in a repo another chat owns.

## Inputs (read these in your own context)

- `scripts/hold.sh`
- `scripts/budget.sh`, `budget_readable`, `budget_write_atomic`, `budget_set_hold` and `budget_release_hold`
- `scripts/subscribers.sh`, `autometta_subscribers_dir`, `read_subscriber_field` and `acquire_repo_lock`
- `bin/autometta`, the usage text and the `hold|release` dispatch
- `MANUAL.md`, the `autometta hold` and `autometta release` rows
- `skills/yolo/SKILL.md`, Before the operator leaves, Deciding alone and Hard stops
- `scripts/cap-and-hold-verbs-contract-smoke.sh`
- `scripts/yolo-start-checks-contract-smoke.sh`, which freezes parts of the yolo skill

## Deliverables

1. `scripts/hold.sh` and `scripts/budget.sh`: add `autometta caps REPO [--ticks N] [--failures N]`, as the first table in Constraints says.
2. `scripts/hold.sh`: resolve REPO for `hold`, `release` and `caps`, as the second table says.
3. `bin/autometta`: route `caps`, and add the usage line `autometta caps REPO [--ticks N] [--failures N]`. Say in the usage text that REPO is a registry name or a path. The `autometta wake <enable|...>` usage line also says `enable` accepts `--run RUN_ID`, and keeps `--lease-until UTC`.
4. `MANUAL.md`: add a row that opens with `autometta caps REPO` in the same form as the `hold` row. It gives both flags, says to run it while the operator is present, and says it clears no halt. The `autometta wake` row says `enable --run RUN_ID` registers for one run. The rows for these verbs say REPO may be a registry name or a repo path.
5. `skills/yolo/SKILL.md`: the four passages in the third table.

`scripts/cap-and-hold-verbs-contract-smoke.sh` is supplied and frozen. Do not edit it.

## Constraints

The caps verb. It follows `autometta hold`: the same lock wait, the same budget check, one atomic write, and the stored result printed.

| Element | Rule |
|---|---|
| Flags | At least one of `--ticks` (`clock_tick_cap`) and `--failures` (`consecutive_failure_cap`), each at most once, in either order. |
| Value | A decimal integer from 1 to 999999999 with no sign and no leading zero. |
| Usage error | No flag, a missing or bad value, a repeated or unknown flag, an extra argument or no REPO: exit 2 and write nothing, even when another flag was valid. |
| Budget missing or unreadable | Exit 1, create nothing, leave the file's bytes alone. |
| Lock | Take the repo's tick lock with the existing 60 second wait. Read the before values and write under it. Release it on exit. A timeout exits 1 and writes nothing. |
| Output | Name the repo path. Print one line per cap that was asked for: `clock_tick_cap: 400 -> 800` and `consecutive_failure_cap: 3 -> 5`. Read the after value from the stored file. An unchanged value is printed the same way and exits 0. |
| Reach | Change only the caps asked for. Leave the halt, counters, pause, operator hold and token cap as they are. |
| Cap at or below its counter | Accept it, store it, exit 0 and print one line on standard error for each such cap that was asked for: `warning: clock_tick_cap 100 is at or below clock_ticks_used 400; the repo will halt at the next tick`, or `warning: consecutive_failure_cap 1 is at or below consecutive_failures 1; the repo will halt at the next tick`. A cap above its counter draws no warning. |

REPO, for `hold`, `release` and `caps`.

| Argument | Resolves to |
|---|---|
| Contains a slash | The path, as now. |
| No slash, and `NAME.yaml` is in the subscriber registry | That entry's `repo_path`, whether or not it is enabled, even when the working directory has a directory of that name. |
| That entry has no `repo_path` | Exit 1. Never fall back to a directory. |
| No slash and no entry | The relative path, as now. A `.yaml.disabled` file and `template` are not entries. |

Use the readers in `scripts/subscribers.sh` without changing that file.

The yolo passages. Keep each short, in the place given, using the quoted words.

| Place | What it says |
|---|---|
| Before the operator leaves, step 3 | `autometta caps <repo> --ticks N --failures N` sets the tick and failure caps while the operator is there. "Once the operator has gone the caps are fixed" stays, and the same step says never to run `autometta caps` after that, "to raise or to lower" one. |
| Before the operator leaves, step 4 | At admission, and again "immediately before the first `add-stage`", read the "last hour of `pmset -g log`" and the lid state (`AppleClamshellState` from `ioreg`). If the "newest Sleep, DarkWake or Wake entry" is not a "full wake" (or "full `Wake`"), "queue nothing", "tell the operator" and wait for one. If the "last hour has no such entry", judge by the "newest older one": a host awake for longer than an hour passes and waits for nothing. If the "log has none" at all, an open "lid", or a host without one, is enough. `pmset -g` still reports sleep prevented while a closed-lid host sleeps between dark wakes. A chat's own commands taking many times their usual wall-clock time are a sign of host sleep. |
| Before the operator leaves, step 4, beside the existing `enable` command | "If another live chat owns the repo", register for your run with `scripts/wakeups.sh enable <family> --session <id> --repo <repo> --run <run id> --lease-until <stop time UTC>`, "once the run has a stage in the queue", and confirm the "run slot" in `scripts/wakeups.sh status`. Say the "live owner's repo slot stays" as it is. Name `--run <run id>` nowhere else in the skill. |
| Deciding alone, the bullet "Keep red checks clear of dispatch" | For every check: "never release a hold you did not place", and "place none over an armed or scheduled hold". For a dependant whose red came only from its unlanded head's missing code: "once the head has dispatched" and not before, since an earlier hold would stop that head's own worker, "hold the repo while the head" is still being worked on, repeat the check after the head has landed and before the dependant dispatches, and read what "each red case" prints. If the head fails, "release the hold", because a hold also stops the head's fixer and its next worker. If an "armed or scheduled hold is" already recorded, skip the repeat and log it, because releasing the check's hold would remove the operator's. The bullet's present rules stay. |

How the unattended rule is kept. The yolo skill forbids an unattended chat to raise a cap. This card does not relax that:

- The verb is for the operator's terminal, or for a chat at the start prompt with the operator present. It has no terminal test, because that chat has no terminal. The rule is held by the skill's wording.
- The skill names `autometta caps` only in Before the operator leaves. It appears nowhere that grants unattended action.
- The Hard stops list, the Standing authority bullets and the Deciding alone and Halts tables stay byte for byte. The "raise, bypass or reset a spend or quota gate" stop covers the tick cap. The failure cap is not a spend cap, so the step 3 sentence carries the rule for both.

Settled decisions, 22 December 2026:

- A registry entry beats a directory of the same name. An entry with `enabled: false` still resolves.
- Raising a cap never clears a halt. A cap at or below its counter is accepted with the warning above.
- The ban after the operator leaves covers lowering as well as raising.
- Three rules in the red-check bullet go beyond P-20261201-d17d. Skipping the repeat over an armed or scheduled hold, and releasing the hold when the head fails, are there because the repeat needs a hold: without them it would delete the operator's hold or block the head's own repair. The rule on releasing and placing holds closes the same hazard in the bullet as it stands, since `hold` replaces an armed or scheduled hold and `release` then removes it.

Add no field to `state/budget.json`. Do not change what `hold` and `release` record.

## Checks

- red: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh path-kept
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/cost-tolerance-resolver-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh docs-and-skill

## Acceptance criteria

Both seats judge criteria 1 to 6 by running `bash scripts/cap-and-hold-verbs-contract-smoke.sh CASE` for the cases named, each exiting 0. The verifier alone judges 7 and 8.

1. P-20261222-b49b, the verb: `caps-set`, `caps-refused`, `caps-narrow` and `caps-lock`. Red on the base.
2. P-20261221-040a, registry names: `registry-name` (red on the base) and `path-kept` (green on the base).
3. P-20261222-b49b, the surfaces and the unattended rule: `surfaces` and `yolo-caps`. Red on the base.
4. P-20261220-0956, the power log and lid state: `yolo-power`. Red on the base.
5. P-20261201-d17d, the repeated red check: `yolo-red-repeat`. Red on the base.
6. P-20261220-7193, the run registration: `yolo-run`. Red on the base.
7. The verifier runs every Check and the whole smoke with no case argument. Each exits 0 on the candidate.
8. The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA. Only Scope files changed. Cite the lines that show: `caps` shares the 60 second lock wait and its timeout exit with `hold`; the printed after value is read back from the stored file; no yolo passage lets a chat change a cap once the operator has gone; and each yolo passage states its row of the third table with no condition dropped or reversed. This list is the whole of the criterion. Put anything else in `additional_findings`.

## Contract test

- **Test file:** `scripts/cap-and-hold-verbs-contract-smoke.sh`
- **Assertions digest:** `sha256:0cac5287983c29cc38e972e2e435c094acd873dd90e04f065cb9efebe896ddcd`
- **Oracle proof:** At `bd5202ad` the smoke exits 1 at `caps-set: the verb refused two valid caps`, because `caps` is an unknown command. Run singly, every other case except `path-kept` exits 1 at its own first assertion. `registry-name` shows the base holding the decoy directory: `got [0 none], want [0 held]`. A scratch stand-in, not committed, passes all eleven cases.
- **Residual risk:** The 60 second timeout and the read-back of the stored value have no frozen case. The skill cases match wording, not sense. Criterion 8 covers them.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, 62 mutants and regression rehearsal ran at `bd5202ad`. The stand-in passed on the host and in the Codex workspace sandbox, and each mutant failed the smoke. Of 27 existing smokes run on the base and the stand-in, 25 exit 0 on both. `scripts/escalations-and-yolo-guidance-contract-smoke.sh` and `scripts/budget-fail-closed-smoke.sh` exit 1 on both at the same assertion, so neither is a Check. The parent records usage.

## Out of scope

- `docs/tick-loop.md`, `skills/autometta-oracle/SKILL.md`, `scripts/subscribers.sh`, `scripts/tick.sh` and `schemas/budget.json`.
- A verb for the token cap or the idle tick cap. `autometta drain` covers a temporary token cap.
- Clearing a halt, or changing what an operator hold records.
- Registry names for any other command.
- `scripts/lib/wakeups.py` and `scripts/wakeups.sh`, which card 368 owns.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, as for recent harness cards of this size. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance.

## Dispatch envelope

Run every Check from the checkout root and record revision, command, exit and last output line. Colours describe the base; on the candidate every command exits 0. Missing evidence, an altered frozen block or a change outside Scope fails acceptance. Record unrelated findings separately.

## Family-specific notes

None. The cases use temporary homes, no network and no live agent. None reads the process table. The host's real power log and lid state are not read.
