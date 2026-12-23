# Stage card 392: A worker stopped by a provider limit carries on where it was

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/392-limit-resume
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261127-a4d1
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 391-fleet-fire-parallel
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to dispatch and recovery shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent
- **Scope:** scripts/tick.sh, scripts/spawn-worker.sh, scripts/requeue-stage.sh, docs/tick-loop.md, docs/lessons.md, scripts/limit-resume-contract-smoke.sh

## Surfacing concern

A worker that meets a provider limit after its first minute has its files pinned on a `wip/` ref. The next dispatch then ignores them and starts the stage again from the base branch. The controller's logs for 8 to 23 December 2026 show five such workers in four repos, all Claude at the five-hour limit. Each stage was then built twice.

The tick also removes the interrupted worktree within seconds of pinning it, because the pinned work is safe to reap. Keeping the worktree, as the proposal asks, would mean changing the reaper. Rebuilding it from the pin does not.

## Objective

After the pause, the next dispatch of a Claude worker stopped by a limit resumes that worker's own session, in the same worktree path, with its files as it left them.

## Settled decisions

1. **Claude workers only.** `codex exec resume` (codex-cli 0.180.0) lists no `--sandbox`, `-C` or `--add-dir` option, and whether a resumed session keeps `workspace-write` cannot be shown without a model call. The sandbox is the role boundary, so a Codex worker starts afresh as today. No Codex worker was stopped this way in the period above.
2. **A resume is the same attempt but a new worker start.** It stamps a new `started_at`, gets a full worker wall clock and is charged only its own tokens. It does not change `auto_retries`, `consecutive_failures` or the card's `Recovery attempt`. The existing `limit_rewinds` ceiling of 2 bounds it.

## Inputs (read these in your own context)

