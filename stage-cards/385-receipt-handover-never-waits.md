# Stage card 385: The receipt hand-over never waits

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/385-receipt-handover-never-waits
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261126-aabd
- **Capabilities:** orchestration
- **Path claims:** scripts/lesson-receipts.sh, docs/learning-log.md, scripts/receipt-handover-never-waits-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 changes one script against a closed frozen test. Opus 5.6 checks ordering and lost receipts from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `6c3f0c4b`; findings folded in at `f55fb4d2`: order of recording, crash losses and launch-directory contents stated; two deferred receipts, a late pid and a repeated merge frozen; the launcher case counts its own launches.
- **Cold read:** pending, parent

## Surfacing concern

`scripts/lesson-receipts.sh handover` runs in front of every ordinary worker and verifier. Before it starts the provider it waits up to ten seconds for the launcher to publish the pid, then up to ten more for the ledger's lock. If either wait runs out, the exposure is lost without a message. Card 193's first attempt, 3.04M tokens, failed on these waits when panel members used the same verb. Panels write no receipts today, so the waits remain for ordinary roles. Both, and both losses, reproduce at `d640c2e4`.

## Objective

A hand-over starts the provider without waiting for the lock or the launcher, and the exposure is still recorded once, under the right dispatch.

## Inputs (read these in your own context)

- `scripts/receipt-handover-never-waits-contract-smoke.sh` (frozen). Read it first.
- `scripts/lesson-receipts.sh`.
- `scripts/spawn-worker.sh` and `scripts/spawn-verifier.sh`, where they call `handover` and `launched`, to read only.
- `docs/learning-log.md`, "Lesson outcomes".

## Deliverables

1. `scripts/lesson-receipts.sh`: `handover` and `launched` follow the first table, and a receipt that meets a held lock follows the second. Update the header comment.
2. `docs/learning-log.md`, "Lesson outcomes": say when an exposure is recorded in each row of the tables, and where a set-aside receipt waits.

### The hand-over and the launcher

Neither side waits for the other. Each leaves its half in the launch directory first and looks for the other's half second, so at least one of them sees both.

| Order | Who records | When |
| --- | --- | --- |
| The pid is published before the hand-over | `handover` | Before it starts the provider |
| The hand-over comes first | `launched` | When it publishes the pid. The stage record names the new dispatch only then, so `handover` must not record from it earlier |
| No hand-over, because the launch was refused | Nobody | Never |

To record is to make the exposure durable: append it to the ledger or, under a held lock, set it aside by the next table. Either counts as "before it starts the provider".

Whoever records removes the launch directory. That directory is private, temporary and outside the repository. It may hold the repository path, stage, role, pid and the advisory block the role already receives in its environment. Only lesson ids go from it into `state/lesson-receipts/`.

### The ledger lock

| At the moment of recording | Result |
| --- | --- |
| The lock is free | Appended to the ledger, as now |
| The lock is held | Set aside under `state/lesson-receipts/` with its dispatch already resolved, and no wait |

The next writer that holds the lock, or the next `reconcile` or read, merges what was set aside, in the order it was set aside, before it adds anything of its own.

Attempt numbers follow the order of recording. A dispatch whose pid is published late is recorded late and takes the later number, even if its hand-over came first. The tick publishes one worker's pid before it starts that stage's next worker, so in live use this is the dispatch order.

### What a crash may lose

| The recorder, or the only side that could record, dies | Result |
| --- | --- |
| Before both halves are in the launch directory | The exposure is lost. Accepted |
| After both halves are there, before it claims the record | The other side records if it has yet to look. Otherwise lost. Accepted |
| After the claim, before the exposure is appended or set aside | Lost. Accepted |
| After it is appended or set aside | Never lost |
| After a set-aside receipt is merged, before its file is removed | Merged again without a second exposure |

These are the only accepted losses. No crash records an exposure twice or under another dispatch, or leaves a half-written set-aside file that a reader accepts. Nothing goes back for an abandoned launch directory.

## Constraints

- No change to `scripts/spawn-worker.sh`, `scripts/spawn-verifier.sh` or `scripts/tick.sh`. The arguments of both verbs stay as they are.
- "Waits" means waiting for another process: the pid file, the lock, or anything that sleeps or polls. Reading the state file and the ledger is ordinary local work and may stay.
- `bind-worker`, `worker-applied`, `consume`, `reconcile` and `outcomes` run outside the hand-over and keep their ten-second lock wait.
- Receipts stay observational. Any failure still starts the provider, with its own arguments and exit status.
- A set-aside file holds ids, never advice text. The launch directory is the one exception, as stated above.
- Panels and dry runs still write nothing.

