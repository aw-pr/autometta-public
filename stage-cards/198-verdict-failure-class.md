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
- **Open decisions:** none
- **Cold read:** Codex GPT-6.2 Sol, read-only, 30 November 2026, one read of cards 198, 199 and 199a together (179,307 tokens). Its material findings are folded in below. Seat check the same day: a Codex GPT-6.2 Sol session under workspace-write ran every acceptance command of the three cards (63,272 tokens); the results are recorded beside the criteria.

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
3. `templates/verifier-prompt.md`, Required method and Output contract. A one-sentence test for each of the four classes, which a reader can apply to a finding. A finding is named by its class and not only by its instance: `defect_class` says what wider set of cases the instance stands for. Each FAIL cites what it breaks. A finding that breaks no criterion, rule or constraint of the card goes in `additional_findings` and fails nothing. `overall` is FAIL exactly when at least one criteria entry is FAIL. The Output contract example shows a FAIL entry with the three fields. A breached Constraint or a failed required check is recorded as one extra criteria entry numbered after the card's last criterion, whose `breaks` quotes the constraint or names the required check, so that the rule tying `overall` to the criteria and method item 6 agree. The rule binds a single verifier and each panellist's own artefact, not the panel synthesis. The wording invites no FAIL on a finding that breaks nothing in the card. The frozen test reads this wording, so it is part of the deliverable: each of the four class names and each of the three field names appears in backticks or quotes, and the rule is written as one sentence in which `overall` is FAIL "exactly when" (or "if and only if") at least one criteria entry is FAIL. Where two classes fit one finding, the prompt tells the verifier to name the one whose repair has to come first: `environment` before `card`, `card` before `oracle`, `oracle` before `implementation`. Each breached constraint and each failed required check gets its own entry, numbered on from the card's last criterion.
4. `scripts/verify-sdk.py`: the `_DISPATCH_CONTRACT_REMINDERS` block states the converse of its existing `overall` line (an overall FAIL needs a FAIL criterion) and the three fields. `scripts/verify-sdk-agent.py` and `scripts/verify-sdk-openai.py` need no edit because both take the rubric from `build_static_block` and the schema from `verifier_schema()`; confirm that and say so in the envelope. If either embeds its own contract text, change it. The reminders name the three fields in backticks or quotes and carry the same one-sentence rule, under the existing `## Dispatch contract reminders` heading; the static block keeps its `## Artefact output schema` heading, which the frozen test uses to find the rubric.
5. `scripts/spawn-verifier-panel.sh`: no edit if the worker confirms the synthesis passes criteria through untouched (it reads `.criteria` with `jq -c` and does not rebuild the entries). If anything rebuilds an entry, carry the three fields.
6. `scripts/lib/reassessment.py`: the `plan` output, which `phat-controller.sh recovery-plan` prints, shows each failed criterion with `failure_class`, `defect_class` and `breaks`, each `unclassified` when the artefact lacks it. `scripts/lib/recovery_report.py`: `failed_classes`, one `{id, failure_class, defect_class, breaks}` object per failed criterion in both the stored verification-history event and the report entry, with `unclassified` for each absent field. The ids in `failed_criteria` and the comparison in `newly_failing_criteria` do not change.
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

