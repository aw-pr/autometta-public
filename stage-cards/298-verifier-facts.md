# Stage card 298: Render established facts on panel and SDK verifier routes

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/298-verifier-facts
- **Proposal:** P-20261211-4624
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol at high effort for the scoped change and Opus CLI at high effort for independent evidence review. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending independent Claude review by the batch owner.
- **Depends on:** 291-panel-failure-criteria
## Path claims

scripts/spawn-verifier-panel.sh, scripts/verify-sdk.py, scripts/spawn-verifier.sh

## Surfacing concern

The panel and SDK prompts expose a raw facts marker. Stage 265 explicitly ignores that leak.

## Objective

Give both routes the same bounded prior evidence and warning as the single CLI verifier.

## Inputs (read these in your own context)

- `scripts/spawn-verifier.sh`, facts selection and single CLI rendering, and `scripts/facts-query.sh`.
- `scripts/spawn-verifier-panel.sh`, including the landed 291 failure criteria.
- `scripts/verify-sdk.py`, shared by the two Claude panellists, `scripts/verify-sdk-agent.py` and `scripts/verify-sdk-openai.py`.
- `templates/verifier-prompt.md` and the stage 265 evidence smoke.

## Deliverables

1. `scripts/spawn-verifier-panel.sh` renders facts for the Codex panellist from the verified worktree.
2. `scripts/verify-sdk.py` removes the marker from the static block and puts any facts in the variable block for all SDK consumers.
3. `scripts/spawn-verifier.sh` only if needed to share the existing facts selector without changing CLI output.

## Constraints

Keep the standalone renderer calls exercised by 265 working. Preserve the CLI selection of stage, gate and predicate neighbours, deduplication, order and 20-row cap. Missing evidence yields no section. Keep SDK static content stage independent. Preserve 291, evidence permissions and transport choices. No template, ledger or schema edits.

## Checks

- red: bash scripts/verifier-facts-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. The CLI, panel dry run and combined SDK blocks omit the marker and empty section with no ledger. With evidence they show one headed section with the CLI caution and identical rows, excluding unrelated evidence. No facts in the SDK static block.
2. The independent verifier traces the worktree and card arguments through the panel and three SDK entry points in Inputs against the diff. Fail if any bypasses the shared rendering, uses the controller ledger, changes CLI selection or loses the landed 291 failure criteria. Record the call sites and the preserved 291 checks.

## Contract test

- **Test file:** `scripts/verifier-facts-contract-smoke.sh`
- **Assertions digest:** `sha256:83da7601144bb781f2db1dd37b7198b3b67b2a1697750bb18457aae1a7221cb1`
- **Oracle proof:** On 48620fce the red Check exited 1 at panel empty leaked marker. A disposable CLI-output control passed the judge for both modes. Removing the SDK gate row alone failed at sdk populated rows.
- **Residual risk:** The shared SDK seam avoids provider calls. Verify production wiring and the 291 diff independently.
- **Preparation receipt:** Harness class. Claims checked against the consumers in Inputs. Labelled green regressions passed on `48620fce`. Shared offline frozen suite rehearsal on that base is separate from these focused checks. Record exclusions, Claude cold read and exact admission replay in the batch receipt before queueing.

## Budget

- **Preparation allowance:** Measure separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, the conservative wave 2 estimate from `docs/reviews/2026-12-11-run-fixes-and-wave-2.md`. Initial attempt plus at most nine diagnosed repairs within existing gates. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and require exit 0 on the candidate. Record revision, command, status and observed result. Colours describe the base. The independent verifier checks the digest, runs `git diff --name-status <dispatch-base-sha>` and reads the full diff against that SHA. Fail on skipped checks, missing evidence, changed oracle or edits outside the three listed files. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

Use local Bash and Python 3 with isolated fixtures. Neither seat needs GUI, network, live dispatch or controller changes.
