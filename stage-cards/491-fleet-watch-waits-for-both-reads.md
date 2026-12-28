# Stage card 491: Fleet-watch waits long enough for both live quota reads

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/491-fleet-watch-waits-for-both-reads
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-0688
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/lib/fleet_watch.py, scripts/fleet-watch-waits-for-both-reads-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Astra 6.3 at medium effort for one limit in one function. Opus 5.6 checks it from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at 490b1e3f; findings folded in

## Surfacing concern

`quota` in `scripts/lib/fleet_watch.py` runs `quota-window.py all` through `run`, which stops any command after 60 seconds. The reader takes the two families in turn. A Claude read that follows a timeout may take 45 seconds (card 469). A Codex read may take 15, and its server then gets 2 more to stop. That is 62 seconds before any start-up time. When the limit passes, the whole reading is lost, the older reading the reader would have returned included, and the picture says `quota unreadable`. The proposal found this by reading; the frozen test reproduces it with the real reader and stand-in commands.

## Objective

The fleet picture still shows quota when both live reads use all the time the reader gives them.

## Inputs (read these in your own context)

- `scripts/fleet-watch-waits-for-both-reads-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/fleet_watch.py`: `run`, `quota` and `admit_percent`.
- `scripts/quota-window.py`: `claude_retry`, `read_claude_live` and `codex_app_server_request`, for the limits only.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/fleet_watch.py`: `quota` gives the reader 90 seconds. Name the value and say beside it what it must stay clear of: 45 seconds for Claude, and 15 and 2 for Codex. The reader holds two of those three as bare numbers inside functions, so a derived limit would mean changing the reader. This card does not.
2. `scripts/fleet-watch-waits-for-both-reads-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Every other command `fleet_watch.py` starts keeps its 60 seconds.
- A reader that never ends is still stopped, and the picture then says `quota unreadable` as today.
- Commands still start through `subprocess.run` with `timeout`, which is what the frozen test watches.
- No change to `scripts/quota-window.py`, to what the picture holds or to any other frozen test.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/fleet-watch-waits-for-both-reads-contract-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Check 1 takes a little over a minute. Named cases belong to it.

1. **Both reads slow (P-20261227-0688).** `both_slow` runs `fleet-watch.sh --json` with the real reader. The stand-in Claude never answers and is stopped at 45 seconds. The stand-in Codex server never answers and ignores the request to stop, which takes 17. The picture still shows the hour-old Codex reading, and has no `quota-unreadable` signal.
2. **The limits.** `limits` finds 90 seconds for the reader and 60 for the `yq` call in `admit_percent`, and no reading from a reader that runs past its limit.
3. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the Scope paths changed.

The named cases and Checks settle criteria 1 and 2. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/fleet-watch-waits-for-both-reads-contract-smoke.sh`
- **Assertions digest:** `sha256:0a6ae6cc9f7fb102e72c093c1e7d4a8e2895889dde677652977369f779e05828`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `both_slow: after 60 seconds the picture has no quota`; `limits` also fails, with 60 for the reader. Both pass on a disposable stand-in, where `both_slow` ends after 62 seconds. Three mutants: 90 seconds for every command and no limit on the reader each turn only `limits` red, and dropping a reading that has one unknown family turns only `both_slow` red. Author scratch, not committed: `m491.sh`, `m491.log`.
- **Residual risk:** A later rise in the reader's own limits is not caught by `limits`; the comment beside the value is the guard.
- **Preparation receipt:** Harness card. Base red, stand-in and mutants recorded. On the stand-in, still uncommitted, every smoke that names fleet-watch exits 0: Checks 2 to 4, `fixer-role`, `fleet-run-stop-time-and-keep-awake`, `fleet-spinup`, `fleet-spinup-trust-and-run-chats`, `operator-accept-and-role-routes`, `per-chat-wake-share`, `reassessment` and `wake-run-owner`. The last eight are left out of Checks for that reason. Usage recorded by the parent.

## Out of scope

- The reader's own limits, and reading the two families at once.
- The callers in `scripts/tick.sh`, which pass a saved reading with `--quota-json`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair, for one limit and four Checks. 208-claude-quota-self-read and 214-quota-follow-ups, both larger changes to the reader it calls, took 1.8M and 1.3M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, yq and Python 3. The claude and codex commands are stand-ins and the controller home is a fixture. No network, process table or live credentials.
