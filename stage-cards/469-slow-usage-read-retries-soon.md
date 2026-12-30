# Stage card 469: A slow Claude usage read is tried again soon, with more time

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/469-slow-usage-read-retries-soon
- **Source:** Weekly review, 27 December 2026.
- **Proposal:** P-20261225-99e4
- **Also closes:** P-20261225-f61b, in part: the red `scripts/claude-usage-segments-smoke.sh` only
- **Approval:** The operator, 27 December 2026, asked which weekly-review decisions they approve: "All as recommended (Recommended)". The scope recorded for P-20261225-99e4: "record the failure cause, longer timeout or shorter first back-off when far below the reserve". For P-20261225-f61b: "give every red smoke an owner or recorded reason".
- **Capabilities:** quota
- **Path claims:** scripts/quota-window.py, docs/observability.md, docs/tick-loop.md, scripts/slow-usage-read-retries-soon-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Frontier tier on the worker because the operator asked for the stronger models while quota is plentiful (P-20261222-7aa8). Medium effort: a narrow change to one reader with every number given. Opus 5.6 judges from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 8325800e; six findings folded in

## Surfacing concern

The tick asks Claude Code for its usage when the last reading is over ten minutes old. The read gives up after 15 seconds and nobody tries again for five minutes, and until a read succeeds every Claude dispatch is held. On 25 December 2026 the controller's tick log has the reading stale from 12:54Z to past 13:06Z, with load averages of 80 to 109 and real use at 8% of the week. "snapshot stale" lines appear on five of the six days from 22 to 27 December, up to 24 in a day. At a load average of 36 to 39 the same command took 5 to 8 seconds on 27 December, so 15 seconds is close to the edge on a busier Mac. The cause is inferred: the reader throws it away.

A second fault sits in the same function. Since `68aa76cc` a reply with no session line is accepted, because some plans have none. But a session line that is there and cannot be parsed is skipped in the same way, so the reading comes out as known with no five-hour window, and the five-hour gate sees headroom nobody read. `scripts/claude-usage-segments-smoke.sh` is red for this reason.

## Objective

A Claude usage read that timed out while the last reading was low is tried again after a minute with more time, the back-off record says why a read failed, and a session line the reader cannot parse makes the reading unknown.

## Inputs (read these in your own context)

- `scripts/slow-usage-read-retries-soon-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/quota-window.py`: `read_claude`, `claude_in_backoff`, `read_claude_live`.
- `docs/observability.md`, the paragraph that names `claude-live-backoff.json`; `docs/tick-loop.md`, the sentence on "the five-minute back-off".

## Rules

`claude-live-backoff.json` keeps `failed_at` and gains `cause`:

| `cause` | When |
|---|---|
| `timeout` | the command was still running at its time limit |
| `exit` | the command ended with a non-zero status or by a signal |
| `unrecognised` | the command succeeded and its reply is not JSON, has no text result, has no weekly line, or has a session line the reader cannot parse |

A **low** last reading is a `claude.json` whose windows are valid and all at 50% used or less, however old it is. An absent one is not low, and nor is a malformed one: anything `read_snapshot` already refuses, a missing `source` or `fetched_at` included. The reserve holds new work at 80% used by default, so 50 is far below it. The line only decides how soon to ask again, and never admits a card.

| Last failure | Last reading | Next read after | Time limit of that read |
|---|---|---|---|
| none | any | at once | 15 seconds |
| first `timeout` | low | 60 seconds | 45 seconds |
| second or later `timeout` in a row | low | 300 seconds | 45 seconds |
| `timeout` | not low | 300 seconds | 15 seconds |
| `exit`, `unrecognised`, or a record with no `cause` | any | 300 seconds | 15 seconds |

- A good reading published after the failure, whoever wrote it, ends the run of failures: when the reading's `fetched_at` is later than `failed_at`, the record counts as no failure, and the next timeout is a first one.
- 300 stands for `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS` where it is set. The 60 second wait is never longer than that setting, and zero still means no back-off and no record.
- A session line is a line of the reply that starts with `Current session`, leading spaces aside. If one does not match the usage pattern, the read fails. A reply with no such line stays valid.

## Deliverables

1. `scripts/quota-window.py`: the rules above.
2. `docs/observability.md`: in the paragraph that names `claude-live-backoff.json`, the three causes, the 50% line, the one minute retry and its 45 seconds, and that a session line that cannot be parsed fails the read. Two to four sentences.
3. `docs/tick-loop.md`: the prior reading decides admission "during the back-off after failure", since it is no longer always five minutes.

