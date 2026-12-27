# Stage card 333: Add scratch-build, baseline, probe-scope and evidence-route guidance to the role prompts

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/333-prompt-guidance-scratch-builds-and-scope
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261215-fe4b
- **Also closes:** P-20261216-06ac, P-20261217-fd3f, P-20261218-8b9a, P-20261218-4f3a
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The change is a few lines of prompt text inside fixed limits, so Sol 6.2 at medium effort is enough. Opus 5.5 judges the wording against the proposals independently. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-a.review, read-only without execution. Resolved what byte-matched covers by naming the two entries left out of the comparison and the checks that stay in the worktree.
- **Path claims:** templates/worker-prompt.md, templates/verifier-prompt.md, scripts/prompt-scratch-and-scope-contract-smoke.sh

## Surfacing concern

Five harness proposals from promo-flow and explainer-batch runs record the same gap: the role prompts say nothing about comparing against the base without Git changes, about probes that exceed the card's scope, about building where a compiler follows the `state` link, or about evidence routes the card permits. Each cost a failed attempt, a referee ruling or a repeated build.

## Objective

Give the worker and verifier prompts five short instructions, and no more, so that a role compares against the base without touching Git, keeps its probes inside the card's scope limits, builds in a byte-matched scratch copy when the `state` link breaks a build, and tries every permitted evidence route before it declares evidence missing.

## Inputs (read these in your own context)

- `templates/worker-prompt.md` and `templates/verifier-prompt.md`
- `scripts/prompt-scratch-and-scope-contract-smoke.sh`, the frozen test. Read its required elements; do not edit the block between its markers.
- `scripts/spawn-worker.sh` (`render_prompt`) and `scripts/spawn-verifier.sh`, which render the two templates.
- `scripts/worker-prompt-guidance-contract-smoke.sh` and `scripts/verifier-prompt-wording-contract-smoke.sh`, frozen smokes that read the same templates. Their expectations stay as they are; the verifier prompt's numbered rules stay 1 to 12, so add no numbered rule.

## Deliverables

1. In `templates/worker-prompt.md`, above the per-dispatch block and outside comments, add three instructions, each whole on one line:
   - Under `## Step 4: Stay inside scope`, a probe-scope instruction (P-20261216-06ac): probes, samples, example reads and full test runs the worker adds beyond the card's Checks obey the card's scope limits, including any ban on live, published or corpus content. Read the limits first. If a probe would break one, skip it and record that in `notes`.
   - Under `## Hard rules for every dispatch`, a read-only baseline recipe (P-20261215-fe4b): export the dispatch revision with `git archive HEAD` into an isolated directory from `mktemp -d`, run the comparison there with fixture state of its own, and, if the test needs repository history, leave the comparison to the orchestrator and say so in `notes`. The recipe names no command that changes the repository.
   - Under the same heading, a scratch-build instruction (P-20261217-fd3f, P-20261218-8b9a): when a compiler or bundler follows the `state` link into archived state files or rejects a symlinked `node_modules`, build in a byte-matched scratch copy with a real copy of `node_modules` (not a symlink) and no `state` link, checked against the worktree with `diff -r` leaving out `state` and `node_modules`, the two entries that differ by design. Keep the `state` link in place and never move, replace or remove it. Reproduce any base failure in a matching copy of the base, run on the matched copy every candidate check that needs neither repository history nor live state, and name both logs and any check run in the worktree instead in `notes`.
2. In `templates/verifier-prompt.md`, above the per-dispatch block and outside comments, add two instructions as unnumbered paragraphs, each whole on one line:
   - The same scratch-build instruction for the verifier (P-20261217-fd3f, P-20261218-8b9a): reproduce the base failure and judge the candidate in byte-matched scratch copies of the base and the candidate, each with a real copy of `node_modules` and no `state` link, checked with `diff -r` leaving out `state` and `node_modules`, the two entries that differ by design. Keep the `state` link in the worktree in place and never move, replace or remove it. Run on the matched copy every candidate check that needs neither repository history nor live state, and keep both logs with the evidence. An error present on both base and candidate is not a candidate defect.
   - An evidence-route instruction (P-20261218-4f3a): before recording FAIL or NOT JUDGED for missing evidence, try each route the card permits for that criterion, including its stated fallback and any prior evidence it allows, within budget. Record each route tried and its result, or the concrete obstacle that stopped it, with the command and its error. Stopping with budget left and a permitted route untried is not an obstacle.

Check the current templates first. Nothing in either template yet covers a baseline recipe, probe scope, scratch builds or evidence routes (the nearest text is the existing scratch-fixture rule and rules 11 and 12), so all five are still to add. Wording is the worker's, within the Constraints. The smoke tests required elements, not sentences.

## Constraints

Only the three Path claims may change. Edit no other file and no existing smoke. Do not run Git mutations. Do not touch the `state` entry of a run worktree: it is a deliberate symlink to the subscriber's state directory, and nothing added may tell a role to move, replace or remove it.

