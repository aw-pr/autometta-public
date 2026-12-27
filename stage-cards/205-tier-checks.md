# Stage card 205: The harness checks what model sits in each seat

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/205-tier-checks
- **Proposal:** P-20261130-b29c
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Depends on:** 203-loop-policy-docs
- **Dispatch:** serial
- **Pairing rationale:** The lint rule and the panel script sit beside harness core and the card is its own subject, so the worker is GPT-6.2 Sol, which has the best worker record in this repo's cost log (8 PASS to 3 FAIL), at medium because every edit is small and named. The verifier is Sonnet 5.5 at high, the other family. Sonnet 5.5 rather than a GPT-6.2 seat because P-20261130-4abc records GPT-6.2 verdicts running 27 FAIL to 1 PASS, and the criteria here are a frozen test plus a closed list, which a Sonnet verifier can judge. The verifier-placement question (whether a verifier moves down a tier) waits for card 204 and is not decided here. Verifier changed from Claude Sonnet 5.5 to Claude Opus 5.5 by the operator on 30 November 2026 after card 204 found reproduced named-case misses in 3 of 6 Sonnet-verified stages and 0 of 6 Opus-verified (docs/experiments/2026-11-30-verifier-false-pass.md; P-20261130-756e).
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 30 November 2026, cards 207, 207a, 203 and 205 together. Folded in: the models.sh constraint measured against the dispatch base (card 202 adds fixer_step_up_identity); the requeue test checks key terms and accepts stage or state record.

## Surfacing concern

`docs/proposals/fix-loop.md` ("Model placement") read the cost log and found three defects that nothing checks.

First, harness-core cards run on too low a grade. Sonnet 5.5 workers under a GPT-6.2 Sol verifier on cards 183 to 193 landed one stage of seven, in 21 worker dispatches, and nine of the eleven structural FAILs in the classified sample came from three of those cards. `skills/autometta-weekly-review/SKILL.md` already says to default to a premium pairing for anything under `scripts/` or `skills/`, and nothing enforces it. `scripts/card-lint.sh` has two advisory notes about models (`frontier-tier`, which warns about spending Fable or Astra, and `verifier-model`, which warns about a GPT-6.2 Sol verifier) and none for the opposite mistake.

