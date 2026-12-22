# Stage card 352: Tell the worker to return the raw records its card asks for

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/352-worker-returns-requested-raw-records
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261221-1b42
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** One line of prompt text inside a fixed byte limit, so Sol 6.2 at medium effort is enough. Opus 5.6 judges the wording independently. No Check needs the process table or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `b5c9091`. No blocker. The frozen matcher does not judge 'each record', 'only when requested' or a card-named destination; criterion 3 carries that judgement.
- **Path claims:** templates/worker-prompt.md, scripts/worker-returns-requested-raw-records-contract-smoke.sh

## Surfacing concern

Emergence-lab card 219 told the worker to include "the case JSON lines the suite prints" in its envelope. The worker wrote a prose summary of them instead. Every product check passed, and the attempt failed on that missing evidence alone after 9.4M tokens (P-20261221-1b42). Repair rounds that only added the records followed.

`templates/worker-prompt.md` says nothing about raw records. Its envelope example describes `notes` as "One paragraph", which points a worker towards a summary.

## Objective

The worker prompt tells a worker whose card asks for raw records to capture the output that holds them and to check, before it writes the envelope, that each one is there verbatim.

## Inputs (read these in your own context)

- `templates/worker-prompt.md`
- `scripts/worker-returns-requested-raw-records-contract-smoke.sh`, the frozen test. Read its required elements.
- `scripts/prompt-scratch-and-scope-contract-smoke.sh` (its `growth-limit` case) and `scripts/worker-prompt-guidance-contract-smoke.sh` (its `structure-kept` case), frozen smokes on the same template

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `templates/worker-prompt.md`: add one list item, whole on one line, to the existing list under `## Step 5: Check your own output` or the one after the envelope example under `## Step 6: Write the dispatch envelope`. It says all of this:
   - it applies when the card asks for raw records, such as case JSON lines;
   - capture the command's output;
   - before writing the envelope, check that each requested record is present;
   - the records are verbatim and not summarised;
   - they go in `notes`, or where the card says if it names another place.

   The wording is the worker's. The smoke tests for these elements, not for a sentence.
2. `scripts/worker-returns-requested-raw-records-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- **Very little room.** Card 333's frozen `growth-limit` holds the template to 11000 bytes and 104 lines. The base is 10787 bytes and 103 lines, so the addition is one line of at most 213 bytes including its newline. A separate paragraph would need two lines and fail. `wc -c` and `wc -l` decide.
- Add that line and change nothing else in the template: no other wording, heading, placeholder, envelope key or part of the per-dispatch block.
- Edit no existing smoke. Only the two Path claims may change.
- Prose is British English with no em dashes.

## Checks

- red: bash scripts/worker-returns-requested-raw-records-contract-smoke.sh
- green: bash scripts/worker-returns-requested-raw-records-contract-smoke.sh controls
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/vendor-skew-contract-smoke.sh

## Acceptance criteria

1. Both seats run `bash scripts/worker-returns-requested-raw-records-contract-smoke.sh` and it exits 0 with `PASS raw-records` and `PASS controls`. It renders the prompt through the real renderer. Baseline: red at `raw-records`.
2. Both seats run the other five Checks and each exits 0. Baseline: all green. The third holds the growth limit.
3. The verifier runs `git diff <dispatch-base-sha> -- templates/worker-prompt.md` with the recorded SHA and finds exactly one added line and no removed line. The verifier reads that line and confirms it says each of the five things in deliverable 1, applies only when the card asks for raw records, and does not tell a worker to override a place the card names.
4. The verifier runs `git diff --name-only <dispatch-base-sha>` and finds only Path claims.

## Contract test

- **Test file:** `scripts/worker-returns-requested-raw-records-contract-smoke.sh`
- **Assertions digest:** `sha256:cff9ee6732f5771d05ea1696727d5179e640e51ffb9a6584447f7c4cb4b8f916`
- **Oracle proof:** At `c03c05d` the smoke exits 1 at `raw-records`: no single line under Step 5 or Step 6 gives the instruction. The case first confirms that the rendered prompt has both headings and the dispatch block. `controls` is green on the base: it passes a sample in each permitted section and refuses it when misplaced, commented out, split or missing an element. On a scratch stand-in of 10983 bytes and 104 lines both cases pass, and so does card 333's smoke. Nine single edits of the stand-in's line each turn `raw-records` red, including the line removed, the verbatim or not-summarised wording dropped, the check placed after the envelope, and the line moved to the hard rules.
- **Residual risk:** Patterns cannot judge whether the line reads well; criterion 3 does. After landing, the template has almost no room under card 333's limit, so the next addition needs a trim or an operator decision on that limit.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `c03c05d`. Cold read and usage are recorded by the parent.

## Out of scope

- The fixer, verifier and referee prompts, the envelope schema and any automatic check of an envelope's contents.
- Guidance on long regression passes (P-20261219-5370).
- Refreshing template copies vendored into subscriber repos.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 15 minutes
- **Verifier wall-clock:** 20 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker and verifier pair: one line of prompt text and six short Checks. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status, and the template's byte and line counts. The verifier also confirms the frozen digest. Missing evidence, an altered frozen block or a change outside the Path claims fails acceptance. Unrelated findings go in `additional_findings`.

## Family-specific notes

The Checks are offline and build disposable Git fixtures in a temporary directory. In the run worktree `state` is a symlink to the subscriber's state; leave it alone.