- **Growth limits.** Every dispatch pays for prompt text, so keep each instruction short and specific. The worker template stays at or under 11000 bytes and 104 lines (base 9606 bytes, 99 lines). The verifier template stays at or under 16000 bytes and 100 lines (base 14355 bytes, 92 lines). `wc -c` and `wc -l` on the template file decide.
- **No contradiction.** No line may tell a role to run a Git command that changes the repository (`worktree`, `stash`, `checkout`, `switch`, `reset`, `clean`, `prune`, `add`, `commit`, `restore`, `rebase`, `merge`, `branch`, `tag`, `cherry-pick`, `apply`, `am`, `mv`, `rm`) unless the same line forbids it, and none may run `mv`, `rm`, `unlink` or `ln` on the `state` link. The worker's existing ban on Git mutations, its rule on the `state` symlink and the verifier's state-substitution paragraph stay as they are.
- Add no `<<placeholder>>`, no numbered verifier rule and no new level-2 heading above the per-dispatch block in the worker template. Keep the per-dispatch block unchanged. Prose is British English with no em dashes.

## Checks

- red: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/vendor-skew-contract-smoke.sh

## Acceptance criteria

1. Both seats run the red Check, which names nine cases (`baseline-recipe`, `probe-scope`, `worker-scratch-build`, `verifier-scratch-build`, `evidence-routes`, `growth-limit`, `no-contradiction`, `placeholders-intact`, `controls`). Require exit 0 and a `PASS` line for each case. The Check renders both prompts through their real renderers.
2. Both seats run the four green Checks and require exit 0 for each. They cover the existing worker guidance, the numbered verifier rules, template skew and vendor skew.
3. The verifier runs `git diff <dispatch-base-sha> -- templates/worker-prompt.md templates/verifier-prompt.md` with the recorded SHA and `wc -c` and `wc -l` on both templates. Cite lines showing that each of the five instructions is present, is one line, sits where Deliverables says, and matches its proposal's approved scope (read-only baseline, supplemental probes, byte-matched scratch copy with the link kept in place, dependency copy carried into scratch builds, every permitted route tried). Reject a line that tells a role to change Git state or to move, replace or remove the `state` link, that contradicts the worker's ban on Git mutations, or that drifts beyond the approved scope, and reject growth past the Constraints.
4. The verifier reads the added lines for the reasons they exist: the baseline recipe uses an archive and no repository command; the probe line names scope limits the card sets; the scratch lines keep the `state` link in place in the worktree. Judge them against the evidence cited in the proposals, `promo-flow` stages 103, 112, 113 and 114 and `explainer-batch` stage 58, where those paths are readable, and record any that are not.

## Contract test

- **Test file:** `scripts/prompt-scratch-and-scope-contract-smoke.sh`
- **Assertions digest:** `sha256:85218f80735b6f549dae141b7e2c7b35035be6ea9c011acca928e06074aac69b`
- **Oracle proof:** At `69c2a725` the smoke exits 1 at `baseline-recipe`, its first case. Run alone, `baseline-recipe`, `probe-scope`, `worker-scratch-build`, `verifier-scratch-build` and `evidence-routes` each exit 1 on the base. `growth-limit`, `no-contradiction`, `placeholders-intact` and `controls` exit 0 on the base because the base adds nothing; they guard the candidate. On a scratch stand-in that makes the five edits every case passes and the smoke exits 0. Nineteen single-edit mutants of the stand-in each fail the case that gates them when that case is run: the archive removed or swapped for a worktree command, the return to the orchestrator, the probe sentence, the keep-in-place sentence in either template, the dependency copy in either template, the logs, the recorded obstacle, the each-route requirement, the FAIL and NOT JUDGED terms, padding past either growth limit, a `mv state` line, a `git stash` line, the lost ban, the lost link rule, and an extra placeholder.
- **Residual risk:** The smoke checks required elements by pattern on single lines, so a line that carries the elements but is awkward or too long within the byte limit still passes. Criteria 3 and 4 hold that judgement. The growth limits are sized from a stand-in 1116 bytes and 4 lines larger (worker) and 1007 bytes and 6 lines larger (verifier) than the base, with a margin of about 280 and 640 bytes.
- **Preparation receipt:** Harness class. Claims checked against the base: no template line yet covers any of the five instructions. Shared baseline at `69c2a725` (200 of 218 smokes exit 0) at `baseline/out/results.tsv`. `cwd-independence-smoke.sh`, `effort-flags-smoke.sh` and `panel-receipts-contract-smoke.sh` are non-zero on the base and are not Checks here. Regression rehearsal against the stand-in is in the report to the parent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker and verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only the three Path claims may change. Missing evidence, skipped criteria, altered frozen blocks or changes outside scope fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The Checks are offline and build disposable Git fixtures under a temporary directory. They need no network, provider or live service. In the run worktree, `state` is a symlink to the subscriber's state; leave it alone.
