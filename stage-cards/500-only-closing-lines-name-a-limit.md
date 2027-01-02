# Stage card 500: Only the error a seat closed on can name a provider limit

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/500-only-closing-lines-name-a-limit
- **Source:** Harness review. Operator, 31 December 2026, shown the plan for this batch with a recommendation for each decision: "Yes to all please and take your recomednations".
- **Proposal:** P-20261230-f325
- **Approval:** the operator, 31 December 2026, after being asked whether this card may change the frozen tests of cards 168 and 438, with yes recommended: "okay take you recoendation and run yolo". Earlier that day, asked to approve four recommendations with this proposal among them: "yes lets do all those"
- **Depends on:** 499-dead-worker-log-is-kept
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/usage-limit.sh, scripts/tick.sh, scripts/requeue-stage.sh, schemas/state.yaml.json, docs/tick-loop.md, scripts/closing-lines-name-a-limit-contract-smoke.sh, scripts/limit-refusal-keeps-work-smoke.sh, stage-cards/168-a-limit-refusal-keeps-the-work.md, scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh, stage-cards/438-smokes-ignore-load-and-the-clock.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The tick decides here whether a repo pauses, a stage retries or a failure is counted. A miss either burns attempts against a shut window or parks a repo for nothing. Astra 6.3 at medium effort, because the rules are settled below. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at 865d024b, no blockers. Three gaps, all closed

## Surfacing concern

On 30 December a Codex verifier in emergence-lab lost its connection: 502, no such host, after five reconnects. The tick searches the whole log for limit wording, found a browser flag the seat had printed, `--disable-frame-rate-limit`, and paused the repo for an hour. The pause hid a network fault and cost the next card its night. Other repos have been paused by a quoted note about a session limit and by a card's own wall-clock line. Card 290 left out numbered source lines and content refusals, not the rest.

## Objective

A limit pauses the repo only when it is the error the seat died of. A seat that died of a lost connection starts again after five minutes, and nothing is counted as a failure.

## Inputs (read these in your own context)

- `scripts/closing-lines-name-a-limit-contract-smoke.sh` (frozen). Read it first.
- `scripts/usage-limit.sh`, whole.
- `scripts/tick.sh`: `handle_limit_refusal`, `account_interrupted_role`, `record_limit_resume`, `select_next_dispatchable_stage`, and the two places in `_process_repo_locked` that call `usage_limit_hit`.
- `scripts/requeue-stage.sh`: the fields a requeue clears.
- `docs/tick-loop.md`: "**Provider-limit refusal.**".
- `scripts/provider-error-classification-contract-smoke.sh`, card 290's test. Its cases stay as they are.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/usage-limit.sh`: find the **closing error** of a log and classify that line alone. It is the last line left after these are set aside, wherever they stand:

| Set aside | Shape |
| --- | --- |
| Blank lines, and a carriage return at a line's end | |
| Claude's token trailer | `Total tokens: 72816` |
| Codex's token trailer, both lines together | `tokens used`, then a number such as `72,816`. Either line alone is an ordinary line |
| Codex hook lines | begin `hook: ` |
| Claude's session-end hook error, printed after its trailer | begins `SessionEnd hook [` |
| Codex trace lines | a UTC timestamp, then `ERROR` or `WARN` |

That line is an error only if it opens as one, in any letter case. An indented, quoted, bulleted or numbered line does not, and neither does the seat's own prose.

| Opening | Printed by |
| --- | --- |
| `ERROR: ` | Codex |
| `You've hit your ` or `You've reached your `; `API Error`; `Credit balance `; `usage`, `session`, `weekly` or `5-hour` followed by ` limit reached`, with or without `Claude AI ` before it | Claude |
| a name ending in `Error` or `Exception`, then `: ` | a Python SDK |
| `verify-sdk`, with any suffix, then `: ` | the SDK verifiers |

| The closing error | It is |
| --- | --- |
| matches `USAGE_LIMIT_PATTERN` and is not a content refusal | a limit. `usage_limit_hit` prints it and returns 0 |
| does not, and names a lost connection: status 502, 503 or 504, `stream disconnected before completion`, `error sending request`, `no such host`, `dns error`, a connection error, refusal, reset, close or time-out, `unable to connect`, `fetch failed`, or `ECONNRESET`, `ECONNREFUSED`, `ENOTFOUND`, `EAI_AGAIN`, `ETIMEDOUT` | a lost connection |
| anything else | an ordinary exit, as today |

So of a refusal and a lost connection in one log the later one decides, and one line that names both is a limit. A role that left its envelope or verdict finished, whatever its log says.

2. `scripts/tick.sh`: a real limit does what it does today. A lost connection does this:

