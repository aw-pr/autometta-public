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

Whoever records removes the launch directory.

### The ledger lock

| At the moment of recording | Result |
| --- | --- |
| The lock is free | Appended to the ledger, as now |
| The lock is held | Set aside under `state/lesson-receipts/` with its dispatch already resolved, and no wait |

The next writer that holds the lock, or the next `reconcile` or read, merges what was set aside before it adds anything of its own. Attempt numbers therefore follow dispatch order.

## Constraints

- No change to `scripts/spawn-worker.sh`, `scripts/spawn-verifier.sh` or `scripts/tick.sh`. The arguments of both verbs stay as they are.
- "Waits" means waiting for another process: the pid file, the lock, or anything that sleeps or polls. Reading the state file and the ledger is ordinary local work and may stay.
- `bind-worker`, `worker-applied`, `consume`, `reconcile` and `outcomes` run outside the hand-over and keep their ten-second lock wait.
- Receipts stay observational. Any failure still starts the provider, with its own arguments and exit status.
- A set-aside file holds ids, never advice text.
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
2. **Nothing lost.** `lock_kept` and `pid_late` record one exposure under the right dispatch, even when the stage has moved on. A set-aside file holds no advice text. `attempt_order` numbers a set-aside attempt before the next one. `verdict_joins` joins a verdict to exposures that were set aside.
3. **Ordinary behaviour is kept.** `before_provider`, `refused_launch`, `fail_open`, `dry_run` and `later_verbs_wait`, and Checks 3 to 6. The last holds the lock for 1.5 seconds and expects `bind-worker` and `consume` to wait for it.
4. **Source review.** The verifier cites the lines that show: no sleep, poll or lock wait of any length is reachable from `handover` or `launched`; each side leaves its half before it looks for the other's; two recorders cannot both write the exposure; and a crash between the merge and the removal of a set-aside file neither loses nor doubles it.
5. **Guidance.** The verifier compares the edited passage of `docs/learning-log.md` with each row of both tables.
6. **Scope.** The verifier compares the working tree with the run worktree's `HEAD`, new files included. Only claimed paths changed.

The listed cases are the whole of criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/receipt-handover-never-waits-contract-smoke.sh`
- **Assertions digest:** `sha256:bb74a508b9e40cabbf8a1af869e3fb9ce9732755d663f3343585bd9859efff21`
- **Oracle proof:** At `d640c2e4` Check 1 exits 1. First failure, `lock_wait: a held ledger lock at the worker hand-over added 10.9 seconds before the provider started`. `pid_wait` reports 12.2 seconds. `lock_kept`, `pid_late`, `launcher_under_lock` and `verdict_joins` find no exposure at all, and `attempt_order` finds the second attempt numbered 1. The five controls pass. All 12 cases pass on a disposable stand-in confined to `scripts/lesson-receipts.sh`, on the host and in the Codex sandbox, and Checks 3 to 6 pass on it. Twenty-one altered stand-ins each turned their named case red, among them each wait restored for the verifier alone. Author scratch, not committed: `mut385.py`, `mut385.log`, `mut385b.py`, `mut385b.log`.
- **Residual risk:** The timing cases judge a difference of 5 seconds against waits of ten, so a new wait of a few seconds would pass them. Criterion 4 covers it. The existing smokes stub out the hand-over in the real spawn scripts, so that join rests on reading both callers and on this test driving the two verbs. A launcher that dies between starting the role and calling `launched` still loses that exposure, as it does today. `scripts/panel-receipts-contract-smoke.sh` is red on the base, because panels write no receipts, and is not a Check.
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

Bash, Python 3, jq and yq. The frozen test takes about two and a half minutes on the base, where it sits through the waits, and a few seconds once they are gone. Run it in the foreground. Repositories and homes are disposable. No network or live credentials.
