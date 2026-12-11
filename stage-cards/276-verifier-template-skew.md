# Stage card 276: Refuse an unknown field in the single verifier template before launch

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/276-verifier-template-skew
- **Proposal:** P-20261211-0b67
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 275-contract-gate-renames
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol handles the render and failure paths. Opus checks the distinction between a template instruction and free text supplied at dispatch.
- **Open decisions:** none
- **Admission:** Proposed contract only. Obtain operator approval of the stated behaviour before queueing.
- **Cold read:** Claude Opus 5.5, read-only, 11 December. The dry-run fixtures and normal-path diff review cover separate evidence. The ordinary spawn failure returns the reserved attempt and halts with a configuration fault. Clarified the literal exceptions and empty stdout rule.

## Surfacing concern

Six verifiers in the 262 to 271 run received a literal evidence directory field from a newer template. The current renderer understands that field. A future field can still slip through, including in an unstamped build clone. This is a proposed refusal policy pending operator review before queueing.

## Objective

Stop the single verifier launch on an unresolved template instruction and tell the operator which field and file need attention.

## Inputs (read these in your own context)

- `scripts/spawn-verifier.sh` (template choice, render_prompt, contract refusal and dispatch)
- `templates/verifier-prompt.md` (two literal examples in comments)
- `scripts/verifier-template-skew-contract-smoke.sh` (frozen cases)
- `scripts/verifier-evidence-writes-contract-smoke.sh` (existing route checks)

## Deliverables

1. In `scripts/spawn-verifier.sh` check the selected template on the single-verifier path before a prompt or PID is returned or a provider starts. Cover both dry run and normal launch. On the first unsupported field return 1 with the template filename and literal field on one stderr line. Keep stdout empty apart from whitespace. In particular, do not emit a partial prompt or a PID.

## Constraints

| Input to the single renderer | Rule |
|---|---|
| Template field between double angle brackets with one or more lowercase ASCII words joined by single hyphens | Accept stage-id, stage-card-path, artefact-path, evidence-directory, verifier-tier, orchestrator-identity, family-specific-notes-or-none and the dedicated established-facts-section line. Refuse an unsupported field, including one word. Multiple occurrences of a supported field use the existing renderer rules. |
| The two stock occurrences of `<<placeholder>>` in the template introduction and cache note | Accept them. No general comment parser is required. |
| Replacement text such as worker notes, facts, paths and appended contract output | Data. Never validate this as template syntax. |
| No extra fields, missing optional fields or text outside this grammar | Preserve current behaviour. |

The render invokes the contract checker changed by 275, hence the dependency. The tick handles an ordinary launch failure as a dispatch configuration fault and returns the reserved attempt. Refuse before printing any rendered text. The current launcher prints a newline when a failed renderer returns no text. The oracle tolerates whitespace alone. Use the existing template selection and keep the special contract and route refusal statuses 65 and 78 reserved. Preserve the facts insertion, evidence path and contract check.

## Checks

- red: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh

## Acceptance criteria

1. Both seats run all Checks and require exit 0 on the candidate. The stock template renders the evidence path and literal worker note. Adding `<<new-field>>` or `<<extra>>` to the template causes the stated refusal, even with the same literal in worker data.
2. The verifier inspects `git diff` against the dispatch base and follows the shared check from template selection through the normal and dry-run branches. Fail if either can launch or return a prompt on the listed bad cases, if the guard scans replacement data, if reserved exit handling changes, or if the diff extends beyond the deliverable.

## Contract test

- **Test file:** `scripts/verifier-template-skew-contract-smoke.sh`
- **Assertions digest:** `sha256:b3fb5ef0591602306a0f2129f98b91eb024c381f67455db4c895dba5a9da1763`
- **Oracle proof:** On `765f92e0` the stock dry run rendered the expected evidence path and quoted worker note. The smoke then exited 1 at `<<new-field>>: expected refusal, got exit 0`. The second case run with argument `'<<extra>>'` reaches the same unexpected exit 0. The smoke uses the real single launcher with a subscriber template in a temporary Git repo.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

Panel and SDK template handling (P-20261211-4624), worker prompts, vendor refresh and changes to the fleet vendor warning. This covers the actual single-renderer mismatch in P-20261211-0b67. Keep the wider vendor-warning request open.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker and verifier attempt combined. Initial attempt plus at most nine diagnosed repairs within existing limits.

## Dispatch envelope

Both seats record each Check, revision, result and exit status. The verifier records the digest and the diff against the dispatch base. Further findings go in `additional_findings` with a reproduction and fail the stage only if they break a listed criterion.

## Family-specific notes

Use the offline fixtures in a disposable directory. No live dispatch, provider access or GUI is needed.