1. Both seats run `bash scripts/verdict-class-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at e9b0a7e (exit 1 in 1.6 seconds), at point (a): `FAIL: 198-verdict-failure-class: (a) classed FAIL criterion: rejected: Additional properties are not allowed ('breaks', 'defect_class', 'failure_class' were unexpected)`. It needs a Python with `jsonschema`: the default `python3` here has none, and the JupyterLab interpreter at `$(brew --prefix jupyterlab)/libexec/bin/python3` has it. The frozen test finds one itself, as `scripts/ready-siblings-landing-contract-smoke.sh` does. The frozen test will assert:
   a. `schemas/verifier.json` accepts a FAIL artefact whose failed criterion carries `failure_class`, `defect_class` and `breaks`, and accepts a legacy FAIL artefact without them.
   b. It rejects a criterion whose `failure_class` is not one of `implementation`, `oracle`, `card`, `environment`, and rejects an empty `defect_class` or `breaks`.
   c. `schemas/verifier-panel.json` accepts a synthesis whose criteria carry the three fields, and one whose criteria do not.
   d. The `plan` helper behind `scripts/phat-controller.sh recovery-plan` prints, for a fixture verdict with two failed criteria, the class, defect class and what each breaks, and prints `unclassified` for each field of a legacy verdict.
   e. `scripts/lib/recovery_report.py` carries `failed_classes` for the same two fixtures and leaves `failed_criteria` as ids.
   f. The prompt contains the four class names and the rule that `overall` is FAIL exactly when a criteria entry is FAIL. The test renders the SDK static block offline with `python3 -c` through `importlib` on `scripts/verify-sdk.py`, from the repo root, calling `build_static_block()` (the same seam `scripts/advisor-order-smoke.sh` uses), and reads `templates/verifier-prompt.md` for the CLI route, which fills only `<<placeholders>>` in it (`render_prompt` in `scripts/spawn-verifier.sh`). `scripts/spawn-verifier.sh` can print a rendered prompt with `AUTOMETTA_DRY_RUN=1`, but only for a card and a work tree it is given, and both spawn scripts run `main` when sourced, so the test reads the template and does not source them.
   g. Validate synthetic classed and legacy verdict files and an archived all-PASS overall FAIL file against the production schema.
2. Both seats run six existing smokes that cover the verifier schema, the prompt and the recovery report, and each exits 0: `bash scripts/reassessment-smoke.sh`, `bash scripts/recovery-policy-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/verify-sdk-schema-path-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh` and `bash scripts/advisor-order-smoke.sh`. The verifier seat alone also runs `bash scripts/panel-run-tree-smoke.sh`, which exits 0 there: the Codex worker's sandbox denies `/bin/ps` (`scripts/panel-run-tree-smoke.sh: line 232: /bin/ps: Operation not permitted`, seat check of 30 November 2026), so the worker says in its envelope that it could not run that one and does not count it. Run each with `AUTOMETTA_HOME="$(mktemp -d)"`, because not all of them isolate the controller home themselves (P-20261126-a2e5). Baseline: all seven exit 0 outside the sandbox on 30 November 2026 at e9b0a7e, run one at a time (29 seconds, under 1, 11, under 1, 3, 50 for the panel smoke, and under 1); the six exit 0 in the Codex seat too. An eighth, `bash scripts/panel-receipts-contract-smoke.sh`, is card 193's frozen contract and is red on the base (`FAIL: 193: before consumption, want exposures for members 1 (Sonnet) and 2 (Codex) only`, twice, 7 seconds) because 193 is parked. It is not a criterion of this card: the worker leaves that file untouched and the verifier confirms it fails with the same line as on the base.
3. The verifier reads `templates/verifier-prompt.md` and judges the wording. Baseline: none to run (the current prompt has no class text, so the criterion is judged on the candidate only). Each class definition is a one-sentence test a reader can apply to a finding, and the four tests do not overlap. No wording invites a verifier to fail a stage on a finding that breaks no criterion, rule or constraint of the card. The verifier also confirms that the wording does not contradict method item 6 (a failed required check) and that the SDK reminders in `scripts/verify-sdk.py` agree with the template.
4. The verifier confirms the compatibility constraints with commands of its own. Baseline: on 30 November 2026 at e9b0a7e the corpus command validates all 105 files with no FAIL line, in under 1 second. A separate read-only operator diagnostic can inspect live schema drift with `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" scripts/validate-verifier-artefacts.sh state/verifiers/*.json state/uat/*/*/verifier.json`. The verifier runs `recovery-plan` against a fixture whose verdict lacks the fields, and confirms by `git diff` that `scripts/tick.sh` and every other card's frozen block are unchanged. The frozen test does not reach the following, so the verifier checks each and fails the stage on any of them: the four documentation deliverables say what the code does; a recovery report built from a verification-history file written before this change still renders, with `unclassified` where it has no class; a verdict carrying only one or two of the three fields shows those and `unclassified` for the rest; `newly_failing_criteria` gives the same answer for the same pair of verdicts before and after the change; both schemas reject a `defect_class` or `breaks` that is not a string and a criterion key they do not define, and the panel schema rejects an unknown `failure_class`; and the rule sentence in the prompt and in the SDK reminders says that `overall` is FAIL exactly when a criteria entry is FAIL, not its converse or its negation.

The worker cites the outputs of the frozen test and the six smokes in its envelope. The verifier records commands and observations for every criterion.

## Contract test