## Checks

- red: bash scripts/receipt-handover-never-waits-contract-smoke.sh
- green: bash scripts/receipt-handover-never-waits-contract-smoke.sh controls
- green: bash scripts/lesson-receipts-core-contract-smoke.sh
- green: bash scripts/lesson-receipts-smoke.sh
- green: bash scripts/lesson-outcomes-contract-smoke.sh
- green: bash scripts/lesson-receipts-panel-smoke.sh

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root and each exits 0 on the candidate. Named cases belong to Check 1.

1. **No wait (P-20261126-aabd).** `lock_wait` and `pid_wait`, each for a worker and a verifier, add less than 5 seconds to a control hand-over timed in the same run. `launcher_under_lock` holds `launched` to the same limit.
2. **Nothing lost.** `lock_kept` and `pid_late` record one exposure under the right dispatch, even when the stage has moved on. The set-aside receipt is on disk before the provider starts and holds no advice text. `attempt_order`, `two_set_aside` and `late_pid_order` number attempts in the order of recording. `merged_twice` merges one receipt twice and finds one exposure. `verdict_joins` joins a verdict to exposures that were set aside.
3. **Ordinary behaviour is kept.** `before_provider`, `refused_launch`, `fail_open`, `dry_run` and `later_verbs_wait`, and Checks 3 to 6. The last holds the lock for 1.5 seconds and expects `bind-worker` and `consume` to wait for it.
4. **Source review.** The verifier cites the lines that show: no sleep, poll or lock wait of any length is reachable from `handover` or `launched`; each side leaves its half before it looks for the other's; two recorders cannot both write the exposure; a set-aside file appears whole or not at all; each row of the crash table; and what the launch directory holds and who removes it. The frozen test runs the two verbs one after the other, so simultaneous publication is judged here.
5. **Guidance.** The verifier compares the edited passage of `docs/learning-log.md` with each row of the three tables.
6. **Scope.** The verifier compares the working tree, new files included, with the recorded dispatch base (`dispatch_base_tip` in the stage record), which also shows work committed during the attempt, and with the run worktree's `HEAD`, which shows what is still uncommitted. Only claimed paths changed. If a rebase moved `HEAD` past that base, files from the landed head are not this stage's.

The listed cases are the whole of criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/receipt-handover-never-waits-contract-smoke.sh`
- **Assertions digest:** `sha256:2edd4d46aa3c094e469ed4cbaf378470ab7863dd9ce5b8e50ca2c7866620dfb7`
- **Oracle proof:** At `d640c2e4` Check 1 exits 1. First failure, `lock_wait: a held ledger lock at the worker hand-over added 11.0 seconds before the provider started`. `pid_wait` reports 11.5 seconds. `lock_kept`, `pid_late`, `launcher_under_lock` and `verdict_joins` find no exposure at all, and `attempt_order`, `two_set_aside` and `late_pid_order` find attempts missing. `merged_twice` finds nothing set aside. The five controls pass. All 15 cases pass on a disposable stand-in confined to `scripts/lesson-receipts.sh`, on the host and in the Codex sandbox, and Checks 3 to 6 pass on it. Twenty-seven altered stand-ins each turned their named case red, among them each wait restored for the verifier alone. Author scratch, not committed: `mut385.py`, `mut385.log`, `mut385b.py`, `mut385b.log`, `mut385c.py`, `mut385c.log`.
- **Residual risk:** The timing cases judge a difference of 5 seconds against waits of ten, so a new wait of a few seconds would pass them. Criterion 4 covers it. The existing smokes stub out the hand-over in the real spawn scripts, so that join rests on reading both callers and on this test driving the two verbs. The accepted losses are those of the crash table; at the base a launcher that dies before it publishes the pid loses the exposure too. `scripts/panel-receipts-contract-smoke.sh` is red on the base, because panels write no receipts, and is not a Check.
- **Preparation receipt:** Harness card. Seats checked, both spawn scripts and every caller of the script read, base red, stand-in green and mutants recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Panel receipts (card 193), the rule for breaking a stale lock, and the waits of the verbs that run after a role has finished.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one script and one documentation passage. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Python 3, jq and yq. The frozen test takes about three and a half minutes on the base, where it sits through the waits, and a few seconds once they are gone. Run it in the foreground. Repositories and homes are disposable. No network or live credentials.
