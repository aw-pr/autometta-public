# Stage card 198: A FAIL verdict says what kind of failure it found

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/198-verdict-failure-class
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** GPT Sol workers under a Claude verifier have the best first-pass record in the fleet's cost logs (GPT-6.1 Sol with an Opus 5.5 verifier passed 32 of 39 stages first time, about $2 a landed stage). The change is schema, prompt and Python, not the tick's state machine, so a medium-effort Sol worker is enough. Opus 5.5 at high because the verifier has to judge prompt wording and whether older readers still work.
- **Open decisions:**
  1. The frozen test is not yet authored or digested (`autometta-oracle`, before queueing).
  2. Baselines, the seat check and the cold read by the other family are pending (`autometta-card-review`).
  3. Whether `failure_class` is required by the schema on a FAIL criterion or only by the prompt. Recommended: optional in the schema, required by the prompt, and an absent value reads as `unclassified`. Every verdict already recorded under `state/verifiers` and `state/uat` lacks the field, so a required field would reject them.
  4. How a breached Constraint, or a failed required contract check, is recorded, since criteria ids are the card's acceptance criterion numbers. Recommended: one extra criteria entry numbered after the card's last criterion, whose `breaks` quotes the constraint or names the required check. Without it the rule "overall is FAIL exactly when a criteria entry is FAIL" contradicts method item 6 of the prompt, which makes a failed required check an automatic `overall: FAIL`, and it repeats the 193 shape described below.
  5. Whether the panel synthesis is bound by that rule. It cannot be: `scripts/spawn-verifier-panel.sh` takes `criteria` from the first panellist that voted and sets `overall` by majority, so a FAIL majority over a first voter who passed everything gives an all-PASS list under an `overall` of FAIL, and a missing quorum gives an empty list. Recommended: the rule binds a single verifier and each panellist's own artefact, the panel schema carries the new fields through unchanged, and the synthesis is left as it is (the panel's voting rule is out of scope).
  6. Whether code rejects a verifier artefact whose `overall` is FAIL with no FAIL criterion, for example in `validate_envelope` in `scripts/verify-sdk.py`. Recommended: no. Rejection would turn a recorded verdict into an invalid report on the SDK route and could not apply to the CLI routes, so the prompt states the rule and the frozen test asserts that it does. Enforcement can follow once the fix loop reads the field.
  7. How `recovery-report` carries the fields. `failed_criteria` in `scripts/lib/recovery_report.py` is a list of ids that `newly_failing_criteria` compares, and recorded history files under `state/uat/*/verification-history` already hold it in that shape. Recommended: leave `failed_criteria` as ids and add `failed_classes`, one `{id, failure_class, defect_class, breaks}` object per failed criterion, with `unclassified` for an absent field, in both the stored event and the report entry.
  8. Where the "recovery-plan" output is built. It is `scripts/lib/reassessment.py`, in `plan` mode, not `scripts/lib/recovery_report.py`, and it projects only four keys per failed criterion. Recommended: this card changes both files and the frozen test asserts both outputs.

## Surfacing concern

Measured on 30 November 2026 across the fleet's cost logs and archived verdicts: 228 verifier FAIL verdicts, and for about 150 of them nobody can now say what kind of failure it was. Verdict text survives for 76, and those had to be classified by reading prose. The design that needs the answer is `docs/proposals/fix-loop.md`: an implementation-class FAIL goes to a fixer, anything else to a referee.

The orchestration chat does that classification by hand today. `skills/autometta-escalations/SKILL.md` makes it Procedure step 3, and the route table that follows it is chosen from the result. A chat that is away, or a loop that is not a chat, has nothing to read it from.

The commonest pattern across consecutive FAILs is a new variant of the same class each round. Contract-crawler card 35 failed on a symlinked ancestor, then on `alias/../backup`, then on an unvalidated source root, and 13 traversal cases were found only on the final attempt (P-20261117-0d2e). A verdict that named the class would have let the repair sweep it.

