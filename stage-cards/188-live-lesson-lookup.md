# Stage card 188: Show relevant lessons at carding and dispatch

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/188-live-lesson-lookup
- **Proposal:** P-20261125-9f7f
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 2
- **Dispatch:** serial
- **Pairing rationale:** Sol implements deterministic lookup. Sonnet traces the actual prompts and subscriber boundaries.
- **Open decisions:** none
- **Cold read:** A pooled independent Sonnet review clarified subscriber identity, byte limits, ranking and attempt/outcome provenance. The two cards and fixtures incorporate those findings.

## Surfacing concern

Card 185 repeated a defect after a simplified fixture passed. Its incident was in the ledger, but authors and later dispatches had no bounded lookup for newly diagnosed issues. The operator approved advice matching at carding and dispatch on 25 November.

## Objective

Show a small, relevant excerpt of evidence-backed advice in time for a role to use it.

## Inputs

- `scripts/proposals.sh`
- `schemas/proposals-ledger.json`
- `bin/autometta`
- `scripts/spawn-worker.sh`
- `scripts/spawn-verifier.sh`
- `scripts/spawn-verifier-panel.sh`
- `scripts/verify-sdk.py`
- `skills/autometta-learning-log/SKILL.md`
- `skills/autometta-card-review/SKILL.md`
- `docs/learning-log.md`

## Deliverables

1. Extend the existing proposal writer with optional concise `--advice TEXT` and a subscriber-relative file or directory selector `--applies-to PATH` or `--capability TAG`. A proposal may have both. Preserve ordinary proposal lifecycle, lint, append locking and historical rows. Advice is scoped to its source repo unless the recorder explicitly uses `--share-advice` for reusable, non-sensitive wording. Require a selector and concise advice to share it. Bind private lookup to the configured subscriber registry key and its canonical repo root or its actual Git worktrees. An unrelated checkout with the same basename cannot receive private advice. Document the recording action in the learning-log skill.
2. Expose `autometta lessons match REPO CARD --role author|worker|verifier [--json]`. JSON is a deterministic array with id and advice. Text is the complete advisory block, or zero bytes when there is no match. Match concrete Inputs, Deliverables and path claims by path components or an explicitly declared `Capabilities` tag. Prefer same-repo, specific matches and recent evidence with recorded time descending then ID ascending for otherwise equal matches. Unannotated legacy records remain valid; only surface usable bounded guidance, never infer fleet sharing. Read current proposal lifecycle and collapse duplicates. Suppress rejected, dismissed or merged-away lessons. Retire landed fixes for subscribers known to have received them; if subscriber version is unknown avoid claiming the fix is installed.
3. Give the card author the command in the review skill. At normal worker and verifier dispatch read the live store and render trusted labels with advice as prior evidence. This includes a lesson recorded after the card was frozen but before dispatch. Use the variable prompt section, preserve frozen files, and pass the same selection through supported CLI, SDK and panel role paths. Panel members receive verifier advice. Expose a local evidence reference on author lookup; cross-repo output carries only specifically shared advice and its opaque ID. Advisory data never changes acceptance, caps or permissions.
4. Limit the entire additional prompt block, including labels, to three unique IDs and at most 300 tokens per dispatch. Use a conservative 300 UTF-8 byte limit for the whole block, avoiding a tokenizer dependency. Use no model or network call. Missing or unreadable advisory data must leave an otherwise healthy dispatch usable. Validate inputs, treat ledger strings as data, and keep incidental paths, raw change prose and evidence from other subscribers out of prompts.

## Acceptance criteria

1. Both seats run the frozen lookup smoke and `bash scripts/proposals-smoke.sh`. Verify legitimate explicit sharing, private-subscriber isolation, retirement, deduplication, deterministic top-three selection and empty text on no match. Check the budget against the entire actual rendered block, including multibyte text and a long suggestion.
2. Using disposable subscribers and the normal prompt builders or stubbed dispatch transports, the independent verifier records the author lookup, worker prompt, CLI verifier, SDK verifier and panel prompt. Show that a relevant lesson appended after freezing reaches the next dispatch, unrelated evidence is excluded and the original card and digest are identical before and after. Every supported transport gets the same advisory boundary without live provider calls in the fixtures.
3. Prove legacy ledger entries still lint, missing advisory data does not break ordinary dispatch, repeated calls do not mutate proposal status, and retired/merged state and scope selection behave as documented. Verify the authoring and recording commands in the skills against the actual CLI.

