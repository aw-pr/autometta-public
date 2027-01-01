# Stage card 512: The fleet picture shows a watcher that has gone quiet

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/512-fleet-picture-silent-watcher
- **Source:** Harness reviews of 29 and 31 December 2026. Operator, 29 December: "yes to all as recommended, card the trigger and standing yes". Operator, 31 December, on the batch plan: "Yes to all please and take your recomednations".
- **Proposal:** P-20261229-2eac
- **Also closes:** P-20261229-f7ae
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/lib/fleet_watch.py, docs/observability.md, scripts/fleet-picture-silent-watcher-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one read-only script with every rule settled in tables. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at 1becc171, no blockers; five gaps frozen

## Surfacing concern

On 29 December 2026 the fleet watcher's chat was silent from 00:25Z to 08:46Z with a live lease. A permission prompt on its own Bash call held the turn open, so its check-in timer could not fire. A repo's orchestration chat froze the same way at 00:07Z. The picture showed both as live.

The picture also prints every pause that is not a quota reserve as `provider limit`, so a repo waiting for a scheduled start read as a quota problem.

## What the transcripts show

A held prompt and a long command both look like a call with no result. Claude Code tells them apart: it writes a `call-started` row, with the call's id in `toolUseId`, once a call has permission to run. In the 29 December transcript that row is stamped 08:46Z, eight hours after the call. Some calls that never ask, mostly read-only ones, get no such row, but a foreground shell command is cut off at ten minutes.

Measured on this machine's transcripts from Claude Code 2.1.352 to 2.1.358: of 25,040 calls other than `AskUserQuestion`, five had neither started nor returned after 15 minutes. Four waited between 4.7 and 9.6 hours, the two above among them. The fifth was queued behind a running call in the same message. The row is not a documented format, so the signal says `probably`.

## Objective

The fleet picture shows how long ago the fleet owner last took a turn, raises a signal when that passes two check-in intervals, names any attending chat that is probably held at a permission prompt, and labels each pause by its recorded reason.

## Inputs (read these in your own context)

- `scripts/fleet-picture-silent-watcher-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/fleet_watch.py`: the constants, `transcript_tail`, `open_question`, `owner_view`, `repo_row`, `fleet_picture`, `render`.
- `docs/observability.md`: the passage under "For the whole fleet on one screen".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/fleet_watch.py`: the three tables below.
2. `docs/observability.md`, the same passage: say what the last-turn age is and when it is unknown, and when each new signal is raised (60 minutes, 15 minutes), and that the second is probably a permission prompt.
3. `scripts/fleet-picture-silent-watcher-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

**The fleet owner's last turn.** A turn is a `user` or `assistant` row that carries a message, in the owner's own Claude transcript and not a subagent's (`isSidechain`). Its age comes from the newest dated one, wherever it stands in the file. `transcript_tail` reads the transcript's last 1 MiB, and finding no turn there reads as unknown. The check-in interval is 30 minutes, from `skills/watch-the-watchers/SKILL.md`.

| Fleet owner | `fleet_owner.last_turn_seconds` | Header, after the lease | `fleet-owner-silent` |
| --- | --- | --- | --- |
| Live, last turn 60 minutes ago or less | the age | `, last turn 20m ago` | no |
| Live, last turn more than 60 minutes ago | the age | the same form | yes, subject `last turn 2026-12-29T00:25:18Z` |
| Live, but a Codex owner, no transcript, or no dated turn in it | null | `, last turn unknown` | no |
| Lapsed or none | as today | as today | no; `fleet-owner-missing` as today |

**A held chat.** The signal is `chat-held-at-prompt`. It looks at each live Claude chat that `chat-waiting-on-operator` looks at today, under the repo's scope, and at the live fleet owner, under the scope `fleet`. Only the chat's latest assistant message counts, and a message may span several rows with one `message.id`.

| The latest message's calls | Signal |
| --- | --- |
| One made 15 minutes ago or more has no result and no `call-started` row, and no other call in the message is running | yes, for the oldest such call |
| A call in the message has started and has no result (it is running, and the rest are queued behind it) | no |
| Every call has its result, or a later assistant message exists | no |
| The call was made less than 15 minutes ago | no |
| The call is `AskUserQuestion` | no; `chat-waiting-on-operator` as today |

Its subject is `Bash since 2026-12-29T00:25:18Z, probably a permission prompt`, with the tool's own name. The chat's owner entry carries `held_call`, an object with `tool` and `seconds`. Times in both subjects are whole seconds, rounded down.

**A pause.** The first matching row gives the subject of `paused`, which stays outside the digest.

| `paused_reason` | Subject |
| --- | --- |
| Missing, blank or not text | `reason not recorded` |
| Begins `quota reserve: ` | `quota reserve` |
| Is `scheduled start` or begins `scheduled start: ` | `scheduled start` |
| Equals the `reason` of an entry in `pause_windows`, where the tick records each provider refusal | `provider limit` |
| Anything else | `unrecognised reason` |