| | Worker, no envelope | Verifier, no verdict |
| --- | --- | --- |
| After a limit, today | instant: rewound untouched. Later: work pinned, rewound, at most twice. The repo pauses | the repo pauses. The attempt comes back only for an instant refusal |
| After a lost connection | work pinned as after a limit, however long it ran, and the stage goes back to `pending`. A recorded Claude session is tied to the kept commit as after a limit | the stage stays `in_progress` and the reserved attempt comes back |
| Starts again | on the first fire at least 300 seconds later | the same |
| Charged | the tokens it used, once | the same |
| Counted | no failure, pause or halt | the same |
| How often | twice in one stage attempt, both roles together. The next lost connection takes the ordinary path | the same |

| Also | Rule |
| --- | --- |
| Who waits for a worker | the stage, not the repo. Another card that could start does |
| Who waits for a verifier | its stage is still the current one, so the queue does what it does whenever a verifier has yet to start: nothing else starts before it |
| A new attempt, by the automatic retry or an operator's requeue | has two retries again |
| The work cannot be pinned | the ordinary path |
| A verifier inside an open fix loop | the ordinary path |
| A limit whose rewinds are spent | the ordinary path, even when the line also names a lost connection |
| The tick log | one line names the stage, the role (`worker` or `verifier`), the error and which retry this is, as `retry 1` |

Two new stage fields, declared in `schemas/state.yaml.json` and cleared by `scripts/requeue-stage.sh`:

| Field | Holds | Unreadable |
| --- | --- | --- |
| `connection_retries` | retries used in this attempt, a whole number. Absent is 0 | counts as spent |
| `connection_retry_at` | epoch second before which the stage's next role does not start | no wait |

Read the clock with `date`, as the code around it does.

3. `docs/tick-loop.md`: "Provider-limit refusal" says which line decides, and a paragraph after it covers a lost connection.
4. Two amendments, and nothing else in either block moves. Copy the text exactly.

| Owning card | Smoke | Part | Digest before | Digest after |
| --- | --- | --- | --- | --- |
| `stage-cards/168-a-limit-refusal-keeps-the-work.md` | `scripts/limit-refusal-keeps-work-smoke.sh` | the mid-run log written by `work_then_limit_line` | `sha256:3e6b5ed16b2490878313f7d91cdcaa45c16be706b3e7038eb042d8483a783dda` | `sha256:4728d180e9139a91f69539de76419adfec861383129fe55c44b345b0552b5115` |
| `stage-cards/438-smokes-ignore-load-and-the-clock.md` | `scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh` | case `amended` | `sha256:84ed3b3766359ec6251c03f3fd8de80ae75e57c3a28abcd2928ec601e9524294` | `sha256:4e327f9be1edc12593b4b02112e04a5b40aa235ddfa3122b7df55646dcb47981` |

   a. `scripts/limit-refusal-keeps-work-smoke.sh`, in `work_then_limit_line`, after the line that begins `    for i in $(seq 301 600)`, add:

   ```sh
       printf "You've hit your session limit\n"
   ```

   The fixture named a limit only in a note three hundred lines before its end. Now the log closes on a refusal. No assertion changes.

   b. `scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh`, in `amended`. It pins the digest card 438 gave card 168's block, so any later amendment turns it red. It now follows card 168's amendments from card 438's to the last. Replace

   ```python
       require(printed == AFTER, f"{LIMIT} is not amended as card 438 says: {printed}")
       text = (root / "stage-cards" / OWNER).read_text()
       line = "- **Assertions digest:** sha256:"
       require(text.count(line + AFTER + "\n") == 1, f"{OWNER} does not declare the new digest")
       note = re.search(r"\n## Amendment, \d{1,2} [A-Z][a-z]+ \d{4}\n(?:(?!\n#).)*\Z", text, flags=re.S)
       require(note, f"{OWNER} does not end with a dated Amendment section")
   ```

   with

   ```python
       text = (root / "stage-cards" / OWNER).read_text()
       line = "- **Assertions digest:** sha256:"
       require(text.count(line + printed + "\n") == 1, f"{OWNER} does not declare the digest {printed}")
       notes = list(re.finditer(r"\n## Amendment, \d{1,2} [A-Z][a-z]+ \d{4}\n(?:(?!\n#).)*", text, flags=re.S))
       require(notes and notes[-1].end() == len(text), f"{OWNER} does not end with a dated Amendment section")
       steps = [re.findall(r"Digest before `sha256:(\w+)`\. Digest after `sha256:(\w+)`\.", entry[0]) for entry in notes]
       require(all(len(step) == 1 for step in steps), f"an Amendment on {OWNER} does not name one digest before and one after")
       steps = [step[0] for step in steps]
       require(steps[0] == (BEFORE, AFTER) and all(a[1] == b[0] for a, b in zip(steps, steps[1:])) and steps[-1][1] == printed,
               f"{LIMIT} is not amended as card 438 and the Amendments after it say: {printed}")
       note = notes[0]
   ```

   and in the last statement but one `.replace(line + AFTER, line + BEFORE)` becomes `.replace(line + printed, line + BEFORE)`.

   c. Cards 168 and 438: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note. It names card 500, the words on this card's Approval line, the smoke by its path, what moved and why, and ends with one line of its own: ``Digest before `sha256:...`. Digest after `sha256:...`.``