Both seats run `bash scripts/live-lesson-lookup-contract-smoke.sh` from the candidate checkout. Record commands, observed results and any missing evidence. Fixtures run locally without provider spend.

## Constraints

Use the existing Git and filesystem architecture and both model families. Keep prior frozen contracts and the normal dispatch and independent verification boundaries. Existing operator gates remain in force.

## Contract test

- **Test file:** `scripts/live-lesson-lookup-contract-smoke.sh`
- **Assertions digest:** `sha256:6968dff1a662be87697aed309642a01bf81fe3fea6527c70027d51eae678a1cd`
- **Oracle proof:** Base writer refuses --applies-to, and the CLI has no lessons match command. The temporary ledger and literal selectors exercise the real public recording and lookup paths. Independent dispatch proofs are assigned to the verifier.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, based on the recorded 2.00M stage 184 and 2.05M and 2.50M stage 185 attempts. The two new first attempts total 6.5M, with up to 6.5M pooled for diagnosed retries under the existing repo cap. Preparation checkpoint 10% of estimated first-attempt spend.

## Dispatch envelope

Write the worker envelope to `state/envelopes/188-live-lesson-lookup.json` and the independent verdict to `state/verifiers/188-live-lesson-lookup.json`.

## Recovery log

Attempt 1 began at 00:04:23 UTC on 26 November 2026 from `f0814357`. The worker reported partial. The independent verifier failed C1 on an invalid fixture and C2 on missing independent prompt captures. It recorded PASS for C3, with several cases covered only by code inspection. The tick preserved `wip/188-live-lesson-lookup-attempt-1` at `48f0904e1f7b228f609e6287062019d33db24ec5`. The archive at `state/uat/188-live-lesson-lookup/attempt-1/` has the old card, frozen block, both role logs, envelope and verdict. The pair cost 5,675,433 cache-inclusive tokens over 22.6 minutes. Attempt 2 uses the same seats and criteria. The commit introducing this entry is the repair commit.

### Orchestrator fixture correction

The existing proposal schema requires 20 characters in the change description. One period extends the fixture description from 19 to 20 characters. The negative privacy assertion still checks the same unpunctuated substring and every assertion, scope selector, threshold and production file is unchanged by this correction. Original digest sha256:1ace64494f92355a4ff8807815055872c02c39a86ee3e2192549e63e12786812. Corrected digest sha256:6968dff1a662be87697aed309642a01bf81fe3fea6527c70027d51eae678a1cd. Reproduced on the actual preserved implementation in an isolated worktree: original fixture exited 1 at the schema minimum, corrected fixture passed the explicit-sharing checks, and replacing the matching capability with an unrelated capability caused a failure. The corrected fixture still fails on the pre-feature base. The archive includes these four proof logs.

## Re-brief for attempt 2

Restore only the implementation paths changed by `48f0904e` relative to its parent. Keep the current card and corrected freeze from the dispatch base. Reuse the existing implementation. Both seats run the corrected frozen smoke and proposals smoke. Repair production files only if the required observations expose a defect.

The verifier must personally execute the installed checker from the candidate worktree and capture the normal author lookup, worker, CLI verifier, supported SDK verifier routes and panel prompts with disposable state and stubbed external providers. Record which route produced which block, byte count and whether the selected IDs and late advice matched. Check the frozen bytes and card before and after. The first worker's offline harness is retained as `state/uat/188-live-lesson-lookup/attempt-1/worker-route-probe.py`. It accepts a fresh temporary directory as its argument and uses the current directory as the candidate root. Inspect it before use. It can supply setup for the independent run; use your own fresh data or independently vary the late lesson and confirm the actual captures. Previous output is historical evidence. Complete the merge, landed revision and unknown subscriber revision probes and exercise the documented commands. A missing observation must be reported as such.