`dispatch_pause.window` does not decide it: a refusal during a scheduled start keeps the older record.

## Constraints

- Both new signals are in the digest, because each may be waiting for a person. Their subjects carry a time, never an age, so the digest holds still while nothing changes.
- The two waits are constants. Add no setting or environment variable.
- Every other signal, row field and threshold stays as it is. The script still writes nothing.
- Do not edit `skills/watch-the-watchers/SKILL.md`. Card 513 adds the signals to its table.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/fleet-picture-silent-watcher-contract-smoke.sh
- green: bash scripts/fleet-picture-silent-watcher-contract-smoke.sh not_held reads_only
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh
- green: bash scripts/fleet-watch-waits-for-both-reads-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/review-due-notice-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/fleet-spinup-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **A quiet watcher shows (P-20261229-2eac).** `last_turn`, `silence` and `unknown`: every row of the first table.
2. **A held chat shows (P-20261229-2eac).** `held_prompt`, `not_held` and `held_watcher`: every row of the second table.
3. **A pause is named for what it is (P-20261229-f7ae).** `pauses`: every row of the third table, most of them written by the harness's own code.
4. **Nothing else moves.** `reads_only`, and Checks 3 to 10.
5. **The passage is true.** `docs`, and the verifier reads it against the tables.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/fleet-picture-silent-watcher-contract-smoke.sh`
- **Assertions digest:** `sha256:aae4ccb763942bb463f66cbf2f215a36a2135320ace21375f24d2c6429fb82ee`
- **Oracle proof:** At `a0b780d3` Check 1 exits 1. First failure, `last_turn: fleet_owner.last_turn_seconds is None, not about 1200`. Seven cases are red there, each at its own missing piece. `not_held` and `reads_only` pass as controls. All nine pass on a disposable stand-in of about a hundred lines. Forty single changes to it each turned a case red: both waits moved each way, each kind of row counted wrongly as a turn, an unknown read as silent, a running call or a queued neighbour called held, each subject carrying an age, each signal on the wrong side of the digest, each threshold at its exact second, the oldest call and the newest turn chosen by place instead of time, the held call left off each kind of owner, and each pause label and their order. The pauses in the test are written by `scripts/hold.sh`, `scripts/budget.sh` and the tick's own refusal handler. Author scratch, not committed.
- **Residual risk:** A watcher that is resting on purpose until its session window resets also reads as silent after an hour. A chat running a Claude Code older than the `call-started` row could be named while one long call runs. A held Codex chat is not seen. The tick still raises `fleet-unwatched` only for a missing owner, so a silent one is seen by whoever reads the picture.
- **Neighbours left out:** `scripts/reassessment-smoke.sh`, `scripts/fixer-role-contract-smoke.sh`, `scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh`, `scripts/fleet-run-stop-time-and-keep-awake-contract-smoke.sh` and `scripts/operator-accept-and-role-routes-contract-smoke.sh` also name the picture. They exit 0 on the stand-in and stay out to keep a run of the Checks short. The others strict lint names share only a landed card with one of these files.
- **Preparation receipt:** Harness card. Base red, stand-in and altered stand-ins recorded. The 75 smokes that name the picture or `docs/observability.md`, or that strict lint lists, ran on the uncommitted stand-in: all 75 exit 0. The host was heavily loaded: `fix-collect`, `fleet-fire-parallel`, `tui` and `verifier-tick-wake` failed on the first pass and `fix-loop` was stopped, and each passed on a second run. The rehearsal came before the cold read; only this card, its test and no stand-in code changed after it. `card-test` passed every row on the host and in the Codex sandbox at `f14ac261`; the parent repeats it on the commit that is queued, and `state/card-tests/` holds that receipt. Usage recorded by the parent.

## Out of scope

Escalating a silent owner from the tick. Reading Codex transcripts. Answering or closing a prompt. The tickers' and dashboard's own pause wording.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.5M cache-inclusive tokens per worker/verifier pair. 367-fleet-watch-sees-parked-and-waiting, the same shape in the same file, took 4.6M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Homes, repos and transcripts are disposable stand-ins. Never point the script at a live `$AUTOMETTA_HOME`.

## Correction, 1 January 2027

The frozen fixture wrote the refusal as "You have hit your session limit". Providers write "You've hit your session limit", and card 500 now names a limit only from a closing error in a provider's own form. The two cards were built in separate clones, so this showed first on the merged code. The fixture uses the provider's wording. No assertion or criterion changes.
Digest before `sha256:f98959b4f215796e5609c0bd6e8cb5164f2bdd65ec8b4eb6b970f400f1c5f737`. Digest after `sha256:aae4ccb763942bb463f66cbf2f215a36a2135320ace21375f24d2c6429fb82ee`.
