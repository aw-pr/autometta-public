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
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 65332705; findings folded in at the commit titled "card(405): fold in the cold read": the dead holder's message, the stream of the notice, a setting refused before the lock with and without `--locked`, empty, zero-padded and largest values, and tighter time limits.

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
| Lock free | As today. No wait and no waiting notice |
| Lock left by a dead holder | As today: `acquire_repo_lock` reclaims it and prints its `stale tick lock for ...` line. No wait and no waiting notice |
| Lock held | Print `waiting up to N seconds for the repository lock` once on stderr, never on stdout, and keep trying |
| Lock clears in time | The card is queued, or `exists:` if another process queued it during the wait |
| Still held after N seconds | The refusal of today: same last line, exit 1, state file and the holder's lock untouched |
| `--locked` | Never waits. With a valid setting, same checks and exits as today, 10 for a duplicate included |

2. The setting `AUTOMETTA_ADD_STAGE_LOCK_WAIT_SECONDS` gives N. It is checked first, on every call, `--locked` included, although `--locked` does not use it.

| Value | Result |
| --- | --- |
| Unset or empty | N is 60 |
| Digits, 0 to 3600. Leading zeroes are allowed and the number is decimal: `08` is 8 | N is that number. 0 refuses at once, without the waiting notice |
| Anything else: a sign, a fraction, a unit, a space, a word, or more than 3600 | Exit 1 with the name and the value on stderr, before the lock is asked for and before any write |

3. The digests recorded on the stage are those of the card as it is once the lock is held. Today they are read before the lock, which was harmless without a wait.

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

The worker and the verifier run all eight Checks from the checkout root, one at a time. Named cases belong to Check 1.

1. **Admission waits (P-20261222-d9bf).** `waits` clears the lock after four seconds, with no setting: the notice says 60, once and on stderr, and the card is queued once. `queued_by_another` answers `exists:`.
2. **The wait is bounded.** `bounded` sets 3 and then 8 seconds. The refusal comes no more than 1.1 seconds early and no more than 5 late, measured between the notice and the refusal. The five seconds are for a busy host, where one attempt at the lock starts several processes. A late run is repeated, up to three in all. `zero` refuses without a sleep.
3. **The setting.** `setting` covers empty, zero-padded and largest values. `invalid` has seven bad values, each with and without `--locked`, against a lock helper that records its calls: none is made.
4. **What is queued is the card under the lock.** `card_read_after_the_wait` edits the card during the wait and finds both digests of the edited card on the stage.
5. **Nobody else's lock is touched.** `interrupted` ends the wait with SIGTERM. The refusal cases check the holder's lock as well.
6. **Nothing else changes.** `controls`: a free lock, a dead holder, whose reclaim line is still printed, and `--locked`. Checks 3 to 8 stay green.
7. **By reading.** No case waits out the default minute. The verifier cites the lines that show one value, 60 when unset, feeding both the notice and the end of the wait.
8. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed.

The named cases and Checks settle criteria 1 to 6. Criteria 7 and 8 are the verifier's own. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/add-stage-waits-for-the-lock-contract-smoke.sh`
- **Assertions digest:** `sha256:9bc531d72e15e95952ab33e3877c3629c3ae87694174c069bb5338669c6ed65f`
- **Oracle proof:** At `dd62d7bc`, Check 1 exits 1. First failure, `waits: add-stage exited 1 on a held lock` with today's refusal. `bounded`, `setting`, `card_read_after_the_wait`, `queued_by_another` and `interrupted` fail because nothing waits, and `invalid` because the setting is not read. `zero` and `controls` are controls and pass on the base. All nine cases pass on a disposable stand-in, on the host and in the Codex sandbox (`ct-stand405.log`). Thirty-eight altered stand-ins turned their named case red (`mutants-405.log`). The logs are author scratch, not committed.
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
