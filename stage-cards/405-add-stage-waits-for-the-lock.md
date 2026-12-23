# Stage card 405: Admission waits for a tick instead of refusing at once

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/405-add-stage-waits-for-the-lock
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-d9bf
- **Capabilities:** orchestration
- **Path claims:** scripts/add-stage.sh, scripts/add-stage-waits-for-the-lock-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for one bounded wait in one script. Opus 5.6 independently checks that the wait never takes or drops another process's lock.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

A tick holds a repository's lock for the length of its visit. During that time `scripts/add-stage.sh` exits 1 at once with `repository is locked; retry after the lock clears`. On 22 December 2026 cards 367 and 368 were refused that way and went in on a retry 20 seconds later. Every admission since has been wrapped in a retry loop by hand.

## Objective

A card queued while a tick visits the repository is admitted when the visit ends, without a retry by the caller.

## Inputs (read these in your own context)

- `scripts/add-stage-waits-for-the-lock-contract-smoke.sh` (frozen). Read it first.
- `scripts/add-stage.sh`: `main`.
- `scripts/subscribers.sh`: `acquire_repo_lock`, `release_repo_lock`, to read only.
- `scripts/install-homebrew-local.sh`: the lock loop under `AUTOMETTA_INSTALL_LOCK_WAIT_SECONDS`, as a pattern.

## Deliverables

1. `scripts/add-stage.sh`: when the lock is held, wait for it and then go on as usual.

| Situation | Result |
| --- | --- |
| Lock free, or its holder is dead | As today. No wait and no message |
| Lock held | Print `waiting up to N seconds for the repository lock` once on stderr and keep trying |
| Lock clears in time | The card is queued, or `exists:` if another process queued it during the wait |
| Still held after N seconds | The refusal of today: same last line, exit 1, state file and the holder's lock untouched |
| `AUTOMETTA_ADD_STAGE_LOCK_WAIT_SECONDS` unset | N is 60 |
| Set to a whole number | N is that number. 0 refuses at once, without the message |
| Set to anything else | Exit 1 with the name and the value, before any lock or write |
| `--locked` | Never waits. Same checks and exits as today, 10 for a duplicate included |

2. The digests recorded on the stage are those of the card as it is once the lock is held. Today they are read before the lock, which was harmless without a wait.

## Constraints

- An interrupted wait leaves the holder's lock and the state file alone.
- No change to `scripts/subscribers.sh`, whose lock functions the tick shares, to `scripts/phat-controller.sh`, which card 395 owns, to `scripts/tick.sh` or to any other frozen test.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/add-stage-waits-for-the-lock-contract-smoke.sh
- green: bash scripts/add-stage-waits-for-the-lock-contract-smoke.sh zero controls
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/pipeline-eligibility-is-explained-contract-smoke.sh queue-two-roots
- green: bash scripts/pipeline-eligibility-is-explained-contract-smoke.sh queue-quiet
- green: bash scripts/worktree-readiness-contract-smoke.sh
- green: bash scripts/gate-smoke.sh

## Acceptance criteria

The worker and the verifier run all eight Checks from the checkout root, one at a time. Named cases belong to Check 1, which takes about 75 seconds because `default` waits out the real default.

1. **Admission waits (P-20261222-d9bf).** `waits` clears the lock after four seconds, with no setting, and the card is queued once. `queued_by_another` answers `exists:`.
2. **The wait is bounded.** `bounded` (3 seconds), `default` (60) and `zero` refuse as today. `invalid` has four bad values.
3. **What is queued is the card under the lock.** `card_read_after_the_wait` edits the card during the wait and finds both digests of the edited card on the stage.
4. **Nobody else's lock is touched.** `interrupted` ends the wait with SIGTERM. The refusal cases check the holder's lock as well.
5. **Nothing else changes.** `controls`: a free lock, a dead holder and `--locked`. Checks 3 to 8 stay green.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed.

These cases are the whole of criteria 1 to 5. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/add-stage-waits-for-the-lock-contract-smoke.sh`
- **Assertions digest:** `sha256:1d4b81848848980722daf4f4a2e837a695aa9cae529817d0387c34a75ef59c7c`
- **Oracle proof:** At `dd62d7bc`, Check 1 exits 1. First failure, `waits: add-stage exited 1 on a held lock` with today's refusal. `bounded`, `default`, `card_read_after_the_wait`, `queued_by_another` and `interrupted` fail because nothing waits, and `invalid` because the setting is not read. `zero` and `controls` are controls and pass on the base. All nine cases pass on a disposable stand-in, on the host and in the Codex sandbox (`ct-stand405.log`). Twenty altered stand-ins turned their named case red (`mutants-405.log`). The logs are author scratch, not committed.
- **Residual risk:** Two waiting admissions take the lock in no fixed order, so cards queued at the same moment from two shells can enter in either order. Today one of them is refused. A visit longer than 60 seconds is still refused.
- **Preparation receipt:** Harness card. Seats checked, claims closed over the callers of `add-stage.sh`, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

- `phat-controller.sh queue-card` and the other verbs, which take the lock themselves and still refuse at once.
- Telling the run-design skill to record a card event only after `added:`, which the proposal also asks for. That is skill text for a card that owns the skill.
- P-20261222-c241, registering the run's chat when a run is queued. The per-run wake slot is not on this base.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair, for one bounded wait. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Subscribers and homes are disposable. No network or live credentials.
