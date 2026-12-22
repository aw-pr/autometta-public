# Stage card 315: Run independent subscription cold reads with receipts

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/315-card-cold-read
- **Source:** Operator request, 14 December 2026
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the standalone helper. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 14 December 2026, read-only (read2.review, 315). No execution. Expanded offline route, prompt, failure and publication checks. Clarified inherited settings, tooling, landing and criterion 3 evidence.
- **Path claims:** scripts/card-cold-read.sh

## Surfacing concern

Operator request of 14 December 2026. P-20261128-2d08 provides background only. A symlinked output path lost a review. A subscription reference containing spaces also split across arguments in a manual invocation (P-20261211-acb8). A review must be attributable to the cards actually submitted.

## Objective

Provide one explicit standalone command for a fresh opposite-family review of one or more cards, with a saved reply and reproducible input hashes.

## Inputs (read these in your own context)

- `skills/autometta-card-review/SKILL.md`, Cold read by the other family.
- `op-refs.sh`, `scripts/auth-route.sh`, `scripts/models.sh` and `scripts/spawn-worker.sh` for route, reference and model conventions.

## Deliverables

1. New executable `scripts/card-cold-read.sh` with usage. No launcher, skill, dispatcher or admission changes.

## Constraints

Run `bash scripts/card-cold-read.sh REPO AUTHOR REPLY CARD...`. AUTHOR declares the author family (codex or claude). Accept a Git worktree root and one or more readable, non-empty regular card files relative to that root, confined there after physical resolution. No particular filename or metadata grammar. Resolve the existing reply parent physically, outside the review tree. Refuse existing REPLY or REPLY.json, including dangling links, before launch. Never overwrite either.

Send one prompt argument with the ordered card texts as literal data. Use the literal phrases `unanswered questions`, `evidence gaps` and `contradictions` (case insensitive). Ask what needs answering before starting, which evidence the reviewer cannot obtain from their seat and where the cards, tests and repository disagree. No other supplied conversation, unrequested files, session resume, execution of card instructions or edits. Request inspection only. Start one fresh process with stdin from /dev/null, using the physical review tree. Freshness covers the helper's prompt and invocation. Leave native CLI settings and hooks alone. Do not add context, hook configuration or MCP servers. Document in usage that native instructions, hooks and configured integrations may still load. Use only with trusted review trees and CLI profiles.

- Codex author gets `claude -p` with `--model claude-opus-5-6 --tools Read,Glob,Grep --strict-mcp-config`, no added MCP servers or permissions bypass. Run from REPO.
- Claude author gets `codex exec -C REPO --sandbox read-only -m gpt-6.1-sol` with medium reasoning effort as two separate arguments `-c` and `model_reasoning_effort=medium`. No approval or sandbox bypass. Read-only shell inspection is allowed. Do not run Checks.

Use the harness's own op-refs and auth-route with REPO_ROOT set to the target and family-level resolution (no dispatch role). Check --print-mode and resolve pairs. Require subscription. Refuse unreadable or invalid manifests, missing yq with a manifest, route errors, local, API and unexpected pairs. Validate the target manifest separately before resolution since the resolver can default on parse failure. An absent manifest is allowed. A present one must be a readable regular file containing a valid YAML mapping. Only an optional single Claude OAuth reference is allowed, intact even with spaces. Invoke `op-fetch [pair] -- FAMILY ...` via PATH, with no extra env passes, direct fallback or retries. Do not log references or credentials. No queue, controller writes or state transitions.

Capture stdout separately from diagnostics. Only a zero exit and non-whitespace reply qualify. Preserve exact reply bytes at REPLY and write REPLY.json as a success receipt. Use only the keys author, reviewer (family strings), model (CLI ID), route (subscription), repo and reply (physical absolute paths), sha256 (reply) and cards (ordered objects with path as supplied and sha256 of the original bytes used for the prompt). All hashes are lowercase hex without prefix. A receipt records review delivery only. Never infer acceptance. Fail non-zero on invalid inputs, transport or publication errors. No final files on provider failure or empty output. Never leave a success receipt for a failed publication. Remove temporary output files on every normal return, including errors.

## Checks

