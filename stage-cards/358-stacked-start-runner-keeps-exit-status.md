# Stage card 358: The stacked-start runner keeps each case's exit status

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/358-stacked-start-runner-keeps-exit-status
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261220-ea5f
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The batch default, Sol 6.2 with Opus 5.6 from the other family. It applies only if the open decision below ends in a dispatch.
- **Open decisions:** none. The whole fix is inside card 206's frozen block, so the orchestrator made it in the commit that adds this card. No worker deliverable is left and the card is closed on that commit without a dispatch, after the cross-family read below.
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `a34f52c6`, card and diff. No blocker: the diff changes only the runner inside card 206's block, the digest and the amendment. Two receipt wordings on card 206 corrected. Noted: the concurrency case accepts a peak between two and eight, so it does not by itself prove the limit of eight, which the diff keeps.
- **Path claims:** scripts/stacked-start-runner-contract-smoke.sh, scripts/stacked-start-contract-smoke.sh, stage-cards/206-stacked-start.md

## Surfacing concern

`scripts/stacked-start-contract-smoke.sh` runs its cases side by side and took each result from `wait PID`. On 20 December that cost card 340 a verifier and a referee round: the smoke exited 1 with an empty case reason while every case was sound.

The cause shown by the card 340 referee, and reproduced on 22 December with the referee's probe: when the shell's own later child is given the pid of a finished case, bash 3.2 drops that case's saved status. The runner's throttle forks such children five times a second. `wait PID` then returns 127, or the status of the child that took the pid. In the reproduction a job that exited 7 read as 0. So the fault has two faces, and the second is worse than the one reported:

- a green case is reported as failed, with no reason;
- a red case is reported as passed.

The mechanism is shown at probe level. Nobody has shown that it is what happened in the card 340 verifier's run.

## Objective

The runner reports what each case did, whatever `wait PID` returns.

## Inputs (read these in your own context)

- `scripts/stacked-start-contract-smoke.sh`, from the `all_cases` list to the END marker.
- `scripts/stacked-start-runner-contract-smoke.sh`, the frozen test.
- `stage-cards/206-stacked-start.md`, the amendment of 22 December 2026.

## Deliverables

1. Done by the orchestrator in the commit that adds this card: the runner in `scripts/stacked-start-contract-smoke.sh`, with the new digest and the amendment recorded in `stage-cards/206-stacked-start.md`. A worker may not edit a frozen block (`docs/dispatch-contract.md`, Separation of powers).
2. `scripts/stacked-start-runner-contract-smoke.sh`, the regression test for the runner, in the same commit.

## Constraints

- No case, assertion, message or case list in card 206's block changes.
- Cases still run side by side, eight at a time at most, with errexit live inside each.
- A case that leaves no status is a failure.

## Checks

- green: bash scripts/stacked-start-runner-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh

## Acceptance criteria

1. `bash scripts/stacked-start-runner-contract-smoke.sh` exits 0. It drives the real runner with stub cases and a `wait` that answers 127 or 0 for every pid.
2. `bash scripts/stacked-start-contract-smoke.sh` exits 0 with every case run and prints `PASS: 206-stacked-start`. It takes about three and a half minutes.
3. A reader from the other family compares card 206's frozen block before and after the commit and confirms that only the runner changed, that a missing status fails, and that the digests in the amendment are the printed ones.

## Contract test

- **Test file:** `scripts/stacked-start-runner-contract-smoke.sh`
- **Assertions digest:** `sha256:ddc530a93442a74b7cce8af4a616b19d0742d4a56a6e15fae97a2228cb572282`
- **Oracle proof:** Red at `c03c05d`, before the amendment: exit 1 at `lost_status_of_a_pass: two passing cases failed when wait lost their status`, with the empty reasons card 340 saw (`adm-ok: ;adm-no-dep:`). Run alone, `replaced_status_of_a_fail` and `killed_case_is_not_a_pass` also fail there, because the smoke printed PASS over a case that exited 7 and over one that was killed. `honest_wait`, `errexit_is_live` and `eight_at_a_time` are regression controls and pass before and after. All six pass on the amended runner. Mutants of the amended runner failed where they should: status never written (`honest_wait`), the case run as a condition so errexit is off (`errexit_is_live`), one or twenty jobs at a time (`eight_at_a_time`), a missing status ignored (`killed_case_is_not_a_pass`).
- **Residual risk:** The test simulates the reuse with a `wait` function. Forcing a real one takes about 70,000 forks and over a minute, too much for a smoke on a machine that runs live work.
- **Preparation receipt:** Harness card. Seat check, claims closure, red before the amendment, green after it, mutants and the full stacked-start run done. The parent records the cold read and usage.

## Out of scope

- The cases themselves, and how long the smoke takes.
- Other smokes. No other script under `scripts/` throttles with `jobs -p`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens if the operator asks for a dispatch; none otherwise.

## Dispatch envelope

If dispatched, both seats run both Checks from the checkout root and record revision, command, exit status and output. Missing evidence fails. Put unrelated findings in `additional_findings`.

## Family-specific notes

Both smokes run offline in temporary directories and start no agent. Neither calls `ps` or `pgrep` itself.