Second, the model registry and the repo drifted. The central registry is mcp-hub's `config/models.json` (updated 2026-10-20), a file outside this repository: a worker under workspace-write cannot be expected to read it, so this card scopes what it asks of it to what the repository holds. Checked by hand on 30 November 2026, the five tier defaults in `scripts/models.sh` equal the registry's: `claude-opus-5-5`, `claude-sonnet-5-5`, `claude-haiku-4-5-20251001`, `claude-fable-5-1` and `gpt-6.1-sol` (the registry's `openai.batch` and `openai.lane`). The design note's remark that the defaults trail the registry is therefore true only of the registry's own tier map, which has no Fable 5.2 and no GPT-6.2 entry although `config/models.json` prices `gpt-6.2-sol` and `gpt-6.2-astra` and the identities in use name Fable 5.2; a card that names a tier word without a slug gets the registry's value, and one that names a slug gets the slug (`claude_model_for_identity`). Moving a default to a newer model is a registry decision under the `model-upgrade` skill and is out of scope. The real drift is in the verifier panel: `scripts/spawn-verifier-panel.sh` dispatches its Opus panellist on `$AUTOMETTA_MODEL_OPUS` (`claude-opus-5-5`) but records it under a fixed label, `Claude Opus 5 <claude-opus-5@local>`, so the panel's attribution, its cost tier and `docs/verifier-panel.md` name a model that did not run; the header comment of the script names `claude-opus-5` too. The Sonnet label is also hard-coded and happens to be right.

Third, `skills/autometta-requeue/SKILL.md` step 4 says the tick dispatches the `worker` and `verifier` recorded in `state/state.yaml`, "not the card's Metadata", and tells the chat to edit those fields with `yq`. By reading the code that is half true. `scripts/spawn-worker.sh` (`extract_worker_identity`) and `scripts/spawn-verifier.sh` (`extract_verifier_identity`) read the identity from the card, and `claude_model_for_identity` and `codex_cloud_model_for_identity` turn it into the model that runs. The state record's `worker` and `verifier` are what `scripts/tick.sh` reads for quota and pace gating, the commit's attribution trailers and the cost log's tier. A step-down made only in the state record changes the gate and the attribution and not the model; a step-down made only in the card changes the model and leaves the gate and the attribution describing the old one. Not reproduced by a run; read from the code. The skill must say both, and say which does which.

## Objective

`card-lint` notes, never refuses, a worker below the frontier-reasoning tier on a harness-core card, beside the existing `verifier-model` note and without repeating it. The verifier panel's identity labels name the models it dispatches, `scripts/models.sh` still resolves the registry's tier defaults and says where they come from, and the requeue skill's step-down tells the chat to change what the spawn scripts read as well as what the tick gates on.

Definitions this card fixes, so no seat has to infer them:

- **Harness core** is a card whose Path claims include one of `scripts/tick.sh`, `scripts/phat-controller.sh`, `scripts/lib/reassessment.py` or any `scripts/spawn-*.sh`. A card that declares no Path claims (a serial card need not) is judged by the paths of its numbered Deliverables instead. A directory claim is not matched.
- **Frontier-reasoning tier** is Claude Opus 5.5, Claude Fable (any 5.x), GPT-6.2 Sol and GPT-6.2 Astra (and GPT-6 Astra). Effort does not move a worker across the line. **Below it** are Claude Sonnet, Claude Haiku, GPT-6.1 Sol and older Sol, any Terra or Luna, and any local model (GPT-OSS, Llama).

## Inputs (read these in your own context)

- `docs/proposals/fix-loop.md` ("Model placement")
- `scripts/card-lint.sh` (the `frontier-tier` and `verifier-model` notes, `metadata_value`, and how Path claims and Deliverables are parsed)
- `scripts/card-lint-smoke.sh` (the `variant` helper and the verifier-model cases)
- `scripts/models.sh`
- `scripts/spawn-verifier-panel.sh`
- `scripts/spawn-worker.sh` (`extract_worker_identity`)
- `scripts/spawn-verifier.sh` (`extract_verifier_identity`)
- `docs/verifier-panel.md`
- `skills/autometta-requeue/SKILL.md`
- `skills/autometta-weekly-review/SKILL.md` (the premium-pairing line)
- `scripts/tier-checks-contract-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/card-lint.sh`: a `worker-tier` NOTE for a card whose Worker is below the frontier-reasoning tier and whose Path claims, or numbered Deliverables where there are no claims, name a harness-core path as defined in Objective. The message names the worker, says the card is harness core and points at the premium-pairing guidance in `skills/autometta-weekly-review/SKILL.md`. It is a note: the exit status and the findings list are unchanged. It is independent of the `verifier-model` and `frontier-tier` notes, which keep their text and their conditions.
2. `scripts/spawn-verifier-panel.sh`: the `PANELLIST_OPUS` and `PANELLIST_SONNET` labels are produced from `$AUTOMETTA_MODEL_OPUS` and `$AUTOMETTA_MODEL_SONNET` in the way `PANELLIST_CODEX` already is (`agent-whoami --model`), each on one line; the header comment's panel composition names the model it dispatches, not `claude-opus-5`. Nothing else in the script changes.
3. `docs/verifier-panel.md`: the composition table's identity column describes the labels as derived from the model ids, and shows the identity a current Opus panellist records.
4. `scripts/models.sh`: a sentence in the header comment says the tier ids mirror the `claude` and `openai` tiers of mcp-hub's `config/models.json`, and that a newer model is a registry change first. The ids themselves do not change.
5. `skills/autometta-requeue/SKILL.md`: step 4 says the card's `Worker` and `Verifier` lines select the model the spawn scripts run, and the stage record's `worker` and `verifier` govern quota and pace gating, the commit's attribution and the cost tier; a step-down sets the card lines and the record together, in the order and under the lock the skill already describes, and the skill says what the symptom is when only one is changed. Step 3 and the rest of the skill stay as they are.
6. `scripts/tier-checks-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

## Constraints

The `worker-tier` note never changes `card-lint`'s exit status and never appears as an ERROR or WARN, `--strict` included. `scripts/card-lint-smoke.sh` and its frozen block (card 157) stay unchanged and green. The `frontier-tier` and `verifier-model` notes are not edited. The five defaults in `scripts/models.sh` keep their values; `claude_model_for_identity` and `codex_cloud_model_for_identity` are not edited, and nothing else in `scripts/models.sh` changes beyond its header comment, measured against the dispatch base. The three panel labels stay on single lines of the form `PANELLIST_<NAME>=...` so the frozen test can read them, and use only `agent-whoami`, the `AUTOMETTA_MODEL_*` variables and string operations. The panel's dispatch, quorum and artefact format do not change. Whether a verifier may move down a tier is not decided here (card 204). Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/tier-checks-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at 0f61f04 (exit 1 in 1 second), seven of eleven cases failing and four green; the first failing case is `claims-trip: claim scripts/tick.sh: worker-tier notes 0, want 1`, for the card's reason. The test asserts, against throwaway cards under a temporary directory and the real scripts: (claims-trip) a Sonnet 5.5 worker on a card claiming each of `scripts/tick.sh`, `scripts/phat-controller.sh`, `scripts/lib/reassessment.py`, `scripts/spawn-worker.sh` and `scripts/spawn-verifier-panel.sh` gets exactly one `worker-tier` note; (deliverable-trips) the same with no Path claims and `scripts/tick.sh` as a numbered deliverable; (below-tier-workers) Sonnet 5.5, Haiku 4.5, GPT-6.1 Sol and GPT-6 Luna workers each get one; (at-tier-workers) Opus 5.5, Fable 5.2, GPT-6.2 Sol and GPT-6.2 Astra workers get none; (ordinary-card-quiet) a Sonnet 5.5 worker on a card claiming `docs/a.md`, `scripts/other.sh`, `scripts/lib/other.py` and `scripts/spawn.sh` gets none; (composes-with-verifier-note) a Sonnet worker with a GPT-6.2 Sol verifier gets exactly one `worker-tier` and exactly one `verifier-model` note, a Sonnet worker with another verifier gets no `verifier-model` note, and a GPT-6.2 Sol worker with an Opus verifier gets neither; (advisory-only) the note leaves `--strict` at exit 0 and is not an ERROR or WARN line; (frontier-note-unchanged) an Astra worker on a harness-core card still gets its one `frontier-tier` note and no `worker-tier`; (panel-labels) the three `PANELLIST_` lines, evaluated with a stand-in `agent-whoami`, carry a slug equal to the model id each panellist dispatches, and the header no longer names `claude-opus-5`; (model-defaults) the five defaults equal the registry values above, tier-word and slug routing for Fable are unchanged, and the first twelve lines of `scripts/models.sh` name `config/models.json`; (requeue-skill) the requeue skill no longer says the card's Metadata is ignored, says the spawn scripts read the card, says what the state record still governs, and the spawn scripts still read the identity from the card.
2. Both seats run the regressions and each exits 0. Baseline: all exit 0 on 30 November 2026 at 0f61f04 (card-lint-smoke 3.2 seconds, claude-model-routing-smoke 0.1, model-rates-smoke 0.1, lesson-receipts-panel-smoke 9.5, panel-run-tree-smoke 51.5), run with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/card-lint-smoke.sh`, `bash scripts/claude-model-routing-smoke.sh`, `bash scripts/model-rates-smoke.sh`, `bash scripts/lesson-receipts-panel-smoke.sh`, `bash scripts/panel-run-tree-smoke.sh`. `bash scripts/panel-receipts-contract-smoke.sh` (card 193's frozen contract) is red on the base for a reason unrelated to this card, `FAIL: 193: before consumption, want exposures for members 1 (Sonnet) and 2 (Codex) only`, and is not a criterion: the worker leaves it untouched and the verifier confirms it fails with the same line.
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) On a real card, run in a temporary copy: `scripts/card-lint.sh --strict` over a copy of any card from 183 to 193 with its Worker set to Sonnet 5.5 and a harness-core Path claim prints one `worker-tier` line, and over this card (a GPT-6.2 Sol worker) prints none. (b) The `worker-tier` message names the worker and points at the premium-pairing guidance, and the `verifier-model` and `frontier-tier` messages are byte-for-byte what they were. (c) Where mcp-hub's `config/models.json` is readable from the verifier's seat, its `claude.opus`, `claude.sonnet`, `claude.haiku`, `claude.fable` and `openai.batch` equal the five `scripts/models.sh` defaults; where it is not readable the verifier says so and does not fail the stage on it. (d) Step 4 of the requeue skill is true to the code: `extract_worker_identity` and `extract_verifier_identity` read the card, and `tick.sh` reads the record for gating and attribution, shown by the lines the verifier cites. (e) The diff edits no file outside Deliverables 1 to 6, changes no default in `scripts/models.sh` and no existing function in it, measured against the dispatch base (card 202 adds `fixer_step_up_identity` there before this card dispatches, and that stays), and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/tier-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:bd53d8b9da66739de8f07e3f33b9df9c511d8f4f8be56e60bf9a6c158589c6e3`
- **Oracle proof:** Eleven cases, one runnable alone with `bash scripts/tier-checks-contract-smoke.sh <case>`. Red on 30 November 2026 at 0f61f04, exit 1 in about 1 second, for the card's reasons: the lint cases fail because no `worker-tier` note exists (the fixture cards are clean under `--strict`, so the note is the only thing missing); `panel-labels` fails on `Claude Opus 5 <claude-opus-5@local>` against the dispatched `claude-opus-5-5`; `model-defaults` fails only on the missing registry sentence in the models.sh header (the five values already match); `requeue-skill` fails on the sentence "not the card's Metadata". Green on the base, proving the fixtures and holding what must not move: `at-tier-workers`, `ordinary-card-quiet`, `advisory-only` and `frontier-note-unchanged`. A throwaway reference in a temporary copy of the scripts (a 10-line `worker-tier` note in `scripts/card-lint.sh`, the two panel labels and the panel header, one models.sh comment line and the requeue skill's step 4) passed all eleven cases (the requeue case checks key terms, accepting "stage record" or "state record"); it was discarded and nothing from it is in the tree. The test reads the three panel labels by evaluating their `PANELLIST_` lines with a stand-in for `agent-whoami`, because the panel script cannot be sourced without running it.

## Out of scope

- Where a verifier sits, and any rule that moves a verifier down a tier (card 204 measures false PASS first). The `verifier-model` note keeps its text.
- Changing a model default, adding Fable 5.2 or a GPT-6.2 tier to the registry or to `models.sh`, or editing mcp-hub's `config/models.json` (the `model-upgrade` skill's work).
- A lint check that a card's pairing matches its claims beyond the one note, and any refusal.
- The weekly-review skill's pairing line, which says "a Claude verifier" for harness-core work. It waits for card 204's report and neither this card nor card 203 changes it.
- The requeue skill's loop wording (card 203) and its step 3 pairing advice.
- Repairing any subscriber's state record or cards.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens for one worker and verifier attempt: one lint rule with a smoke, two small script edits and two prose edits; the verifier runs the five regressions in criterion 2, of which the panel run-tree smoke takes about a minute, and the fixtures of criterion 3.

## Dispatch envelope

Worker writes `state/envelopes/205-tier-checks.json`. Verifier writes `state/verifiers/205-tier-checks.json`. The worker cites the frozen test's output red before the change and green after it, each regression in criterion 2, and a sample `card-lint` run showing the new note on one card and its absence on another.

## Family-specific notes

The Codex worker runs under workspace-write: the frozen test and the regressions use only temporary directories, start no agent, need no network and no GUI, and read no file outside the repository. The registry file is outside the repository and is not needed by the worker. The regressions need a Python with `yaml` and `jsonschema`, which the smokes find themselves.

## Amendment, 8 December 2026

The operator approved retiring the "prefer GPT-6.1 Sol as verifier" rule and its `verifier-model` NOTE in the 8 December weekly review (P-20261208-3678 evidence, batch 245 to 254 design, card 246). Preparing card 246, the orchestrator removed the single assertion in `case_composes_with_verifier_note` that required exactly one `verifier-model` note for a GPT-6.2 Sol verifier. The two assertions that the note is absent for other pairings stay, as does every worker-tier assertion. Previous digest `sha256:7b124e3d7ab1b0655bd923b95226850306a3ae6fc6b8f6b454f3991d18d0e9c9`; new digest `sha256:b2d4ef18ebefc751f86b3960349720c7f0eb2433961126882cbbe922238f2865`. The amended smoke passes on dev before and after card 246.

## Amendment, 21 December 2026

The operator approved Claude Opus 5.6 and Sonnet 5.6 as the default models. Only the Opus and Sonnet values in `case_model_defaults` and the panel header check in `case_panel_labels` moved from 5.5 to 5.6. Previous digest `sha256:b2d4ef18ebefc751f86b3960349720c7f0eb2433961126882cbbe922238f2865`; new digest `sha256:8423d5ba01a243429e82bba1a242bb3ff07ace4837f859efa60a907a64e61d40`.

Later the same day the operator decided the unversioned Fable default is `claude-fable-5-2`. The two Fable values in `case_model_defaults` moved from 5.1 to 5.2 ahead of card 339, so that case is red until card 339 lands. Previous digest `sha256:8423d5ba01a243429e82bba1a242bb3ff07ace4837f859efa60a907a64e61d40`; new digest `sha256:bd53d8b9da66739de8f07e3f33b9df9c511d8f4f8be56e60bf9a6c158589c6e3`.
