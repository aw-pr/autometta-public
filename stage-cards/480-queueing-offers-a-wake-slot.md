# Stage card 480: Queueing a run offers its wake slot

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/480-queueing-offers-a-wake-slot
- **Source:** Weekly review, 27 December 2026. Operator, asked which weekly-review decisions they approve: "All as recommended (Recommended)".
- **Proposal:** P-20261222-c241
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 476-stale-verifier-prompt-refuses-queue
- **Scope:** scripts/add-stage.sh, scripts/queueing-offers-a-wake-slot-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), so Astra 6.3 takes one printed line and its conditions at medium effort. Opus 5.6 judges from the other family that queueing never touches a registration.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

A chat can hold a wake slot for one run beside the repository's own slot (card 379). The slot is opt-in: until somebody runs `enable --run` after queueing, the run's wakes go to the chat that owns the repository. Card 387 taught `fleet-spinup.sh` about run slots. The `add-stage.sh` half of P-20261222-c241 is still open.

`add-stage.sh` should not register the chat itself, for three reasons in `scripts/lib/wakeups.py` and `scripts/lib/session_context.py`:

- `enable` replaces a live owner of the slot it names, and switches wake-ups on for a host where the operator has them off.
- A subagent or script inherits its parent's session ID, so the ID in the environment does not prove that the caller is the chat that will attend the run.
- Registering Codex needs its server's socket, found through the process table, which a sandboxed seat cannot read.

So it prints the exact command, and the chat decides.

## Objective

The chat whose card starts a new run is shown the exact command that registers it for that run.

## Inputs (read these in your own context)

- `scripts/queueing-offers-a-wake-slot-contract-smoke.sh` (frozen). Read it first.
- `scripts/add-stage.sh`: `main`, from the choice of `run_id` to the end.
- `scripts/lib/wakeups.py`: `live`, `register` and the `enable` part of `main`.
- `scripts/lib/repair_activity.py`: only `session_key`, for the two environment variables.
- `scripts/resolve-root.sh`: only `autometta_controller_home`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/add-stage.sh`: after a stage is added, print to stderr one line that ends with this command, shell-quoted so that it runs as printed:

   `autometta wake enable FAMILY --session ID --repo REPO --run RUN_ID`

   REPO is the resolved repository path and RUN_ID the run just started. FAMILY and ID come from the environment: `CLAUDE_CODE_SESSION_ID` for `claude`, `CODEX_THREAD_ID` for `codex`.

| Situation | Offers |
| --- | --- |
| The card starts a run, wake-ups are enabled on the host, and one variable is set | One, whoever else owns the repository's slot |
| Both variables are set | One for each, since one agent's shell can carry the other's variable |
| That chat already holds the repository's own slot, live | None for that chat |
| It holds that slot, but lapsed or closed | One |
| The card joins a run that is already open | None |
| Neither variable is set | None |
| `--locked` | None: the output goes to the controller's log |
| The host has no wake-up state, wake-ups are disabled, or `AUTOMETTA_WAKEUPS=0` | None |
| The wake-up state cannot be read or has the wrong shape | None, with no error shown |

   "Live" is the rule of `live` in `scripts/lib/wakeups.py`: not closed, and not past `expires_at`.
2. `scripts/queueing-offers-a-wake-slot-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- `add-stage.sh` never writes the wake-up state and never runs `wakeups.sh`.
- The offer never changes the exit status, the queue or stdout.
- No change to `scripts/lib/wakeups.py`, `scripts/wakeups.sh` or any other frozen test.
- Never run `wakeups.sh` against the real controller home. Set `AUTOMETTA_HOME` to a temporary directory for every command, as the smoke does.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/queueing-offers-a-wake-slot-contract-smoke.sh
- green: bash scripts/queueing-offers-a-wake-slot-contract-smoke.sh quiet unreadable
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/add-stage-waits-for-the-lock-contract-smoke.sh zero controls
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/gate-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The offer works (P-20261222-c241).** `offer_works` runs the printed command as it stands, in a repository whose path holds a space and a quote and whose slot another chat owns. The run slot is this chat's and the other registration is unchanged. `codex` and `both_identities` compare the command word by word.
2. **When it is made.** `once_per_run`, `lapsed_owner` and `quiet` cover the rows of the table. `unreadable` covers the last.
3. **Queueing registers nobody.** Every case compares the wake-up state's bytes before and after `add-stage.sh`.
4. **By reading.** The verifier cites the lines that show `add-stage.sh` neither writes the wake-up state nor calls `wakeups.sh`, and that no failure of the offer reaches the exit status.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Scope paths changed.

The named cases and Checks settle criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/queueing-offers-a-wake-slot-contract-smoke.sh`
- **Assertions digest:** `sha256:60670e3c5659284666d932972e951a3ae3980605d03d51b3b20ccd3923fe922e`
- **Oracle proof:** At `8aa16f45` Check 1 exits 1. First failure, `offer_works: 0 offers, not one`. `codex`, `both_identities`, `once_per_run` and `lapsed_owner` fail because nothing is offered. `quiet` and `unreadable` hold where nothing may be offered and pass on the base. All seven cases pass on a disposable stand-in built on card 476's. Mutants: pending.
- **Residual risk:** A chat can ignore the line, and its run's wakes then go to the repository's owner as today. `queue-card` through the controller makes no offer.
- **Preparation receipt:** Harness card. Cards 368, 379 and 387 read: none of them registers or tells the queueing chat. Base red and stand-in green recorded. Regression rehearsal: pending. Usage recorded by the parent.

## Out of scope

- Registering the chat from `add-stage.sh`.
- The other loose ends of P-20261222-c241: an unmarked scheduled prompt that counts as operator input, a run-finished wake with no delivery record, and the lines `docs/tick-loop.md` still lacks on `--run`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair, for one printed line and seven Checks. 405-add-stage-waits-for-the-lock, a larger change to the same script, landed on its first attempt for 2.55M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Repositories, chats and controller homes are fixtures. The offer for Codex is compared as text, because registering it needs a live server socket. No network or live credentials.