- **Test file:** `scripts/verdict-class-contract-smoke.sh`
- **Assertions digest:** `sha256:76a2349e74f7dbfa14196898f8a67a08ba4cdc10362a14756e06b720bf35d7cd`
- **Oracle proof:** Red on the base at e9b0a7e: the first failing assertion is point (a), where `schemas/verifier.json` rejects a FAIL criterion carrying `failure_class`, `defect_class` and `breaks` (`additionalProperties` is false and the properties do not exist). A throwaway reference (schema properties in both schemas, one prompt item plus an output-contract example, the SDK reminders, and the two Python outputs) turned every point (a) to (g) green in 1.9 seconds, and reverting any one of the five non-schema pieces made the test fail at its own point ((c), (d), (e) and (f) twice), so each assertion has teeth. The reference was discarded and nothing from it is in the tree. Points (d) and (e) call `python3 scripts/lib/reassessment.py plan <repo> <stage> <card> <envelope> 3` (the helper behind `phat-controller.sh recovery-plan`) and `python3 scripts/lib/recovery_report.py observe` then the report invocation, against a fixture state tree in a temporary directory. Point (g) also validates a fixture in the all-PASS-under-FAIL shape of 193, so it does not depend on `state/` being present.

## Out of scope

- Routing on the class (card 201). Nothing reads `failure_class` to choose a route in this card.
- `scripts/tick.sh`, including its failure counting and the preservation reason.
- The fact ledger.
- Rewriting any verdict already recorded, or backfilling classes onto history.
- The panel's voting rule and its synthesis of `overall`. The rule that `overall` is FAIL exactly when a criteria entry is FAIL binds a single verifier and each panellist's own artefact only: `scripts/spawn-verifier-panel.sh` takes `criteria` from the first panellist that voted and sets `overall` by majority, so a synthesis can legitimately disagree.
- Code that rejects a verifier artefact whose `overall` is FAIL with no FAIL criterion, for example in `validate_envelope` in `scripts/verify-sdk.py`. The prompt states the rule and the frozen test asserts that it does; enforcement can follow once the fix loop reads the field.
- The class names used by `skills/autometta-escalations/SKILL.md` Procedure step 3 (frozen-contract conflict, card defect, implementation defect, infrastructure or quota, halt). Aligning that skill with the four classes belongs to card 203.
- Refreshing vendored copies in subscriber repos.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt, against a fleet median of 7.8M per landed stage for a Sol worker under an Opus 5.5 verifier. The verifier's clock allows for the checks criterion 4 adds beyond the frozen test.

## Dispatch envelope

Worker writes `state/envelopes/198-verdict-failure-class.json`. Verifier writes `state/verifiers/198-verdict-failure-class.json`.

The worker's envelope cites the output of `bash scripts/verdict-class-contract-smoke.sh` and of each of the six smokes in criterion 2, states whether `scripts/verify-sdk-agent.py`, `scripts/verify-sdk-openai.py` and `scripts/spawn-verifier-panel.sh` needed an edit and why, and lists any path changed outside Deliverables with a sentence on why. The verifier records the commands it ran and what it observed for every criterion, and writes the three new fields on any failed criterion of its own report.

## Family-specific notes

The Claude verifier needs a shell for criteria 1, 2 and 4, so it runs on the CLI route (`claude -p` with `--dangerously-skip-permissions`), which is what `scripts/spawn-verifier.sh --print-transport claude` resolved to here on 30 November 2026; an SDK verifier without a shell cannot judge this card; its own artefact is the first one written under the new prompt, and an omitted field is still valid. The Codex worker runs under workspace-write. The frozen test and every smoke above write only under their own temporary directories and need no network and no GUI. A Python with `jsonschema` is the one environment dependency: both seats reach it through the JupyterLab interpreter named in criterion 1.

## Orchestrator amendment for stage 240

P-20261203-c39f. The offline gate validates a non-empty synthetic corpus with classed, legacy and archived all-PASS overall FAIL receipts. The production schemas, negative schema cases, readers and prompt assertions remain binding. Validation of mutable live operator artefacts belongs to the existing diagnostic command.

Old digest `sha256:a3dc3c08724cf8036861251793f0f7e1c5cd9204714bdb2247358d8a4b123690`. New digest `sha256:76a2349e74f7dbfa14196898f8a67a08ba4cdc10362a14756e06b720bf35d7cd`.