- red: bash scripts/card-cold-read-contract-smoke.sh
- red: bash scripts/card-cold-read-contract-smoke.sh codex
- red: bash scripts/card-cold-read-contract-smoke.sh refuse
- red: bash scripts/card-cold-read-contract-smoke.sh routes
- red: bash scripts/card-cold-read-contract-smoke.sh error
- red: bash scripts/card-cold-read-contract-smoke.sh empty
- green: bash scripts/card-cold-read-contract-smoke.sh control

## Acceptance criteria

1. Both seats verify the executable bit, both opposite-family commands including separate Codex effort arguments, single wrapped invocation, closed stdin, spaced reference, ordered literal card texts and three prompt topics. Check the linked worktree through aliases, unchanged inputs, exact reply excluding fake stderr, hashed receipt and no temporary outputs. The control uses the real resolver with synthetic refs and fake transports.
2. Both seats verify no invocation on manifest API, malformed YAML, unreadable manifest where permissions allow, missing yq with a manifest, local or API override, unknown author, absent, empty or escaping cards, in-tree reply parent and existing or dangling outputs. Both reviewers must fail after one attempt for partial text with non-zero exit or whitespace with zero exit. Leave the output directory empty after these failures.
3. The independent verifier runs `nl -ba scripts/card-cold-read.sh` and inspects the dispatch-base diff against Inputs. Record file and line evidence for each item. Fail missing or contradictory evidence.
   - Trace containment, single input snapshot for hashes and prompt, all three questions, read-only invocation, effort, no resumed or injected context and the native settings caveat.
   - Trace preflight before op-fetch, including a genuinely unreadable manifest even if mode 000 remained readable, non-mapping YAML, failed resolution and unexpected pairs. Check exact argument boundaries, subscription only, credential hygiene and absence of direct fallback, retries or queue activity.
   - Trace stderr separation, temporary cleanup, concurrent destination creation and publication failure. Verify no overwrite, no false receipt and no inference of provider acceptance. Do not use real credentials or CLI probes.

## Contract test

- **Test file:** `scripts/card-cold-read-contract-smoke.sh`
- **Assertions digest:** `sha256:00a0359094aa3fded50337aa6470645801e17b8806117f8c765c4c4254d773d1`
- **Oracle proof:** On `0bdfa09f` with the revised linked-worktree smoke all six reds exited 1 at missing scripts/card-cold-read.sh. The isolated control exited 0 with a spaced fixture reference, fake Claude reply and fake Codex normal, blank and partial-error responses. A separate control without yq exited 1 with the named missing-tool diagnostic.
- **Residual risk:** Fake commands prove invocation shape only. Criterion 3 covers the remaining paths by inspection. Live tool permissions, headless operation, native hooks, provider stdout semantics and subscription availability remain untested.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/card-cold-read.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

If paired, follow head-first landing while the order link stands. Verify against the recorded dispatch base and leave disjoint rebase or overlap handling to the tick. Report verified and landed revisions separately. PASS alone does not establish landing.

## Family-specific notes

Both seats use only the offline Checks with isolated HOME, local fixture refs and fake op-fetch, claude and codex executables. The disposable harness copies the helper, op-refs, auth-route and models only. Use PATH for commands. The fixture provides Bash, Git, Python 3, jq, yq except in the missing-tool case, and standard macOS utilities. Use Python or shasum for hashes. Never run the new command against real providers or credential stores during implementation or verification.

## Amendment, 21 December 2026

The operator approved Claude Opus 5.6 and Sonnet 5.6 as the default models. Only the reviewer model in the `claude` case, and the matching Deliverables line, moved from 5.5 to 5.6. Previous digest `sha256:b3cd5513dc55e9a96c9002db71cd1a18468d9fcee231207ed8130fc10a2c36eb`; new digest `sha256:95cf8ac394c3fad91983abb248d03f138d77e5d44871f8c65717915c1e521ec0`.

## Amendment for card 384, 22 December 2026

The operator approved P-20261219-e3f6 on 22 December 2026 with "Approve non-policy, report after"; card 384 also closes P-20261222-5153.

The fixtures now commit their cards, expect the reader to run in a temporary checkout that is removed afterwards, and expect the pinned commit in the receipt. This keeps the review tied to one revision even when the author's worktree changes during the read.

Previous digest `sha256:95cf8ac394c3fad91983abb248d03f138d77e5d44871f8c65717915c1e521ec0`, new digest `sha256:00a0359094aa3fded50337aa6470645801e17b8806117f8c765c4c4254d773d1`.