## Constraints

- A failed or held-back read returns what it returns today: the last snapshot if it is still current, otherwise `unknown` with no windows. An old number never reaches a caller as a current one.
- No change to the reserve, a pace rule, an admission rule or `AI_QUOTA_STALE_SECONDS`, and none to the Codex reader.
- One read makes one attempt. No loop, no sleep and no background job.
- No change to `scripts/claude-usage-segments-smoke.sh` or any other existing test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/slow-usage-read-retries-soon-contract-smoke.sh
- red: bash scripts/claude-usage-segments-smoke.sh
- green: bash scripts/claude-usage-weekly-only-smoke.sh
- green: bash scripts/claude-usage-read-contract-smoke.sh
- green: bash scripts/quota-follow-ups-contract-smoke.sh
- green: bash scripts/quota-window-smoke.sh
- green: bash scripts/quota-unknown-hold-smoke.sh
- green: bash scripts/quota-pace-smoke.sh
- green: bash scripts/codex-live-quota-smoke.sh
- green: bash scripts/codex-card-quota-smoke.sh
- green: bash scripts/reserve-default-smoke.sh
- green: bash scripts/quota-hold-visibility-contract-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The cause is on record (P-20261225-99e4).** `cause`: each row of the first table, by a real failing command.
2. **A slow read is tried again soon.** `retry`: nothing at 45 seconds, and at 65 a reply that takes 22 seconds is accepted. `second-timeout`: the retry stops at 45 seconds, the full wait follows, and the read after that takes a reply of 36 seconds. `new-streak`: a good reading from another publisher makes the next timeout a first one.
3. **Only when that is safe and useful.** `low-line`: 50 is low, 51 in either window is not, and nor is a reading that is absent, not JSON or without a source; a read after a high one keeps the 15 second limit. `other-causes`: the other causes and a record with no cause are held at 65 seconds and read again at 305. `setting`: a real failure under 20, 7200 and 0 seconds; zero leaves no record.
4. **Unknown stays unknown.** Every case above checks that a failed or held-back read is `unknown` with no windows. `session-line`: four session lines that cannot be parsed, one of them indented, each give `unknown`, cause `unrecognised` and an untouched snapshot; a reply with no session line stays known. Check 2 passes, and Check 3 still does.
5. **Told.** `docs`, and the verifier compares both documents with the rules above.
6. **What stays.** The verifier cites, from the diff, that no line of the reserve, pace, admission or Codex code changed, and that one call of the reader starts the command at most once. Every Check after the second passes.
7. **Scope.** Judged by the verifier with `git diff --name-only HEAD` and `git status --short --untracked-files=all` in the run worktree, new files included: only the files in Path claims changed, the harness's own `state` link aside, and `scripts/check-contract-test-gate.sh print` on the frozen test prints the digest below.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/slow-usage-read-retries-soon-contract-smoke.sh`
- **Assertions digest:** `sha256:7a70a4dd2b1367f7f1801702ecec5de270f030d9b79eccbd2131f2a5de9ae061`
- **Oracle proof:** Red on `8aa16f45`: exit 1, first at `cause recorded for exit: got [null], want [exit]`. A minimal stand-in passes all nine cases on the host. Before the cold read's findings were folded in, 19 mutants, each without one rule, all turned their case red. The logs are author scratch, not committed: `t469.log`, `mut469-loaded.log`.
- **Residual risk:** No case runs the real CLI. Whether 45 seconds is enough at a load average near 100 is an estimate from the 5 to 8 seconds measured near 38. The new `cause` field will show it. A tick can now spend 45 seconds on this read, at most once per wait.
- **Neighbours left out:** The other smokes strict lint names share only a file with this change, none of them runs the Claude reader or reads the changed sentences, and they stay out to keep a run of the Checks short.
- **Preparation receipt:** Harness card. Seats, callers of the reader, base red, stand-in, mutants and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- Asking for a new reading before the old one goes stale.
- The other red smokes that P-20261225-f61b names.
- Showing the cause in `autometta status` or the tick log.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one function and two documents. The nearest landed cards, 208-claude-quota-self-read and 214-quota-follow-ups, took 1.8M and 1.3M on the same reader. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Worker and verifier: run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is the copy of this card inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The contract test takes about four minutes. Colours in Checks describe the base; the candidate must exit 0 on all of them. A Check that times out on a busy host is run again alone, and both runs are recorded. Record revision, command, exit status and last line for each. Do not edit the frozen block, and leave the change uncommitted.

## Family-specific notes

None. Everything runs offline against a stand-in command in temporary directories.
