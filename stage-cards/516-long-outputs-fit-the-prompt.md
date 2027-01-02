# Stage card 516: Chat evidence fits in the verifier's prompt

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/516-long-outputs-fit-the-prompt
- **Source:** Two faults card 509's verifier found outside its criteria. Operator, 31 December 2026, asked whether both may be fixed in a small follow-up card: "yes feel free to fix".
- **Proposal:** P-20261231-330a
- **Also closes:** P-20261231-3801
- **Capabilities:** orchestration
- **Depends on:** 509-chat-evidence-record
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** bin/autometta, scripts/lib/chat_evidence.py, scripts/long-outputs-fit-the-prompt-contract-smoke.sh
- **Pairing rationale:** A small, bounded change against a frozen test for Sol 6.2, read by the other family.
- **Open decisions:** none
- **Cold read:** Skipped. The parent chose none for a card this small.

## Surfacing concern

- **The prompt can grow too large to pass.** `verifier_text` puts each stored output in the verifier's prompt in full. A command that printed 2,000,000 bytes made a prompt of 2,002,464 characters. The CLI routes pass the prompt as one argument, and this host allows 1,048,576 bytes for all of them.
- **A usage note moved to the wrong verb.** "Repeat the same call while it exits 3." belongs to `run-checks`. It now follows `chat-evidence check`, whose exit 3 means that the card declares nothing, so a reader who obeys it repeats for ever.

## Objective

A chat's receipts never make a verifier's prompt too large to start, the verifier knows when an output was cut and where the rest is, and the usage note stands by the verb it describes.

## Inputs (read these in your own context)

- `scripts/long-outputs-fit-the-prompt-contract-smoke.sh` (frozen). Read it first.
- `verifier_text`, in the `chat_evidence` module that card 509 adds beside `scripts/lib/reassessment.py`.
- `bin/autometta`: the usage text, from `run-checks` to `chat-evidence check`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `bin/autometta`: the repeat note directly after the `run-checks` line. Both `chat-evidence` lines stay.
2. `scripts/lib/chat_evidence.py`, `verifier_text`: the bound below.

| The outputs of all the receipts in one prompt | What the prompt gets |
| --- | --- |
| Together at most 32,768 bytes | Each in full, exactly as today |
| Together more, and this one is no longer than an equal share (32,768 divided by the number of outputs) | In full, as today |
| Together more, and this one is longer than its share | Its end, at most one share, starting at a whole character. One line says in plain words that the output is cut and gives the path of the file that holds all of it |

Count bytes as the prompt holds them. A byte that is not valid UTF-8 becomes a three-byte replacement character, so count after decoding.

**Why 32,768 bytes.** It is about 8,000 tokens, room for a test log's summary and its last failures. The verifier template is 16,000 bytes, so template and evidence stay well under this host's limit and under the 131,072 bytes Linux allows for one argument. The end is kept because results and errors come last.

## Constraints

- The stored outputs, the receipts, their digests and what `check` prints do not change.
- The bound covers outputs. Each command, time and path is still given in full.
- Card 509's frozen test stays as it is.
- Add no setting or environment variable.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. This governs the commands they run, not code inside the frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/long-outputs-fit-the-prompt-contract-smoke.sh
- red/green after 509-chat-evidence-record: bash scripts/long-outputs-fit-the-prompt-contract-smoke.sh whole
- red/green after 509-chat-evidence-record: bash scripts/chat-evidence-record-contract-smoke.sh
- green: bash scripts/run-checks-verb-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/small-truth-ups-contract-smoke.sh
- green: bash scripts/prep-meter-passive-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Usage.** `usage`.
2. **Short output is unchanged.** `whole`, and Check 3.
3. **Long output is bounded and the cut is stated.** `one_over` and `together`.
4. **Nothing stored changes.** `together`, and the diff leaves the code that writes and checks receipts alone.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed; the frozen test did not. This list is the whole of the criterion.

Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/long-outputs-fit-the-prompt-contract-smoke.sh`
- **Assertions digest:** `sha256:d2abb52bf4d97632e328960ecf47fbd0faa8f97c493e8baeabdb85268f4d3f09`
- **Neighbours left out:** the Checks hold every frozen test that reads the usage text or the changed module. The others the lint names only call other verbs of `bin/autometta`.
- **Oracle proof:** Red on card 509's candidate `ee782e7b`: exit 1, with `usage`, `one_over` and `together` failing. `whole` passes there as the control. A stand-in on that candidate passes all four cases, in a folder named like the run worktree, and each of seven altered stand-ins fails the case meant for it.

## Out of scope

- A limit on what a command may print or on the stored file.
- The documents, including `docs/chat-evidence.md`, which card 510 changes and which does not say how much the verifier is shown.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair. 511-prompt-rules, a small change against a frozen test with the same seats, took 1.9M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

The test builds disposable repositories and calls the real verb and the verifier's dry run. It needs no network, provider or process table.