Some verdicts cannot be read at all. Autometta 193 attempts 1 and 2 carry criteria that all read PASS under `overall: FAIL` (`state/uat/193-panel-lesson-receipts/attempt-1/verifier.json` and `attempt-2/verifier.json`); the reason sits in `additional_findings`, as a constraint failure. A jev-the-underwriter verdict had the same shape (P-20261122-878a). The reader cannot tell what failed.

This card adds the fields and the rule and does no routing. Routing on the class is card 201.

## Objective

Every failed criterion in a verifier artefact says what kind of failure it is, which wider class of cases it belongs to and which criterion, rule or constraint of the card it breaks. An overall FAIL always names at least one failed criterion. Readers and artefacts that predate the fields keep working.

## Inputs (read these in your own context)

- `schemas/verifier.json`
- `schemas/verifier-panel.json`
- `templates/verifier-prompt.md`
- `scripts/verify-sdk.py`
- `scripts/verify-sdk-agent.py`
- `scripts/verify-sdk-openai.py`
- `scripts/spawn-verifier.sh`
- `scripts/spawn-verifier-panel.sh`
- `scripts/lib/reassessment.py`
- `scripts/lib/recovery_report.py`
- `scripts/phat-controller.sh`
- `scripts/validate-verifier-artefacts.sh`
- `scripts/reassessment-smoke.sh`
- `docs/proposals/fix-loop.md`
- `docs/verification.md`
- `docs/sdk-verifier.md`
- `docs/tick-loop.md` (section (d))
- `docs/dispatch-contract.md`
- `state/uat/193-panel-lesson-receipts/attempt-1/verifier.json`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `schemas/verifier.json`: each criteria item gains three optional properties. `failure_class` is a string enum of `implementation`, `oracle`, `card` and `environment`. `defect_class` is a non-empty string naming the general class of inputs or behaviours the finding belongs to, not the single instance. `breaks` is a non-empty string naming the criterion, rule or constraint of the card the finding breaks. None is added to `required`, and `additionalProperties` stays false.
2. `schemas/verifier-panel.json`: the criteria item gains the same three properties with the same definitions. This is the smallest change that carries them through, because its criteria items are closed (`additionalProperties: false`) and `scripts/spawn-verifier-panel.sh` copies the first voting panellist's `criteria` array into the synthesis unchanged.
3. `templates/verifier-prompt.md`, Required method and Output contract. A one-sentence test for each of the four classes, which a reader can apply to a finding. A finding is named by its class and not only by its instance: `defect_class` says what wider set of cases the instance stands for. Each FAIL cites what it breaks. A finding that breaks no criterion, rule or constraint of the card goes in `additional_findings` and fails nothing. `overall` is FAIL exactly when at least one criteria entry is FAIL. The Output contract example shows a FAIL entry with the three fields. A breached Constraint or a failed required check is recorded as one extra criteria entry, as decision 4 recommends. The wording invites no FAIL on a finding that breaks nothing in the card.
4. `scripts/verify-sdk.py`: the `_DISPATCH_CONTRACT_REMINDERS` block states the converse of its existing `overall` line (an overall FAIL needs a FAIL criterion) and the three fields. `scripts/verify-sdk-agent.py` and `scripts/verify-sdk-openai.py` need no edit because both take the rubric from `build_static_block` and the schema from `verifier_schema()`; confirm that and say so in the envelope. If either embeds its own contract text, change it.
5. `scripts/spawn-verifier-panel.sh`: no edit if the worker confirms the synthesis passes criteria through untouched (it reads `.criteria` with `jq -c` and does not rebuild the entries). If anything rebuilds an entry, carry the three fields.
6. `scripts/lib/reassessment.py`: the `plan` output, which `phat-controller.sh recovery-plan` prints, shows each failed criterion with `failure_class`, `defect_class` and `breaks`, each `unclassified` when the artefact lacks it. `scripts/lib/recovery_report.py`: `failed_classes` as decision 7 recommends. The ids in `failed_criteria` and the comparison in `newly_failing_criteria` do not change.
7. `docs/verification.md` (the Verifier report format list), `docs/tick-loop.md` section (d) (the Fields example and the sentence after it), `docs/dispatch-contract.md` (Step 5, Verifier handoff, and the `overall: FAIL` bullet that follows the commit rule) and `docs/sdk-verifier.md` (the artefact example and the Rubric schema paragraph) describe the same fields and the same rule. The last is a consumer found by claims closure and is claimed here.
8. `scripts/verdict-class-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

Consumers of `criteria` that need no change, and the reason: `scripts/tick.sh` reads the first FAIL criterion's `id`, `name` and `evidence` for a preservation reason and a fact object, and is not touched; `scripts/agent-ticker.sh` and `scripts/repo-ticker-proto.py` show the first failed criterion's id and name; `scripts/verifier-bake-off-score.py` compares ids and verdicts only; `scripts/validate-verifier-artefacts.sh` validates against the schema file it loads. All of them ignore unknown keys.

## Constraints

- Every artefact already under `state/verifiers` and `state/uat` still validates against `schemas/verifier.json`: on 30 November 2026, 105 files, using a Python with `jsonschema` (`PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" scripts/validate-verifier-artefacts.sh state/verifiers/*.json state/uat/*/*/verifier.json`). The schema therefore does not tie `overall` to `criteria`: 193's attempts 1 and 2 are valid and stay valid.
- A reader that meets an artefact without the fields treats the value as `unclassified` and does not fail.
- Nothing changes in how a PASS is decided or landed. `scripts/tick.sh` is not touched. Verdicts already recorded are not rewritten.
- The frozen blocks of other cards are untouched.
- A subscriber repo with its own vendored `templates/verifier-prompt.md` keeps working because the fields are optional. `scripts/spawn-verifier.sh` prefers the template in the run worktree (`render_prompt`, lines 91 to 94, falling back to the autometta copy), `scripts/spawn-verifier-panel.sh` does the same (`render_panel_prompt`, lines 164 and 165), and `scripts/verify-sdk.py` reads `templates/verifier-prompt.md` relative to the worktree. A vendored prompt that predates this card does not ask for the fields, the schema still accepts what it produces, and `scripts/autometta-vendor-check.sh` reports the copy as drifted until it is refreshed. Refreshing subscribers is not part of this card.
- The verifier schema is not vendored and is read from the autometta tree by every SDK route (`SCHEMA` in `scripts/verify-sdk.py`). The CLI routes receive no schema, so for them the template is the only carrier of the fields.
- The static block of the SDK prompt includes the schema text, so this change rewrites that cached prefix once. That is expected and is not a regression.
- Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/verdict-class-contract-smoke.sh` and it exits 0. Baseline: pending. It needs a Python with `jsonschema`: the default `python3` here has none, and the JupyterLab interpreter at `$(brew --prefix jupyterlab)/libexec/bin/python3` has it. The frozen test finds one itself, as `scripts/ready-siblings-landing-contract-smoke.sh` does. The frozen test will assert:
   a. `schemas/verifier.json` accepts a FAIL artefact whose failed criterion carries `failure_class`, `defect_class` and `breaks`, and accepts a legacy FAIL artefact without them.
   b. It rejects a criterion whose `failure_class` is not one of `implementation`, `oracle`, `card`, `environment`, and rejects an empty `defect_class` or `breaks`.
   c. `schemas/verifier-panel.json` accepts a synthesis whose criteria carry the three fields, and one whose criteria do not.
   d. The `plan` helper behind `scripts/phat-controller.sh recovery-plan` prints, for a fixture verdict with two failed criteria, the class, defect class and what each breaks, and prints `unclassified` for each field of a legacy verdict.
   e. `scripts/lib/recovery_report.py` carries `failed_classes` for the same two fixtures and leaves `failed_criteria` as ids.
   f. The prompt contains the four class names and the rule that `overall` is FAIL exactly when a criteria entry is FAIL. The test renders the SDK static block offline with `python3 -c` through `importlib` on `scripts/verify-sdk.py`, from the repo root, calling `build_static_block()` (the same seam `scripts/advisor-order-smoke.sh` uses), and reads `templates/verifier-prompt.md` for the CLI route, which fills only `<<placeholders>>` in it (`render_prompt` in `scripts/spawn-verifier.sh`). `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh` have no print or dry-run mode and run `main` when sourced, so the test does not source them.
   g. Every file under `state/verifiers` and `state/uat/*/*/verifier.json` that exists validates against the schema, which includes 193's all-PASS FAIL verdicts.
2. Both seats run the existing smokes that cover the verifier schema, the prompt and the recovery report, and each exits 0. Baseline: pending. The commands are `bash scripts/reassessment-smoke.sh`, `bash scripts/recovery-policy-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/verify-sdk-schema-path-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh`, `bash scripts/panel-run-tree-smoke.sh`, `bash scripts/panel-receipts-contract-smoke.sh` and `bash scripts/advisor-order-smoke.sh`. Run each with `AUTOMETTA_HOME="$(mktemp -d)"`, because not all of them isolate the controller home themselves (P-20261126-a2e5).
3. The verifier reads `templates/verifier-prompt.md` and judges the wording. Baseline: pending (the current prompt has no class text, so the criterion is judged on the candidate only). Each class definition is a one-sentence test a reader can apply to a finding, and the four tests do not overlap. No wording invites a verifier to fail a stage on a finding that breaks no criterion, rule or constraint of the card. The verifier also confirms that the wording does not contradict method item 6 (a failed required check) and that the SDK reminders in `scripts/verify-sdk.py` agree with the template.
4. The verifier confirms the compatibility constraints with commands of its own. Baseline: pending. It validates the corpus with `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" scripts/validate-verifier-artefacts.sh state/verifiers/*.json state/uat/*/*/verifier.json`, runs `recovery-plan` against a fixture whose verdict lacks the fields, and confirms by `git diff` that `scripts/tick.sh` and every other card's frozen block are unchanged.