5. `scripts/closing-lines-name-a-limit-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- `usage_limit_hit` keeps its name, arguments and exit codes. Card 290's cases pass unchanged.
- The pause after a real limit, its length, its reason text and its bounds do not change.
- No sleep and no loop inside a fire.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/closing-lines-name-a-limit-contract-smoke.sh
- green: bash scripts/closing-lines-name-a-limit-contract-smoke.sh controls
- green: bash scripts/provider-error-classification-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/dead-worker-log-is-kept-contract-smoke.sh
- green: bash scripts/interrupted-landing-finishes-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh
- green: bash scripts/interrupted-spend-smoke.sh
- green: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh
- green: bash scripts/requeue-reset-smoke.sh
- green: bash scripts/requeue-finish-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/failure-cap-counts-a-stage-once-contract-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/verifier-route-recovery-contract-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Only the closing error names a limit (P-20261230-f325).** `reads-refusals`: seventeen refusals from both families, each after a day's work, printed twice, and under both trailers and every line that is set aside. `reads-quotes`: the lines that paused repos, the browser flag word for word among them, in the middle of a log and at its end. `quote-worker` and `quote-verifier` take a quoted refusal through whole fires.
2. **A real limit still pauses.** `limit-worker`, `limit-verifier` and `limit-broke-stream`.
3. **A lost connection is retried.** `worker` and `verifier`: not at 299 seconds, at 300, twice, charged once each, then the ordinary path. `shared-count`, `new-attempt`, `next-card`, `verifier-holds-queue`, `at-once`, `session-kept`, `unpinnable`, `fix-loop-verifier`, `finished`, `finished-verifier` and `unreadable`: the rows after them. `wordings` covers twenty-one connection errors, one for each wording, and `quoted-connection` the lines that are none.
4. **The amendments are the two named.** `owners`: each block has the digest after, its card declares it and carries the note, and the rest of that card is as it was. The verifier compares both diffs with Deliverable 4.
5. **Nothing else moves.** `state-is-valid` and the remaining Checks are green.
6. **By reading.** The verifier compares `docs/tick-loop.md` with the tables, and confirms that a lost connection is recorded in one state write, so that a tick killed there cannot count it twice.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/closing-lines-name-a-limit-contract-smoke.sh`
- **Assertions digest:** `sha256:ec185a17926b5ddc659a276609d60c13314c3d8eaae46e44717c7c2dddcb1987`
- **Oracle proof:** On the base, which is `a0b780d3` with the stand-ins for 498 and 499, Check 1 exits 1 with 18 of 24 cases red, the first at `reads-refusals: after a day's work: it named` the browser flag. Check 2 runs the six that pass there: `limit-verifier`, `limit-broke-stream`, `quoted-connection`, `unpinnable`, `finished` and `finished-verifier`. All 24 pass on a disposable stand-in of about 160 lines, the amendments included. The results of single changes to it are kept in the ready note. Author scratch, not committed.
- **Residual risk:** The openings and wordings are the ones seen in logs of both seats and in the SDKs. A provider that words a refusal another way gives an ordinary exit, as an unknown wording does today. A seat whose own last line opens like an error is read as one.
- **Neighbours left out:** Lint names about a hundred, most because they run the tick. The Checks take the ones that classify an exit, pause the repo, resume or retry a role, account for its spend or requeue it, both amended smokes, and 498's and 499's tests. `scripts/state-schema-smoke.sh` is out because it needs `jsonschema`, which the host `python3` may lack. The parent runs the full suite on the merged result.
- **Preparation receipt:** Harness card. Base red, stand-in green and every Check green on it. The altered stand-ins are recorded in the ready note. This card amends two frozen tests, as Deliverable 4 lists, on the approval quoted above. Usage recorded by the parent.

## Out of scope

- Fixers, referees and scouts that lose their connection.
- Telling a retried worker about the commit that holds its first run's work. A Claude worker can resume its session, as after a limit.
- `scripts/scan-usage-limits.sh`, which reads banners for the dashboard by its own rule.
- The network preflight, which still holds a dispatch while the names do not resolve.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. 486 and 485, smaller changes in the same script, took 1.7M and 1.5M; this one adds a retry path and two given amendments. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. The verifier checks the frozen digests and reads the full diff. Missing evidence, or a frozen block changed beyond Deliverable 4, fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories with a disposable home; the test stubs the two spawn functions and holds the clock with a `date` on `PATH`. Check 1 runs its cases four at a time. Run some by naming them, for example `worker verifier`. No Check reads the process table or opens a socket.
