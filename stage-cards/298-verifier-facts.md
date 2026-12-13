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
- **Cold read:** Independent Claude Opus, 13 December 2026, read-only batch review read3, no commands run by reviewer. Isolated home and route settings, fixed selector ownership, added direct renderer and run-tree checks, and made 291 and live-path source traces mandatory.
- **Seat gap:** check 4: The same panel run-tree command in 291 failed in Codex workspace-write at `/bin/ps: Operation not permitted`. Require the complete host replay by the independent verifier.
- **Depends on:** 291-panel-failure-criteria

## Path claims

Serial dependency cards omit claims metadata. The verifier enforces this allowlist against the dispatch SHA.

- `scripts/spawn-verifier-panel.sh`
- `scripts/verify-sdk.py`
- `scripts/spawn-verifier.sh`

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
3. `scripts/spawn-verifier.sh` exposes its existing selector through a render-only argument mode before dispatch. The panel and SDK call it with the verified worktree, card and stage. Do not source the unguarded dispatcher, copy the selector or add a library. Keep ordinary CLI output unchanged.

## Constraints

Keep the standalone renderer calls exercised by 265 working. Render inside `render_panel_prompt` for preview and real calls, using its work_dir even when launched elsewhere. The four-argument SDK variable builder uses the current working directory as the verified tree. Locate the selector beside the SDK script. Keep the 291 renderer stub usable without new globals. Preserve the CLI selection of stage, gate and predicate neighbours, deduplication, order and 20-row cap. Missing evidence yields no section. Keep SDK static content stage independent. Preserve 291, evidence permissions and transport choices. No template, ledger or schema edits.

## Checks

- red: bash scripts/verifier-facts-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh

## Required regression after 291

Both seats must run `bash scripts/panel-failure-criteria-contract-smoke.sh` unchanged on the landed 291 dispatch base and on the candidate. Record both revisions, commands, statuses and case results. Require both exits 0. Missing or red evidence blocks PASS. This gate starts after the prerequisite lands. Its smoke is absent on the authoring lane and expected red before 291 implementation.

## Acceptance criteria

1. Both seats run Checks 1 to 3 and the required 291 regression. The verifier must also pass Check 4 on the host. The CLI, panel dry run, production panel renderer called from another directory and combined SDK blocks omit the marker and empty section with no ledger. With evidence they show one headed section with the CLI caution and identical rows, excluding unrelated evidence. No facts in the SDK static block.
2. The independent verifier runs `git diff <dispatch-base-sha> -- scripts` and `rg -n 'work_dir|render_panel_prompt|codex_prompt|build_static_block|build_variable_block|facts' scripts/spawn-verifier{,-panel}.sh scripts/verify-sdk{,-agent,-openai}.py`. Cite file and line evidence for the real run_panel Codex prompt through both launch branches, both Claude panellists and the Claude API, Agent and OpenAI SDK launches. For each trace the verified directory, card and stage through the selector to the delivered prompt. Confirm all SDK launches still change into the worktree, the CLI selector retains the 20-row cap and the 291 synthesis is intact. Fail on any missing trace, preview-only substitution, controller ledger, dropped section or changed selection. No live provider call.

## Contract test

- **Test file:** `scripts/verifier-facts-contract-smoke.sh`
- **Assertions digest:** `sha256:2ef44b73e3c2622b9d7840a69ca0a0815f30523519b01e67bac39bf393d250a5`
- **Oracle proof:** On 48620fce the red Check exited 1 at panel empty leaked marker. A disposable CLI-output control passed the judge for both modes. Removing the SDK gate row failed at sdk populated rows. A leak confined to the direct renderer failed at renderer empty leaked marker.
- **Residual risk:** The shared SDK seam avoids provider calls. Verify production wiring and the 291 diff independently.
- **Preparation receipt:** Harness class. Claims checked against the consumers in Inputs. Labelled green regressions passed on `48620fce`. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measure separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, the conservative wave 2 estimate from `docs/reviews/2026-12-11-run-fixes-and-wave-2.md`. Initial attempt plus at most nine diagnosed repairs within existing gates. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every Check from the checkout root. The worker must report a sandbox denial of process inspection on Check 4 as a gap with the exact error. Only this specific denial can be covered by the independent verifier. Require exit 0 on all four host Checks and all other worker Checks on the candidate. Record revision, command, status and observed result. Colours describe the base. The independent verifier checks the digest, runs `git diff --name-status <dispatch-base-sha>` and reads the full diff against that SHA. Fail on skipped checks, missing evidence, changed oracle or edits outside the three listed files. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

Use local Bash and Python 3 with isolated fixtures. Neither seat needs GUI, network, live dispatch or controller changes.