The worker cites the outputs of the frozen test and the eight smokes in its envelope. The verifier records commands and observations for every criterion.

## Contract test

- **Test file:** `scripts/verdict-class-contract-smoke.sh`
- **Assertions digest:** `pending (autometta-oracle, before queueing)`
- **Oracle proof:** `pending`

## Out of scope

- Routing on the class (card 201). Nothing reads `failure_class` to choose a route in this card.
- `scripts/tick.sh`, including its failure counting and the preservation reason.
- The fact ledger.
- Rewriting any verdict already recorded, or backfilling classes onto history.
- The panel's voting rule and its synthesis of `overall` (decision 5).
- The class names used by `skills/autometta-escalations/SKILL.md` Procedure step 3 (frozen-contract conflict, card defect, implementation defect, infrastructure or quota, halt). Aligning that skill with the four classes belongs to card 203.
- Refreshing vendored copies in subscriber repos.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt, against a fleet median of 7.8M per landed stage for a Sol worker under an Opus 5.5 verifier.

## Dispatch envelope

Worker writes `state/envelopes/198-verdict-failure-class.json`. Verifier writes `state/verifiers/198-verdict-failure-class.json`.

The worker's envelope cites the output of `bash scripts/verdict-class-contract-smoke.sh` and of each smoke in criterion 2, states whether `scripts/verify-sdk-agent.py`, `scripts/verify-sdk-openai.py` and `scripts/spawn-verifier-panel.sh` needed an edit and why, and lists any path changed outside Deliverables with a sentence on why. The verifier records the commands it ran and what it observed for every criterion, and writes the three new fields on any failed criterion of its own report.

## Family-specific notes

The Claude verifier runs `claude -p` with `--dangerously-skip-permissions`, or the SDK route where its preconditions hold; its own artefact is the first one written under the new prompt, and an omitted field is still valid. The Codex worker runs under workspace-write. The frozen test and every smoke above write only under their own temporary directories and need no network and no GUI. A Python with `jsonschema` is the one environment dependency: both seats reach it through the JupyterLab interpreter named in criterion 1.
