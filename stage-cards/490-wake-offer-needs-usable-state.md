# Stage card 490: The wake-slot offer needs a state file that wakeups.sh accepts

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/490-wake-offer-needs-usable-state
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-cb97
- **Capabilities:** orchestration
- **Path claims:** scripts/add-stage.sh, scripts/wake-offer-needs-usable-state-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Astra 6.3 at medium effort for a few lines in one function. Opus 5.6 judges from the other family that queueing still never touches the wake-up state.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at 490b1e3f; findings folded in

## Surfacing concern

Card 480 taught `add-stage.sh` to print the command that registers a chat for the run it has just started. `offer_run_wake` checks only `enabled` and `owners` in `wakeups/state.json`. `load` in `scripts/lib/wakeups.py` also checks `version`, `attempts`, `seen_actions` and `fleet_actions`, and refuses the file when one is wrong. So a chat can be told to run a command that then fails with "unreadable wake-up state". Reproduced at `c9a50f9c` by the frozen test, which gives each state to both commands.

The proposal says a missing `seen_actions` or `fleet_actions` is refused too. It is not: `load` treats either one as empty when absent. This card follows the code.

## Objective

`add-stage.sh` offers a wake slot only from a state file that `wakeups.sh` would accept.

## Inputs (read these in your own context)

- `scripts/wake-offer-needs-usable-state-contract-smoke.sh` (frozen). Read it first.
- `scripts/add-stage.sh`: `offer_run_wake` and its one call.
- `scripts/lib/wakeups.py`: `directory`, `load`, `clean_decisions` and `live`.
- `scripts/lib/lifecycle_events.py`: only `home`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/add-stage.sh`: `offer_run_wake` makes no offer from a state that `load` refuses.

| State file | Offer |
| --- | --- |
| `version` missing or not 1 | None |
| `attempts` missing or not a list | None |
| `seen_actions` or `fleet_actions` present and not an object | None |
| `seen_actions` or `fleet_actions` absent | As today |
| `decisions` absent or of the wrong type | As today: `load` drops it and carries on |
| Anything card 480 settled | As today |

   Reuse `load` rather than copy its test, so the two cannot drift. It only reads. `offer_run_wake` already imports `live` from the same module, and for an absolute path `home` picks the same directory as `autometta_controller_home`.
2. `scripts/wake-offer-needs-usable-state-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- When there is no offer, nothing is printed about it.
- `add-stage.sh` never writes the wake-up state and never runs `wakeups.sh`. The offer never changes the exit status, the queue or stdout.
- No change to `scripts/lib/wakeups.py`, to card 480's test or to any other frozen test.
- Never run `wakeups.sh` against the real controller home. Set `AUTOMETTA_HOME` to a temporary directory for every command, as the smoke does.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/wake-offer-needs-usable-state-contract-smoke.sh
- green: bash scripts/wake-offer-needs-usable-state-contract-smoke.sh accepted
- green: bash scripts/queueing-offers-a-wake-slot-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **No offer from a refused state (P-20261227-cb97).** Cases `version`, `attempts`, `seen_actions` and `fleet_actions`. Each also shows that `wakeups.sh enable` refuses the same file, and that `add-stage.sh` prints what a host without wake-ups prints.
2. **An accepted state is still offered.** Case `accepted`: one offer for each of six states, and `wakeups.sh enable` with the same arguments succeeds.
3. **Card 480 still holds.** Check 3.
4. **By reading.** The verifier cites the lines that show `add-stage.sh` neither writes the wake-up state nor calls `wakeups.sh`, and that no failure of the offer reaches the exit status.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the Path claims changed.

The named cases and Checks settle criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/wake-offer-needs-usable-state-contract-smoke.sh`
- **Assertions digest:** `sha256:963692c8f3f7e3278e434b812207ee772fd3064de2822c0ca4a40559355bca58`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `version: version 2: wakeups.sh refuses this state, and add-stage offers [...]`. `attempts`, `seen_actions` and `fleet_actions` fail the same way at their first state; `accepted` passes there as the control. All five cases pass on two disposable stand-ins, one that calls `load` and one that copies its test. Five mutants of the copy, one per rule and one that refuses an absent `seen_actions`, each turned only their own case red. Author scratch, not committed: `m490.py`.
- **Preparation receipt:** Harness card. Base red, stand-in and mutants recorded. On the stand-in, still uncommitted, Checks 3 to 6 exit 0, and so do the other smokes that queue a card on a host with a wake-up state (`action-wake-policy`, `cap-and-hold-verbs`, `operator-hold-is-announced`, `wake-owner-handoff`) and five more that call `add-stage.sh` (`add-stage-waits-for-the-lock`, `gate`, `worktree-readiness`, `serial-claims`, `stale-verifier-prompt-refuses-queue`). They are left out of Checks for that reason. The rest that call `add-stage.sh` have no wake-up state, so the changed lines never run in them. Usage recorded by the parent.

## Out of scope

- A broken record of another slot, which card 480 decided is treated as sound.
- What `wakeups.sh` accepts or prints.
- A literal `~` in `AUTOMETTA_HOME` or `PHAT_CONTROLLER_HOME`. `home` expands it and `autometta_controller_home` does not, so today the state file is not found and no offer is made. That stays as it is.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair, for a few lines in one function and six Checks. 405-add-stage-waits-for-the-lock, a larger change to the same script, landed on its first attempt for 2.55M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, yq and Python 3. Repositories, chats and controller homes are fixtures. No network, process table or live credentials.