- `scripts/limit-resume-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: the provider-refusal block in `_process_repo_locked`, `dispatch_pending_stage_if_available`, `ensure_run_worktree`, `preserve_failed_work`, `pin_committed_run_tip`, `spawn_worker_for_stage`.
- `scripts/spawn-worker.sh`: `main`, the `claude` branch.
- `scripts/budget.sh`: `budget_transcript_dir`.
- `scripts/requeue-stage.sh`: "Trap 1".
- `docs/lessons.md`, headless gotcha 23.

Earlier cards change `scripts/tick.sh` before this one. Find these by name, not by line.

## Deliverables

1. `scripts/spawn-worker.sh`: a fresh Claude worker start chooses its session id (`claude --session-id UUID`) and records it with a digest of the card.
2. `scripts/tick.sh`: when a limit exit is pinned and rewound, add the run branch tip and the stage's `dispatch_base_tip` to that record.
3. `scripts/tick.sh` and `scripts/spawn-worker.sh`: when the stage is next dispatched on its own, resume if the table below allows it.
4. `scripts/requeue-stage.sh`: a requeue drops the record.
5. `docs/tick-loop.md` (the "Provider-limit refusal" paragraph) and `docs/lessons.md` (gotcha 23): say when a worker is resumed.

## Constraints

Keep the record in a file under `state/`, not in `state/state.yaml`, whose schema is closed.

**When to resume.** All must hold. Otherwise the stage starts afresh exactly as today, and one tick-log line gives the reason if there was a limit record.

| Condition | Why |
|---|---|
| The worker is Claude and its last limit exit was pinned and rewound | Settled decision 1 |
| The session's transcript file exists | the CLI refuses an id it has no transcript for |
| The recorded commit exists and contains the recorded base | the files must be recoverable |
| The recorded base is still on the base branch | a stacked start or rewritten base cannot be landed from |
| The card's bytes are unchanged since that worker started | the session has read the old card |
| The stage has not been requeued | a requeue means start again |
| The stage is dispatched by `dispatch_pending_stage_if_available` | a pair tail or stacked start is cut from a different commit |

**What a resume does.**

| Part | Rule |
|---|---|
| Gates | every hold, quota, budget, network and route gate runs first, unchanged |
| Worktree | same path, built through `ensure_run_worktree` from the recorded commit |
| Branch | `HEAD` and `dispatch_base_tip` are the original base; all the worker's changes are uncommitted, so the verifier sees the whole stage and the `wip` commit never lands |
| `state/` | the shared link holds, and files the repo tracks under `state/` do not show as deleted |
| Command | `--resume ID` with the same model, effort, permission, output and MCP flags; no `--session-id`, `--fork-session` or `--continue` |
| Prompt | short: a usage limit stopped you, carry on; names the card, the worktree and the envelope to write; says ignored files that are not deliverables may be gone and nothing left running survived |
| Log | the worker log starts again, so the old limit line is not matched twice |
| Finish | the envelope goes to a separate verifier, as after any start |

**A resumed worker that stops again without an envelope.** The first matching row applies.

| Exit | Result |
|---|---|
| At a limit, within 60 seconds of the resume | rewound and not counted, as today; the next dispatch resumes from the same recorded commit |
| At a limit, later, `limit_rewinds` below 2 | pinned and counted, as today; the record moves to the new commit |
| At a limit, later, `limit_rewinds` at 2 | stalls as a failure, as today; an automatic retry requeues, so it starts afresh |
| No limit, within 60 seconds of the resume | the CLI refused the resume: the record is dropped and the stage returns to `pending` with no failure, retry or halt, so the next dispatch starts afresh |
| Anything else | today's path for a dead worker |

- Any fresh worker start replaces or removes the record.
- `ensure_run_worktree` called as it is today still cuts from the base branch: `scripts/limit-refusal-keeps-work-smoke.sh` freezes that.
- Do not change `scripts/usage-limit.sh`, `scripts/reap-worktrees.sh`, `scripts/budget.sh`, any schema, any template or any existing smoke. A verifier, fixer or referee is never resumed.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh controls
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh
- green: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/requeue-reset-smoke.sh
- green: bash scripts/mcp-isolation-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/run-worktree-state-symlink-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. P-20261127-a4d1: in `bash scripts/limit-resume-contract-smoke.sh`, all seven risk cases print PASS: `resumes-with-its-files`, `resume-keeps-the-start-flags`, `resume-is-charged-and-verified`, `refused-resume-is-tried-again`, `rejected-resume-starts-afresh`, `limit-bound-still-holds` and `docs-describe-the-resume`. Base: red at `resumes-with-its-files`.
2. In the same run the controls `what-cannot-resume-starts-afresh`, `codex-starts-afresh` and `gates-come-first` print PASS, the run exits 0 with ten PASS cases, and `scripts/check-contract-test-gate.sh print` on the file prints the digest below. The remaining Checks exit 0.
3. `git diff --name-only <dispatch-base-sha>`, with the recorded SHA, lists only Scope paths and the card outside `state/`. From the diff, cite the line that enforces each row of the three tables. No case covers a missing recorded commit, a pair tail or stacked start, a worker that made its own commits, the tick-log reason for a fresh start, the restarted worker log, or a verifier, fixer or referee never being resumed: judge those by reading, and fail this criterion if the code contradicts the card.

These named cases are the whole of criteria 1 and 2. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/limit-resume-contract-smoke.sh`
- **Assertions digest:** `sha256:21a6cb068f96c8f180fc63c5a929246db352f5c216f25c9749e875e5bc66d9c8`
- **Oracle proof:** At `dd62d7bc` the smoke exits 1: all seven risk cases fail and the three controls pass. First failure: `resumes-with-its-files: the second start did not resume session`. An uncommitted scratch stand-in passed all ten on the host and in the Codex sandbox. With card 391's stand-in alone it is still red, and with both stand-ins both cards' tests pass. Twenty-five mutants each failed at the intended case: the pin left in history, work discarded, a new base, tracked `state/` files deleted, `--continue`, a forked session, the opening prompt again, a dropped effort flag, the old clock, an uncounted limit, the verifier skipped, a refusal that forgets the record, a second limit that keeps the first commit, a first refusal at once resumed, no check of the transcript, card, base or requeue, Codex resumed (three edits together, because the transcript check alone also stops it), gates bypassed, a refused resume that stalls, repeats or counts as a failure, and no text in either document. Receipts `mut392.log` and `reg392.tsv` are author scratch, not committed.
- **Residual risk:** `claude` is a stub that follows the flags in `claude --help` (2.1.357): no case proves that the real CLI resumes a session cut off by a limit. If it refuses at once, the stage starts afresh at the next dispatch. The first turn of a resume reads its transcript without a warm cache. Ignored files that are not declared deliverables are not pinned, so a resumed worker may have to rebuild them.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. Replay `autometta card-test` on the build clone once card 391 has landed there. The parent records the final replay and usage.

## Out of scope

- Resuming a Codex worker, or any verifier, fixer or referee.
- Sharing one session window between repos, so fewer workers meet the limit at all.
- The reaper, the limit patterns, the 60 second bound and the ceiling of 2.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on throwaway repositories in temporary homes. Stubs stand in for `claude`, `codex` and `op-fetch`. No network or provider access is needed.
