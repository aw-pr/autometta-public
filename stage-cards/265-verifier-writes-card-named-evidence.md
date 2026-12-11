# Stage card 265: A verifier writes its evidence where the dispatch names, and nothing else

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/265-verifier-writes-card-named-evidence
- **Proposal:** P-20261115-425b, P-20261122-c3d5, P-20261124-6e97
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. Four small edits to one template and its three renderers, so medium worker effort and no frontier tier.
- **Open decisions:** 1. Direction. Recommended: (a) only. The rendered prompt allows the write to a harness-named directory; card-lint gains no rule. Cards 185 and 191 tried lint and declared ownership and both parked, and the operator rejected P-20261125-f756 on 3 December. 2. Destination. Recommended: every single and panel CLI dispatch gets `state/uat/<stage-id>/verifier/`. No metadata line switches it on, so there is no new grammar for lint and insertion to disagree on (card 191's three failures). The directory is one per stage, not one per verifier dispatch, and a later verifier may overwrite an earlier one's files; archiving per dispatch is a follow-up. 3. Seats with no file access. Recommended: all three SDK routes render `none` and send evidence to `additional_findings`, as stage 180's verifier did, and the orchestration chat copies it out by hand; extraction by the tick is a follow-up. Whether a criterion may still FAIL only because a seat could not save a file is left to each card. 4. Enforcement. Recommended: this card makes the rule one rule and harness-named, and adds no check. Nothing today checks that a verifier left the run worktree unchanged. A write under `state/` cannot land with the candidate, because the PASS commit stages every change except the state link (`scripts/tick.sh:2327-2334`). A write to source still would. A tick check comparing the worktree before and after the verifier is a separate outcome for a follow-up card. 5. Vendored templates. Both CLI renderers prefer the subscriber's own `templates/verifier-prompt.md`, and both affected subscribers vendor one. Fin-ops's copy already carries a local permission, scoped to the card's `state/uat` stage directory. Promo-flow's copy still has the blanket prohibition. As written, the card changes neither until they re-vendor, and a stale copy renders no `Evidence directory` line. Recommended: keep the line in the template and re-vendor promo-flow and fin-ops as an operator step after landing. The alternative is for the renderer to append an override block after the template, as the required contract check does, which would also reach stale copies. That needs a different frozen oracle, because the cases look for the line inside `## This dispatch`, so a re-freeze. A "no" to any of decisions 1 to 3 or 5 also changes the frozen cases and needs a new digest. 6. The read-only `autometta panel` path (`bin/autometta:337` runs `spawn-verifier-panel.sh --read-only`; its reports go to a temporary directory that is deleted on exit, and the Codex panellist gets no state grant, `scripts/spawn-verifier-panel.sh:538-544`). Recommended: that path renders `none`, as the SDK routes do, because an operator's ad hoc panel is not a dispatch and keeps nothing. The tick's panel dispatch keeps the stage directory. Judged by criterion 2, so a "no" changes no digest.
- **Seat gap:** check 15: the Codex worker sandbox denies `/bin/ps`, which `panel-run-tree-smoke.sh` needs for its process-group assertion (card 198, seat check of 30 November 2026); the verifier seat runs it
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 271. Admission decisions: the five were already open decisions; the read-only `autometta panel` path is new and added as decision 6, judged by criterion 2. Worker evidence: `panel-run-tree-smoke.sh` declared as a seat gap for the verifier seat. Verifier transport and scratch: the card now says the verifier runs on the Claude CLI route (the batch clone pins it) and that the write rule leaves disposable temporary directories outside the repository alone. Live prefix: the claim is narrowed, because the renderer already inserts per-stage established facts above `## This dispatch`; the card adds no per-stage text there. No digest change.

## Surfacing concern

`templates/verifier-prompt.md` tells the verifier "Do not mutate any file outside the artefact path" (line 37) and "Do not alter files outside the verifier artefact path" (line 67), and `scripts/verify-sdk.py:201` repeats the first. Cards with a visual or UAT criterion tell the same verifier to save screenshots or reproduction scripts under the stage's UAT directory. The two collide, and verifiers resolve it differently:

- Fin-ops 06 (P-20261115-425b) passed every app check and failed only because its verifier would not save screenshots.
- Autometta 180 attempt 2 (P-20261122-c3d5): the verifier embedded the reproduction in its verdict, and the orchestration chat copied it into `state/uat/180-verifier-clock/attempt-2/`. Card 180's attempt 3 re-brief made that the rule by hand.
- Promo Flow 71 (P-20261124-6e97) failed C11 on this alone after 166 of 166 tests and a clean visual review. Card 70's verifier wrote the same files without complaint.

What already exists. Card 185 (an evidence-ownership lint rule) parked after three attempts and was superseded by 191. Card 191 (an `Evidence capture: worker` metadata line, refused for any other value) parked after three attempts, and the operator rejected its proposal, P-20261125-f756, on 3 December. Neither landed. `scripts/card-lint.sh` has no evidence rule today. Both oracles stay red on the base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `skills/autometta-card-review/SKILL.md:178-179` already asks the preparer to probe that "the seat can write to its permitted evidence directory", but no prompt names that directory. `state/uat/<stage>/attempt-<n>/` is the orchestration chat's archive (`skills/autometta-requeue/SKILL.md:47-48`), not something the tick writes. The tick's own per-role directories are `fix/<round>/`, `referee/<round>/`, `reassessments/` and `verification-history/`. The referee prompt already writes only under its round directory (`templates/referee-prompt.md:34`).

Which seats can write there. A Claude CLI verifier runs with `--dangerously-skip-permissions` (`scripts/spawn-verifier.sh:1132`). A Codex CLI verifier runs with `--add-dir` on the resolved state directory (`scripts/models.sh:278-285`). Its sandbox is workspace-write by default, or full access for `Requires GUI`. Both can therefore write `state/uat/<stage>/verifier/`; this was read from the code and not probed in a live seat. A subscriber can set `codex.sandbox: read-only` in `.autometta.local.yaml` (`resolve_codex_sandbox`, `scripts/models.sh`). A Codex verifier there cannot write even its report, so that case is outside this card. Fin-ops 06's verifier was a Claude CLI seat and Promo Flow 71's a Codex CLI seat (their artefacts' `verifier_invocation`). So all three incidents were seats this card covers. The three SDK routes write nothing themselves. `verify-sdk.py` calls the Messages API, `verify-sdk-agent.py` runs with `tools=[]`, and `verify-sdk-openai.py` uses a read-only thread. The script writes the artefact from the reply.

## Objective

Every verifier prompt carries one write rule. The verifier writes its JSON report at the artefact path and, where the dispatch names an evidence directory, independent evidence files under that directory, and nothing else. Single and panel CLI dispatches name the stage's own `state/uat/<stage-id>/verifier/` in the per-dispatch block. The SDK routes say they have none and send evidence to `additional_findings`.

## Grammar

| Line | Where | Form |
|---|---|---|
| `` - Evidence directory: `state/uat/<stage-id>/verifier/` `` | the `## This dispatch` section of the single CLI prompt (`scripts/spawn-verifier.sh`) and the Codex panellist prompt (`scripts/spawn-verifier-panel.sh`) | exactly this text, with the dispatch's own stage id, once in the whole prompt |
| `- Evidence directory: none ...` | anywhere in the SDK prompt (`build_static_block` plus `build_variable_block` in `scripts/verify-sdk.py`, shared by the agent and OpenAI SDK scripts), and in `## This dispatch` of the Codex panellist prompt on the read-only `autometta panel` path (Open decision 6) | begins `- Evidence directory: none`, names `additional_findings` on the same line, once in the whole prompt |

This card adds no per-stage text above `## This dispatch`, the cacheable prefix (template lines 1 to 4). The single CLI renderer already inserts a per-stage established-facts section there when the facts ledger has entries for the stage (`scripts/spawn-verifier.sh`, the `<<established-facts-section>>` line). So the template text before that line and between it and `## This dispatch` is what stays identical across stages, not the whole live prefix.

## Inputs (read these in your own context)

- `templates/verifier-prompt.md` (lines 35 to 37 Output destination, 67, and the `## This dispatch` block at 77 to 84)
- `scripts/spawn-verifier.sh`: `render_prompt` (about 114 to 156)
- `scripts/spawn-verifier-panel.sh`: `render_panel_prompt` (about 166 to 179)
- `scripts/verify-sdk.py`: `build_static_block` (about 380 to 408), `_DISPATCH_CONTRACT_REMINDERS` (about 193 to 210) and `build_variable_block` (about 573 to 625)
- `scripts/verifier-prompt-wording-contract-smoke.sh` (card 234): it pins exactly twelve numbered rules, each of seven placeholders exactly once, and no heading after `## This dispatch`
- `scripts/verdict-class-contract-smoke.sh` case (f) (card 198): it reads the template and the SDK static block and reminders
- `scripts/verifier-evidence-writes-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `templates/verifier-prompt.md`: replace the two blanket prohibitions with one rule. Keep "Do not commit". The verifier writes only its JSON report at the artefact path and any independent evidence files the card asks for under the evidence directory named in "This dispatch", and cites each file in its report. That directory wins even where the card names another place, and evidence saved there satisfies a criterion that names another place for the same files. Every other file, source and state alike, stays unchanged. Where "This dispatch" names no directory, evidence goes in `additional_findings`. The rule governs files in the repository, the run worktree and the subscriber's `state/`. It does not stop the verifier creating disposable temporary directories outside the repository with `mktemp -d` for its own fixtures, as method rule 12 and the smokes already do. Files there are not evidence, and the verifier does not cite them as evidence. Add one `Evidence directory` line to the `## This dispatch` block through a new placeholder of its own. Do not reuse `<<stage-id>>`: card 234's smoke requires each existing placeholder exactly once. Keep the twelve numbered method rules as they are and add no heading.
2. `scripts/spawn-verifier.sh` `render_prompt`: fill the new placeholder so the line reads exactly as the grammar table's first row, with the stage id being dispatched.
3. `scripts/spawn-verifier-panel.sh` `render_panel_prompt`: the same, with the same directory, for the tick's panel dispatch. On the read-only `autometta panel` path, render the grammar table's second-row form instead (Open decision 6). Pass that mode as an optional fifth argument. A call with the current four arguments must keep the dispatch behaviour, because the frozen oracle calls it that way under `set -u`.
4. `scripts/verify-sdk.py`: `build_static_block` fills the new placeholder so the SDK prompt's only `Evidence directory` line is the grammar table's second row. Keep the fill constant across stages, so the static block stays cacheable. Change the reminder at about line 201 to match: no blanket "outside the artefact path" prohibition, and evidence goes in `additional_findings`. `verify-sdk-agent.py` and `verify-sdk-openai.py` share these builders and need no change of their own.

## Constraints

Path claims: `templates/verifier-prompt.md`, `scripts/spawn-verifier.sh`, `scripts/spawn-verifier-panel.sh`, `scripts/verify-sdk.py`.

- Add no per-stage text before `## This dispatch` on the CLI route (the existing established-facts insertion aside), and keep `build_static_block` constant on the SDK route. Per-stage text goes only in the trailing block or the SDK variable block.
- Keep the wording matched by card 198's `RULE` and class and field names (`verdict-class-contract-smoke.sh`), card 234's rule count, placeholder set and section order, and card 251's verdict wording.
- No `card-lint.sh`, `add-stage.sh`, stage-card template or skill change. The preparation trial adds no card-time checks, so `skills/autometta-card-review` and `skills/autometta-oracle` are out of bounds.
- The independent verifier runs on the Claude CLI route. The batch clone's `.autometta.local.yaml` pins `verifier.claude.transport: cli`, so it has a shell to run the Checks and read the diff. A tool-free SDK seat cannot judge this card. If the route resolves to an SDK transport, that is an environment FAIL, not a verdict on the candidate.
- Timing: no Check has a timing budget. A known-red contract is judged unchanged from base unless its first failure is of a different kind. A Check that fails once under load is decided by a serial rerun.
- A subscriber whose own vendored `templates/verifier-prompt.md` predates this card keeps its old wording, because both CLI renderers prefer the subscriber's copy. That is existing vendoring behaviour and is not changed here.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Three read this card's claimed files and stay red for their recorded first failures: `panel-receipts-contract-smoke.sh` (spawn-verifier.sh), `sdk-pin-smoke.sh` and `dependency-graph-smoke.sh` (environment gaps). `card-check-contract-smoke.sh` (191) and `shared-preflight-contract-smoke.sh` (185) assert evidence-ownership lint rules this card does not touch; they stay red.
- On the panel and SDK routes, `<<established-facts-section>>` is left unfilled on the base. That leak predates this card, is not judged, and the oracle tolerates it by name. Fixing it is a follow-up.

## Checks

- red: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verdict-class-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/live-lesson-lookup-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/advisor-order-smoke.sh
- green: bash scripts/verify-sdk-schema-path-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh
- green: bash scripts/lesson-receipts-panel-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/proposals-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's five cases are the whole of its coverage. Each reads a prompt as a seat receives it: the single CLI prompt from `scripts/spawn-verifier.sh` with `AUTOMETTA_DRY_RUN=1`, the Codex panellist prompt from the real `render_panel_prompt`, and the SDK prompt from the real `build_static_block` and `build_variable_block`. Each fixture card's criterion asks the verifier to save a screenshot under the stage UAT directory.
   - `cli-names-own-directory`: the prompts for stages `90-alpha` and `91-beta` each carry, in `## This dispatch`, exactly the grammar table's first row with their own stage id, once in the whole prompt, and never the other stage's directory.
   - `cli-one-write-rule`: no sentence forbids every file but the artefact path without mentioning evidence. One sentence limits writes to the evidence directory named in This dispatch with "only". "Do not commit" remains, and no placeholder is left unfilled.
   - `cli-prefix-stable`: for two fixture stages with no facts ledger, the text before `## This dispatch` is identical (a guard; it passes on the base). It does not cover a live prompt with established facts, which differs per stage on the base too.
   - `panel-names-own-directory`: the panellist prompt for `92-gamma` meets the first two cases' rules for its own stage.
   - `sdk-no-file-access`: the SDK prompt has exactly one `Evidence directory` line, which reads `none` and names `additional_findings`. It never names `state/uat/90-alpha/verifier/`, and it meets the write-rule case. The static block (everything before `## Stage-specific context`) is identical for `90-alpha` and `91-beta`.
2. The independent verifier confirms from the diff against the recorded dispatch base that only the four claimed files changed. It confirms that `verify-sdk.py`'s fill of the new placeholder is the same for every stage, and that the numbered method rules and the verdict and class wording are unchanged. It reads the new template sentence for the three clauses of Deliverable 1 the oracle cannot measure: evidence in the dispatch directory satisfies a criterion naming another place, every file is cited in the report, and disposable temporary directories outside the repository stay permitted. For Deliverable 3 it calls `render_panel_prompt` with the read-only mode and checks the line reads `none` and names `additional_findings`, or matches the operator's answer to Open decision 6. A four-argument call must still render the stage directory. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/verifier-evidence-writes-contract-smoke.sh`
- **Assertions digest:** `sha256:48a5f135415cba2673405e8f1816b04112af712f3f3c4b36bcd1e411d1ed7443`
- **Oracle proof:** On dev `08131bb` with `AUTOMETTA_HOME` exported to a temporary directory, each case run alone:
  - `cli-names-own-directory` exits 1 at "This dispatch must carry exactly the line '- Evidence directory: `state/uat/90-alpha/verifier/`'; found []".
  - `cli-one-write-rule` exits 1 at "a sentence still forbids every file but the artefact: 'do not mutate any file outside the artefact path.'".
  - `panel-names-own-directory` exits 1 at the first case's message for `92-gamma`.
  - `sdk-no-file-access` exits 1 at "want exactly one Evidence directory line, found []".
  - `cli-prefix-stable` passes, as a guard should.

  Witness: every render succeeded on the base before its assertion ran. The dry run exited 0, the lifted panel renderer printed the prompt, and `verify-sdk.py` imported with the standard library alone and returned both blocks. So each red is the prompt's, not the fixture's. Positive control: a stand-in in a scratch worktree outside the repo made the four deliverable edits. It used a new `<<evidence-path>>` placeholder, filled with the stage directory by both CLI renderers and with a constant `none (...)` by `verify-sdk.py`. All five cases and the full run passed in about two seconds. Six mutants stayed red: the template sentence pasted with no rendered line (`cli-names-own-directory`, `panel-names-own-directory`, `sdk-no-file-access`), a grant of `state/uat/` without the stage (both directory cases), the SDK route granting the stage directory (`sdk-no-file-access`), template line 67's old sentence restored alone (`cli-one-write-rule`, `panel-names-own-directory`, `sdk-no-file-access`), the old SDK reminder restored alone (`sdk-no-file-access`), and a per-stage value in the SDK static block (`sdk-no-file-access`, "the SDK static block differs between two stages"). The last three were added after review because the base masks them behind earlier failures.
- **Regression rehearsal:** On `08131bb` and on the stand-in, with a fresh `AUTOMETTA_HOME` for each run, four at a time, every green Check above exited 0 on both trees. Nine other smokes that read the claimed files gave the same exit on both trees and are not listed. `effort-flags`, `local-route`, `log-streams`, `mcp-isolation`, `reassessment`, `sandbox-grants`, `state-writable` and `verifier-tick-wake` exited 0. `sdk-cache-smoke.sh` exited 2 on both, because it needs a live API key. `cwd-independence-smoke.sh` exited 1 on both, because `retro-grade-batch.py` wants a `state/state.yaml` the lane tree lacks. `claude-chrome-smoke.sh` failed once on the stand-in under parallel load ("GUI card without manifest opt-in keeps the setup-token pair") and passed three times serially there and twice on the base. So it is load-sensitive and not affected by this change.

## Out of scope

- Lint or insertion rules about evidence ownership (cards 185 and 191) and retiring or editing their oracles.
- A tick check that the verifier left the worktree unchanged (Open decision 4).
- Archiving verifier evidence per dispatch, and the tick copying evidence out of `additional_findings` (Open decisions 2 and 3).
- The unfilled `<<established-facts-section>>` on the panel and SDK routes.
- `templates/worker-prompt.md`, `templates/fixer-prompt.md` and `templates/referee-prompt.md`.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories. The oracle takes about two seconds and starts no agent. `verifier-not-judged-contract-smoke.sh` takes about two minutes.
