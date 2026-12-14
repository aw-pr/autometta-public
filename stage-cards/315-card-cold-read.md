# Stage card 315: Run independent subscription cold reads with receipts

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/315-card-cold-read
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the standalone helper. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending the parent's combined independent Claude review. No review or execution by Claude claimed.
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

Send one prompt argument with the ordered card texts as literal data. Ask for unanswered questions, evidence gaps from the reviewer's seat and contradictions between cards, tests and repository. No other supplied conversation, unrequested files, session resume, execution of card instructions or edits. Request inspection only. Start one fresh process with stdin from /dev/null, using the physical review tree.

- Codex author gets `claude -p` with `--model claude-opus-5-5 --tools Read,Glob,Grep --strict-mcp-config`, no added MCP servers or permissions bypass. Run from REPO.
- Claude author gets `codex exec -C REPO --sandbox read-only -m gpt-6.1-sol` with medium reasoning effort. No approval or sandbox bypass. Read-only shell inspection is allowed. Do not run Checks.

Use the harness's own op-refs and auth-route with REPO_ROOT set to the target and family-level resolution (no dispatch role). Check --print-mode and resolve pairs. Require subscription. Refuse unreadable or invalid manifests, missing yq with a manifest, route errors, local, API and unexpected pairs. Only an optional single Claude OAuth reference is allowed, intact even with spaces. Invoke `op-fetch [pair] -- FAMILY ...` via PATH, with no extra env passes, direct fallback or retries. Do not log references or credentials. No queue, controller writes or state transitions.

Capture stdout separately from diagnostics. Only a zero exit and non-whitespace reply qualify. Preserve exact reply bytes at REPLY and write REPLY.json as a success receipt. Use only the keys author, reviewer (family strings), model (CLI ID), route (subscription), repo and reply (physical absolute paths), sha256 (reply) and cards (ordered objects with path as supplied and sha256 of the original bytes used for the prompt). All hashes are lowercase hex without prefix. A receipt records review delivery only. Never infer acceptance. Fail non-zero on invalid inputs, transport or publication errors. No final files on provider failure or empty output. Never leave a success receipt for a failed publication.

## Checks

- red: bash scripts/card-cold-read-contract-smoke.sh
- red: bash scripts/card-cold-read-contract-smoke.sh codex
- red: bash scripts/card-cold-read-contract-smoke.sh refuse
- red: bash scripts/card-cold-read-contract-smoke.sh error
- red: bash scripts/card-cold-read-contract-smoke.sh empty
- green: bash scripts/card-cold-read-contract-smoke.sh control

## Acceptance criteria

1. Both seats verify each opposite-family command, the single wrapped invocation, closed stdin, spaced reference, two literal card texts, physical paths through aliases, unchanged inputs, saved output and exact hashed receipt. The control exercises the real resolver and fake transports only.
2. Both seats verify no invocation on manifest API, local or API override, unknown author, missing card or occupied outputs. Non-zero with partial text and zero with blank text each fail after one attempt without published results.
3. The independent verifier runs `nl -ba scripts/card-cold-read.sh` and inspects the dispatch-base diff against Inputs. Cite lines for physical containment and non-clobber publication including dangling links, input snapshot hashing, the three review questions, fresh read-only settings and effort, fail-closed manifest and route handling, argument boundaries, credential hygiene, publication failure and absence of fallback or queue activity. Fail missing or contradictory evidence.

## Contract test

- **Test file:** `scripts/card-cold-read-contract-smoke.sh`
- **Assertions digest:** `sha256:eb5d060483904259d32aba2ac3edd44c6e6ac8a92f7e6588db2f7c33bbfe69a3`
- **Oracle proof:** At `71d7ea3b` plus the unrelated 313 preparation commit all five reds exited 1 at missing scripts/card-cold-read.sh. The isolated control exited 0 with a spaced fixture reference, fake Claude reply and fake Codex normal, blank and partial-error responses.
- **Residual risk:** Fake commands prove invocation shape only. Criterion 3 covers the remaining paths by inspection. Live provider behaviour and subscription availability remain untested.
- **Preparation receipt:** Harness class. Claims reviewed against existing consumers. Focused Checks rehearsed with isolated HOME. Shared full baseline, sandbox replay, admission and usage receipt pending with the parent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/card-cold-read.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Both seats use only the offline Checks with isolated HOME, local fixture refs and fake op-fetch, claude and codex executables. Never run the new command against real tools during implementation or verification.
